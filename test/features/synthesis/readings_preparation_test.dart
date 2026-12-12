import 'dart:async';

import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/ai_processing/cpu_wake_lock.dart';
import 'package:eudaemonia/features/ai_processing/llm_service.dart';
import 'package:eudaemonia/features/ai_processing/model_lifecycle_manager.dart';
import 'package:eudaemonia/features/ai_processing/model_residency_arbiter.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_run_history.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_session_store.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_engine.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_prompts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'synthesis_runner_test.dart'
    show
        FakeCpuWakeLock,
        FakeEngine,
        FakeSTTService,
        MemoryFolderStore,
        RecordingLogger,
        RecordingNotesRepository,
        defaultReply,
        until;

final _t0 = DateTime(2026, 12, 12, 9);

/// The shipped 4B: files by subject and writes the checklist form, so it has the most instruction texts.
final SynthesisModelProfile _profile = SynthesisModelProfile.qwen3_4b;

/// A [FakeEngine] that also keeps how many tokens each prompt was allowed to write.
class _CountingEngine extends FakeEngine {
  final List<int> maxOutputTokens = [];

  _CountingEngine(super.log, super.responder);

  @override
  Future<LlmPromptSession> sendPrompt(String prompt, {required int maxOutputTokens, String? grammar}) {
    this.maxOutputTokens.add(maxOutputTokens);
    return super.sendPrompt(prompt, maxOutputTokens: maxOutputTokens, grammar: grammar);
  }
}

void main() {
  late List<String> log;
  late RecordingNotesRepository notes;
  late SynthesisSessionStore store;
  late FakeSTTService stt;
  late ModelResidencyArbiter arbiter;
  late ModelLifecycleManager lifecycle;
  late _CountingEngine engine;
  late LLMService llm;
  late bool captureActive;
  late List<bool> runningChanges;
  SynthesisModelProfile? activeProfile;
  ProviderContainer? container;

  setUp(() {
    log = [];
    notes = RecordingNotesRepository();
    store = SynthesisSessionStore();
    stt = FakeSTTService(log);
    arbiter = ModelResidencyArbiter();
    lifecycle = ModelLifecycleManager(stt, modelsDirResolver: () async => '/models', arbiter: arbiter);
    engine = _CountingEngine(log, defaultReply);
    // With a cache folder named: the model's readings of the instruction texts are kept in files.
    llm = LLMService(
      config: const LLMConfig(promptReadingsDirectory: '/cache/prompt_readings'),
      engineFactory: () => engine,
      stopTimeout: const Duration(seconds: 2),
    );
    captureActive = false;
    runningChanges = [];
    activeProfile = _profile;
    container = null;
  });

  tearDown(() async {
    // A preparation that stops before it reads the stored notes leaves their hydration to finish.
    await container?.read(synthesisRepositoryProvider.notifier).hydrated;
    container?.dispose();
    lifecycle.dispose();
  });

  ProviderContainer app() => container ??= ProviderContainer(overrides: [
        notesRepositoryProvider.overrideWithValue(notes),
        synthesisSessionStoreProvider.overrideWithValue(store),
        folderStoreProvider.overrideWithValue(MemoryFolderStore()),
        appLoggerProvider.overrideWithValue(RecordingLogger()),
      ]);

  List<SynthesisCluster> sessions() => app().read(synthesisRepositoryProvider);

  SynthesisRunner runner({
    LLMService? model,
    CpuWakeLock? wakeLock,
    AppLogger? logger,
    List<FolderDefinition> folders = defaultFolders,
    void Function(SynthesisProgress? progress)? onProgress,
    Future<void> Function(SynthesisRunRecord record)? onRunRecorded,
    void Function(SynthesisRunResult result)? onRunEnded,
    void Function()? onPreparationEnded,
  }) {
    final c = app();
    return SynthesisRunner(
      folders: () async => folders,
      notes: notes,
      sessions: c.read(synthesisRepositoryProvider.notifier),
      readSessions: () => c.read(synthesisRepositoryProvider),
      llm: model ?? llm,
      lifecycle: lifecycle,
      arbiter: arbiter,
      profile: () => activeProfile,
      isCaptureActive: () => captureActive,
      modelsDir: () async => '/models',
      wakeLock: wakeLock,
      logger: logger,
      onRunningChanged: runningChanges.add,
      onProgress: onProgress,
      onRunRecorded: onRunRecorded,
      onRunEnded: onRunEnded,
      onPreparationEnded: onPreparationEnded,
    );
  }

  Future<Note> thought(String text, int minutes, {int attempts = 0}) async {
    final note = Note(correctedText: text, createdAt: _t0.add(Duration(minutes: minutes)), state: ThoughtState.processed)
      ..synthesisAttempts = attempts;
    await notes.saveNote(note);
    return note;
  }

  SynthesisEngine engineOf({List<FolderDefinition> folders = defaultFolders}) => SynthesisEngine(
        generate: (_, _, {grammar}) => throw StateError('not called'),
        profile: _profile,
        folders: folders,
      );

  /// The texts a preparation reads, in the order it reads them: those the first runs of a new user meet
  /// (`SynthesisEngine.promptStartsOfAnOrdinaryRun`), the organised note's text last.
  List<String> expectedStarts({List<FolderDefinition> folders = defaultFolders}) =>
      engineOf(folders: folders).promptStartsOfAnOrdinaryRun();

  /// Every fixed start of the profile and the folders: what the model is told to keep readings of.
  Set<String> declaredStarts({List<FolderDefinition> folders = defaultFolders}) =>
      engineOf(folders: folders).fixedPromptStarts();

  void expectModelReleased() {
    expect(llm.isInitialized, isFalse);
    expect(arbiter.holder, isNull);
    expect(log.last, 'llm-dispose');
  }

  group('chatPromptEnd', () {
    // Pinned before wrapChat was made of the start and the end: the whole prompt is as it always was.
    const system = 'You sort thoughts.';
    const user = 'Thoughts:\n1. Buy milk.\nAnswer:';

    test('wrapChat is exactly the start of its system text followed by the end of its user text, in every format', () {
      for (final format in ChatFormat.values) {
        expect(wrapChat(format, system, user), chatPromptStart(format, system) + chatPromptEnd(format, user),
            reason: '$format');
      }
    });

    test('the whole prompt of each format is unchanged', () {
      expect(
        wrapChat(ChatFormat.chatml, system, user),
        '<|im_start|>system\nYou sort thoughts.<|im_end|>\n<|im_start|>user\nThoughts:\n1. Buy milk.\nAnswer:<|im_end|>\n'
        '<|im_start|>assistant\n',
      );
      expect(
        wrapChat(ChatFormat.chatmlNoThink, system, user),
        '<|im_start|>system\nYou sort thoughts.<|im_end|>\n<|im_start|>user\nThoughts:\n1. Buy milk.\nAnswer:<|im_end|>\n'
        '<|im_start|>assistant\n<think>\n\n</think>\n\n',
      );
      expect(
        wrapChat(ChatFormat.llama3, system, user),
        '<|start_header_id|>system<|end_header_id|>\n\nYou sort thoughts.<|eot_id|>'
        '<|start_header_id|>user<|end_header_id|>\n\nThoughts:\n1. Buy milk.\nAnswer:<|eot_id|>'
        '<|start_header_id|>assistant<|end_header_id|>\n\n',
      );
    });
  });

  group('SynthesisRunner.prepareReadings (Round 8, answer r8-07 of the user, 2026-12-12)', () {
    test('loads the model, declares the fixed starts, and asks one token for each, in the engine\'s order', () async {
      final starts = expectedStarts();
      expect(starts.length, greaterThan(1), reason: 'the test must tell one start from another');
      expect(starts.length, lessThan(declaredStarts().length), reason: 'not every fixed start is read');

      expect(await runner().prepareReadings(), SynthesisRunResult.completed);

      // Loaded first, every fixed start declared before the first prompt, and with the profile's own file.
      expect(log.first, 'llm-load:/models/qwen3-4b.gguf');
      expect(engine.fixedStarts.single.starts, declaredStarts());
      expect(engine.fixedStarts.single.promptsBefore, 0);
      // One call per start, each the start followed by the smallest turn the chat format needs.
      expect(engine.prompts, [
        for (final start in starts) start + chatPromptEnd(_profile.chatFormat, 'Thoughts:\n1. Ready.'),
      ]);
      expect(engine.maxOutputTokens, everyElement(1));
      expect(engine.grammars, everyElement(isNull));
      expectModelReleased();
      expect(runningChanges, [true, false]);
    });

    test('uses the folders as they are now: a folder the user added is in the starts it reads', () async {
      const folders = [
        FolderDefinition(name: 'Work', description: 'the job.'),
        FolderDefinition(name: 'Garden', description: 'plants and the allotment.'),
      ];

      expect(await runner(folders: folders).prepareReadings(), SynthesisRunResult.completed);

      expect(engine.fixedStarts.single.starts, declaredStarts(folders: folders));
      expect(engine.prompts.length, expectedStarts(folders: folders).length);
      expect(engine.prompts.any((p) => p.contains('Garden')), isTrue);
    });

    test('says which of the starts it is on, from the moment it holds the model, and nothing at the end', () async {
      final starts = expectedStarts();
      final seen = <SynthesisProgress?>[];
      final events = <String>[];
      engine.onPrompt = (_) => events.add('turn');

      final result = await runner(onProgress: (p) {
        seen.add(p);
        events.add('progress:${p?.step.name}:${p?.index}/${p?.total}');
      }).prepareReadings();

      expect(result, SynthesisRunResult.completed);
      expect([for (final p in seen) p?.step], [
        SynthesisStep.readingInstructions,
        for (var i = 0; i < starts.length; i++) SynthesisStep.readingInstructions,
        null,
      ]);
      // Told first while the model loads, with no count yet: the first step carries nothing to count.
      expect((seen.first!.index, seen.first!.total), (0, 0));
      for (final (i, p) in seen.skip(1).take(starts.length).indexed) {
        expect((p!.index, p.total), (i + 1, starts.length));
      }
      // No word is read in a preparation, so no usual time is said of it; the model is the profile's.
      for (final p in seen.whereType<SynthesisProgress>()) {
        expect(p.words, 0);
        expect(p.thoughts, 0);
        expect(p.modelFile, 'qwen3-4b.gguf');
      }
      expect(seen.whereType<SynthesisProgress>().map((p) => p.startedAt).toSet(), hasLength(1));
      // Each step stands before its own call; the end after the model is freed.
      expect(events.take(4).toList(), ['progress:readingInstructions:0/0', 'progress:readingInstructions:1/${starts.length}', 'turn', 'progress:readingInstructions:2/${starts.length}']);
      expect(events.last, 'progress:null:null/null');
    });

    test('holds the CPU before the load and each call, and releases it after the model is freed', () async {
      final wake = FakeCpuWakeLock(log);

      expect(await runner(wakeLock: wake).prepareReadings(), SynthesisRunResult.completed);

      expect(wake.holds.toSet(), {SynthesisRunner.wakeLockWindow});
      expect(wake.holds.length, greaterThan(expectedStarts().length));
      expect(log.indexOf('wake-hold'), lessThan(log.indexOf('llm-load:/models/qwen3-4b.gguf')));
      expect(log.last, 'wake-release');
      expect(log.indexOf('llm-dispose'), lessThan(log.lastIndexOf('wake-release')));
      expect(log.where((e) => e == 'wake-release'), hasLength(1));
    });

    test('logs each call as a turn, so the reading of a start (kept or made) is in the log', () async {
      final logger = RecordingLogger();

      expect(await runner(logger: logger).prepareReadings(), SynthesisRunResult.completed);

      expect(logger.infos.where((l) => l.startsWith('[Synthesis] Turn:')), hasLength(expectedStarts().length));
    });

    test('changes no thought and no note: no attempt counted, nothing saved, a flagged note stays flagged', () async {
      final waiting = await thought('Refactor the queue.', 0);
      final tried = await thought('Clean the home office.', 5, attempts: 2);
      final written = await thought('Ship the capsule.', 10);
      written.state = ThoughtState.synthesized;
      await notes.saveNote(written);
      await store.put(SynthesisCluster(
        appliedStyleId: defaultNoteStyleId,
        clusterId: 's1',
        sequenceNumber: '#S-01',
        folder: 'Work',
        synthesizedContent: 'Old note.',
        sessionStart: _t0,
        sessionEnd: _t0,
        sessionDuration: Duration.zero,
        originNotes: [SynthesisOriginNote.fromNote(written)],
        isReprocessing: true,
      ));
      notes.saves.clear();

      expect(await runner().prepareReadings(), SynthesisRunResult.completed);

      expect(notes.saves, isEmpty);
      expect((await notes.getNoteById(waiting.id))!.synthesisAttempts, 0);
      expect((await notes.getNoteById(waiting.id))!.state, ThoughtState.processed);
      expect((await notes.getNoteById(tried.id))!.synthesisAttempts, 2);
      expect((await notes.getNoteById(written.id))!.state, ThoughtState.synthesized);
      final session = sessions().single;
      expect(session.synthesizedContent, 'Old note.');
      expect(session.isReprocessing, isTrue, reason: 'a rewrite is a run\'s work, not the preparation\'s');
      expect(engine.prompts.every((p) => !p.contains('Refactor the queue.')), isTrue, reason: 'no thought reaches the model');
    });

    test('records no run time and tells no run end: it is not a Synthesis run', () async {
      final recorded = <SynthesisRunRecord>[];
      final ended = <SynthesisRunResult>[];
      final r = runner(onRunRecorded: (record) async => recorded.add(record), onRunEnded: ended.add);

      expect(await r.prepareReadings(), SynthesisRunResult.completed);
      await Future<void>.delayed(Duration.zero);

      expect(recorded, isEmpty);
      expect(ended, isEmpty);
    });

    test('tells no run end either when it fails, is preempted or is refused', () async {
      final ended = <SynthesisRunResult>[];
      final r = runner(onRunEnded: ended.add);

      activeProfile = null;
      expect(await r.prepareReadings(), SynthesisRunResult.noModel);
      activeProfile = _profile;
      captureActive = true;
      expect(await r.prepareReadings(), SynthesisRunResult.busy);
      captureActive = false;
      engine.loadError = Exception('no memory');
      expect(await r.prepareReadings(), SynthesisRunResult.failed);
      engine.loadError = null;
      log.clear();
      engine.loadGate = Completer<void>();
      final run = r.prepareReadings();
      await until(() => log.any((e) => e.startsWith('llm-load')));
      final speech = lifecycle.ensureModelsLoaded(reason: 'recording');
      engine.loadGate!.complete();
      expect(await run, SynthesisRunResult.preempted);
      await speech;

      expect(ended, isEmpty);
    });

    test('without a chosen writing model it is noModel and nothing is loaded, evicted or held', () async {
      activeProfile = null;
      final wake = FakeCpuWakeLock(log);

      expect(await runner(wakeLock: wake).prepareReadings(), SynthesisRunResult.noModel);

      expect(log, isEmpty);
      expect(runningChanges, isEmpty);
      expect(arbiter.holder, isNull);
    });

    test('with no cache folder for the kept readings nothing would be kept: nothingToDo, the model is not loaded', () async {
      final seen = <SynthesisProgress?>[];
      final wake = FakeCpuWakeLock(log);
      final readingsOff = LLMService(engineFactory: () => engine, stopTimeout: const Duration(seconds: 2));

      expect(
        await runner(model: readingsOff, wakeLock: wake, onProgress: seen.add).prepareReadings(),
        SynthesisRunResult.nothingToDo,
      );

      expect(log, isEmpty);
      expect(seen, isEmpty);
      expect(runningChanges, isEmpty);
      expect(arbiter.holder, isNull);
    });

    test('busy while capture is active, and nothing is loaded', () async {
      captureActive = true;
      final r = runner();

      expect(await r.prepareReadings(), SynthesisRunResult.busy);

      expect(r.isRunning, isFalse);
      expect(log, isEmpty);
      expect(arbiter.holder, isNull);
      expect(runningChanges, isEmpty);
    });

    test('busy while the speech model is in use', () async {
      final gate = Completer<void>();
      final task = lifecycle.runWithModels(() => gate.future);
      await Future<void>.delayed(Duration.zero);

      expect(await runner().prepareReadings(), SynthesisRunResult.busy);

      gate.complete();
      await task;
      expect(log.where((e) => e.startsWith('llm-load')), isEmpty);
    });

    test('busy while speech holds the residency slot', () async {
      await arbiter.acquireSpeech();

      expect(await runner().prepareReadings(), SynthesisRunResult.busy);

      expect(arbiter.holder, HeavyModel.speech);
      expect(log, isEmpty);
    });

    test('busy while a Synthesis run is going, and the run is not disturbed', () async {
      await thought('Refactor the queue.', 0);
      engine.loadGate = Completer<void>();
      final r = runner();

      final run = r.run(manual: true);
      expect(await r.prepareReadings(), SynthesisRunResult.busy);
      engine.loadGate!.complete();

      expect(await run, SynthesisRunResult.completed);
      expect(log.where((e) => e.startsWith('llm-load')), hasLength(1));
      expect(engine.fixedStarts, hasLength(1));
      expect(engine.prompts.where((p) => p.contains('1. Ready.')), isEmpty, reason: 'only the run\'s own turns');
      expect(runningChanges, [true, false]);
    });

    test('a Synthesis run asked for while it works is busy, and so is a second preparation', () async {
      await thought('Refactor the queue.', 0);
      engine.loadGate = Completer<void>();
      final r = runner();

      final preparation = r.prepareReadings();
      expect(r.isRunning, isTrue);
      expect(await r.run(manual: true), SynthesisRunResult.busy);
      expect(await r.run(manual: false), SynthesisRunResult.busy);
      expect(await r.prepareReadings(), SynthesisRunResult.busy);
      engine.loadGate!.complete();

      expect(await preparation, SynthesisRunResult.completed);
      expect(r.isRunning, isFalse);
      expect(log.where((e) => e.startsWith('llm-load')), hasLength(1));
      // The refused run took no attempt of the waiting thought.
      expect((await notes.getAllNotes()).single.synthesisAttempts, 0);
    });

    test('a Synthesis run after it loads the model again and reads what is missing', () async {
      await thought('Refactor the queue.', 0);
      final r = runner();
      expect(await r.prepareReadings(), SynthesisRunResult.completed);
      final promptsOfPreparation = engine.prompts.length;

      expect(await r.run(manual: false), SynthesisRunResult.completed);

      expect(log.where((e) => e.startsWith('llm-load')), hasLength(2));
      expect(engine.fixedStarts, hasLength(2));
      expect(engine.prompts.length, greaterThan(promptsOfPreparation));
    });

    test('a recording during a call stops it at once: the model is unloaded, the slot goes to speech, nothing is retried',
        () async {
      final held = Completer<void>();
      engine.responder = (p) {
        if (!held.isCompleted) held.complete();
        return null;
      };
      final seen = <SynthesisProgress?>[];
      final wake = FakeCpuWakeLock(log);
      final r = runner(wakeLock: wake, onProgress: seen.add);

      final preparation = r.prepareReadings();
      await held.future;
      await lifecycle.ensureModelsLoaded(reason: 'recording');

      expect(await preparation, SynthesisRunResult.preempted);
      expect(engine.prompts, hasLength(1), reason: 'the call in progress was cancelled; no other start is read');
      expect(llm.isInitialized, isFalse);
      expect(arbiter.holder, HeavyModel.speech);
      expect(log.indexOf('llm-dispose'), lessThan(log.indexOf('stt-load')));
      expect(log.where((e) => e.startsWith('llm-load')), hasLength(1));
      expect(seen.last, isNull);
      expect(wake.holds, isNotEmpty);
      expect(log.where((e) => e == 'wake-release'), hasLength(1));
      expect(runningChanges, [true, false]);
      expect(r.isRunning, isFalse);

      // Nothing starts it again by itself: the speech model keeps the slot and no model is loaded.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(engine.prompts, hasLength(1));
      expect(log.where((e) => e.startsWith('llm-load')), hasLength(1));
    });

    test('a recording while the model loads preempts it once the load settles, and no start is read', () async {
      engine.loadGate = Completer<void>();
      final r = runner();

      final preparation = r.prepareReadings();
      await until(() => log.any((e) => e.startsWith('llm-load')));
      final speech = lifecycle.ensureModelsLoaded(reason: 'recording');
      engine.loadGate!.complete();

      expect(await preparation, SynthesisRunResult.preempted);
      await speech;
      expect(engine.prompts, isEmpty);
      expect(arbiter.holder, HeavyModel.speech);
      expect(llm.isInitialized, isFalse);
    });

    test('a recording that arrives while it is still getting ready preempts it before any model is loaded', () async {
      final gate = Completer<void>();
      final wake = FakeCpuWakeLock(log)..firstHoldGate = gate;
      final r = runner(wakeLock: wake);

      final preparation = r.prepareReadings();
      await until(() => wake.holds.isNotEmpty);
      await lifecycle.ensureModelsLoaded(reason: 'recording');
      gate.complete();

      expect(await preparation, SynthesisRunResult.preempted);
      expect(log.where((e) => e.startsWith('llm-load')), isEmpty);
      expect(arbiter.holder, HeavyModel.speech);
    });

    test('a model that fails to load ends it failed, with the slot, the wake lock and the progress released', () async {
      engine.loadError = Exception('out of memory');
      final seen = <SynthesisProgress?>[];
      final wake = FakeCpuWakeLock(log);

      expect(await runner(wakeLock: wake, onProgress: seen.add).prepareReadings(), SynthesisRunResult.failed);

      expect(llm.isInitialized, isFalse);
      expect(arbiter.holder, isNull);
      expect(log.last, 'wake-release');
      expect(seen.last, isNull);
      expect(engine.prompts, isEmpty);
      expect(runningChanges, [true, false]);
    });

    test('a call that fails ends it failed with everything released, and the next preparation can run', () async {
      engine.responder = (p) => throw Exception('the model broke');
      final r = runner();

      expect(await r.prepareReadings(), SynthesisRunResult.failed);

      expectModelReleased();
      expect(engine.prompts, hasLength(1), reason: 'the first failure ends it; nothing is retried by itself');
      expect(r.isRunning, isFalse);

      engine.responder = defaultReply;
      expect(await r.prepareReadings(), SynthesisRunResult.completed);
    });

    test('the model is fully disposed before the slot is released', () async {
      final gate = engine.disposeGate = Completer<void>();

      final preparation = runner().prepareReadings();
      await until(() => engine.disposeStarted);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(arbiter.holder, HeavyModel.language);
      gate.complete();

      expect(await preparation, SynthesisRunResult.completed);
      expectModelReleased();
    });
  });

  // The trigger looks again when a preparation has ended: it tells no run end, so what a run's end would have
  // started (a note flagged for rewrite, waiting thoughts) would otherwise wait for some other event.
  group('SynthesisRunner.onPreparationEnded', () {
    /// What the runner and the model looked like at the moment the callback was told.
    late List<({bool running, bool modelLoaded, HeavyModel? holder, List<bool> runningChanges, String lastLog})> told;

    void tell(SynthesisRunner Function() r) => told.add((
          running: r().isRunning,
          modelLoaded: llm.isInitialized,
          holder: arbiter.holder,
          runningChanges: List.of(runningChanges),
          lastLog: log.isEmpty ? '' : log.last,
        ));

    SynthesisRunner withCallback({CpuWakeLock? wakeLock, void Function()? extra}) {
      late SynthesisRunner r;
      r = runner(wakeLock: wakeLock, onPreparationEnded: () {
        tell(() => r);
        extra?.call();
      });
      return r;
    }

    setUp(() => told = []);

    test('is told once when a preparation completed, after the model is freed and nothing is running', () async {
      final r = withCallback();

      expect(await r.prepareReadings(), SynthesisRunResult.completed);

      expect(told, hasLength(1));
      expect(told.single.running, isFalse);
      expect(told.single.modelLoaded, isFalse);
      expect(told.single.holder, isNull);
      expect(told.single.runningChanges, [true, false]);
      expect(told.single.lastLog, 'llm-dispose');
    });

    test('is told once when a preparation was preempted by a recording, with the slot already the speech model\'s',
        () async {
      final held = Completer<void>();
      engine.responder = (p) {
        if (!held.isCompleted) held.complete();
        return null;
      };
      final wake = FakeCpuWakeLock(log);
      final r = withCallback(wakeLock: wake);

      final preparation = r.prepareReadings();
      await held.future;
      await lifecycle.ensureModelsLoaded(reason: 'recording');

      expect(await preparation, SynthesisRunResult.preempted);
      expect(told, hasLength(1));
      expect(told.single.running, isFalse);
      expect(told.single.modelLoaded, isFalse);
      expect(told.single.holder, HeavyModel.speech);
      expect(told.single.lastLog, 'wake-release');
    });

    test('is told once when a preparation was preempted before the model loaded', () async {
      engine.loadGate = Completer<void>();
      final r = withCallback();

      final preparation = r.prepareReadings();
      await until(() => log.any((e) => e.startsWith('llm-load')));
      final speech = lifecycle.ensureModelsLoaded(reason: 'recording');
      engine.loadGate!.complete();

      expect(await preparation, SynthesisRunResult.preempted);
      await speech;
      expect(told, hasLength(1));
    });

    test('is told once when a preparation failed, at the load or at a call', () async {
      engine.loadError = Exception('out of memory');
      final r = withCallback();
      expect(await r.prepareReadings(), SynthesisRunResult.failed);
      expect(told, hasLength(1));
      expect(told.single.running, isFalse);
      expect(told.single.holder, isNull);

      engine.loadError = null;
      engine.responder = (p) => throw Exception('the model broke');
      expect(await r.prepareReadings(), SynthesisRunResult.failed);
      expect(told, hasLength(2));
    });

    test('is never told by a Synthesis run, whatever way it ends', () async {
      final r = withCallback();
      await thought('Refactor the queue.', 0);
      expect(await r.run(manual: false), SynthesisRunResult.completed);

      await thought('Clean the home office.', 5);
      engine.responder = (p) => throw Exception('the model broke');
      expect(await r.run(manual: false), SynthesisRunResult.failed);

      captureActive = true;
      expect(await r.run(manual: false), SynthesisRunResult.busy);
      captureActive = false;
      activeProfile = null;
      expect(await r.run(manual: false), SynthesisRunResult.noModel);

      expect(told, isEmpty);
    });

    test('is never told when the preparation was refused before it took the slot', () async {
      final r = withCallback();

      activeProfile = null;
      expect(await r.prepareReadings(), SynthesisRunResult.noModel);
      activeProfile = _profile;

      captureActive = true;
      expect(await r.prepareReadings(), SynthesisRunResult.busy);
      captureActive = false;

      await arbiter.acquireSpeech();
      expect(await r.prepareReadings(), SynthesisRunResult.busy);
      arbiter.releaseSpeech();

      final readingsOff = LLMService(engineFactory: () => engine, stopTimeout: const Duration(seconds: 2));
      late SynthesisRunner off;
      off = runner(model: readingsOff, onPreparationEnded: () => tell(() => off));
      expect(await off.prepareReadings(), SynthesisRunResult.nothingToDo);

      expect(told, isEmpty);
    });

    test('is told once for a preparation that a second preparation or a run found busy', () async {
      engine.loadGate = Completer<void>();
      final r = withCallback();

      final preparation = r.prepareReadings();
      expect(await r.prepareReadings(), SynthesisRunResult.busy);
      expect(await r.run(manual: true), SynthesisRunResult.busy);
      expect(told, isEmpty, reason: 'the refused ones are no ends');
      engine.loadGate!.complete();

      expect(await preparation, SynthesisRunResult.completed);
      expect(told, hasLength(1));
    });

    test('a callback that throws changes nothing: the result stands, the runner is free and the next one runs', () async {
      final logger = RecordingLogger();
      late SynthesisRunner r;
      r = runner(logger: logger, onPreparationEnded: () {
        tell(() => r);
        throw StateError('the trigger is gone');
      });

      expect(await r.prepareReadings(), SynthesisRunResult.completed);

      expect(told, hasLength(1));
      expect(r.isRunning, isFalse);
      expectModelReleased();
      expect(await r.prepareReadings(), SynthesisRunResult.completed);
      expect(told, hasLength(2));
    });

    test('a runner with no one to tell prepares as before', () async {
      expect(await runner().prepareReadings(), SynthesisRunResult.completed);
    });
  });
}
