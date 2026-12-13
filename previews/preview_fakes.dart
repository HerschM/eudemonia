import 'dart:async';

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/core/platform/external_link_opener.dart';
import 'package:eudaemonia/core/platform/mail_composer.dart';
import 'package:eudaemonia/core/platform/synthesis_wake_scheduler.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_item.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/ai_processing/model_lifecycle_manager.dart';
import 'package:eudaemonia/features/ai_processing/stt_service.dart';
import 'package:eudaemonia/features/capture/capture_inbox_ingestor.dart';
import 'package:eudaemonia/features/capture/native_capture_channel.dart';
import 'package:eudaemonia/features/models/application/model_library_controller.dart' show activeSynthesisProfileProvider;
import 'package:eudaemonia/features/models/data/model_files_channel.dart';
import 'package:eudaemonia/features/models/domain/model_availability.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/settings/background_permission_service.dart';
import 'package:eudaemonia/features/settings/system_telemetry_service.dart';
import 'package:eudaemonia/features/synthesis/application/session_actions.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/checklist_arrange.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';

/// The services behind the production screens, replaced in the preview by in-memory stand-ins.
/// None of them touches the microphone, a model, a database, a native channel or the network:
/// the production screens, providers and notifiers run on them unchanged. A stand-in of a service
/// with a lifecycle throws when used before it is set up, like the real one.

/// Scripted runtime permissions.
class PreviewPermissionGateway implements RuntimePermissionGateway {
  final Map<Permission, PermissionStatus> _statuses;

  PreviewPermissionGateway({
    PermissionStatus microphone = PermissionStatus.granted,
    PermissionStatus notification = PermissionStatus.granted,
  }) : _statuses = {Permission.microphone: microphone, Permission.notification: notification};

  @override
  Future<PermissionStatus> status(Permission permission) async => _statuses[permission] ?? PermissionStatus.granted;

  @override
  Future<PermissionStatus> request(Permission permission) async =>
      _statuses[permission] = PermissionStatus.granted;

  @override
  Future<bool> openSettings() async => true;
}

/// Capture readiness without the native service: the permissions come from the gateway, the
/// background switch is kept in memory.
class PreviewBackgroundPermissionService extends BackgroundPermissionService {
  bool _keepCaptureReady = true;

  PreviewBackgroundPermissionService(RuntimePermissionGateway gateway) : super(permissions: gateway);

  @override
  Future<BackgroundPermissionStatus> checkStatus() async => BackgroundPermissionStatus(
        isMicrophoneGranted: (await permissions.status(Permission.microphone)).isGranted,
        areNotificationsEnabled: (await permissions.status(Permission.notification)).isGranted,
        isForegroundServiceRunning: _keepCaptureReady,
        keepCaptureReady: _keepCaptureReady,
      );

  @override
  Future<void> ensureCaptureService() async {}

  @override
  Future<void> setKeepCaptureReady(bool on) async => _keepCaptureReady = on;

  @override
  Future<bool> openCaptureNotificationSettings() async => false;
}

/// The native recorder. Start and stop only change a flag; a stop reports the saved recording, as
/// native does. Like the real channel it works once the capture controller has set its listeners.
class PreviewNativeCaptureChannel implements NativeCaptureChannel {
  NativeStateListener? _onStateChanged;
  NativeCaptureSavedListener? _onCaptureSaved;
  NativeCaptureState _state = NativeCaptureState.idle;

  /// How many thoughts had waited for the app when it started (`waitedWithoutApp`): above 0 shows the hint
  /// about the app having been closed. None in every entry but the one of the hints.
  final int waited;

  PreviewNativeCaptureChannel({this.waited = 0});

  void _requireListeners() {
    if (_onStateChanged == null) throw StateError('NativeCaptureChannel used before listeners were set');
  }

  @override
  void setListeners({
    required NativeStateListener onStateChanged,
    required NativeCaptureSavedListener onCaptureSaved,
  }) {
    _onStateChanged = onStateChanged;
    _onCaptureSaved = onCaptureSaved;
  }

  @override
  void clearListeners() {
    _onStateChanged = null;
    _onCaptureSaved = null;
  }

  @override
  void setWrittenNoteListener(NativeWrittenNoteListener? onWrittenNoteSaved) {}

  @override
  Future<NativeCaptureState> getState() async {
    _requireListeners();
    return _state;
  }

  @override
  Future<NativeCaptureState> start() async {
    _requireListeners();
    return _state = NativeCaptureState(isRecording: true, startedAtMs: DateTime.now().millisecondsSinceEpoch);
  }

  @override
  Future<NativeCaptureState> stop() async {
    _requireListeners();
    final startedAtMs = _state.startedAtMs ?? DateTime.now().millisecondsSinceEpoch;
    _state = NativeCaptureState.idle;
    scheduleMicrotask(
      () => _onCaptureSaved?.call(PendingCapture(path: '/preview/inbox/rec_$startedAtMs.wav', startedAtMs: startedAtMs)),
    );
    return _state;
  }

  @override
  Future<List<PendingCapture>> listPendingCaptures() async {
    _requireListeners();
    return const [];
  }

  @override
  Future<bool> requestPinWidget(CaptureWidgetKind kind) async => true;

  // No notification here: nothing to tell.
  @override
  Future<void> setWaitingForAppCount(int count) async {}

  @override
  Future<int> waitedWithoutApp() async => waited;

  @override
  Future<TileAddResult> requestAddTile() async => TileAddResult.added;
}

/// Writes the queue and its two counters in one go, as the queue service does.
void publishQueue(
  List<AudioQueueItem> items, {
  required QueueItemsNotifier queue,
  required PendingQueueCountNotifier pending,
  required FailedQueueCountNotifier failed,
}) {
  queue.setItems(items);
  pending.setCount(items.where((i) => i.status == AudioQueueStatus.pending || i.status == AudioQueueStatus.transcribing).length);
  failed.setCount(items.where((i) => i.status == AudioQueueStatus.failed).length);
}

/// The next daily number (`#07`) of [day]: one counter for the stored thoughts and the recordings
/// still in the queue, as in the app.
Future<int> nextDailyNumber(Ref ref, DateTime day) async {
  bool sameDay(DateTime? at) => at != null && at.year == day.year && at.month == day.month && at.day == day.day;
  final numbers = [
    for (final n in await ref.read(notesRepositoryProvider).getAllNotes())
      if (sameDay(n.createdAt)) n.dailySequenceNumber ?? 0,
    for (final i in ref.read(queueItemsProvider))
      if (sameDay(i.recordedAt)) i.sequenceNumber ?? 0,
  ];
  return (numbers.isEmpty ? 0 : numbers.reduce((a, b) => a > b ? a : b)) + 1;
}

/// The time of a thought made in the preview. The mock thoughts are dated at fixed hours of today, so
/// some of them may lie after the real clock; a new thought is always dated after the newest one,
/// so it is the first in the list, as a thought made now is in the app.
class PreviewClock {
  DateTime _last;

  /// [newest] is the date of the newest mock thought, if there are any.
  PreviewClock({DateTime? newest}) : _last = newest ?? DateTime.fromMillisecondsSinceEpoch(0);

  DateTime now() {
    final real = DateTime.now();
    return _last = real.isAfter(_last) ? real : _last.add(const Duration(minutes: 1));
  }
}

/// The speech model's place in the queue: a recording is shown as being transcribed and a few
/// seconds later is a stored thought with a made-up text.
class PreviewTranscriber {
  static const Duration transcriptionTime = Duration(seconds: 4);
  static const List<String> _spoken = [
    'Remind me to water the plants before the weekend.',
    'The invoice for March still needs a purchase order number.',
    'Try the new route home tomorrow, the main road is too loud.',
  ];

  final Ref _ref;
  final List<Timer> _timers = [];
  int _transcribed = 0;

  PreviewTranscriber(this._ref) {
    _ref.onDispose(() {
      for (final timer in _timers) {
        timer.cancel();
      }
    });
  }

  void _publish(List<AudioQueueItem> items) => publishQueue(
        items,
        queue: _ref.read(queueItemsProvider.notifier),
        pending: _ref.read(pendingQueueCountProvider.notifier),
        failed: _ref.read(failedQueueCountProvider.notifier),
      );

  /// Queues a new recording, or puts [item] (a failed one) back to be transcribed.
  void start(AudioQueueItem item) {
    item
      ..status = AudioQueueStatus.transcribing
      ..errorMessage = null;
    final items = _ref.read(queueItemsProvider);
    _publish([...items.where((i) => i.id != item.id), item]);
    _timers.add(Timer(transcriptionTime, () => unawaited(_finish(item))));
  }

  Future<void> _finish(AudioQueueItem item) async {
    if (!_ref.mounted || !_ref.read(queueItemsProvider).any((i) => i.id == item.id)) return;
    final text = _spoken[_transcribed++ % _spoken.length];
    await _ref.read(notesRepositoryProvider).saveNote(Note(
          originalAudioPath: item.audioFilePath,
          rawText: text,
          correctedText: text,
          createdAt: item.recordedAt,
          dailySequenceNumber: item.sequenceNumber,
        ));
    if (_ref.mounted) remove(item.audioFilePath);
  }

  void remove(String audioFilePath) => _publish([
        for (final i in _ref.read(queueItemsProvider))
          if (i.audioFilePath != audioFilePath) i,
      ]);
}

/// What a finished recording becomes: an item of the queue, transcribed by [PreviewTranscriber].
class PreviewCaptureInboxIngestor implements CaptureInboxIngestor {
  final Ref _ref;
  final PreviewClock _clock;
  final PreviewTranscriber _transcriber;

  PreviewCaptureInboxIngestor(this._ref, this._clock) : _transcriber = PreviewTranscriber(_ref);

  @override
  Future<AudioQueueItem?> ingest(String path, int startedAtMs) async {
    final recordedAt = _clock.now();
    final item = AudioQueueItem(
      id: '$startedAtMs',
      audioFilePath: path,
      recordedAt: recordedAt,
      sequenceNumber: await nextDailyNumber(_ref, recordedAt),
    );
    _transcriber.start(item);
    return item;
  }

  @override
  Future<void> ingestPending() async {}
}

/// The queue's two actions on a thought of Capture: Retry on a failed recording and removing one.
class PreviewAudioQueueService extends AudioQueueService {
  final Ref _ref;
  final PreviewTranscriber _transcriber;

  PreviewAudioQueueService(this._ref)
      : _transcriber = PreviewTranscriber(_ref),
        super(STTService(), _ref.read(notesRepositoryProvider), PreviewModelLifecycleManager(), autoLoad: false);

  @override
  Future<void> retryFailed() async {
    for (final item in _ref.read(queueItemsProvider).where((i) => i.status == AudioQueueStatus.failed).toList()) {
      _transcriber.start(item);
    }
  }

  @override
  Future<void> removeItemByAudioPath(String audioFilePath) async => _transcriber.remove(audioFilePath);
}

/// The speech model's lifecycle manager with nothing to load.
class PreviewModelLifecycleManager extends ModelLifecycleManager {
  PreviewModelLifecycleManager() : super(STTService());

  @override
  void warmupOnRecordingStart() {}

  @override
  Future<bool> evictModels({String reason = 'manual eviction'}) async => true;
}

/// A synthesis run without the writing model: it is busy for a moment, then writes a note from the
/// waiting thoughts and ends the rewrites of flagged notes, leaving their text as it is. The note
/// is in the form the shipped profiles write (the checklist form): a title and a plain point for
/// each thought, which the production arrangement then sets out as the points and the things to do
/// as boxes under `**To do**`.
///
/// It tells the app where it is as the real run does (`synthesisProgressProvider`, Round 8, decision
/// 12): getting the model ready, sorting the waiting thoughts, writing their note, rewriting each
/// flagged note; [runTime] is shared equally between those steps and the progress is cleared at the end.
class PreviewSynthesisRunner implements SynthesisRunner {
  static const Duration runTime = Duration(milliseconds: 2500);

  final Ref _ref;
  bool _running = false;

  PreviewSynthesisRunner(this._ref);

  @override
  bool get isRunning => _running;

  @override
  int get maxAutomaticAttempts => maxAutomaticSynthesisAttempts;

  /// Waits [time]. A timer, not a delayed future, so that leaving the preview ends the run.
  Future<void> _pause(Duration time) {
    final done = Completer<void>();
    final timer = Timer(time, done.complete);
    _ref.onDispose(timer.cancel);
    return done.future;
  }

  static int _wordsOf(Iterable<String> texts) => texts.fold(0, (sum, t) => sum + RegExp(r'\S+').allMatches(t).length);

  @override
  Future<SynthesisRunResult> run({required bool manual}) async {
    if (_running) return SynthesisRunResult.busy;
    final notes = _ref.read(notesRepositoryProvider);
    final sessions = _ref.read(synthesisRepositoryProvider.notifier);
    // As the real run: a thought Synthesis could not write waits for a retry, it is not taken again.
    final waiting = [for (final n in await notes.getAllNotes()) if (isWaitingForSynthesis(n)) n];
    final flagged = [for (final c in _ref.read(synthesisRepositoryProvider)) if (c.isReprocessing) c];
    if (waiting.isEmpty && flagged.isEmpty) return SynthesisRunResult.nothingToDo;

    _running = true;
    _ref.read(synthesisRunningProvider.notifier).setRunning(true);
    try {
      final origins = [for (final n in waiting) SynthesisOriginNote.fromNote(n)];
      final spoken = [for (final o in origins) o.cleanedText];
      final startedAt = DateTime.now();
      final modelFile = _ref.read(activeSynthesisProfileProvider)?.modelFileName ?? SynthesisModelProfile.qwen3_4b.modelFileName;
      final words = _wordsOf([...spoken, for (final c in flagged) for (final o in c.originNotes) o.cleanedText]);
      SynthesisProgress at(SynthesisStep step, {int thoughts = 0, int index = 0, int total = 0}) => SynthesisProgress(
            step: step,
            words: words,
            modelFile: modelFile,
            startedAt: startedAt,
            thoughts: thoughts,
            index: index,
            total: total,
          );
      final steps = [
        at(SynthesisStep.preparing),
        if (waiting.isNotEmpty) at(SynthesisStep.sorting, thoughts: waiting.length),
        if (waiting.isNotEmpty) at(SynthesisStep.writing, index: 1, total: 1),
        for (var i = 0; i < flagged.length; i++) at(SynthesisStep.rewriting, index: i + 1, total: flagged.length),
      ];
      for (final step in steps) {
        _ref.read(synthesisProgressProvider.notifier).set(step);
        await _pause(runTime ~/ steps.length);
        if (!_ref.mounted) return SynthesisRunResult.preempted;
      }
      for (final c in flagged) {
        sessions.clearReprocessing(c.clusterId);
        _ref.read(sessionActionsProvider).rewriteFinished(c.clusterId, c.appliedStyleId, null);
      }
      if (waiting.isNotEmpty) {
        sessions.createSession(
          folder: 'Uncategorized',
          note: arrangeChecklistNote('**New note**\n\n${[for (final t in spoken) '- $t'].join('\n')}', spoken),
          origins: origins,
        );
        for (final n in waiting) {
          n.state = ThoughtState.synthesized;
          await notes.saveNote(n);
        }
      }
      return SynthesisRunResult.completed;
    } finally {
      _running = false;
      if (_ref.mounted) {
        _ref.read(synthesisProgressProvider.notifier).set(null);
        _ref.read(synthesisRunningProvider.notifier).setRunning(false);
      }
    }
  }

  @override
  Future<void> stopRewrite(String clusterId) async {}

  /// The preview reads no instruction texts: the models start no reading (the production runner is not
  /// here to be told), and the entry that shows what the model setup screen says meanwhile holds one.
  @override
  Future<SynthesisRunResult> prepareReadings() async => SynthesisRunResult.nothingToDo;
}

/// The model files on a phone. A download moves on each time the library polls the files after the
/// first reading (it polls once a second while a transfer is busy), by a fiftieth of the file, so a
/// download can be watched, cancelled and deleted.
class PreviewModelFilesChannel implements ModelFilesChannel {
  static const int _steps = 50;

  final int? _totalRamMb;
  final Map<String, ModelFileStatus> _files = {};

  /// Files whose current state was already read once: only a second reading moves them on.
  final Set<String> _seen = {};

  /// [availability] is where each model stands when the preview opens.
  PreviewModelFilesChannel({this._totalRamMb, Map<String, ModelAvailability> availability = const {}}) {
    for (final entry in availability.entries) {
      final spec = ModelCatalogue.byId(entry.key);
      if (spec == null) continue;
      final a = entry.value;
      for (final file in spec.files) {
        switch (a.kind) {
          case ModelAvailabilityKind.ready:
            _files[file.relativePath] = ModelFileStatus(
              relativePath: file.relativePath,
              state: ModelFileState.ready,
              downloadedBytes: file.sizeBytes,
              totalBytes: file.sizeBytes,
            );
          case ModelAvailabilityKind.downloading:
            _files[file.relativePath] = ModelFileStatus(
              relativePath: file.relativePath,
              state: ModelFileState.running,
              downloadedBytes: (file.sizeBytes * a.fraction).round(),
              totalBytes: file.sizeBytes,
            );
          default:
            break;
        }
      }
    }
  }

  @override
  void setChangedListener(VoidCallback onChanged) {}

  @override
  void clearChangedListener() {}

  @override
  Future<DeviceInfo> getDeviceInfo() async => DeviceInfo(totalRamMb: _totalRamMb, freeStorageBytes: 48 * 1024 * 1024 * 1024);

  @override
  Future<List<ModelFileStatus>> status(List<ModelFileQuery> files) async {
    for (final entry in _files.entries.toList()) {
      final s = entry.value;
      if (s.state != ModelFileState.running || _seen.add(entry.key)) continue;
      final downloaded = s.downloadedBytes + (s.totalBytes ~/ _steps);
      _files[entry.key] = downloaded >= s.totalBytes
          ? ModelFileStatus(
              relativePath: s.relativePath,
              state: ModelFileState.ready,
              downloadedBytes: s.totalBytes,
              totalBytes: s.totalBytes,
            )
          : ModelFileStatus(
              relativePath: s.relativePath,
              state: ModelFileState.running,
              downloadedBytes: downloaded,
              totalBytes: s.totalBytes,
            );
    }
    return [for (final f in files) _files[f.relativePath] ?? ModelFileStatus.absent(f.relativePath)];
  }

  @override
  Future<bool> download({
    required String relativePath,
    required List<String> urls,
    required String sha256,
    required int sizeBytes,
    required String title,
    required bool wifiOnly,
  }) async {
    _seen.remove(relativePath);
    _files[relativePath] = ModelFileStatus(
      relativePath: relativePath,
      state: ModelFileState.running,
      totalBytes: sizeBytes,
    );
    return true;
  }

  @override
  Future<void> cancel(String relativePath) async => _forget(relativePath);

  @override
  Future<void> delete(String relativePath) async => _forget(relativePath);

  void _forget(String relativePath) {
    _seen.remove(relativePath);
    _files.remove(relativePath);
  }
}

/// Readings of a phone that is cool and has memory to spare.
class PreviewSystemTelemetryService implements SystemTelemetryService {
  const PreviewSystemTelemetryService();

  @override
  Future<SystemTelemetry?> read() async => const SystemTelemetry(
        thermalStatus: 0,
        thermalHeadroom: 0.16,
        appMemoryBytes: 412 * 1024 * 1024,
        deviceAvailableBytes: 3300 * 1024 * 1024,
        deviceTotalBytes: 7600 * 1024 * 1024,
      );
}

/// Opens no browser: the privacy policy link just reports that it was opened.
class PreviewExternalLinkOpener implements ExternalLinkOpener {
  const PreviewExternalLinkOpener();

  @override
  Future<bool> open(Uri address) async => true;
}

/// Opens no mail app: the Send feedback row and the card that asks for feedback just report that a draft was
/// handed over.
class PreviewMailComposer implements MailComposer {
  const PreviewMailComposer();

  @override
  Future<bool> compose({required String to, required String subject, String body = ''}) async => true;
}

/// A logger that keeps nothing, so a preview writes no log file.
class PreviewLogger extends AppLogger {
  @override
  Future<void> info(String message) async {}

  @override
  Future<void> warning(String message) async {}

  @override
  Future<void> error(String message, {dynamic error, StackTrace? stackTrace}) async {}

  @override
  Future<void> trigger(String message) async {}

  @override
  Future<String> getLogDump() async => 'No logs are kept in the preview.';

  @override
  Future<List<String>> getRecentLines({int count = 100}) async => const [];

  @override
  Future<void> clearLogs() async {}
}

/// Asks Android for nothing: the sandbox never reaches the real channel, and automatic synthesis
/// is not started there anyway.
class PreviewSynthesisWakeScheduler implements SynthesisWakeScheduler {
  const PreviewSynthesisWakeScheduler();

  @override
  Future<void> schedule(Duration delay) async {}

  @override
  Future<void> cancel() async {}

  @override
  void setListener(void Function()? onWake) {}
}
