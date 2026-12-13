import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/hints/application/tips_tour.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/hints/presentation/connected_hint_bubble.dart';
import 'package:eudaemonia/features/hints/presentation/tips_screen.dart';
import 'package:eudaemonia/features/hints/presentation/tour_hint_bubble.dart';
import 'package:eudaemonia/features/home/presentation/main_navigation_shell.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/settings/presentation/folder_editor_sheet.dart';
import '../../previews/preview_entries.dart';
import 'preview_test_harness.dart';

/// The `hints` entry of the previews (Round 8, decision 10 of the user): the app of a user who has just
/// begun, every hint at its moment, the next after the one before was dismissed. Every other entry is the
/// app of a user who has seen them all.
void main() {
  setUpAll(loadPhoneFonts);

  Finder bubble(Hint hint) => find.byKey(ConnectedHintBubble.keyOf(hint));

  Future<void> openTab(WidgetTester tester, String title) async {
    await tester.tap(find.descendant(of: find.byType(TabBar), matching: find.textContaining(title)));
    await settle(tester, const Duration(milliseconds: 600));
  }

  /// The screen is shown again: the user goes to Capture and comes back.
  Future<void> revisit(WidgetTester tester) async {
    // TASK-160 (the user, 2026-12-13, point 3): the screens are named Thoughts and Notes.
    await openTab(tester, 'Thoughts');
    await openTab(tester, 'Notes');
  }

  Future<void> dismiss(WidgetTester tester, Hint hint) async {
    expect(bubble(hint), findsOneWidget, reason: '${hint.id} is the one shown');
    await tester.tap(bubble(hint));
    await settle(tester, const Duration(milliseconds: 400));
    expect(bubble(hint), findsNothing, reason: '${hint.id} is gone');
  }

  void expectOnly(Hint? hint) {
    for (final h in Hint.values) {
      expect(bubble(h), h == hint ? findsOneWidget : findsNothing, reason: h.id);
    }
  }

  group('the default entry', () {
    testWidgets('is the app of a user who has seen every hint: Capture and Synthesis show none', (tester) async {
      await pumpPreview(tester);
      expectOnly(null);
      await openTab(tester, 'Thoughts');
      expectOnly(null);
      await leavePreview(tester);
    });
  });

  group('the hints entry', () {
    testWidgets('opens on Capture, with the hint of the first thought under the newest thought', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.hintsId, size: const Size(360, 780));
      expectOnly(Hint.firstThought);
      expect(find.textContaining('This is what you said, word for word.'), findsOneWidget);
      // The newest thought is the typed one of 09:32; the bubble is directly under its card.
      final card = tester.getRect(find.textContaining('Send the updated programme').first);
      final hint = tester.getRect(bubble(Hint.firstThought));
      expect(hint.top, greaterThan(card.bottom));
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    // Round 8, answers r8-06 and r8-03 (user, 2026-12-12): the entry reports two thoughts that waited for the app,
    // so the hint about the app having been closed comes after the first thought's, on the next visit of Capture.
    testWidgets('then, when Capture is shown again, the hint about the app having been closed', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.hintsId, size: const Size(360, 780));
      expectOnly(Hint.firstThought);
      await dismiss(tester, Hint.firstThought);
      expectOnly(null);

      await openTab(tester, 'Notes');
      await openTab(tester, 'Thoughts');
      expectOnly(Hint.appWasClosed);
      expect(
        find.text(
            'Eudae writes notes while it stays in your recent apps. If you swipe it away, or Android closes it, that pauses until you open it again.'),
        findsOneWidget,
      );
      final card = tester.getRect(find.textContaining('Send the updated programme').first);
      expect(tester.getTopLeft(bubble(Hint.appWasClosed)).dy, greaterThan(card.bottom));
      await dismiss(tester, Hint.appWasClosed);
      expectOnly(null);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('then Synthesis: the automatic one under the banner, nothing more until a note exists', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.hintsId, size: const Size(360, 780));
      await dismiss(tester, Hint.firstThought);
      expectOnly(null);

      await openTab(tester, 'Notes');
      expectOnly(Hint.automaticSynthesis);
      expect(
        find.text('Eudae turns thoughts into notes on its own: after 3 thoughts, or 15 minutes after the last one. Change this in Settings.'),
        findsOneWidget,
      );
      expect(tester.getTopLeft(bubble(Hint.automaticSynthesis)).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(find.byKey(const Key('pending_synthesis_batch_banner'))).dy));
      await dismiss(tester, Hint.automaticSynthesis);
      expectOnly(null);
      await leavePreview(tester);
    });

    testWidgets('a note is written, and the hints follow, one each visit of the screen', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.hintsId, size: const Size(360, 780));
      await dismiss(tester, Hint.firstThought);
      await openTab(tester, 'Notes');
      await dismiss(tester, Hint.automaticSynthesis);

      await tester.tap(find.byKey(const Key('synthesize_now_banner_button')));
      await settle(tester, const Duration(milliseconds: 4000));
      expect(find.byKey(const Key('pending_synthesis_batch_banner')), findsNothing);

      // A hint was dismissed on this visit of the screen: the one of the first note waits for the next.
      expectOnly(null);
      await revisit(tester);

      // The first note, with its own label; its hint is under its card.
      expectOnly(Hint.firstNote);
      expect(find.textContaining('From 2 thoughts shows what you said'), findsOneWidget);
      await dismiss(tester, Hint.firstNote);
      expectOnly(null);

      // Edit has more, above the notes, the next time the screen is shown.
      await revisit(tester);
      expectOnly(Hint.editHasMore);
      await dismiss(tester, Hint.editHasMore);

      // Nothing about Edit, merging or a move is due yet: the dot of the note not read yet is.
      await revisit(tester);
      expectOnly(Hint.unreadDot);
      await dismiss(tester, Hint.unreadDot);

      // The line about work, last, above the notes.
      await revisit(tester);
      expectOnly(Hint.workLine);
      await tester.tap(find.byKey(ConnectedHintBubble.workLineNotNowKey));
      await settle(tester, const Duration(milliseconds: 400));
      expectOnly(null);
      await revisit(tester);
      expectOnly(null);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('a second note brings the hint about merging, above the notes', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.hintsId, size: const Size(360, 780));
      await dismiss(tester, Hint.firstThought);
      await openTab(tester, 'Notes');
      await dismiss(tester, Hint.automaticSynthesis);
      await tester.tap(find.byKey(const Key('synthesize_now_banner_button')));
      await settle(tester, const Duration(milliseconds: 4000));
      await revisit(tester);
      await dismiss(tester, Hint.firstNote);
      await revisit(tester);
      await dismiss(tester, Hint.editHasMore);
      await revisit(tester);
      await dismiss(tester, Hint.unreadDot);
      await revisit(tester);
      expectOnly(Hint.workLine);

      // Another thought is captured and written into a note of its own.
      final container = ProviderScope.containerOf(tester.element(find.byType(MainNavigationShell)));
      await tester.runAsync(() => container.read(notesRepositoryProvider).saveNote(
          Note(correctedText: 'Book the caterer for the second weekend.', rawText: 'Book the caterer for the second weekend.')));
      await settle(tester, const Duration(milliseconds: 600));
      await tester.tap(find.byKey(const Key('synthesize_now_banner_button')));
      await settle(tester, const Duration(milliseconds: 4000));

      // Two notes now: merging comes before the line about work, which waits its turn.
      expectOnly(Hint.mergeNotes);
      expect(find.text('Two notes about the same thing? Edit, then Merge.'), findsOneWidget);
      await dismiss(tester, Hint.mergeNotes);
      await revisit(tester);
      expectOnly(Hint.workLine);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('Edit with a note open brings the options, a move brings the folder description', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.hintsId, size: const Size(360, 780));
      await dismiss(tester, Hint.firstThought);
      await openTab(tester, 'Notes');
      await dismiss(tester, Hint.automaticSynthesis);
      await tester.tap(find.byKey(const Key('synthesize_now_banner_button')));
      await settle(tester, const Duration(milliseconds: 4000));
      await revisit(tester);
      await dismiss(tester, Hint.firstNote);
      await revisit(tester);
      expectOnly(Hint.editHasMore);

      // Edit mode, the note open: Edit has more was found and is gone, the options come at once.
      await tester.tap(find.descendant(of: find.byKey(const Key('synthesis_mode_toggle')), matching: find.text('Edit')));
      await settle(tester, const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const Key('synthesis_expand_all_toggle')));
      await settle(tester, const Duration(milliseconds: 600));

      expectOnly(Hint.editOptions);
      expect(find.textContaining('Join it with another note.'), findsNothing, reason: 'one note: no Merge chip');
      expect(find.textContaining("Folder (the chip with the folder's name)"), findsOneWidget);
      final actions = tester.getBottomLeft(find.textContaining('Edit text').first);
      expect(tester.getTopLeft(bubble(Hint.editOptions)).dy, greaterThan(actions.dy));
      await dismiss(tester, Hint.editOptions);
      expectOnly(null);

      // Moving the note to another folder is what the folder description is about, at once.
      await tester.tap(find.byTooltip('Move to folder'));
      await settle(tester, const Duration(milliseconds: 600));
      await tester.tap(find.text('Journal').last);
      await settle(tester, const Duration(milliseconds: 800));
      expectOnly(Hint.folderDescription);
      await tester.tap(find.byKey(ConnectedHintBubble.editDescriptionKey));
      await settle(tester, const Duration(milliseconds: 700));
      expect(find.byType(FolderEditorSheet), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });
  });

  // TASK-157 (user decision 2026-12-13): the tips of Settings are a guided tour. In the world of the hints
  // (fresh user, nothing dismissed) a tip opens the screen where its hint appears, `Next` walks on.
  group('the tour of the tips', () {
    Finder tour(Hint tip) => find.byKey(TourHintBubble.keyOf(tip));

    Future<void> openTips(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('settings_gear_button')));
      await settle(tester, const Duration(milliseconds: 700));
      await tester.scrollUntilVisible(find.byKey(const Key('settings_tips_link')), 200,
          scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.byKey(const Key('settings_tips_link')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('settings_tips_link')));
      await settle(tester, const Duration(milliseconds: 700));
      expect(find.byType(TipsScreen), findsOneWidget);
    }

    Future<void> showMe(WidgetTester tester, Hint tip) async {
      final button = find.byKey(TipsScreen.showMeKeyOf(tip));
      await tester.scrollUntilVisible(button, 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(button);
      await tester.pump();
      await tester.tap(button);
      await settle(tester, const Duration(milliseconds: 900));
    }

    TabController tabs(WidgetTester tester) => tester.widget<TabBar>(find.byType(TabBar)).controller!;

    testWidgets('Tips, Show me and Next walk across the tab change, and End tour leaves the hints as they were',
        (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.hintsId, size: const Size(360, 780));
      await openTips(tester);
      await showMe(tester, Hint.appWasClosed);

      // Tips and Settings are closed: the shell is in front, on Capture, with the tip under the newest thought.
      expect(find.byType(TipsScreen), findsNothing);
      expect(find.byKey(const Key('settings_tips_link')), findsNothing);
      expect(tabs(tester).index, 0);
      expect(tour(Hint.appWasClosed), findsOneWidget);
      expectOnly(null);
      final card = tester.getRect(find.textContaining('Send the updated programme').first);
      expect(tester.getTopLeft(tour(Hint.appWasClosed)).dy, greaterThan(card.bottom));
      expect(find.text('Tip 2 of 10'), findsOneWidget);

      // Next crosses to Synthesis: the tab changes and the bubble is under the banner of the waiting thoughts.
      await tester.tap(find.byKey(TourHintBubble.nextKey));
      await settle(tester, const Duration(milliseconds: 900));
      expect(tabs(tester).index, 1);
      expect(tour(Hint.appWasClosed), findsNothing);
      expect(tour(Hint.automaticSynthesis), findsOneWidget);
      expect(tester.getTopLeft(tour(Hint.automaticSynthesis)).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(find.byKey(const Key('pending_synthesis_batch_banner'))).dy));
      expectOnly(null);

      // No note exists yet in this world: the tip of the first note falls back to the top.
      await tester.tap(find.byKey(TourHintBubble.nextKey));
      await settle(tester, const Duration(milliseconds: 600));
      expect(tour(Hint.firstNote), findsOneWidget);
      expect(find.text('Tip 4 of 10'), findsOneWidget);

      // The tour is over; nothing was dismissed, so the hint due on Synthesis is the one of the banner.
      await tester.tap(find.byKey(TourHintBubble.endKey));
      await settle(tester, const Duration(milliseconds: 600));
      expect(tour(Hint.firstNote), findsNothing);
      expectOnly(Hint.automaticSynthesis);
      await openTab(tester, 'Thoughts');
      expectOnly(Hint.firstThought);
      expect(find.text('Next'), findsNothing, reason: 'ordinary hints have no Next');
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('changing the tab by hand ends the tour', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.hintsId, size: const Size(360, 780));
      await openTips(tester);
      await showMe(tester, Hint.firstThought);
      expect(tour(Hint.firstThought), findsOneWidget);

      await openTab(tester, 'Notes');
      expect(tour(Hint.firstThought), findsNothing);
      for (final tip in Hint.values) {
        expect(tour(tip), findsNothing, reason: tip.id);
      }
      expectOnly(Hint.automaticSynthesis);
      await leavePreview(tester);
    });

    testWidgets('a tip of Synthesis opens Synthesis, and the last tip has Done and no Next, which ends the tour', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.hintsId, size: const Size(360, 780));
      await openTips(tester);
      await showMe(tester, Hint.workLine);
      final container = ProviderScope.containerOf(tester.element(find.byType(MainNavigationShell)));
      expect(container.read(tipsTourProvider), Hint.workLine);
      expect(tabs(tester).index, 1, reason: 'a tip of Synthesis opens Synthesis');
      expect(find.byKey(TourHintBubble.doneKey), findsOneWidget, reason: 'the last tip: Done, no Next');
      await tester.tap(find.byKey(TourHintBubble.doneKey));
      await settle(tester, const Duration(milliseconds: 600));
      expect(container.read(tipsTourProvider), isNull);
      await leavePreview(tester);
    });
  });
}
