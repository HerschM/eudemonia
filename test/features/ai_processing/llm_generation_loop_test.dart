import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:eudaemonia/features/ai_processing/llm_generation_loop.dart';
import 'package:eudaemonia/features/ai_processing/native/llama_backend.dart';
import 'package:eudaemonia/features/ai_processing/prompt_reading_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// Token id that ends generation in [FakeBackend].
const int eog = -1;

/// One `decode` call as the fake saw it.
typedef DecodeCall = ({List<int> tokens, int start, bool logitsForLast});

/// One `saveReading` call as the fake saw it: the file, the tokens it was given, the tokens the
/// memory held at that moment and how many decode calls had been made before it.
typedef SaveCall = ({String path, List<int> tokens, List<int> memory, int decodesBefore});

/// Scripted backend. A prompt is tokenized as its space-separated integers. [replies] feeds
/// `sample` one token at a time (then [eog] forever); token `t` renders as the bytes of `t<t>`
/// unless [bytesOf] says otherwise. Throws when used before `startSampler` or after dispose.
///
/// The memory is modelled as the tokens at its positions ([memory]): a decode must continue it
/// without a gap, as llama.cpp requires. A reading file is the saved tokens as a line of text; what
/// follows the line (the seal the store puts at the end of a file) is ignored, as llama.cpp
/// ignores what follows the memory it reads.
class FakeBackend implements LlamaBackend {
  @override
  final int contextSize;
  @override
  final int batchSize;

  final List<DecodeCall> decodes = [];
  final List<int> truncations = [];
  final List<String?> grammars = [];
  final Map<int, List<int>> bytesOf = {};

  /// Token ids [isControl] reports as control tokens.
  final Set<int> controlTokens = {};
  List<int> replies = [];
  int sampled = 0;

  /// When set, the decode call with this index (0-based, over the fake's life) throws.
  int? failDecodeAt;

  /// The tokens in the memory, by position.
  final List<int> memory = [];
  final List<SaveCall> saves = [];

  /// The files `restoreReading` was asked to read.
  final List<String> restores = [];

  /// Every text `tokenize` was given.
  final List<String> tokenized = [];

  /// When true, `saveReading` writes a part of the file and throws.
  bool failSave = false;

  /// When true, `restoreReading` fills a part of the memory and throws.
  bool failRestore = false;

  /// When true, `truncateMemory` refuses a cut inside the memory (0 < position < tokens held) and
  /// leaves the memory as it is, as a model with recurrent state does; it can only be emptied.
  bool refusesCuts = false;
  bool _samplerReady = false;
  bool _disposed = false;

  FakeBackend({this.contextSize = 4096, this.batchSize = 64});

  void _check() {
    if (_disposed) throw StateError('FakeBackend used after dispose');
  }

  /// Prompt decodes only (more than one token, or with no logits).
  List<DecodeCall> get promptDecodes => decodes.where((d) => d.tokens.length > 1 || !d.logitsForLast).toList();

  @override
  List<int> tokenize(String text) {
    _check();
    tokenized.add(text);
    return [for (final t in text.split(' ')) if (t.isNotEmpty) int.parse(t)];
  }

  @override
  bool truncateMemory(int position) {
    _check();
    truncations.add(position);
    if (refusesCuts && position > 0 && position < memory.length) return false;
    if (position < memory.length) memory.removeRange(position, memory.length);
    return true;
  }

  @override
  void decode(List<int> tokens, int start, {required bool logitsForLast}) {
    _check();
    if (tokens.isEmpty || tokens.length > batchSize) throw ArgumentError('bad chunk of ${tokens.length}');
    final index = decodes.length;
    decodes.add((tokens: List.of(tokens), start: start, logitsForLast: logitsForLast));
    if (failDecodeAt == index) throw StateError('llama_decode returned -3');
    if (start != memory.length) {
      throw StateError('decode at position $start, but the memory holds ${memory.length} tokens');
    }
    memory.addAll(tokens);
  }

  @override
  void saveReading(String path, List<int> tokens) {
    _check();
    saves.add((path: path, tokens: List.of(tokens), memory: List.of(memory), decodesBefore: decodes.length));
    if (failSave) {
      File(path).writeAsStringSync(tokens.take(2).join(' '));
      throw StateError('llama.cpp could not save the memory');
    }
    File(path).writeAsStringSync('${tokens.join(' ')}\n');
  }

  @override
  List<int> restoreReading(String path) {
    _check();
    restores.add(path);
    final bytes = File(path).readAsBytesSync();
    final lineEnd = bytes.indexOf(0x0a);
    final line = utf8.decode(lineEnd < 0 ? bytes : bytes.sublist(0, lineEnd));
    final stored = [for (final t in line.split(' ')) if (t.isNotEmpty) int.parse(t)];
    memory.clear();
    if (failRestore) {
      memory.addAll(stored.take(stored.length ~/ 2));
      throw StateError('llama.cpp could not restore the memory');
    }
    memory.addAll(stored);
    return stored;
  }

  @override
  void startSampler({String? grammar}) {
    _check();
    grammars.add(grammar);
    _samplerReady = true;
  }

  @override
  int sample() {
    _check();
    if (!_samplerReady) throw StateError('FakeBackend.sample before startSampler');
    final i = sampled++;
    return i < replies.length ? replies[i] : eog;
  }

  @override
  bool isEndOfGeneration(int token) {
    _check();
    return token == eog;
  }

  @override
  bool isControl(int token) {
    _check();
    return controlTokens.contains(token);
  }

  @override
  Uint8List tokenBytes(int token) {
    _check();
    return Uint8List.fromList(bytesOf[token] ?? utf8.encode('t$token'));
  }

  @override
  void setThreads({required int reading, required int writing}) => _check();

  @override
  void dispose() => _disposed = true;
}

/// A prompt of the tokens `from, from + 1, …` ([count] of them).
String prompt(int count, {int from = 1000}) => [for (var i = 0; i < count; i++) from + i].join(' ');

/// The control tokens of the chat-style prompts below, like `<|im_start|>` and `<|im_end|>`.
const int turnStart = 9001;
const int turnEnd = 9002;

/// The tokens `from, from + 1, …` ([count] of them).
List<int> seq(int count, {int from = 1000}) => [for (var i = 0; i < count; i++) from + i];

/// A system turn of 25 tokens (a header, [systemBody] tokens, an end marker and a newline), then
/// the start of a user turn (a marker and a two-token header) and the [user] tokens. With 20 body
/// tokens the user turn starts at position 25.
List<int> chat(List<int> user, {int systemBody = 20}) =>
    [turnStart, 100, 101, ...seq(systemBody, from: 200), turnEnd, 102, turnStart, 103, 104, ...user];

String tokens(List<int> t) => t.join(' ');

/// A backend with chunks of 8 tokens whose control tokens are [turnStart] and [turnEnd].
FakeBackend chatBackend() => FakeBackend(batchSize: 8)..controlTokens.addAll({turnStart, turnEnd});

void main() {
  late FakeBackend backend;
  late LlmGenerationLoop loop;

  setUp(() {
    backend = FakeBackend();
    loop = LlmGenerationLoop(backend, reusePromptPrefix: true);
  });

  Future<LlmGenerationResult> run(String p, {int cap = 100, String? grammar, bool Function()? stop}) =>
      loop.run(p, maxOutputTokens: cap, grammar: grammar, stopRequested: stop ?? () => false);

  group('reading', () {
    test('the prompt is decoded in position-aligned chunks with logits for its last token only', () async {
      await run(prompt(150));
      final chunks = backend.promptDecodes;
      expect([for (final d in chunks) (d.start, d.tokens.length)], [(0, 64), (64, 64), (128, 22)]);
      expect([for (final d in chunks) d.logitsForLast], [false, false, true]);
      expect(chunks[1].tokens.first, 1064);
      expect(backend.truncations, [0]);
    });

    test('a prompt of exactly one chunk is one decode with logits', () async {
      await run(prompt(64));
      expect([for (final d in backend.promptDecodes) (d.start, d.tokens.length, d.logitsForLast)], [(0, 64, true)]);
    });

    test('a prompt that does not fit with its output cap fails before anything is decoded', () async {
      backend = FakeBackend(contextSize: 128);
      loop = LlmGenerationLoop(backend, reusePromptPrefix: true);
      // 100 prompt tokens + 28 output tokens fill the 128 exactly.
      await expectLater(run(prompt(100), cap: 28), completes);
      backend.decodes.clear();
      backend.truncations.clear();
      backend.grammars.clear();
      await expectLater(run(prompt(100), cap: 29), throwsA(isA<LlmPromptTooLongException>()));
      expect(backend.decodes, isEmpty);
      expect(backend.truncations, isEmpty);
      expect(backend.grammars, isEmpty);
    });

    test('the sampler is started fresh for every prompt with the given grammar', () async {
      await run(prompt(10), grammar: 'root ::= "a"');
      await run(prompt(10));
      expect(backend.grammars, ['root ::= "a"', null]);
    });
  });

  group('prefix reuse', () {
    test('only whole chunks of the shared prefix are kept (common 130, chunk 64 keeps 128)', () async {
      await run(prompt(200));
      backend.decodes.clear();
      // Shares the first 130 tokens, then differs.
      final next = '${prompt(130)} ${prompt(170, from: 5000)}';
      final r = await run(next);
      expect(backend.truncations.last, 128);
      expect(r.reusedPromptTokens, 128);
      expect(r.promptTokens, 300);
      expect([for (final d in backend.promptDecodes) (d.start, d.tokens.length)], [(128, 64), (192, 64), (256, 44)]);
      expect(backend.promptDecodes.first.tokens.first, 1128);
    });

    test('a shared prefix shorter than one chunk keeps nothing', () async {
      await run(prompt(200));
      final r = await run('${prompt(63)} ${prompt(100, from: 5000)}');
      expect(backend.truncations.last, 0);
      expect(r.reusedPromptTokens, 0);
    });

    test('a fully cached prompt still decodes its final chunk', () async {
      await run(prompt(128));
      backend.decodes.clear();
      final r = await run(prompt(128));
      expect(backend.truncations.last, 64);
      expect(r.reusedPromptTokens, 64);
      expect([for (final d in backend.promptDecodes) (d.start, d.tokens.length, d.logitsForLast)], [(64, 64, true)]);
    });

    test('a fully cached prompt with a short final chunk decodes only that chunk', () async {
      await run(prompt(130));
      backend.decodes.clear();
      await run(prompt(130));
      expect(backend.truncations.last, 128);
      expect([for (final d in backend.promptDecodes) (d.start, d.tokens.length)], [(128, 2)]);
    });

    test('with reuse off every prompt is decoded from position 0', () async {
      loop = LlmGenerationLoop(backend, reusePromptPrefix: false);
      await run(prompt(200));
      backend.decodes.clear();
      final r = await run(prompt(200));
      expect(backend.truncations, [0, 0]);
      expect(r.reusedPromptTokens, 0);
      expect(backend.promptDecodes.first.start, 0);
      expect(backend.promptDecodes.length, 4);
    });

    test('generated tokens are never remembered as prompt', () async {
      backend.replies = List.generate(70, (i) => 7000 + i);
      await run(prompt(64));
      backend.decodes.clear();
      // The next prompt repeats the first prompt and its whole reply: only the prompt is kept.
      final next = '${prompt(64)} ${prompt(70, from: 7000)} ${prompt(10, from: 9000)}';
      backend.sampled = 0;
      backend.replies = [];
      final r = await run(next);
      expect(backend.truncations.last, 64);
      expect(r.reusedPromptTokens, 64);
      expect(backend.promptDecodes.first.start, 64);
    });

    test('a prompt stopped while reading keeps the chunks it decoded for the next prompt', () async {
      var chunks = 0;
      await run(prompt(300), stop: () => ++chunks == 2);
      final r = await run(prompt(300));
      expect(backend.truncations.last, 128);
      expect(r.reusedPromptTokens, 128);
    });

    test('a decode failure clears the remembered tokens and the memory', () async {
      await run(prompt(200));
      // The first decode of the next prompt fails.
      backend.failDecodeAt = backend.decodes.length;
      await expectLater(run('${prompt(200)} 1 2 3'), throwsA(isA<StateError>()));
      expect(backend.truncations.last, 0);
      backend.decodes.clear();
      final r = await run(prompt(200));
      expect(r.reusedPromptTokens, 0);
      expect(backend.promptDecodes.first.start, 0);
    });

    test('a grammar that does not parse clears the remembered tokens', () async {
      final failing = _GrammarFailingBackend();
      loop = LlmGenerationLoop(failing, reusePromptPrefix: true);
      await loop.run(prompt(200), maxOutputTokens: 4, stopRequested: () => false);
      await expectLater(loop.run(prompt(200), maxOutputTokens: 4, grammar: 'bad', stopRequested: () => false),
          throwsA(isA<FormatException>()));
      final r = await loop.run(prompt(200), maxOutputTokens: 4, stopRequested: () => false);
      expect(r.reusedPromptTokens, 0);
    });
  });

  group('chunk grid and reuse with control tokens', () {
    setUp(() {
      backend = chatBackend();
      loop = LlmGenerationLoop(backend, reusePromptPrefix: true);
    });

    /// The (start, length) of every decode of [prompt]; nothing is reused between calls.
    Future<List<(int, int)>> chunksOf(List<int> prompt) async {
      loop = LlmGenerationLoop(backend, reusePromptPrefix: false);
      backend.decodes.clear();
      await run(tokens(prompt));
      return [for (final d in backend.decodes) (d.start, d.tokens.length)];
    }

    List<(int, int)> chunksOfRun() => [for (final d in backend.decodes) (d.start, d.tokens.length)];

    test('a chunk starts at every control token and never exceeds the batch size', () async {
      // Chunks start at 0, 5 (control), 9 (control), then every 8 tokens.
      expect(await chunksOf([...seq(5), turnStart, ...seq(3, from: 2000), turnStart, ...seq(20, from: 3000)]),
          [(0, 5), (5, 4), (9, 8), (17, 8), (25, 5)]);
      expect([for (final d in backend.decodes) d.logitsForLast], [false, false, false, false, true]);
      // A control token exactly one batch after the previous start opens no empty chunk.
      expect(await chunksOf([...seq(8), turnEnd, ...seq(2)]), [(0, 8), (8, 3)]);
      // A control token at position 0 and consecutive ones.
      expect(await chunksOf([turnStart, turnStart, turnEnd, 1, 2]), [(0, 1), (1, 1), (2, 3)]);
      // A control token as the last token is a chunk of its own, decoded for its logits.
      expect(await chunksOf([...seq(3), turnEnd]), [(0, 3), (3, 1)]);
      expect(backend.decodes.last.logitsForLast, isTrue);
      // Without control tokens the grid is the aligned one.
      expect(await chunksOf(seq(20)), [(0, 8), (8, 8), (16, 4)]);
    });

    test('two prompts sharing a system part reuse it up to the control token that starts the next turn', () async {
      await run(tokens(chat(seq(30, from: 300))));
      backend.decodes.clear();
      // Position 25 is the middle of the aligned chunk [24, 32): the old grid keeps 24.
      final r = await run(tokens(chat(seq(30, from: 700))));
      expect(r.promptTokens, 58);
      expect(r.reusedPromptTokens, 25);
      expect(backend.truncations.last, 25);
      expect(chunksOfRun(), [(25, 8), (33, 8), (41, 8), (49, 8), (57, 1)]);
      expect(backend.decodes.first.tokens.first, turnStart);
    });

    test('the decodes a warm run makes from the kept position are the ones a cold run makes', () async {
      // The second user turn shares 0, 5, 13 and 30 tokens with the first one.
      for (final shared in [0, 5, 13, 30]) {
        final first = chat(seq(30, from: 300));
        final second = chat([...seq(shared, from: 300), ...seq(30, from: 700)]);

        backend = chatBackend();
        loop = LlmGenerationLoop(backend, reusePromptPrefix: true);
        await run(tokens(first));
        backend.decodes.clear();
        final warm = await run(tokens(second));

        final coldBackend = chatBackend();
        await LlmGenerationLoop(coldBackend, reusePromptPrefix: true)
            .run(tokens(second), maxOutputTokens: 100, stopRequested: () => false);

        List<(int, String, bool)> calls(FakeBackend b, int from) =>
            [for (final d in b.decodes) if (d.start >= from) (d.start, d.tokens.join(' '), d.logitsForLast)];

        expect(warm.reusedPromptTokens, greaterThanOrEqualTo(25), reason: 'shared $shared');
        expect(backend.decodes, isNotEmpty);
        expect(calls(backend, 0), calls(coldBackend, warm.reusedPromptTokens), reason: 'shared $shared');
        // The cold run really has a chunk starting where the warm run resumes.
        expect(coldBackend.decodes.map((d) => d.start), contains(warm.reusedPromptTokens));
      }
    });

    test('the same prompt twice reuses everything but the last chunk', () async {
      // 58 tokens end in a chunk of one (57, 1); 55 tokens end in a chunk of six (49, 6).
      for (final (userBody, lastStart, lastLength) in [(30, 57, 1), (27, 49, 6)]) {
        backend = chatBackend();
        loop = LlmGenerationLoop(backend, reusePromptPrefix: true);
        final prompt = tokens(chat(seq(userBody, from: 300)));
        await run(prompt);
        backend.decodes.clear();
        final r = await run(prompt);
        expect(r.reusedPromptTokens, lastStart, reason: 'user body $userBody');
        expect(backend.truncations.last, lastStart);
        expect([for (final d in backend.decodes) (d.start, d.tokens.length, d.logitsForLast)], [(lastStart, lastLength, true)]);
      }
    });

    test('a prompt stopped after some chunks leaves only those chunks to the next prompt', () async {
      final first = chat(seq(30, from: 300));
      // Chunks of the first prompt end at 8, 16, 23, 25, 33, … ; the stop comes after the fifth.
      var chunks = 0;
      await run(tokens(first), stop: () => ++chunks == 5);
      final again = await run(tokens(first));
      expect(again.reusedPromptTokens, 33);
      expect(backend.truncations.last, 33);

      // Stopped after the third chunk (23 tokens): 25, a boundary of the next prompt too, is not
      // in the memory.
      backend = chatBackend();
      loop = LlmGenerationLoop(backend, reusePromptPrefix: true);
      chunks = 0;
      await run(tokens(first), stop: () => ++chunks == 3);
      backend.decodes.clear();
      final next = await run(tokens([...first.sublist(0, 30), ...seq(20, from: 900)]));
      expect(next.reusedPromptTokens, 23);
      expect(chunksOfRun().first, (23, 2));
    });

    test('without control tokens only whole chunks of the shared prefix are kept', () async {
      backend = FakeBackend(batchSize: 8);
      loop = LlmGenerationLoop(backend, reusePromptPrefix: true);
      await run(tokens(seq(40)));
      backend.decodes.clear();
      // Shares 21 tokens, then differs: floor(21 / 8) * 8 = 16 are kept.
      final r = await run('${tokens(seq(21))} ${tokens(seq(30, from: 5000))}');
      expect(r.reusedPromptTokens, 16);
      expect(backend.truncations.last, 16);
      expect(chunksOfRun(), [(16, 8), (24, 8), (32, 8), (40, 8), (48, 3)]);
    });
  });

  group('readings of fixed prompt starts kept in files', () {
    late Directory dir;
    late List<String> warnings;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('loop_readings_test');
      warnings = [];
      backend = chatBackend();
    });
    tearDown(() => dir.deleteSync(recursive: true));

    PromptReadingStore store() => PromptReadingStore(root: dir.path, modelKey: 'fake-model', maxBytes: 1 << 20);

    /// The declared start of the prompts of [chat]: the system turn and the header of the user
    /// turn, 28 tokens. The user turn starts a chunk at position 25, so 25 tokens can be kept.
    String fixedStart({int systemBody = 20}) => tokens(chat(const [], systemBody: systemBody));

    LlmGenerationLoop loopOn(FakeBackend b, {bool withStore = true, int minTokens = 16, Set<String>? starts}) =>
        LlmGenerationLoop(b,
            reusePromptPrefix: true,
            readings: withStore ? store() : null,
            readingMinTokens: minTokens,
            onWarning: warnings.add)
          ..setFixedPromptStarts(starts ?? {fixedStart()});

    Future<LlmGenerationResult> ask(LlmGenerationLoop l, List<int> prompt, {bool Function()? stop}) =>
        l.run(tokens(prompt), maxOutputTokens: 100, stopRequested: stop ?? () => false);

    /// The same prompt on a new backend without any store: what a cold run does.
    Future<({FakeBackend backend, LlmGenerationResult result})> coldRun(List<int> prompt) async {
      final b = chatBackend()..replies = [1, 2, 3];
      final r = await ask(LlmGenerationLoop(b, reusePromptPrefix: true), prompt);
      return (backend: b, result: r);
    }

    List<(int, String, bool)> calls(FakeBackend b, {int from = 0}) =>
        [for (final d in b.decodes) if (d.start >= from) (d.start, d.tokens.join(' '), d.logitsForLast)];

    /// Every file under the store's directory, by name.
    List<String> filesKept() =>
        [for (final f in dir.listSync(recursive: true).whereType<File>()) f.path.split('/').last]..sort();

    final first = chat(seq(30, from: 300));
    final second = chat(seq(30, from: 700));
    final third = chat(seq(30, from: 800));
    final fixed = first.sublist(0, 25);

    test('a cold read saves the reading once, at the moment the memory holds exactly the fixed start', () async {
      backend.replies = [1, 2, 3];
      final r = await ask(loopOn(backend), first);
      final cold = await coldRun(first);

      expect(r.restoredPromptTokens, 0);
      expect(r.reusedPromptTokens, 0);
      expect(r.text, cold.result.text);
      final save = backend.saves.single;
      expect(save.tokens, fixed);
      expect(save.memory, fixed);
      // Right after the chunk that ends at 25: [0, 8) [8, 16) [16, 23) [23, 25).
      expect(save.decodesBefore, 4);
      expect(backend.restores, isEmpty);
      // The reading has its own name, and the read itself is the cold one.
      expect(filesKept(), ['${PromptReadingStore.tokensHash(fixed)}.reading']);
      expect(store().find(fixed), isNotNull);
      expect(calls(backend), calls(cold.backend));
      expect(warnings, isEmpty);
    });

    test('a new loop restores the reading and decodes from its end exactly as a cold run does', () async {
      await ask(loopOn(backend), first);

      final fresh = chatBackend()..replies = [1, 2, 3];
      final r = await ask(loopOn(fresh), second);
      final cold = await coldRun(second);

      expect(r.restoredPromptTokens, 25);
      expect(r.reusedPromptTokens, 25);
      expect(r.promptTokens, 58);
      expect(r.text, cold.result.text);
      expect(fresh.restores, [store().pathOf(fixed)]);
      expect(fresh.saves, isEmpty);
      // The memory is emptied before the file is read into it.
      expect(fresh.truncations.first, 0);
      // The same chunks, with the same tokens, as a cold run decodes from position 25 on.
      expect(calls(fresh), calls(cold.backend, from: 25));
      expect(cold.backend.decodes.map((d) => d.start), contains(25));
      expect(fresh.decodes.first.start, 25);
      expect(fresh.memory, cold.backend.memory);
      expect(warnings, isEmpty);
    });

    test('a loop that still has the fixed start in memory neither restores nor saves it again', () async {
      final l = loopOn(backend);
      await ask(l, first);
      final r = await ask(l, second);
      expect(r.reusedPromptTokens, 25);
      expect(r.restoredPromptTokens, 0);
      await ask(l, third);
      expect(backend.saves, hasLength(1));
      expect(backend.restores, isEmpty);
    });

    test('a restored reading is marked as used', () async {
      await ask(loopOn(backend), first);
      final file = File(store().pathOf(fixed))..setLastModifiedSync(DateTime.now().subtract(const Duration(days: 2)));
      await ask(loopOn(chatBackend()), second);
      expect(DateTime.now().difference(file.lastModifiedSync()), lessThan(const Duration(hours: 1)));
    });

    test('a reading is saved when the memory kept from the previous prompt ends exactly at the fixed start', () async {
      final l = loopOn(backend, starts: {});
      await ask(l, first);
      expect(backend.saves, isEmpty);

      l.setFixedPromptStarts({fixedStart()});
      final decodesBefore = backend.decodes.length;
      final r = await ask(l, second);
      expect(r.reusedPromptTokens, 25);
      expect(r.restoredPromptTokens, 0);
      final save = backend.saves.single;
      expect(save.tokens, fixed);
      expect(save.memory, fixed);
      // Before anything of this prompt is decoded.
      expect(save.decodesBefore, decodesBefore);
      expect(store().find(fixed), isNotNull);
    });

    test('a read that starts from a shorter kept prefix saves when it reaches the end of the fixed start', () async {
      // Shares the first two chunks (16 tokens) with the chat prompts and has no control token after.
      final other = [...first.sublist(0, 16), ...seq(40, from: 5000)];
      final l = loopOn(backend);
      await ask(l, other);
      expect(backend.saves, isEmpty);

      final decodesBefore = backend.decodes.length;
      final r = await ask(l, first);
      expect(r.reusedPromptTokens, 16);
      final save = backend.saves.single;
      expect(save.tokens, fixed);
      expect(save.memory, fixed);
      // After the chunks [16, 23) and [23, 25) of this prompt.
      expect(save.decodesBefore, decodesBefore + 2);
    });

    test('a reading in a file is preferred to a shorter prefix kept in memory', () async {
      await ask(loopOn(backend), first);

      final other = [...first.sublist(0, 16), ...seq(40, from: 5000)];
      final fresh = chatBackend();
      final l = loopOn(fresh);
      await ask(l, other);
      fresh.decodes.clear();
      final r = await ask(l, second);
      final cold = await coldRun(second);
      expect(r.restoredPromptTokens, 25);
      expect(r.reusedPromptTokens, 25);
      expect(calls(fresh), calls(cold.backend, from: 25).where((c) => c.$1 < 58).toList());
      expect(fresh.memory, second);
    });

    test('nothing is saved below the minimum length', () async {
      await ask(loopOn(backend, minTokens: 26), first);
      expect(backend.saves, isEmpty);
      expect(filesKept(), isEmpty);
      // 25 tokens are enough when 25 are asked for.
      final enough = chatBackend();
      await ask(loopOn(enough, minTokens: 25), first);
      expect(enough.saves, hasLength(1));
    });

    test('a reading shorter than the minimum length is not restored either', () async {
      await ask(loopOn(backend), first);
      final fresh = chatBackend();
      final r = await ask(loopOn(fresh, minTokens: 26), second);
      expect(fresh.restores, isEmpty);
      expect(r.restoredPromptTokens, 0);
    });

    test('nothing is saved when no start is declared, or when the prompt begins with none of them', () async {
      await ask(loopOn(backend, starts: {}), first);
      expect(backend.saves, isEmpty);

      final otherSystem = chatBackend();
      await ask(loopOn(otherSystem, starts: {fixedStart(systemBody: 21)}), first);
      expect(otherSystem.saves, isEmpty);
      expect(filesKept(), isEmpty);
    });

    test('nothing is saved when the tokens of the declared start are not the first tokens of the prompt', () async {
      // The prompt begins with this text, but its last number is cut: as tokens it ends with 10,
      // where the prompt has 104 (as when the end of a start joins the next word into one token).
      final declared = fixedStart();
      final cut = declared.substring(0, declared.length - 1);
      expect(tokens(first).startsWith(cut), isTrue);
      await ask(loopOn(backend, starts: {cut}), first);
      expect(backend.saves, isEmpty);
      expect(backend.restores, isEmpty);
      expect(filesKept(), isEmpty);
    });

    test('a declared start whose tokens do not match is not replaced by a shorter one that would', () async {
      final declared = fixedStart();
      final cut = declared.substring(0, declared.length - 1);
      // The system turn alone is declared too, and the prompt begins with it; the longest decides.
      await ask(loopOn(backend, starts: {cut, tokens(fixed)}), first);
      expect(backend.saves, isEmpty);
    });

    test('nothing is saved while the memory kept from the previous prompt reaches beyond the fixed start', () async {
      final l = loopOn(backend, starts: {});
      await ask(l, first);
      l.setFixedPromptStarts({fixedStart()});
      // The same prompt again keeps everything up to its last chunk: 57 tokens, beyond 25.
      final r = await ask(l, first);
      expect(r.reusedPromptTokens, 57);
      expect(backend.saves, isEmpty);
      expect(filesKept(), isEmpty);
    });

    test('without a store nothing is saved or restored, and no declared start is tokenized', () async {
      final l = loopOn(backend, withStore: false);
      await ask(l, first);
      await ask(l, second);
      expect(backend.saves, isEmpty);
      expect(backend.restores, isEmpty);
      expect(backend.tokenized, [tokens(first), tokens(second)]);
    });

    test('a declared start is tokenized once, however many prompts begin with it', () async {
      final l = loopOn(backend);
      await ask(l, first);
      await ask(l, second);
      await ask(l, third);
      expect(backend.tokenized.where((t) => t == fixedStart()), hasLength(1));
    });

    test('the longest declared start the prompt begins with decides how much is kept', () async {
      // The system turn alone (25 tokens), and the start with the first 8 tokens of the user text
      // (36 tokens; the last chunk start before its end is 33).
      final short = tokens(fixed);
      final long = tokens(first.sublist(0, 36));
      await ask(loopOn(backend, starts: {short, long}), first);
      expect(backend.saves.single.tokens, first.sublist(0, 33));

      // Another user text begins with the short one only.
      final other = chatBackend();
      await ask(loopOn(other, starts: {short, long}), second);
      expect(other.saves.single.tokens, fixed);
    });

    test('the last chunk is decoded also when the whole prompt is a declared start', () async {
      backend.replies = [1, 2, 3];
      final l = loopOn(backend, starts: {tokens(first)});
      await ask(l, first);
      // 58 tokens; the last chunk starts at 57.
      expect(backend.saves.single.tokens, first.sublist(0, 57));
      expect(backend.saves.single.memory, first.sublist(0, 57));

      final fresh = chatBackend()..replies = [1, 2, 3];
      final r = await ask(loopOn(fresh, starts: {tokens(first)}), first);
      final cold = await coldRun(first);
      expect(r.restoredPromptTokens, 57);
      expect(fresh.promptDecodes, isEmpty);
      expect(calls(fresh), calls(cold.backend, from: 57));
      expect(fresh.decodes.first.logitsForLast, isTrue);
      expect(r.text, cold.result.text);
    });

    test('a restore that fails deletes the file and the prompt is read cold', () async {
      await ask(loopOn(backend), first);
      expect(filesKept(), hasLength(1));

      final fresh = chatBackend()
        ..replies = [1, 2, 3]
        ..failRestore = true;
      final l = loopOn(fresh);
      final r = await ask(l, second);
      final cold = await coldRun(second);

      expect(fresh.restores, hasLength(1));
      expect(r.restoredPromptTokens, 0);
      expect(r.reusedPromptTokens, 0);
      expect(r.text, cold.result.text);
      // Exactly the decode calls of a run without a store.
      expect(calls(fresh), calls(cold.backend));
      expect(fresh.memory, cold.backend.memory);
      expect(filesKept(), isEmpty);
      // Not written again in the turn that found it damaged.
      expect(fresh.saves, isEmpty);
      expect(warnings.single, contains('restore'));

      // What the loop remembers is what the memory holds: the next prompt reuses the system part,
      // and keeps it in a file again.
      fresh.failRestore = false;
      final next = await ask(l, third);
      expect(next.reusedPromptTokens, 25);
      expect(next.restoredPromptTokens, 0);
      expect(fresh.saves.single.memory, fixed);
      expect(filesKept(), hasLength(1));
    });

    test('a file that holds other tokens is deleted and the prompt is read cold', () async {
      for (final stored in [
        [...fixed.sublist(0, 24), 4242],
        fixed.sublist(0, 23),
        [...fixed, 4242],
      ]) {
        // A whole file, sealed as the store seals them: only the tokens in it are wrong.
        store().save(fixed, (path) => File(path).writeAsStringSync('${tokens(stored)}\n'));
        warnings.clear();

        final fresh = chatBackend()..replies = [1, 2, 3];
        final r = await ask(loopOn(fresh), second);
        final cold = await coldRun(second);

        expect(fresh.restores, hasLength(1), reason: '$stored');
        expect(r.restoredPromptTokens, 0, reason: '$stored');
        expect(r.reusedPromptTokens, 0, reason: '$stored');
        expect(r.text, cold.result.text);
        expect(calls(fresh), calls(cold.backend), reason: '$stored');
        expect(fresh.memory, cold.backend.memory, reason: '$stored');
        expect(filesKept(), isEmpty, reason: '$stored');
        expect(fresh.saves, isEmpty, reason: '$stored');
        expect(warnings, hasLength(1), reason: '$stored');
      }
    });

    test('a file that is not whole is never given to the backend: it is deleted and the prompt is read cold', () async {
      final damages = <String, void Function(File)>{
        'cut in half': (f) => f.writeAsBytesSync(f.readAsBytesSync().sublist(0, f.lengthSync() ~/ 2)),
        'without its seal': (f) =>
            f.writeAsBytesSync(f.readAsBytesSync().sublist(0, f.lengthSync() - PromptReadingStore.sealBytes)),
        'one byte changed': (f) => f.writeAsBytesSync(f.readAsBytesSync()..[3] ^= 0x01),
        'zeros of the same length': (f) => f.writeAsBytesSync(List.filled(f.lengthSync(), 0)),
        'empty': (f) => f.writeAsBytesSync(const []),
      };
      for (final damage in damages.entries) {
        await ask(loopOn(chatBackend()), first);
        expect(store().isIntact(fixed), isTrue);
        damage.value(File(store().pathOf(fixed)));
        expect(store().find(fixed), isNotNull, reason: damage.key);
        warnings.clear();

        final fresh = chatBackend()..replies = [1, 2, 3];
        final l = loopOn(fresh);
        final r = await ask(l, second);
        final cold = await coldRun(second);

        expect(fresh.restores, isEmpty, reason: damage.key);
        expect(r.restoredPromptTokens, 0, reason: damage.key);
        expect(r.reusedPromptTokens, 0, reason: damage.key);
        expect(r.text, cold.result.text, reason: damage.key);
        expect(calls(fresh), calls(cold.backend), reason: damage.key);
        expect(fresh.memory, cold.backend.memory, reason: damage.key);
        expect(filesKept(), isEmpty, reason: damage.key);
        // Not written again in the turn that found it damaged.
        expect(fresh.saves, isEmpty, reason: damage.key);
        expect(warnings.single, contains('restore'), reason: damage.key);

        // The next prompt keeps the system part from memory and writes a whole reading again.
        final next = await ask(l, third);
        expect(next.reusedPromptTokens, 25, reason: damage.key);
        expect(fresh.saves.single.memory, fixed, reason: damage.key);
        expect(store().isIntact(fixed), isTrue, reason: damage.key);
        store().delete(fixed);
      }
    });

    test('a turn that fails after a restore deletes the reading it restored', () async {
      await ask(loopOn(backend), first);

      final fresh = chatBackend()..failDecodeAt = 0;
      final l = loopOn(fresh);
      await expectLater(ask(l, second), throwsA(isA<StateError>()));
      expect(fresh.restores, hasLength(1));
      expect(filesKept(), isEmpty);

      // The next prompt is read cold and kept again.
      fresh
        ..failDecodeAt = null
        ..decodes.clear();
      final r = await ask(l, second);
      expect(r.reusedPromptTokens, 0);
      expect(r.restoredPromptTokens, 0);
      expect(fresh.decodes.first.start, 0);
      expect(fresh.saves.single.memory, fixed);
    });

    test('a save that fails does not fail the turn and leaves no file', () async {
      backend
        ..replies = [1, 2, 3]
        ..failSave = true;
      final l = loopOn(backend);
      final r = await ask(l, first);
      final cold = await coldRun(first);

      expect(backend.saves, hasLength(1));
      expect(r.text, cold.result.text);
      expect(r.stopped, isFalse);
      expect(calls(backend), calls(cold.backend));
      expect(filesKept(), isEmpty);
      expect(warnings.single, contains('keep'));

      // The memory is untouched by the failed save: the next prompt reuses it, and saves then.
      backend.failSave = false;
      final next = await ask(l, second);
      expect(next.reusedPromptTokens, 25);
      expect(backend.saves, hasLength(2));
      expect(backend.saves.last.memory, fixed);
      expect(filesKept(), ['${PromptReadingStore.tokensHash(fixed)}.reading']);
    });

    test('a stop right after the chunk that completes the fixed start leaves a complete reading', () async {
      var chunks = 0;
      final r = await ask(loopOn(backend), first, stop: () => ++chunks == 4);
      expect(r.stopped, isTrue);
      expect(backend.saves.single.memory, fixed);

      final fresh = chatBackend();
      final again = await ask(loopOn(fresh), first);
      expect(again.restoredPromptTokens, 25);
    });

    test('nothing outside a declared start is ever passed to saveReading', () async {
      final declared = {fixedStart(), fixedStart(systemBody: 30)};
      final allowed = [for (final s in declared) backend.tokenize(s)];
      // User texts that share nothing, share more than a chunk, repeat, and follow another system text.
      final prompts = [
        first,
        second,
        chat([...seq(20, from: 300), ...seq(10, from: 900)]),
        first,
        first,
        chat(seq(30, from: 300), systemBody: 30),
        chat(seq(5, from: 950), systemBody: 30),
        [...first.sublist(0, 16), ...seq(40, from: 5000)],
        third,
        chat(seq(30, from: 300), systemBody: 12),
      ];
      final backends = <FakeBackend>[];
      // One loop for all prompts, a new loop for every prompt, and a loop whose turns are stopped.
      final one = chatBackend();
      backends.add(one);
      final oneLoop = loopOn(one, starts: declared);
      for (final p in prompts) {
        await ask(oneLoop, p);
      }
      for (final p in prompts) {
        final b = chatBackend();
        backends.add(b);
        await ask(loopOn(b, starts: declared), p);
      }
      dir.listSync().forEach((e) => e.deleteSync(recursive: true));
      final stopped = chatBackend();
      backends.add(stopped);
      final stoppedLoop = loopOn(stopped, starts: declared);
      for (var i = 0; i < prompts.length; i++) {
        var chunks = 0;
        await ask(stoppedLoop, prompts[i], stop: () => ++chunks == 2 + i % 4);
      }

      final saves = [for (final b in backends) ...b.saves];
      expect(saves, isNotEmpty);
      for (final save in saves) {
        final within = allowed.any((start) =>
            save.tokens.length <= start.length && tokens(start.sublist(0, save.tokens.length)) == tokens(save.tokens));
        expect(within, isTrue, reason: 'saved ${save.tokens}');
        // The file holds exactly what the memory held, and that is the declared tokens alone.
        expect(save.memory, save.tokens);
        // No token of a user text (300 and above, below the control tokens).
        expect(save.tokens.where((t) => t >= 300 && t < 9000), isEmpty);
      }
    });
  });

  group('a model whose memory cannot be cut back', () {
    late Directory dir;
    late List<String> warnings;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('loop_refusal_test');
      warnings = [];
    });
    tearDown(() => dir.deleteSync(recursive: true));

    PromptReadingStore store() => PromptReadingStore(root: dir.path, modelKey: 'fake-model', maxBytes: 1 << 20);

    LlmGenerationLoop loopWithStore(FakeBackend b) => LlmGenerationLoop(b,
        reusePromptPrefix: true, readings: store(), readingMinTokens: 16, onWarning: warnings.add)
      ..setFixedPromptStarts({tokens(chat(const []))});

    Future<LlmGenerationResult> ask(LlmGenerationLoop l, List<int> p) =>
        l.run(tokens(p), maxOutputTokens: 100, stopRequested: () => false);

    List<(int, String, bool)> calls(FakeBackend b, {int from = 0}) =>
        [for (final d in b.decodes) if (d.start >= from) (d.start, d.tokens.join(' '), d.logitsForLast)];

    Future<({FakeBackend backend, LlmGenerationResult result})> coldRun(FakeBackend b, String p) async {
      b.replies = [1, 2, 3];
      final r = await LlmGenerationLoop(b, reusePromptPrefix: true)
          .run(p, maxOutputTokens: 100, stopRequested: () => false);
      return (backend: b, result: r);
    }

    final first = chat(seq(30, from: 300));
    final second = chat(seq(30, from: 700));
    final fixed = first.sublist(0, 25);

    test('without a store a prompt that would reuse a prefix is read from position 0, with the cold reply', () async {
      backend.refusesCuts = true;
      backend.replies = [1, 2, 3];
      await run(prompt(200));
      backend.decodes.clear();
      backend.sampled = 0;
      final next = '${prompt(130)} ${prompt(170, from: 5000)}';
      final r = await run(next);
      final cold = await coldRun(FakeBackend(), next);

      expect(r.reusedPromptTokens, 0);
      expect(r.restoredPromptTokens, 0);
      expect([for (final d in backend.promptDecodes) (d.start, d.tokens.length)], [(0, 64), (64, 64), (128, 64), (192, 64), (256, 44)]);
      expect(calls(backend), calls(cold.backend));
      expect(r.text, cold.result.text);
      expect(backend.memory.take(300), [...prompt(130).split(' ').map(int.parse), ...prompt(170, from: 5000).split(' ').map(int.parse)]);
    });

    test('without a store the same prompt twice gives the same reply, the second read from 0', () async {
      backend.refusesCuts = true;
      backend.replies = [1, 2, 3];
      final a = await run(prompt(200));
      backend.sampled = 0;
      final b = await run(prompt(200));

      expect(b.reusedPromptTokens, 0);
      expect(b.text, a.text);
      expect(backend.promptDecodes.skip(4).map((d) => d.start), [0, 64, 128, 192]);
    });

    test('with a store the kept reading of the fixed start is restored and only what follows is decoded', () async {
      final b = chatBackend()..refusesCuts = true;
      final l = loopWithStore(b);
      await ask(l, first);
      expect(b.saves.single.tokens, fixed);
      b.decodes.clear();
      b.restores.clear();
      b.replies = [1, 2, 3];
      b.sampled = 0;
      final r = await ask(l, second);
      final cold = await coldRun(chatBackend(), tokens(second));

      expect(b.restores, hasLength(1));
      expect(r.restoredPromptTokens, 25);
      expect(r.reusedPromptTokens, 25);
      expect(r.text, cold.result.text);
      expect(calls(b), calls(cold.backend, from: 25));
      expect(b.memory.take(second.length), second);
      expect(warnings, isEmpty);
    });

    test('with a store a kept reading that cannot be restored is reported and deleted, and the prompt is read from 0', () async {
      final b = chatBackend()..refusesCuts = true;
      final l = loopWithStore(b);
      await ask(l, first);
      b.decodes.clear();
      b.failRestore = true;
      b.replies = [1, 2, 3];
      b.sampled = 0;
      final r = await ask(l, second);
      final cold = await coldRun(chatBackend(), tokens(second));

      expect(r.restoredPromptTokens, 0);
      expect(r.reusedPromptTokens, 0);
      expect(warnings.single, contains('restore'));
      expect(dir.listSync(recursive: true).whereType<File>(), isEmpty);
      expect(calls(b), calls(cold.backend));
      expect(r.text, cold.result.text);
      expect(b.memory, cold.backend.memory);
    });

    test('with a store and no kept reading the cold read saves the fixed start as a first prompt does', () async {
      final b = chatBackend()
        ..refusesCuts = true
        ..failSave = true;
      final l = loopWithStore(b);
      await ask(l, first);
      expect(dir.listSync(recursive: true).whereType<File>(), isEmpty);
      b.failSave = false;
      b.saves.clear();
      b.decodes.clear();
      final r = await ask(l, second);

      expect(r.reusedPromptTokens, 0);
      expect(b.saves.single.memory, fixed);
      expect(b.memory.take(second.length), second);
    });

    test('a cut at the end of the memory is not a refusal: the kept prefix is reused', () async {
      backend.refusesCuts = true;
      await run(prompt(192));
      backend.decodes.clear();
      expect(backend.memory, hasLength(192));
      final r = await run('${prompt(192)} ${prompt(20, from: 5000)}');

      expect(r.reusedPromptTokens, 192);
      expect([for (final d in backend.promptDecodes) (d.start, d.tokens.length)], [(192, 20)]);
    });
  });

  group('writing', () {
    test('generation ends at an end-of-generation token, which is not part of the text', () async {
      backend.replies = [1, 2, 3];
      final r = await run(prompt(10), cap: 10);
      expect(r.text, 't1t2t3');
      expect(r.outputTokens, 3);
      expect(r.hitOutputCap, isFalse);
      expect(r.stopped, isFalse);
      // Each generated token is decoded at the next position, with logits.
      final writes = backend.decodes.skip(1).toList();
      expect([for (final d in writes) (d.tokens.single, d.start, d.logitsForLast)], [(1, 10, true), (2, 11, true), (3, 12, true)]);
    });

    test('the output cap ends generation with at most the cap of tokens', () async {
      backend.replies = List.filled(50, 5);
      final r = await run(prompt(10), cap: 3);
      expect(r.outputTokens, 3);
      expect(r.text, 't5t5t5');
      expect(r.hitOutputCap, isTrue);
    });

    test('a reply that ends exactly at the cap is not reported as capped', () async {
      backend.replies = [1, 2, 3];
      final r = await run(prompt(10), cap: 3);
      expect(r.outputTokens, 3);
      expect(r.hitOutputCap, isFalse);
    });

    test('a character split across two tokens is decoded once the bytes are joined', () async {
      backend.bytesOf[1] = [0x63, 0x61, 0x66, 0xC3];
      backend.bytesOf[2] = [0xA9];
      backend.replies = [1, 2];
      expect((await run(prompt(4))).text, 'café');
    });

    test('control tokens that render no bytes still count as output tokens', () async {
      backend.bytesOf[9] = [];
      backend.replies = [9, 1];
      final r = await run(prompt(4));
      expect(r.text, 't1');
      expect(r.outputTokens, 2);
    });
  });

  group('stop', () {
    test('a stop after a prompt chunk ends the prompt without sampling', () async {
      final r = await run(prompt(300), stop: () => backend.decodes.isNotEmpty);
      expect(r.stopped, isTrue);
      expect(r.outputTokens, 0);
      expect(r.text, isEmpty);
      expect(backend.decodes.length, 1);
      expect(backend.sampled, 0);
    });

    test('a stop while writing ends after the token in progress', () async {
      backend.replies = List.filled(50, 5);
      final r = await run(prompt(10), stop: () => backend.sampled == 2);
      expect(r.stopped, isTrue);
      expect(r.outputTokens, 2);
      expect(r.hitOutputCap, isFalse);
    });

    test('the loop returns to the event loop between chunks so a stop sent by a timer is honoured', () async {
      var stop = false;
      // Runs only if the loop yields; a synchronous loop would read all 20 chunks.
      Timer.run(() => stop = true);
      final r = await run(prompt(64 * 20), cap: 10, stop: () => stop);
      expect(r.stopped, isTrue);
      expect(backend.decodes.length, lessThan(20));
    });

    test('the loop returns to the event loop between generated tokens', () async {
      var stop = false;
      backend.replies = List.filled(1000, 5);
      final r = await run(prompt(10), cap: 1000, stop: () {
        if (backend.sampled == 1) Timer.run(() => stop = true);
        return stop;
      });
      expect(r.stopped, isTrue);
      expect(r.outputTokens, lessThan(1000));
    });
  });

  test('the figures count prompt, reused and output tokens', () async {
    backend.replies = [1, 2];
    final r = await run(prompt(70));
    expect(r.promptTokens, 70);
    expect(r.reusedPromptTokens, 0);
    expect(r.outputTokens, 2);
    expect(r.readMs, greaterThanOrEqualTo(0));
    expect(r.writeMs, greaterThanOrEqualTo(0));
  });
}

/// A backend whose sampler rejects every grammar, as llama.cpp does with one that does not parse.
class _GrammarFailingBackend extends FakeBackend {
  @override
  void startSampler({String? grammar}) {
    if (grammar != null) throw const FormatException('llama.cpp could not parse the grammar.');
    super.startSampler(grammar: grammar);
  }
}
