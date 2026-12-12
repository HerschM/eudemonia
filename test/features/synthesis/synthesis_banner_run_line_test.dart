import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_run_history.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/presentation/notes_view_prefs.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_notices.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_run_line.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_screen.dart';

import '../../previews/preview_test_harness.dart' show loadPhoneFonts;
import 'notes_view_test_support.dart';

// Round 8, decision 12: while a run works, the Synthesis screen's banner tells its step and the time
// so far under its first line (`N thoughts ready for Synthesis`); the button keeps `Synthesizing…`.
// A run that only rewrites notes has no banner (the note's own row says `Rewriting…`).

final _start = DateTime(2026, 12, 12, 9);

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

Note _thought(String text) => Note(correctedText: text, rawText: text, state: ThoughtState.processed);

void main() {
  // Text measures as on a phone: the test font is about 1.7 times wider and squeezes the rows.
  setUpAll(loadPhoneFonts);

  group('PendingThoughtsBanner with a run line', () {
    Future<void> pump(WidgetTester tester, {Widget? runLine, double textScale = 1.0, bool busy = true}) async {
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
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: PendingThoughtsBanner(pendingThoughts: 2, busy: busy, onSynthesizeNow: () {}, runLine: runLine),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
    }

    const line = SynthesisRunLineView(step: 'Writing note 2 of 3', time: '1:10 so far · usually about 2 min');

    testWidgets('the step and the time are under the first line, aligned with it, and the button keeps its label',
        (tester) async {
      await pump(tester, runLine: line);
      final first = find.text('2 thoughts ready for Synthesis');
      expect(first, findsOneWidget);
      expect(find.text('Writing note 2 of 3'), findsOneWidget);
      expect(find.text('1:10 so far · usually about 2 min'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Writing note 2 of 3')).dy, greaterThanOrEqualTo(tester.getBottomLeft(first).dy));
      expect(tester.getTopLeft(find.text('Writing note 2 of 3')).dx, tester.getTopLeft(first).dx);
      expect(find.text('Synthesizing…'), findsOneWidget);
      expect(find.byKey(const Key('synthesize_now_banner_button')), findsOneWidget);
    });

    testWidgets('without a run line the banner is its first line and its button, as before', (tester) async {
      await pump(tester);
      expect(find.text('2 thoughts ready for Synthesis'), findsOneWidget);
      expect(find.byKey(const Key('synthesis_run_step')), findsNothing);
      expect(find.byKey(const Key('synthesize_now_banner_button')), findsOneWidget);
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('the longest lines fit the banner at 360 dp, text scale $scale', (tester) async {
        await pump(
          tester,
          textScale: scale,
          runLine: const SynthesisRunLineView(
            step: 'Getting the writing model ready',
            time: '12:03 so far · usually 10 to 100 min',
          ),
        );
        expect(find.text('Getting the writing model ready'), findsOneWidget);
        expect(find.byKey(const Key('synthesize_now_banner_button')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('the Synthesis screen during a run', () {
    late ProviderContainer container;
    DateTime now = _start;

    Future<void> pumpScreen(WidgetTester tester, List<Note> thoughts, {List<SynthesisRunRecord> history = const []}) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      now = _start.add(const Duration(seconds: 70));
      final repo = NotesRepository();
      for (final n in thoughts) {
        await repo.saveNote(n);
      }
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            notesRepositoryProvider.overrideWithValue(repo),
            notesViewPrefsStoreProvider.overrideWithValue(InMemoryNotesViewPrefsStore()),
            synthesisRepositoryProvider.overrideWith(() => SynthesisRepository(const <SynthesisCluster>[])),
            synthesisRunHistoryStoreProvider.overrideWithValue(InMemorySynthesisRunHistoryStore(history)),
            synthesisRunClockProvider.overrideWithValue(() => now),
          ],
          child: const MaterialApp(home: Scaffold(body: SynthesisScreen())),
        ),
      );
      await tester.pumpAndSettle();
      container = ProviderScope.containerOf(tester.element(find.byType(SynthesisScreen)));
    }

    Finder inBanner(Finder f) => find.descendant(of: find.byKey(const Key('pending_synthesis_batch_banner')), matching: f);

    testWidgets('the line appears under the banner\'s first line while a run works and goes when it ends', (tester) async {
      await pumpScreen(tester, [_thought('waiting')], history: [_record(110), _record(120), _record(130)]);
      expect(inBanner(find.byKey(const Key('synthesis_run_step'))), findsNothing);

      // Asked for, not yet holding the model: the button is busy, the banner has no line yet.
      container.read(synthesisRunningProvider.notifier).setRunning(true);
      await tester.pump();
      expect(inBanner(find.text('Synthesizing…')), findsOneWidget);
      expect(inBanner(find.byKey(const Key('synthesis_run_step'))), findsNothing);

      container.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.sorting, thoughts: 1));
      await tester.pump();
      expect(tester.widget<Text>(inBanner(find.byKey(const Key('synthesis_run_step')))).data, 'Sorting 1 thought');
      expect(tester.widget<Text>(inBanner(find.byKey(const Key('synthesis_run_time')))).data, '1:10 so far');
      expect(find.text('1 thought ready for Synthesis'), findsOneWidget);
      expect(inBanner(find.text('Synthesizing…')), findsOneWidget);

      container.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.writing, index: 1, total: 1));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(tester.widget<Text>(inBanner(find.byKey(const Key('synthesis_run_step')))).data, 'Writing your note');
      expect(tester.widget<Text>(inBanner(find.byKey(const Key('synthesis_run_time')))).data,
          '1:10 so far · usually about 2 min');

      container.read(synthesisProgressProvider.notifier).set(null);
      container.read(synthesisRunningProvider.notifier).setRunning(false);
      await tester.pump();
      expect(find.byKey(const Key('synthesis_run_step')), findsNothing);
      expect(inBanner(find.text('Synthesize Now')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a run that only rewrites notes has no banner and no line on the screen', (tester) async {
      await pumpScreen(tester, const []);
      expect(find.byKey(const Key('pending_synthesis_batch_banner')), findsNothing);

      container.read(synthesisRunningProvider.notifier).setRunning(true);
      container.read(synthesisProgressProvider.notifier).set(_progress(SynthesisStep.rewriting, index: 1, total: 1));
      await tester.pump();
      expect(find.byKey(const Key('pending_synthesis_batch_banner')), findsNothing);
      expect(find.byKey(const Key('synthesis_run_step')), findsNothing);

      container.read(synthesisProgressProvider.notifier).set(null);
      container.read(synthesisRunningProvider.notifier).setRunning(false);
      await tester.pump();
    });
  });
}
