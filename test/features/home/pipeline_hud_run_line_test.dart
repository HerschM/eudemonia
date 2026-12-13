import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/home/presentation/pipeline_hud_modal.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/settings/system_telemetry_service.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_run_history.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_session_store.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_run_line.dart';

import '../../previews/preview_test_harness.dart' show loadPhoneFonts;

// Round 8, decision 12: the status sheet's Stage 2 line names the exact step and the time so far while
// a run works, instead of `Writing your notes` / `Rewriting N notes`. With no progress (a run asked
// for and not yet holding the model) everything is as it was (`pipeline_hud_modal_test.dart`).

const _mb = 1024 * 1024;
final _start = DateTime(2026, 12, 12, 9);

class _QuietLogger extends AppLogger {
  @override
  Future<void> info(String message) async {}

  @override
  Future<void> warning(String message) async {}

  @override
  Future<void> error(String message, {dynamic error, StackTrace? stackTrace}) async {}
}

class _Telemetry extends SystemTelemetryService {
  @override
  Future<SystemTelemetry?> read() async => const SystemTelemetry(appMemoryBytes: 40 * _mb);
}

SynthesisCluster _session(String id, {bool flagged = false}) => SynthesisCluster(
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
    );

SynthesisProgress _progress(SynthesisStep step, {int words = 100, int thoughts = 0, int index = 0, int total = 0}) =>
    SynthesisProgress(
      step: step,
      words: words,
      modelFile: 'qwen3-4b.gguf',
      startedAt: _start,
      thoughts: thoughts,
      index: index,
      total: total,
    );

SynthesisRunRecord _record(int seconds) => SynthesisRunRecord(
      modelFile: 'qwen3-4b.gguf',
      words: 100,
      thoughts: 3,
      notes: 1,
      seconds: seconds,
      foreground: true,
      at: DateTime(2026, 12, 1),
    );

void main() {
  // Text measures as on a phone: the test font is about 1.7 times wider and squeezes the rows.
  setUpAll(loadPhoneFonts);

  group('PipelineHudModal with a run line', () {
    Future<void> pump(
      WidgetTester tester, {
      int ready = 0,
      int rewriting = 0,
      bool synthesizing = false,
      Widget? runLine,
      double textScale = 1.0,
    }) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: PipelineHudModal(
            captureTranscribingCount: 0,
            synthesisReadyCount: ready,
            rewritingCount: rewriting,
            synthesizing: synthesizing,
            onSynthesizeNow: () {},
            memoryLine: 'Memory 40 MB',
            runLine: runLine,
          ),
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    const line = SynthesisRunLineView(step: 'Writing note 2 of 3', time: '1:10 so far · usually about 2 min');

    testWidgets('a run that works shows its step and time in place of "Writing your notes"', (tester) async {
      await pump(tester, synthesizing: true, runLine: line);
      expect(find.text('Writing note 2 of 3'), findsOneWidget);
      expect(find.text('1:10 so far · usually about 2 min'), findsOneWidget);
      expect(find.text('Writing your notes'), findsNothing);
    });

    testWidgets('a rewrite shows its step in place of "Rewriting N notes"', (tester) async {
      await pump(tester, synthesizing: true, rewriting: 2, runLine: line);
      expect(find.text('Writing note 2 of 3'), findsOneWidget);
      expect(find.text('Rewriting 2 notes'), findsNothing);
    });

    testWidgets('with thoughts still waiting their count stays and the run is told under it', (tester) async {
      await pump(tester, ready: 3, synthesizing: true, runLine: line);
      expect(find.text('3 thoughts ready for Synthesis'), findsOneWidget);
      expect(find.text('Writing note 2 of 3'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Writing note 2 of 3')).dy,
          greaterThan(tester.getBottomLeft(find.text('3 thoughts ready for Synthesis')).dy - 1));
      // The button keeps its busy label.
      expect(find.text('Synthesizing…'), findsOneWidget);
    });

    testWidgets('without a run line the stage says what it said before', (tester) async {
      await pump(tester, synthesizing: true);
      expect(find.text('Writing your notes'), findsOneWidget);
      await pump(tester, synthesizing: true, rewriting: 2);
      expect(find.text('Rewriting 2 notes'), findsOneWidget);
      await pump(tester, rewriting: 1);
      expect(find.text('1 note waiting to be rewritten'), findsOneWidget);
      await pump(tester);
      // TASK-163 (the user, 2026-12-14): a note's label reads #N-NN and the older words are gone.
      expect(find.text('All thoughts are in notes'), findsOneWidget);
    });

    testWidgets('a run line is never shown for a run that is not working', (tester) async {
      await pump(tester, rewriting: 1, runLine: line);
      expect(find.text('Writing note 2 of 3'), findsNothing);
      expect(find.text('1 note waiting to be rewritten'), findsOneWidget);
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('the longest step and time fit the tile at 360 dp, text scale $scale', (tester) async {
        await pump(
          tester,
          ready: 12,
          synthesizing: true,
          textScale: scale,
          runLine: const SynthesisRunLineView(
            step: 'Getting the writing model ready',
            time: '12:03 so far · usually 10 to 100 min',
          ),
        );
        expect(find.text('Getting the writing model ready'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('the live sheet', () {
    late ProviderContainer container;
    DateTime now = _start;

    Future<void> openSheet(
      WidgetTester tester, {
      List<SynthesisCluster> sessions = const [],
      List<SynthesisRunRecord> history = const [],
    }) async {
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      now = _start.add(const Duration(seconds: 70));
      container = ProviderContainer(overrides: [
        notesRepositoryProvider.overrideWithValue(NotesRepository()),
        synthesisRepositoryProvider.overrideWith(() => SynthesisRepository(sessions)),
        synthesisSessionStoreProvider.overrideWithValue(SynthesisSessionStore()),
        systemTelemetryServiceProvider.overrideWithValue(_Telemetry()),
        appLoggerProvider.overrideWithValue(_QuietLogger()),
        synthesisRunHistoryStoreProvider.overrideWithValue(InMemorySynthesisRunHistoryStore(history)),
        synthesisRunClockProvider.overrideWithValue(() => now),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => PipelineHudModal.show(context, onSynthesizeNow: () {}),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    Finder inSheet(Finder f) => find.descendant(of: find.byType(PipelineHudModal), matching: f);

    testWidgets('Stage 2 follows the run: nothing yet, the step with its time, then back', (tester) async {
      await openSheet(tester, history: [_record(110), _record(120), _record(130)]);
      expect(find.text('All thoughts are in notes'), findsOneWidget);

      // Asked for, not yet holding the model: no progress, so the line of before.
      container.read(synthesisRunningProvider.notifier).setRunning(true);
      await tester.pump();
      expect(find.text('Writing your notes'), findsOneWidget);
      expect(inSheet(find.byKey(const Key('synthesis_run_step'))), findsNothing);

      container.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.preparing));
      await tester.pump();
      expect(find.text('Writing your notes'), findsNothing);
      expect(tester.widget<Text>(inSheet(find.byKey(const Key('synthesis_run_step')))).data, 'Getting the writing model ready');
      expect(tester.widget<Text>(inSheet(find.byKey(const Key('synthesis_run_time')))).data, '1:10 so far');

      container.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.writing, index: 2, total: 3));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(tester.widget<Text>(inSheet(find.byKey(const Key('synthesis_run_step')))).data, 'Writing note 2 of 3');
      expect(tester.widget<Text>(inSheet(find.byKey(const Key('synthesis_run_time')))).data,
          '1:10 so far · usually about 2 min');

      // The time goes on while the sheet is open.
      now = now.add(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 5));
      expect(tester.widget<Text>(inSheet(find.byKey(const Key('synthesis_run_time')))).data,
          '1:15 so far · usually about 2 min');

      container.read(synthesisProgressProvider.notifier).set(null);
      container.read(synthesisRunningProvider.notifier).setRunning(false);
      await tester.pump();
      expect(inSheet(find.byKey(const Key('synthesis_run_step'))), findsNothing);
      expect(find.text('All thoughts are in notes'), findsOneWidget);
    });

    testWidgets('a rewrite with no new thoughts names the note being rewritten', (tester) async {
      await openSheet(tester, sessions: [_session('a', flagged: true), _session('b', flagged: true)]);
      expect(find.text('2 notes waiting to be rewritten'), findsOneWidget);

      container.read(synthesisRunningProvider.notifier).setRunning(true);
      await tester.pump();
      expect(find.text('Rewriting 2 notes'), findsOneWidget);

      container.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.rewriting, index: 1, total: 2));
      await tester.pump();
      expect(find.text('Rewriting 2 notes'), findsNothing);
      expect(tester.widget<Text>(inSheet(find.byKey(const Key('synthesis_run_step')))).data, 'Rewriting note 1 of 2');

      container.read(synthesisProgressProvider.notifier).set(null);
      container.read(synthesisRunningProvider.notifier).setRunning(false);
      await tester.pump();
    });

    testWidgets('with thoughts waiting the count stays and the step comes under it', (tester) async {
      await openSheet(tester);
      await container.read(notesRepositoryProvider).saveNote(Note(correctedText: 'Waiting'));
      container.read(notesRevisionProvider.notifier).bump();
      await tester.pumpAndSettle();
      expect(find.text('1 thought ready for Synthesis'), findsOneWidget);

      container.read(synthesisRunningProvider.notifier).setRunning(true);
      container.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.sorting, thoughts: 1));
      await tester.pump();
      expect(find.text('1 thought ready for Synthesis'), findsOneWidget);
      expect(tester.widget<Text>(inSheet(find.byKey(const Key('synthesis_run_step')))).data, 'Sorting 1 thought');
      expect(find.text('Synthesizing…'), findsOneWidget);

      container.read(synthesisProgressProvider.notifier).set(null);
      container.read(synthesisRunningProvider.notifier).setRunning(false);
      await tester.pump();
    });
  });
}
