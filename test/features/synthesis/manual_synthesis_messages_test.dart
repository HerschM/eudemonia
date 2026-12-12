import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/capture/capture_status_request.dart';
import 'package:eudaemonia/features/capture/presentation/capture_view_filter.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/failed_synthesis_thoughts.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/presentation/manual_synthesis.dart';

// Round 8, decision 2 (the user's review of 2026-12-12: "there should not be a persistent error message
// always which cannot be dismissed. It's just occupying the screen space"): what is left of the message
// about thoughts Synthesis could not write is the last word of the manual run that failed them, a message
// that goes by itself, with a way to see them.

/// Does what a run does to the thoughts, then ends as told.
class _Runner implements SynthesisRunner {
  final Future<SynthesisRunResult> Function() body;
  int runs = 0;

  _Runner(this.body);

  @override
  Future<SynthesisRunResult> run({required bool manual}) {
    expect(manual, isTrue);
    runs++;
    return body();
  }

  @override
  bool get isRunning => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

Note _thought(String text, {String? reason}) =>
    Note(rawText: text, correctedText: text, failureReason: reason, createdAt: DateTime(2026, 12, 12, 9));

void main() {
  late ProviderContainer container;
  // No change signal: the count read after the run must be read fresh, not taken from what was cached.
  late NotesRepository repo;

  Future<void> pump(
    WidgetTester tester, {
    required Future<SynthesisRunResult> Function() body,
    List<Note> notes = const [],
    bool warmCount = true,
  }) async {
    repo = NotesRepository();
    for (final n in notes) {
      await repo.saveNote(n);
    }
    final runner = _Runner(body);
    container = ProviderContainer(overrides: [
      notesRepositoryProvider.overrideWithValue(repo),
      synthesisRunnerProvider.overrideWithValue(runner),
    ]);
    addTearDown(container.dispose);
    if (warmCount) await container.read(failedSynthesisThoughtsCountProvider.future);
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

  /// Marks the [count] first waiting thoughts failed, as the end of a run does.
  Future<void> failThoughts(int count, {String reason = synthesisFailureReply}) async {
    var left = count;
    for (final n in await repo.getAllNotes()) {
      if (left == 0) break;
      if (!isWaitingForSynthesis(n)) continue;
      n.failureReason = reason;
      await repo.saveNote(n);
      left--;
    }
  }

  Future<void> start(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('start')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  group('the last word of a manual run that completed', () {
    testWidgets('one more thought could not be written: says so, with View', (tester) async {
      await pump(tester, notes: [_thought('a'), _thought('b')], body: () async {
        await failThoughts(1);
        return SynthesisRunResult.completed;
      });

      await start(tester);

      expect(find.text('Synthesis finished. 1 thought could not be written.'), findsOneWidget);
      expect(find.text('View'), findsOneWidget);
      expect(find.text('Synthesis finished.'), findsNothing);
      await unmount(tester);
    });

    testWidgets('several more: the plural, with how many', (tester) async {
      await pump(tester, notes: [_thought('a'), _thought('b'), _thought('c')], body: () async {
        await failThoughts(3);
        return SynthesisRunResult.completed;
      });

      await start(tester);

      expect(find.text('Synthesis finished. 3 thoughts could not be written.'), findsOneWidget);
      expect(find.text('View'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('counts what this run failed, not the thoughts that had failed before', (tester) async {
      await pump(
        tester,
        notes: [_thought('old', reason: synthesisFailureStopped), _thought('older', reason: synthesisFailureReply), _thought('a')],
        body: () async {
          await failThoughts(1);
          return SynthesisRunResult.completed;
        },
      );

      await start(tester);

      expect(find.text('Synthesis finished. 1 thought could not be written.'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('the count is read fresh after the run, whatever was cached before it', (tester) async {
      // The count is read (and cached) before the run; the repository gives no change signal.
      await pump(tester, notes: [_thought('a')], warmCount: true, body: () async {
        expect(await container.read(failedSynthesisThoughtsCountProvider.future), 0);
        await failThoughts(1);
        return SynthesisRunResult.completed;
      });

      await start(tester);

      expect(find.text('Synthesis finished. 1 thought could not be written.'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('View opens the Capture view under Failed', (tester) async {
      await pump(tester, notes: [_thought('a')], body: () async {
        await failThoughts(1);
        return SynthesisRunResult.completed;
      });
      await start(tester);
      expect(container.read(captureStatusRequestProvider), isNull);

      await tester.tap(find.text('View'));
      await tester.pump();

      expect(container.read(captureStatusRequestProvider), CaptureStatusFilter.failed);
      await unmount(tester);
    });

    testWidgets('no thought failed: the message stays Synthesis finished., without View', (tester) async {
      await pump(tester, notes: [_thought('a')], body: () async => SynthesisRunResult.completed);

      await start(tester);

      expect(find.text('Synthesis finished.'), findsOneWidget);
      expect(find.text('View'), findsNothing);
      await unmount(tester);
    });

    testWidgets('thoughts failed before and none now: the message stays Synthesis finished.', (tester) async {
      await pump(
        tester,
        notes: [_thought('old', reason: synthesisFailureReply), _thought('a')],
        body: () async => SynthesisRunResult.completed,
      );

      await start(tester);

      expect(find.text('Synthesis finished.'), findsOneWidget);
      expect(find.text('View'), findsNothing);
      await unmount(tester);
    });

    testWidgets('a run that wrote thoughts and failed none stays Synthesis finished.', (tester) async {
      await pump(
        tester,
        notes: [_thought('old', reason: synthesisFailureReply), _thought('a')],
        body: () async {
          // The failed one is retried by the user meanwhile: fewer failed thoughts than before.
          final old = (await repo.getAllNotes()).firstWhere((n) => n.rawText == 'old');
          old.failureReason = null;
          await repo.saveNote(old);
          return SynthesisRunResult.completed;
        },
      );

      await start(tester);

      expect(find.text('Synthesis finished.'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('the other messages stay as they were', () {
    final cases = <SynthesisRunResult, String>{
      SynthesisRunResult.nothingToDo: 'Nothing to synthesize.',
      SynthesisRunResult.busy: 'Capture is busy. Try again in a moment.',
      SynthesisRunResult.failed: 'Synthesis could not start.',
      SynthesisRunResult.noModel: 'Choose a writing model first',
    };
    for (final entry in cases.entries) {
      testWidgets('${entry.key.name}: ${entry.value}', (tester) async {
        await pump(tester, notes: [_thought('a')], body: () async => entry.key);

        await start(tester);

        expect(find.text(entry.value), findsOneWidget);
        expect(find.text('View'), findsNothing);
        await unmount(tester);
      });
    }

    testWidgets('a preempted run says Synthesis finished., even if it failed a thought', (tester) async {
      await pump(tester, notes: [_thought('a')], body: () async {
        await failThoughts(1);
        return SynthesisRunResult.preempted;
      });

      await start(tester);

      expect(find.text('Synthesis finished.'), findsOneWidget);
      expect(find.text('View'), findsNothing);
      await unmount(tester);
    });

    testWidgets('a run already going is told so, and starts nothing', (tester) async {
      await pump(tester, notes: [_thought('a')], body: () async => SynthesisRunResult.completed);
      container.read(synthesisStartingProvider.notifier).setStarting(true);

      await start(tester);

      expect(find.text('Synthesis is already running.'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('a run that holds the model, as the real one does', () {
    // The real runner turns the running flag on once it holds the model, and the first message is
    // "Synthesis started."; the run itself ends minutes later.
    late Completer<void> end;

    Future<SynthesisRunResult> realRun({int failing = 0, SynthesisRunResult result = SynthesisRunResult.completed}) async {
      container.read(synthesisRunningProvider.notifier).setRunning(true);
      await end.future;
      await failThoughts(failing);
      container.read(synthesisRunningProvider.notifier).setRunning(false);
      return result;
    }

    testWidgets('says Synthesis started., and when it ends with thoughts it could not write, says so', (tester) async {
      end = Completer<void>();
      await pump(tester, notes: [_thought('a'), _thought('b')], body: () => realRun(failing: 2));

      await start(tester);
      expect(find.text('Synthesis started.'), findsOneWidget);
      expect(find.textContaining('could not be written'), findsNothing);

      end.complete();
      await tester.pump();
      // The first message goes by itself, then the last word slides in.
      await tester.pump(const Duration(seconds: 3));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }

      expect(find.text('Synthesis finished. 2 thoughts could not be written.'), findsOneWidget);
      expect(find.text('View'), findsOneWidget);
      await tester.tap(find.text('View'));
      await tester.pump();
      expect(container.read(captureStatusRequestProvider), CaptureStatusFilter.failed);
      await unmount(tester);
    });

    testWidgets('and when it ends with every thought written, adds no message', (tester) async {
      end = Completer<void>();
      await pump(tester, notes: [_thought('a')], body: () => realRun());

      await start(tester);
      expect(find.text('Synthesis started.'), findsOneWidget);
      end.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.textContaining('Synthesis finished'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      await unmount(tester);
    });

    testWidgets('and when it ends preempted or failed, adds no message either', (tester) async {
      for (final result in [SynthesisRunResult.preempted, SynthesisRunResult.failed]) {
        end = Completer<void>();
        await pump(tester, notes: [_thought('a')], body: () => realRun(failing: 1, result: result));

        await start(tester);
        expect(find.text('Synthesis started.'), findsOneWidget, reason: result.name);
        end.complete();
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.textContaining('could not be written'), findsNothing, reason: result.name);
        await unmount(tester);
      }
    });

    testWidgets('and the screen is gone when it ends: nothing is shown and nothing breaks', (tester) async {
      end = Completer<void>();
      await pump(tester, notes: [_thought('a')], body: () => realRun(failing: 1));
      await start(tester);

      await tester.pumpWidget(const SizedBox());
      end.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      expect(tester.takeException(), isNull);
    });
  });
}
