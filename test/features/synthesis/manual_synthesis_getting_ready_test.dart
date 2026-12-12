import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/presentation/manual_synthesis.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_texts.dart';

/// Round 8, answer r8-07 of the user (2026-12-12), follow-up: asked for a Synthesis while the app reads its
/// instruction texts, the app says what is going on instead of "Synthesis is already running.".
const String _gettingReady = 'Eudae is getting ready for your first notes. Try again in a minute or two.';

/// Starts nothing: a run asked for while one is going never reaches the runner.
class _Runner implements SynthesisRunner {
  int runs = 0;

  @override
  Future<SynthesisRunResult> run({required bool manual}) async {
    runs++;
    return SynthesisRunResult.completed;
  }

  @override
  bool get isRunning => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

SynthesisProgress _progress(SynthesisStep step) => SynthesisProgress(
      step: step,
      words: 0,
      modelFile: 'qwen3-4b.gguf',
      startedAt: DateTime(2026, 12, 12, 9),
    );

void main() {
  late ProviderContainer container;
  late _Runner runner;

  Future<void> pump(WidgetTester tester) async {
    runner = _Runner();
    container = ProviderContainer(overrides: [
      notesRepositoryProvider.overrideWithValue(NotesRepository()),
      synthesisRunnerProvider.overrideWithValue(runner),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              key: const Key('start'),
              onPressed: () => startManualSynthesis(context),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    ));
  }

  Future<void> start(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('start')));
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
  }

  test('the text is the one the user was given', () {
    expect(synthesisGettingReadyMessage, _gettingReady);
  });

  testWidgets('while the app reads its instruction texts, says it is getting ready and starts nothing', (tester) async {
    await pump(tester);
    container.read(synthesisRunningProvider.notifier).setRunning(true);
    container.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.readingInstructions));

    await start(tester);

    expect(find.text(_gettingReady), findsOneWidget);
    expect(find.text('Synthesis is already running.'), findsNothing);
    expect(runner.runs, 0);
  });

  testWidgets('says the same while the model loads for the reading (no text counted yet)', (tester) async {
    await pump(tester);
    container.read(synthesisRunningProvider.notifier).setRunning(true);
    container.read(synthesisProgressProvider.notifier).set(SynthesisProgress(
          step: SynthesisStep.readingInstructions,
          words: 0,
          modelFile: 'qwen3-4b.gguf',
          startedAt: DateTime(2026, 12, 12, 9),
        ));

    await start(tester);

    expect(find.text(_gettingReady), findsOneWidget);
  });

  testWidgets('and while it counts the texts it reads', (tester) async {
    await pump(tester);
    container.read(synthesisRunningProvider.notifier).setRunning(true);
    container.read(synthesisProgressProvider.notifier).set(SynthesisProgress(
          step: SynthesisStep.readingInstructions,
          words: 0,
          modelFile: 'qwen3-4b.gguf',
          startedAt: DateTime(2026, 12, 12, 9),
          index: 4,
          total: 9,
        ));

    await start(tester);

    expect(find.text(_gettingReady), findsOneWidget);
  });

  for (final step in [SynthesisStep.preparing, SynthesisStep.sorting, SynthesisStep.writing, SynthesisStep.rewriting]) {
    testWidgets('a Synthesis run in its step ${step.name} still answers that Synthesis is already running', (tester) async {
      await pump(tester);
      container.read(synthesisRunningProvider.notifier).setRunning(true);
      container.read(synthesisProgressProvider.notifier).set(_progress(step));

      await start(tester);

      expect(find.text('Synthesis is already running.'), findsOneWidget);
      expect(find.text(_gettingReady), findsNothing);
      expect(runner.runs, 0);
    });
  }

  testWidgets('a run just asked for, with nothing published yet, still answers that Synthesis is already running',
      (tester) async {
    await pump(tester);
    container.read(synthesisStartingProvider.notifier).setStarting(true);

    await start(tester);

    expect(find.text('Synthesis is already running.'), findsOneWidget);
    expect(find.text(_gettingReady), findsNothing);
  });
}
