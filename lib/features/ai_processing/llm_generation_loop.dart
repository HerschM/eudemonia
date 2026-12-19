import 'dart:async';
import 'dart:convert';
import 'dart:typed_data' show BytesBuilder;
import 'dart:math' show min;

import 'native/llama_backend.dart';
import 'prompt_reading_store.dart';

/// Thrown before anything is decoded when a prompt and its output cap do not fit the context.
class LlmPromptTooLongException implements Exception {
  final int promptTokens;
  final int maxOutputTokens;
  final int contextSize;

  const LlmPromptTooLongException(this.promptTokens, this.maxOutputTokens, this.contextSize);

  @override
  String toString() => 'LlmPromptTooLongException: $promptTokens prompt tokens plus up to $maxOutputTokens '
      'output tokens do not fit the context of $contextSize tokens.';
}

/// One prompt's reply and how it was produced.
class LlmGenerationResult {
  final String text;
  final int promptTokens;

  /// Prompt tokens that were not decoded for this prompt: their memory was kept from the previous
  /// prompt or restored from a file ([restoredPromptTokens] of them).
  final int reusedPromptTokens;

  /// Prompt tokens whose memory was restored from a kept reading; 0 when none was.
  final int restoredPromptTokens;
  final int outputTokens;

  /// Time spent tokenizing and decoding the prompt.
  final int readMs;

  /// Time spent generating the reply.
  final int writeMs;

  /// True when the output cap ended the reply before the model ended it.
  final bool hitOutputCap;

  /// True when a stop request ended the prompt; [text] is then incomplete.
  final bool stopped;

  const LlmGenerationResult({
    required this.text,
    required this.promptTokens,
    required this.reusedPromptTokens,
    required this.restoredPromptTokens,
    required this.outputTokens,
    required this.readMs,
    required this.writeMs,
    required this.hitOutputCap,
    required this.stopped,
  });
}

/// Runs one prompt at a time over a [LlamaBackend] (IMPLEMENTATION.md 4.D, "The loop").
///
/// The prompt is decoded in chunks along a grid that depends on its tokens alone: a chunk starts
/// at position 0, at every control token (the turn markers of a chat format) and `C =
/// backend.batchSize` tokens after the previous start when no control token came sooner. A chunk
/// never exceeds `C` tokens, and without control tokens the grid is `[0, C) [C, 2C) …`. Between
/// prompts the loop remembers the prompt tokens whose memory is valid and keeps the longest
/// prefix that the two prompts share and that ends at a chunk boundary of both. A chunk's
/// computation depends only on its tokens and the positions before it, and the grid of a prefix
/// is the grid of the whole prompt cut short, so every kept chunk was computed exactly as a cold
/// run computes it and the reply is the cold reply. Generated tokens are never remembered.
///
/// A model whose memory cannot be cut back (one with recurrent state can only be emptied) is
/// handled in the same loop: for a prompt that would have reused a prefix it gets the kept reading
/// of the prompt's fixed start when there is one, and otherwise a cold read from position 0. The
/// reply is the cold reply either way.
///
/// Readings kept in files (user decision 2026-12-07). With a [PromptReadingStore], the memory of
/// the start of a prompt is also kept in a file and restored by a later loop, so that a fixed
/// instruction text is read once per model and app build instead of once per run.
///
/// - Only declared text reaches a file. The caller declares the fixed prompt starts as strings
///   ([setFixedPromptStarts]); the loop never works out by itself what is fixed. For a prompt it
///   takes the longest declared start `S` the prompt begins with, requires the first `k` tokens
///   of the prompt to be the `k` tokens of `S` (they are not when the end of `S` and the text
///   after it join into one token; nothing is kept or restored then), and keeps the tokens
///   `[0, g)`, where `g` is the last chunk start of the prompt's grid that is at most `k` (never
///   the final chunk, which is always decoded). A `g` below [readingMinTokens] is not worth a file.
///   So a file holds a prefix of a declared start and nothing else: no thought, note or reply.
/// - A restored reading is the cold reading. `g` is a chunk start, so the grid of `[0, g)` is the
///   grid of the whole prompt cut at `g`, and a chunk depends only on its tokens and the positions
///   before it: what was saved for `[0, g)` is what a cold run of any prompt beginning with those
///   tokens computes for those positions. A reading is saved only at a moment the memory holds
///   exactly `[0, g)`, and after a restore the tokens stored in the file must equal the prompt's;
///   decoding then goes on from `g` along the grid, as a cold run does from there. A file is only
///   handed to the backend when its seal says it is whole ([PromptReadingStore.isIntact]).
/// - A file is never needed. A save or a restore that fails is reported to `onWarning`, its file
///   is deleted and the prompt is read as without a store; a prompt that fails after a restore
///   deletes the reading it restored, so a damaged file fails one prompt at most.
class LlmGenerationLoop {
  final LlamaBackend _backend;

  /// When false every prompt is decoded from position 0 (or from the end of a restored reading).
  final bool reusePromptPrefix;

  /// Where readings of declared prompt starts are kept between runs; null keeps none.
  final PromptReadingStore? _readings;

  /// The fewest tokens a reading must hold to be saved or restored.
  final int readingMinTokens;

  /// Told when a reading could not be saved or restored; the prompt goes on without it.
  final void Function(String message)? _onWarning;

  /// Prompt tokens at positions `0 … length - 1` whose memory is valid.
  List<int> _remembered = const [];

  /// The declared fixed prompt starts, and the tokens of those a prompt began with so far.
  Set<String> _fixedStarts = const {};
  final Map<String, List<int>> _fixedStartTokens = {};

  /// The tokens of the reading restored for the prompt in progress, if any.
  List<int>? _restoredNow;

  LlmGenerationLoop(
    this._backend, {
    required this.reusePromptPrefix,
    this._readings,
    this.readingMinTokens = 200,
    this._onWarning,
  });

  /// Declares the fixed starts of the prompts that follow: for each, the exact text a prompt
  /// begins with before anything that changes from prompt to prompt. Only a reading of text
  /// inside a declared start is ever written to a file. Replaces the starts declared before.
  void setFixedPromptStarts(Set<String> starts) {
    _fixedStarts = {
      for (final s in starts)
        if (s.isNotEmpty) s,
    };
    _fixedStartTokens.removeWhere((start, _) => !_fixedStarts.contains(start));
  }

  /// Generates the reply to [prompt]: at most [maxOutputTokens] tokens, constrained by the GBNF
  /// [grammar] when given. [stopRequested] is read after every decoded chunk and every generated
  /// token, each time after returning to the event loop.
  ///
  /// Throws [LlmPromptTooLongException] before decoding anything when the prompt and the cap do
  /// not fit the context. Any backend failure forgets the remembered tokens and clears the
  /// memory before it is rethrown; a reading restored for this prompt is then deleted.
  Future<LlmGenerationResult> run(
    String prompt, {
    required int maxOutputTokens,
    String? grammar,
    required bool Function() stopRequested,
  }) async {
    final watch = Stopwatch()..start();
    final List<int> tokens;
    try {
      tokens = _backend.tokenize(prompt);
    } catch (_) {
      _forget();
      rethrow;
    }
    if (tokens.isEmpty) throw ArgumentError.value(prompt, 'prompt', 'has no tokens');
    if (tokens.length + maxOutputTokens > _backend.contextSize) {
      throw LlmPromptTooLongException(tokens.length, maxOutputTokens, _backend.contextSize);
    }
    _restoredNow = null;
    try {
      return await _generate(prompt, tokens, maxOutputTokens, grammar, stopRequested, watch);
    } catch (_) {
      _forget();
      // The failure may come from the file: without it the next prompt is read cold.
      final restored = _restoredNow;
      if (restored != null) _readings?.delete(restored);
      rethrow;
    } finally {
      _restoredNow = null;
    }
  }

  Future<LlmGenerationResult> _generate(
    String prompt,
    List<int> tokens,
    int maxOutputTokens,
    String? grammar,
    bool Function() stopRequested,
    Stopwatch watch,
  ) async {
    final starts = _chunkStarts(tokens);
    // The final chunk is always decoded: it produces the logits of the last prompt token.
    var keep = reusePromptPrefix ? min(_reusableLength(tokens, starts), starts.last) : 0;
    // The tokens that may be kept in a file; none when the prompt begins with no declared start.
    final store = _readings;
    final fixed = store == null ? const <int>[] : tokens.sublist(0, _fixedLength(prompt, tokens, starts));
    final kept = store == null || fixed.isEmpty ? null : store.find(fixed);

    // Before the memory changes, so a grammar that does not parse costs no reading.
    _backend.startSampler(grammar: grammar);

    var restored = 0;
    // The position at which the memory holds exactly the fixed tokens and they are saved; -1 for
    // a prompt that saves nothing.
    var saveAt = -1;
    if (store != null && kept != null && keep < fixed.length) {
      if (_restore(store, kept, fixed)) {
        keep = restored = fixed.length;
      } else {
        keep = 0;
      }
    } else if (store != null && fixed.isNotEmpty && kept == null && keep <= fixed.length) {
      saveAt = fixed.length;
    }
    // After a restore the memory holds the restored tokens and nothing else.
    if (restored == 0 && !_backend.truncateMemory(keep)) {
      // The model's memory cannot be cut back (only possible when keep > 0, and it is unchanged).
      if (store != null && kept != null) {
        // The kept reading of the fixed start replaces the memory; on failure _restore emptied it.
        if (_restore(store, kept, fixed)) {
          keep = restored = fixed.length;
        } else {
          keep = 0;
        }
      } else {
        _backend.truncateMemory(0);
        keep = 0;
        if (store != null && fixed.isNotEmpty) saveAt = fixed.length;
      }
    }
    _remembered = tokens.sublist(0, keep);
    if (store != null && saveAt == keep) _save(store, fixed);

    final reused = keep;
    LlmGenerationResult result({required String text, required int output, required int readMs, bool cap = false, bool stopped = false}) =>
        LlmGenerationResult(
          text: text,
          promptTokens: tokens.length,
          reusedPromptTokens: reused,
          restoredPromptTokens: restored,
          outputTokens: output,
          readMs: readMs,
          writeMs: watch.elapsedMilliseconds - readMs,
          hitOutputCap: cap,
          stopped: stopped,
        );

    for (var i = starts.indexOf(keep); i < starts.length; i++) {
      final end = i + 1 < starts.length ? starts[i + 1] : tokens.length;
      _backend.decode(tokens.sublist(starts[i], end), starts[i], logitsForLast: end == tokens.length);
      _remembered = tokens.sublist(0, end);
      if (store != null && end == saveAt) _save(store, fixed);
      await Future<void>.delayed(Duration.zero);
      if (stopRequested()) return result(text: '', output: 0, readMs: watch.elapsedMilliseconds, stopped: true);
    }
    final readMs = watch.elapsedMilliseconds;

    final bytes = BytesBuilder(copy: false);
    var output = 0;
    var position = tokens.length;
    while (true) {
      final token = _backend.sample();
      if (_backend.isEndOfGeneration(token)) break;
      if (output == maxOutputTokens) {
        return result(text: _text(bytes), output: output, readMs: readMs, cap: true);
      }
      bytes.add(_backend.tokenBytes(token));
      output++;
      _backend.decode([token], position++, logitsForLast: true);
      await Future<void>.delayed(Duration.zero);
      if (stopRequested()) return result(text: _text(bytes), output: output, readMs: readMs, stopped: true);
    }
    return result(text: _text(bytes), output: output, readMs: readMs);
  }

  /// The positions where the chunks of [tokens] start: 0, every control token, and every
  /// `batchSize` tokens after the previous start.
  List<int> _chunkStarts(List<int> tokens) {
    final starts = <int>[];
    for (var i = 0; i < tokens.length; i++) {
      if (starts.isEmpty || i - starts.last == _backend.batchSize || _backend.isControl(tokens[i])) starts.add(i);
    }
    return starts;
  }

  /// How many of [tokens], the tokens of [prompt], may be kept in a file: the last of [starts]
  /// (the prompt's chunk starts, so never beyond the start of its final chunk) that lies within
  /// the longest declared start the prompt begins with, when the tokens of that start are the
  /// first tokens of the prompt and the length reaches [readingMinTokens]. Otherwise 0.
  int _fixedLength(String prompt, List<int> tokens, List<int> starts) {
    String? declared;
    for (final start in _fixedStarts) {
      if (start.length > (declared?.length ?? 0) && prompt.startsWith(start)) declared = start;
    }
    if (declared == null) return 0;
    final List<int> startTokens;
    try {
      startTokens = _fixedStartTokens[declared] ??= _backend.tokenize(declared);
    } catch (e) {
      _onWarning?.call('A declared prompt start could not be tokenized, so its reading is not kept: $e');
      return 0;
    }
    if (startTokens.length > tokens.length) return 0;
    for (var i = 0; i < startTokens.length; i++) {
      if (tokens[i] != startTokens[i]) return 0;
    }
    final length = starts.lastWhere((s) => s <= startTokens.length);
    return length > 0 && length >= readingMinTokens ? length : 0;
  }

  /// Replaces the memory with the reading of [fixed] in the file [path]. True when the memory
  /// then holds exactly [fixed]. Otherwise the file is deleted and the memory is empty.
  bool _restore(PromptReadingStore store, String path, List<int> fixed) {
    _remembered = const [];
    _backend.truncateMemory(0);
    String problem;
    try {
      // A file that is cut short or changed is never handed to llama.cpp: it does not notice a
      // stretch of zeros in the memory it reads, and the reply would then not be the cold one.
      if (!store.isIntact(fixed)) {
        problem = 'the file is not whole (cut short, changed or without its seal)';
      } else {
        final stored = _backend.restoreReading(path);
        if (stored.length == fixed.length && _commonPrefix(stored, fixed) == fixed.length) {
          _remembered = fixed;
          _restoredNow = fixed;
          store.touch(fixed);
          return true;
        }
        problem = 'the file holds ${stored.length} tokens that are not the ${fixed.length} expected';
      }
    } catch (e) {
      problem = '$e';
    }
    _onWarning?.call('Could not restore the kept reading of a fixed prompt start (${fixed.length} tokens), '
        'reading it again: $problem');
    store.delete(fixed);
    // Whatever the file put into the memory is removed.
    _backend.truncateMemory(0);
    return false;
  }

  /// Keeps the memory, which holds exactly [fixed], in a file. A failure leaves the memory as it
  /// is and no file.
  void _save(PromptReadingStore store, List<int> fixed) {
    try {
      store.save(fixed, (path) => _backend.saveReading(path, fixed));
    } catch (e) {
      _onWarning?.call('Could not keep the reading of a fixed prompt start (${fixed.length} tokens) in a file: $e');
    }
  }

  /// The largest position up to the prefix [tokens] shares with the remembered tokens that is a
  /// chunk boundary (a chunk start or the end) of both. The remembered tokens end at a chunk end.
  int _reusableLength(List<int> tokens, List<int> starts) {
    final common = _commonPrefix(_remembered, tokens);
    final remembered = {..._chunkStarts(_remembered), _remembered.length};
    var best = 0;
    for (final g in [...starts, tokens.length]) {
      if (g <= common && g > best && remembered.contains(g)) best = g;
    }
    return best;
  }

  static String _text(BytesBuilder bytes) => utf8.decode(bytes.toBytes(), allowMalformed: true);

  static int _commonPrefix(List<int> a, List<int> b) {
    final n = min(a.length, b.length);
    var i = 0;
    while (i < n && a[i] == b[i]) {
      i++;
    }
    return i;
  }

  void _forget() {
    _remembered = const [];
    try {
      _backend.truncateMemory(0);
    } catch (_) {}
  }
}
