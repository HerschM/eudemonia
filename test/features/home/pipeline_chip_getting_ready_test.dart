import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/home/application/pipeline_status.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_session_store.dart';

import 'shell_test_harness.dart';

/// Round 8, answer r8-07 of the user (2026-12-12), follow-up: the two minutes in which the app reads its
/// instruction texts are named for what they are. The chip says `Getting ready`, not `Synthesizing`; its
/// symbol is the turning spark of a run all the same.
class _QuietLogger extends AppLogger {
  @override
  Future<void> info(String message) async {}

  @override
  Future<void> warning(String message) async {}

  @override
  Future<void> error(String message, {dynamic error, StackTrace? stackTrace}) async {}
}

SynthesisProgress _progress(SynthesisStep step) => SynthesisProgress(
      step: step,
      words: 0,
      modelFile: 'qwen3-4b.gguf',
      startedAt: DateTime(2026, 12, 12, 9),
    );

void main() {
  setUp(mockShellChannels);
  tearDown(unmockShellChannels);

  final shell = ShellHarness();
  final chipCircle = find.byKey(const Key('top_ai_pipeline_circle'));
  final chipFinder = find.byKey(const Key('top_ai_pipeline_pill'));

  group('PipelineStatus', () {
    test('has the reading of the instruction texts as one more thing a run can be; it is part of its equality', () {
      expect(const PipelineStatus().gettingReady, isFalse);
      expect(const PipelineStatus(synthesizing: true, gettingReady: true), const PipelineStatus(synthesizing: true, gettingReady: true));
      expect(const PipelineStatus(synthesizing: true, gettingReady: true), isNot(const PipelineStatus(synthesizing: true)));
      expect(const PipelineStatus(synthesizing: true, gettingReady: true).hashCode,
          isNot(const PipelineStatus(synthesizing: true).hashCode));
    });

    test('pipelineStatusProvider says it only while the published step is the reading of the instruction texts', () async {
      final container = ProviderContainer(overrides: [
        notesRepositoryProvider.overrideWithValue(NotesRepository()),
        synthesisSessionStoreProvider.overrideWithValue(SynthesisSessionStore()),
        appLoggerProvider.overrideWithValue(_QuietLogger()),
      ]);
      addTearDown(container.dispose);
      container.listen(pipelineStatusProvider, (_, _) {});
      await container.read(synthesisRepositoryProvider.notifier).hydrated;
      expect(container.read(pipelineStatusProvider).gettingReady, isFalse);

      container.read(synthesisRunningProvider.notifier).setRunning(true);
      for (final step in [SynthesisStep.preparing, SynthesisStep.sorting, SynthesisStep.writing, SynthesisStep.rewriting]) {
        container.read(synthesisProgressProvider.notifier).set(_progress(step));
        final status = container.read(pipelineStatusProvider);
        expect(status.synthesizing, isTrue, reason: step.name);
        expect(status.gettingReady, isFalse, reason: step.name);
      }

      container.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.readingInstructions));
      var status = container.read(pipelineStatusProvider);
      expect(status.synthesizing, isTrue, reason: 'a reading holds the model like a run');
      expect(status.gettingReady, isTrue);

      container.read(synthesisProgressProvider.notifier).set(null);
      container.read(synthesisRunningProvider.notifier).setRunning(false);
      status = container.read(pipelineStatusProvider);
      expect(status.synthesizing, isFalse);
      expect(status.gettingReady, isFalse);
    });
  });

  testWidgets('the chip says Getting ready in its tooltip and to a screen reader, never Synthesizing', (tester) async {
    final semantics = tester.ensureSemantics();
    await shell.pump(tester, status: const PipelineStatus(synthesizing: true, gettingReady: true));

    expect(find.byTooltip('Getting ready'), findsOneWidget);
    expect(find.byTooltip('Synthesizing'), findsNothing);
    expect(find.bySemanticsLabel('Getting ready'), findsOneWidget);
    expect(find.bySemanticsLabel('Synthesizing'), findsNothing);
    semantics.dispose();
  });

  testWidgets('the symbol stays the turning spark of a run, in the same place and size', (tester) async {
    await shell.pump(tester, status: const PipelineStatus(synthesizing: true));
    final running = (tester.getRect(chipFinder), tester.getRect(chipCircle));

    await shell.pump(tester, status: const PipelineStatus(synthesizing: true, gettingReady: true));

    expect(find.descendant(of: chipCircle, matching: find.byKey(const Key('thinking_spark'))), findsOneWidget);
    expect(find.byKey(const Key('top_ai_pipeline_idle_spark')), findsNothing);
    expect(tester.hasRunningAnimations, isTrue, reason: 'the spark turns');
    final turning = tester.widget<Transform>(find.byKey(const Key('thinking_spark_rotation'))).transform;
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<Transform>(find.byKey(const Key('thinking_spark_rotation'))).transform, isNot(turning));
    expect(find.descendant(of: chipCircle, matching: find.byType(Text)), findsNothing);
    expect((tester.getRect(chipFinder), tester.getRect(chipCircle)), running);
  });

  testWidgets('a run of Synthesis is still Synthesizing', (tester) async {
    await shell.pump(tester, status: const PipelineStatus(synthesizing: true));

    expect(find.byTooltip('Synthesizing'), findsOneWidget);
    expect(find.byTooltip('Getting ready'), findsNothing);
  });

  testWidgets('the app\'s own state: Getting ready while the reading works, Synthesizing for a run, and back to In sync',
      (tester) async {
    await shell.pump(tester);
    expect(find.byTooltip('In sync'), findsOneWidget);

    shell.container.read(synthesisRunningProvider.notifier).setRunning(true);
    shell.container.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.readingInstructions));
    await tester.pump();
    expect(find.byTooltip('Getting ready'), findsOneWidget);

    shell.container.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.writing));
    await tester.pump();
    expect(find.byTooltip('Synthesizing'), findsOneWidget);
    expect(find.byTooltip('Getting ready'), findsNothing);

    shell.container.read(synthesisProgressProvider.notifier).set(null);
    shell.container.read(synthesisRunningProvider.notifier).setRunning(false);
    await tester.pump();
    expect(find.byTooltip('In sync'), findsOneWidget);
  });
}
