import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/capture/presentation/capture_screen.dart';
import 'package:eudaemonia/features/home/presentation/main_navigation_shell.dart';
import 'package:eudaemonia/features/home/presentation/shell_action_bar.dart';
import 'package:eudaemonia/features/home/presentation/shell_top_bar.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/presentation/style_rewriter_sheet.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_screen.dart';
import '../../previews/synthesis_preview_data.dart';
import '../features/capture/capture_view_test_helpers.dart';
import 'preview_test_harness.dart';

/// "The app" entry of the previews: the production shell, Capture, Synthesis and the screens they
/// open, on mock data, on a 360 dp phone.
///
/// Owner, 2026-12-08, after opening the previews: "The UI is all mix and match of old and new UI.
/// Wouldn't it be just a copy paste from the production pages to the preview pages to get the UX
/// updated to the latest UX we already have? Do that so that it's easy and better to view." and,
/// about the Synthesis preview: "there is an additional tab select widget saying 'many notes',
/// 'open(read)', 'edit mode' and 'folder panel'. remove that. it's unnecessary."
///
/// Because of that decision the assertions of the earlier hand-made previews were re-pointed here
/// at the production screens: a screen that used to be a mock (Capture, Settings, the pipeline
/// sheet, the model setup) is the real one now and has the real keys and wording; the Synthesis
/// preview is one state, and what its scenario chips set up is reached the way a user reaches it.
void main() {
  final data = SynthesisPreviewData.build();

  setUpAll(loadPhoneFonts);

  Finder card(String id) => find.byKey(Key('synthesis_cluster_card_$id'));
  Finder row(String id) => find.byKey(Key('note_row_$id'));
  final synthesisList = find.descendant(of: find.byType(SynthesisScreen), matching: find.byType(Scrollable)).first;

  /// The list builds rows as they scroll in: brings [finder] into view.
  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(finder, 200, scrollable: synthesisList);
    await settle(tester, const Duration(milliseconds: 300));
  }

  Future<void> openNote(WidgetTester tester, String id) async {
    await reveal(tester, row(id));
    await tester.tap(row(id));
    await settle(tester, const Duration(milliseconds: 400));
  }

  Future<void> switchToEditMode(WidgetTester tester) async {
    await tester.tap(find.descendant(of: find.byKey(const Key('synthesis_mode_toggle')), matching: find.text('Edit')));
    await settle(tester, const Duration(milliseconds: 400));
  }

  Future<void> hideSnackBar(WidgetTester tester) async {
    ScaffoldMessenger.of(tester.element(find.byType(MainNavigationShell))).hideCurrentSnackBar();
    await settle(tester, const Duration(milliseconds: 400));
  }

  group('the shell and the Synthesis tab as the app opens them', () {
    testWidgets('is the production shell: top row, bottom bubbles, the two stages and no preview chips', (tester) async {
      await pumpPreview(tester);

      expect(find.byType(MainNavigationShell), findsOneWidget);
      expect(find.byType(ShellTopBar), findsOneWidget);
      expect(find.byType(ShellActionBar), findsOneWidget);
      expect(find.byKey(const Key('settings_gear_button')), findsOneWidget);
      expect(find.byKey(const Key('write_note_button')), findsOneWidget);
      expect(find.byKey(const Key('shell_search_button')), findsOneWidget);
      expect(find.byKey(const Key('floating_capture_button')), findsOneWidget);
      // The app opens on Synthesis when notes exist; a thought not yet seen counts on Capture.
      final waiting = data.thoughts.where((t) => !t.isRead).length + data.queue.where((q) => !q.isSilent && q.status.name == 'transcribing').length;
      final unreadNotes = data.notes.where((n) => n.isUnread).length;
      // TASK-160 (the user, 2026-12-13, point 3): the screens are named Thoughts and Notes.
      expect(find.text('Thoughts ($waiting)'), findsOneWidget);
      expect(find.text('Notes ($unreadNotes)'), findsOneWidget);
      expect(find.byType(SynthesisScreen), findsOneWidget);

      // The owner's decision: no scenario selector over the Synthesis screen.
      for (final label in ['Many notes', 'Open (Read)', 'Edit mode', 'Folder panel']) {
        expect(find.text(label), findsNothing, reason: label);
      }
      expect(find.byType(ChoiceChip), findsNothing);
      for (var i = 0; i < 4; i++) {
        expect(find.byKey(Key('synthesis_scenario_$i')), findsNothing);
      }
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('Synthesis is one state: Read mode, the folder panel closed, the notes of both folder levels', (tester) async {
      await pumpPreview(tester);

      // Read mode is the selected one of the switch, and nothing but the note is offered.
      expect(find.byKey(const Key('synthesis_folder_button')), findsOneWidget);
      expect(find.text('All notes'), findsOneWidget);
      expect(find.byKey(const Key('synthesis_mode_toggle')), findsOneWidget);
      expect(find.byKey(const Key('synthesis_expand_all_toggle')), findsOneWidget);
      expect(find.byKey(const Key('folder_panel')), findsNothing);
      for (final id in ['n24', 'n23', 'n21']) {
        expect(find.byKey(Key('style_button_$id')), findsNothing);
        expect(find.byKey(Key('edit_text_button_$id')), findsNothing);
        expect(find.byKey(Key('merge_button_$id')), findsNothing);
        expect(find.byKey(Key('delete_cluster_$id')), findsNothing);
      }

      // The waiting thoughts, with the way to write them now.
      expect(find.byKey(const Key('pending_synthesis_batch_banner')), findsOneWidget);
      expect(find.text('2 thoughts ready for Synthesis'), findsOneWidget);
      expect(find.byKey(const Key('synthesize_now_banner_button')), findsOneWidget);

      // Notes by day: a title row each, the unread dot, a note waiting for its rewrite.
      expect(find.textContaining('TODAY —'), findsOneWidget);
      expect(card('n24'), findsOneWidget);
      // TASK-163 (the user, 2026-12-14): a note's label reads #N-NN and the older words are gone.
      expect(find.text('#N-06'), findsOneWidget);
      expect(find.text('Roadmap review'), findsOneWidget);
      expect(find.byKey(const Key('unread_dot_n24')), findsOneWidget);
      expect(find.byKey(const Key('expand_raw_notes_n24')), findsNothing, reason: 'a closed note shows no thoughts');
      expect(find.text('Rewriting…'), findsOneWidget);

      // Every kind of note is in the list: the checklist, the one edited by hand, a note in a
      // folder inside Work. A note in Atlas says so under its title.
      await reveal(tester, find.textContaining('YESTERDAY —'));
      await reveal(tester, row('n18'));
      expect(find.descendant(of: row('n18'), matching: find.text('Work › Atlas')), findsOneWidget);
      await reveal(tester, row('n13'));
      expect(find.descendant(of: row('n13'), matching: find.text('Work › Billing')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('tapping a row opens the note and reads it; tapping again closes it', (tester) async {
      await pumpPreview(tester);

      await tester.tap(row('n24'));
      await settle(tester, const Duration(milliseconds: 1500));
      expect(find.byKey(const Key('unread_dot_n24')), findsNothing, reason: 'opening reads the note, its dot fades out');
      expect(find.text('From 3 thoughts'), findsOneWidget);
      expect(find.text('Decide the order of the next three releases.'), findsOneWidget);

      await tester.tap(row('n24'));
      await settle(tester, const Duration(milliseconds: 400));
      expect(find.text('From 3 thoughts'), findsNothing);
      await leavePreview(tester);
    });

    testWidgets('Read mode: the note and its thoughts, none of the edit controls; a checklist ticks', (tester) async {
      await pumpPreview(tester);

      await openNote(tester, 'n24');
      expect(find.byKey(const Key('expand_raw_notes_n24')), findsOneWidget);
      expect(find.byKey(const Key('cluster_folder_dropdown_n24')), findsNothing);
      expect(find.byKey(const Key('style_button_n24')), findsNothing);
      expect(find.byKey(const Key('edit_text_button_n24')), findsNothing);
      await tester.tap(find.byKey(const Key('expand_raw_notes_n24')));
      await settle(tester, const Duration(milliseconds: 400));
      expect(find.text('THOUGHTS (3)'), findsOneWidget);
      expect(find.text('Move Out'), findsNothing, reason: 'thoughts are only listed in Read mode');

      await openNote(tester, 'n23');
      await reveal(tester, find.byKey(const Key('note_task_0')));
      await tester.tap(find.byKey(const Key('note_task_0')));
      await settle(tester, const Duration(milliseconds: 400));
      expect(tester.widget<Semantics>(find.byKey(const Key('note_task_0'))).properties.checked, isTrue);
      await leavePreview(tester);
    });

    testWidgets('Synthesize Now shows the run, then the waiting thoughts are a new note', (tester) async {
      await pumpPreview(tester);

      await tester.tap(find.byKey(const Key('synthesize_now_banner_button')));
      await tester.pump();
      expect(find.text('Synthesizing…'), findsOneWidget);
      expect(find.text('Synthesis started.'), findsOneWidget);
      await settle(tester, const Duration(milliseconds: 2800));
      expect(find.byKey(const Key('pending_synthesis_batch_banner')), findsNothing);
      expect(find.text('Rewriting…'), findsNothing, reason: 'the run ended the rewrite of the flagged note');
      expect(find.text('#N-07'), findsOneWidget, reason: 'the two waiting thoughts became the next note of today');
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });
  });

  // Round 8, answer r8-01 (2026-12-12): a thought the model cannot write is a note in its own words; the
  // preview holds one so that the marker and `Write again` can be seen on the production screen.
  group('a note in the user\'s own words', () {
    const notice = 'In your own words. The model\'s version did not keep to what you said.';

    testWidgets('says so under its text in Read mode, with Write again, and the other notes do not', (tester) async {
      await pumpPreview(tester);

      await openNote(tester, 'n25');
      await reveal(tester, find.byKey(const Key('own_words_notice_n25')));
      expect(find.text(notice), findsOneWidget);
      expect(find.byKey(const Key('own_words_write_again_n25')), findsOneWidget);
      expect(find.text('The plumber said Thursday again for the leaking tap and I have to be home from nine, so I will move my call with Anna to the afternoon.'),
          findsOneWidget);
      expect(find.byKey(const Key('own_words_notice_n24')), findsNothing);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('shows the style In your own words in Edit mode, and its sheet does not list it', (tester) async {
      await pumpPreview(tester);
      await switchToEditMode(tester);

      await openNote(tester, 'n25');
      await reveal(tester, find.byKey(const Key('style_button_n25')));
      expect(find.descendant(of: find.byKey(const Key('style_button_n25')), matching: find.text('In your own words')),
          findsOneWidget);
      expect(find.byKey(const Key('own_words_notice_n25')), findsOneWidget);
      await tester.tap(find.byKey(const Key('style_button_n25')));
      await settle(tester, const Duration(milliseconds: 600));
      final sheet = find.byType(StyleRewriterModal);
      expect(sheet, findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('In your own words')), findsNothing);
      expect(find.descendant(of: sheet, matching: find.text('Organised')), findsOneWidget);
      await leavePreview(tester);
    });

    testWidgets('Write again asks for the folder\'s style: the note shows Rewriting…, then no longer says it is in the user\'s words',
        (tester) async {
      await pumpPreview(tester);

      await openNote(tester, 'n25');
      await reveal(tester, find.byKey(const Key('own_words_write_again_n25')));
      await tester.tap(find.byKey(const Key('own_words_write_again_n25')));
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.text('Writing #N-05 again as "Organised"...'), findsOneWidget);
      await hideSnackBar(tester);
      await settle(tester, const Duration(milliseconds: 2800));

      expect(find.byKey(const Key('own_words_notice_n25')), findsNothing);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('fits a 360 dp phone at text scale 1.3 with no overflow', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpPreview(tester, size: const Size(360, 640));

      await openNote(tester, 'n25');
      await reveal(tester, find.byKey(const Key('own_words_write_again_n25')));
      expect(tester.takeException(), isNull);
      final button = tester.getRect(find.byKey(const Key('own_words_write_again_n25')));
      expect(button.left, greaterThanOrEqualTo(0));
      expect(button.right, lessThanOrEqualTo(360));
      await leavePreview(tester);
    });
  });

  group('Edit mode, reached with the switch', () {
    testWidgets('the action row, the style sheet, a hand-edited note and its confirmation', (tester) async {
      await pumpPreview(tester);
      await switchToEditMode(tester);

      // Style: the production sheet; the choice shows the rewrite and a message.
      await openNote(tester, 'n24');
      await tester.ensureVisible(find.byKey(const Key('style_button_n24')));
      await settle(tester, const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const Key('style_button_n24')));
      await settle(tester, const Duration(milliseconds: 600));
      // TASK-165 (the user, 2026-12-14): the last older words are gone.
      expect(find.text('Change style'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      // The sheet lists the offered styles only (owner's decision 2026-12-09: the pickers offer
      // Organised, Journal entry and Original words).
      final sheet = find.byType(StyleRewriterModal);
      for (final s in offeredNoteStyles) {
        expect(find.descendant(of: sheet, matching: find.text(s.label)), findsOneWidget, reason: s.id);
      }
      for (final s in noteStyles.where((s) => !offeredNoteStyleIds.contains(s.id))) {
        expect(find.descendant(of: sheet, matching: find.text(s.label)), findsNothing, reason: '${s.id} is hidden');
      }
      // This picked 'Key points', which is hidden now (owner's decision 2026-12-09); it picks 'Journal entry'.
      await tester.tap(find.text('Journal entry'));
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.text('Applying style "Journal entry" to #N-06...'), findsOneWidget);
      expect(find.text('Rewriting…'), findsWidgets);
      await hideSnackBar(tester);
      await settle(tester, const Duration(milliseconds: 2800));

      // The hand-edited note says so and shows it on its Style control.
      await openNote(tester, 'n20');
      await reveal(tester, find.byKey(const Key('hand_edited_notice_n20')));
      expect(find.descendant(of: find.byKey(const Key('style_button_n20')), matching: find.text('Edited by hand')),
          findsOneWidget);
      expect(find.byKey(const Key('hand_edited_notice_n24')), findsNothing);

      // A hand-edited note asks first; Cancel leaves it alone.
      await tester.ensureVisible(find.byKey(const Key('style_button_n20')));
      await settle(tester, const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const Key('style_button_n20')));
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.text('Rewriting in a style replaces your own edits to this note.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('rewrite_cancel_button')));
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.text('Change style'), findsNothing);
      await tester.tap(find.byKey(const Key('style_button_n20')));
      await settle(tester, const Duration(milliseconds: 600));
      await tester.tap(find.byKey(const Key('rewrite_confirm_button')));
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.text('Change style'), findsOneWidget);
      await leavePreview(tester);
    });

    testWidgets('an empty text is refused, a text is saved and marks the note edited by hand', (tester) async {
      await pumpPreview(tester);
      await switchToEditMode(tester);
      await openNote(tester, 'n24');

      // User decision 2026-11-28 (TASK-108 A): the text is edited in place; keys renamed to note_edit_*.
      // Round 6, decision 3: Save is the shell's bar (edit_commit_save); the assertions are unchanged.
      await tester.tap(find.byKey(const Key('edit_text_button_n24')));
      await settle(tester, const Duration(milliseconds: 600));
      await tester.enterText(find.byKey(const Key('note_edit_field')), '   ');
      await tester.tap(find.byKey(const Key('edit_commit_save')));
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.text('A note cannot be empty.'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('note_edit_field')), '**My own title**\n\nMy own words.');
      await tester.tap(find.byKey(const Key('edit_commit_save')));
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.byKey(const Key('note_edit_field')), findsNothing);
      expect(find.text('My own words.'), findsOneWidget);
      expect(find.byKey(const Key('hand_edited_notice_n24')), findsOneWidget);
      await leavePreview(tester);
    });

    testWidgets('moving a thought out and merging a note use the production sheets and the production notes store',
        (tester) async {
      await pumpPreview(tester);
      await openNote(tester, 'n24');
      await tester.tap(find.byKey(const Key('expand_raw_notes_n24')));
      await settle(tester, const Duration(milliseconds: 400));
      final firstThought = data.notes.firstWhere((n) => n.clusterId == 'n24').originNotes.first.formattedSequence;
      await switchToEditMode(tester);

      // A note of three thoughts offers Move Out for each.
      await reveal(tester, find.text('Move Out').first);
      expect(find.text('Move Out'), findsNWidgets(3));
      await tester.tap(find.text('Move Out').first);
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.textContaining('Move thought'), findsOneWidget);
      await tester.tap(find.byKey(const Key('ejection_make_independent_note_button')));
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.text('Thought $firstThought is now its own note.'), findsOneWidget);
      await hideSnackBar(tester);
      await settle(tester, const Duration(milliseconds: 2800));

      // Merge n24 into n23.
      await tester.ensureVisible(find.byKey(const Key('merge_button_n24')));
      await settle(tester, const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const Key('merge_button_n24')));
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.text('Merge note #N-06'), findsOneWidget);
      await tester.tap(find.byKey(const Key('merge_target_n23')));
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.text('Merged [#N-06] into #N-05'), findsOneWidget);
      expect(card('n24'), findsNothing, reason: 'consolidated into #S-05 and removed');
      await leavePreview(tester);
    });
  });

  group('the Capture tab', () {
    testWidgets('lists the thoughts by day in every state, with the production view bar and no filter dropdowns', (tester) async {
      await pumpPreview(tester);
      await tester.tap(find.textContaining('Thoughts ('));
      await settle(tester, const Duration(milliseconds: 600));

      expect(find.byType(CaptureScreen), findsOneWidget);
      // Decision A (2026-11-28): one view control (the bar title opening a panel) replaces the two
      // dropdowns the earlier mock had.
      expect(find.byKey(const Key('capture_view_title')), findsOneWidget);
      expect(find.text('All thoughts'), findsOneWidget);
      expect(find.byKey(const Key('capture_triage_filter_dropdown')), findsNothing);
      expect(find.byKey(const Key('capture_status_filter_dropdown')), findsNothing);
      expect(find.textContaining('TODAY —'), findsOneWidget);
      // Newest first: the recording being transcribed, the failed one, the waiting thoughts.
      expect(find.text('#16'), findsOneWidget);
      expect(find.textContaining('Transcribing'), findsOneWidget);
      expect(find.text('#15'), findsOneWidget);
      expect(find.text('Speech recognition stopped unexpectedly.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('#14'), findsOneWidget);
      expect(find.text('Maybe ask Sam whether the staging build can wait until Monday.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('the view panel filters the thoughts: Failed leaves the failed recording, Unread the unread ones', (tester) async {
      await pumpPreview(tester);
      await tester.tap(find.textContaining('Thoughts ('));
      await settle(tester, const Duration(milliseconds: 600));

      Future<void> pick(String key) async {
        await tester.tap(find.byKey(const Key('capture_view_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.byKey(Key(key)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.byKey(const Key('capture_view_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }

      await pick('capture_view_status_failed');
      expect(find.text('#15'), findsOneWidget);
      expect(find.text('Speech recognition stopped unexpectedly.'), findsOneWidget);
      expect(find.text('#14'), findsNothing, reason: 'a waiting thought is not a failed one');

      await pick('capture_view_status_all');
      await pick('capture_view_show_unread');
      expect(find.text('#14'), findsOneWidget);
      expect(find.text('#13'), findsOneWidget);
      expect(find.text('#15'), findsNothing, reason: 'a failed recording counts as seen');
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    // Round 8, decisions 2 and 4: a thought the model could not write into a note is under Failed from
    // its first failure, says what happened and offers Try again; it is not under Captured.
    testWidgets('a thought Synthesis could not write is under Failed with its line and Try again, and Try again writes it', (tester) async {
      final unwritten = data.thoughts.firstWhere(isSynthesisFailed);
      await pumpPreview(tester);
      await tester.tap(find.textContaining('Thoughts ('));
      await settle(tester, const Duration(milliseconds: 600));

      // Yesterday evening, below today's thoughts: in the failed look, with the line under its text.
      final scrollable = find.descendant(of: find.byType(CaptureScreen), matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(find.text(unwritten.correctedText), 200, scrollable: scrollable);
      await settle(tester, const Duration(milliseconds: 300));
      expect(find.byKey(Key('thought_synthesis_failure_${unwritten.id}')), findsOneWidget);
      expect(find.text("Could not be written into a note: the model's answer was not usable."), findsOneWidget);
      expect(find.byKey(Key('thought_synthesis_retry_${unwritten.id}')), findsOneWidget);
      expect(find.text('⚠️ Failed'), findsWidgets);

      await pickCaptureView(tester, status: 'failed');
      expect(find.text(unwritten.correctedText), findsOneWidget);
      expect(find.text('Speech recognition stopped unexpectedly.'), findsOneWidget);
      expect(find.text('Maybe ask Sam whether the staging build can wait until Monday.'), findsNothing);

      await pickCaptureView(tester, status: 'processed');
      expect(find.text('Maybe ask Sam whether the staging build can wait until Monday.'), findsOneWidget);
      expect(find.text(unwritten.correctedText), findsNothing, reason: 'it is not a captured thought any more');

      await pickCaptureView(tester, status: 'failed');
      await tester.tap(find.byKey(Key('thought_synthesis_retry_${unwritten.id}')));
      await tester.pump();
      expect(find.text('Synthesis started.'), findsOneWidget);
      await settle(tester, const Duration(milliseconds: 3000));
      expect(find.byKey(Key('thought_synthesis_failure_${unwritten.id}')), findsNothing);
      expect(find.text(unwritten.correctedText), findsNothing, reason: 'it was written into a note, so it is no longer failed');
      expect(find.text('Speech recognition stopped unexpectedly.'), findsOneWidget, reason: 'a failed recording stays');
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('a synthesized thought names its note and opens it in Synthesis', (tester) async {
      await pumpPreview(tester);
      await tester.tap(find.textContaining('Thoughts ('));
      await settle(tester, const Duration(milliseconds: 600));

      final thoughtOfN24 = data.notes.firstWhere((n) => n.clusterId == 'n24').originNotes.last;
      final spoken = find.text(thoughtOfN24.cleanedText);
      await tester.scrollUntilVisible(spoken, 200, scrollable: find.descendant(of: find.byType(CaptureScreen), matching: find.byType(Scrollable)).first);
      await settle(tester, const Duration(milliseconds: 300));
      expect(spoken, findsOneWidget);
      final label = find.textContaining('#N-06');
      expect(label, findsWidgets, reason: 'the card names the note it was written into');

      // The name leads to the note: Synthesis opens on it, open, with the three thoughts it was written from.
      await tester.tap(label.first);
      await settle(tester, const Duration(milliseconds: 1500));
      expect(find.byKey(const Key('note_row_n24')), findsOneWidget);
      expect(find.text('From 3 thoughts'), findsOneWidget);
      await leavePreview(tester);
    });

    testWidgets('a recording becomes a thought: the mic bubble records, the thought is transcribed a moment later',
        (tester) async {
      await pumpPreview(tester);
      await tester.tap(find.textContaining('Thoughts ('));
      await settle(tester, const Duration(milliseconds: 600));

      await tester.tap(find.byKey(const Key('floating_capture_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('floating_capture_button_active')), findsOneWidget);
      await tester.tap(find.byKey(const Key('floating_capture_button_active')));
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.byKey(const Key('floating_capture_button')), findsOneWidget);
      expect(find.text('Thought #17 captured'), findsOneWidget);
      expect(find.text('#17'), findsOneWidget);
      expect(find.textContaining('Transcribing'), findsNWidgets(2));

      await settle(tester, const Duration(seconds: 4));
      expect(find.textContaining('Transcribing'), findsOneWidget, reason: 'the new recording was transcribed');
      expect(find.text('Remind me to water the plants before the weekend.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('Retry on the failed recording transcribes it', (tester) async {
      await pumpPreview(tester);
      await tester.tap(find.textContaining('Thoughts ('));
      await settle(tester, const Duration(milliseconds: 600));

      await tester.tap(find.text('Retry'));
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.text('Speech recognition stopped unexpectedly.'), findsNothing);
      await settle(tester, const Duration(seconds: 4));
      expect(find.text('Retry'), findsNothing);
      expect(find.text('#15'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('the pen bubble opens the written-note sheet and a saved note is a thought of Capture', (tester) async {
      await pumpPreview(tester);
      await tester.tap(find.textContaining('Thoughts ('));
      await settle(tester, const Duration(milliseconds: 600));

      await tester.tap(find.byKey(const Key('write_note_button')));
      await settle(tester, const Duration(milliseconds: 600));
      await tester.enterText(find.byKey(const Key('written_note_field')), 'Book the dentist for March.');
      await tester.pump();
      await tester.tap(find.byKey(const Key('written_note_save')));
      await settle(tester, const Duration(milliseconds: 800));
      expect(find.text('Book the dentist for March.'), findsOneWidget);
      expect(find.text('#17'), findsOneWidget);
      await leavePreview(tester);
    });
  });

  group('the rest of the app, reached from the shell', () {
    testWidgets('the folder button opens the production panel with the two levels; Manage folders opens Settings', (tester) async {
      await pumpPreview(tester);

      await tester.tap(find.byKey(const Key('synthesis_folder_button')));
      await settle(tester, const Duration(milliseconds: 500));
      expect(find.byKey(const Key('folder_panel')), findsOneWidget);
      expect(find.byKey(const Key('folder_panel_all_notes_count')), findsOneWidget);
      expect(find.byKey(const Key('folder_panel_row_Work_count')), findsOneWidget);
      expect(find.byKey(const Key('folder_panel_row_Atlas')), findsOneWidget);
      expect(find.byKey(const Key('manage_folders_link')), findsOneWidget);

      await tester.tap(find.byKey(const Key('folder_panel_row_Journal')));
      await settle(tester, const Duration(milliseconds: 500));
      expect(find.byKey(const Key('folder_panel')), findsNothing);
      expect(find.descendant(of: find.byKey(const Key('synthesis_folder_button')), matching: find.text('Journal')), findsOneWidget);
      expect(card('n22'), findsOneWidget);
      expect(card('n24'), findsNothing);

      await tester.tap(find.byKey(const Key('synthesis_folder_button')));
      await settle(tester, const Duration(milliseconds: 500));
      await tester.tap(find.byKey(const Key('manage_folders_link')));
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.byKey(const Key('settings_folder_list')), findsOneWidget);
      await leavePreview(tester);
    });

    testWidgets('the pipeline chip opens the production status sheet', (tester) async {
      await pumpPreview(tester);

      await tester.tap(find.byKey(const Key('top_ai_pipeline_pill')));
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.text('Mind Pipeline Status'), findsOneWidget);
      expect(find.textContaining('being transcribed'), findsOneWidget);
      expect(find.textContaining('ready for Synthesis'), findsWidgets);
      expect(find.byKey(const Key('hud_memory_telemetry')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('close_pipeline_hud_button')));
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.text('Mind Pipeline Status'), findsNothing);
      await leavePreview(tester);
    });

    testWidgets('the search bubble opens the production search and finds the note and the thought', (tester) async {
      await pumpPreview(tester);

      await tester.tap(find.byKey(const Key('shell_search_button')));
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.byKey(const Key('search_hint')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('search_field')), 'umbrella');
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.byKey(const Key('search_hint')), findsNothing);
      expect(find.byKey(const Key('search_no_match')), findsNothing);
      expect(find.byKey(const Key('search_source_label')), findsWidgets);
      expect(find.textContaining('Remember the umbrella'), findsWidgets);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });
  });
}
