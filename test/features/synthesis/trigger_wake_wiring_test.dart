import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/core/platform/synthesis_wake_scheduler.dart';
import 'package:eudaemonia/features/capture/capture_controller.dart';
import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/last_thought_time_store.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_settings.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_trigger_controller.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_session_store.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A runner that never runs: these tests look at what the app wiring asks Android for.
class _IdleRunner implements SynthesisRunner {
  @override
  bool get isRunning => false;

  @override
  Future<SynthesisRunResult> run({required bool manual}) async => throw StateError('no run is expected');

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

class _Capture extends CaptureController {
  @override
  bool build() => false;
}

class _CapturingLogger extends AppLogger {
  final List<String> infos = [];

  @override
  Future<void> info(String message) async => infos.add(message);

  @override
  Future<void> warning(String message) async {}

  @override
  Future<void> error(String message, {dynamic error, StackTrace? stackTrace}) async {}
}

class _MemoryFolderStore implements FolderStore {
  @override
  Future<List<FolderDefinition>?> load() async => null;

  @override
  Future<void> save(List<FolderDefinition> folders) async {}
}

class _MemorySettingsStore implements SynthesisSettingsStore {
  SynthesisSettings? stored;

  @override
  Future<SynthesisSettings?> load() async => stored;

  @override
  Future<void> save(SynthesisSettings settings) async => stored = settings;
}

class _RecordingScheduler implements SynthesisWakeScheduler {
  Duration? pending;
  int cancels = 0;
  void Function()? listener;
  bool listenerCleared = false;

  @override
  Future<void> schedule(Duration delay) async => pending = delay;

  @override
  Future<void> cancel() async {
    cancels++;
    pending = null;
  }

  @override
  void setListener(void Function()? onWake) {
    listener = onWake;
    if (onWake == null) listenerCleared = true;
  }
}

void main() {
  late ProviderContainer container;
  late _RecordingScheduler scheduler;
  late _CapturingLogger logger;
  late InMemoryLastThoughtTimeStore lastThought;
  late NotesRepository notes;

  setUp(() async {
    scheduler = _RecordingScheduler();
    logger = _CapturingLogger();
    notes = NotesRepository();
    await notes.saveNote(Note(correctedText: 'A thought waiting for synthesis.'));
    // Saved five minutes ago: ten minutes of the quiet period (15) are left.
    lastThought = InMemoryLastThoughtTimeStore(DateTime.now().subtract(const Duration(minutes: 5)));
    container = ProviderContainer(overrides: [
      notesRepositoryProvider.overrideWithValue(notes),
      synthesisSessionStoreProvider.overrideWithValue(SynthesisSessionStore()),
      folderStoreProvider.overrideWithValue(_MemoryFolderStore()),
      synthesisSettingsStoreProvider.overrideWithValue(_MemorySettingsStore()),
      appLoggerProvider.overrideWithValue(logger),
      captureControllerProvider.overrideWith(_Capture.new),
      activeSynthesisProfileProvider.overrideWithValue(SynthesisModelProfile.qwen3_4b),
      synthesisRunnerProvider.overrideWith((ref) => _IdleRunner()),
      synthesisWakeSchedulerProvider.overrideWithValue(scheduler),
      lastThoughtTimeStoreProvider.overrideWithValue(lastThought),
    ]);
  });

  tearDown(() => container.dispose());

  /// What `main` does: the controller is only read, and started.
  Future<SynthesisTriggerController> launch() async {
    final controller = container.read(synthesisTriggerControllerProvider);
    await controller.start();
    await pumpEventQueue();
    return controller;
  }

  void expectAbout(Duration? actual, Duration expected) {
    expect(actual, isNotNull);
    expect((actual! - expected).abs(), lessThan(const Duration(seconds: 5)), reason: '$actual is not about $expected');
  }

  test('launch asks Android to wake the app when the quiet period of the stored time ends', () async {
    await launch();

    expectAbout(scheduler.pending, const Duration(minutes: 10));
  });

  test('a change of the quiet period in the settings moves the wake-up', () async {
    await launch();
    expectAbout(scheduler.pending, const Duration(minutes: 10));

    container.read(synthesisSettingsProvider.notifier).setInactivityMinutes(5);
    await pumpEventQueue();

    // Five minutes have passed since the last thought: the new period is over, so the run is due
    // after the settle delay.
    expect(scheduler.pending, SynthesisTriggerController.settleDelay);
  });

  test('Android\'s wake-up reaches the controller', () async {
    await launch();
    logger.infos.clear();

    expect(scheduler.listener, isNotNull);
    scheduler.listener!();
    await pumpEventQueue();

    expect(logger.infos, contains(predicate<String>((m) => m.contains('thought(s) waiting') && m.contains('wake'))));
  });

  test('disposing the app\'s providers removes the listener and cancels the wake-up', () async {
    await launch();
    expect(scheduler.pending, isNotNull);

    container.dispose();

    expect(scheduler.listenerCleared, isTrue);
    expect(scheduler.pending, isNull);
  });
}
