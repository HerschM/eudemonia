import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/ai_processing/llm_service.dart';
import 'package:eudaemonia/features/ai_processing/model_lifecycle_manager.dart';
import 'package:eudaemonia/features/ai_processing/model_residency_arbiter.dart';
import 'package:eudaemonia/features/ai_processing/stt_service.dart';
import 'package:eudaemonia/features/capture/written_note_capture.dart';
import 'package:eudaemonia/features/capture/written_note_inbox_ingestor.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_session_store.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';

import '../synthesis/synthesis_runner_test.dart' show FakeEngine, MemoryFolderStore, defaultReply;

// Round 8, decision 8 (the user's review of 2026-12-12): the speech model is for voice. A session in
// which the user only writes (the pen of the notification, the widget or the app) never loads it:
// saving a written note, ingesting one from the native compose window and a synthesis run over it
// leave the speech model, which is the one that takes seconds and ~200 MB to load, where it was.

/// A speech service that counts its loads and, like the real one, cannot transcribe before it is loaded.
class _SpeechSpy extends STTService {
  int initializeCalls = 0;
  int transcribeCalls = 0;
  bool _loaded = false;

  @override
  bool get isInitialized => _loaded;

  @override
  Future<void> initialize(String modelDir) async {
    initializeCalls++;
    _loaded = true;
  }

  @override
  Future<String> transcribe(String audioFilePath) async {
    transcribeCalls++;
    if (!_loaded) throw StateError('_SpeechSpy used before initialize');
    return 'spoken';
  }

  @override
  void dispose() => _loaded = false;
}

/// The real lifecycle manager over a [_SpeechSpy], counting every request to load the speech model.
class _LifecycleSpy extends ModelLifecycleManager {
  int ensureModelsLoadedCalls = 0;

  _LifecycleSpy(super.stt, {required ModelResidencyArbiter arbiter})
      : super(modelsDirResolver: () async => '/models', arbiter: arbiter);

  @override
  Future<void> ensureModelsLoaded({String reason = 'demand'}) {
    ensureModelsLoadedCalls++;
    return super.ensureModelsLoaded(reason: reason);
  }
}

void main() {
  late Directory documents;
  late NotesRepository repo;
  late _SpeechSpy speech;
  late ModelResidencyArbiter arbiter;
  late _LifecycleSpy lifecycle;
  late AudioQueueService queue;
  late WrittenNoteCapture capture;
  late List<String> log;
  late FakeEngine engine;
  late ProviderContainer container;

  void expectSpeechNeverLoaded() {
    expect(speech.initializeCalls, 0, reason: 'STTService.initialize');
    expect(lifecycle.ensureModelsLoadedCalls, 0, reason: 'ModelLifecycleManager.ensureModelsLoaded');
    expect(speech.transcribeCalls, 0);
    expect(speech.isInitialized, isFalse);
    expect(lifecycle.state, ModelLifecycleState.unloaded);
    expect(arbiter.holder, isNot(HeavyModel.speech));
  }

  setUp(() async {
    documents = await Directory.systemTemp.createTemp('written_only_session_test');
    repo = NotesRepository();
    speech = _SpeechSpy();
    arbiter = ModelResidencyArbiter();
    lifecycle = _LifecycleSpy(speech, arbiter: arbiter);
    // The audio queue of the app, empty: no recording is waiting to be transcribed.
    queue = AudioQueueService(
      speech,
      repo,
      lifecycle,
      storageFileResolver: () async => File('${documents.path}/queue.json'),
      autoLoad: false,
    );
    // The numbering is the queue's, as in the app (see `writtenNoteCaptureProvider`).
    capture = WrittenNoteCapture(notes: repo, nextSequenceNumber: queue.reserveSequenceNumber, onSaved: () {});
    log = [];
    engine = FakeEngine(log, defaultReply);
    container = ProviderContainer(overrides: [
      notesRepositoryProvider.overrideWithValue(repo),
      synthesisSessionStoreProvider.overrideWithValue(SynthesisSessionStore()),
      folderStoreProvider.overrideWithValue(MemoryFolderStore()),
    ]);
  });

  tearDown(() async {
    container.dispose();
    queue.dispose();
    lifecycle.dispose();
    if (await documents.exists()) await documents.delete(recursive: true);
  });

  SynthesisRunner runner() => SynthesisRunner(
        notes: repo,
        sessions: container.read(synthesisRepositoryProvider.notifier),
        readSessions: () => container.read(synthesisRepositoryProvider),
        llm: LLMService(engineFactory: () => engine, stopTimeout: const Duration(seconds: 2)),
        lifecycle: lifecycle,
        arbiter: arbiter,
        // The rule of the app: capture is active while a recording is pending.
        isCaptureActive: () => queue.pendingCount > 0,
        modelsDir: () async => '/models',
        profile: () => SynthesisModelProfile.qwen3_4b.withNoteStyle(NoteStyle.structured).withSubjectNotes(false),
      );

  test('the spy is not vacuous: asking the lifecycle for the models is counted and loads the speech model', () async {
    await lifecycle.ensureModelsLoaded(reason: 'control');

    expect(lifecycle.ensureModelsLoadedCalls, 1);
    expect(speech.initializeCalls, 1);
    expect(speech.isInitialized, isTrue);
    expect(() => _SpeechSpy().transcribe('/a.wav'), throwsA(isA<StateError>()));
  });

  test('saving a written note never loads the speech model', () async {
    final note = await capture.save('Call the plumber about the tap.');

    expect(note, isNotNull);
    expect((await repo.getAllNotes()).single.isWritten, isTrue);
    expectSpeechNeverLoaded();
  });

  test('ingesting a note typed in the native compose window never loads the speech model', () async {
    final inbox = Directory('${documents.path}/${WrittenNoteInboxIngestor.inboxDirectoryName}')..createSync();
    File('${inbox.path}/${DateTime(2026, 12, 12, 9).millisecondsSinceEpoch}.txt').writeAsStringSync('Buy a lamp.');
    final ingestor = WrittenNoteInboxIngestor(capture: capture, notes: repo, documentsDirectory: () async => documents);

    await ingestor.ingestPending();

    final stored = (await repo.getAllNotes()).single;
    expect(stored.correctedText, 'Buy a lamp.');
    expect(stored.isWritten, isTrue);
    expect(inbox.listSync(), isEmpty, reason: 'the note was saved and its file deleted');
    expectSpeechNeverLoaded();
  });

  test('a synthesis run over a written thought, with an empty audio queue, never loads the speech model', () async {
    await capture.save('Call the plumber about the tap.');
    expect(queue.items, isEmpty);

    final result = await runner().run(manual: false);

    expect(result, SynthesisRunResult.completed);
    expect((await repo.getAllNotes()).single.state, ThoughtState.synthesized);
    expect(log, contains('llm-load:/models/qwen3-4b.gguf'), reason: 'the language model did the work');
    expect(log.where((e) => e.startsWith('stt')), isEmpty);
    expectSpeechNeverLoaded();
  });

  test('a whole written-only session, from the pen to the note, never loads the speech model', () async {
    final inbox = Directory('${documents.path}/${WrittenNoteInboxIngestor.inboxDirectoryName}')..createSync();
    File('${inbox.path}/${DateTime(2026, 12, 12, 9).millisecondsSinceEpoch}.txt').writeAsStringSync('Buy a lamp.');
    await WrittenNoteInboxIngestor(capture: capture, notes: repo, documentsDirectory: () async => documents)
        .ingestPending();
    await capture.save('Call the plumber about the tap.', createdAt: DateTime(2026, 12, 12, 9, 5));

    expect(await runner().run(manual: true), SynthesisRunResult.completed);

    expect((await repo.getAllNotes()).every((n) => n.state == ThoughtState.synthesized), isTrue);
    expectSpeechNeverLoaded();
  });
}
