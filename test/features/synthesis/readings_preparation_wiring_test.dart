import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/ai_processing/cpu_wake_lock.dart';
import 'package:eudaemonia/features/ai_processing/llm_service.dart';
import 'package:eudaemonia/features/ai_processing/model_lifecycle_manager.dart';
import 'package:eudaemonia/features/ai_processing/model_residency_arbiter.dart';
import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/models/application/model_settings.dart';
import 'package:eudaemonia/features/models/data/model_files_channel.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_settings.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_trigger_controller.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_session_store.dart';
import 'package:eudaemonia/features/synthesis/presentation/manual_synthesis.dart' show synthesisBusyProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../models/model_test_doubles.dart';
import 'synthesis_runner_test.dart'
    show FakeCpuWakeLock, FakeEngine, FakeSTTService, MemoryFolderStore, RecordingLogger, defaultReply;

/// A runner that is never asked for anything: the trigger spy below needs one to be built.
class _NoRunner implements SynthesisRunner {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

/// The trigger of the app, counting what the runner of the app tells it about a reading that has ended.
class _TriggerSpy extends SynthesisTriggerController {
  int preparationEnds = 0;

  _TriggerSpy()
      : super(
          runner: _NoRunner(),
          eligibleCount: () async => 0,
          settings: () => const SynthesisSettings(noteThreshold: 3, inactivityMinutes: 15),
        );

  @override
  void onPreparationEnded() => preparationEnds++;
}

/// Round 8, answer r8-07 of the user (2026-12-12): the runner of the app reads the instruction texts when
/// the model library says a writing model has just become usable, and only then.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeModelFilesChannel channel;
  late InMemoryModelSettingsStore settingsStore;
  late List<String> log;
  late FakeEngine engine;
  late RecordingLogger logger;
  late ProviderContainer container;
  late List<SynthesisStep?> steps;
  late List<bool> running;
  late List<bool> busy;
  late _TriggerSpy trigger;

  const big = ModelCatalogue.qwen3_4b;
  const speech = ModelCatalogue.parakeetV2;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump();
    }
  }

  /// The app's own providers, the phone's parts replaced: the files of the models, the language model
  /// (an in-memory engine with a cache folder for the kept readings), the speech model and the stores.
  Future<void> start(WidgetTester tester, {bool readings = true}) async {
    log = [];
    engine = FakeEngine(log, defaultReply);
    logger = RecordingLogger();
    steps = [];
    running = [];
    busy = [];
    trigger = _TriggerSpy();
    final llm = LLMService(
      config: LLMConfig(promptReadingsDirectory: readings ? '/cache/prompt_readings' : null),
      engineFactory: () => engine,
      stopTimeout: const Duration(seconds: 2),
    );
    final arbiter = ModelResidencyArbiter();
    container = ProviderContainer(overrides: [
      modelFilesChannelProvider.overrideWithValue(channel),
      modelSettingsStoreProvider.overrideWithValue(settingsStore),
      notesRepositoryProvider.overrideWithValue(NotesRepository()),
      synthesisSessionStoreProvider.overrideWithValue(SynthesisSessionStore()),
      folderStoreProvider.overrideWithValue(MemoryFolderStore()),
      llmServiceProvider.overrideWithValue(llm),
      modelResidencyArbiterProvider.overrideWithValue(arbiter),
      modelLifecycleManagerProvider.overrideWithValue(
        ModelLifecycleManager(FakeSTTService(log), modelsDirResolver: () async => '/models', arbiter: arbiter),
      ),
      synthesisWakeLockProvider.overrideWithValue(FakeCpuWakeLock(log)),
      appLoggerProvider.overrideWithValue(logger),
      synthesisTriggerControllerProvider.overrideWithValue(trigger),
    ]);
    addTearDown(container.dispose);
    container.listen(synthesisProgressProvider, (_, p) => steps.add(p?.step));
    container.listen(synthesisRunningProvider, (_, r) {
      running.add(r);
      // What the chip, the status sheet and the Synthesize Now buttons are drawn from, as the model is taken.
      if (r) busy.add(container.read(synthesisBusyProvider));
    });
    container.read(modelSettingsProvider);
    container.read(modelLibraryControllerProvider);
    // The app builds the runner at launch (the trigger holds it).
    container.read(synthesisRunnerProvider);
    await settle(tester);
  }

  setUp(() {
    channel = FakeModelFilesChannel();
    settingsStore = InMemoryModelSettingsStore();
  });

  testWidgets('the runner of the app is what the library tells, and the callback goes with the container', (tester) async {
    await start(tester);
    final models = container.read(modelLibraryControllerProvider.notifier);
    expect(models.onWritingModelReady, isNotNull);

    container.dispose();

    expect(models.onWritingModelReady, isNull);
  });

  // The folder the models are loaded from is the phone's (`getExternalStorageDirectory`), which a test cannot
  // answer: the preparation starts, holds the model slot and ends at the load. What it does after the load is
  // in readings_preparation_test.dart; here it is shown that the app's runner is told, and when.
  testWidgets('a writing model downloaded starts one preparation, which holds the model like a run', (tester) async {
    await start(tester);
    expect(running, isEmpty);

    channel.setModel(big, ModelFileState.running);
    channel.emitChanged();
    await settle(tester);
    expect(running, isEmpty);
    channel.setModel(big, ModelFileState.ready);
    channel.emitChanged();
    await settle(tester);

    expect(running, [true, false]);
    expect(busy, [true], reason: 'the chip and the Synthesize Now buttons see it as a run in progress');
    expect(container.read(synthesisBusyProvider), isFalse, reason: 'and see it end');
    expect(steps.first, SynthesisStep.readingInstructions);
    expect(steps.last, isNull);
    expect(steps.whereType<SynthesisStep>().toSet(), {SynthesisStep.readingInstructions});
    expect(logger.infos.where((l) => l.startsWith('[Synthesis] Reading the instructions started: model qwen3-4b.gguf')),
        hasLength(1));
    // A preparation is no run: the run-end provider (the trigger and the messages) heard nothing; the trigger
    // is told, once, that a reading has ended, which makes it look again.
    expect(container.read(synthesisRunEndProvider).count, 0);
    expect(trigger.preparationEnds, 1);
    expect(log.last, 'wake-release');
  });

  testWidgets('choosing a ready writing model reads them too', (tester) async {
    channel.setModel(big, ModelFileState.ready);
    channel.setModel(ModelCatalogue.qwen3_1_7b, ModelFileState.ready);
    await start(tester);
    expect(running, isEmpty, reason: 'two models are there and none is chosen; nothing is new at start-up');

    expect(container.read(modelLibraryControllerProvider.notifier).select(big.id), isTrue);
    await settle(tester);

    expect(running, [true, false]);
    expect(steps.first, SynthesisStep.readingInstructions);
    expect(trigger.preparationEnds, 1);
  });

  testWidgets('a writing model that is already there reads nothing at start-up', (tester) async {
    channel.setModel(big, ModelFileState.ready);
    await start(tester);
    await container.read(modelLibraryControllerProvider.notifier).refresh();
    await settle(tester);

    expect(running, isEmpty);
    expect(log, isEmpty);
  });

  testWidgets('a speech model downloaded reads nothing', (tester) async {
    await start(tester);

    channel.setModel(speech, ModelFileState.ready);
    channel.emitChanged();
    await settle(tester);

    expect(running, isEmpty);
    expect(log.where((e) => e.startsWith('llm-load')), isEmpty);
    expect(trigger.preparationEnds, 0);
  });

  testWidgets('with no cache folder for the kept readings the model is not loaded at all', (tester) async {
    await start(tester, readings: false);

    channel.setModel(big, ModelFileState.ready);
    channel.emitChanged();
    await settle(tester);

    expect(running, isEmpty);
    expect(log.where((e) => e.startsWith('llm-load')), isEmpty);
    expect(container.read(activeSynthesisProfileProvider), isNotNull);
    expect(trigger.preparationEnds, 0, reason: 'nothing was taken, so nothing ended');
  });
}
