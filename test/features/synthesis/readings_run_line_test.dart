import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_run_history.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_run_line.dart';

import '../../previews/preview_test_harness.dart' show loadPhoneFonts;

const _model = 'qwen3-4b.gguf';
final _start = DateTime(2026, 12, 12, 9);

/// Round 8, answer r8-07 of the user (2026-12-12): while the app reads its instruction texts the status
/// sheet's Synthesis stage tells it through the run line, with the time so far and no `usually` part.
void main() {
  setUpAll(loadPhoneFonts);

  // Twelve runs of 100 words that took 60 to 180 seconds: enough for the phone to say how long runs take.
  final history = [
    for (var i = 0; i < 12; i++)
      SynthesisRunRecord(
        modelFile: _model,
        words: 100,
        thoughts: 3,
        notes: 1,
        seconds: 60 + i * 10,
        foreground: true,
        at: DateTime(2026, 12, 1),
      ),
  ];

  for (final scale in [1.0, 1.3]) {
    testWidgets('tells the reading with the time so far and no usual time, at text scale $scale', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var now = _start;
      final container = ProviderContainer(overrides: [
        synthesisRunHistoryStoreProvider.overrideWithValue(InMemorySynthesisRunHistoryStore(history)),
        synthesisRunClockProvider.overrideWithValue(() => now),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const Scaffold(body: Padding(padding: EdgeInsets.all(16), child: SynthesisRunLine())),
        ),
      ));
      expect(find.byKey(const Key('synthesis_run_step')), findsNothing);

      container.read(synthesisProgressProvider.notifier).set(SynthesisProgress(
            step: SynthesisStep.readingInstructions,
            words: 0,
            modelFile: _model,
            startedAt: _start,
          ));
      for (var i = 0; i < 3; i++) {
        await tester.pump();
      }
      expect(tester.widget<Text>(find.byKey(const Key('synthesis_run_step'))).data, 'Reading the instructions for the first time');
      expect(tester.widget<Text>(find.byKey(const Key('synthesis_run_time'))).data, '0:00 so far');

      now = now.add(const Duration(seconds: 75));
      container.read(synthesisProgressProvider.notifier).set(SynthesisProgress(
            step: SynthesisStep.readingInstructions,
            words: 0,
            modelFile: _model,
            startedAt: _start,
            index: 4,
            total: 9,
          ));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.widget<Text>(find.byKey(const Key('synthesis_run_step'))).data, 'Reading the instructions for the first time');
      expect(tester.widget<Text>(find.byKey(const Key('synthesis_run_time'))).data, '1:15 so far');
      expect(tester.takeException(), isNull);

      container.read(synthesisProgressProvider.notifier).set(null);
      await tester.pump();
      expect(find.byKey(const Key('synthesis_run_step')), findsNothing);
    });
  }
}
