import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_run_history.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_run_line.dart';

import '../../previews/preview_test_harness.dart' show loadPhoneFonts;

const _model = 'qwen3-4b.gguf';
final _start = DateTime(2026, 12, 12, 9);

SynthesisProgress _progress(
  SynthesisStep step, {
  int words = 100,
  int thoughts = 0,
  int index = 0,
  int total = 0,
  String modelFile = _model,
}) =>
    SynthesisProgress(
      step: step,
      words: words,
      modelFile: modelFile,
      startedAt: _start,
      thoughts: thoughts,
      index: index,
      total: total,
    );

SynthesisRunRecord _record(int seconds, {int words = 100, String modelFile = _model}) => SynthesisRunRecord(
      modelFile: modelFile,
      words: words,
      thoughts: 3,
      notes: 1,
      seconds: seconds,
      foreground: true,
      at: DateTime(2026, 12, 1),
    );

/// Twelve runs of 100 words that took 60 to 180 seconds: enough for a range.
List<SynthesisRunRecord> _twelveRuns() => [for (var i = 0; i < 12; i++) _record(60 + i * 10)];

/// A run line on a phone, with a clock the test moves by hand.
class _Run {
  late ProviderContainer container;
  DateTime now = _start;
  int clockReads = 0;

  Finder get step => find.byKey(const Key('synthesis_run_step'));
  Finder get time => find.byKey(const Key('synthesis_run_time'));

  String stepText(WidgetTester tester) => tester.widget<Text>(step).data!;
  String timeText(WidgetTester tester) => tester.widget<Text>(time).data!;

  void start(SynthesisProgress progress) => container.read(synthesisProgressProvider.notifier).set(progress);
  void end() => container.read(synthesisProgressProvider.notifier).set(null);

  /// The estimate is a future of the stored history: a few turns of the event loop.
  Future<void> settleEstimate(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
    await tester.pump();
  }

  /// A second of the run goes by on the clock, and the widget's timer fires.
  Future<void> tick(WidgetTester tester, [int seconds = 1]) async {
    for (var i = 0; i < seconds; i++) {
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Future<void> pump(
    WidgetTester tester, {
    List<SynthesisRunRecord> history = const [],
    Size size = const Size(360, 640),
    double textScale = 1.0,
    Widget Function(Widget line)? around,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    container = ProviderContainer(overrides: [
      synthesisRunHistoryStoreProvider.overrideWithValue(InMemorySynthesisRunHistoryStore(history)),
      synthesisRunClockProvider.overrideWithValue(() {
        clockReads++;
        return now;
      }),
    ]);
    addTearDown(container.dispose);
    const line = SynthesisRunLine();
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: around == null ? line : around(line),
          ),
        ),
      ),
    ));
  }
}

void main() {
  // Text measures as on a phone: the test font is about 1.7 times wider and squeezes the rows.
  setUpAll(loadPhoneFonts);

  // Round 8, decision 12: "exact steps ... plus a rough range learned from the phone's own earlier
  // runs ... make sure that this learning is happening dynamically and stays true to the actual
  // numbers for the user".
  group('SynthesisRunLine', () {
    testWidgets('builds nothing while no run works', (tester) async {
      final run = _Run();
      await run.pump(tester, history: _twelveRuns());
      expect(run.step, findsNothing);
      expect(run.time, findsNothing);
      expect(find.byType(Text), findsNothing);
      expect(find.byType(SynthesisRunLine), findsOneWidget);
      expect(tester.getSize(find.byType(SynthesisRunLine)), Size.zero);
    });

    testWidgets('shows the step and the time so far, counted second by second from the start of the run', (tester) async {
      final run = _Run()..now = _start.add(const Duration(seconds: 7));
      await run.pump(tester);
      run.start(_progress(SynthesisStep.sorting, thoughts: 5));
      await tester.pump();
      expect(run.stepText(tester), 'Sorting 5 thoughts');
      expect(run.timeText(tester), '0:07 so far');

      await run.tick(tester);
      expect(run.timeText(tester), '0:08 so far');
      await run.tick(tester, 52);
      expect(run.timeText(tester), '1:00 so far');
      await run.tick(tester, 10);
      expect(run.timeText(tester), '1:10 so far');

      run.now = _start.add(const Duration(minutes: 12, seconds: 3));
      await tester.pump(const Duration(seconds: 1));
      expect(run.timeText(tester), '12:03 so far');
      run.end();
      await tester.pump();
    });

    testWidgets('the step follows the run: preparing, sorting, writing, rewriting', (tester) async {
      final run = _Run();
      await run.pump(tester);
      for (final (progress, text) in [
        (_progress(SynthesisStep.preparing), 'Getting the writing model ready'),
        (_progress(SynthesisStep.sorting, thoughts: 1), 'Sorting 1 thought'),
        (_progress(SynthesisStep.writing, index: 2, total: 3), 'Writing note 2 of 3'),
        (_progress(SynthesisStep.writing, index: 1, total: 1), 'Writing your note'),
        (_progress(SynthesisStep.rewriting, index: 1, total: 2), 'Rewriting note 1 of 2'),
      ]) {
        run.start(progress);
        await tester.pump();
        expect(run.stepText(tester), text);
      }
      run.end();
      await tester.pump();
    });

    testWidgets('the usual time is absent while preparing and sorting and present from writing on', (tester) async {
      final run = _Run()..now = _start.add(const Duration(seconds: 7));
      await run.pump(tester, history: _twelveRuns());
      for (final step in [SynthesisStep.preparing, SynthesisStep.sorting]) {
        run.start(_progress(step, thoughts: 3));
        await run.settleEstimate(tester);
        expect(run.timeText(tester), '0:07 so far', reason: '${step.name}: the words of the run are not known yet');
      }
      // The estimate was ready before the step that shows it: the line does not wait for it.
      run.start(_progress(SynthesisStep.writing, index: 1, total: 2));
      await tester.pump();
      expect(run.timeText(tester), '0:07 so far · usually 1 to 3 min');
      run.start(_progress(SynthesisStep.rewriting, index: 1, total: 2));
      await tester.pump();
      expect(run.timeText(tester), '0:07 so far · usually 1 to 3 min');
      run.end();
      await tester.pump();
    });

    testWidgets('the usual time is only what this phone has learned: no estimate, no words about time', (tester) async {
      final run = _Run()..now = _start.add(const Duration(seconds: 70));
      // Two runs of this model are too few; many runs of another model do not count.
      await run.pump(tester, history: [_record(100), _record(120), for (var i = 0; i < 12; i++) _record(30, modelFile: 'other.gguf')]);
      run.start(_progress(SynthesisStep.writing, index: 1, total: 2));
      await run.settleEstimate(tester);
      expect(run.timeText(tester), '1:10 so far');
      expect(find.textContaining('usually'), findsNothing);
      run.end();
      await tester.pump();
    });

    testWidgets('three earlier runs of the model are enough for "usually about N min"', (tester) async {
      final run = _Run()..now = _start.add(const Duration(seconds: 70));
      await run.pump(tester, history: [_record(110), _record(120), _record(130)]);
      run.start(_progress(SynthesisStep.writing, index: 1, total: 2));
      await run.settleEstimate(tester);
      expect(run.timeText(tester), '1:10 so far · usually about 2 min');
      run.end();
      await tester.pump();
    });

    testWidgets('what the phone learns while the run goes changes the line (it is learned, not built in)', (tester) async {
      final run = _Run()..now = _start.add(const Duration(seconds: 70));
      await run.pump(tester, history: [_record(110), _record(120), _record(130)]);
      run.start(_progress(SynthesisStep.writing, index: 1, total: 2));
      await run.settleEstimate(tester);
      expect(run.timeText(tester), '1:10 so far · usually about 2 min');

      // Five slower runs are recorded: the typical time is the median of all eight.
      final history = run.container.read(synthesisRunHistoryProvider.notifier);
      await tester.runAsync(() async {
        for (var i = 0; i < 5; i++) {
          await history.record(_record(300));
        }
      });
      await run.settleEstimate(tester);
      expect(run.timeText(tester), '1:10 so far · usually about 5 min');
      run.end();
      await tester.pump();
    });

    testWidgets('the words the run reads move the estimate (a run twice as long is not told the same)', (tester) async {
      final run = _Run()..now = _start.add(const Duration(seconds: 5));
      // Runs of 100 words took 60 s and runs of 400 words took 240 s.
      await run.pump(tester, history: [
        for (var i = 0; i < 3; i++) _record(60, words: 100),
        for (var i = 0; i < 3; i++) _record(240, words: 400),
      ]);
      run.start(_progress(SynthesisStep.writing, words: 100, index: 1, total: 2));
      await run.settleEstimate(tester);
      expect(run.timeText(tester), '0:05 so far · usually about 1 min');
      run.start(_progress(SynthesisStep.writing, words: 400, index: 1, total: 2));
      await run.settleEstimate(tester);
      expect(run.timeText(tester), '0:05 so far · usually about 4 min');
      run.end();
      await tester.pump();
    });

    testWidgets('the line goes when the run ends and comes back with the next run', (tester) async {
      final run = _Run();
      await run.pump(tester);
      run.start(_progress(SynthesisStep.preparing));
      await tester.pump();
      expect(run.step, findsOneWidget);
      run.end();
      await tester.pump();
      expect(run.step, findsNothing);
      expect(run.time, findsNothing);

      run.now = _start.add(const Duration(minutes: 30));
      run.start(SynthesisProgress(
        step: SynthesisStep.sorting,
        words: 10,
        modelFile: _model,
        startedAt: run.now.subtract(const Duration(seconds: 2)),
        thoughts: 2,
      ));
      await tester.pump();
      expect(run.timeText(tester), '0:02 so far');
      await run.tick(tester);
      expect(run.timeText(tester), '0:03 so far');
      run.end();
      await tester.pump();
    });

    testWidgets('a clock set back does not show a negative time', (tester) async {
      final run = _Run()..now = _start.subtract(const Duration(minutes: 5));
      await run.pump(tester);
      run.start(_progress(SynthesisStep.preparing));
      await tester.pump();
      expect(run.timeText(tester), '0:00 so far');
      run.end();
      await tester.pump();
    });

    testWidgets('the timer is cancelled when the run ends: the clock is not read again', (tester) async {
      final run = _Run();
      await run.pump(tester);
      run.start(_progress(SynthesisStep.preparing));
      await tester.pump();
      await run.tick(tester, 3);
      final readsWhileRunning = run.clockReads;
      expect(readsWhileRunning, greaterThanOrEqualTo(3), reason: 'it reads the clock once a second while the run goes');

      run.end();
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));
      expect(run.clockReads, readsWhileRunning, reason: 'no timer works after the run ended');
      // The test ends with the widget still in the tree: a periodic timer left running would fail it.
    });

    testWidgets('the timer is cancelled when the widget is disposed in the middle of a run', (tester) async {
      final run = _Run();
      await run.pump(tester);
      run.start(_progress(SynthesisStep.preparing));
      await tester.pump();
      await run.tick(tester, 2);
      final readsWhileRunning = run.clockReads;

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
      expect(run.clockReads, readsWhileRunning);
      expect(tester.takeException(), isNull);
      // The run goes on in its provider; nothing of the line is left to tick.
      expect(run.container.read(synthesisProgressProvider), isNotNull);
    });

    testWidgets('a widget built while a run already works ticks at once, and costs no timer without a run', (tester) async {
      final run = _Run()..now = _start.add(const Duration(seconds: 30));
      run.container = ProviderContainer(overrides: [
        synthesisRunHistoryStoreProvider.overrideWithValue(InMemorySynthesisRunHistoryStore()),
        synthesisRunClockProvider.overrideWithValue(() => run.now),
      ]);
      addTearDown(run.container.dispose);
      run.start(_progress(SynthesisStep.sorting, thoughts: 2));
      await tester.pumpWidget(UncontrolledProviderScope(
        container: run.container,
        child: const MaterialApp(home: Scaffold(body: SynthesisRunLine())),
      ));
      expect(run.timeText(tester), '0:30 so far');
      await run.tick(tester);
      expect(run.timeText(tester), '0:31 so far');
      run.end();
      await tester.pump();
    });

    testWidgets('both lines are one label for a screen reader, which is not told every second', (tester) async {
      final semantics = tester.ensureSemantics();
      final run = _Run()..now = _start.add(const Duration(seconds: 70));
      await run.pump(tester, history: _twelveRuns());
      run.start(_progress(SynthesisStep.writing, index: 2, total: 3));
      await run.settleEstimate(tester);
      final node = tester.getSemantics(find.byType(SynthesisRunLineView));
      expect(node.label, contains('Writing note 2 of 3'));
      expect(node.label, contains('1:10 so far · usually 1 to 3 min'));
      expect(node.flagsCollection.isLiveRegion, isFalse);
      expect(find.bySemanticsLabel(RegExp('Writing note 2 of 3')), findsOneWidget);
      run.end();
      await tester.pump();
      semantics.dispose();
    });

    for (final textScale in [1.0, 1.3]) {
      testWidgets('the longest texts wrap and never overflow at 360 x 640, text scale $textScale', (tester) async {
        final run = _Run()..now = _start.add(const Duration(minutes: 12, seconds: 3));
        // A range from under a minute to a hundred minutes: the longest time line.
        await run.pump(tester,
            history: [for (var i = 0; i < 10; i++) _record(i == 0 ? 20 : 5000)], textScale: textScale);
        run.start(_progress(SynthesisStep.rewriting, index: 10, total: 12));
        await run.settleEstimate(tester);
        expect(run.stepText(tester), 'Rewriting note 10 of 12');
        expect(run.timeText(tester), contains('12:03 so far · usually'));
        expect(tester.takeException(), isNull);

        run.start(_progress(SynthesisStep.preparing));
        await tester.pump();
        expect(run.stepText(tester), 'Getting the writing model ready');
        expect(tester.takeException(), isNull);
        run.end();
        await tester.pump();
      });
    }

    testWidgets('inside a narrow column the lines wrap instead of overflowing', (tester) async {
      final run = _Run()..now = _start.add(const Duration(minutes: 12, seconds: 3));
      await run.pump(
        tester,
        history: _twelveRuns(),
        textScale: 1.3,
        around: (line) => SizedBox(width: 130, child: line),
      );
      run.start(_progress(SynthesisStep.writing, index: 10, total: 12));
      await run.settleEstimate(tester);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(run.time).height, greaterThan(20), reason: 'the time line wrapped onto more lines');
      run.end();
      await tester.pump();
    });
  });

  group('SynthesisRunLineView', () {
    testWidgets('is two texts under each other, and says nothing of timers or providers', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: SynthesisRunLineView(step: 'Writing note 2 of 3', time: '1:10 so far · usually about 2 min')),
      ));
      expect(find.text('Writing note 2 of 3'), findsOneWidget);
      expect(find.text('1:10 so far · usually about 2 min'), findsOneWidget);
      expect(find.byKey(const Key('synthesis_run_step')), findsOneWidget);
      expect(find.byKey(const Key('synthesis_run_time')), findsOneWidget);
      expect(tester.getTopLeft(find.byKey(const Key('synthesis_run_time'))).dy,
          greaterThan(tester.getBottomLeft(find.byKey(const Key('synthesis_run_step'))).dy - 1));
    });
  });
}
