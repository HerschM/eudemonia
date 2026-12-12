import 'dart:async';

import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/core/platform/synthesis_wake_scheduler.dart';
import 'package:eudaemonia/features/synthesis/application/last_thought_time_store.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_settings.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_trigger_controller.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeTimer implements Timer {
  final FakeClock clock;
  final Duration due;
  final void Function() callback;
  bool _active = true;

  FakeTimer(this.clock, this.due, this.callback);

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;

  @override
  void cancel() => _active = false;

  void fire() {
    _active = false;
    callback();
  }
}

class FakeClock {
  Duration now = Duration.zero;
  final List<FakeTimer> timers = [];

  Timer create(Duration duration, void Function() callback) {
    final t = FakeTimer(this, now + duration, callback);
    timers.add(t);
    return t;
  }

  Future<void> elapse(Duration d) async {
    final end = now + d;
    while (true) {
      final due = timers.where((t) => t.isActive && t.due <= end).toList()..sort((a, b) => a.due.compareTo(b.due));
      if (due.isEmpty) break;
      now = due.first.due;
      due.first.fire();
      await pumpEventQueue();
    }
    now = end;
    await pumpEventQueue();
  }
}

class FakeRunner implements SynthesisRunner {
  final List<SynthesisRunResult> results = [];
  int runs = 0;
  bool running = false;

  /// Stands in for the app wiring that tells the controller how every run ended.
  void Function(SynthesisRunResult result)? onEnded;

  @override
  bool get isRunning => running;

  @override
  Future<SynthesisRunResult> run({required bool manual}) async {
    expect(manual, isFalse);
    runs++;
    final result = results.isEmpty ? SynthesisRunResult.completed : results.removeAt(0);
    onEnded?.call(result);
    return result;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

/// The time of the last saved thought, as the store keeps it, with the writes it saw.
class FakeLastThoughtTimeStore implements LastThoughtTimeStore {
  DateTime? time;
  final List<DateTime> writes = [];
  bool failReads = false;

  @override
  Future<DateTime?> read() async {
    if (failReads) throw StateError('unreadable');
    return time;
  }

  @override
  Future<void> write(DateTime value) async {
    writes.add(value);
    time = value;
  }
}

/// Android's wake-up: at most one is pending, and what it was asked for is recorded.
class FakeWakeScheduler implements SynthesisWakeScheduler {
  final List<Duration> scheduled = [];
  int cancels = 0;

  /// The delay of the wake-up now pending; null when none is.
  Duration? pending;

  @override
  Future<void> schedule(Duration delay) async {
    scheduled.add(delay);
    pending = delay;
  }

  @override
  Future<void> cancel() async {
    cancels++;
    pending = null;
  }

  @override
  void setListener(void Function()? onWake) {}
}

class CapturingLogger extends AppLogger {
  final List<String> infos = [];

  @override
  Future<void> info(String message) async => infos.add(message);

  @override
  Future<void> warning(String message) async {}
}

void main() {
  late FakeClock clock;
  late FakeRunner runner;
  late int eligible;
  late SynthesisSettings settings;
  late SynthesisTriggerController controller;
  late FakeLastThoughtTimeStore store;
  late FakeWakeScheduler wake;
  late CapturingLogger logger;

  // The wall clock moves with the fake timers, so a timer and the clock agree unless a test lets the
  // clock pass without firing the timer (a phone that slept).
  final epoch = DateTime(2026, 12, 12, 9);
  DateTime wall() => epoch.add(clock.now);

  SynthesisTriggerController makeController({
    bool Function()? isCaptureActive,
    Future<void> Function()? settingsLoaded,
    Duration? settingsLoadTimeout,
  }) =>
      SynthesisTriggerController(
        runner: runner,
        eligibleCount: () async => eligible,
        settings: () => settings,
        createTimer: clock.create,
        now: wall,
        lastThoughtTime: store,
        wakeScheduler: wake,
        logger: logger,
        isCaptureActive: isCaptureActive ?? () => false,
        settingsLoaded: settingsLoaded ?? () async {},
        settingsLoadTimeout: settingsLoadTimeout ?? const Duration(seconds: 5),
      );

  setUp(() {
    clock = FakeClock();
    runner = FakeRunner();
    eligible = 0;
    settings = const SynthesisSettings(noteThreshold: 3, inactivityMinutes: 15);
    store = FakeLastThoughtTimeStore();
    wake = FakeWakeScheduler();
    logger = CapturingLogger();
    controller = makeController();
  });

  tearDown(() => controller.dispose());

  Future<void> saved() async {
    eligible++;
    await controller.onThoughtSaved();
  }

  test('reaching the threshold runs after the settle delay', () async {
    await saved();
    await saved();
    await clock.elapse(const Duration(minutes: 1));
    expect(runner.runs, 0);

    await saved();
    await clock.elapse(const Duration(seconds: 19));
    expect(runner.runs, 0);
    await clock.elapse(const Duration(seconds: 1));
    expect(runner.runs, 1);
  });

  test('every new thought restarts the settle delay', () async {
    eligible = 2;
    await saved();
    await clock.elapse(const Duration(seconds: 15));
    await saved();
    await clock.elapse(const Duration(seconds: 15));
    expect(runner.runs, 0);
    await clock.elapse(const Duration(seconds: 5));
    expect(runner.runs, 1);
  });

  test('the quiet window runs with a single waiting thought', () async {
    await saved();
    await clock.elapse(const Duration(minutes: 10));
    await saved();
    await clock.elapse(const Duration(minutes: 14));
    expect(runner.runs, 0);
    await clock.elapse(const Duration(minutes: 1));
    // Two thoughts are below the threshold; only the quiet window fires.
    expect(runner.runs, 1);
  });

  test('the quiet window does not run without waiting thoughts', () async {
    await controller.start();
    await clock.elapse(const Duration(minutes: 30));
    expect(runner.runs, 0);
  });

  // Round 8, decision 1: the quiet period is measured from the stored time of the last saved thought. With no
  // stored time the thoughts left from earlier get one full period from launch, as before; with the count
  // already reached (this test used 4 thoughts, now 2) the run starts after the settle delay instead
  // (see "launch with the count already reached" below).
  test('start does not run thoughts left from before until the quiet window passes', () async {
    eligible = 2;
    await controller.start();
    await clock.elapse(const Duration(minutes: 14));
    expect(runner.runs, 0);
    await clock.elapse(const Duration(minutes: 1));
    expect(runner.runs, 1);
  });

  test('a busy run is retried once after 60 s while thoughts wait', () async {
    eligible = 3;
    runner.results.add(SynthesisRunResult.busy);
    await controller.onThoughtSaved();
    await clock.elapse(SynthesisTriggerController.settleDelay);
    expect(runner.runs, 1);
    await clock.elapse(const Duration(seconds: 59));
    expect(runner.runs, 1);
    await clock.elapse(const Duration(seconds: 1));
    expect(runner.runs, 2);
    // The retry completed; nothing else is scheduled before the quiet window.
    await clock.elapse(const Duration(minutes: 13));
    expect(runner.runs, 2);
  });

  test('no retry for a busy run once no thoughts wait', () async {
    eligible = 3;
    runner.results.add(SynthesisRunResult.busy);
    await controller.onThoughtSaved();
    await clock.elapse(const Duration(seconds: 19));
    eligible = 0;
    await clock.elapse(const Duration(seconds: 1));
    await clock.elapse(const Duration(minutes: 2));
    expect(runner.runs, 0);
  });

  for (final result in [SynthesisRunResult.failed, SynthesisRunResult.completed, SynthesisRunResult.noModel]) {
    test('no reschedule after a ${result.name} run', () async {
      eligible = 3;
      runner.results.add(result);
      await controller.onThoughtSaved();
      await clock.elapse(SynthesisTriggerController.settleDelay);
      expect(runner.runs, 1);
      await clock.elapse(const Duration(minutes: 5));
      expect(runner.runs, 1);
    });
  }

  test('a preempted run is retried after 60 s while thoughts wait', () async {
    eligible = 3;
    runner.results.add(SynthesisRunResult.preempted);
    await controller.onThoughtSaved();
    await clock.elapse(SynthesisTriggerController.settleDelay);
    expect(runner.runs, 1);
    await clock.elapse(const Duration(seconds: 60));
    expect(runner.runs, 2);
  });

  test('dispose cancels every timer', () async {
    eligible = 3;
    await controller.start();
    await controller.onThoughtSaved();
    controller.dispose();
    await clock.elapse(const Duration(hours: 1));
    expect(runner.runs, 0);
  });

  group('the wall clock decides, not the timers (Round 8, decision 1)', () {
    /// The last thought was saved [ago] before now.
    void lastThoughtWas(Duration ago) => store.time = wall().subtract(ago);

    /// The phone slept: the wall clock moved on, no Dart timer fired.
    void phoneSleeps(Duration d) => clock.now += d;

    group('at launch', () {
      test('a quiet period that is already over starts the run after the settle delay, not at once and not after a fresh period',
          () async {
        eligible = 1;
        lastThoughtWas(const Duration(hours: 20));

        await controller.start();
        await pumpEventQueue();
        expect(runner.runs, 0);
        expect(wake.pending, SynthesisTriggerController.settleDelay);

        await clock.elapse(const Duration(seconds: 19));
        expect(runner.runs, 0);
        await clock.elapse(const Duration(seconds: 1));
        expect(runner.runs, 1);
      });

      test('part of the quiet period left: the run starts after the remainder, and Android is asked for the same delay',
          () async {
        eligible = 2;
        lastThoughtWas(const Duration(minutes: 5));

        await controller.start();
        expect(wake.pending, const Duration(minutes: 10));

        await clock.elapse(const Duration(minutes: 9, seconds: 59));
        expect(runner.runs, 0);
        await clock.elapse(const Duration(seconds: 1));
        expect(runner.runs, 1);
      });

      test('waiting thoughts with no stored time: now is stored and a full quiet period applies', () async {
        eligible = 2;
        expect(store.time, isNull);

        await controller.start();

        expect(store.writes, [wall()]);
        expect(wake.pending, const Duration(minutes: 15));
        await clock.elapse(const Duration(minutes: 14, seconds: 59));
        expect(runner.runs, 0);
        await clock.elapse(const Duration(seconds: 1));
        expect(runner.runs, 1);
      });

      test('the count already reached starts the run after the settle delay', () async {
        eligible = 3;
        lastThoughtWas(const Duration(hours: 20));

        await controller.start();
        await clock.elapse(const Duration(seconds: 19));
        expect(runner.runs, 0);
        await clock.elapse(const Duration(seconds: 1));
        expect(runner.runs, 1);
      });

      test('the count reached by a thought saved a moment ago waits for the rest of the settle delay', () async {
        eligible = 3;
        lastThoughtWas(const Duration(seconds: 5));

        await controller.start();

        expect(wake.pending, const Duration(seconds: 15));
      });

      test('a stored time in the future (the clock was set back) counts as now', () async {
        eligible = 1;
        store.time = wall().add(const Duration(days: 3));

        await controller.start();

        expect(wake.pending, const Duration(minutes: 15));
        expect(store.time, wall(), reason: 'the stored time is corrected');
      });

      test('a stored time that cannot be read counts as none', () async {
        eligible = 1;
        store.failReads = true;

        await controller.start();

        expect(wake.pending, const Duration(minutes: 15));
      });

      test('start waits for the stored settings: a stored quiet period of 5 min is the one used for the first timer',
          () async {
        final loaded = Completer<void>();
        controller.dispose();
        controller = makeController(settingsLoaded: () => loaded.future);
        eligible = 1;
        lastThoughtWas(const Duration(minutes: 1));

        final started = controller.start();
        await pumpEventQueue();
        expect(clock.timers, isEmpty, reason: 'nothing is armed with the defaults');
        expect(wake.scheduled, isEmpty);

        settings = const SynthesisSettings(noteThreshold: 3, inactivityMinutes: 5);
        loaded.complete();
        await started;

        expect(wake.pending, const Duration(minutes: 4));
        expect(clock.timers.single.due, const Duration(minutes: 4));
      });

      test('a settings load that never ends does not keep a run from starting', () async {
        controller.dispose();
        controller = makeController(
          settingsLoaded: () => Completer<void>().future,
          settingsLoadTimeout: const Duration(milliseconds: 20),
        );
        eligible = 1;
        lastThoughtWas(const Duration(hours: 1));

        // The wait for the settings is bounded (here by 20 real milliseconds).
        await controller.start();
        await clock.elapse(SynthesisTriggerController.settleDelay);

        expect(runner.runs, 1);
      });

      test('nothing waiting: nothing is armed and a pending wake-up is cancelled', () async {
        await controller.start();

        expect(clock.timers, isEmpty);
        expect(wake.pending, isNull);
        expect(wake.cancels, greaterThan(0));
      });
    });

    group('on return to the foreground', () {
      test('an over quiet period starts the run after the settle delay', () async {
        eligible = 1;
        lastThoughtWas(const Duration(hours: 20));

        await controller.onAppResumed();
        expect(runner.runs, 0);
        await clock.elapse(const Duration(seconds: 19));
        expect(runner.runs, 0);
        await clock.elapse(const Duration(seconds: 1));
        expect(runner.runs, 1);
      });

      test('the count already reached starts the run after the settle delay', () async {
        eligible = 3;
        lastThoughtWas(const Duration(minutes: 40));

        await controller.onAppResumed();
        await clock.elapse(const Duration(seconds: 20));
        expect(runner.runs, 1);
      });

      test('part of the quiet period left: the run starts after the remainder', () async {
        eligible = 1;
        lastThoughtWas(const Duration(minutes: 12));

        await controller.onAppResumed();
        expect(wake.pending, const Duration(minutes: 3));
        await clock.elapse(const Duration(minutes: 3));
        expect(runner.runs, 1);
      });
    });

    test('the phone slept past the deadline without a timer firing: the wake-up from Android starts the run', () async {
      await saved();
      expect(wake.pending, const Duration(minutes: 15));

      phoneSleeps(const Duration(minutes: 16));
      expect(runner.runs, 0, reason: 'no Dart timer advanced while asleep');
      await controller.onWake();
      await pumpEventQueue();

      expect(runner.runs, 1);
    });

    test('a wake-up before the deadline starts nothing and asks for the rest', () async {
      await saved();

      phoneSleeps(const Duration(minutes: 10));
      await controller.onWake();
      await pumpEventQueue();

      expect(runner.runs, 0);
      expect(wake.pending, const Duration(minutes: 5));
    });

    group('a thought saved', () {
      test('stores its time and asks Android to wake the app after the quiet period', () async {
        await saved();

        expect(store.writes, [wall()]);
        expect(wake.pending, const Duration(minutes: 15));
        expect(clock.timers.where((t) => t.isActive).single.due, const Duration(minutes: 15));
      });

      test('reaching the count asks for the settle delay; a further thought restarts both', () async {
        await saved();
        await saved();
        expect(wake.pending, const Duration(minutes: 15));

        await saved();
        expect(wake.pending, SynthesisTriggerController.settleDelay);

        await clock.elapse(const Duration(seconds: 15));
        await saved();
        expect(wake.pending, SynthesisTriggerController.settleDelay);
        expect(store.writes.last, wall());
        expect(clock.timers.where((t) => t.isActive).single.due, const Duration(seconds: 35));

        await clock.elapse(const Duration(seconds: 19));
        expect(runner.runs, 0);
        await clock.elapse(const Duration(seconds: 1));
        expect(runner.runs, 1);
      });
    });

    group('nothing waiting', () {
      test('cancels the wake-up', () async {
        await saved();
        expect(wake.pending, isNotNull);

        eligible = 0;
        await controller.onWake();

        expect(wake.pending, isNull);
        expect(clock.timers.where((t) => t.isActive), isEmpty);
      });

      test('dispose cancels the wake-up and the timer', () async {
        await saved();
        expect(wake.pending, isNotNull);

        controller.dispose();

        expect(wake.pending, isNull);
        await clock.elapse(const Duration(hours: 1));
        expect(runner.runs, 0);
      });

      test('after dispose a wake-up or a resume starts nothing', () async {
        eligible = 3;
        lastThoughtWas(const Duration(hours: 5));
        controller.dispose();
        wake.scheduled.clear();

        await controller.onWake();
        await controller.onAppResumed();
        await controller.onSettingsChanged();
        await clock.elapse(const Duration(hours: 1));

        expect(runner.runs, 0);
        expect(wake.scheduled, isEmpty);
      });
    });

    group('the settings change', () {
      test('lowering the count to the number waiting starts the run after the settle delay', () async {
        await saved();
        await saved();
        lastThoughtWas(const Duration(minutes: 8));

        settings = const SynthesisSettings(noteThreshold: 2, inactivityMinutes: 15);
        await controller.onSettingsChanged();
        expect(wake.pending, SynthesisTriggerController.settleDelay);

        await clock.elapse(const Duration(seconds: 19));
        expect(runner.runs, 0);
        await clock.elapse(const Duration(seconds: 1));
        expect(runner.runs, 1);
      });

      test('shortening the quiet period re-arms to the new remainder', () async {
        await saved();
        await clock.elapse(const Duration(minutes: 5));

        settings = const SynthesisSettings(noteThreshold: 3, inactivityMinutes: 10);
        await controller.onSettingsChanged();
        expect(wake.pending, const Duration(minutes: 5));

        await clock.elapse(const Duration(minutes: 4, seconds: 59));
        expect(runner.runs, 0);
        await clock.elapse(const Duration(seconds: 1));
        expect(runner.runs, 1);
      });

      test('shortening it below the time already waited starts the run after the settle delay', () async {
        await saved();
        await clock.elapse(const Duration(minutes: 8));

        settings = const SynthesisSettings(noteThreshold: 3, inactivityMinutes: 5);
        await controller.onSettingsChanged();
        expect(wake.pending, SynthesisTriggerController.settleDelay);

        await clock.elapse(const Duration(seconds: 20));
        expect(runner.runs, 1);
      });

      test('lengthening the quiet period re-arms later: the earlier timer no longer starts a run', () async {
        await saved();
        await clock.elapse(const Duration(minutes: 5));

        settings = const SynthesisSettings(noteThreshold: 3, inactivityMinutes: 30);
        await controller.onSettingsChanged();
        expect(wake.pending, const Duration(minutes: 25));

        await clock.elapse(const Duration(minutes: 24, seconds: 59));
        expect(runner.runs, 0);
        await clock.elapse(const Duration(seconds: 1));
        expect(runner.runs, 1);
      });
    });

    group('a run that did not start or did not finish', () {
      Future<void> runEndsWith(SynthesisRunResult result) async {
        // The app's wiring: every run's end reaches the controller; a completed run takes the thoughts.
        runner.onEnded = (r) {
          if (r == SynthesisRunResult.completed) eligible = 0;
          controller.onRunEnded(r);
        };
        eligible = 3;
        runner.results.add(result);
        await controller.onThoughtSaved();
        await clock.elapse(SynthesisTriggerController.settleDelay);
        expect(runner.runs, 1);
      }

      for (final result in [SynthesisRunResult.failed, SynthesisRunResult.noModel]) {
        group('${result.name} for the waiting thoughts', () {
          test('is not started again by the timer or by a wake-up', () async {
            await runEndsWith(result);

            await clock.elapse(const Duration(hours: 2));
            await controller.onWake();
            phoneSleeps(const Duration(hours: 3));
            await controller.onWake();
            await pumpEventQueue();

            expect(runner.runs, 1);
            expect(wake.pending, isNull);
          });

          test('is started again after a new thought', () async {
            await runEndsWith(result);

            await controller.onThoughtSaved();
            await clock.elapse(SynthesisTriggerController.settleDelay);

            expect(runner.runs, 2);
          });

          test('is started again after another writing model is chosen', () async {
            await runEndsWith(result);

            controller.onModelChanged();
            await pumpEventQueue();
            await clock.elapse(SynthesisTriggerController.settleDelay);

            expect(runner.runs, 2);
          });

          test('is started again after the app returns to the foreground', () async {
            await runEndsWith(result);

            await controller.onAppResumed();
            await clock.elapse(SynthesisTriggerController.settleDelay);

            expect(runner.runs, 2);
          });

          test('is started again after the settings change', () async {
            await runEndsWith(result);

            await controller.onSettingsChanged();
            await clock.elapse(SynthesisTriggerController.settleDelay);

            expect(runner.runs, 2);
          });
        });
      }

      for (final result in [SynthesisRunResult.busy, SynthesisRunResult.preempted]) {
        test('${result.name}: a retry after 60 s, and Android is asked to wake the app after 60 s', () async {
          eligible = 3;
          runner.results.add(result);
          await controller.onThoughtSaved();
          await clock.elapse(SynthesisTriggerController.settleDelay);
          expect(runner.runs, 1);
          expect(wake.pending, SynthesisTriggerController.busyRetryDelay);

          await clock.elapse(const Duration(seconds: 59));
          expect(runner.runs, 1);
          await clock.elapse(const Duration(seconds: 1));
          expect(runner.runs, 2);
        });
      }

      test('the phone slept through the retry: the wake-up from Android starts it', () async {
        eligible = 3;
        runner.results.add(SynthesisRunResult.busy);
        await controller.onThoughtSaved();
        await clock.elapse(SynthesisTriggerController.settleDelay);
        expect(runner.runs, 1);

        phoneSleeps(SynthesisTriggerController.busyRetryDelay);
        await controller.onWake();
        await pumpEventQueue();

        expect(runner.runs, 2);
      });

      test('a completed run leaves the thoughts that arrived during it their own timer', () async {
        eligible = 1;
        lastThoughtWas(const Duration(minutes: 1));

        controller.onRunEnded(SynthesisRunResult.completed);
        await pumpEventQueue();

        expect(runner.runs, 0);
        expect(wake.pending, const Duration(minutes: 14));
      });

      test('a nothingToDo run does the same', () async {
        eligible = 1;
        lastThoughtWas(const Duration(minutes: 1));

        controller.onRunEnded(SynthesisRunResult.nothingToDo);
        await pumpEventQueue();

        expect(wake.pending, const Duration(minutes: 14));
      });

      test('runs never follow each other without end: after two that leave a thought waiting, the next starts '
          'only when something changes', () async {
        // The wiring tells the controller how every run ended, as the app does.
        runner.onEnded = (r) => controller.onRunEnded(r);
        // A thought every run leaves waiting, whose deadline has long passed.
        eligible = 1;
        lastThoughtWas(const Duration(hours: 20));

        await controller.onWake();
        await pumpEventQueue();
        // The first run, and one more at once (it could have been a thought that arrived meanwhile).
        expect(runner.runs, 2);

        phoneSleeps(const Duration(hours: 2));
        await controller.onWake();
        await clock.elapse(const Duration(hours: 2));
        expect(runner.runs, 2);

        // A new thought is a change: the quiet period runs again, and so does Synthesis.
        await controller.onThoughtSaved();
        await clock.elapse(const Duration(minutes: 15));
        expect(runner.runs, 4);
      });

      test('a run that could not work because capture was busy does not count towards that limit', () async {
        runner.onEnded = (r) => controller.onRunEnded(r);
        runner.results.addAll([SynthesisRunResult.busy, SynthesisRunResult.busy, SynthesisRunResult.busy]);
        eligible = 1;
        lastThoughtWas(const Duration(hours: 20));

        await controller.onWake();
        await pumpEventQueue();
        // Three refused starts, each retried after the busy delay; then the run works, and once more.
        await clock.elapse(SynthesisTriggerController.busyRetryDelay * 3);
        expect(runner.runs, 5);
      });
    });

    group('capture', () {
      test('becoming idle with thoughts waiting starts the run after the settle delay', () async {
        var active = true;
        controller.dispose();
        controller = makeController(isCaptureActive: () => active);
        eligible = 1;
        lastThoughtWas(const Duration(hours: 1));

        controller.onCaptureChanged();
        await pumpEventQueue();
        expect(clock.timers.where((t) => t.isActive), isEmpty, reason: 'still active: not idle yet');

        active = false;
        controller.onCaptureChanged();
        await pumpEventQueue();
        expect(wake.pending, SynthesisTriggerController.settleDelay);
        await clock.elapse(SynthesisTriggerController.settleDelay);
        expect(runner.runs, 1);
      });

      test('a change that leaves capture idle does not move the check', () async {
        await saved();
        final before = wake.scheduled.length;

        controller.onCaptureChanged();
        await pumpEventQueue();

        expect(wake.scheduled.length, before);
        expect(wake.pending, const Duration(minutes: 15));
      });
    });

    group('the log says why nothing started', () {
      test('one line for each decision, with the time to the next check and the rule', () async {
        eligible = 2;
        lastThoughtWas(const Duration(minutes: 1));

        await controller.start();

        expect(logger.infos.where((m) => m.contains('thought(s) waiting')), [
          '[SynthesisTrigger] 2 thought(s) waiting; next check in 14 min (quiet period, launch).',
        ]);
      });

      test('the count reached is logged as the settle delay', () async {
        eligible = 3;
        lastThoughtWas(const Duration(hours: 1));

        await controller.start();

        expect(logger.infos.where((m) => m.contains('thought(s) waiting')), [
          '[SynthesisTrigger] 3 thought(s) waiting; next check in 20 s (note threshold, launch).',
        ]);
      });

      test('a start is logged with its rule, as before', () async {
        eligible = 1;
        lastThoughtWas(const Duration(hours: 1));

        await controller.start();
        await clock.elapse(SynthesisTriggerController.settleDelay);

        expect(logger.infos, contains('[SynthesisTrigger] Starting automatic synthesis (quiet window).'));
      });

      test('thoughts held back after a failed run are logged as such', () async {
        runner.onEnded = (r) => controller.onRunEnded(r);
        eligible = 3;
        runner.results.add(SynthesisRunResult.failed);
        await controller.onThoughtSaved();
        await clock.elapse(SynthesisTriggerController.settleDelay);
        logger.infos.clear();

        await controller.onWake();

        expect(logger.infos.single, contains('3 thought(s) waiting; not started again'));
      });
    });
  });

  // Round 8, answer r8-07: a reading of the app's instruction texts holds the model like a run but tells no run
  // end (that feeds the messages and the failure rules, which are about Synthesis). Its end makes the trigger look
  // again at what a run's end would have started, and at nothing else.
  group('the end of a reading of the instruction texts', () {
    test('waiting thoughts whose deadline passed meanwhile start after the settle delay, not at once', () async {
      eligible = 3;
      await controller.onThoughtSaved();
      // The reading holds the model, and the phone sleeps through the deadline: no timer fires.
      clock.now = const Duration(minutes: 3);

      controller.onPreparationEnded();
      await pumpEventQueue();
      expect(runner.runs, 0);
      await clock.elapse(SynthesisTriggerController.settleDelay - const Duration(seconds: 1));
      expect(runner.runs, 0);
      await clock.elapse(const Duration(seconds: 1));
      expect(runner.runs, 1);
    });

    test('a deadline still ahead is kept as it was', () async {
      eligible = 1;
      await controller.onThoughtSaved();
      await clock.elapse(const Duration(minutes: 5));

      controller.onPreparationEnded();
      await clock.elapse(const Duration(minutes: 9));
      expect(runner.runs, 0);
      await clock.elapse(const Duration(minutes: 1));
      expect(runner.runs, 1, reason: 'the quiet window, counted from the last thought');
    });

    test('nothing waiting starts nothing', () async {
      controller.onPreparationEnded();
      await clock.elapse(const Duration(minutes: 30));
      expect(runner.runs, 0);
    });

    test('thoughts a failed run holds back stay held back', () async {
      eligible = 3;
      runner.results.add(SynthesisRunResult.failed);
      runner.onEnded = controller.onRunEnded;
      await controller.onThoughtSaved();
      await clock.elapse(SynthesisTriggerController.settleDelay);
      expect(runner.runs, 1);

      controller.onPreparationEnded();
      await clock.elapse(const Duration(minutes: 30));

      expect(runner.runs, 1);
    });

    test('thoughts left waiting by the runs of a row are not started again either', () async {
      eligible = 3;
      runner.onEnded = controller.onRunEnded;
      await controller.onThoughtSaved();
      await clock.elapse(const Duration(minutes: 1));
      expect(runner.runs, 2, reason: 'two runs in a row, then it waits for a change');

      controller.onPreparationEnded();
      await clock.elapse(const Duration(minutes: 30));

      expect(runner.runs, 2);
    });

    test('after dispose it does nothing', () async {
      eligible = 3;
      await controller.onThoughtSaved();
      clock.now = const Duration(minutes: 3);
      controller.dispose();

      controller.onPreparationEnded();
      await clock.elapse(const Duration(minutes: 30));

      expect(runner.runs, 0);
    });
  });

  group('a session flagged for rewrite never sits without a run', () {
    late List<SynthesisCluster> sessions;
    late bool captureActive;

    SynthesisCluster session(String id, {bool flagged = true, String style = 'organised'}) => SynthesisCluster(
          clusterId: id,
          sequenceNumber: '#S-01',
          folder: 'Work',
          synthesizedContent: 'Note $id',
          sessionStart: DateTime(2026, 11, 27, 9),
          sessionEnd: DateTime(2026, 11, 27, 9),
          sessionDuration: Duration.zero,
          originNotes: [
            SynthesisOriginNote(id: 1, formattedSequence: '#01', cleanedText: 'Thought', timestamp: DateTime(2026, 11, 27, 9)),
          ],
          isReprocessing: flagged,
          appliedStyleId: style,
        );

    setUp(() {
      controller.dispose();
      sessions = [];
      captureActive = false;
      controller = SynthesisTriggerController(
        runner: runner,
        eligibleCount: () async => eligible,
        settings: () => settings,
        createTimer: clock.create,
        sessions: () => sessions,
        isCaptureActive: () => captureActive,
      );
      // A completed run rewrites the flagged sessions, as the real runner does.
      runner.onEnded = (result) {
        if (result == SynthesisRunResult.completed) {
          sessions = [for (final s in sessions) s.copyWith(isReprocessing: false)];
        }
        controller.onRunEnded(result);
      };
    });

    test('a flag (a merge, a moved thought) starts a run at once, without waiting for thoughts', () async {
      sessions = [session('a')];
      controller.onSessionsChanged();
      await pumpEventQueue();
      expect(runner.runs, 1);
    });

    test('no run without flagged sessions', () async {
      sessions = [session('a', flagged: false)];
      controller.onSessionsChanged();
      controller.onCaptureChanged();
      await controller.start();
      await clock.elapse(const Duration(minutes: 30));
      expect(runner.runs, 0);
    });

    test('sessions left flagged from before start a run at app start', () async {
      sessions = [session('a')];
      await controller.start();
      await pumpEventQueue();
      expect(runner.runs, 1);
    });

    test('while capture is active nothing starts; the run starts when capture clears', () async {
      sessions = [session('a')];
      captureActive = true;
      controller.onSessionsChanged();
      await pumpEventQueue();
      expect(runner.runs, 0);

      captureActive = false;
      controller.onCaptureChanged();
      await pumpEventQueue();
      expect(runner.runs, 1);
    });

    test('while capture is active a retry is also armed, for a recording that never reaches the queue', () async {
      sessions = [session('a')];
      captureActive = true;
      controller.onSessionsChanged();
      await pumpEventQueue();
      captureActive = false;
      await clock.elapse(SynthesisTriggerController.busyRetryDelay);
      expect(runner.runs, 1);
    });

    test('while another run is going nothing starts; its end starts the rewrite', () async {
      sessions = [session('a')];
      runner.running = true;
      controller.onSessionsChanged();
      await pumpEventQueue();
      expect(runner.runs, 0);

      runner.running = false;
      controller.onRunEnded(SynthesisRunResult.completed);
      await pumpEventQueue();
      expect(runner.runs, 1);
    });

    test('a note flagged while a reading of the instruction texts holds the model is rewritten when it ends', () async {
      sessions = [session('a')];
      runner.running = true;
      controller.onSessionsChanged();
      await pumpEventQueue();
      expect(runner.runs, 0);

      // No run end is told for a reading: its own end is.
      runner.running = false;
      controller.onPreparationEnded();
      await pumpEventQueue();
      expect(runner.runs, 1);
      expect(sessions.single.isReprocessing, isFalse);
    });

    test('while capture is active when the reading ends (a recording stopped it) a retry is armed', () async {
      sessions = [session('a')];
      captureActive = true;
      controller.onPreparationEnded();
      await pumpEventQueue();
      expect(runner.runs, 0);

      captureActive = false;
      await clock.elapse(SynthesisTriggerController.busyRetryDelay);
      expect(runner.runs, 1);
    });

    test('flags a failed run left are not run again by the end of a reading', () async {
      sessions = [session('a')];
      runner.results.add(SynthesisRunResult.failed);
      controller.onSessionsChanged();
      await pumpEventQueue();
      expect(runner.runs, 1);

      controller.onPreparationEnded();
      await pumpEventQueue();
      await clock.elapse(const Duration(minutes: 5));

      expect(runner.runs, 1);
    });

    test('a busy run is retried after 60 s while sessions are flagged, not at once', () async {
      sessions = [session('a')];
      runner.results.add(SynthesisRunResult.busy);
      controller.onSessionsChanged();
      await pumpEventQueue();
      expect(runner.runs, 1);
      await clock.elapse(const Duration(seconds: 59));
      expect(runner.runs, 1);
      await clock.elapse(const Duration(seconds: 1));
      expect(runner.runs, 2);
      expect(sessions.single.isReprocessing, isFalse);
    });

    test('a preempted rewrite runs again once capture clears', () async {
      sessions = [session('a')];
      runner.results.add(SynthesisRunResult.preempted);
      controller.onSessionsChanged();
      await pumpEventQueue();
      expect(runner.runs, 1);

      captureActive = true;
      controller.onCaptureChanged();
      await pumpEventQueue();
      expect(runner.runs, 1);
      captureActive = false;
      controller.onCaptureChanged();
      await pumpEventQueue();
      expect(runner.runs, 2);
    });

    for (final result in [SynthesisRunResult.failed, SynthesisRunResult.noModel]) {
      test('a ${result.name} run is not repeated for the same flags; a change to them starts one', () async {
        sessions = [session('a')];
        runner.results.add(result);
        controller.onSessionsChanged();
        await pumpEventQueue();
        expect(runner.runs, 1);

        controller.onSessionsChanged();
        controller.onCaptureChanged();
        await clock.elapse(const Duration(minutes: 5));
        expect(runner.runs, 1);

        sessions = [session('a', style: 'bullets')];
        controller.onSessionsChanged();
        await pumpEventQueue();
        expect(runner.runs, 2);
      });
    }

    test('a writing model chosen after a run found none starts the rewrite', () async {
      sessions = [session('a')];
      runner.results.add(SynthesisRunResult.noModel);
      controller.onSessionsChanged();
      await pumpEventQueue();
      expect(runner.runs, 1);

      controller.onModelChanged();
      await pumpEventQueue();
      expect(runner.runs, 2);
    });

    test('flags a completed run left are run once more, but a run that leaves them unchanged is not repeated',
        () async {
      sessions = [session('a')];
      // A run that leaves the flags as they were, e.g. flagged again in the same style meanwhile.
      runner.onEnded = controller.onRunEnded;
      controller.onSessionsChanged();
      await pumpEventQueue();
      expect(runner.runs, 2, reason: 'flagged again while the first run was ending');
      await clock.elapse(const Duration(minutes: 5));
      expect(runner.runs, 2);
    });

    test('several changes at once start one run', () async {
      sessions = [session('a')];
      runner.results.add(SynthesisRunResult.busy);
      controller.onSessionsChanged();
      controller.onSessionsChanged();
      controller.onCaptureChanged();
      await pumpEventQueue();
      expect(runner.runs, 1);
    });

    test('dispose stops every rewrite check', () async {
      sessions = [session('a')];
      controller.onSessionsChanged();
      controller.dispose();
      await pumpEventQueue();
      controller.onRunEnded(SynthesisRunResult.busy);
      await clock.elapse(const Duration(hours: 1));
      expect(runner.runs, 0);
    });
  });
}
