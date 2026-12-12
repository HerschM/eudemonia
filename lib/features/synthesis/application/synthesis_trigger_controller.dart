import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/core/platform/synthesis_wake_scheduler.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/capture/capture_controller.dart';
import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/last_thought_time_store.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_settings.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';

typedef TimerFactory = Timer Function(Duration duration, void Function() callback);

/// Starts automatic synthesis runs (FR11.8): when enough thoughts wait in Capture, when capture
/// has been quiet for the configured window, and whenever a session is flagged for rewrite.
///
/// A flagged session (a moved, deleted or edited thought, a style or folder change, Write again,
/// or a flag left from before a restart; a merge flags nothing) never sits without a run: one
/// starts as soon as no run is going and capture is idle (no recording, nothing waiting to be
/// transcribed), also at app start. A run that ends without rewriting it starts the next one: at once after it completed,
/// when capture clears or after [busyRetryDelay] when it was busy or preempted. A run that failed
/// or found no writing model is not repeated for the same flagged sessions until they change or
/// a writing model is chosen, so a model that cannot load is not loaded again and again.
///
/// Waiting thoughts (Round 8, decision 1): one decision, [_evaluate], is driven by the wall clock and
/// by the stored time of the last saved thought, never by how long a timer has been running. A Dart
/// timer does not advance while the phone sleeps, so every deadline is also handed to Android
/// ([SynthesisWakeScheduler]), whose wake-up ([onWake]) evaluates again; launch and every return
/// to the foreground evaluate too. The quiet period is counted from the last thought, so a restart
/// never gives the waiting thoughts a fresh one.
class SynthesisTriggerController {
  /// Wait after the threshold is reached, restarted by every new thought, so dictating
  /// several thoughts in a row does not start (and then preempt) a run each time.
  static const Duration settleDelay = Duration(seconds: 20);
  static const Duration busyRetryDelay = Duration(seconds: 60);

  final SynthesisRunner _runner;
  final Future<int> Function() _eligibleCount;
  final SynthesisSettings Function() _settings;
  final TimerFactory _createTimer;
  final AppLogger? _logger;
  final List<SynthesisCluster> Function() _sessions;

  /// The runner's own rule: no run starts while this is true.
  final bool Function() _isCaptureActive;

  /// The wall clock; deadlines are compared with it, not with how long a timer has run.
  final DateTime Function() _now;
  final LastThoughtTimeStore _lastThoughtTime;
  final SynthesisWakeScheduler _wake;

  /// Completes when the stored settings are in effect; [start] waits for it (bounded by [_settingsLoadTimeout]).
  final Future<void> Function() _settingsLoaded;
  final Duration _settingsLoadTimeout;

  /// The one Dart timer of the waiting thoughts (quiet period or settle delay) and when it is due.
  Timer? _waitTimer;
  DateTime? _waitDueAt;
  Timer? _retryTimer;
  DateTime? _retryDueAt;
  bool _disposed = false;
  bool _rewriteCheckScheduled = false;

  /// The waiting thoughts after a run that failed or found no writing model: not started again by a
  /// timer or a wake-up, until a new thought, another model, the settings or the app changes.
  bool _waitingBlocked = false;
  bool _captureWasActive = false;

  /// Runs this controller started for waiting thoughts since something last changed (a thought
  /// saved, the app opened or resumed, the settings or the model changed). A completed run may be
  /// followed by one more at once (thoughts that arrived meanwhile, or that it had to leave for the
  /// next run); a second one that still leaves thoughts waiting is not followed by a third, so runs
  /// can never follow each other without end.
  int _startsSinceChange = 0;
  static const int _maxStartsWithoutChange = 2;

  /// Counts [_evaluate] calls; a newer call replaces an older one that is still waiting for its reads.
  int _evaluation = 0;

  /// The last stored time as this process knows it, for a store that cannot be read.
  DateTime? _lastThoughtMemory;

  /// The flagged sessions a failed or model-less run left ([_flagSignature]); not retried as such.
  String? _blockedFlags;

  /// The flagged sessions the last completed run left, so a run that leaves them unchanged is
  /// run only once more.
  String? _flagsAfterCompletedRun;

  SynthesisTriggerController({
    required this._runner,
    required this._eligibleCount,
    required this._settings,
    this._createTimer = Timer.new,
    this._logger,
    this._sessions = _noSessions,
    this._isCaptureActive = _never,
    this._now = DateTime.now,
    LastThoughtTimeStore? lastThoughtTime,
    SynthesisWakeScheduler? wakeScheduler,
    this._settingsLoaded = _loaded,
    this._settingsLoadTimeout = const Duration(seconds: 5),
  })  : _lastThoughtTime = lastThoughtTime ?? InMemoryLastThoughtTimeStore(),
        _wake = wakeScheduler ?? const NoSynthesisWakeScheduler();

  static List<SynthesisCluster> _noSessions() => const [];
  static bool _never() => false;
  static Future<void> _loaded() async {}

  /// App launch. Sessions left flagged for rewrite are rewritten now. Thoughts left from earlier are
  /// judged by the stored time of the last thought (Round 8, decision 1): a quiet period or a count
  /// that is already reached starts the run after [settleDelay], because the user has just opened
  /// the app to use it, otherwise it starts when the period ends. Waits for the stored settings.
  Future<void> start() async {
    if (_disposed) return;
    _waitingBlocked = false;
    _startsSinceChange = 0;
    _scheduleRewriteCheck();
    await _awaitSettings();
    await _evaluate('launch', grace: settleDelay);
  }

  /// The app returned to the foreground: judged like a launch, because the phone may have slept
  /// through the deadline (a Dart timer does not advance in sleep).
  Future<void> onAppResumed() async {
    if (_disposed) return;
    _waitingBlocked = false;
    _startsSinceChange = 0;
    await _awaitSettings();
    await _evaluate('app resumed', grace: settleDelay);
  }

  /// Android's wake-up arrived (asked for with every deadline): judged without any grace, the
  /// deadline was the wake-up's own. A retry that was due while the phone slept starts too.
  Future<void> onWake() async {
    if (_disposed) return;
    final retryWasDue = _retryDueAt != null && !_now().isBefore(_retryDueAt!);
    final started = await _evaluate('wake');
    if (started || _disposed || !retryWasDue || _retryDueAt == null) return;
    _retryTimer?.cancel();
    _retryTimer = null;
    _retryDueAt = null;
    _syncWake(_now());
    unawaited(_fire('retry after busy'));
  }

  /// The number of thoughts or the quiet period changed: the deadline moves with it.
  Future<void> onSettingsChanged() async {
    if (_disposed) return;
    _waitingBlocked = false;
    _startsSinceChange = 0;
    await _evaluate('settings changed', grace: settleDelay);
  }

  /// The sessions changed (a flag may have been set, or the stored ones finished loading).
  void onSessionsChanged() => _scheduleRewriteCheck();

  /// A recording started or stopped, or the transcription queue changed.
  void onCaptureChanged() {
    _scheduleRewriteCheck();
    final active = _isCaptureActive();
    final becameIdle = _captureWasActive && !active;
    _captureWasActive = active;
    // A deadline that passed while capture was busy: the run starts a moment after capture is quiet.
    if (becameIdle) unawaited(_evaluate('capture idle', grace: settleDelay));
  }

  /// Another writing model was chosen: flags a run could not take may be taken now.
  void onModelChanged() {
    _blockedFlags = null;
    _flagsAfterCompletedRun = null;
    _waitingBlocked = false;
    _startsSinceChange = 0;
    _scheduleRewriteCheck();
    unawaited(_evaluate('model changed', grace: settleDelay));
  }

  /// A reading of the app's instruction texts has ended, however it ended (`SynthesisRunner.prepareReadings`,
  /// Round 8, answer r8-07). It holds the model like a run but tells no run end: that feeds the messages and
  /// the rules about runs that failed, which are about Synthesis. So what a run's end would have started waits
  /// for this: the flagged sessions are checked again, and the waiting thoughts are judged again, one whose
  /// deadline passed meanwhile starting after [settleDelay]. Nothing that a failed run or a run in a row blocked
  /// is unblocked, and no start is counted.
  void onPreparationEnded() {
    if (_disposed) return;
    _scheduleRewriteCheck();
    unawaited(_evaluate('reading of the instructions ended', grace: settleDelay));
  }

  /// A run ended, whoever started it.
  void onRunEnded(SynthesisRunResult result) {
    if (_disposed) return;
    _waitingThoughtsAfterRun(result);
    final flags = _flagSignature();
    if (flags == null) {
      _flagsAfterCompletedRun = null;
      return;
    }
    switch (result) {
      case SynthesisRunResult.failed || SynthesisRunResult.noModel:
        _blockedFlags = flags;
      case SynthesisRunResult.busy || SynthesisRunResult.preempted:
        // Capture clearing starts it sooner; never at once, which would spin while capture is busy.
        _armRetry();
      case SynthesisRunResult.completed || SynthesisRunResult.nothingToDo:
        // Flagged again while the run was ending: once more, but not for flags it left as they were.
        if (_flagsAfterCompletedRun == flags) {
          _blockedFlags = flags;
          return;
        }
        _flagsAfterCompletedRun = flags;
        _scheduleRewriteCheck();
    }
  }

  /// What a run that ended means for the waiting thoughts (flagged sessions have their own rules above).
  void _waitingThoughtsAfterRun(SynthesisRunResult result) {
    switch (result) {
      case SynthesisRunResult.failed || SynthesisRunResult.noModel:
        // The model is deterministic: the same thoughts would fail again until something changes.
        _waitingBlocked = true;
        _clearWait();
        _syncWake(_now());
      case SynthesisRunResult.completed || SynthesisRunResult.nothingToDo:
        if (_startsSinceChange >= _maxStartsWithoutChange) {
          // Two runs in a row left thoughts waiting and nothing changed: no third (see the field).
          unawaited(_blockIfStillWaiting());
          return;
        }
        // Thoughts that arrived during the run get their own deadline.
        unawaited(_evaluate('run ended'));
      case SynthesisRunResult.busy || SynthesisRunResult.preempted:
        // A run the trigger started retries itself in [_fire].
        break;
    }
  }

  /// Several changes in a row (a merge sets several sessions) lead to one check, after the code
  /// that made them has run, so an action that starts its own run is not raced.
  void _scheduleRewriteCheck() {
    if (_disposed || _rewriteCheckScheduled) return;
    _rewriteCheckScheduled = true;
    scheduleMicrotask(() {
      _rewriteCheckScheduled = false;
      _rewriteIfFlagged();
    });
  }

  void _rewriteIfFlagged() {
    if (_disposed || _rewriteDue() == null) return;
    // The end of the run in progress checks again.
    if (_runner.isRunning) return;
    if (_isCaptureActive()) {
      // Capture clearing checks again; the retry covers a recording that never reaches the queue.
      _armRetry();
      return;
    }
    _logger?.info('[SynthesisTrigger] Starting synthesis to rewrite flagged session(s).');
    // Not awaited: [onRunEnded] handles how it ends, as for runs started elsewhere.
    unawaited(_runner.run(manual: false));
  }

  /// The flagged sessions, by what decides how they are written; null when none is flagged.
  String? _flagSignature() {
    final flagged = [
      for (final s in _sessions())
        if (s.isReprocessing)
          [s.clusterId, s.appliedStyleId, for (final o in s.originNotes) '${o.id}:${o.cleanedText}'].join('\u0000'),
    ];
    return flagged.isEmpty ? null : flagged.join('\u0001');
  }

  /// [_flagSignature] when a run should still take the flagged sessions.
  String? _rewriteDue() {
    final flags = _flagSignature();
    return flags == null || flags == _blockedFlags ? null : flags;
  }

  void _armRetry() {
    if (_disposed) return;
    final now = _now();
    _retryTimer?.cancel();
    _retryDueAt = now.add(busyRetryDelay);
    _retryTimer = _createTimer(busyRetryDelay, () {
      _retryTimer = null;
      _retryDueAt = null;
      _syncWake(_now());
      unawaited(_fire('retry after busy'));
    });
    _syncWake(now);
  }

  /// A new thought reached Capture: its time is stored, then the deadline is worked out from it.
  Future<void> onThoughtSaved() async {
    if (_disposed) return;
    _waitingBlocked = false;
    _startsSinceChange = 0;
    final at = _now();
    await _storeLastThought(at);
    await _evaluate('thought saved', at: at);
  }

  Future<void> _awaitSettings() async {
    try {
      await _settingsLoaded().timeout(_settingsLoadTimeout);
    } catch (e) {
      _logger?.warning('[SynthesisTrigger] The stored settings were not loaded ($e); using the current ones.');
    }
  }

  /// The single decision for waiting thoughts. Reads the wall clock, the stored time of the last
  /// thought and the settings now; starts the run when its deadline has passed (after [grace] when
  /// it has passed already and [grace] is given: launch, return to the foreground, a settings or
  /// capture change), otherwise arms one Dart timer and one Android wake-up for the deadline.
  /// [at] is the time of the thought just saved, taken as now. True when a run was started.
  Future<bool> _evaluate(String reason, {Duration grace = Duration.zero, DateTime? at}) async {
    if (_disposed) return false;
    final evaluation = ++_evaluation;
    final waiting = await _countOrZero();
    if (_disposed || evaluation != _evaluation) return false;
    if (waiting == 0) {
      _logger?.info('[SynthesisTrigger] No thought waiting ($reason).');
      _clearWait();
      _syncWake(_now());
      return false;
    }
    if (_waitingBlocked) {
      _logger?.info('[SynthesisTrigger] $waiting thought(s) waiting; not started again: the last run failed or '
          'found no writing model ($reason).');
      _clearWait();
      _syncWake(_now());
      return false;
    }
    final now = at ?? _now();
    final last = await _lastThoughtAt(now);
    if (_disposed || evaluation != _evaluation) return false;

    final settings = _settings();
    final reached = waiting >= settings.noteThreshold;
    final wait = reached ? settleDelay : Duration(minutes: settings.inactivityMinutes);
    var due = last.add(wait);
    if (!now.isBefore(due)) {
      if (grace == Duration.zero) {
        _logger?.info('[SynthesisTrigger] $waiting thought(s) waiting; the deadline has passed ($reason).');
        _clearWait();
        _syncWake(now);
        unawaited(_fire(reached ? 'note threshold' : 'quiet window'));
        return true;
      }
      due = now.add(grace);
    }
    final delay = due.difference(now);
    _logger?.info('[SynthesisTrigger] $waiting thought(s) waiting; next check in ${_describe(delay)} '
        '(${reached ? 'note threshold' : 'quiet period'}, $reason).');
    _waitTimer?.cancel();
    _waitDueAt = due;
    _waitTimer = _createTimer(delay, () => unawaited(_evaluate('timer')));
    _syncWake(now);
    return false;
  }

  /// The stored time of the last thought. None stored (thoughts left by an older version) or one in
  /// the future (the clock was set back): counted from [now], which is stored.
  Future<DateTime> _lastThoughtAt(DateTime now) async {
    DateTime? stored;
    try {
      stored = await _lastThoughtTime.read();
    } catch (e) {
      _logger?.warning('[SynthesisTrigger] Could not read the time of the last thought: $e');
    }
    final remembered = _lastThoughtMemory;
    if (remembered != null && (stored == null || remembered.isAfter(stored))) stored = remembered;
    if (stored == null || stored.isAfter(now)) {
      await _storeLastThought(now);
      return now;
    }
    return stored;
  }

  Future<void> _storeLastThought(DateTime time) async {
    _lastThoughtMemory = time;
    try {
      await _lastThoughtTime.write(time);
    } catch (e) {
      _logger?.warning('[SynthesisTrigger] Could not store the time of the last thought: $e');
    }
  }

  void _clearWait() {
    _waitTimer?.cancel();
    _waitTimer = null;
    _waitDueAt = null;
  }

  /// Asks Android for one wake-up at the earliest pending deadline (the waiting thoughts' or the
  /// retry's), or cancels it when none is pending. Android keeps at most one; asking again replaces it.
  void _syncWake(DateTime now) {
    if (_disposed) return;
    final waitDue = _waitDueAt;
    final retryDue = _retryDueAt;
    final due = waitDue == null ? retryDue : (retryDue == null || waitDue.isBefore(retryDue) ? waitDue : retryDue);
    if (due == null) {
      _askAndroid(_wake.cancel());
    } else {
      final delay = due.difference(now);
      _askAndroid(_wake.schedule(delay.isNegative ? Duration.zero : delay));
    }
  }

  void _askAndroid(Future<void> request) {
    unawaited(request.catchError((Object e) {
      _logger?.warning('[SynthesisTrigger] The wake-up request failed: $e');
    }));
  }

  /// The time to the next check as the log shows it.
  static String _describe(Duration d) =>
      d < const Duration(seconds: 90) ? '${d.inSeconds} s' : '${(d.inSeconds / 60).round()} min';

  Future<int> _countOrZero() async {
    try {
      return await _eligibleCount();
    } catch (e) {
      _logger?.warning('[SynthesisTrigger] Could not count waiting thoughts: $e');
      return 0;
    }
  }

  /// Waiting thoughts count only while no failed run holds them back ([_waitingBlocked]).
  Future<int> _waitingCount() async => _waitingBlocked ? 0 : await _countOrZero();

  Future<bool> _hasWork() async => await _waitingCount() > 0 || _rewriteDue() != null;

  /// After [_maxStartsWithoutChange] runs without a change: thoughts still waiting start no further
  /// run until something changes.
  Future<void> _blockIfStillWaiting() async {
    final waiting = await _countOrZero();
    if (_disposed || waiting == 0 || _startsSinceChange < _maxStartsWithoutChange) return;
    _waitingBlocked = true;
    _clearWait();
    _syncWake(_now());
    _logger?.warning('[SynthesisTrigger] $waiting thought(s) still waiting after $_startsSinceChange runs in a row; '
        'not started again until something changes.');
  }

  Future<void> _fire(String reason) async {
    if (_disposed || !await _hasWork() || _disposed) return;
    _startsSinceChange++;
    _logger?.info('[SynthesisTrigger] Starting automatic synthesis ($reason).');
    final result = await _runner.run(manual: false);
    // A run that could not work (capture busy, preempted) is no start in the sense of the guard.
    if ((result == SynthesisRunResult.busy || result == SynthesisRunResult.preempted) && _startsSinceChange > 0) {
      _startsSinceChange--;
    }
    // A preempting recording may never produce a thought, so a preempted run is retried like a busy one.
    if (_disposed || (result != SynthesisRunResult.busy && result != SynthesisRunResult.preempted)) return;
    if (!await _hasWork() || _disposed) return;
    _armRetry();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _waitTimer?.cancel();
    _retryTimer?.cancel();
    _askAndroid(_wake.cancel());
  }
}

final synthesisTriggerControllerProvider = Provider<SynthesisTriggerController>((ref) {
  final wake = ref.watch(synthesisWakeSchedulerProvider);
  final controller = SynthesisTriggerController(
    runner: ref.watch(synthesisRunnerProvider),
    // The thoughts a run would take (the runner's own rule): waiting, and taken by fewer runs than
    // the limit. A thought the model could not write is marked failed and waits for `Try again`
    // (Round 8, decision 2); one left by a run that died or failed as a whole is taken again.
    eligibleCount: () async => (await ref.read(notesRepositoryProvider).getAllNotes())
        .where((n) => isSynthesisCandidate(n, manual: false))
        .length,
    settings: () => ref.read(synthesisSettingsProvider),
    logger: ref.watch(appLoggerProvider),
    sessions: () => ref.read(synthesisRepositoryProvider),
    // The same rule as the runner's.
    isCaptureActive: () => ref.read(captureControllerProvider) || ref.read(pendingQueueCountProvider) > 0,
    lastThoughtTime: ref.watch(lastThoughtTimeStoreProvider),
    wakeScheduler: wake,
    settingsLoaded: () => ref.read(synthesisSettingsProvider.notifier).ready,
  );
  // Android's wake-up (asked for with every deadline) is another way to the same decision.
  wake.setListener(() => unawaited(controller.onWake()));
  // Container listeners, not ref.listen: this provider is only read, and Riverpod pauses the
  // listeners of a provider nobody watches.
  final container = ref.container;
  final subscriptions = [
    container.listen(synthesisRepositoryProvider, (_, _) => controller.onSessionsChanged()),
    container.listen(captureControllerProvider, (_, _) => controller.onCaptureChanged()),
    container.listen(pendingQueueCountProvider, (_, _) => controller.onCaptureChanged()),
    container.listen(activeSynthesisProfileProvider, (_, _) => controller.onModelChanged()),
    container.listen(synthesisSettingsProvider, (_, _) => unawaited(controller.onSettingsChanged())),
    container.listen(synthesisRunEndProvider, (_, end) {
      final result = end.result;
      if (result != null) controller.onRunEnded(result);
    }),
  ];
  ref.onDispose(() {
    for (final subscription in subscriptions) {
      subscription.close();
    }
    wake.setListener(null);
    controller.dispose();
  });
  return controller;
});
