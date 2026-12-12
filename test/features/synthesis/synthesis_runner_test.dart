import 'dart:async';

import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/ai_processing/cpu_wake_lock.dart';
import 'package:eudaemonia/features/ai_processing/llm_service.dart';
import 'package:eudaemonia/features/ai_processing/model_lifecycle_manager.dart';
import 'package:eudaemonia/features/ai_processing/model_residency_arbiter.dart';
import 'package:eudaemonia/features/ai_processing/stt_service.dart';
import 'package:eudaemonia/features/capture/thought_actions.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/session_actions.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_retry.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_run_history.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_session_store.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_engine.dart';
import 'package:eudaemonia/features/synthesis/domain/checklist_prompts.dart';
import 'package:eudaemonia/features/synthesis/domain/subject_prompts.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_prompts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _t0 = DateTime(2026, 11, 21, 9);

/// The profile the runner's tests were written against: the Qwen3 4B as it shipped until 2026-12-09, one
/// note per folder and time window, written in the structured form. User decision 2026-12-09 (second
/// review of 40 sessions: "you can proceed with finishing whatever is pending"): the shipped 4B now files
/// by subject and writes the checklist form, so these tests, which are about the run (turns, commits,
/// attempts, stopping, wake lock, styles, ticks) and not about a profile, keep this one; the profiles as
/// shipped are run in the group 'the shipped profiles'.
final SynthesisModelProfile _folderStructured =
    SynthesisModelProfile.qwen3_4b.withNoteStyle(NoteStyle.structured).withSubjectNotes(false);

class FakeSTTService extends STTService {
  final List<String> log;
  bool _loaded = false;
  int disposeCallCount = 0;

  FakeSTTService(this.log);

  @override
  bool get isInitialized => _loaded;

  @override
  Future<void> initialize(String modelDir) async {
    log.add('stt-load');
    _loaded = true;
  }

  @override
  Future<String> transcribe(String audioFilePath) async {
    if (!_loaded) throw StateError('FakeSTTService used before initialize');
    return '';
  }

  @override
  void dispose() {
    disposeCallCount++;
    log.add('stt-dispose');
    _loaded = false;
  }
}

/// Scripted reply: a string answers the prompt, null holds the generation until it is stopped.
typedef Responder = FutureOr<String?> Function(String prompt);

class FakeSession implements LlmPromptSession {
  final Completer<LlmPromptCompletion> _done = Completer<LlmPromptCompletion>();

  FakeSession(Future<String?> reply, {int restoredPromptTokens = 0}) {
    _done.future.ignore();
    reply.then((text) {
      if (text == null || _done.isCompleted) return;
      _done.complete(LlmPromptCompletion(
        text: text,
        hitOutputCap: false,
        stopped: false,
        promptTokens: 300,
        reusedPromptTokens: 256,
        restoredPromptTokens: restoredPromptTokens,
        outputTokens: 12,
        readMs: 2500,
        writeMs: 1500,
        readingThreads: 6,
        writingThreads: 2,
        allowedCores: '0-5',
      ));
    }, onError: (Object e) {
      if (!_done.isCompleted) _done.completeError(e);
    });
  }

  @override
  Future<LlmPromptCompletion> get completion => _done.future;

  @override
  Future<void> stop() async {
    if (!_done.isCompleted) _done.complete(const LlmPromptCompletion(text: '', hitOutputCap: false, stopped: true));
  }
}

/// Records every save as (id, synthesisAttempts at that moment); the in-memory store shares
/// instances, so only the save itself proves a counter was persisted.
class RecordingNotesRepository extends NotesRepository {
  final List<(int, int)> saves = [];

  @override
  Future<void> saveNote(Note note) {
    saves.add((note.id, note.synthesisAttempts));
    return super.saveNote(note);
  }
}

/// Keeps every info line in memory instead of writing a log file.
class RecordingLogger extends AppLogger {
  final List<String> infos = [];
  final List<String> warnings = [];

  @override
  Future<void> info(String message) async => infos.add(message);

  @override
  Future<void> warning(String message) async => warnings.add(message);

  @override
  Future<void> error(String message, {dynamic error, StackTrace? stackTrace}) async {}
}

/// Appends 'wake-hold' / 'wake-release' to the same log as the engine so their order is observable.
class FakeCpuWakeLock implements CpuWakeLock {
  final List<String> log;
  final List<Duration> holds = [];

  /// When set, the first hold does not finish until it completes.
  Completer<void>? firstHoldGate;

  FakeCpuWakeLock(this.log);

  @override
  Future<void> hold(Duration timeout) async {
    holds.add(timeout);
    log.add('wake-hold');
    final gate = firstHoldGate;
    if (gate != null && holds.length == 1) await gate.future;
  }

  @override
  Future<void> release() async {
    log.add('wake-release');
  }
}

class FakeEngine implements LlmEngine {
  final List<String> log;
  Responder responder;
  Completer<void>? loadGate;

  /// When set, the load fails with it.
  Object? loadError;
  bool _loaded = false;
  final List<String> prompts = [];
  final List<String?> grammars = [];

  /// Every set of fixed prompt starts declared, with the number of prompts sent before it.
  final List<({Set<String> starts, int promptsBefore})> fixedStarts = [];

  /// Reported by every prompt as restored from a kept reading.
  int restoredPromptTokens = 0;

  /// Called when a prompt is sent, before its reply is produced.
  void Function(String prompt)? onPrompt;

  /// When set, dispose does not finish until it completes.
  Completer<void>? disposeGate;
  bool disposeStarted = false;

  FakeEngine(this.log, this.responder);

  @override
  Future<void> load(String modelPath) async {
    log.add('llm-load:$modelPath');
    final gate = loadGate;
    if (gate != null) await gate.future;
    final error = loadError;
    if (error != null) throw error;
    _loaded = true;
  }

  @override
  Future<LlmPromptSession> sendPrompt(String prompt, {required int maxOutputTokens, String? grammar}) async {
    if (!_loaded) throw StateError('FakeEngine used before load');
    prompts.add(prompt);
    grammars.add(grammar);
    onPrompt?.call(prompt);
    return FakeSession(Future(() => responder(prompt)), restoredPromptTokens: restoredPromptTokens);
  }

  @override
  void setFixedPromptStarts(Set<String> starts) {
    if (!_loaded) throw StateError('FakeEngine used before load');
    fixedStarts.add((starts: Set.of(starts), promptsBefore: prompts.length));
  }

  @override
  Future<void> dispose() async {
    disposeStarted = true;
    final gate = disposeGate;
    if (gate != null) await gate.future;
    log.add('llm-dispose');
    _loaded = false;
  }
}

class MemoryFolderStore implements FolderStore {
  List<FolderDefinition>? stored;

  @override
  Future<List<FolderDefinition>?> load() async => stored;

  @override
  Future<void> save(List<FolderDefinition> folders) async => stored = List.of(folders);
}

Future<void> until(bool Function() condition) async {
  for (var i = 0; i < 200 && !condition(); i++) {
    await Future<void>.delayed(Duration.zero);
  }
  expect(condition(), isTrue);
}

bool isOrganise(String prompt) => prompt.contains('Answer:');

List<String> promptThoughts(String prompt) => RegExp(r'^\d+\. (.*)$', multiLine: true)
    .allMatches(prompt.split('Thoughts:\n').last)
    .map((m) => m[1]!)
    .toList();

/// Organise: Personal for thoughts mentioning "home", Work otherwise. Write: the thoughts, verbatim.
String defaultReply(String prompt) {
  final thoughts = promptThoughts(prompt);
  if (isOrganise(prompt)) {
    return [
      for (var i = 0; i < thoughts.length; i++) '${i + 1}: ${thoughts[i].contains('home') ? 'Personal' : 'Work'}',
    ].join('\n');
  }
  return thoughts.join(' ');
}

void main() {
  late List<String> log;
  late RecordingNotesRepository notes;
  late SynthesisSessionStore store;
  late FakeSTTService stt;
  late ModelResidencyArbiter arbiter;
  late ModelLifecycleManager lifecycle;
  late FakeEngine engine;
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
    engine = FakeEngine(log, defaultReply);
    llm = LLMService(engineFactory: () => engine, stopTimeout: const Duration(seconds: 2));
    captureActive = false;
    runningChanges = [];
    activeProfile = _folderStructured;
    container = null;
  });

  tearDown(() {
    container?.dispose();
    lifecycle.dispose();
  });

  ProviderContainer app() {
    return container ??= ProviderContainer(overrides: [
      notesRepositoryProvider.overrideWithValue(notes),
      synthesisSessionStoreProvider.overrideWithValue(store),
      folderStoreProvider.overrideWithValue(MemoryFolderStore()),
    ]);
  }

  List<SynthesisCluster> sessions() => app().read(synthesisRepositoryProvider);

  SynthesisRunner runner({
    CpuWakeLock? wakeLock,
    AppLogger? logger,
    Future<List<FolderDefinition>> Function()? folders,
    void Function(String clusterId, String styleId, String? failure)? onRewriteFinished,
    void Function(SynthesisProgress? progress)? onProgress,
    Future<void> Function(SynthesisRunRecord record)? onRunRecorded,
    bool Function()? isAppInForeground,
    DateTime Function()? now,
  }) {
    final c = app();
    return SynthesisRunner(
      folders: folders ?? () async => defaultFolders,
      notes: notes,
      sessions: c.read(synthesisRepositoryProvider.notifier),
      readSessions: () => c.read(synthesisRepositoryProvider),
      llm: llm,
      lifecycle: lifecycle,
      arbiter: arbiter,
      profile: () => activeProfile,
      isCaptureActive: () => captureActive,
      modelsDir: () async => '/models',
      wakeLock: wakeLock,
      logger: logger,
      onRunningChanged: runningChanges.add,
      onRewriteFinished: onRewriteFinished,
      onProgress: onProgress,
      onRunRecorded: onRunRecorded,
      isAppInForeground: isAppInForeground,
      now: now ?? DateTime.now,
    );
  }

  Future<Note> thought(String text, int minutes, {int attempts = 0, ThoughtState state = ThoughtState.processed}) async {
    final note = Note(correctedText: text, createdAt: _t0.add(Duration(minutes: minutes)), state: state)
      ..synthesisAttempts = attempts;
    await notes.saveNote(note);
    return note;
  }

  Future<void> storeSession(SynthesisCluster cluster) => store.put(cluster);

  SynthesisCluster session(String id, String folder, String note, List<Note> origins,
          {bool reprocessing = false, String? style}) =>
      SynthesisCluster(
        appliedStyleId: style ?? defaultNoteStyleId,
        clusterId: id,
        sequenceNumber: '#S-01',
        folder: folder,
        synthesizedContent: note,
        sessionStart: origins.isEmpty ? _t0 : origins.first.createdAt!,
        sessionEnd: origins.isEmpty ? _t0 : origins.last.createdAt!,
        sessionDuration: Duration.zero,
        originNotes: [for (final n in origins) SynthesisOriginNote.fromNote(n)],
        isReprocessing: reprocessing,
      );

  Future<Note> reload(Note n) async => (await notes.getNoteById(n.id))!;

  void expectModelReleased() {
    expect(llm.isInitialized, isFalse);
    expect(arbiter.holder, isNull);
    expect(log.last, 'llm-dispose');
  }

  group('SynthesisRunner', () {
    test('creates one session per folder, each only after its write turn, and marks thoughts synthesized', () async {
      final a = await thought('Refactor the queue.', 0);
      final b = await thought('Clean the home office.', 5);
      final c = await thought('Ship the capsule.', 10);
      final sessionsSeenAtWrite = <int>[];
      engine.onPrompt = (p) {
        if (!isOrganise(p)) sessionsSeenAtWrite.add(sessions().length);
      };

      final result = await runner().run(manual: false);

      expect(result, SynthesisRunResult.completed);
      expect(sessionsSeenAtWrite, [0, 1]);
      final s = sessions();
      expect(s.map((x) => x.folder), ['Personal', 'Work']);
      final work = s.firstWhere((x) => x.folder == 'Work');
      expect(work.synthesizedContent, 'Refactor the queue. Ship the capsule.');
      expect(work.originNotes.map((o) => o.id), [a.id, c.id]);
      expect(work.sessionStart, a.createdAt);
      expect(work.sessionEnd, c.createdAt);
      expect(work.sessionDuration, const Duration(minutes: 10));
      expect(work.isUnread, isTrue);
      expect(work.isReprocessing, isFalse);
      for (final n in [a, b, c]) {
        final r = await reload(n);
        expect(r.state, ThoughtState.synthesized);
        expect(r.synthesisAttempts, 0);
      }
      expect(runningChanges, [true, false]);
      expectModelReleased();
    });

    test('organise turns are bound to the folder grammar, write turns are not; each turn logs its figures', () async {
      await thought('Refactor the queue.', 0);
      await thought('Clean the home office.', 5);
      final logger = RecordingLogger();

      expect(await runner(logger: logger).run(manual: false), SynthesisRunResult.completed);

      expect(engine.prompts.length, 3);
      expect(isOrganise(engine.prompts.first), isTrue);
      expect(engine.grammars.first, buildOrganiseGrammar(2, defaultFolders));
      expect(engine.grammars.skip(1), [null, null]);
      final turns = logger.infos.where((l) => l.startsWith('[Synthesis] Turn:')).toList();
      expect(turns.length, 3);
      expect(
        turns.first,
        '[Synthesis] Turn: 300 prompt tokens (256 reused) read in 2.5s; 12 output tokens written in 1.5s; '
        'threads 6 reading / 2 writing on cores 0-5.',
      );
    });

    test('a turn that restored a kept reading logs how many of its reused tokens came from the file', () async {
      await thought('Refactor the queue.', 0);
      engine.restoredPromptTokens = 200;
      final logger = RecordingLogger();

      expect(await runner(logger: logger).run(manual: false), SynthesisRunResult.completed);

      final turns = logger.infos.where((l) => l.startsWith('[Synthesis] Turn:')).toList();
      expect(turns, isNotEmpty);
      expect(
        turns.first,
        '[Synthesis] Turn: 300 prompt tokens (256 reused, 200 of them restored from a kept reading) read in 2.5s; '
        '12 output tokens written in 1.5s; threads 6 reading / 2 writing on cores 0-5.',
      );
    });

    test('a run declares the fixed starts of its prompts once the model is loaded, before its first turn', () async {
      await thought('Refactor the queue.', 0);
      await thought('Clean the home office.', 5);
      const folders = [
        FolderDefinition(name: 'Work', description: 'the job.'),
        FolderDefinition(name: 'Personal', description: 'home and family.', defaultStyleId: 'journal'),
      ];

      expect(await runner(folders: () async => folders).run(manual: false), SynthesisRunResult.completed);

      final declared = engine.fixedStarts.single;
      expect(declared.promptsBefore, 0);
      // Those of the engine the run works with: its profile and the folders as they are now.
      expect(
        declared.starts,
        SynthesisEngine(
          generate: (_, _, {grammar}) => throw StateError('not called'),
          profile: activeProfile!,
          folders: folders,
        ).fixedPromptStarts(),
      );
      expect(log.indexOf('llm-load:/models/qwen3-4b.gguf'), greaterThanOrEqualTo(0));
      // Every prompt of the run begins with one of them, and none of them holds a thought.
      expect(engine.prompts, hasLength(3));
      for (final prompt in engine.prompts) {
        expect(declared.starts.any(prompt.startsWith), isTrue, reason: prompt);
      }
      for (final start in declared.starts) {
        expect(start, isNot(contains('Refactor the queue.')));
        expect(start, isNot(contains('Clean the home office.')));
      }
    });

    test('every run declares the starts again: a newly loaded model has none', () async {
      await thought('Refactor the queue.', 0);
      final r = runner();
      expect(await r.run(manual: false), SynthesisRunResult.completed);
      await thought('Clean the home office.', 5);
      expect(await r.run(manual: false), SynthesisRunResult.completed);

      expect(engine.fixedStarts, hasLength(2));
      expect(engine.fixedStarts[1].starts, engine.fixedStarts[0].starts);
      expect(log.where((l) => l.startsWith('llm-load')), hasLength(2));
    });

    test('an organise failure creates no session and counts an attempt; the thought stays in Capture', () async {
      final a = await thought('Refactor the queue.', 0);
      engine.responder = (p) => isOrganise(p) ? 'no idea' : defaultReply(p);

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      expect(sessions(), isEmpty);
      final r = await reload(a);
      expect(r.state, ThoughtState.processed);
      expect(r.synthesisAttempts, 1);
    });

    // Round 8, answer r8-01 (2026-12-12): was 'a write failure leaves the existing session untouched and
    // counts an attempt' and expected the new thought to stay in Capture, processed, with 1 attempt, and
    // no other session. The existing session is still untouched; the thought is now a note of its own
    // in its own words (the user's decision: no thought is left without a note for this reason).
    test('a write failure leaves the existing session untouched; the thought becomes a note in its own words',
        () async {
      final old = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old note.', [old]));
      final a = await thought('Move it to Monday.', 10);
      engine.responder = (p) => isOrganise(p) ? defaultReply(p) : '';

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      final s = sessions().singleWhere((c) => c.clusterId == 's1');
      expect(s.synthesizedContent, 'Old note.');
      expect(s.originNotes.map((o) => o.id), [old.id]);
      final own = sessions().singleWhere((c) => c.clusterId != 's1');
      expect(own.appliedStyleId, ownWordsStyleId);
      expect(own.synthesizedContent, 'Move it to Monday.');
      expect(own.originNotes.map((o) => o.id), [a.id]);
      final r = await reload(a);
      expect(r.state, ThoughtState.synthesized);
      expect(r.synthesisAttempts, 0);
    });

    test('a thought joining an existing session is written into it', () async {
      final old = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old note.', [old]));
      final a = await thought('Move it to Monday.', 10);

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      final s = sessions().single;
      expect(s.clusterId, 's1');
      expect(s.synthesizedContent, 'Plan the release. Move it to Monday.');
      expect(s.originNotes.map((o) => o.id), [old.id, a.id]);
      expect(s.sessionDuration, const Duration(minutes: 10));
      expect((await reload(a)).state, ThoughtState.synthesized);
    });

    // Round 8, decision 2 ("Thoughts that couldn't be synthesised should be marked as failed after a
    // synthesis failure"): was 'automatic runs skip thoughts that failed 3 times; the manual action
    // retries them' and a manual run completed it. A thought left at the limit is now marked failed
    // and no run, manual either, takes it; `retryThought` is what brings it back.
    test('a thought that failed 3 times is marked failed; no run takes it until it is retried', () async {
      final a = await thought('Refactor the queue.', 0, attempts: 3);

      expect(await runner().run(manual: false), SynthesisRunResult.nothingToDo);
      expect(log, isEmpty);
      expect((await reload(a)).failureReason, synthesisFailureStopped);

      expect(await runner().run(manual: true), SynthesisRunResult.nothingToDo);
      expect(log, isEmpty);

      expect(await SynthesisRetry(notes: notes).retryThought(a.id), 1);
      expect(await runner().run(manual: true), SynthesisRunResult.completed);
      expect(sessions(), hasLength(1));
      final r = await reload(a);
      expect(r.state, ThoughtState.synthesized);
      expect(r.synthesisAttempts, 0);
      expect(r.failureReason, isNull);
    });

    test('nothing to do without eligible thoughts or flagged sessions', () async {
      await thought('', 0);
      await thought('Done already.', 1, state: ThoughtState.synthesized);
      expect(await runner().run(manual: true), SynthesisRunResult.nothingToDo);
      expect(log, isEmpty);
      expect(runningChanges, isEmpty);
    });

    test('busy while capture is active', () async {
      await thought('Refactor the queue.', 0);
      captureActive = true;
      final r = runner();
      expect(await r.run(manual: true), SynthesisRunResult.busy);
      expect(r.isRunning, isFalse);
      expect(log, isEmpty);
      expect(arbiter.holder, isNull);
    });

    test('busy while the speech model is in use', () async {
      await thought('Refactor the queue.', 0);
      final gate = Completer<void>();
      final task = lifecycle.runWithModels(() => gate.future);
      await Future<void>.delayed(Duration.zero);
      expect(await runner().run(manual: true), SynthesisRunResult.busy);
      gate.complete();
      await task;
      expect(log.where((e) => e.startsWith('llm-load')), isEmpty);
    });

    test('busy while speech holds the residency slot', () async {
      await thought('Refactor the queue.', 0);
      await arbiter.acquireSpeech();
      expect(await runner().run(manual: true), SynthesisRunResult.busy);
      expect(arbiter.holder, HeavyModel.speech);
      expect(log, isEmpty);
    });

    test('no chosen language model: noModel before anything is evicted, loaded or counted', () async {
      final a = await thought('Refactor the queue.', 0);
      await lifecycle.ensureModelsLoaded();
      log.clear();
      activeProfile = null;
      final saves = notes.saves.length;

      expect(await runner().run(manual: true), SynthesisRunResult.noModel);
      expect(await runner().run(manual: false), SynthesisRunResult.noModel);

      expect(log, isEmpty, reason: 'the speech model stays resident and nothing is loaded');
      expect(lifecycle.state, ModelLifecycleState.ready);
      expect(arbiter.holder, HeavyModel.speech, reason: 'the resident speech model was not evicted');
      expect(runningChanges, isEmpty);
      expect(notes.saves.length, saves, reason: 'no attempt was counted');
      expect((await reload(a)).synthesisAttempts, 0);
      expect(sessions(), isEmpty);
    });

    test('the profile is resolved once per run and names the file that is loaded', () async {
      await thought('Refactor the queue.', 0);
      var resolved = 0;
      final r = SynthesisRunner(
        notes: notes,
        sessions: app().read(synthesisRepositoryProvider.notifier),
        readSessions: () => app().read(synthesisRepositoryProvider),
        llm: llm,
        lifecycle: lifecycle,
        arbiter: arbiter,
        profile: () {
          resolved++;
          return SynthesisModelProfile.qwen3_1_7b;
        },
        isCaptureActive: () => false,
        modelsDir: () async => '/models',
      );

      expect(await r.run(manual: true), SynthesisRunResult.completed);

      expect(resolved, 1);
      expect(log, contains('llm-load:/models/qwen3-1.7b.gguf'));
    });

    test('evicts the speech model before loading the language model', () async {
      await thought('Refactor the queue.', 0);
      await lifecycle.ensureModelsLoaded();

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      expect(log.indexOf('stt-dispose'), lessThan(log.indexOf('llm-load:/models/${SynthesisModelProfile.qwen3_4b.modelFileName}')));
      expect(lifecycle.state, ModelLifecycleState.unloaded);
    });

    test('an engine error fails the run, keeps the start-of-run attempt and releases the model', () async {
      final a = await thought('Refactor the queue.', 0);
      engine.responder = (p) => throw Exception('native fault');

      expect(await runner().run(manual: false), SynthesisRunResult.failed);

      expect(sessions(), isEmpty);
      final r = await reload(a);
      expect(r.state, ThoughtState.processed);
      expect(r.synthesisAttempts, 1);
      expect(runningChanges, [true, false]);
      expectModelReleased();
    });

    test('a load failure fails the run and releases the slot', () async {
      await thought('Refactor the queue.', 0);
      final r = SynthesisRunner(
        notes: notes,
        sessions: app().read(synthesisRepositoryProvider.notifier),
        readSessions: () => app().read(synthesisRepositoryProvider),
        llm: llm,
        lifecycle: lifecycle,
        arbiter: arbiter,
        profile: () => _folderStructured,
        isCaptureActive: () => false,
        modelsDir: () async => null,
      );
      expect(await r.run(manual: true), SynthesisRunResult.failed);
      expect(arbiter.holder, isNull);
      expect(r.isRunning, isFalse);
      expect((await notes.getAllNotes()).single.synthesisAttempts, 1);
    });

    // Decision 2026-11-27: a write turn a recording interrupts is finished and committed first.
    test('a recording during a write turn lets it finish and commit, then stops before the next turn', () async {
      final a = await thought('Refactor the queue.', 0);
      final b = await thought('Clean the home office.', 5);
      var writes = 0;
      final held = Completer<void>();
      final release = Completer<void>();
      engine.responder = (p) {
        if (isOrganise(p)) return defaultReply(p);
        if (++writes > 1) return defaultReply(p);
        held.complete();
        return release.future.then((_) => defaultReply(p));
      };

      final run = runner().run(manual: false);
      await held.future;
      final speech = lifecycle.ensureModelsLoaded(reason: 'recording');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(arbiter.holder, HeavyModel.language, reason: 'the write turn is still going');
      expect(log, isNot(contains('stt-load')));
      release.complete();

      expect(await run, SynthesisRunResult.preempted);
      await speech;
      expect(writes, 1, reason: 'no turn starts once the speech model is asked for');
      expect(sessions().single.folder, 'Work');
      expect(sessions().single.synthesizedContent, 'Refactor the queue.');
      expect((await reload(a)).state, ThoughtState.synthesized);
      final rb = await reload(b);
      expect(rb.state, ThoughtState.processed);
      expect(rb.synthesisAttempts, 0);
      expect(log.indexOf('llm-dispose'), lessThan(log.indexOf('stt-load')));
      expect(arbiter.holder, HeavyModel.speech);
      expect(lifecycle.state, ModelLifecycleState.ready);
      expect(llm.isInitialized, isFalse);
      expect(runningChanges, [true, false]);
    });

    test('a recording during the last write turn lets the run complete; speech loads after', () async {
      final a = await thought('Refactor the queue.', 0);
      final held = Completer<void>();
      final release = Completer<void>();
      engine.responder = (p) {
        if (isOrganise(p)) return defaultReply(p);
        held.complete();
        return release.future.then((_) => defaultReply(p));
      };

      final run = runner().run(manual: false);
      await held.future;
      final speech = lifecycle.ensureModelsLoaded(reason: 'recording');
      release.complete();

      expect(await run, SynthesisRunResult.completed);
      await speech;
      expect(sessions().single.synthesizedContent, 'Refactor the queue.');
      expect((await reload(a)).state, ThoughtState.synthesized);
      expect(log.indexOf('llm-dispose'), lessThan(log.indexOf('stt-load')));
      expect(arbiter.holder, HeavyModel.speech);
    });

    test('a recording during the organise turn still stops the run at once', () async {
      final a = await thought('Refactor the queue.', 0);
      final held = Completer<void>();
      engine.responder = (p) {
        if (!held.isCompleted) held.complete();
        return null;
      };

      final run = runner().run(manual: false);
      await held.future;
      await lifecycle.ensureModelsLoaded(reason: 'recording');

      expect(await run, SynthesisRunResult.preempted);
      expect(engine.prompts, hasLength(1));
      expect(sessions(), isEmpty);
      expect((await reload(a)).state, ThoughtState.processed);
      expect(arbiter.holder, HeavyModel.speech);
    });

    test('a recording during model load preempts the run once the load settles', () async {
      final a = await thought('Refactor the queue.', 0);
      engine.loadGate = Completer<void>();

      final run = runner().run(manual: false);
      await until(() => log.any((e) => e.startsWith('llm-load')));
      final speech = lifecycle.ensureModelsLoaded(reason: 'recording');
      engine.loadGate!.complete();

      expect(await run, SynthesisRunResult.preempted);
      await speech;
      expect(arbiter.holder, HeavyModel.speech);
      expect(engine.prompts, isEmpty);
      expect((await reload(a)).synthesisAttempts, 0);
    });

    test('the language model is fully disposed before the slot is released at the end of a run', () async {
      await thought('Refactor the queue.', 0);
      final gate = engine.disposeGate = Completer<void>();

      final run = runner().run(manual: false);
      await until(() => engine.disposeStarted);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(arbiter.holder, HeavyModel.language);
      gate.complete();

      expect(await run, SynthesisRunResult.completed);
      expectModelReleased();
    });

    test('a preempting recording loads speech only after the language model is fully disposed', () async {
      await thought('Refactor the queue.', 0);
      final held = Completer<void>();
      engine.responder = (p) {
        if (!held.isCompleted) held.complete();
        return null;
      };
      final gate = engine.disposeGate = Completer<void>();

      final run = runner().run(manual: false);
      await held.future;
      final speech = lifecycle.ensureModelsLoaded(reason: 'recording');
      await until(() => engine.disposeStarted);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(arbiter.holder, HeavyModel.language);
      expect(log, isNot(contains('stt-load')));
      gate.complete();

      expect(await run, SynthesisRunResult.preempted);
      await speech;
      expect(log.indexOf('llm-dispose'), lessThan(log.indexOf('stt-load')));
      expect(arbiter.holder, HeavyModel.speech);
    });

    test('a flagged session is rewritten from its thoughts and the flag cleared', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      final y = await thought('Move it to Monday.', 10, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Stale merged text.', [x, y], reprocessing: true));

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      final s = sessions().single;
      expect(s.synthesizedContent, 'Plan the release. Move it to Monday.');
      expect(s.isReprocessing, isFalse);
      expect(s.isUnread, isTrue);
      expect(engine.prompts.where(isOrganise), isEmpty);
    });

    test('a flagged session whose rewrite reply is invalid keeps its note, is no longer flagged and logs a warning',
        () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Stale.', [x], reprocessing: true));
      engine.responder = (p) => '';
      final logger = RecordingLogger();

      expect(await runner(logger: logger).run(manual: false), SynthesisRunResult.completed);

      expect(sessions().single.isReprocessing, isFalse);
      expect(sessions().single.synthesizedContent, 'Stale.');
      expect(logger.warnings.where((w) => w.contains('No valid rewrite')), hasLength(1));
      await app().read(synthesisRepositoryProvider.notifier).pendingWrites;
      expect((await store.loadAll()).single.isReprocessing, isFalse);
    });

    // Decision 2026-11-27: the rewrite turn a recording interrupts is finished and committed;
    // the sessions not reached stay flagged for the next run.
    test('a recording during a rewrite turn lets it finish and commit; the next flagged session waits', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      final y = await thought('Book the venue.', 300, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Stale.', [x], reprocessing: true));
      await storeSession(session('s2', 'Work', 'Stale.', [y], reprocessing: true));
      final held = Completer<void>();
      final release = Completer<void>();
      engine.responder = (p) {
        if (held.isCompleted) return defaultReply(p);
        held.complete();
        return release.future.then((_) => defaultReply(p));
      };

      final run = runner().run(manual: false);
      await held.future;
      final speech = lifecycle.ensureModelsLoaded(reason: 'recording');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(arbiter.holder, HeavyModel.language);
      release.complete();

      expect(await run, SynthesisRunResult.preempted);
      await speech;
      expect(engine.prompts, hasLength(1));
      final rewritten = sessions().where((s) => !s.isReprocessing).toList();
      final waiting = sessions().where((s) => s.isReprocessing).toList();
      expect(rewritten, hasLength(1));
      expect(rewritten.single.synthesizedContent, rewritten.single.originNotes.single.cleanedText);
      expect(waiting, hasLength(1));
      expect(waiting.single.synthesizedContent, 'Stale.');
      expect(arbiter.holder, HeavyModel.speech);
    });

    test('a run with no thoughts waiting but a flagged session does the rewrite', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Stale.', [x], reprocessing: true));

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      expect(engine.prompts, hasLength(1));
      expect(sessions().single.synthesizedContent, 'Plan the release.');
      expect(sessions().single.isReprocessing, isFalse);
    });

    test('a flagged session without thoughts is removed', () async {
      await storeSession(session('s1', 'Work', 'Empty.', [], reprocessing: true));

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      expect(sessions(), isEmpty);
    });

    test('a second run while one is in progress is busy', () async {
      await thought('Refactor the queue.', 0);
      engine.loadGate = Completer<void>();
      final r = runner();

      final first = r.run(manual: true);
      expect(r.isRunning, isTrue);
      expect(await r.run(manual: true), SynthesisRunResult.busy);
      engine.loadGate!.complete();

      expect(await first, SynthesisRunResult.completed);
      expect(r.isRunning, isFalse);
    });

    test('every run reports how it ended once it is no longer running; a refused second run does not', () async {
      final ended = <(SynthesisRunResult, bool)>[];
      late SynthesisRunner r;
      final c = app();
      r = SynthesisRunner(
        notes: notes,
        sessions: c.read(synthesisRepositoryProvider.notifier),
        readSessions: () => c.read(synthesisRepositoryProvider),
        llm: llm,
        lifecycle: lifecycle,
        arbiter: arbiter,
        profile: () => activeProfile,
        isCaptureActive: () => captureActive,
        modelsDir: () async => '/models',
        onRunEnded: (result) => ended.add((result, r.isRunning)),
      );

      expect(await r.run(manual: false), SynthesisRunResult.nothingToDo);
      await thought('Refactor the queue.', 0);
      captureActive = true;
      expect(await r.run(manual: false), SynthesisRunResult.busy);
      captureActive = false;
      engine.loadGate = Completer<void>();
      final run = r.run(manual: false);
      expect(await r.run(manual: false), SynthesisRunResult.busy);
      engine.loadGate!.complete();
      expect(await run, SynthesisRunResult.completed);

      expect(ended, [
        (SynthesisRunResult.nothingToDo, false),
        (SynthesisRunResult.busy, false),
        (SynthesisRunResult.completed, false),
      ]);
    });

    test('the run-end provider counts every end, so the same result twice is two changes', () {
      final c = app();
      final changes = <SynthesisRunResult?>[];
      c.listen(synthesisRunEndProvider, (_, end) => changes.add(end.result));
      c.read(synthesisRunEndProvider.notifier).ended(SynthesisRunResult.completed);
      c.read(synthesisRunEndProvider.notifier).ended(SynthesisRunResult.completed);
      expect(changes, [SynthesisRunResult.completed, SynthesisRunResult.completed]);
    });
  });

  group('a deleted or edited thought leaves its note consistent', () {
    ThoughtActions actions(SynthesisRunner r, List<Future<SynthesisRunResult>> runs) => ThoughtActions(
          notes: notes,
          sessions: app().read(synthesisRepositoryProvider.notifier),
          startRewrite: () {
            final run = r.run(manual: true);
            runs.add(run);
            return run;
          },
        );

    test('deleting a synthesized thought rewrites its note without it and clears the flag', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      final y = await thought('Move it to Monday.', 10, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Plan the release. Move it to Monday.', [x, y]));
      final r = runner();
      final runs = <Future<SynthesisRunResult>>[];
      app().read(synthesisRepositoryProvider);

      await actions(r, runs).delete(y);

      expect(runs, hasLength(1));
      expect(await runs.single, SynthesisRunResult.completed);
      final s = sessions().single;
      expect(s.synthesizedContent, 'Plan the release.');
      expect(s.originNotes.map((o) => o.id), [x.id]);
      expect(s.isReprocessing, isFalse);
      expect(engine.prompts.single, isNot(contains('Monday')));
    });

    test('editing a synthesized thought rewrites its note with the new text', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      final y = await thought('Move it to Monday.', 10, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Plan the release. Move it to Monday.', [x, y]));
      final r = runner();
      final runs = <Future<SynthesisRunResult>>[];
      app().read(synthesisRepositoryProvider);

      await actions(r, runs).editText(y, 'Move it to Tuesday.');

      expect(await runs.single, SynthesisRunResult.completed);
      expect(sessions().single.synthesizedContent, 'Plan the release. Move it to Tuesday.');
      expect(sessions().single.isReprocessing, isFalse);
    });

    test('a rewrite that cannot start now (busy) leaves the session flagged for the next run', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      final y = await thought('Move it to Monday.', 10, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Plan the release. Move it to Monday.', [x, y]));
      final r = runner();
      final runs = <Future<SynthesisRunResult>>[];
      app().read(synthesisRepositoryProvider);
      captureActive = true;

      await actions(r, runs).delete(y);

      expect(await runs.single, SynthesisRunResult.busy);
      expect(sessions().single.isReprocessing, isTrue);
      captureActive = false;
      expect(await r.run(manual: false), SynthesisRunResult.completed);
      expect(sessions().single.synthesizedContent, 'Plan the release.');
      expect(sessions().single.isReprocessing, isFalse);
    });

    test('a thought deleted while its note is being rewritten is left out by a second rewrite in the same run',
        () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      final y = await thought('Move it to Monday.', 10, state: ThoughtState.synthesized);
      final z = await thought('Tell the team.', 20, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x, y, z], reprocessing: true));
      final r = runner();
      final runs = <Future<SynthesisRunResult>>[];
      final gate = Completer<void>();
      final firstWriteSent = Completer<void>();
      engine.responder = (p) async {
        if (!firstWriteSent.isCompleted) {
          firstWriteSent.complete();
          await gate.future;
        }
        return defaultReply(p);
      };

      final run = r.run(manual: false);
      await firstWriteSent.future;
      await actions(r, runs).delete(z);
      expect(await runs.single, SynthesisRunResult.busy);
      gate.complete();

      expect(await run, SynthesisRunResult.completed);
      final s = sessions().single;
      expect(s.synthesizedContent, 'Plan the release. Move it to Monday.');
      expect(s.isReprocessing, isFalse);
      expect(engine.prompts, hasLength(2));
    });

    test('a waiting thought deleted while its note is being written is not brought back', () async {
      final a = await thought('Refactor the queue.', 0);
      final b = await thought('Ship the capsule.', 5);
      final gate = Completer<void>();
      final writeSent = Completer<void>();
      engine.responder = (p) async {
        if (!isOrganise(p) && !writeSent.isCompleted) {
          writeSent.complete();
          await gate.future;
        }
        return defaultReply(p);
      };
      final r = runner();

      final run = r.run(manual: false);
      await writeSent.future;
      await notes.deleteNote(b.id);
      gate.complete();

      expect(await run, SynthesisRunResult.completed);
      expect(await notes.getNoteById(b.id), isNull);
      final s = sessions().single;
      expect(s.originNotes.map((o) => o.id), [a.id]);
      expect(s.synthesizedContent, 'Refactor the queue.', reason: 'rewritten from the thoughts that are left');
      expect(s.isReprocessing, isFalse);
    });
  });

  // User decision 2026-12-09 (second review of 40 sessions: "you can proceed with finishing whatever is
  // pending"), after 2026-12-04 (one note per subject), 2026-12-07 `b-shape` and `c-small`: a run with the
  // profiles as shipped.
  group('the shipped profiles', () {
    /// Answers every turn of either filing: the same-matter question 'other', a folder turn Work for every
    /// item, and a write turn with a title and each thought as a point, which the checklist form arranges.
    String reply(String prompt) {
      if (prompt.contains(sameMatterSystem)) return 'other';
      if (isOrganise(prompt)) {
        final items = RegExp(r'^(\d+)\. ', multiLine: true).allMatches(prompt.split(RegExp(r'(Thoughts|Notes):\n')).last);
        return [for (final m in items) '${m[1]}: Work'].join('\n');
      }
      return '**Work items**\n\n${[for (final t in promptThoughts(prompt)) '- $t'].join('\n')}';
    }

    test('the Qwen3 4B files each subject into its own note, even in one folder and time window, and writes the checklist form',
        () async {
      await thought('Refactor the queue.', 0);
      await thought('Fix the build script.', 5);
      engine.responder = reply;
      activeProfile = SynthesisModelProfile.qwen3_4b;

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      expect(engine.prompts.where((p) => p.contains(sameMatterSystem)), hasLength(1), reason: 'the second thought is asked about the first');
      expect(sessions(), hasLength(2));
      expect({for (final s in sessions()) s.folder}, {'Work'});
      expect({for (final s in sessions()) s.appliedStyleId}, {'organised'});
      final writes = engine.prompts.where((p) => !p.contains(sameMatterSystem) && !isOrganise(p)).toList();
      expect(writes, hasLength(2));
      for (final p in writes) {
        expect(p, contains(checklistWriteSystem));
      }
      expect({for (final s in sessions()) s.synthesizedContent.contains('Refactor the queue.')}, {true, false});
    });

    // Round 8, answer r8-01 (2026-12-12): the note of a subject the model cannot write is the thought in
    // its own words, whichever way the thoughts were filed.
    test('the Qwen3 4B keeps in its own words the subject whose note it cannot write, and writes the other', () async {
      final a = await thought('Refactor the queue.', 0);
      final b = await thought('Fix the build script.', 5);
      engine.responder = (p) => !p.contains(sameMatterSystem) && !isOrganise(p) && p.contains('Refactor') ? '' : reply(p);
      activeProfile = SynthesisModelProfile.qwen3_4b;

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      expect(sessions(), hasLength(2));
      final own = sessions().singleWhere((s) => s.isOwnWords);
      expect(own.synthesizedContent, 'Refactor the queue.');
      expect(own.folder, 'Work');
      final written = sessions().singleWhere((s) => !s.isOwnWords);
      expect(written.synthesizedContent, contains('Fix the build script.'));
      for (final n in [a, b]) {
        final r = await reload(n);
        expect(r.state, ThoughtState.synthesized);
        expect(r.failureReason, isNull);
      }
    });

    test('the Qwen3 1.7B keeps the grouping by folder and time: one note for both thoughts, written in the checklist form',
        () async {
      await thought('Refactor the queue.', 0);
      await thought('Fix the build script.', 5);
      engine.responder = reply;
      activeProfile = SynthesisModelProfile.qwen3_1_7b;

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      expect(engine.prompts.where((p) => p.contains(sameMatterSystem)), isEmpty, reason: 'no same-matter question');
      expect(sessions(), hasLength(1));
      expect(sessions().single.folder, 'Work');
      expect(sessions().single.synthesizedContent, allOf(contains('Refactor the queue.'), contains('Fix the build script.')));
      final writes = engine.prompts.where((p) => !isOrganise(p)).toList();
      expect(writes, hasLength(1));
      expect(writes.single, contains(checklistWriteSystem));
    });
  });

  group('note styles', () {
    /// Write turns answer as Key points: a title and one bullet per thought, verbatim.
    String bulletReply(String p) =>
        isOrganise(p) ? defaultReply(p) : '**Note**\n\n${promptThoughts(p).map((t) => '- $t').join('\n')}';

    test('a restyled session is rewritten with its style\'s prompt; the run logs the model and the styles', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x], reprocessing: true, style: 'journal'));
      final logger = RecordingLogger();
      final outcomes = <String>[];

      expect(await runner(logger: logger, onRewriteFinished: (id, style, f) => outcomes.add('$id $style $f'))
          .run(manual: true), SynthesisRunResult.completed);

      expect(engine.prompts.single, contains(noteStyleById('journal').systemPrompt));
      final s = sessions().single;
      expect(s.synthesizedContent, 'Plan the release.');
      expect(s.appliedStyleId, 'journal');
      expect(s.isReprocessing, isFalse);
      expect(outcomes, ['s1 journal null']);
      expect(logger.infos.where((l) => l.startsWith('[Synthesis] Run started (manual): model qwen3-4b.gguf, ')),
          hasLength(1));
      expect(logger.infos.firstWhere((l) => l.startsWith('[Synthesis] Run started')), contains('journal'));
    });

    test('a new session is written organised', () async {
      await thought('Refactor the queue.', 0);
      final logger = RecordingLogger();

      expect(await runner(logger: logger).run(manual: false), SynthesisRunResult.completed);

      expect(engine.prompts.last, contains(noteStyleById('organised').systemPrompt));
      expect(sessions().single.appliedStyleId, 'organised');
      expect(logger.infos.first, startsWith('[Synthesis] Run started (automatic): model qwen3-4b.gguf, 1 thought(s) waiting'));
    });

    test('a new session is written in its folder\'s default style and keeps it', () async {
      await thought('Refactor the queue.', 0);
      final c = app();
      final folderNotifier = c.read(foldersProvider.notifier);
      await folderNotifier.loaded;
      expect(await folderNotifier.updateDefaultStyle('Work', 'journal'), FolderChange.done);
      final outcomes = <String>[];

      expect(
          await runner(folders: () async => c.read(foldersProvider), onRewriteFinished: (id, s, f) => outcomes.add('$s $f'))
              .run(manual: false),
          SynthesisRunResult.completed);

      expect(engine.prompts.last, contains(noteStyleById('journal').systemPrompt));
      expect(engine.prompts.last, contains(noteStyleById('journal').request));
      final s = sessions().single;
      expect(s.folder, 'Work');
      expect(s.appliedStyleId, 'journal');
      expect(s.synthesizedContent, 'Refactor the queue.');
      expect(outcomes, ['journal null']);
      await app().read(synthesisRepositoryProvider.notifier).pendingWrites;
      expect((await store.loadAll()).single.appliedStyleId, 'journal');
    });

    // Round 8, answer r8-01 (2026-12-12): was 'a new session whose reply breaks its folder's style is not
    // created; the thought stays in Capture' (no session, the thought processed). The model's reply
    // still breaks the style, so no note is written in it; the thought is now a note in its own words.
    test('a new session whose reply breaks its folder\'s style is not written in it; the thought becomes a note in its own words',
        () async {
      final a = await thought('Refactor the queue.', 0);
      engine.responder = bulletReply;

      expect(
          await runner(folders: () async => const [
                FolderDefinition(name: 'Work', description: 'w', defaultStyleId: 'journal'),
                FolderDefinition(name: 'Uncategorized', description: 'u'),
              ]).run(manual: false),
          SynthesisRunResult.completed);

      final s = sessions().single;
      expect(s.appliedStyleId, ownWordsStyleId);
      expect(s.synthesizedContent, '**Note**\n\nRefactor the queue.',
          reason: 'the title of the reply, then the thought as said, not the bullets that broke the Journal form');
      expect((await reload(a)).state, ThoughtState.synthesized);
    });

    test('a style picked by hand stays when later thoughts join, whatever the folder\'s default', () async {
      final old = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', '**Note**\n\n- Plan the release.', [old], style: 'bullets'));
      await thought('Move it to Monday.', 10);
      engine.responder = bulletReply;

      expect(
          await runner(folders: () async => const [
                FolderDefinition(name: 'Work', description: 'w', defaultStyleId: 'journal'),
                FolderDefinition(name: 'Uncategorized', description: 'u'),
              ]).run(manual: false),
          SynthesisRunResult.completed);

      expect(engine.prompts.last, contains(noteStyleById('bullets').systemPrompt));
      final s = sessions().single;
      expect(s.appliedStyleId, 'bullets');
      expect(s.synthesizedContent, '**Note**\n\n- Plan the release.\n- Move it to Monday.');
    });

    test('a thought joining a styled session is written in that style', () async {
      final old = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', '**Note**\n\n- Plan the release.', [old], style: 'bullets'));
      final a = await thought('Move it to Monday.', 10);
      engine.responder = bulletReply;

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      expect(engine.prompts.last, contains(noteStyleById('bullets').systemPrompt));
      final s = sessions().single;
      expect(s.synthesizedContent, '**Note**\n\n- Plan the release.\n- Move it to Monday.');
      expect(s.appliedStyleId, 'bullets');
      expect((await reload(a)).state, ThoughtState.synthesized);
    });

    test('a failed rewrite reports its style and why', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x], reprocessing: true, style: 'bullets'));
      final outcomes = <String>[];
      // Not a list: the Key points form is broken.
      engine.responder = defaultReply;

      expect(await runner(onRewriteFinished: (id, style, f) => outcomes.add('$id $style $f')).run(manual: true),
          SynthesisRunResult.completed);

      expect(sessions().single.synthesizedContent, 'Old.');
      expect(sessions().single.isReprocessing, isFalse);
      expect(outcomes, ['s1 bullets no valid reply']);
    });

    test('a style applied while the session is being written is rewritten in that style in the same run', () async {
      final old = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Plan the release.', [old]));
      await thought('Move it to Monday.', 10);
      final gate = Completer<void>();
      final writeSent = Completer<void>();
      engine.responder = (p) async {
        if (!isOrganise(p) && !writeSent.isCompleted) {
          writeSent.complete();
          await gate.future;
        }
        return bulletReply(p);
      };
      final r = runner();

      final run = r.run(manual: false);
      await writeSent.future;
      app().read(synthesisRepositoryProvider.notifier).applyStyle('s1', 'bullets');
      gate.complete();

      expect(await run, SynthesisRunResult.completed);
      expect(engine.prompts, hasLength(3));
      expect(engine.prompts.last, contains(noteStyleById('bullets').systemPrompt));
      final s = sessions().single;
      expect(s.appliedStyleId, 'bullets');
      expect(s.synthesizedContent, '**Note**\n\n- Plan the release.\n- Move it to Monday.');
      expect(s.isReprocessing, isFalse);
    });
  });

  group('restyling a note', () {
    late List<RestyleNotice> notices;
    late List<Future<SynthesisRunResult>> runs;

    setUp(() {
      notices = [];
      runs = [];
    });

    SessionActions actions({List<FolderDefinition> folders = defaultFolders}) {
      late SessionActions a;
      final r = runner(folders: () async => folders, onRewriteFinished: (id, style, f) => a.rewriteFinished(id, style, f));
      return a = SessionActions(
        sessions: app().read(synthesisRepositoryProvider.notifier),
        startRun: () {
          final run = r.run(manual: true);
          runs.add(run);
          return run;
        },
        notify: notices.add,
        folders: () async => folders,
      );
    }

    const styledFolders = [
      FolderDefinition(name: 'Work', description: 'w'),
      FolderDefinition(name: 'Personal', description: 'p', defaultStyleId: 'journal'),
      FolderDefinition(name: 'Uncategorized', description: 'u'),
    ];

    test('a thought moved out into its own note is written in its folder\'s default style', () async {
      final x = await thought('Plan the trip home.', 0, state: ThoughtState.synthesized);
      final y = await thought('Call mum at home.', 10, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Personal', 'Old.', [x, y]));
      app().read(synthesisRepositoryProvider);

      await actions(folders: styledFolders).moveThoughtOut('s1', y.id);

      final moved = sessions().firstWhere((s) => s.clusterId != 's1');
      expect(moved.folder, 'Personal');
      expect(moved.appliedStyleId, 'journal');
      expect(moved.isReprocessing, isTrue, reason: 'flagged at once, before the run ends');
      expect(await runs.single, SynthesisRunResult.completed);
      expect(engine.prompts.where((p) => p.contains(noteStyleById('journal').systemPrompt)), hasLength(1));
      final written = sessions().firstWhere((s) => s.clusterId == moved.clusterId);
      expect(written.originNotes.single.id, y.id);
      expect(written.synthesizedContent, 'Call mum at home.');
      expect(written.appliedStyleId, 'journal');
      expect(written.isReprocessing, isFalse);
      final source = sessions().firstWhere((s) => s.clusterId == 's1');
      expect(source.originNotes.single.id, x.id);
      expect(source.synthesizedContent, 'Plan the trip home.');
      expect(source.isReprocessing, isFalse);
      expect(notices, isEmpty);
    });

    test('a thought moved out of a folder whose default is organised is written organised', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      final y = await thought('Book the venue.', 10, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x, y]));
      app().read(synthesisRepositoryProvider);

      await actions(folders: styledFolders).moveThoughtOut('s1', y.id);

      final moved = sessions().firstWhere((s) => s.clusterId != 's1');
      expect(moved.appliedStyleId, defaultNoteStyleId);
      expect(moved.isReprocessing, isTrue);
      expect(await runs.single, SynthesisRunResult.completed);
      final written = sessions().firstWhere((s) => s.clusterId == moved.clusterId);
      expect(written.synthesizedContent, 'Book the venue.');
      expect(written.isReprocessing, isFalse);
      expect(sessions().firstWhere((s) => s.clusterId == 's1').synthesizedContent, 'Plan the release.');
    });

    test('moving out a thought of an unknown session changes nothing and starts no run', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x]));
      app().read(synthesisRepositoryProvider);

      await actions(folders: styledFolders).moveThoughtOut('missing', x.id);

      expect(sessions().single.clusterId, 's1');
      expect(runs, isEmpty);
    });

    test('moving a note to a folder with the same default style only changes its folder', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x]));
      app().read(synthesisRepositoryProvider);

      await actions(folders: styledFolders).moveToFolder('s1', 'Uncategorized');

      final s = sessions().single;
      expect(s.folder, 'Uncategorized');
      expect(s.appliedStyleId, 'organised');
      expect(s.isReprocessing, isFalse);
      expect(s.synthesizedContent, 'Old.');
      expect(runs, isEmpty);
    });

    test('moving a note to a folder with another default style rewrites it in that style', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x]));
      app().read(synthesisRepositoryProvider);

      await actions(folders: styledFolders).moveToFolder('s1', 'Personal');

      expect(sessions().single.folder, 'Personal');
      expect(sessions().single.appliedStyleId, 'journal');
      expect(sessions().single.isReprocessing, isTrue, reason: 'flagged at once, before the run ends');
      expect(await runs.single, SynthesisRunResult.completed);
      expect(engine.prompts.single, contains(noteStyleById('journal').systemPrompt));
      final s = sessions().single;
      expect(s.synthesizedContent, 'Plan the release.');
      expect(s.appliedStyleId, 'journal');
      expect(s.isReprocessing, isFalse);
      expect(notices, isEmpty);
    });

    test('a move whose rewrite is invalid keeps the folder, restores the style and says so', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x], style: 'bullets'));
      app().read(synthesisRepositoryProvider);
      engine.responder = (p) => '';

      await actions(folders: styledFolders).moveToFolder('s1', 'Personal');
      expect(await runs.single, SynthesisRunResult.completed);

      final s = sessions().single;
      expect(s.folder, 'Personal');
      expect(s.appliedStyleId, 'bullets');
      expect(s.synthesizedContent, 'Old.');
      expect(s.isReprocessing, isFalse);
      expect(notices.single.message, 'Could not rewrite this note as "Journal entry". It is unchanged.');
    });

    test('moving a note to a folder that no longer exists only changes its folder', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x], style: 'bullets'));
      app().read(synthesisRepositoryProvider);

      await actions(folders: styledFolders).moveToFolder('s1', 'Gone');

      expect(sessions().single.folder, 'Gone');
      expect(sessions().single.appliedStyleId, 'bullets');
      expect(runs, isEmpty);
    });

    test('applying a style starts a run; a valid rewrite clears the flag and keeps the new style', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x]));
      app().read(synthesisRepositoryProvider);

      await actions().applyStyle('s1', 'journal');

      expect(sessions().single.isReprocessing, isTrue, reason: 'flagged at once, before the run ends');
      expect(sessions().single.appliedStyleId, 'journal');
      expect(runs, hasLength(1));
      expect(await runs.single, SynthesisRunResult.completed);
      final s = sessions().single;
      expect(s.synthesizedContent, 'Plan the release.');
      expect(s.appliedStyleId, 'journal');
      expect(s.isReprocessing, isFalse);
      expect(notices, isEmpty);
    });

    test('an invalid rewrite keeps the note, clears the flag, puts the previous style back and says so', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', '**Plan**\n\n- Plan the release.', [x], style: 'bullets'));
      app().read(synthesisRepositoryProvider);
      engine.responder = (p) => '';

      await actions().applyStyle('s1', 'journal');
      expect(await runs.single, SynthesisRunResult.completed);

      final s = sessions().single;
      expect(s.synthesizedContent, '**Plan**\n\n- Plan the release.');
      expect(s.isReprocessing, isFalse);
      expect(s.appliedStyleId, 'bullets');
      expect(notices.single.clusterId, 's1');
      expect(notices.single.message, 'Could not rewrite this note as "Journal entry". It is unchanged.');
      await app().read(synthesisRepositoryProvider.notifier).pendingWrites;
      expect((await store.loadAll()).single.appliedStyleId, 'bullets');
    });

    test('a session too long for a short summary is reported as such without asking the model', () async {
      final x = await thought(List.filled(300, 'word').join(' '), 0, state: ThoughtState.synthesized);
      final y = await thought(List.filled(300, 'more').join(' '), 10, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x, y]));
      app().read(synthesisRepositoryProvider);

      await actions().applyStyle('s1', 'concise');
      expect(await runs.single, SynthesisRunResult.completed);

      expect(engine.prompts, isEmpty);
      expect(sessions().single.synthesizedContent, 'Old.');
      expect(sessions().single.appliedStyleId, 'organised');
      expect(sessions().single.isReprocessing, isFalse);
      expect(notices.single.message, 'This note is too long for a short summary. It is unchanged.');
    });

    test('a restyle that cannot run now stays pending and still restores the previous style when it fails later',
        () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x], style: 'casual'));
      app().read(synthesisRepositoryProvider);
      final a = actions();
      captureActive = true;

      await a.applyStyle('s1', 'journal');
      expect(await runs.single, SynthesisRunResult.busy);
      expect(sessions().single.isReprocessing, isTrue);
      expect(sessions().single.appliedStyleId, 'journal');

      // A second style before the first was written: the note is still the casual one.
      captureActive = false;
      engine.responder = (p) => '';
      await a.applyStyle('s1', 'bullets');
      expect(await runs.last, SynthesisRunResult.completed);

      expect(sessions().single.appliedStyleId, 'casual');
      expect(notices.single.message, 'Could not rewrite this note as "Key points". It is unchanged.');
    });

    test('a restyle not known to this launch (after a restart) falls back to organised when it fails', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x], reprocessing: true, style: 'journal'));
      app().read(synthesisRepositoryProvider);
      final a = actions();
      engine.responder = (p) => '';

      expect(await runner(onRewriteFinished: a.rewriteFinished).run(manual: false), SynthesisRunResult.completed);

      expect(sessions().single.appliedStyleId, 'organised');
      expect(sessions().single.synthesizedContent, 'Old.');
      expect(notices.single.message, 'Could not rewrite this note as "Journal entry". It is unchanged.');
    });

    test('a failed rewrite of an organised note changes no style and publishes nothing', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x], reprocessing: true));
      app().read(synthesisRepositoryProvider);
      final a = actions();
      engine.responder = (p) => '';

      expect(await runner(onRewriteFinished: a.rewriteFinished).run(manual: false), SynthesisRunResult.completed);

      expect(sessions().single.appliedStyleId, 'organised');
      expect(notices, isEmpty);
    });

    test('a valid restyle forgets the previous style, so a later failed rewrite keeps the chosen one', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      final y = await thought('Move it to Monday.', 10, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x, y]));
      app().read(synthesisRepositoryProvider);
      final a = actions();

      await a.applyStyle('s1', 'journal');
      expect(await runs.single, SynthesisRunResult.completed);
      expect(sessions().single.appliedStyleId, 'journal');

      // A thought edit later flags a rewrite that fails: the journal style stays chosen, no notice.
      app().read(synthesisRepositoryProvider.notifier).updateThoughtText(y.id, 'Move it to Tuesday.');
      engine.responder = (p) => '';
      expect(await runner(onRewriteFinished: a.rewriteFinished).run(manual: false), SynthesisRunResult.completed);
      expect(sessions().single.appliedStyleId, 'journal');
      expect(sessions().single.isReprocessing, isFalse);
      expect(notices, isEmpty);
    });

    test('the notice provider publishes and clears; the actions provider is built from the app', () async {
      final c = app();
      await c.read(synthesisRepositoryProvider.notifier).hydrated;
      c.read(restyleNoticeProvider.notifier).publish(const RestyleNotice(clusterId: 's1', message: 'm'));
      expect(c.read(restyleNoticeProvider)?.clusterId, 's1');
      c.read(restyleNoticeProvider.notifier).clear();
      expect(c.read(restyleNoticeProvider), isNull);
      expect(c.read(sessionActionsProvider), isA<SessionActions>());
    });
  });

  group('a note edited by hand', () {
    late List<RestyleNotice> notices;
    late List<Future<SynthesisRunResult>> runs;
    const mine = '**My plan**\n\nI wrote this myself.';

    setUp(() {
      notices = [];
      runs = [];
    });

    SessionActions actions({List<FolderDefinition> folders = defaultFolders}) {
      late SessionActions a;
      final r = runner(folders: () async => folders, onRewriteFinished: (id, style, f) => a.rewriteFinished(id, style, f));
      return a = SessionActions(
        sessions: app().read(synthesisRepositoryProvider.notifier),
        startRun: () {
          final run = r.run(manual: true);
          runs.add(run);
          return run;
        },
        notify: notices.add,
        folders: () async => folders,
      );
    }

    ThoughtActions thoughtActions() => ThoughtActions(
          notes: notes,
          sessions: app().read(synthesisRepositoryProvider.notifier),
          startRewrite: () {
            final run = runner().run(manual: true);
            runs.add(run);
            return run;
          },
        );

    /// Write turns answer as an organised note: a title and one bullet per thought, verbatim.
    String organisedReply(String p) =>
        isOrganise(p) ? defaultReply(p) : '**New bits**\n\n${promptThoughts(p).map((t) => '- $t').join('\n')}';

    test('editing the text stores it as given, marks it edited by hand, keeps it read and starts no run', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x], reprocessing: true, style: 'journal'));
      app().read(synthesisRepositoryProvider);

      expect(await actions().editNoteText('s1', '  $mine\n\n  \n'), NoteTextEdit.saved);

      final s = sessions().single;
      expect(s.synthesizedContent, '  $mine');
      expect(s.appliedStyleId, manualStyleId);
      expect(s.isHandEdited, isTrue);
      expect(s.isReprocessing, isFalse);
      expect(s.isUnread, isFalse);
      expect(runs, isEmpty);
      await app().read(synthesisRepositoryProvider.notifier).pendingWrites;
      expect((await store.loadAll()).single.appliedStyleId, manualStyleId);
    });

    test('an unread note stays unread after a hand edit', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x]).copyWith(isUnread: true));
      app().read(synthesisRepositoryProvider);

      expect((await actions().editNoteText('s1', mine)).accepted, isTrue);

      expect(sessions().single.isUnread, isTrue);
    });

    test('an empty text is refused and changes nothing; so is an unknown session', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x]));
      app().read(synthesisRepositoryProvider);
      final a = actions();

      expect(await a.editNoteText('s1', '   \n\t '), NoteTextEdit.empty);
      expect(await a.editNoteText('s1', ''), NoteTextEdit.empty);
      expect(await a.editNoteText('nope', mine), NoteTextEdit.notFound);
      expect(NoteTextEdit.empty.accepted, isFalse);
      expect(NoteTextEdit.notFound.accepted, isFalse);

      expect(sessions().single.synthesizedContent, 'Old.');
      expect(sessions().single.appliedStyleId, 'organised');
    });

    test('a hand-edited note is never rewritten by the flagged pass, and a stale flag is cleared', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', mine, [x], reprocessing: true, style: manualStyleId));

      expect(await runner().run(manual: true), SynthesisRunResult.nothingToDo);

      expect(engine.prompts, isEmpty);
      final s = sessions().single;
      expect(s.synthesizedContent, mine);
      expect(s.appliedStyleId, manualStyleId);
      expect(s.isReprocessing, isFalse);
    });

    test('a hand-edited note flagged during a run that has thoughts waiting is skipped too', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', mine, [x], reprocessing: true, style: manualStyleId));
      await thought('Clean the home office.', 300);

      expect(await runner().run(manual: true), SynthesisRunResult.completed);

      final s = sessions().firstWhere((c) => c.clusterId == 's1');
      expect(s.synthesizedContent, mine);
      expect(s.isReprocessing, isFalse);
      expect(engine.prompts.where((p) => !isOrganise(p)), hasLength(1), reason: 'only the new Personal note');
    });

    test('deleting or editing one of its thoughts updates the thoughts but never flags it', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      final y = await thought('Move it to Monday.', 10, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', mine, [x, y], style: manualStyleId));
      app().read(synthesisRepositoryProvider);

      await thoughtActions().editText(x, 'Plan the big release.');
      await thoughtActions().delete(y);

      expect(runs, isEmpty);
      final s = sessions().single;
      expect(s.originNotes.map((o) => '${o.id} ${o.cleanedText}'), ['${x.id} Plan the big release.']);
      expect(s.synthesizedContent, mine);
      expect(s.isReprocessing, isFalse);
      expect(s.appliedStyleId, manualStyleId);

      await thoughtActions().delete(x);
      expect(sessions(), isEmpty, reason: 'a session left without thoughts is removed, as for any note');
    });

    test('new thoughts are written alone, organised, and appended under Added later; the note is marked unread',
        () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', mine, [x], style: manualStyleId));
      final a = await thought('Move it to Monday.', 10);
      engine.responder = organisedReply;

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      final write = engine.prompts.where((p) => !isOrganise(p)).single;
      expect(write, contains(noteStyleById('organised').systemPrompt));
      expect(promptThoughts(write), ['Move it to Monday.']);
      var s = sessions().single;
      expect(s.synthesizedContent, '$mine\n\n**Added later**\n\n- Move it to Monday.');
      expect(s.appliedStyleId, manualStyleId);
      expect(s.isUnread, isTrue);
      expect(s.isReprocessing, isFalse);
      expect(s.originNotes.map((o) => o.id), [x.id, a.id]);
      expect((await reload(a)).state, ThoughtState.synthesized);

      // A second time: under the same heading.
      final b = await thought('Tell the team.', 20);
      expect(await runner().run(manual: false), SynthesisRunResult.completed);
      s = sessions().single;
      expect(s.synthesizedContent, '$mine\n\n**Added later**\n\n- Move it to Monday.\n\n- Tell the team.');
      expect(s.originNotes.map((o) => o.id), [x.id, a.id, b.id]);
      expect(s.isReprocessing, isFalse);
    });

    // Round 8, answer r8-01 (2026-12-12): was 'an invalid reply for new thoughts appends nothing and leaves
    // them in Capture' (the note edited by hand alone, the thought processed with 1 attempt). The note
    // is still untouched and nothing is appended to it; the thought is now a note of its own in its own words.
    test('an invalid reply for new thoughts appends nothing; they become a note of their own in their own words',
        () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', mine, [x], style: manualStyleId));
      final a = await thought('Move it to Monday.', 10);
      engine.responder = (p) => isOrganise(p) ? defaultReply(p) : '';

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      final s = sessions().singleWhere((c) => c.clusterId == 's1');
      expect(s.synthesizedContent, mine);
      expect(s.originNotes.map((o) => o.id), [x.id]);
      expect(s.appliedStyleId, manualStyleId);
      final own = sessions().singleWhere((c) => c.clusterId != 's1');
      expect(own.appliedStyleId, ownWordsStyleId);
      expect(own.synthesizedContent, 'Move it to Monday.');
      final r = await reload(a);
      expect(r.state, ThoughtState.synthesized);
      expect(r.synthesisAttempts, 0);
    });

    test('a note edited by hand while its new thoughts are written keeps the edit; they are filed next run',
        () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Plan the release.', [x]));
      final a = await thought('Move it to Monday.', 10);
      final gate = Completer<void>();
      final writeSent = Completer<void>();
      engine.responder = (p) async {
        if (!isOrganise(p) && !writeSent.isCompleted) {
          writeSent.complete();
          await gate.future;
        }
        return organisedReply(p);
      };
      final acts = actions();

      final run = runner().run(manual: false);
      await writeSent.future;
      expect(await acts.editNoteText('s1', mine), NoteTextEdit.saved);
      gate.complete();

      expect(await run, SynthesisRunResult.completed);
      expect(sessions().single.synthesizedContent, mine);
      expect(sessions().single.originNotes.map((o) => o.id), [x.id]);
      expect((await reload(a)).state, ThoughtState.processed);

      expect(await runner().run(manual: false), SynthesisRunResult.completed);
      expect(sessions().single.synthesizedContent, '$mine\n\n**Added later**\n\n- Move it to Monday.');
      expect((await reload(a)).state, ThoughtState.synthesized);
    });

    test('choosing a style regenerates it from all its thoughts', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      final y = await thought('Move it to Monday.', 10, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', mine, [x, y], style: manualStyleId));
      app().read(synthesisRepositoryProvider);

      await actions().applyStyle('s1', 'journal');
      expect(await runs.single, SynthesisRunResult.completed);

      expect(engine.prompts.single, contains(noteStyleById('journal').systemPrompt));
      expect(promptThoughts(engine.prompts.single), ['Plan the release.', 'Move it to Monday.']);
      final s = sessions().single;
      expect(s.synthesizedContent, 'Plan the release. Move it to Monday.');
      expect(s.appliedStyleId, 'journal');
      expect(s.isHandEdited, isFalse);
      expect(notices, isEmpty);
    });

    test('a restyle that fails puts back the hand-edited text and style and says so', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', mine, [x], style: manualStyleId));
      app().read(synthesisRepositoryProvider);
      engine.responder = (p) => '';

      await actions().applyStyle('s1', 'organised');
      expect(await runs.single, SynthesisRunResult.completed);

      final s = sessions().single;
      expect(s.synthesizedContent, mine);
      expect(s.appliedStyleId, manualStyleId);
      expect(s.isReprocessing, isFalse);
      expect(notices.single.message, 'Could not rewrite this note as "Organised". It is unchanged.');
    });

    test('moving it to a folder with another default style only changes its folder', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', mine, [x], style: manualStyleId));
      app().read(synthesisRepositoryProvider);

      await actions(folders: const [
        FolderDefinition(name: 'Work', description: 'w'),
        FolderDefinition(name: 'Personal', description: 'p', defaultStyleId: 'journal'),
        FolderDefinition(name: 'Uncategorized', description: 'u'),
      ]).moveToFolder('s1', 'Personal');

      final s = sessions().single;
      expect(s.folder, 'Personal');
      expect(s.appliedStyleId, manualStyleId);
      expect(s.synthesizedContent, mine);
      expect(s.isReprocessing, isFalse);
      expect(runs, isEmpty);
    });
  });

  group('folders', () {
    test('a folder added before a run is offered in the organise prompt and its grammar', () async {
      await thought('Water the tomatoes.', 0);
      final c = app();
      final folderNotifier = c.read(foldersProvider.notifier);
      await folderNotifier.loaded;
      expect(await folderNotifier.add('Garden', 'plants and the allotment.'), FolderChange.done);
      engine.responder = (p) => isOrganise(p) ? '1: Garden' : defaultReply(p);

      expect(await runner(folders: () async => c.read(foldersProvider)).run(manual: false),
          SynthesisRunResult.completed);

      expect(engine.prompts.first, contains('- Garden: plants and the allotment.'));
      expect(engine.grammars.first, contains('"Garden"'));
      expect(sessions().single.folder, 'Garden');
    });

    test('the folders are resolved once per run', () async {
      await thought('Water the tomatoes.', 0);
      var calls = 0;

      await runner(folders: () async {
        calls++;
        return defaultFolders;
      }).run(manual: false);

      expect(calls, 1);
    });

    test('a reply naming a folder not in the list is invalid', () async {
      final a = await thought('Water the tomatoes.', 0);
      engine.responder = (p) => isOrganise(p) ? '1: Garden' : defaultReply(p);

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      expect(sessions(), isEmpty);
      expect((await reload(a)).state, ThoughtState.processed);
    });
  });

  group('attempt counting', () {
    // Round 8, decision 2: was 'a thought the model could not file counts one attempt per run: 1 after
    // the first, 2 after the second'. The first failed run now marks the thought failed, so the second
    // run does not take it (attempts stay 1, the run has nothing to do); it counts again only after a retry.
    test('a thought the model could not file counts one attempt in the run that took it; the next run leaves it alone',
        () async {
      final a = await thought('Refactor the queue.', 0);
      engine.responder = (p) => isOrganise(p) ? 'no idea' : defaultReply(p);

      expect(await runner().run(manual: false), SynthesisRunResult.completed);
      expect((await reload(a)).synthesisAttempts, 1);

      expect(await runner().run(manual: false), SynthesisRunResult.nothingToDo);
      expect((await reload(a)).synthesisAttempts, 1);
      expect((await reload(a)).state, ThoughtState.processed);
      expect((await reload(a)).failureReason, synthesisFailureReply);

      await SynthesisRetry(notes: notes).retryThought(a.id);
      expect((await reload(a)).synthesisAttempts, 0);
      expect(await runner().run(manual: false), SynthesisRunResult.completed);
      expect((await reload(a)).synthesisAttempts, 1);
    });

    // Round 8, decision 2: was 'a thought synthesized on a later run has its counter reset to 0', the
    // later run being a plain second run; the failed thought is taken again after `retryThought`.
    test('a thought synthesized after a retry has its counter reset to 0', () async {
      final a = await thought('Refactor the queue.', 0);
      engine.responder = (p) => isOrganise(p) ? 'no idea' : defaultReply(p);
      await runner().run(manual: false);
      expect((await reload(a)).synthesisAttempts, 1);

      engine.responder = defaultReply;
      expect(await runner().run(manual: false), SynthesisRunResult.nothingToDo);
      await SynthesisRetry(notes: notes).retryThought(a.id);
      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      final r = await reload(a);
      expect(r.state, ThoughtState.synthesized);
      expect(r.synthesisAttempts, 0);
    });

    test('the attempt is persisted before the first model call, so a run that dies is still counted', () async {
      final a = await thought('Refactor the queue.', 0);
      final b = await thought('Clean the home office.', 5, attempts: 1);
      List<(int, int)>? savesAtFirstPrompt;
      engine.onPrompt = (p) => savesAtFirstPrompt ??= List.of(notes.saves);

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      expect(savesAtFirstPrompt, isNotNull);
      expect(savesAtFirstPrompt!.where((s) => s.$1 == a.id).last.$2, 1);
      expect(savesAtFirstPrompt!.where((s) => s.$1 == b.id).last.$2, 2);
    });

    test('a failing model load counts an attempt for every candidate', () async {
      final a = await thought('Refactor the queue.', 0);
      final b = await thought('Clean the home office.', 5, attempts: 1);
      engine.loadError = Exception('out of memory');

      expect(await runner().run(manual: false), SynthesisRunResult.failed);

      expect((await reload(a)).synthesisAttempts, 1);
      expect((await reload(b)).synthesisAttempts, 2);
    });

    test('a failing model call counts an attempt for every candidate', () async {
      final a = await thought('Refactor the queue.', 0);
      final b = await thought('Clean the home office.', 5);
      engine.responder = (p) => throw Exception('native fault');

      expect(await runner().run(manual: false), SynthesisRunResult.failed);

      expect((await reload(a)).synthesisAttempts, 1);
      expect((await reload(b)).synthesisAttempts, 1);
    });

    test('a preempted run takes its attempts back and leaves the counters unchanged', () async {
      final a = await thought('Refactor the queue.', 0, attempts: 1);
      final b = await thought('Clean the home office.', 5);
      final held = Completer<void>();
      engine.responder = (p) {
        held.complete();
        return null;
      };

      final run = runner().run(manual: false);
      await held.future;
      expect((await reload(a)).synthesisAttempts, 2, reason: 'counted while the run is in progress');
      await lifecycle.ensureModelsLoaded(reason: 'recording');

      expect(await run, SynthesisRunResult.preempted);
      expect((await reload(a)).synthesisAttempts, 1);
      expect((await reload(b)).synthesisAttempts, 0);
      expect((await reload(a)).state, ThoughtState.processed);
    });

    // Decision 2026-11-27: the write turn in progress is finished and committed, then the run stops.
    test('a preempted run keeps the committed thoughts reset and restores only the waiting ones', () async {
      final a = await thought('Refactor the queue.', 0, attempts: 2);
      final b = await thought('Clean the home office.', 5, attempts: 2);
      var writes = 0;
      final held = Completer<void>();
      final release = Completer<void>();
      engine.responder = (p) {
        if (isOrganise(p)) return defaultReply(p);
        if (++writes > 1) return defaultReply(p);
        held.complete();
        return release.future.then((_) => defaultReply(p));
      };

      final run = runner().run(manual: false);
      await held.future;
      final speech = lifecycle.ensureModelsLoaded(reason: 'recording');
      release.complete();
      await speech;

      expect(await run, SynthesisRunResult.preempted);
      final ra = await reload(a);
      expect(ra.state, ThoughtState.synthesized);
      expect(ra.synthesisAttempts, 0);
      final rb = await reload(b);
      expect(rb.state, ThoughtState.processed);
      expect(rb.synthesisAttempts, 2);
    });

    test('a thought without attempts never goes below 0 when the run is preempted', () async {
      final a = await thought('Refactor the queue.', 0);
      final held = Completer<void>();
      engine.responder = (p) {
        held.complete();
        return null;
      };

      final run = runner().run(manual: false);
      await held.future;
      // Something reset the counter while the run was in progress.
      (await reload(a)).synthesisAttempts = 0;
      await lifecycle.ensureModelsLoaded(reason: 'recording');

      expect(await run, SynthesisRunResult.preempted);
      expect((await reload(a)).synthesisAttempts, 0);
    });
  });

  // Round 8, decision 2 (the user's review of 2026-12-12): "there should not be a persistent error message
  // always which cannot be dismissed"; "show this thought from the first failure itself of synthesis in the
  // failure folder on capture screen. right now it stays in processed"; "the failed thoughts should not always
  // keep showing '1 thought pending synthesis'"; "Thoughts that couldn't be synthesised should be marked as
  // failed after a synthesis failure."
  group('a thought that could not be written is marked failed (Round 8, decision 2)', () {
    SynthesisRetry retry() => SynthesisRetry(notes: notes);

    /// The reply of a model that files every thought but writes nothing usable.
    String writeRejected(String p) => isOrganise(p) ? defaultReply(p) : '';

    void expectFailed(Note n, String reason, {required int attempts}) {
      expect(n.state, ThoughtState.processed, reason: 'it stays in Capture');
      expect(n.failureReason, reason);
      expect(n.synthesisAttempts, attempts);
      expect(isSynthesisFailed(n), isTrue);
      expect(isWaitingForSynthesis(n), isFalse);
    }

    // Round 8, answer r8-01 (2026-12-12): was 'a rejected write marks the thought from its first run; no
    // run takes it until it is retried' (failed with synthesisFailureReply, attempts 1, no session). A
    // rejected write no longer fails the thought: it is a note in its own words, which no run takes
    // again and there is nothing to retry. The failed state, its retry and the later write are kept
    // in the next test, for the reply that cannot file a thought.
    test('a rejected write makes the thought a note in its own words from its first run; no run takes it again',
        () async {
      final a = await thought('Refactor the queue.', 0);
      engine.responder = writeRejected;

      expect(await runner().run(manual: false), SynthesisRunResult.completed);
      final r = await reload(a);
      expect(r.state, ThoughtState.synthesized);
      expect(r.failureReason, isNull);
      expect(r.synthesisAttempts, 0);
      expect(isSynthesisFailed(r), isFalse);
      final s = sessions().single;
      expect(s.appliedStyleId, ownWordsStyleId);
      expect(s.synthesizedContent, 'Refactor the queue.');
      final prompts = engine.prompts.length;

      expect(await runner().run(manual: false), SynthesisRunResult.nothingToDo);
      expect(await runner().run(manual: true), SynthesisRunResult.nothingToDo);
      expect(engine.prompts, hasLength(prompts), reason: 'no run asks the model about it again');
      expect(await retry().retryThought(a.id), 0, reason: 'it did not fail: there is nothing to retry');
      expect(sessions().single.synthesizedContent, 'Refactor the queue.');
    });

    test('a failed thought that is retried waits again, with no failure and no attempts, and is then written',
        () async {
      final a = await thought('Refactor the queue.', 0);
      engine.responder = (p) => isOrganise(p) ? 'no idea' : defaultReply(p);

      expect(await runner().run(manual: false), SynthesisRunResult.completed);
      expectFailed(await reload(a), synthesisFailureReply, attempts: 1);
      expect(sessions(), isEmpty);

      expect(await retry().retryThought(a.id), 1);
      final r = await reload(a);
      expect(r.failureReason, isNull);
      expect(r.synthesisAttempts, 0);
      expect(isWaitingForSynthesis(r), isTrue);

      engine.responder = defaultReply;
      expect(await runner().run(manual: false), SynthesisRunResult.completed);
      final written = await reload(a);
      expect(written.state, ThoughtState.synthesized);
      expect(written.failureReason, isNull);
      expect(written.synthesisAttempts, 0);
    });

    test('a thought with no valid folder reply is marked the same way from its first run', () async {
      final a = await thought('Refactor the queue.', 0);
      engine.responder = (p) => isOrganise(p) ? 'no idea' : defaultReply(p);

      expect(await runner().run(manual: false), SynthesisRunResult.completed);
      expectFailed(await reload(a), synthesisFailureReply, attempts: 1);

      expect(await runner().run(manual: false), SynthesisRunResult.nothingToDo);
      expect(await runner().run(manual: true), SynthesisRunResult.nothingToDo);
      expect(await retry().retryThought(a.id), 1);
      engine.responder = defaultReply;
      expect(await runner().run(manual: true), SynthesisRunResult.completed);
      expect((await reload(a)).state, ThoughtState.synthesized);
    });

    // Round 8, answer r8-01 (2026-12-12): was 'only the thoughts whose reply failed are marked; the others
    // of the run are written' with the Work session's write rejected: that thought was marked failed
    // ('Marked thought ids [..] as failed') and the other written. It is now a note in its own words, not
    // failed and not logged as marked; the other is written as before. The marking of only the failed
    // thoughts is kept in the next test, for a reply that cannot file one of them.
    test('only the session whose write was rejected is kept in its own words; the others of the run are written',
        () async {
      final a = await thought('Refactor the queue.', 0);
      final b = await thought('Clean the home office.', 5);
      // The Work session is the one whose write is rejected.
      engine.responder = (p) => !isOrganise(p) && p.contains('Refactor') ? '' : defaultReply(p);
      final logger = RecordingLogger();

      expect(await runner(logger: logger).run(manual: false), SynthesisRunResult.completed);

      final ra = await reload(a);
      expect(ra.state, ThoughtState.synthesized);
      expect(ra.failureReason, isNull);
      expect(sessions().singleWhere((s) => s.folder == 'Work').appliedStyleId, ownWordsStyleId);
      final rb = await reload(b);
      expect(rb.state, ThoughtState.synthesized);
      expect(rb.failureReason, isNull);
      expect(sessions().singleWhere((s) => s.folder == 'Personal').appliedStyleId, defaultNoteStyleId);
      expect(logger.infos.where((l) => l.contains('Marked thought ids')), isEmpty);
    });

    test('only the thoughts whose reply cannot file them are marked; the others of the run are written', () async {
      final a = await thought('Refactor the queue.', 0);
      final b = await thought('Clean the home office.', 5);
      // The one thought that mentions the queue is the one no folder reply is given for.
      engine.responder = (p) => isOrganise(p) && p.contains('Refactor') ? 'no idea' : defaultReply(p);
      final logger = RecordingLogger();

      expect(await runner(logger: logger).run(manual: false), SynthesisRunResult.completed);

      expectFailed(await reload(a), synthesisFailureReply, attempts: 1);
      final rb = await reload(b);
      expect(rb.state, ThoughtState.synthesized);
      expect(rb.failureReason, isNull);
      expect(logger.infos, contains('[Synthesis] Marked thought ids [${a.id}] as failed ($synthesisFailureReply).'));
    });

    // Round 8, answer r8-01 (2026-12-12): was 'an edit while the run works keeps the thought waiting: it
    // was judged on its old text' with the write rejected (the thought stayed waiting, with no failure
    // and no attempts). A rejected write no longer judges the thought: its note in its own words is
    // built from the text it has when the note is made, so it holds the edit. The thought judged on its
    // old text is kept in the next test, for the reply that cannot file it.
    test('an edit while the run works is in the note in its own words that a rejected write leaves', () async {
      final a = await thought('Refactor the queue.', 0);
      final gate = Completer<void>();
      final writeSent = Completer<void>();
      engine.responder = (p) async {
        if (!isOrganise(p) && !writeSent.isCompleted) {
          writeSent.complete();
          await gate.future;
          return '';
        }
        return defaultReply(p);
      };

      final run = runner().run(manual: false);
      await writeSent.future;
      await notes.updateNoteText(a.id, 'Refactor the queue, then the cache.');
      gate.complete();

      expect(await run, SynthesisRunResult.completed);
      final r = await reload(a);
      expect(r.failureReason, isNull);
      expect(r.state, ThoughtState.synthesized);
      expect(r.synthesisAttempts, 0);
      final s = sessions().single;
      expect(s.appliedStyleId, ownWordsStyleId);
      expect(s.synthesizedContent, 'Refactor the queue, then the cache.');
    });

    test('an edit while the run files the thoughts keeps the thought waiting: it was judged on its old text', () async {
      final a = await thought('Refactor the queue.', 0);
      final gate = Completer<void>();
      final organiseSent = Completer<void>();
      engine.responder = (p) async {
        if (isOrganise(p) && !organiseSent.isCompleted) {
          organiseSent.complete();
          await gate.future;
          return 'no idea';
        }
        return defaultReply(p);
      };

      final run = runner().run(manual: false);
      await organiseSent.future;
      await notes.updateNoteText(a.id, 'Refactor the queue, then the cache.');
      gate.complete();

      expect(await run, SynthesisRunResult.completed);
      final r = await reload(a);
      expect(r.failureReason, isNull);
      expect(isWaitingForSynthesis(r), isTrue);
      expect(r.synthesisAttempts, 0);
    });

    test('three runs that fail with an exception mark the thought stopped on the third', () async {
      final a = await thought('Refactor the queue.', 0);
      engine.responder = (p) => throw Exception('native fault');

      expect(await runner().run(manual: false), SynthesisRunResult.failed);
      var r = await reload(a);
      expect(r.synthesisAttempts, 1);
      expect(r.failureReason, isNull);
      expect(isWaitingForSynthesis(r), isTrue);

      expect(await runner().run(manual: false), SynthesisRunResult.failed);
      r = await reload(a);
      expect(r.synthesisAttempts, 2);
      expect(r.failureReason, isNull);
      expect(isWaitingForSynthesis(r), isTrue);

      expect(await runner().run(manual: false), SynthesisRunResult.failed);
      expectFailed(await reload(a), synthesisFailureStopped, attempts: 3);

      expect(await runner().run(manual: false), SynthesisRunResult.nothingToDo);
      expect(await runner().run(manual: true), SynthesisRunResult.nothingToDo);
      expect(await retry().retryThought(a.id), 1);
      engine.responder = defaultReply;
      expect(await runner().run(manual: false), SynthesisRunResult.completed);
      expect((await reload(a)).state, ThoughtState.synthesized);
    });

    test('a run that fails to load the model counts for every thought; the third such run marks them all', () async {
      final a = await thought('Refactor the queue.', 0);
      final b = await thought('Clean the home office.', 5, attempts: 1);
      engine.loadError = Exception('out of memory');

      expect(await runner().run(manual: false), SynthesisRunResult.failed);
      expect((await reload(a)).failureReason, isNull);
      expect((await reload(b)).failureReason, isNull);
      expect(await runner().run(manual: false), SynthesisRunResult.failed);
      expect((await reload(a)).failureReason, isNull);
      expectFailed(await reload(b), synthesisFailureStopped, attempts: 3);
    });

    test('a thought already at the limit is marked before the model loads; the run has nothing to do', () async {
      final a = await thought('Refactor the queue.', 0, attempts: 3);
      final logger = RecordingLogger();

      expect(await runner(logger: logger).run(manual: false), SynthesisRunResult.nothingToDo);

      expect(log, isEmpty, reason: 'no model was evicted or loaded');
      expect(runningChanges, isEmpty);
      expectFailed(await reload(a), synthesisFailureStopped, attempts: 3);
      expect(logger.infos, contains('[Synthesis] Marked thought ids [${a.id}] as failed ($synthesisFailureStopped).'));
    });

    test('a thought at the limit is no candidate of a run that has other work', () async {
      final a = await thought('Refactor the queue.', 0, attempts: 3);
      final b = await thought('Clean the home office.', 5);

      expect(await runner().run(manual: true), SynthesisRunResult.completed);

      expectFailed(await reload(a), synthesisFailureStopped, attempts: 3);
      expect((await reload(b)).state, ThoughtState.synthesized);
      expect(engine.prompts.every((p) => !p.contains('Refactor the queue.')), isTrue);
    });

    test('a run without a chosen model marks nothing', () async {
      final a = await thought('Refactor the queue.', 0, attempts: 3);
      activeProfile = null;

      expect(await runner().run(manual: true), SynthesisRunResult.noModel);

      expect((await reload(a)).failureReason, isNull);
    });

    test('a completed run gives the attempt back to a thought it never tried (its session was deleted meanwhile)',
        () async {
      final old = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old note.', [old]));
      final a = await thought('Move it to Monday.', 10);
      final gate = Completer<void>();
      final writeSent = Completer<void>();
      engine.responder = (p) async {
        if (!isOrganise(p) && !writeSent.isCompleted) {
          writeSent.complete();
          await gate.future;
        }
        return defaultReply(p);
      };
      final r = runner();

      final run = r.run(manual: false);
      await writeSent.future;
      await app().read(synthesisRepositoryProvider.notifier).deleteCluster('s1');
      gate.complete();

      expect(await run, SynthesisRunResult.completed);
      final ra = await reload(a);
      expect(ra.state, ThoughtState.processed);
      expect(ra.failureReason, isNull);
      expect(ra.synthesisAttempts, 0, reason: 'it was never tried');
      expect(isWaitingForSynthesis(ra), isTrue);
    });

    // Round 8, answer r8-01 (2026-12-12): was 'a preempted run marks the thought whose reply failed and
    // gives the others their attempt back' (the thought of the rejected turn was marked failed with 1
    // attempt). The turn that finished is committed as ever: its thought is a note in its own words,
    // with no failure and no attempts; the others still get their attempt back. The marking of a
    // thought whose reply failed in a preempted run is kept in the next test, for a reply that
    // cannot file it.
    test('a preempted run keeps the thought of the rejected turn in its own words and gives the others their attempt back',
        () async {
      final a = await thought('Refactor the queue.', 0);
      final b = await thought('Clean the home office.', 5, attempts: 1);
      var writes = 0;
      final held = Completer<void>();
      final release = Completer<void>();
      engine.responder = (p) {
        if (isOrganise(p)) return defaultReply(p);
        if (++writes > 1) return defaultReply(p);
        held.complete();
        return release.future.then((_) => '');
      };

      final run = runner().run(manual: false);
      await held.future;
      final speech = lifecycle.ensureModelsLoaded(reason: 'recording');
      release.complete();
      await speech;

      expect(await run, SynthesisRunResult.preempted);
      final ra = await reload(a);
      expect(ra.state, ThoughtState.synthesized);
      expect(ra.failureReason, isNull);
      expect(ra.synthesisAttempts, 0);
      expect(sessions().single.appliedStyleId, ownWordsStyleId);
      final rb = await reload(b);
      expect(rb.state, ThoughtState.processed);
      expect(rb.failureReason, isNull);
      expect(rb.synthesisAttempts, 1, reason: 'its attempt was given back');
      expect(isWaitingForSynthesis(rb), isTrue);
    });

    test('a preempted run marks the thought whose reply could not file it and gives the others their attempt back',
        () async {
      final a = await thought('Refactor the queue.', 0);
      final b = await thought('Clean the home office.', 5);
      final c = await thought('Ship the capsule.', 300, attempts: 1);
      var writes = 0;
      final held = Completer<void>();
      final release = Completer<void>();
      // No folder reply for the thought about the queue; the first note written (the home office) is
      // held while a recording asks for the speech model, so the run stops before the last thought.
      engine.responder = (p) {
        if (isOrganise(p)) return p.contains('Refactor') ? 'no idea' : defaultReply(p);
        if (++writes > 1) return defaultReply(p);
        held.complete();
        return release.future.then((_) => defaultReply(p));
      };

      final run = runner().run(manual: false);
      await held.future;
      final speech = lifecycle.ensureModelsLoaded(reason: 'recording');
      release.complete();
      await speech;

      expect(await run, SynthesisRunResult.preempted);
      expectFailed(await reload(a), synthesisFailureReply, attempts: 1);
      expect((await reload(b)).state, ThoughtState.synthesized, reason: 'the turn that finished is committed');
      final rc = await reload(c);
      expect(rc.state, ThoughtState.processed);
      expect(rc.failureReason, isNull);
      expect(rc.synthesisAttempts, 1, reason: 'its attempt was given back');
      expect(isWaitingForSynthesis(rc), isTrue);
    });

    test('a written thought has no failure and no attempts', () async {
      final a = await thought('Refactor the queue.', 0, attempts: 2);

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      final r = await reload(a);
      expect(r.state, ThoughtState.synthesized);
      expect(r.failureReason, isNull);
      expect(r.synthesisAttempts, 0);
    });
  });

  group('CPU wake lock', () {
    List<String> events() =>
        log.where((e) => e.startsWith('wake') || e.startsWith('llm') || e == 'prompt').toList();

    test('a completed run holds the CPU before the model load and every model call, then releases after the model is freed',
        () async {
      await thought('Refactor the queue.', 0);
      await thought('Clean the home office.', 5);
      engine.onPrompt = (p) => log.add('prompt');
      final wake = FakeCpuWakeLock(log);

      expect(await runner(wakeLock: wake).run(manual: false), SynthesisRunResult.completed);

      final e = events();
      expect(e.first, 'wake-hold');
      expect(e.last, 'wake-release');
      expect(e.where((x) => x == 'wake-release'), hasLength(1));
      final load = e.indexWhere((x) => x.startsWith('llm-load'));
      expect(e[load - 1], 'wake-hold');
      final prompts = [for (var i = 0; i < e.length; i++) if (e[i] == 'prompt') i];
      expect(prompts, hasLength(3));
      for (final i in prompts) {
        expect(e[i - 1], 'wake-hold', reason: 'a hold directly precedes the model call at $i');
      }
      expect(e.lastIndexOf('llm-dispose'), lessThan(e.lastIndexOf('wake-release')));
      expect(wake.holds.toSet(), {SynthesisRunner.wakeLockWindow});
    });

    test('a preempted run still releases once, after the model is freed', () async {
      await thought('Refactor the queue.', 0);
      final held = Completer<void>();
      engine.responder = (p) {
        held.complete();
        return null;
      };
      final wake = FakeCpuWakeLock(log);

      final run = runner(wakeLock: wake).run(manual: false);
      await held.future;
      await lifecycle.ensureModelsLoaded(reason: 'recording');
      expect(await run, SynthesisRunResult.preempted);

      final e = events();
      expect(e.last, 'wake-release');
      expect(e.where((x) => x == 'wake-release'), hasLength(1));
      expect(e.lastIndexOf('llm-dispose'), lessThan(e.lastIndexOf('wake-release')));
    });

    test('a run preempted during the model load releases once and never asks the model', () async {
      await thought('Refactor the queue.', 0);
      engine.loadGate = Completer<void>();
      final wake = FakeCpuWakeLock(log);

      final run = runner(wakeLock: wake).run(manual: false);
      await until(() => log.any((e) => e.startsWith('llm-load')));
      final speech = lifecycle.ensureModelsLoaded(reason: 'recording');
      engine.loadGate!.complete();

      expect(await run, SynthesisRunResult.preempted);
      await speech;
      final e = events();
      expect(e.last, 'wake-release');
      expect(e.where((x) => x == 'wake-release'), hasLength(1));
      expect(engine.prompts, isEmpty);
    });

    test('a recording that arrives while the run is still preparing preempts it before any model is loaded', () async {
      final a = await thought('Refactor the queue.', 0);
      final wake = FakeCpuWakeLock(log)..firstHoldGate = Completer<void>();

      final run = runner(wakeLock: wake).run(manual: false);
      await until(() => wake.holds.isNotEmpty);
      await lifecycle.ensureModelsLoaded(reason: 'recording');
      wake.firstHoldGate!.complete();

      expect(await run, SynthesisRunResult.preempted);
      expect(log.where((e) => e.startsWith('llm-load')), isEmpty);
      expect(arbiter.holder, HeavyModel.speech);
      expect(log.last, 'wake-release');
      expect((await reload(a)).synthesisAttempts, 0);
    });

    test('a run whose model call throws still releases', () async {
      await thought('Refactor the queue.', 0);
      engine.responder = (p) => throw Exception('native fault');
      final wake = FakeCpuWakeLock(log);

      expect(await runner(wakeLock: wake).run(manual: false), SynthesisRunResult.failed);

      final e = events();
      expect(e.first, 'wake-hold');
      expect(e.last, 'wake-release');
      expect(e.where((x) => x == 'wake-release'), hasLength(1));
      expect(e.lastIndexOf('llm-dispose'), lessThan(e.lastIndexOf('wake-release')));
    });

    test('a run whose model load throws still releases', () async {
      await thought('Refactor the queue.', 0);
      engine.loadError = Exception('out of memory');
      final wake = FakeCpuWakeLock(log);

      expect(await runner(wakeLock: wake).run(manual: false), SynthesisRunResult.failed);

      final e = events();
      expect(e.first, 'wake-hold');
      expect(e.last, 'wake-release');
      expect(e.where((x) => x == 'wake-release'), hasLength(1));
    });

    test('busy and nothing-to-do results never touch the wake lock', () async {
      final wake = FakeCpuWakeLock(log);

      expect(await runner(wakeLock: wake).run(manual: true), SynthesisRunResult.nothingToDo);

      await thought('Refactor the queue.', 0);
      captureActive = true;
      expect(await runner(wakeLock: wake).run(manual: true), SynthesisRunResult.busy);
      captureActive = false;

      await arbiter.acquireSpeech();
      expect(await runner(wakeLock: wake).run(manual: true), SynthesisRunResult.busy);

      expect(log.where((e) => e.startsWith('wake')), isEmpty);
      expect(wake.holds, isEmpty);
    });
  });

  // TASK-113, Round 6, decision 10: merging appends at once, a rewrite can be stopped, and a note
  // in Original words never needs the model.
  group('merging, stopping a rewrite and Original words (TASK-113)', () {
    late List<RestyleNotice> notices;
    late List<Future<SynthesisRunResult>> runs;
    late SynthesisRunner r;
    late SessionActions acts;

    setUp(() {
      notices = [];
      runs = [];
    });

    /// One runner and the actions wired to it as in the app: the runner reports rewrites to the
    /// actions, and the actions tell the runner of a stop.
    SessionActions wire({CpuWakeLock? wakeLock, List<FolderDefinition> folders = defaultFolders}) {
      final c = app();
      r = SynthesisRunner(
        folders: () async => folders,
        notes: notes,
        sessions: c.read(synthesisRepositoryProvider.notifier),
        readSessions: () => c.read(synthesisRepositoryProvider),
        llm: llm,
        lifecycle: lifecycle,
        arbiter: arbiter,
        profile: () => activeProfile,
        isCaptureActive: () => captureActive,
        modelsDir: () async => '/models',
        wakeLock: wakeLock,
        onRunningChanged: runningChanges.add,
        onRewriteFinished: (id, style, f) => acts.rewriteFinished(id, style, f),
      );
      return acts = SessionActions(
        sessions: c.read(synthesisRepositoryProvider.notifier),
        startRun: () {
          final run = r.run(manual: true);
          runs.add(run);
          return run;
        },
        notify: notices.add,
        folders: () async => folders,
        stopRun: r.stopRewrite,
      );
    }

    ThoughtActions thoughtActions() => ThoughtActions(
          notes: notes,
          sessions: app().read(synthesisRepositoryProvider.notifier),
          startRewrite: () {
            final run = r.run(manual: true);
            runs.add(run);
            return run;
          },
        );

    SynthesisCluster byId(String id) => sessions().firstWhere((s) => s.clusterId == id);

    group('a merge', () {
      test('appends the source under the target with its title as a heading, flags nothing and starts no run',
          () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        final y = await thought('Book the venue.', 600, state: ThoughtState.synthesized);
        await storeSession(session('big', 'Work', '**Release plan**\n\n- Plan the release.', [x]));
        await storeSession(session('small', 'Work', '**Venue**\n\n- Book the venue.', [y]).copyWith(isUnread: true));
        app().read(synthesisRepositoryProvider);
        wire();
        await app().read(synthesisRepositoryProvider.notifier).hydrated;

        app().read(synthesisRepositoryProvider.notifier).mergeClusters('small', 'big');

        final merged = sessions().single;
        expect(merged.clusterId, 'big');
        expect(merged.synthesizedContent, '**Release plan**\n\n- Plan the release.\n\n**Venue**\n\n- Book the venue.');
        expect(merged.isReprocessing, isFalse);
        expect(merged.isUnread, isFalse, reason: 'the user\'s own action');
        expect(merged.appliedStyleId, defaultNoteStyleId);
        expect(merged.originNotes.map((o) => o.id), [x.id, y.id]);
        expect(merged.sessionStart, x.createdAt);
        expect(merged.sessionEnd, y.createdAt);
        expect(merged.sessionDuration, const Duration(minutes: 600));
        expect(runs, isEmpty);
        expect(engine.prompts, isEmpty);
      });

      test('a hand-edited target stays edited by hand; a flag it already had stays', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        final y = await thought('Book the venue.', 10, state: ThoughtState.synthesized);
        final z = await thought('Call Ana.', 20, state: ThoughtState.synthesized);
        await storeSession(session('mine', 'Work', '**Mine**\n\nMy words.', [x], style: manualStyleId));
        await storeSession(session('flagged', 'Work', '**Old**', [y], reprocessing: true, style: 'journal'));
        await storeSession(session('src', 'Work', '**Ana**\n\n- Call Ana.', [z]));
        final repo = app().read(synthesisRepositoryProvider.notifier);
        await repo.hydrated;

        repo.mergeClusters('src', 'mine');
        expect(byId('mine').synthesizedContent, '**Mine**\n\nMy words.\n\n**Ana**\n\n- Call Ana.');
        expect(byId('mine').isHandEdited, isTrue);
        expect(byId('mine').isReprocessing, isFalse);

        repo.mergeClusters('mine', 'flagged');
        expect(byId('flagged').isReprocessing, isTrue);
        expect(byId('flagged').appliedStyleId, 'journal');
      });

      test('into a note in Original words rebuilds it from all its thoughts, without the model', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        final y = await thought('Book the venue.', 10, state: ThoughtState.synthesized);
        await storeSession(session('orig', 'Work', '**Release**\n\nPlan the release.', [x], style: originalWordsStyleId));
        await storeSession(session('src', 'Work', '**Venue**\n\n- Book the venue.', [y]));
        final repo = app().read(synthesisRepositoryProvider.notifier);
        await repo.hydrated;

        repo.mergeClusters('src', 'orig');

        final s = sessions().single;
        expect(s.synthesizedContent, '**Release**\n\nPlan the release.\n\nBook the venue.');
        expect(s.appliedStyleId, originalWordsStyleId);
        expect(s.isReprocessing, isFalse);
      });
    });

    group('Stop', () {
      test('during a rewrite keeps the note, clears the flag, and the run goes on to the next flagged note', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        final y = await thought('Book the venue.', 300, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Stale one.', [x], reprocessing: true));
        await storeSession(session('s2', 'Work', 'Stale two.', [y], reprocessing: true));
        final held = Completer<void>();
        engine.responder = (p) {
          if (!promptThoughts(p).contains('Plan the release.')) return defaultReply(p);
          if (!held.isCompleted) held.complete();
          return null; // holds until the generation is stopped
        };
        final a = wire();
        await app().read(synthesisRepositoryProvider.notifier).hydrated;

        final run = r.run(manual: false);
        await held.future;
        await a.stopRewrite('s1');

        expect(await run, SynthesisRunResult.completed);
        expect(byId('s1').synthesizedContent, 'Stale one.');
        expect(byId('s1').isReprocessing, isFalse);
        expect(byId('s2').synthesizedContent, 'Book the venue.');
        expect(byId('s2').isReprocessing, isFalse);
        expect(engine.prompts.where((p) => promptThoughts(p).contains('Plan the release.')), hasLength(1),
            reason: 'the stopped rewrite is not tried again in the same run');
        expect(notices, isEmpty, reason: 'a stop is not a failure');
        expectModelReleased();

        // Nothing resumes later: the flag is gone.
        await app().read(synthesisRepositoryProvider.notifier).pendingWrites;
        expect((await store.loadAll()).firstWhere((s) => s.clusterId == 's1').isReprocessing, isFalse);
        expect(await r.run(manual: false), SynthesisRunResult.nothingToDo);
      });

      test('of a pending restyle puts back the style the note is still written in', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Organised text.', [x]));
        final held = Completer<void>();
        engine.responder = (p) {
          if (!held.isCompleted) held.complete();
          return null;
        };
        final a = wire();
        await app().read(synthesisRepositoryProvider.notifier).hydrated;

        await a.applyStyle('s1', 'journal');
        expect(byId('s1').appliedStyleId, 'journal');
        await held.future;
        await a.stopRewrite('s1');

        expect(await runs.single, SynthesisRunResult.completed);
        final s = byId('s1');
        expect(s.appliedStyleId, defaultNoteStyleId);
        expect(s.synthesizedContent, 'Organised text.');
        expect(s.isReprocessing, isFalse);
        expect(notices, isEmpty);
      });

      test('of a note waiting for its turn clears its flag; the run never writes it', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        final y = await thought('Book the venue.', 300, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Stale one.', [x], reprocessing: true));
        await storeSession(session('s2', 'Work', 'Stale two.', [y], reprocessing: true));
        final held = Completer<void>();
        final release = Completer<void>();
        String? first;
        engine.responder = (p) {
          if (held.isCompleted) return defaultReply(p);
          first = promptThoughts(p).single;
          held.complete();
          return release.future.then((_) => defaultReply(p));
        };
        final a = wire();
        await app().read(synthesisRepositoryProvider.notifier).hydrated;

        final run = r.run(manual: false);
        await held.future;
        final waiting = first == 'Plan the release.' ? 's2' : 's1';
        await a.stopRewrite(waiting);
        release.complete();

        expect(await run, SynthesisRunResult.completed);
        expect(engine.prompts, hasLength(1));
        expect(byId(waiting).synthesizedContent, startsWith('Stale'));
        expect(byId(waiting).isReprocessing, isFalse);
      });

      test('between the pieces of a long rewrite prevents the next piece', () async {
        String words(String w) => List.filled(300, w).join(' ');
        final x = await thought('${words('alpha')}.', 0, state: ThoughtState.synthesized);
        final y = await thought('${words('beta')}.', 10, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Stale long.', [x, y], reprocessing: true));
        final wake = _HookedWakeLock();
        final a = wire(wakeLock: wake);
        // The hold before the second piece's model call: the first piece has been answered.
        wake.onHold = () async {
          if (engine.prompts.length == 1) await a.stopRewrite('s1');
        };
        await app().read(synthesisRepositoryProvider.notifier).hydrated;

        expect(await r.run(manual: false), SynthesisRunResult.completed);

        expect(engine.prompts, hasLength(1));
        expect(byId('s1').synthesizedContent, 'Stale long.');
        expect(byId('s1').isReprocessing, isFalse);
      });

      test('a recording that asked for speech during the stopped rewrite still preempts the run afterwards', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        final y = await thought('Book the venue.', 300, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Stale one.', [x], reprocessing: true));
        await storeSession(session('s2', 'Work', 'Stale two.', [y], reprocessing: true));
        final held = Completer<void>();
        String? first;
        engine.responder = (p) {
          if (held.isCompleted) return defaultReply(p);
          first = promptThoughts(p).single;
          held.complete();
          return null;
        };
        final a = wire();
        await app().read(synthesisRepositoryProvider.notifier).hydrated;

        final run = r.run(manual: false);
        await held.future;
        final speech = lifecycle.ensureModelsLoaded(reason: 'recording');
        await Future<void>.delayed(const Duration(milliseconds: 5));
        expect(arbiter.holder, HeavyModel.language, reason: 'a write turn is not interrupted by capture');
        final stopped = first == 'Plan the release.' ? 's1' : 's2';
        await a.stopRewrite(stopped);

        expect(await run, SynthesisRunResult.preempted);
        await speech;
        expect(engine.prompts, hasLength(1), reason: 'no turn starts once the speech model is asked for');
        expect(byId(stopped).synthesizedContent, startsWith('Stale'));
        expect(byId(stopped).isReprocessing, isFalse);
        final other = stopped == 's1' ? 's2' : 's1';
        expect(byId(other).isReprocessing, isTrue, reason: 'left for the next run');
        expect(log.indexOf('llm-dispose'), lessThan(log.indexOf('stt-load')));
        expect(arbiter.holder, HeavyModel.speech);
      });

      test('a stop followed by a recording during the next rewrite still preempts the run', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        final y = await thought('Book the venue.', 300, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Stale one.', [x], reprocessing: true));
        await storeSession(session('s2', 'Work', 'Stale two.', [y], reprocessing: true));
        final firstHeld = Completer<void>();
        final secondHeld = Completer<void>();
        final release = Completer<void>();
        String? first;
        engine.responder = (p) {
          if (!firstHeld.isCompleted) {
            first = promptThoughts(p).single;
            firstHeld.complete();
            return null;
          }
          secondHeld.complete();
          return release.future.then((_) => defaultReply(p));
        };
        final a = wire();
        await app().read(synthesisRepositoryProvider.notifier).hydrated;

        final run = r.run(manual: false);
        await firstHeld.future;
        await a.stopRewrite(first == 'Plan the release.' ? 's1' : 's2');
        await secondHeld.future;
        final speech = lifecycle.ensureModelsLoaded(reason: 'recording');
        await Future<void>.delayed(const Duration(milliseconds: 5));
        release.complete();

        // The last write turn is finished and committed, the run completes, then speech loads.
        expect(await run, SynthesisRunResult.completed);
        await speech;
        expect(sessions().every((s) => !s.isReprocessing), isTrue);
        expect(log.indexOf('llm-dispose'), lessThan(log.indexOf('stt-load')));
        expect(arbiter.holder, HeavyModel.speech);
      });

      test('the first writing of new thoughts cannot be stopped', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Plan the release.', [x]));
        final b = await thought('Book the venue.', 10);
        final held = Completer<void>();
        final release = Completer<void>();
        engine.responder = (p) {
          if (isOrganise(p)) return defaultReply(p);
          held.complete();
          return release.future.then((_) => defaultReply(p));
        };
        final a = wire();
        await app().read(synthesisRepositoryProvider.notifier).hydrated;

        final run = r.run(manual: false);
        await held.future;
        await a.stopRewrite('s1');
        release.complete();

        expect(await run, SynthesisRunResult.completed);
        expect(byId('s1').synthesizedContent, 'Plan the release. Book the venue.');
        expect((await reload(b)).state, ThoughtState.synthesized);
      });

      test('a stop with no rewrite going changes nothing; an unknown note is ignored', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Note.', [x], style: 'journal'));
        final a = wire();
        await app().read(synthesisRepositoryProvider.notifier).hydrated;

        await a.stopRewrite('s1');
        await a.stopRewrite('nope');

        expect(byId('s1').appliedStyleId, 'journal');
        expect(byId('s1').isReprocessing, isFalse);
        expect(runs, isEmpty);
      });
    });

    group('Original words', () {
      test('choosing it makes the note its title and its thoughts in time order; no flag, no run, still read',
          () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        final y = await thought('Move it to Monday.', 10, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', '**Release plan**\n\n- Plan the release on Monday.', [y, x]));
        final a = wire();
        await app().read(synthesisRepositoryProvider.notifier).hydrated;

        await a.applyStyle('s1', originalWordsStyleId);

        final s = sessions().single;
        expect(s.synthesizedContent, '**Release plan**\n\nPlan the release.\n\nMove it to Monday.');
        expect(s.appliedStyleId, originalWordsStyleId);
        expect(s.isReprocessing, isFalse);
        expect(s.isUnread, isFalse);
        expect(runs, isEmpty);
        expect(engine.prompts, isEmpty);
      });

      test('chosen while a rewrite of the note is going stops that rewrite', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', '**Release**\n\nOld.', [x]));
        final held = Completer<void>();
        engine.responder = (p) {
          if (!held.isCompleted) held.complete();
          return null;
        };
        final a = wire();
        await app().read(synthesisRepositoryProvider.notifier).hydrated;

        await a.applyStyle('s1', 'journal');
        await held.future;
        await a.applyStyle('s1', originalWordsStyleId);

        expect(await runs.single, SynthesisRunResult.completed);
        final s = sessions().single;
        expect(s.synthesizedContent, '**Release**\n\nPlan the release.');
        expect(s.appliedStyleId, originalWordsStyleId);
        expect(s.isReprocessing, isFalse);
        expect(notices, isEmpty);
      });

      test('survives a store round trip: the style is not reset to organised after a restart', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', '**Release**\n\nOld.', [x]));
        final a = wire();
        await app().read(synthesisRepositoryProvider.notifier).hydrated;
        await a.applyStyle('s1', originalWordsStyleId);
        await app().read(synthesisRepositoryProvider.notifier).pendingWrites;

        final next = ProviderContainer(overrides: [
          notesRepositoryProvider.overrideWithValue(notes),
          synthesisSessionStoreProvider.overrideWithValue(store),
          folderStoreProvider.overrideWithValue(MemoryFolderStore()),
        ]);
        addTearDown(next.dispose);
        next.read(synthesisRepositoryProvider);
        await next.read(synthesisRepositoryProvider.notifier).hydrated;

        final restored = next.read(synthesisRepositoryProvider).single;
        expect(restored.appliedStyleId, originalWordsStyleId);
        expect(restored.isOriginalWords, isTrue);
        expect(restored.synthesizedContent, '**Release**\n\nPlan the release.');
        expect(noteStyleLabel(restored.appliedStyleId), 'Original words');
      });

      test('a thought edited or deleted rebuilds the text at once, without a flag or a run', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        final y = await thought('Move it to Monday.', 10, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', '**Release**\n\nPlan the release.\n\nMove it to Monday.', [x, y],
            style: originalWordsStyleId));
        wire();
        await app().read(synthesisRepositoryProvider.notifier).hydrated;

        await thoughtActions().editText(x, 'Plan the big release.');
        expect(sessions().single.synthesizedContent, '**Release**\n\nPlan the big release.\n\nMove it to Monday.');
        expect(sessions().single.isReprocessing, isFalse);

        await thoughtActions().delete(y);
        expect(sessions().single.synthesizedContent, '**Release**\n\nPlan the big release.');
        expect(sessions().single.isReprocessing, isFalse);
        expect(sessions().single.appliedStyleId, originalWordsStyleId);
        expect(runs, isEmpty);
      });

      test('a thought moved in or out rebuilds both notes in Original words at once', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        final y = await thought('Move it to Monday.', 10, state: ThoughtState.synthesized);
        final z = await thought('Book the venue.', 20, state: ThoughtState.synthesized);
        await storeSession(session('o1', 'Work', '**One**\n\nPlan the release.\n\nMove it to Monday.', [x, y],
            style: originalWordsStyleId));
        await storeSession(session('o2', 'Work', '**Two**\n\nBook the venue.', [z], style: originalWordsStyleId));
        final repo = app().read(synthesisRepositoryProvider.notifier);
        await repo.hydrated;

        repo.ejectRawNoteToTarget('o1', 'o2', y.id);

        expect(byId('o1').synthesizedContent, '**One**\n\nPlan the release.');
        expect(byId('o2').synthesizedContent, '**Two**\n\nMove it to Monday.\n\nBook the venue.');
        expect(sessions().every((s) => !s.isReprocessing), isTrue);

        repo.ejectRawNoteToIndependent('o2', z.id);
        expect(byId('o2').synthesizedContent, '**Two**\n\nMove it to Monday.');
        expect(byId('o2').isReprocessing, isFalse);
      });

      test('a new thought filed into it is appended by the run itself, with no write turn', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', '**Release**\n\nPlan the release.', [x], style: originalWordsStyleId));
        final b = await thought('Move it to Monday.', 10);
        wire();

        expect(await r.run(manual: false), SynthesisRunResult.completed);

        expect(engine.prompts.where((p) => !isOrganise(p)), isEmpty);
        final s = sessions().single;
        expect(s.synthesizedContent, '**Release**\n\nPlan the release.\n\nMove it to Monday.');
        expect(s.appliedStyleId, originalWordsStyleId);
        expect(s.originNotes.map((o) => o.id), [x.id, b.id]);
        expect((await reload(b)).state, ThoughtState.synthesized);
      });

      test('moving it to a folder with another default style keeps Original words', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', '**Release**\n\nPlan the release.', [x], style: originalWordsStyleId));
        final a = wire(folders: const [
          FolderDefinition(name: 'Work', description: 'w'),
          FolderDefinition(name: 'Personal', description: 'p', defaultStyleId: 'journal'),
          FolderDefinition(name: 'Uncategorized', description: 'u'),
        ]);
        await app().read(synthesisRepositoryProvider.notifier).hydrated;

        await a.moveToFolder('s1', 'Personal');

        final s = sessions().single;
        expect(s.folder, 'Personal');
        expect(s.appliedStyleId, originalWordsStyleId);
        expect(s.isReprocessing, isFalse);
        expect(runs, isEmpty);
      });
    });

    group('a folder whose default is Original words (TASK-122, Round 7, decision 7)', () {
      const diaryFolders = [
        FolderDefinition(name: 'Work', description: 'w'),
        FolderDefinition(name: 'Personal', description: 'p', defaultStyleId: originalWordsStyleId),
        FolderDefinition(name: 'Uncategorized', description: 'u'),
      ];

      test('a run files a new note there as its thoughts as captured: organised by the model, never written',
          () async {
        final a = await thought('Tidy the home office.', 0);
        final b = await thought('Water the plants at home.', 5);
        wire(folders: diaryFolders);

        expect(await r.run(manual: false), SynthesisRunResult.completed);

        expect(engine.prompts.where(isOrganise), isNotEmpty);
        expect(engine.prompts.where((p) => !isOrganise(p)), isEmpty);
        final s = sessions().single;
        expect(s.folder, 'Personal');
        expect(s.appliedStyleId, originalWordsStyleId);
        expect(s.synthesizedContent, 'Tidy the home office.\n\nWater the plants at home.');
        expect(s.isReprocessing, isFalse);
        expect((await reload(a)).state, ThoughtState.synthesized);
        expect((await reload(b)).state, ThoughtState.synthesized);
      });

      test('moving a note there makes it Original words at once, as the restyle sheet does: no flag, no run',
          () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        final y = await thought('Move it to Monday.', 10, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', '**Release plan**\n\n- Plan the release on Monday.', [x, y],
            style: 'journal', reprocessing: true));
        final a = wire(folders: diaryFolders);
        await app().read(synthesisRepositoryProvider.notifier).hydrated;

        await a.moveToFolder('s1', 'Personal');

        final s = sessions().single;
        expect(s.folder, 'Personal');
        expect(s.appliedStyleId, originalWordsStyleId);
        expect(s.synthesizedContent, '**Release plan**\n\nPlan the release.\n\nMove it to Monday.');
        expect(s.isReprocessing, isFalse);
        expect(runs, isEmpty);
        expect(engine.prompts, isEmpty);
        expect(notices, isEmpty);
      });

      test('moving a note edited by hand there keeps its text and its style', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'My own words.', [x], style: manualStyleId));
        final a = wire(folders: diaryFolders);
        await app().read(synthesisRepositoryProvider.notifier).hydrated;

        await a.moveToFolder('s1', 'Personal');

        final s = sessions().single;
        expect(s.folder, 'Personal');
        expect(s.appliedStyleId, manualStyleId);
        expect(s.synthesizedContent, 'My own words.');
        expect(runs, isEmpty);
      });

      test('a thought moved out there becomes a note in Original words, made without the model', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        final y = await thought('Move it to Monday.', 10, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Personal', '**Release**\n\n- Plan it.\n- Monday.', [x, y]));
        final a = wire(folders: diaryFolders);
        await app().read(synthesisRepositoryProvider.notifier).hydrated;

        await a.moveThoughtOut('s1', y.id);

        final out = sessions().firstWhere((s) => s.clusterId != 's1');
        expect(out.folder, 'Personal');
        expect(out.appliedStyleId, originalWordsStyleId);
        expect(out.synthesizedContent, 'Move it to Monday.');
        expect(out.isReprocessing, isFalse);
        // The note it left keeps its own style and is rewritten without it by the run.
        for (final run in runs) {
          expect(await run, SynthesisRunResult.completed);
        }
        expect(engine.prompts.where((p) => p.contains('Move it to Monday.')), isEmpty);
        expect(byId('s1').appliedStyleId, defaultNoteStyleId);
        expect(byId(out.clusterId).synthesizedContent, 'Move it to Monday.');
      });
    });
  });

  // User decision 2026-12-07 `b-shape`; PRODUCT_SPEC FR11.17 and FR11.19: the default note carries
  // the things still to do as boxes under `**To do**`, ticks are stored in the note's text, and
  // "Ticking a checklist box is not an edit". A model-written note that replaces a note carries the
  // user's ticks over: kept when only thoughts were added, dropped when anything else changed.
  group('ticks survive a rewrite', () {
    const moveNote = '**Move**\n\n**To do**\n- [x] Call Marta on Saturday.\n- [ ] Buy milk.';

    /// Organise as always; every write turn answers [note].
    void writes(String note) => engine.responder = (p) => isOrganise(p) ? defaultReply(p) : note;

    test('a thought that joins the note keeps the boxes ticked, although the model words the task differently', () async {
      final old = await thought('Call Marta on Saturday.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', moveNote, [old]));
      await thought('Ring Sam about the keys.', 10);
      writes('**Move**\n\n**To do**\n- [ ] Call Marta on Saturday morning.\n- [ ] Buy milk.\n- [ ] Ring Sam about the keys.');

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      final s = sessions().single;
      expect(s.originNotes, hasLength(2));
      expect(s.synthesizedContent,
          '**Move**\n\n**To do**\n- [x] Call Marta on Saturday morning.\n- [ ] Buy milk.\n- [ ] Ring Sam about the keys.');
      await app().read(synthesisRepositoryProvider.notifier).pendingWrites;
      expect((await store.loadAll()).single.synthesizedContent, s.synthesizedContent);
    });

    test('a ticked task the new note no longer has is kept at the end of the list after a thought joined', () async {
      final old = await thought('Call Marta on Saturday.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work',
          '**Move**\n\n**To do**\n- [x] Book the removal van for the move.\n- [ ] Buy milk.', [old]));
      await thought('Ring Sam about the keys.', 10);
      writes('**Move**\n\n**To do**\n- [ ] Buy milk.\n- [ ] Ring Sam about the keys.');

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      expect(sessions().single.synthesizedContent,
          '**Move**\n\n**To do**\n- [ ] Buy milk.\n- [ ] Ring Sam about the keys.\n- [x] Book the removal van for the move.');
    });

    test('a ticked task the new note no longer has is dropped when a thought was deleted', () async {
      final x = await thought('Call Marta on Saturday.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work',
          '**Move**\n\n**To do**\n- [x] Book the removal van for the move.\n- [x] Call Marta on Saturday.\n- [ ] Buy milk.', [x],
          reprocessing: true));
      writes('**Move**\n\n**To do**\n- [ ] Call Marta on Saturday.');

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      final s = sessions().single;
      expect(s.synthesizedContent, '**Move**\n\n**To do**\n- [x] Call Marta on Saturday.');
      expect(s.isReprocessing, isFalse);
      expect(s.synthesizedContent, isNot(contains('removal van')));
    });

    test('Write again in the Actionable style keeps the ticks of the tasks the model words again', () async {
      final x = await thought('Email Daniel the contract.', 0, state: ThoughtState.synthesized);
      final y = await thought('Ring Sam.', 5, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', '**Next steps**\n\n- [x] Email Daniel.\n- [ ] Ring Sam.', [x, y],
          reprocessing: true, style: 'actionable'));
      writes('**Next steps**\n\n- [ ] Email Daniel the contract.\n- [ ] Ring Sam.');

      expect(await runner().run(manual: true), SynthesisRunResult.completed);

      expect(sessions().single.synthesizedContent, '**Next steps**\n\n- [x] Email Daniel the contract.\n- [ ] Ring Sam.');
    });

    test('a session restyled into a form without boxes loses the ticks it cannot show', () async {
      final x = await thought('Call Marta on Saturday.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', moveNote, [x], reprocessing: true, style: 'journal'));
      writes('**Marta**\n\nCall Marta on Saturday.');

      expect(await runner().run(manual: true), SynthesisRunResult.completed);

      expect(sessions().single.synthesizedContent, '**Marta**\n\nCall Marta on Saturday.');
    });

    test('a note with no ticks is stored exactly as the model wrote it, after a join and after a rewrite', () async {
      const reply = '**Move**  \n\n\n**To do**\n- [ ] Call Marta on Saturday.   \n\n- [ ] Ring Sam about the keys.';
      final old = await thought('Call Marta on Saturday.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', '**Move**\n\n**To do**\n- [ ] Call Marta on Saturday.', [old]));
      await thought('Ring Sam about the keys.', 10);
      writes(reply);

      expect(await runner().run(manual: false), SynthesisRunResult.completed);
      expect(sessions().single.synthesizedContent, reply, reason: 'a thought joined');

      app().read(synthesisRepositoryProvider.notifier).markForRewrite('s1');
      expect(await runner().run(manual: true), SynthesisRunResult.completed);
      expect(sessions().single.synthesizedContent, reply, reason: 'written again');
    });

    test('a long note that keeps its text and has the new thought added under it keeps each tick once', () async {
      // The old thought alone is over the write limit of 500 words, so the new thought is written on
      // its own and appended to the note: the ticks are already in the text.
      final old = await thought(List.filled(520, 'word').join(' '), 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', moveNote, [old]));
      await thought('Ring Sam about the keys.', 10);
      const added = '**Keys**\n\n**To do**\n- [ ] Call Marta about the keys.';
      writes(added);

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      expect(sessions().single.synthesizedContent, '$moveNote\n\n$added');
    });

    test('a note edited by hand keeps its own ticks once; the new thought is appended under it', () async {
      const mine = '**My list**\n\n- [x] Call Marta.\n- [ ] Buy milk.';
      final x = await thought('Call Marta.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', mine, [x], style: manualStyleId));
      await thought('Ring Sam about the keys.', 10);
      writes('**Keys**\n\nRing Sam about the keys.');

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      final s = sessions().single;
      expect(s.appliedStyleId, manualStyleId);
      expect(s.synthesizedContent, '$mine\n\n**Added later**\n\nRing Sam about the keys.');
    });

    test('a note in Original words is made from its thoughts as captured; no tick is carried into it', () async {
      final x = await thought('- [ ] Call Marta.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', '- [x] Call Marta.', [x], style: originalWordsStyleId));
      await thought('Ring Sam.', 10);
      writes('never used: Original words needs no model');

      expect(await runner().run(manual: false), SynthesisRunResult.completed);

      expect(sessions().single.synthesizedContent, '- [ ] Call Marta.\n\nRing Sam.');
      expect(engine.prompts.where((p) => !isOrganise(p)), isEmpty);
    });
  });

  // Round 8, decision 12 ("showing exact steps (Sorting 5 thoughts, Writing note 2 of 3) plus a rough range
  // learned from the phone's own earlier runs"): the run publishes its step, and reports one record of
  // every completed run that wrote a note, which is all the phone ever learns its speed from.
  group('the step of a run and the record of a completed run (Round 8, decision 12)', () {
    late List<SynthesisProgress?> seen;
    late List<SynthesisRunRecord> recorded;
    late DateTime clock;
    final start = DateTime(2026, 12, 12, 9);
    const model = 'qwen3-4b.gguf';

    setUp(() {
      seen = [];
      recorded = [];
      clock = start;
    });

    /// A runner that reports into [seen] (also marked in [log]) and [recorded], on a clock the tests move.
    SynthesisRunner tracked({
      void Function(SynthesisProgress? progress)? onProgress,
      Future<void> Function(SynthesisRunRecord record)? onRunRecorded,
      bool Function()? isAppInForeground,
    }) =>
        runner(
          onProgress: onProgress ??
              (p) {
                log.add('progress:${p?.step.name}');
                seen.add(p);
              },
          onRunRecorded: onRunRecorded ?? (r) async => recorded.add(r),
          isAppInForeground: isAppInForeground ?? () => true,
          now: () => clock,
        );

    SynthesisProgress step(SynthesisStep step, int words, {int thoughts = 0, int index = 0, int total = 0}) =>
        SynthesisProgress(
          step: step,
          words: words,
          modelFile: model,
          startedAt: start,
          thoughts: thoughts,
          index: index,
          total: total,
        );

    /// Ten seconds pass at every model turn.
    void slowTurns() => engine.onPrompt = (_) => clock = clock.add(const Duration(seconds: 10));

    group('the step', () {
      test('is published for 3 new thoughts written into 2 notes: preparing, sorting, each note, then nothing', () async {
        await thought('Refactor the queue.', 0);
        await thought('Clean the home office.', 5);
        await thought('Ship the capsule.', 10);
        engine.onPrompt = (p) => log.add(isOrganise(p) ? 'turn:organise' : 'turn:write');

        expect(await tracked().run(manual: false), SynthesisRunResult.completed);

        expect(seen, [
          step(SynthesisStep.preparing, 10),
          step(SynthesisStep.sorting, 10, thoughts: 3),
          step(SynthesisStep.writing, 10, index: 1, total: 2),
          step(SynthesisStep.writing, 10, index: 2, total: 2),
          null,
        ]);
        // Each step is published at its moment: preparing before the model loads, sorting before the
        // organise turn, a note before its write turn, and nothing once the model is freed.
        final events = log.where((e) => e.startsWith('progress:') || e.startsWith('turn:') || e.startsWith('llm-')).toList();
        expect(events, [
          'progress:preparing',
          'llm-load:/models/qwen3-4b.gguf',
          'progress:sorting',
          'turn:organise',
          'progress:writing',
          'turn:write',
          'progress:writing',
          'turn:write',
          'llm-dispose',
          'progress:null',
        ]);
      });

      test('is published for a run with only one flagged note: preparing, rewriting 1 of 1, then nothing', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Stale.', [x], reprocessing: true));

        expect(await tracked().run(manual: false), SynthesisRunResult.completed);

        expect(seen, [
          step(SynthesisStep.preparing, 3),
          step(SynthesisStep.rewriting, 3, index: 1, total: 1),
          null,
        ]);
        expect(seen.whereType<SynthesisProgress>().where((p) => p.step == SynthesisStep.sorting), isEmpty,
            reason: 'no thought waits, so nothing is sorted');
      });

      test('is published for a run with new thoughts and a flagged note, the words of both counted', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Stale.', [x], reprocessing: true));
        await thought('Clean the home office.', 300);

        expect(await tracked().run(manual: false), SynthesisRunResult.completed);

        expect(seen, [
          step(SynthesisStep.preparing, 7),
          step(SynthesisStep.sorting, 7, thoughts: 1),
          step(SynthesisStep.writing, 7, index: 1, total: 1),
          step(SynthesisStep.rewriting, 7, index: 1, total: 1),
          null,
        ]);
      });

      test('counts the corrected text of a thought (its transcript when there is none) and every thought of a flagged note',
          () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        final y = await thought('Move it to Monday.', 10, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Stale.', [x, y], reprocessing: true));
        await notes.saveNote(Note(
            rawText: 'uh  ship   it', correctedText: 'Ship it now please.', createdAt: _t0.add(const Duration(days: 1))));
        await notes.saveNote(Note(rawText: 'one  two\nthree', createdAt: _t0.add(const Duration(days: 2))));

        await tracked().run(manual: false);

        expect(seen.first, step(SynthesisStep.preparing, 3 + 4 + 4 + 3));
        expect(recorded.single.words, 14);
        expect(recorded.single.thoughts, 4);
      });

      test('names each flagged note of a pass by its position; a note that is skipped still counts as one', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Empty.', [], reprocessing: true));
        await storeSession(session('s2', 'Work', 'Stale.', [x], reprocessing: true));
        await app().read(synthesisRepositoryProvider.notifier).hydrated;
        final order = [for (final s in sessions()) s.clusterId];
        expect(order, hasLength(2));

        expect(await tracked().run(manual: false), SynthesisRunResult.completed);

        expect(seen, [
          step(SynthesisStep.preparing, 3),
          step(SynthesisStep.rewriting, 3, index: order.indexOf('s2') + 1, total: 2),
          null,
        ]);
        expect(sessions().map((s) => s.clusterId), ['s2'], reason: 'the empty note was removed');
      });

      test('a rewrite the user stopped still counts as its position', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        final y = await thought('Book the venue.', 300, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Stale one.', [x], reprocessing: true));
        await storeSession(session('s2', 'Work', 'Stale two.', [y], reprocessing: true));
        final held = Completer<void>();
        engine.responder = (p) {
          if (!promptThoughts(p).contains('Plan the release.')) return defaultReply(p);
          if (!held.isCompleted) held.complete();
          return null; // holds until the generation is stopped
        };
        await app().read(synthesisRepositoryProvider.notifier).hydrated;
        final r = tracked();

        final run = r.run(manual: false);
        await held.future;
        // As SessionActions.stopRewrite does: the flag is cleared, then the runner is told.
        app().read(synthesisRepositoryProvider.notifier).clearReprocessing('s1');
        await r.stopRewrite('s1');

        expect(await run, SynthesisRunResult.completed);
        expect(seen, [
          step(SynthesisStep.preparing, 6),
          step(SynthesisStep.rewriting, 6, index: 1, total: 2),
          step(SynthesisStep.rewriting, 6, index: 2, total: 2),
          null,
        ]);
      });

      test('a second pass over notes flagged during the run starts again at 1 of its own total', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        final y = await thought('Move it to Monday.', 10, state: ThoughtState.synthesized);
        final z = await thought('Tell the team.', 20, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Old.', [x, y, z], reprocessing: true));
        final r = tracked();
        final gate = Completer<void>();
        final firstWriteSent = Completer<void>();
        engine.responder = (p) async {
          if (!firstWriteSent.isCompleted) {
            firstWriteSent.complete();
            await gate.future;
          }
          return defaultReply(p);
        };

        final run = r.run(manual: false);
        await firstWriteSent.future;
        await ThoughtActions(
          notes: notes,
          sessions: app().read(synthesisRepositoryProvider.notifier),
          startRewrite: () => r.run(manual: true),
        ).delete(z);
        gate.complete();

        expect(await run, SynthesisRunResult.completed);
        // The second pass reads the 7 words of the thoughts that are left, on top of the 10 of the first.
        expect(seen, [
          step(SynthesisStep.preparing, 10),
          step(SynthesisStep.rewriting, 10, index: 1, total: 1),
          step(SynthesisStep.rewriting, 17, index: 1, total: 1),
          null,
        ]);
        expect(recorded.single.words, 17);
      });

      test('a thought that joins an existing note: the steps from writing on carry the words of the whole note', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Old note.', [x]));
        await thought('Move it to Monday.', 10);

        expect(await tracked().run(manual: false), SynthesisRunResult.completed);

        // 4 words are new; the note is written whole from its 3 old and 4 new words.
        expect(seen, [
          step(SynthesisStep.preparing, 4),
          step(SynthesisStep.sorting, 4, thoughts: 1),
          step(SynthesisStep.writing, 7, index: 1, total: 1),
          null,
        ]);
        expect(recorded.single.words, 7);
        expect(recorded.single.thoughts, 1);
      });

      test('a session over the write limit that has a note reads only its new thoughts', () async {
        activeProfile = const SynthesisModelProfile(
          modelFileName: 'qwen3-4b.gguf',
          chatFormat: ChatFormat.chatmlNoThink,
          noteStyle: NoteStyle.structured,
          organiseBatchSize: 5,
          writeWordLimit: 10,
          minOutputRatio: 0.4,
          maxOutputRatio: 1.3,
        );
        final x = await thought('one two three four five six seven eight nine', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Old note.', [x]));
        await thought('ten eleven twelve', 10);

        expect(await tracked().run(manual: false), SynthesisRunResult.completed);

        expect(seen, [
          step(SynthesisStep.preparing, 3),
          step(SynthesisStep.sorting, 3, thoughts: 1),
          step(SynthesisStep.writing, 3, index: 1, total: 1),
          null,
        ]);
        expect(recorded.single.words, 3);
      });

      test('a flagged note that a thought joins is read once, in its write turn', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Stale.', [x], reprocessing: true));
        await thought('Move it to Monday.', 10);

        expect(await tracked().run(manual: false), SynthesisRunResult.completed);

        expect(seen, [
          step(SynthesisStep.preparing, 7),
          step(SynthesisStep.sorting, 7, thoughts: 1),
          step(SynthesisStep.writing, 7, index: 1, total: 1),
          null,
        ]);
        expect(recorded.single.words, 7);
      });

      test('a note flagged while the run works adds its words when the pass that rewrites it starts', () async {
        final y1 = await thought('Call the bank today.', 0, state: ThoughtState.synthesized);
        final y2 = await thought('Pay the invoice.', 5, state: ThoughtState.synthesized);
        await storeSession(session('s2', 'Personal', 'Old note.', [y1, y2]));
        await thought('Refactor the queue.', 300);
        final r = tracked();
        final gate = Completer<void>();
        final writeSent = Completer<void>();
        engine.responder = (p) async {
          if (!isOrganise(p) && !writeSent.isCompleted) {
            writeSent.complete();
            await gate.future;
          }
          return defaultReply(p);
        };

        final run = r.run(manual: false);
        await writeSent.future;
        await ThoughtActions(
          notes: notes,
          sessions: app().read(synthesisRepositoryProvider.notifier),
          startRewrite: () => r.run(manual: true),
        ).delete(y2);
        gate.complete();

        expect(await run, SynthesisRunResult.completed);
        expect(seen, [
          step(SynthesisStep.preparing, 3),
          step(SynthesisStep.sorting, 3, thoughts: 1),
          step(SynthesisStep.writing, 3, index: 1, total: 1),
          // The 4 words of the thought that is left in the note flagged meanwhile.
          step(SynthesisStep.rewriting, 7, index: 1, total: 1),
          null,
        ]);
        expect(recorded.single.words, 7);
        expect((recorded.single.thoughts, recorded.single.notes), (1, 2));
      });

      test('carries the model file the run resolved at its start, whatever is chosen meanwhile', () async {
        await thought('Refactor the queue.', 0);
        engine.onPrompt = (_) => activeProfile = SynthesisModelProfile.qwen3_1_7b;

        await tracked().run(manual: false);

        expect({for (final p in seen.whereType<SynthesisProgress>()) p.modelFile}, {'qwen3-4b.gguf'});
        expect(recorded.single.modelFile, 'qwen3-4b.gguf');
      });

      test('a run that fails in the model load publishes preparing, then nothing', () async {
        await thought('Refactor the queue.', 0);
        engine.loadError = Exception('no memory');

        expect(await tracked().run(manual: false), SynthesisRunResult.failed);

        expect(seen, [step(SynthesisStep.preparing, 3), null]);
      });

      test('a run that fails in a model turn ends with nothing', () async {
        await thought('Refactor the queue.', 0);
        engine.responder = (p) => throw Exception('the engine died');

        expect(await tracked().run(manual: false), SynthesisRunResult.failed);

        expect(seen.first, step(SynthesisStep.preparing, 3));
        expect(seen.last, isNull);
        expect(seen.whereType<SynthesisProgress>().map((p) => p.step), [SynthesisStep.preparing, SynthesisStep.sorting]);
      });

      test('a run preempted during the model load publishes preparing, then nothing', () async {
        await thought('Refactor the queue.', 0);
        engine.loadGate = Completer<void>();

        final run = tracked().run(manual: false);
        await until(() => log.any((e) => e.startsWith('llm-load')));
        final speech = lifecycle.ensureModelsLoaded(reason: 'recording');
        engine.loadGate!.complete();

        expect(await run, SynthesisRunResult.preempted);
        await speech;
        expect(seen, [step(SynthesisStep.preparing, 3), null]);
      });

      test('a run preempted between two notes ends with nothing, and never names the note it did not start', () async {
        await thought('Refactor the queue.', 0);
        await thought('Clean the home office.', 5);
        final held = Completer<void>();
        final release = Completer<void>();
        var writes = 0;
        engine.responder = (p) {
          if (isOrganise(p)) return defaultReply(p);
          if (++writes > 1) return defaultReply(p);
          held.complete();
          return release.future.then((_) => defaultReply(p));
        };

        final run = tracked().run(manual: false);
        await held.future;
        final speech = lifecycle.ensureModelsLoaded(reason: 'recording');
        release.complete();

        expect(await run, SynthesisRunResult.preempted);
        await speech;
        expect(seen, [
          step(SynthesisStep.preparing, 7),
          step(SynthesisStep.sorting, 7, thoughts: 2),
          step(SynthesisStep.writing, 7, index: 1, total: 2),
          null,
        ]);
      });

      test('starts when the run takes the model slot, on the clock the runner was given', () async {
        await thought('Refactor the queue.', 0);
        clock = DateTime(2026, 12, 12, 17, 30, 5);

        await tracked().run(manual: false);

        expect(seen.first!.startedAt, DateTime(2026, 12, 12, 17, 30, 5));
        expect(seen.whereType<SynthesisProgress>().map((p) => p.startedAt).toSet(), {DateTime(2026, 12, 12, 17, 30, 5)});
      });

      test('is never published by a run that does nothing, finds no model, or is refused', () async {
        final r = tracked();
        expect(await r.run(manual: false), SynthesisRunResult.nothingToDo);

        await thought('Refactor the queue.', 0);
        activeProfile = null;
        expect(await r.run(manual: false), SynthesisRunResult.noModel);

        activeProfile = _folderStructured;
        captureActive = true;
        expect(await r.run(manual: false), SynthesisRunResult.busy);

        expect(seen, isEmpty);
      });

      test('a callback that throws changes nothing about the run, and every later step is still published', () async {
        await thought('Refactor the queue.', 0);
        await thought('Clean the home office.', 5);
        await thought('Ship the capsule.', 10);
        var calls = 0;
        final logger = RecordingLogger();

        final result = await runner(
          logger: logger,
          onProgress: (_) {
            calls++;
            throw StateError('a broken listener');
          },
        ).run(manual: false);

        expect(result, SynthesisRunResult.completed);
        expect(calls, 5, reason: 'preparing, sorting, two notes, nothing');
        expect(sessions().map((s) => s.folder), ['Personal', 'Work']);
        expect(sessions().firstWhere((s) => s.folder == 'Work').synthesizedContent, 'Refactor the queue. Ship the capsule.');
        expect(engine.prompts, hasLength(3));
        expect(runningChanges, [true, false]);
        for (final n in await notes.getAllNotes()) {
          expect(n.state, ThoughtState.synthesized);
        }
        expectModelReleased();
      });

      test('the provider holds the step and is null when no run works', () {
        final c = ProviderContainer();
        addTearDown(c.dispose);
        expect(c.read(synthesisProgressProvider), isNull);

        c.read(synthesisProgressProvider.notifier).set(step(SynthesisStep.sorting, 10, thoughts: 3));
        expect(c.read(synthesisProgressProvider), step(SynthesisStep.sorting, 10, thoughts: 3));

        c.read(synthesisProgressProvider.notifier).set(null);
        expect(c.read(synthesisProgressProvider), isNull);
      });

      test('has value equality', () {
        expect(step(SynthesisStep.writing, 10, index: 1, total: 2), step(SynthesisStep.writing, 10, index: 1, total: 2));
        expect(step(SynthesisStep.writing, 10, index: 1, total: 2).hashCode,
            step(SynthesisStep.writing, 10, index: 1, total: 2).hashCode);
        expect(step(SynthesisStep.writing, 10, index: 1, total: 2), isNot(step(SynthesisStep.writing, 10, index: 2, total: 2)));
        expect(step(SynthesisStep.writing, 10, index: 1, total: 2), isNot(step(SynthesisStep.rewriting, 10, index: 1, total: 2)));
        expect(step(SynthesisStep.sorting, 10, thoughts: 3), isNot(step(SynthesisStep.sorting, 11, thoughts: 3)));
        expect(
          step(SynthesisStep.sorting, 10, thoughts: 3),
          isNot(SynthesisProgress(
            step: SynthesisStep.sorting,
            words: 10,
            modelFile: model,
            startedAt: start.add(const Duration(seconds: 1)),
            thoughts: 3,
          )),
        );
        expect(
          step(SynthesisStep.sorting, 10, thoughts: 3),
          isNot(SynthesisProgress(
            step: SynthesisStep.sorting,
            words: 10,
            modelFile: 'qwen3-1.7b.gguf',
            startedAt: start,
            thoughts: 3,
          )),
        );
      });
    });

    group('the record of a run', () {
      test('is reported for a completed run that wrote notes: its words, thoughts, notes, model, place and seconds',
          () async {
        await thought('Refactor the queue.', 0);
        await thought('Clean the home office.', 5);
        await thought('Ship the capsule.', 10);
        slowTurns();

        expect(await tracked().run(manual: false), SynthesisRunResult.completed);

        expect(recorded, [
          SynthesisRunRecord(
            modelFile: model,
            words: 10,
            thoughts: 3,
            notes: 2,
            seconds: 30,
            foreground: true,
            at: start.add(const Duration(seconds: 30)),
          ),
        ]);
      });

      // Half speed in the background: a run that was in the foreground for a part of its time and in the
      // background for the rest belongs to neither group, so it teaches the phone nothing.
      test('says where the app was while the run worked: read at the start and at the end', () async {
        await thought('Refactor the queue.', 0);
        var asked = 0;

        await tracked(isAppInForeground: () {
          asked++;
          return true;
        }).run(manual: false);

        expect(recorded.single.foreground, isTrue);
        expect(asked, 2, reason: 'at the start and at the end');
      });

      test('is not reported by a run that began in the foreground and ended in the background', () async {
        await thought('Refactor the queue.', 0);
        var foreground = true;
        engine.onPrompt = (_) => foreground = false; // the user leaves the app during the run

        expect(await tracked(isAppInForeground: () => foreground).run(manual: false), SynthesisRunResult.completed);

        expect(sessions(), hasLength(1));
        expect(recorded, isEmpty);
      });

      test('is not reported by a run that began in the background and ended in the foreground', () async {
        await thought('Refactor the queue.', 0);
        var foreground = false;
        engine.onPrompt = (_) => foreground = true; // the user opens the app during the run

        expect(await tracked(isAppInForeground: () => foreground).run(manual: false), SynthesisRunResult.completed);

        expect(sessions(), hasLength(1));
        expect(recorded, isEmpty);
      });

      test('a run that left and came back to the same place is reported for it: only the two ends are read', () async {
        await thought('Refactor the queue.', 0);
        var foreground = true;
        engine.onPrompt = (p) => foreground = isOrganise(p) ? false : true;

        await tracked(isAppInForeground: () => foreground).run(manual: false);

        expect(recorded.single.foreground, isTrue);
      });

      test('says background when the app was not in the foreground, and when that is not known', () async {
        await thought('Refactor the queue.', 0);
        await tracked(isAppInForeground: () => false).run(manual: false);
        expect(recorded.single.foreground, isFalse);

        recorded.clear();
        await thought('Clean the home office.', 5);
        await tracked(isAppInForeground: () => throw StateError('no binding')).run(manual: false);
        expect(recorded.single.foreground, isFalse);
        expect(recorded.single.notes, 1);

        recorded.clear();
        await thought('Ship the capsule.', 10);
        await runner(onRunRecorded: (r) async => recorded.add(r), now: () => clock).run(manual: false);
        expect(recorded.single.foreground, isFalse, reason: 'a runner not told says nothing it does not know');
      });

      test('counts a rewritten note as a note written: a run with only a flagged note', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Stale.', [x], reprocessing: true));
        slowTurns();

        expect(await tracked().run(manual: false), SynthesisRunResult.completed);

        expect(recorded.single.words, 3);
        expect(recorded.single.thoughts, 1);
        expect(recorded.single.notes, 1);
        expect(recorded.single.seconds, 10);
      });

      test('counts both the notes written from new thoughts and the notes rewritten', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        final y = await thought('Move it to Monday.', 10, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Stale.', [x, y], reprocessing: true));
        await thought('Clean the home office.', 300);

        expect(await tracked().run(manual: false), SynthesisRunResult.completed);

        final record = recorded.single;
        expect((record.words, record.thoughts, record.notes), (11, 3, 2));
      });

      test('a run that wrote one note and could not write another is a completed run with 1 note and all its words',
          () async {
        await thought('Refactor the queue.', 0);
        await thought('Clean the home office.', 5);
        engine.responder = (p) => !isOrganise(p) && p.contains('Refactor the queue.') ? '' : defaultReply(p);

        expect(await tracked().run(manual: false), SynthesisRunResult.completed);

        final record = recorded.single;
        expect((record.words, record.thoughts, record.notes), (7, 2, 1));
      });

      test('is not reported by a run in which no write turn read a word: a note made in Original words', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', '**Release**\n\nPlan the release.', [x], style: originalWordsStyleId));
        await thought('Move it to Monday.', 10);

        expect(await tracked().run(manual: false), SynthesisRunResult.completed);

        expect(sessions().single.synthesizedContent, '**Release**\n\nPlan the release.\n\nMove it to Monday.');
        expect(engine.prompts.where((p) => !isOrganise(p)), isEmpty);
        expect(recorded, isEmpty, reason: 'its time is the sorting, not the words of a note: it would teach a false speed');
      });

      test('is not reported by a run that failed', () async {
        await thought('Refactor the queue.', 0);
        engine.loadError = Exception('no memory');
        expect(await tracked().run(manual: false), SynthesisRunResult.failed);

        engine.loadError = null;
        engine.responder = (p) => throw Exception('the engine died');
        expect(await tracked().run(manual: false), SynthesisRunResult.failed);

        expect(recorded, isEmpty);
      });

      test('is not reported by a run that was preempted, not even after it wrote a note', () async {
        await thought('Refactor the queue.', 0);
        await thought('Clean the home office.', 5);
        final held = Completer<void>();
        final release = Completer<void>();
        var writes = 0;
        engine.responder = (p) {
          if (isOrganise(p)) return defaultReply(p);
          if (++writes > 1) return defaultReply(p);
          held.complete();
          return release.future.then((_) => defaultReply(p));
        };

        final run = tracked().run(manual: false);
        await held.future;
        final speech = lifecycle.ensureModelsLoaded(reason: 'recording');
        release.complete();

        expect(await run, SynthesisRunResult.preempted);
        await speech;
        expect(sessions(), hasLength(1), reason: 'a note was written before the stop');
        expect(recorded, isEmpty);
      });

      test('is not reported by a run with nothing to do, no model, or one that is refused', () async {
        final r = tracked();
        expect(await r.run(manual: false), SynthesisRunResult.nothingToDo);

        await thought('Refactor the queue.', 0);
        activeProfile = null;
        expect(await r.run(manual: false), SynthesisRunResult.noModel);

        activeProfile = _folderStructured;
        captureActive = true;
        expect(await r.run(manual: false), SynthesisRunResult.busy);

        expect(recorded, isEmpty);
      });

      test('is not reported by a completed run that wrote nothing: no valid reply to sort', () async {
        await thought('Refactor the queue.', 0);
        engine.responder = (p) => isOrganise(p) ? 'no idea' : defaultReply(p);

        expect(await tracked().run(manual: false), SynthesisRunResult.completed);

        expect(sessions(), isEmpty);
        expect(recorded, isEmpty);
      });

      test('is not reported by a completed run that wrote nothing: no valid rewrite', () async {
        final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', 'Stale.', [x], reprocessing: true));
        engine.responder = (p) => '';

        expect(await tracked().run(manual: false), SynthesisRunResult.completed);

        expect(sessions().single.synthesizedContent, 'Stale.');
        expect(recorded, isEmpty);
      });

      test('a recorder that throws, synchronously or later, changes nothing about the run or its result', () async {
        await thought('Refactor the queue.', 0);
        await thought('Clean the home office.', 5);
        final logger = RecordingLogger();

        final result = await runner(
          logger: logger,
          onRunRecorded: (_) => throw StateError('the store is gone'),
          isAppInForeground: () => true,
          now: () => clock,
        ).run(manual: false);

        expect(result, SynthesisRunResult.completed);
        expect(sessions(), hasLength(2));
        expect(runningChanges, [true, false]);
        expectModelReleased();

        await thought('Ship the capsule.', 10);
        final later = await runner(
          logger: logger,
          onRunRecorded: (_) async => throw StateError('the store failed while writing'),
          isAppInForeground: () => true,
          now: () => clock,
        ).run(manual: false);

        expect(later, SynthesisRunResult.completed);
        expect(runningChanges, [true, false, true, false]);
        expectModelReleased();
      });

      test('is not reported by a run whose clock was set back meanwhile: it measured nothing', () async {
        await thought('Refactor the queue.', 0);
        engine.onPrompt = (_) => clock = clock.subtract(const Duration(hours: 1));

        expect(await tracked().run(manual: false), SynthesisRunResult.completed);

        expect(sessions(), hasLength(1));
        expect(recorded, isEmpty);
      });

      test('never holds up the end of the run, even when the store is stuck', () async {
        await thought('Refactor the queue.', 0);
        final stuck = Completer<void>();

        expect(await tracked(onRunRecorded: (_) => stuck.future).run(manual: false), SynthesisRunResult.completed);

        expect(runningChanges, [true, false]);
        stuck.complete();
      });

      test('is reported once the model is freed and the screens are told the run is over', () async {
        await thought('Refactor the queue.', 0);
        bool? modelFreed;
        bool? screensTold;

        await tracked(onRunRecorded: (record) async {
          modelFreed = !llm.isInitialized && arbiter.holder == null;
          screensTold = runningChanges.last == false;
        }).run(manual: false);

        expect(modelFreed, isTrue);
        expect(screensTold, isTrue);
      });
    });
  });

  // Round 8, answer r8-01 of the user (2026-12-12), TASK-153: "Keep it as a note in your own words
  // - the note gets the model's title and your sentence exactly as you said it, marked `In your own
  // words`, with `Write again`. No thought is left without a note for this reason. This changes your
  // rule of 21 November (nothing stands in for the model's text) in this one case." The other option,
  // which the user did not choose, was the failed state under `Failed` in Capture.
  group('a thought the model cannot write becomes a note in its own words (Round 8, answer r8-01)', () {
    const journalFolders = [
      FolderDefinition(name: 'Work', description: 'w', defaultStyleId: 'journal'),
      FolderDefinition(name: 'Personal', description: 'p'),
      FolderDefinition(name: 'Uncategorized', description: 'u'),
    ];
    final filler = List.filled(100, 'filler').join(' ');
    late List<Future<SynthesisRunResult>> runs;
    late List<RestyleNotice> notices;
    late List<AppNotice> failures;
    late List<String> finished;

    setUp(() {
      runs = [];
      notices = [];
      failures = [];
      finished = [];
    });

    /// The model files every thought and writes a padded note under [title] (or none).
    String padded(String p, {String? title = '**Plumber visit**'}) =>
        isOrganise(p) ? defaultReply(p) : '${title == null ? '' : '$title\n\n'}$filler';

    /// The model files every thought and gives no usable note.
    String writeRejected(String p) => isOrganise(p) ? defaultReply(p) : '';

    SynthesisRunner runnerFor({List<FolderDefinition> folders = defaultFolders, RecordingLogger? logger}) => runner(
          folders: () async => folders,
          logger: logger,
          onRewriteFinished: (id, style, failure) => finished.add('$id $style $failure'),
        );

    /// The actions wired to a runner as in the app (see `sessionActionsProvider`).
    SessionActions actions({List<FolderDefinition> folders = defaultFolders}) {
      late SessionActions a;
      final r = runner(folders: () async => folders, onRewriteFinished: (id, style, f) => a.rewriteFinished(id, style, f));
      return a = SessionActions(
        sessions: app().read(synthesisRepositoryProvider.notifier),
        startRun: () {
          final run = r.run(manual: true);
          runs.add(run);
          return run;
        },
        notify: notices.add,
        rewriteFailed: failures.add,
        folders: () async => folders,
      );
    }

    ThoughtActions thoughtActions() => ThoughtActions(
          notes: notes,
          sessions: app().read(synthesisRepositoryProvider.notifier),
          startRewrite: () {
            final run = runner().run(manual: true);
            runs.add(run);
            return run;
          },
        );

    Future<void> expectSynthesized(Note n) async {
      final r = await reload(n);
      expect(r.state, ThoughtState.synthesized);
      expect(r.failureReason, isNull);
      expect(r.synthesisAttempts, 0);
      expect(isSynthesisFailed(r), isFalse);
      expect(isWaitingForSynthesis(r), isFalse);
    }

    test('a lone thought rejected twice becomes a note with the model\'s title and its exact words', () async {
      final a = await thought('Call the plumber about the tap.', 0);
      engine.responder = padded;
      final logger = RecordingLogger();

      expect(await runnerFor(folders: journalFolders, logger: logger).run(manual: false), SynthesisRunResult.completed);

      expect(engine.prompts.where((p) => !isOrganise(p)), hasLength(2), reason: 'the journal asks again, strictly');
      final s = sessions().single;
      expect(s.folder, 'Work');
      expect(s.appliedStyleId, ownWordsStyleId);
      expect(s.synthesizedContent, '**Plumber visit**\n\nCall the plumber about the tap.');
      expect(s.originNotes.map((o) => o.id), [a.id]);
      expect(s.isUnread, isTrue);
      expect(s.isReprocessing, isFalse);
      expect(s.isOwnWords, isTrue);
      await expectSynthesized(a);
      expect(logger.infos,
          contains('[Synthesis] Thought ids [${a.id}] kept in their own words: no valid note for the Work session.'));
      expect(logger.infos.where((l) => l.contains('Marked thought ids')), isEmpty);
      expect(finished, isEmpty, reason: 'no note was written in a style, so no rewrite finished');
      expectModelReleased();
      await app().read(synthesisRepositoryProvider.notifier).pendingWrites;
      expect((await store.loadAll()).single.appliedStyleId, ownWordsStyleId, reason: 'stored, so it survives a restart');
    });

    test('a thought written by a style that asks once is kept the same way', () async {
      final a = await thought('Call the plumber about the tap.', 0);
      engine.responder = padded;

      expect(await runnerFor().run(manual: false), SynthesisRunResult.completed);

      expect(engine.prompts.where((p) => !isOrganise(p)), hasLength(1));
      expect(sessions().single.synthesizedContent, '**Plumber visit**\n\nCall the plumber about the tap.');
      await expectSynthesized(a);
    });

    for (final (name, reply) in [
      ('an empty reply', ''),
      ('a reply with no title line', List.filled(100, 'filler').join(' ')),
      ('a reply whose first line is not bold', 'Plumber visit\n\n${List.filled(100, 'filler').join(' ')}'),
    ]) {
      test('without a usable title ($name) the note has no title line, only the thoughts exactly as said', () async {
        final a = await thought('Call the plumber about the tap.', 0);
        final b = await thought('Ask about Thursday.', 5);
        engine.responder = (p) => isOrganise(p) ? defaultReply(p) : reply;

        expect(await runnerFor().run(manual: false), SynthesisRunResult.completed);

        final s = sessions().single;
        expect(s.synthesizedContent, 'Call the plumber about the tap.\n\nAsk about Thursday.');
        expect(s.appliedStyleId, ownWordsStyleId);
        expect(s.originNotes.map((o) => o.id), [a.id, b.id]);
        await expectSynthesized(a);
        await expectSynthesized(b);
      });
    }

    test('a title of more than ten words is not used', () async {
      await thought('Call the plumber about the tap.', 0);
      final long = List.generate(11, (i) => 'w$i').join(' ');
      engine.responder = (p) => padded(p, title: '**$long**');

      expect(await runnerFor().run(manual: false), SynthesisRunResult.completed);

      expect(sessions().single.synthesizedContent, 'Call the plumber about the tap.');
    });

    test('the thoughts of a session keep their time order and their own text, a title is never repeated', () async {
      final second = await thought('Second, then.', 20);
      final first = await thought('First, **bold** and all.', 0);
      engine.responder = (p) => padded(p, title: '**Plumber visit**');

      expect(await runnerFor().run(manual: false), SynthesisRunResult.completed);

      expect(sessions().single.synthesizedContent, '**Plumber visit**\n\nFirst, **bold** and all.\n\nSecond, then.');
      await expectSynthesized(first);
      await expectSynthesized(second);
    });

    test('only the session that cannot be written is kept in its own words: the others are written', () async {
      final a = await thought('Refactor the queue.', 0);
      final b = await thought('Clean the home office.', 5);
      engine.responder = (p) => !isOrganise(p) && p.contains('Refactor') ? '**Queue work**\n\n$filler' : defaultReply(p);

      expect(await runnerFor().run(manual: false), SynthesisRunResult.completed);

      final own = sessions().singleWhere((s) => s.isOwnWords);
      expect(own.folder, 'Work');
      expect(own.synthesizedContent, '**Queue work**\n\nRefactor the queue.');
      final written = sessions().singleWhere((s) => !s.isOwnWords);
      expect(written.folder, 'Personal');
      expect(written.synthesizedContent, 'Clean the home office.');
      expect(written.appliedStyleId, defaultNoteStyleId);
      await expectSynthesized(a);
      await expectSynthesized(b);
    });

    test('a join into a note the model wrote that fails leaves that note as it was and makes a separate note', () async {
      final old = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', '**Release**\n\nOld note.', [old]));
      final a = await thought('Move it to Monday.', 10);
      engine.responder = (p) => padded(p, title: '**Monday move**');

      expect(await runnerFor().run(manual: false), SynthesisRunResult.completed);

      expect(sessions(), hasLength(2));
      final kept = sessions().singleWhere((s) => s.clusterId == 's1');
      expect(kept.synthesizedContent, '**Release**\n\nOld note.');
      expect(kept.appliedStyleId, defaultNoteStyleId);
      expect(kept.originNotes.map((o) => o.id), [old.id]);
      expect(kept.isUnread, isFalse);
      expect(kept.isReprocessing, isFalse);
      final own = sessions().singleWhere((s) => s.clusterId != 's1');
      expect(own.folder, 'Work');
      expect(own.appliedStyleId, ownWordsStyleId);
      expect(own.synthesizedContent, '**Monday move**\n\nMove it to Monday.');
      expect(own.originNotes.map((o) => o.id), [a.id]);
      expect(own.isUnread, isTrue);
      await expectSynthesized(a);
    });

    test('a join into a note edited by hand that fails leaves it as it was and makes a separate note', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      const mine = '**My plan**\n\nI wrote this myself.';
      await storeSession(session('s1', 'Work', mine, [x], style: manualStyleId));
      final a = await thought('Move it to Monday.', 10);
      engine.responder = writeRejected;

      expect(await runnerFor().run(manual: false), SynthesisRunResult.completed);

      final kept = sessions().singleWhere((s) => s.clusterId == 's1');
      expect(kept.synthesizedContent, mine);
      expect(kept.appliedStyleId, manualStyleId);
      expect(kept.originNotes.map((o) => o.id), [x.id]);
      final own = sessions().singleWhere((s) => s.clusterId != 's1');
      expect(own.appliedStyleId, ownWordsStyleId);
      expect(own.synthesizedContent, 'Move it to Monday.');
      await expectSynthesized(a);
    });

    group('a thought that joins a note in its own words', () {
      const ownNote = '**Plumber visit**\n\nCall the plumber.';

      Future<(Note, Note)> setUpOwnWordsNote() async {
        final old = await thought('Call the plumber.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', ownNote, [old], style: ownWordsStyleId));
        final a = await thought('Ask about Thursday.', 10);
        return (old, a);
      }

      test('is written by the model with the whole note\'s thoughts, in the folder\'s default style', () async {
        await setUpOwnWordsNote();
        engine.responder = writeRejected;

        expect(await runnerFor(folders: journalFolders).run(manual: false), SynthesisRunResult.completed);

        final write = engine.prompts.where((p) => !isOrganise(p)).first;
        expect(write, contains(noteStyleById('journal').systemPrompt));
        expect(promptThoughts(write), ['Call the plumber.', 'Ask about Thursday.'],
            reason: 'the note is written whole from its thoughts, not joined to the text of the user\'s own words');
      });

      test('over one write turn is written whole from all its thoughts, never joined to the text it had', () async {
        final long = List.generate(activeProfile!.writeWordLimit - 5, (i) => 'word$i').join(' ');
        final old = await thought(long, 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', '**Plumber visit**\n\n$long', [old], style: ownWordsStyleId));
        await thought('Ask about Thursday and the price of the new tap.', 10);
        engine.responder = defaultReply;

        expect(await runnerFor().run(manual: false), SynthesisRunResult.completed);

        final writes = engine.prompts.where((p) => !isOrganise(p)).toList();
        expect(writes, hasLength(2), reason: 'the old thought is written again, in the first turn');
        expect(promptThoughts(writes.first), [long]);
        final s = sessions().single;
        expect(s.synthesizedContent, '$long\n\nAsk about Thursday and the price of the new tap.');
        expect(s.synthesizedContent, isNot(contains('Plumber visit')), reason: 'the title of the user\'s own words is not kept');
        expect(s.appliedStyleId, defaultNoteStyleId);
      });

      test('that fails is added to it, in the same words, and the note stays in its own words', () async {
        final (old, a) = await setUpOwnWordsNote();
        engine.responder = writeRejected;

        expect(await runnerFor().run(manual: false), SynthesisRunResult.completed);

        final s = sessions().single;
        expect(s.clusterId, 's1');
        expect(s.appliedStyleId, ownWordsStyleId);
        expect(s.synthesizedContent, '**Plumber visit**\n\nCall the plumber.\n\nAsk about Thursday.');
        expect(s.originNotes.map((o) => o.id), [old.id, a.id]);
        expect(s.isUnread, isTrue);
        expect(s.isReprocessing, isFalse);
        await expectSynthesized(a);
        expect(finished, isEmpty);
      });

      test('that succeeds replaces it with the model\'s note, and the note takes the folder\'s default style', () async {
        final (old, a) = await setUpOwnWordsNote();
        engine.responder = defaultReply;

        expect(await runnerFor(folders: journalFolders).run(manual: false), SynthesisRunResult.completed);

        final s = sessions().single;
        expect(s.clusterId, 's1');
        expect(s.appliedStyleId, 'journal');
        expect(s.synthesizedContent, 'Call the plumber. Ask about Thursday.');
        expect(s.originNotes.map((o) => o.id), [old.id, a.id]);
        expect(s.isUnread, isTrue);
        expect(s.isReprocessing, isFalse);
        expect(finished, ['s1 journal null']);
        await expectSynthesized(a);
        await app().read(synthesisRepositoryProvider.notifier).pendingWrites;
        expect((await store.loadAll()).single.appliedStyleId, 'journal');
      });

      test('that succeeds in a folder whose default is organised makes it organised', () async {
        await setUpOwnWordsNote();
        engine.responder = defaultReply;

        expect(await runnerFor().run(manual: false), SynthesisRunResult.completed);

        expect(sessions().single.appliedStyleId, defaultNoteStyleId);
        expect(sessions().single.isOwnWords, isFalse);
      });

      test('after the user chose another style while it was written is not given the folder\'s style', () async {
        await setUpOwnWordsNote();
        final gate = Completer<void>();
        final writeSent = Completer<void>();
        engine.responder = (p) async {
          if (!isOrganise(p) && !writeSent.isCompleted) {
            writeSent.complete();
            await gate.future;
          }
          return defaultReply(p);
        };

        final run = runnerFor(folders: journalFolders).run(manual: false);
        await writeSent.future;
        app().read(synthesisRepositoryProvider.notifier).applyStyle('s1', 'bullets');
        gate.complete();

        expect(await run, SynthesisRunResult.completed);
        expect(sessions().single.appliedStyleId, 'bullets', reason: 'the style the user chose stays');
      });
    });

    test('a session deleted while its note was written leaves the thought in Capture, as for any note', () async {
      final old = await thought('Call the plumber.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', '**Plumber visit**\n\nCall the plumber.', [old], style: ownWordsStyleId));
      final a = await thought('Ask about Thursday.', 10);
      final gate = Completer<void>();
      final writeSent = Completer<void>();
      engine.responder = (p) async {
        if (!isOrganise(p) && !writeSent.isCompleted) {
          writeSent.complete();
          await gate.future;
          return '';
        }
        return defaultReply(p);
      };

      final run = runnerFor().run(manual: false);
      await writeSent.future;
      await app().read(synthesisRepositoryProvider.notifier).deleteCluster('s1');
      gate.complete();

      expect(await run, SynthesisRunResult.completed);
      expect(sessions(), isEmpty);
      final ra = await reload(a);
      expect(ra.state, ThoughtState.processed);
      expect(ra.failureReason, isNull);
      expect(isWaitingForSynthesis(ra), isTrue);
    });

    test('a thought edited while its note was written is in the note as it is now', () async {
      final a = await thought('Call the plumber.', 0);
      final gate = Completer<void>();
      final writeSent = Completer<void>();
      engine.responder = (p) async {
        if (!isOrganise(p) && !writeSent.isCompleted) {
          writeSent.complete();
          await gate.future;
          return '**Plumber visit**\n\n$filler';
        }
        return defaultReply(p);
      };

      final run = runnerFor().run(manual: false);
      await writeSent.future;
      await notes.updateNoteText(a.id, 'Call the plumber and the boiler man.');
      gate.complete();

      expect(await run, SynthesisRunResult.completed);
      final s = sessions().single;
      expect(s.appliedStyleId, ownWordsStyleId);
      expect(s.synthesizedContent, '**Plumber visit**\n\nCall the plumber and the boiler man.');
      expect(s.isReprocessing, isFalse, reason: 'a note in its own words is rebuilt at once, never flagged');
      expect(s.originNotes.single.cleanedText, 'Call the plumber and the boiler man.');
      expect((await reload(a)).state, ThoughtState.synthesized);
    });

    test('a thought deleted while its note was written is not brought back, and no note is made for it', () async {
      final a = await thought('Call the plumber.', 0);
      final gate = Completer<void>();
      final writeSent = Completer<void>();
      engine.responder = (p) async {
        if (!isOrganise(p) && !writeSent.isCompleted) {
          writeSent.complete();
          await gate.future;
          return '';
        }
        return defaultReply(p);
      };

      final run = runnerFor().run(manual: false);
      await writeSent.future;
      await notes.deleteNote(a.id);
      gate.complete();

      expect(await run, SynthesisRunResult.completed);
      expect(await notes.getNoteById(a.id), isNull);
      expect(sessions(), isEmpty);
    });

    test('a thought edited in Capture changes its note in its own words at once: no flag, no run', () async {
      final x = await thought('Call the plumber.', 0, state: ThoughtState.synthesized);
      final y = await thought('Ask about Thursday.', 10, state: ThoughtState.synthesized);
      await storeSession(session(
          's1', 'Work', '**Plumber visit**\n\nCall the plumber.\n\nAsk about Thursday.', [x, y],
          style: ownWordsStyleId));
      app().read(synthesisRepositoryProvider);

      await thoughtActions().editText(x, 'Call the plumber today.');

      var s = sessions().single;
      expect(s.synthesizedContent, '**Plumber visit**\n\nCall the plumber today.\n\nAsk about Thursday.');
      expect(s.appliedStyleId, ownWordsStyleId);
      expect(s.isReprocessing, isFalse);

      await thoughtActions().delete(y);

      s = sessions().single;
      expect(s.synthesizedContent, '**Plumber visit**\n\nCall the plumber today.');
      expect(s.appliedStyleId, ownWordsStyleId);
      expect(s.isReprocessing, isFalse);
      expect(runs, isEmpty);
      expect(engine.prompts, isEmpty, reason: 'the model is not asked');
    });

    test('a thought with no valid folder reply is still marked failed: there is no folder for a note', () async {
      final a = await thought('Call the plumber.', 0);
      engine.responder = (p) => isOrganise(p) ? 'no idea' : defaultReply(p);

      expect(await runnerFor().run(manual: false), SynthesisRunResult.completed);

      expect(sessions(), isEmpty);
      final r = await reload(a);
      expect(r.state, ThoughtState.processed);
      expect(r.failureReason, synthesisFailureReply);
      expect(isSynthesisFailed(r), isTrue);
    });

    test('a run that fails as a whole makes no note in its own words', () async {
      final a = await thought('Call the plumber.', 0);
      engine.responder = (p) => isOrganise(p) ? defaultReply(p) : throw Exception('native fault');

      expect(await runnerFor().run(manual: false), SynthesisRunResult.failed);

      expect(sessions(), isEmpty);
      final r = await reload(a);
      expect(r.state, ThoughtState.processed);
      expect(r.synthesisAttempts, 1);
    });

    test('a failed rewrite of a flagged note is as before: the note is kept, nothing new is made', () async {
      final x = await thought('Plan the release.', 0, state: ThoughtState.synthesized);
      await storeSession(session('s1', 'Work', 'Old.', [x], reprocessing: true, style: 'bullets'));
      engine.responder = defaultReply; // not a list: the Key points form is broken

      expect(await runnerFor().run(manual: true), SynthesisRunResult.completed);

      final s = sessions().single;
      expect(s.synthesizedContent, 'Old.');
      expect(s.appliedStyleId, 'bullets');
      expect(s.isReprocessing, isFalse);
      expect(finished, ['s1 bullets no valid reply']);
    });

    group('Write again', () {
      const ownNote = '**Plumber visit**\n\nCall the plumber.';

      Future<Note> ownWordsNote({String folder = 'Work'}) async {
        final x = await thought('Call the plumber.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', folder, ownNote, [x], style: ownWordsStyleId));
        app().read(synthesisRepositoryProvider);
        return x;
      }

      test('asks for the folder\'s default style; a note written replaces it and takes that style', () async {
        await ownWordsNote();
        engine.responder = defaultReply;
        final a = actions(folders: journalFolders);

        await a.applyStyle('s1', folderDefaultStyle(journalFolders, 'Work'));
        expect(sessions().single.isReprocessing, isTrue);
        expect(sessions().single.synthesizedContent, ownNote, reason: 'the note is as it was until the model has written');
        expect(await runs.single, SynthesisRunResult.completed);

        final s = sessions().single;
        expect(s.appliedStyleId, 'journal');
        expect(s.synthesizedContent, 'Call the plumber.');
        expect(s.isReprocessing, isFalse);
        expect(failures, isEmpty);
      });

      test('that fails restores In your own words, keeps the note exactly and leaves a message in the list', () async {
        await ownWordsNote();
        engine.responder = writeRejected;
        final a = actions();

        await a.applyStyle('s1', defaultNoteStyleId);
        expect(sessions().single.appliedStyleId, defaultNoteStyleId, reason: 'flagged in the style asked for');
        expect(await runs.single, SynthesisRunResult.completed);

        final s = sessions().single;
        expect(s.appliedStyleId, ownWordsStyleId);
        expect(s.synthesizedContent, ownNote);
        expect(s.isReprocessing, isFalse);
        expect(sessions(), hasLength(1), reason: 'a failed rewrite makes no second note');
        expect(notices.single.message, 'Could not rewrite this note as "Organised". It is unchanged.');
        expect(failures.single.clusterId, 's1');
        expect(failures.single.styleLabel, 'Organised');
        expect(failures.single.rewrite, RewriteFailureKind.styleChange);
      });

      test('moving the note to another folder does not rewrite it', () async {
        await ownWordsNote();
        final a = actions(folders: journalFolders);

        await a.moveToFolder('s1', 'Personal');

        final s = sessions().single;
        expect(s.folder, 'Personal');
        expect(s.appliedStyleId, ownWordsStyleId);
        expect(s.synthesizedContent, ownNote);
        expect(s.isReprocessing, isFalse);
        expect(runs, isEmpty);
      });
    });

    group('a note in its own words is rebuilt from its thoughts wherever they change', () {
      Future<List<Note>> twoNotes() async {
        final x = await thought('Call the plumber.', 0, state: ThoughtState.synthesized);
        final y = await thought('Ask about Thursday.', 10, state: ThoughtState.synthesized);
        final z = await thought('Something else.', 30, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', '**Plumber visit**\n\nCall the plumber.\n\nAsk about Thursday.', [x, y],
            style: ownWordsStyleId));
        await storeSession(session('s2', 'Work', '**Other**\n\nOld note.', [z]));
        await app().read(synthesisRepositoryProvider.notifier).hydrated;
        return [x, y, z];
      }

      test('a thought moved out into a note of its own leaves the first rebuilt without it', () async {
        final t = await twoNotes();
        final a = actions();

        await a.moveThoughtOut('s1', t[1].id);
        for (final run in runs) {
          expect(await run, SynthesisRunResult.completed);
        }

        final s = sessions().firstWhere((c) => c.clusterId == 's1');
        expect(s.synthesizedContent, '**Plumber visit**\n\nCall the plumber.');
        expect(s.isReprocessing, isFalse);
        expect(s.isOwnWords, isTrue);
      });

      test('a note merged into it is rebuilt from all the thoughts', () async {
        await twoNotes();

        app().read(synthesisRepositoryProvider.notifier).mergeClusters('s2', 's1');

        final s = sessions().single;
        expect(s.isOwnWords, isTrue);
        expect(s.synthesizedContent, '**Plumber visit**\n\nCall the plumber.\n\nAsk about Thursday.\n\nSomething else.');
      });

      test('a thought moved into it from another note is in it at once; one moved out of it is gone at once', () async {
        final t = await twoNotes();
        final repo = app().read(synthesisRepositoryProvider.notifier);

        repo.ejectRawNoteToTarget('s2', 's1', t[2].id);
        var own = sessions().firstWhere((c) => c.clusterId == 's1');
        expect(own.synthesizedContent, '**Plumber visit**\n\nCall the plumber.\n\nAsk about Thursday.\n\nSomething else.');
        expect(own.isReprocessing, isFalse);

        repo.ejectRawNoteToTarget('s1', 's2', t[1].id);
        own = sessions().firstWhere((c) => c.clusterId == 's1');
        expect(own.synthesizedContent, '**Plumber visit**\n\nCall the plumber.\n\nSomething else.');
        expect(own.isReprocessing, isFalse);
        expect(own.isOwnWords, isTrue);
      });

      test('a flag left on it is settled before any work, without the model: it is rebuilt and the run has nothing to do',
          () async {
        final x = await thought('Call the plumber.', 0, state: ThoughtState.synthesized);
        await storeSession(session('s1', 'Work', '**Plumber visit**\n\nstale', [x], reprocessing: true, style: ownWordsStyleId));

        expect(await runnerFor().run(manual: true), SynthesisRunResult.nothingToDo);

        final s = sessions().single;
        expect(s.synthesizedContent, '**Plumber visit**\n\nCall the plumber.');
        expect(s.isReprocessing, isFalse);
        expect(s.isOwnWords, isTrue);
        expect(engine.prompts, isEmpty);
        expect(log, isEmpty, reason: 'no model was loaded');
      });
    });
  });
}

/// A wake lock whose every hold first awaits [onHold], to act between two model calls.
class _HookedWakeLock implements CpuWakeLock {
  Future<void> Function()? onHold;

  @override
  Future<void> hold(Duration timeout) async => onHold?.call();

  @override
  Future<void> release() async {}
}
