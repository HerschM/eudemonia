import 'package:flutter/services.dart' show appBuildNumber;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_failure_reset.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_retry.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';

// Round 8, decision 2: a new build has new instruction texts and another model answers differently,
// so a thought that failed deserves one new try (the model is deterministic: it would fail the same
// way again otherwise).
class _MemoryStore implements SynthesisFailureResetStore {
  String? stored;
  int saves = 0;
  bool failSave = false;

  @override
  Future<String?> load() async => stored;

  @override
  Future<void> save(String buildNumber) async {
    if (failSave) throw Exception('disk full');
    saves++;
    stored = buildNumber;
  }
}

class _RecordingLogger extends AppLogger {
  final List<String> infos = [];
  final List<String> warnings = [];

  @override
  Future<void> info(String message) async => infos.add(message);

  @override
  Future<void> warning(String message) async => warnings.add(message);
}

/// The chosen model of the app, changed by the test.
class _ChosenModel extends Notifier<SynthesisModelProfile?> {
  @override
  SynthesisModelProfile? build() => null;

  void choose(SynthesisModelProfile? profile) => state = profile;
}

final _chosenModelProvider = NotifierProvider<_ChosenModel, SynthesisModelProfile?>(_ChosenModel.new);

void main() {
  late NotesRepository repo;
  late _MemoryStore store;
  late _RecordingLogger logger;
  SynthesisModelProfile? chosen;

  SynthesisFailureReset reset({String? build = 'build-2'}) => SynthesisFailureReset(
        retry: SynthesisRetry(notes: repo),
        store: store,
        activeProfile: () => chosen,
        buildNumber: build,
        logger: logger,
      );

  Future<Note> failedThought(String text, {String reason = synthesisFailureReply}) async {
    final note = Note(rawText: text, correctedText: text, failureReason: reason)..synthesisAttempts = 1;
    await repo.saveNote(note);
    return note;
  }

  Future<bool> isFailed(Note n) async => isSynthesisFailed((await repo.getNoteById(n.id))!);

  setUp(() {
    repo = NotesRepository();
    store = _MemoryStore();
    logger = _RecordingLogger();
    chosen = SynthesisModelProfile.qwen3_4b;
  });

  group('the build', () {
    test('the very first start only stores the build number and clears nothing', () async {
      final a = await failedThought('a');

      await reset().start();

      expect(store.stored, 'build-2');
      expect(await isFailed(a), isTrue);
    });

    test('the very first start gives the waiting thoughts an earlier build gave up on a fresh count of attempts',
        () async {
      // Google Play's build 3 counted attempts and never marked a thought failed.
      final stuck = Note(rawText: 'stuck', correctedText: 'stuck')..synthesisAttempts = 3;
      final tried = Note(rawText: 'tried', correctedText: 'tried')..synthesisAttempts = 1;
      final fresh = Note(rawText: 'fresh', correctedText: 'fresh');
      final written = Note(rawText: 'done', correctedText: 'done', state: ThoughtState.synthesized)..synthesisAttempts = 2;
      for (final n in [stuck, tried, fresh, written]) {
        await repo.saveNote(n);
      }
      final failed = await failedThought('failed');

      await reset().start();

      expect((await repo.getNoteById(stuck.id))!.synthesisAttempts, 0);
      expect((await repo.getNoteById(tried.id))!.synthesisAttempts, 0);
      expect((await repo.getNoteById(fresh.id))!.synthesisAttempts, 0);
      // Not a waiting thought: left as it is.
      expect((await repo.getNoteById(written.id))!.synthesisAttempts, 2);
      expect(await isFailed(failed), isTrue);
      expect((await repo.getNoteById(failed.id))!.synthesisAttempts, 1);
      expect(logger.infos.single, contains('2 waiting thought(s) of an earlier build get a new try'));
      expect(store.stored, 'build-2');

      // Only the first start: later ones leave the counts alone.
      final later = Note(rawText: 'later', correctedText: 'later')..synthesisAttempts = 2;
      await repo.saveNote(later);
      await reset().start();
      await reset(build: 'build-3').start();
      expect((await repo.getNoteById(later.id))!.synthesisAttempts, 2);
    });

    test('the same build again clears nothing, however many starts', () async {
      store.stored = 'build-2';
      final a = await failedThought('a');

      await reset().start();
      await reset().start();

      expect(await isFailed(a), isTrue);
      expect(store.saves, 0);
    });

    test('another build clears every failed thought of both codes once, and stores the new build', () async {
      store.stored = 'build-1';
      final a = await failedThought('a');
      final b = await failedThought('b', reason: synthesisFailureStopped);
      final waiting = Note(rawText: 'w', correctedText: 'w')..synthesisAttempts = 2;
      await repo.saveNote(waiting);

      await reset().start();

      expect(store.stored, 'build-2');
      for (final n in [a, b]) {
        final r = (await repo.getNoteById(n.id))!;
        expect(r.failureReason, isNull);
        expect(r.synthesisAttempts, 0);
        expect(isWaitingForSynthesis(r), isTrue);
      }
      expect((await repo.getNoteById(waiting.id))!.synthesisAttempts, 2, reason: 'a waiting thought keeps its count');
      expect(logger.infos.single, contains('2 failed thought(s) wait again'));

      // The thought fails again with the new build: the next start of the same build leaves it.
      a.failureReason = synthesisFailureReply;
      await repo.saveNote(a);
      await reset().start();
      expect(await isFailed(a), isTrue);
    });

    test('a build without a number is "unnumbered" for the one stored', () async {
      store.stored = 'build-1';
      final a = await failedThought('a');

      await reset(build: null).start();
      expect(store.stored, 'unnumbered');
      expect(await isFailed(a), isFalse);

      a.failureReason = synthesisFailureReply;
      await repo.saveNote(a);
      await reset(build: null).start();
      expect(await isFailed(a), isTrue, reason: 'the same unnumbered build clears nothing');
    });

    test('a store that cannot save does not throw and leaves the clearing to the next start', () async {
      store
        ..stored = 'build-1'
        ..failSave = true;
      await failedThought('a');

      await reset().start();

      expect(logger.warnings.single, contains('Could not check the failed thoughts against the build'));
      store.failSave = false;
      await reset().start();
      expect(store.stored, 'build-2');
    });
  });

  group('the language model', () {
    SynthesisModelProfile other() => SynthesisModelProfile.qwen3_1_7b;

    test('another model than the one in use clears the failures', () async {
      store.stored = 'build-2';
      final a = await failedThought('a');
      final r = reset();
      await r.start();

      await r.onModelChanged(other());

      expect(await isFailed(a), isFalse);
      expect(logger.infos.single, contains('1 failed thought(s) wait again'));
    });

    test('the same model again does not, also after a time with no model', () async {
      store.stored = 'build-2';
      final r = reset();
      await r.start();
      final a = await failedThought('a');

      await r.onModelChanged(chosen);
      expect(await isFailed(a), isTrue);

      await r.onModelChanged(null);
      await r.onModelChanged(chosen);
      expect(await isFailed(a), isTrue, reason: 'the model came back; it is not another one');

      await r.onModelChanged(other());
      expect(await isFailed(a), isFalse);

      a.failureReason = synthesisFailureReply;
      await repo.saveNote(a);
      await r.onModelChanged(other());
      expect(await isFailed(a), isTrue, reason: 'the second model is now the one in use');
      await r.onModelChanged(chosen);
      expect(await isFailed(a), isFalse);
    });

    test('the first model seen after start-up, when none was ready at the start, only becomes the one in use', () async {
      store.stored = 'build-2';
      chosen = null;
      final a = await failedThought('a');
      final r = reset();
      await r.start();

      await r.onModelChanged(SynthesisModelProfile.qwen3_4b);
      expect(await isFailed(a), isTrue, reason: 'the model of the last session was loaded; nothing changed');

      await r.onModelChanged(other());
      expect(await isFailed(a), isFalse);
    });

    test('no model at all clears nothing', () async {
      store.stored = 'build-2';
      final a = await failedThought('a');
      final r = reset();
      await r.start();

      await r.onModelChanged(null);

      expect(await isFailed(a), isTrue);
    });
  });

  group('synthesisFailureResetProvider', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(overrides: [
        notesRepositoryProvider.overrideWithValue(repo),
        synthesisFailureResetStoreProvider.overrideWithValue(store),
        appLoggerProvider.overrideWithValue(logger),
        activeSynthesisProfileProvider.overrideWith((ref) => ref.watch(_chosenModelProvider)),
      ]);
      addTearDown(container.dispose);
    });

    // What the app reads as its build number (the one of the test build, 'unnumbered' without one).
    final thisBuild = appBuildNumber ?? 'unnumbered';

    test('listens to the chosen model: another model clears the failures, the same one does not', () async {
      store.stored = thisBuild;
      container.read(_chosenModelProvider.notifier).choose(SynthesisModelProfile.qwen3_4b);
      final a = await failedThought('a');
      await container.read(synthesisFailureResetProvider).start();
      expect(await isFailed(a), isTrue);

      container.read(_chosenModelProvider.notifier).choose(null);
      container.read(_chosenModelProvider.notifier).choose(SynthesisModelProfile.qwen3_4b);
      await Future<void>.delayed(Duration.zero);
      expect(await isFailed(a), isTrue);

      container.read(_chosenModelProvider.notifier).choose(SynthesisModelProfile.qwen3_1_7b);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(await isFailed(a), isFalse);
    });

    test('start clears the failures of an older build and stores the build number of the app', () async {
      store.stored = 'build-1';
      final a = await failedThought('a');

      await container.read(synthesisFailureResetProvider).start();

      expect(await isFailed(a), isFalse);
      expect(store.stored, thisBuild);
    });
  });
}
