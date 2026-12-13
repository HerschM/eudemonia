import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eudaemonia/features/home/presentation/main_navigation_shell.dart';
import 'package:eudaemonia/features/home/presentation/pipeline_hud_modal.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_run_history.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import '../../previews/preview_entries.dart';
import '../../previews/preview_world.dart';
import '../../previews/synthesis_preview_data.dart';
import 'preview_test_harness.dart';

/// A Synthesis run seen in the previews (Round 8, decision 12): the step, the time so far and what
/// this phone has learned of how long runs take, on the production banner and the production status
/// sheet. The learned part comes from invented earlier runs in an in-memory history.
void main() {
  setUpAll(loadPhoneFonts);

  final banner = find.byKey(const Key('pending_synthesis_batch_banner'));
  Finder inBanner(Finder f) => find.descendant(of: banner, matching: f);
  Finder inSheet(Finder f) => find.descendant(of: find.byType(PipelineHudModal), matching: f);
  String text(WidgetTester tester, Finder f) => tester.widget<Text>(f).data!;

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('top_ai_pipeline_pill')));
    await settle(tester, const Duration(milliseconds: 600));
  }

  group('the invented earlier runs', () {
    test('are a dozen runs of the preview\'s writing model, in the past, that give a range', () {
      final runs = SynthesisPreviewData.runHistory();
      expect(runs, hasLength(greaterThanOrEqualTo(12)));
      expect(runs.map((r) => r.modelFile).toSet(), {SynthesisModelProfile.qwen3_4b.modelFileName});
      expect(runs.every((r) => r.at.isBefore(DateTime.now())), isTrue);
      expect(runs.every((r) => r.seconds > 0 && r.words > 0 && r.notes > 0), isTrue);

      final estimate = estimateRun(
        history: runs,
        modelFile: SynthesisModelProfile.qwen3_4b.modelFileName,
        words: PreviewFrozenRun.words,
        foreground: true,
      );
      expect(estimate, isNotNull);
      expect(estimate!.lowSeconds, isNotNull, reason: 'ten runs back a range');
      expect(estimate.highSeconds, isNotNull);
    });

    testWidgets('are the history of the world, in memory, and nothing is written to shared preferences', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final container = await tester.runAsync(() => PreviewWorld.create(PreviewWorldSpec.populated()));
      addTearDown(() => container!.dispose());
      final store = container!.read(synthesisRunHistoryStoreProvider);
      expect(store, isA<InMemorySynthesisRunHistoryStore>());
      expect(await tester.runAsync(store.read), hasLength(greaterThanOrEqualTo(12)));
      expect((await tester.runAsync(SharedPreferences.getInstance))!.getKeys(), isEmpty);
    });

    testWidgets('a phone with nothing on it has none (a fresh install has not run Synthesis)', (tester) async {
      final container = await tester.runAsync(() => PreviewWorld.create(PreviewWorldSpec.firstLaunch));
      addTearDown(() => container!.dispose());
      expect(await tester.runAsync(container!.read(synthesisRunHistoryStoreProvider).read), isEmpty);
    });
  });

  group('the entry with a run frozen at Writing note 2 of 3', () {
    testWidgets('is the first entry after the app, and starts as a run that holds the model', (tester) async {
      expect(PreviewEntries.production.map((e) => e.id).take(2), [PreviewEntries.appId, PreviewEntries.synthesisRunId]);
      expect(PreviewEntries.byId(PreviewEntries.synthesisRunId).label, contains('Writing note 2 of 3'));

      await pumpPreview(tester, entry: PreviewEntries.synthesisRunId);
      final container = ProviderScope.containerOf(tester.element(find.byType(MainNavigationShell)));
      expect(container.read(synthesisRunningProvider), isTrue);
      final progress = container.read(synthesisProgressProvider)!;
      expect((progress.step, progress.index, progress.total), (SynthesisStep.writing, 2, 3));
      expect(progress.modelFile, SynthesisModelProfile.qwen3_4b.modelFileName);
      await leavePreview(tester);
    });

    testWidgets('the Synthesis banner tells the step, the time and what runs usually take, and the button is busy',
        (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.synthesisRunId);
      expect(banner, findsOneWidget);
      expect(text(tester, inBanner(find.byKey(const Key('synthesis_run_step')))), 'Writing note 2 of 3');
      expect(text(tester, inBanner(find.byKey(const Key('synthesis_run_time')))),
          matches(RegExp(r'^1:10 so far · usually \d+ to \d+ min$')));
      expect(inBanner(find.text('Synthesizing…')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('the frozen run stays where it is: the time does not move', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.synthesisRunId);
      final before = text(tester, inBanner(find.byKey(const Key('synthesis_run_time'))));
      await settle(tester, const Duration(seconds: 5));
      expect(text(tester, inBanner(find.byKey(const Key('synthesis_run_time')))), before);
      expect(text(tester, inBanner(find.byKey(const Key('synthesis_run_step')))), 'Writing note 2 of 3');
      await leavePreview(tester);
    });

    testWidgets('the status sheet tells it in Stage 2, in place of "Writing your notes", on a 360 dp phone', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.synthesisRunId);
      await openSheet(tester);
      expect(find.byType(PipelineHudModal), findsOneWidget);
      expect(text(tester, inSheet(find.byKey(const Key('synthesis_run_step')))), 'Writing note 2 of 3');
      expect(text(tester, inSheet(find.byKey(const Key('synthesis_run_time')))),
          matches(RegExp(r'^1:10 so far · usually \d+ to \d+ min$')));
      expect(find.text('Writing your notes'), findsNothing);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });
  });

  group('a run in the app entry, as the pretend run goes', () {
    testWidgets('the step follows the run, the line goes when it ends, and the new note is written', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await pumpPreview(tester);
      expect(find.byKey(const Key('synthesis_run_step')), findsNothing);

      await tester.tap(find.byKey(const Key('synthesize_now_banner_button')));
      await tester.pump();
      await settle(tester, const Duration(milliseconds: 300));
      expect(text(tester, inBanner(find.byKey(const Key('synthesis_run_step')))), 'Getting the writing model ready');
      expect(text(tester, inBanner(find.byKey(const Key('synthesis_run_time')))), matches(RegExp(r'^0:0\d so far$')),
          reason: 'the words of the run are not known before the first write');

      await settle(tester, const Duration(milliseconds: 600));
      expect(text(tester, inBanner(find.byKey(const Key('synthesis_run_step')))), 'Sorting 2 thoughts');

      await settle(tester, const Duration(milliseconds: 600));
      expect(text(tester, inBanner(find.byKey(const Key('synthesis_run_step')))), 'Writing your note');
      expect(text(tester, inBanner(find.byKey(const Key('synthesis_run_time')))), contains('usually'));

      await settle(tester, const Duration(milliseconds: 700));
      expect(text(tester, inBanner(find.byKey(const Key('synthesis_run_step')))), 'Rewriting your note');

      await settle(tester, const Duration(milliseconds: 700));
      expect(find.byKey(const Key('synthesis_run_step')), findsNothing);
      expect(banner, findsNothing);
      // TASK-163 (the user, 2026-12-14): a note's label reads #N-NN and the older words are gone.
      expect(find.text('#N-07'), findsOneWidget, reason: 'the two waiting thoughts became the next note of today');
      expect(tester.takeException(), isNull);

      expect((await tester.runAsync(SharedPreferences.getInstance))!.getKeys(), isEmpty);
      await leavePreview(tester);
    });

    testWidgets('leaving the preview in the middle of a run leaves no timer behind', (tester) async {
      await pumpPreview(tester);
      await tester.tap(find.byKey(const Key('synthesize_now_banner_button')));
      await tester.pump();
      await settle(tester, const Duration(milliseconds: 900));
      expect(find.byKey(const Key('synthesis_run_step')), findsOneWidget);
      await leavePreview(tester);
    });
  });
}
