import 'dart:io';

import 'package:eudaemonia/features/ai_processing/llama_isolate_engine.dart';
import 'package:eudaemonia/features/ai_processing/llm_service.dart';
import 'package:eudaemonia/features/synthesis/domain/checklist_prompts.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/subject_prompts.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_engine.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_prompts.dart';
import 'package:flutter_test/flutter_test.dart';

// Drives the real llama.cpp library through the worker isolate, the backend and the loop.
// Run on the Mac with a host build of the pinned commit and a ChatML model, for example:
//   EUDAEMONIA_LLAMA_LIB=<build>/bin/libllama.dylib EUDAEMONIA_LLAMA_MODEL=models/qwen2.5-1.5b.gguf \
//     flutter test test/native/llama_native_host_test.dart
final String? _library = Platform.environment['EUDAEMONIA_LLAMA_LIB'];
final String? _model = Platform.environment['EUDAEMONIA_LLAMA_MODEL'];
final String? _skip = _library == null || _model == null
    ? 'Set EUDAEMONIA_LLAMA_LIB (a host build of libllama) and EUDAEMONIA_LLAMA_MODEL (a ChatML GGUF) '
        'to run the native host test.'
    : null;

String chatml(String system, String user) =>
    '<|im_start|>system\n$system<|im_end|>\n<|im_start|>user\n$user<|im_end|>\n<|im_start|>assistant\n';

const String _shortPrompt = 'Name three colours of a rainbow, separated by commas, and nothing else.';

/// A system text of a few hundred tokens shared by prompts A and B.
final String _sharedSystem = [
  'You answer questions about a small town called Lindholm.',
  for (var i = 1; i <= 12; i++)
    'Fact $i: the street number $i of Lindholm has ${i * 3} houses, a bakery that opens at ${5 + i % 4} '
        "o'clock and a park with ${i + 2} benches.",
  'Answer in one short sentence.',
].join('\n');

/// Over 600 tokens.
final String _longPrompt = chatml(
  [for (var i = 0; i < 40; i++) 'Paragraph $i: the quick brown fox jumps over the lazy dog near the river bank.'].join('\n'),
  'Summarise the paragraphs.',
);

const Duration _turnTimeout = Duration(minutes: 2);

void main() {
  group('NativeLlamaBackend through LlamaIsolateEngine (host)', skip: _skip, () {
    late LlamaIsolateEngine engine;

    Future<LlamaIsolateEngine> load({bool reuse = true}) async {
      final e = LlamaIsolateEngine(LLMConfig(kvCacheMaxSize: 4096, reusePromptPrefix: reuse), null, _library!);
      await e.load(_model!);
      return e;
    }

    Future<LlmPromptCompletion> ask(LlamaIsolateEngine e, String prompt, {int cap = 256, String? grammar}) async {
      final session = await e.sendPrompt(prompt, maxOutputTokens: cap, grammar: grammar);
      return session.completion.timeout(_turnTimeout);
    }

    setUp(() async => engine = await load());
    tearDown(() async => engine.dispose());

    test('a short prompt generates text and ends by itself before the cap', () async {
      final service = LLMService(
          config: const LLMConfig(kvCacheMaxSize: 4096),
          engineFactory: () => LlamaIsolateEngine(const LLMConfig(kvCacheMaxSize: 4096), null, _library!));
      await service.initialize(_model!);
      try {
        final g = await service.generate(chatml('You are a helpful assistant.', _shortPrompt), maxOutputTokens: 256);
        // ignore: avoid_print
        print('short: "${g.text}" (${g.promptTokens} prompt, ${g.outputTokens} output, read ${g.readMs} ms, '
            'write ${g.writeMs} ms, threads ${g.readingThreads}/${g.writingThreads}, cores ${g.allowedCores})');
        expect(g.text, isNotEmpty);
        expect(g.hitOutputCap, isFalse);
        expect(g.outputTokens, lessThan(256));
        expect(g.promptTokens, greaterThan(10));
      } finally {
        await service.dispose();
      }
    }, timeout: const Timeout(Duration(minutes: 5)));

    test('the same prompt again reuses its memory and returns the identical text', () async {
      // Longer than one chunk, so its fixed start is reused and the last chunk is read again.
      final prompt = chatml(_sharedSystem, 'How many benches are in the park on street number 9?');
      final cold = await ask(engine, prompt);
      final warm = await ask(engine, prompt);
      // ignore: avoid_print
      print('repeat: ${cold.promptTokens} prompt tokens, reused ${cold.reusedPromptTokens} then '
          '${warm.reusedPromptTokens}; read ${cold.readMs} then ${warm.readMs} ms');
      expect(cold.reusedPromptTokens, 0);
      expect(warm.reusedPromptTokens, greaterThan(0));
      expect(warm.reusedPromptTokens, lessThan(warm.promptTokens));
      expect(warm.text, cold.text);
    }, timeout: const Timeout(Duration(minutes: 5)));

    test('a prompt sharing a long prefix gives the same text with reuse as on a fresh backend without', () async {
      final a = chatml(_sharedSystem, 'How many houses are on street number 4?');
      final b = chatml(_sharedSystem, 'When does the bakery on street number 7 open?');
      await ask(engine, a);
      final reused = await ask(engine, b);
      await engine.dispose();

      engine = await load(reuse: false);
      final fresh = await ask(engine, b);
      // ignore: avoid_print
      print('shared prefix: B has ${reused.promptTokens} tokens, ${reused.reusedPromptTokens} reused after A; '
          'read ${reused.readMs} ms against ${fresh.readMs} ms fresh; "${reused.text}"');
      expect(reused.reusedPromptTokens, greaterThanOrEqualTo(64));
      expect(fresh.reusedPromptTokens, 0);
      expect(reused.text, fresh.text);
    }, timeout: const Timeout(Duration(minutes: 5)));

    test('a grammar-bound organise reply always parses, also within the organise budget', () async {
      const thoughts = [
        'Ask Priya to move the design review to Thursday.',
        'Buy oat milk and batteries on the way home.',
        'Felt calm after the long walk this morning.',
      ];
      final prompt = buildOrganisePrompt(thoughts);
      final grammar = buildOrganiseGrammar(thoughts.length, defaultFolders);
      for (final cap in [256, organiseOutputBudget(thoughts.length)]) {
        final reply = await ask(engine, prompt, cap: cap, grammar: grammar);
        // ignore: avoid_print
        print('organise (cap $cap): ${reply.text.replaceAll('\n', ' | ')} (${reply.outputTokens} tokens)');
        expect(reply.hitOutputCap, isFalse, reason: 'cap $cap');
        expect(parseOrganiseReply(reply.text, thoughts.length, defaultFolders), isNotNull, reason: reply.text);
      }
    }, timeout: const Timeout(Duration(minutes: 5)));

    test('a stop during reading of a long prompt completes as stopped without generating', () async {
      final session = await engine.sendPrompt(_longPrompt, maxOutputTokens: 64);
      final watch = Stopwatch()..start();
      await session.stop();
      final stopped = await session.completion.timeout(_turnTimeout);
      final stopMs = watch.elapsedMilliseconds;
      expect(stopped.stopped, isTrue);
      expect(stopped.outputTokens, 0);
      expect(stopped.text, isEmpty);
      expect(stopped.promptTokens, greaterThanOrEqualTo(600));

      // The chunks decoded before the stop are what the next run of the prompt reuses.
      final full = await ask(engine, _longPrompt, cap: 1);
      // ignore: avoid_print
      print('stop: ${stopped.promptTokens} prompt tokens, stopped after $stopMs ms with ${full.reusedPromptTokens} '
          'tokens decoded; full read of the rest ${full.readMs} ms');
      expect(full.reusedPromptTokens, inInclusiveRange(64, 128));
    }, timeout: const Timeout(Duration(minutes: 5)));

    test('dispose then a second load works', () async {
      final prompt = chatml('You are a helpful assistant.', _shortPrompt);
      final first = await ask(engine, prompt);
      await engine.dispose();
      engine = await load();
      final second = await ask(engine, prompt);
      expect(second.reusedPromptTokens, 0);
      expect(second.text, first.text);
    }, timeout: const Timeout(Duration(minutes: 5)));
  });

  // The model's reading of a declared fixed prompt start, kept in a file by one backend and
  // restored by another (user decision 2026-12-07; IMPLEMENTATION.md 4.D).
  group('readings of fixed prompt starts kept in files (host)', skip: _skip, () {
    late Directory dir;
    final engines = <LlamaIsolateEngine>[];

    setUp(() => dir = Directory.systemTemp.createTempSync('llama_readings_host_test'));
    tearDown(() async {
      for (final e in engines) {
        await e.dispose();
      }
      engines.clear();
      dir.deleteSync(recursive: true);
    });

    /// A new backend and loop over the same store, with the shared system text declared as fixed.
    Future<LlamaIsolateEngine> load({bool readings = true}) async {
      final config = LLMConfig(
        kvCacheMaxSize: 4096,
        promptReadingsDirectory: readings ? dir.path : null,
        promptReadingsBuildTag: 'host-test',
      );
      final e = LlamaIsolateEngine(config, null, _library!);
      engines.add(e);
      await e.load(_model!);
      e.setFixedPromptStarts({chatPromptStart(ChatFormat.chatml, _sharedSystem)});
      return e;
    }

    Future<LlmPromptCompletion> ask(LlamaIsolateEngine e, String prompt) async {
      final session = await e.sendPrompt(prompt, maxOutputTokens: 256);
      return session.completion.timeout(_turnTimeout);
    }

    List<File> readingFiles() => dir.listSync(recursive: true).whereType<File>().toList();

    final promptA = chatml(_sharedSystem, 'How many benches are in the park on street number 9?');
    final promptB = chatml(_sharedSystem, 'When does the bakery on street number 7 open?');

    // TASK-151 (Round 8, answer r8-07): what `SynthesisRunner.prepareReadings` asks for, with the real
    // library: one token for each start of `SynthesisEngine.promptStartsOfAnOrdinaryRun` (not every fixed
    // start: reading all 13 of the shipped profile filled the store's limit, which deleted the readings a
    // run needs first), then a new backend's real prompts go on from the kept readings.
    test('one token asked for each start of an ordinary run keeps the readings a later run restores', () async {
      const profile = SynthesisModelProfile.qwen3_4b;
      final synthesis = SynthesisEngine(
        generate: (prompt, maxTokens, {grammar}) async => (text: '', hitOutputCap: false),
        profile: profile,
        folders: defaultFolders,
      );
      final reading = synthesis.promptStartsOfAnOrdinaryRun();
      final declared = synthesis.fixedPromptStarts();
      expect(reading, hasLength(4));
      expect(declared.length, greaterThan(reading.length));
      expect(declared.containsAll(reading), isTrue);

      // The store's own defaults: 600 MiB for the readings of every start together (400 MiB until 2026-12-12).
      const minTokens = 200;
      final config = LLMConfig(kvCacheMaxSize: 4096, promptReadingsDirectory: dir.path, promptReadingsBuildTag: 'host-test');
      expect(config.promptReadingMinTokens, minTokens);
      Future<LlamaIsolateEngine> loadWith(Set<String> fixed) async {
        final e = LlamaIsolateEngine(config, null, _library!);
        engines.add(e);
        await e.load(_model!);
        e.setFixedPromptStarts(fixed);
        return e;
      }

      // The preparation: each start, in the order it is read, with the smallest user turn, one token.
      final preparing = await loadWith(declared);
      String turn(String start) => start + chatPromptEnd(profile.chatFormat, 'Thoughts:\n1. Ready.');
      // What follows a start in these prompts, in tokens: an empty system text leaves only a few tokens of start.
      final emptyStart = chatPromptStart(profile.chatFormat, '');
      final tail = (await (await preparing.sendPrompt(turn(emptyStart), maxOutputTokens: 1)).completion.timeout(_turnTimeout))
          .promptTokens;
      final startTokens = <int>[];
      final filesAfter = <int>[];
      for (final start in reading) {
        final session = await preparing.sendPrompt(turn(start), maxOutputTokens: 1);
        final done = await session.completion.timeout(_turnTimeout);
        expect(done.restoredPromptTokens, 0, reason: 'nothing was kept before');
        startTokens.add(done.promptTokens - tail);
        filesAfter.add(readingFiles().length);
      }
      await preparing.dispose();
      final withReading = startTokens.where((t) => t >= minTokens).length;
      // Not a count that depends on a few tokens either way.
      expect(startTokens.every((t) => (t - minTokens).abs() > 20), isTrue, reason: '$startTokens');
      final kept = readingFiles();
      final keptBytes = kept.fold<int>(0, (sum, f) => sum + f.lengthSync());
      expect(kept.length, withReading, reason: 'files after each start: $filesAfter, tokens of the starts: $startTokens');
      expect(keptBytes, lessThanOrEqualTo(config.promptReadingsMaxBytes));

      // A run afterwards, in a new backend: the real prompts of an ordinary run each restore their start.
      final running = await loadWith(declared);
      const thought = 'Buy milk tomorrow and call the plumber about the tap.';
      final prompts = {
        'journal': buildStyleWritePrompt(['I felt quite low today and I do not know why.'], noteStyleById('journal'),
            format: profile.chatFormat),
        'folder': buildNoteFolderPrompt([thought], folders: defaultFolders, format: profile.chatFormat),
        'same matter': buildSameMatterPrompt(['Buy bread.'], thought, format: profile.chatFormat),
        'organised': buildChecklistWritePrompt([thought], format: profile.chatFormat),
      };
      final restored = <String, int>{};
      for (final entry in prompts.entries) {
        expect(reading.any(entry.value.startsWith), isTrue, reason: '${entry.key} begins with a start that is read');
        final session = await running.sendPrompt(entry.value, maxOutputTokens: 8);
        final done = await session.completion.timeout(_turnTimeout);
        restored[entry.key] = done.restoredPromptTokens;
      }
      expect(readingFiles().length, kept.length, reason: 'the run made no reading of its own');
      // The two readings a run needs first are there, and are restored.
      expect(restored['organised'], greaterThanOrEqualTo(minTokens), reason: '$restored');
      expect(restored['journal'], greaterThanOrEqualTo(minTokens), reason: '$restored');
      // ignore: avoid_print
      print('preparation: ${reading.length} starts of ${declared.length} fixed starts read, tokens $startTokens, '
          '$withReading readings kept (${(keptBytes / 1e6).toStringAsFixed(0)} MB of '
          '${(config.promptReadingsMaxBytes / 1e6).toStringAsFixed(0)} MB), files after each start $filesAfter; '
          'a later run restored $restored tokens');
    }, timeout: const Timeout(Duration(minutes: 20)));

    test('a prompt read cold, then by a new backend from the kept reading: the same reply', () async {
      // What a backend without any store replies: the reference for both prompts.
      final plain = await load(readings: false);
      final referenceA = await ask(plain, promptA);
      final referenceB = await ask(plain, promptB);
      await plain.dispose();
      // The system part, as the in-memory reuse of the second prompt measures it.
      final fixedTokens = referenceB.reusedPromptTokens;
      expect(fixedTokens, greaterThanOrEqualTo(200));

      // Cold, with an empty store: the reading is saved.
      final first = await load();
      expect(readingFiles(), isEmpty);
      final cold = await ask(first, promptA);
      expect(cold.restoredPromptTokens, 0);
      expect(cold.reusedPromptTokens, 0);
      expect(cold.text, referenceA.text);
      final files = readingFiles();
      expect(files, hasLength(1));
      expect(files.single.path, endsWith('.reading'));
      final bytes = files.single.lengthSync();
      // The same backend goes on from its memory, not from the file.
      final warm = await ask(first, promptB);
      expect(warm.reusedPromptTokens, fixedTokens);
      expect(warm.restoredPromptTokens, 0);
      expect(warm.text, referenceB.text);
      await first.dispose();

      // A new backend and loop with the same store: both prompts, each restored from the file.
      final second = await load();
      final restoredA = await ask(second, promptA);
      expect(restoredA.restoredPromptTokens, fixedTokens);
      expect(restoredA.reusedPromptTokens, fixedTokens);
      expect(restoredA.promptTokens, cold.promptTokens);
      expect(restoredA.text, referenceA.text);
      await second.dispose();

      final third = await load();
      final restoredB = await ask(third, promptB);
      expect(restoredB.restoredPromptTokens, fixedTokens);
      expect(restoredB.text, referenceB.text);
      expect(readingFiles(), hasLength(1));

      // ignore: avoid_print
      print('kept reading: $fixedTokens of ${cold.promptTokens} prompt tokens in a file of $bytes bytes '
          '(${(bytes / fixedTokens / 1024).toStringAsFixed(1)} KB per token); read ${cold.readMs} ms cold, '
          '${restoredA.readMs} ms and ${restoredB.readMs} ms restored; "${restoredA.text}"');
    }, timeout: const Timeout(Duration(minutes: 10)));

    test('a file cut short is deleted and the prompt is read cold, with the same reply', () async {
      final first = await load();
      final cold = await ask(first, promptA);
      await first.dispose();
      final file = readingFiles().single;
      final whole = file.lengthSync();
      // As after a write the system cut off: the first half of the file.
      file.writeAsBytesSync(file.readAsBytesSync().sublist(0, whole ~/ 2));

      final second = await load();
      final again = await ask(second, promptA);
      expect(again.restoredPromptTokens, 0);
      expect(again.reusedPromptTokens, 0);
      expect(again.text, cold.text);
      expect(readingFiles(), isEmpty);

      // The next prompt keeps the system part from memory and writes the file again, complete.
      final next = await ask(second, promptB);
      expect(next.reusedPromptTokens, greaterThanOrEqualTo(200));
      expect(readingFiles().single.lengthSync(), whole);
      // ignore: avoid_print
      print('damaged reading: a file of ${whole ~/ 2} of $whole bytes was deleted, the prompt read cold in '
          '${again.readMs} ms and the reading written again');
    }, timeout: const Timeout(Duration(minutes: 10)));

    test('a file that is no reading at all is deleted and the prompt is read cold', () async {
      final first = await load();
      final cold = await ask(first, promptA);
      await first.dispose();
      final file = readingFiles().single;
      file.writeAsStringSync('not a reading');

      final second = await load();
      final again = await ask(second, promptA);
      expect(again.restoredPromptTokens, 0);
      expect(again.text, cold.text);
      expect(readingFiles(), isEmpty);
    }, timeout: const Timeout(Duration(minutes: 10)));

    // Holds for every model. One whose memory can be cut back reuses the shared start in memory;
    // one whose memory cannot (recurrent state, for example the `qwen35` architecture) goes on from
    // the kept reading of the fixed start, or reads the prompt cold when there is no store.
    test('a later prompt gives the reply of a fresh backend, with and without a store, whether or not the memory can be cut back',
        () async {
      Future<String> fresh(String prompt) async {
        final e = await load(readings: false);
        final done = await ask(e, prompt);
        expect(done.reusedPromptTokens, 0);
        await e.dispose();
        return done.text;
      }

      final freshA = await fresh(promptA);
      final freshB = await fresh(promptB);

      // Without a store: a later prompt reuses the memory or is read cold.
      final plain = await load(readings: false);
      expect((await ask(plain, promptA)).text, freshA);
      final plainB = await ask(plain, promptB);
      expect(plainB.text, freshB);
      expect((await ask(plain, promptB)).text, freshB);
      await plain.dispose();

      // With a store: the first prompt keeps the reading of the fixed start; a later prompt reuses
      // the memory or restores that reading. Either way the fixed start is not read a second time.
      final kept = await load();
      final first = await ask(kept, promptA);
      expect(first.text, freshA);
      expect(readingFiles(), hasLength(1));
      final second = await ask(kept, promptB);
      expect(second.text, freshB);
      expect(second.reusedPromptTokens, greaterThanOrEqualTo(200));
      final again = await ask(kept, promptB);
      expect(again.text, freshB);
      expect(again.reusedPromptTokens, greaterThanOrEqualTo(200));
      expect(readingFiles(), hasLength(1));

      // ignore: avoid_print
      print('later prompts: without a store reused ${plainB.reusedPromptTokens} of ${plainB.promptTokens} tokens '
          '(read ${plainB.readMs} ms); with a store reused ${second.reusedPromptTokens}, of which restored from the file '
          '${second.restoredPromptTokens} (read ${second.readMs} ms), then ${again.reusedPromptTokens} and '
          '${again.restoredPromptTokens} (read ${again.readMs} ms)');
    }, timeout: const Timeout(Duration(minutes: 20)));
  });
}
