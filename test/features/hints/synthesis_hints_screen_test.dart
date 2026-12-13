import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/hints/application/hint_store.dart';
import 'package:eudaemonia/features/hints/application/tips_tour.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/hints/presentation/connected_hint_bubble.dart';
import 'package:eudaemonia/features/hints/presentation/hint_texts.dart';
import 'package:eudaemonia/features/hints/presentation/tour_hint_bubble.dart';
import 'package:eudaemonia/features/home/application/shell_state.dart';
import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/settings/presentation/folder_editor_sheet.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_settings.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/presentation/notes_view_prefs.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_screen.dart';
import '../synthesis/notes_view_test_support.dart';
import 'hint_test_support.dart';

/// The one-time hints on the Synthesis screen (Round 8, decision 10 of the user, answer r8-06, and the
/// refinements of TASK-132): each at its place when due, gone after a tap or its `Got it`, one a visit
/// (the hint about a move aside), the next when the screen is shown again.
void main() {
  late MemoryDismissedHintsStore hints;
  late SpyFolders folders;
  late ProviderContainer container;

  SynthesisCluster note(String id, int n, {bool unread = false, int thoughts = 2, String folder = 'Work'}) =>
      SynthesisCluster(
        clusterId: id,
        sequenceNumber: '#S-0$n',
        folder: folder,
        synthesizedContent: '# Note $n\n\nBody of note $n',
        sessionStart: DateTime(2026, 11, 20, 9, 0).add(Duration(hours: n)),
        sessionEnd: DateTime(2026, 11, 20, 9, 5).add(Duration(hours: n)),
        sessionDuration: const Duration(minutes: 5),
        originNotes: [
          for (var i = 0; i < thoughts; i++)
            SynthesisOriginNote(
              id: n * 10 + i,
              formattedSequence: '#0${i + 1}',
              cleanedText: 'Thought $i of note $n',
              timestamp: DateTime(2026, 11, 20, 9, i).add(Duration(hours: n)),
            ),
        ],
        isUnread: unread,
      );

  Finder bubble(Hint hint) => find.byKey(ConnectedHintBubble.keyOf(hint));
  Finder gotIt(Hint hint) => find.byKey(ConnectedHintBubble.gotItKeyOf(hint));

  void expectOnly(Hint? hint) {
    for (final h in Hint.values) {
      expect(bubble(h), h == hint ? findsOneWidget : findsNothing, reason: h.id);
    }
  }

  /// A screen with [notes], [pending] thoughts waiting, in [prefs], the hints of [dismissed] dismissed. A
  /// writing model is chosen unless [withModel] says otherwise.
  Future<void> pump(
    WidgetTester tester, {
    List<SynthesisCluster> notes = const [],
    int pending = 0,
    NotesViewPrefs? prefs,
    Set<Hint> dismissed = const {},
    SynthesisSettings? settings,
    double height = 1400,
    double textScale = 1.0,
    bool reuseStore = false,
    bool withModel = true,
    DismissedHintsStore? store,
    // A tour of the tips already on at the first frame (TASK-157).
    Hint? tour,
  }) async {
    tester.view.physicalSize = Size(360, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = NotesRepository();
    for (var i = 0; i < pending; i++) {
      await repo.saveNote(Note(rawText: 'Waiting $i', correctedText: 'Waiting $i', state: ThoughtState.processed));
    }
    if (!reuseStore) hints = MemoryDismissedHintsStore(dismissed);
    folders = SpyFolders();
    container = ProviderContainer(overrides: [
      dismissedHintsStoreProvider.overrideWithValue(store ?? hints),
      foldersProvider.overrideWith(() => folders),
      notesRepositoryProvider.overrideWithValue(repo),
      notesViewPrefsStoreProvider.overrideWithValue(InMemoryNotesViewPrefsStore(prefs)),
      synthesisSettingsStoreProvider.overrideWithValue(MemorySynthesisSettingsStore(settings)),
      synthesisRepositoryProvider.overrideWith(() => SynthesisRepository(notes)),
      if (withModel) activeSynthesisProfileProvider.overrideWithValue(ModelCatalogue.qwen3_4b.profile!),
    ]);
    addTearDown(container.dispose);
    if (tour != null) container.read(tipsTourProvider.notifier).start(tour);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const Scaffold(body: SynthesisScreen()),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  /// The user goes to Capture and comes back: the screen is shown again, as the shell's tab state says.
  Future<void> revisit(WidgetTester tester) async {
    container.read(selectedShellTabProvider.notifier).select(ShellTab.capture);
    await tester.pumpAndSettle();
    container.read(selectedShellTabProvider.notifier).select(ShellTab.synthesis);
    await tester.pumpAndSettle();
  }

  Future<void> moveTo(WidgetTester tester, String noteId, String folder) async {
    await tester.tap(find.byKey(Key('cluster_folder_dropdown_$noteId')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('folder_option_$folder')));
    await tester.pumpAndSettle();
  }

  group('thoughts wait and no note exists yet: automatic synthesis, under the banner', () {
    testWidgets('is shown under the banner with the numbers of the settings now, and a tap dismisses it for good',
        (tester) async {
      await pump(tester, pending: 2, settings: const SynthesisSettings(noteThreshold: 4, inactivityMinutes: 20));
      expectOnly(Hint.automaticSynthesis);
      expect(
        find.text('Eudae turns thoughts into notes on its own: after 4 thoughts, or 20 minutes after the last one. Change this in Settings.'),
        findsOneWidget,
      );
      final banner = tester.getRect(find.byKey(const Key('pending_synthesis_batch_banner')));
      expect(tester.getTopLeft(bubble(Hint.automaticSynthesis)).dy, greaterThanOrEqualTo(banner.bottom));
      expect(tester.getTopLeft(bubble(Hint.automaticSynthesis)).dy, lessThan(banner.bottom + 24),
          reason: 'directly under it');

      await tapAndSettle(tester, bubble(Hint.automaticSynthesis));
      expectOnly(null);
      expect(hints.stored, {Hint.automaticSynthesis});
      expect(find.byKey(const Key('pending_synthesis_batch_banner')), findsOneWidget, reason: 'the banner stays');
      await unmount(tester);
    });

    testWidgets('with a threshold of one thought the words say 1 thought', (tester) async {
      await pump(tester, pending: 1, settings: const SynthesisSettings(noteThreshold: 1, inactivityMinutes: 5));
      expect(find.textContaining('after 1 thought, or 5 minutes'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('is not shown when no thought waits, or when a note exists', (tester) async {
      await pump(tester, dismissed: {Hint.firstNote});
      expectOnly(null);
      await unmount(tester);
      await pump(tester, notes: [note('a', 1)], pending: 2, dismissed: {Hint.firstNote, Hint.editHasMore, Hint.workLine, Hint.unreadDot});
      expect(bubble(Hint.automaticSynthesis), findsNothing);
      await unmount(tester);
    });

    testWidgets('is not shown while no writing model is chosen: nothing would write the notes', (tester) async {
      await pump(tester, pending: 2, withModel: false);
      expect(find.byKey(const Key('choose_writing_model_card')), findsOneWidget);
      expect(find.byKey(const Key('pending_synthesis_batch_banner')), findsOneWidget);
      expectOnly(null);
      await unmount(tester);
    });

    testWidgets('a hint due and not dismissed is shown again the next time the screen is opened', (tester) async {
      await pump(tester, pending: 2);
      expectOnly(Hint.automaticSynthesis);
      await unmount(tester);

      await pump(tester, pending: 2, reuseStore: true);
      expectOnly(Hint.automaticSynthesis);
      await tapAndSettle(tester, bubble(Hint.automaticSynthesis));
      await unmount(tester);

      await pump(tester, pending: 2, reuseStore: true);
      expectOnly(null);
      await unmount(tester);
    });
  });

  group('a visible way to dismiss: Got it, at the lower right of every bubble but the one with a field', () {
    Future<void> gotItDismisses(WidgetTester tester, Hint hint) async {
      expect(gotIt(hint), findsOneWidget, reason: hint.id);
      expect(find.descendant(of: bubble(hint), matching: find.text('Got it')), findsOneWidget);
      // At its lower right.
      final box = tester.getRect(bubble(hint));
      final button = tester.getRect(gotIt(hint));
      expect(button.right, lessThanOrEqualTo(box.right));
      expect(button.right, greaterThan(box.right - 40), reason: '${hint.id}: at the right');
      expect(button.bottom, lessThanOrEqualTo(box.bottom));
      expect(button.bottom, greaterThan(box.bottom - 24), reason: '${hint.id}: at the bottom');
      await tapAndSettle(tester, gotIt(hint));
      expect(bubble(hint), findsNothing, reason: hint.id);
      expect(hints.stored, contains(hint));
    }

    testWidgets('automatic synthesis', (tester) async {
      await pump(tester, pending: 2);
      await gotItDismisses(tester, Hint.automaticSynthesis);
      await unmount(tester);
    });

    testWidgets('the first note', (tester) async {
      await pump(tester, notes: [note('a', 1)]);
      await gotItDismisses(tester, Hint.firstNote);
      await unmount(tester);
    });

    testWidgets('Edit has more', (tester) async {
      await pump(tester, notes: [note('a', 1)], dismissed: {Hint.firstNote});
      await gotItDismisses(tester, Hint.editHasMore);
      await unmount(tester);
    });

    testWidgets('the options of Edit', (tester) async {
      await pump(tester, notes: [note('a', 1)], prefs: openEditPrefs, dismissed: {Hint.firstNote});
      await gotItDismisses(tester, Hint.editOptions);
      await unmount(tester);
    });

    testWidgets('merging notes', (tester) async {
      await pump(tester, notes: [note('a', 1), note('b', 2)], dismissed: allBut([Hint.mergeNotes]));
      await gotItDismisses(tester, Hint.mergeNotes);
      await unmount(tester);
    });

    testWidgets('the dot', (tester) async {
      await pump(tester, notes: [note('a', 1, unread: true)], dismissed: allBut([Hint.unreadDot]));
      await gotItDismisses(tester, Hint.unreadDot);
      await unmount(tester);
    });

    testWidgets('the folder description, beside its own button', (tester) async {
      await pump(tester, notes: [note('a', 1)], prefs: openEditPrefs, dismissed: allBut([Hint.folderDescription]));
      await moveTo(tester, 'a', 'Personal');
      expect(find.byKey(ConnectedHintBubble.editDescriptionKey), findsOneWidget);
      final edit = tester.getRect(find.byKey(ConnectedHintBubble.editDescriptionKey));
      expect(tester.getRect(gotIt(Hint.folderDescription)).left, greaterThan(edit.left), reason: 'Got it is the last');
      await gotItDismisses(tester, Hint.folderDescription);
      expect(find.byType(FolderEditorSheet), findsNothing, reason: 'Got it only dismisses');
      await unmount(tester);
    });

    testWidgets('the line about work has none: it has Save and Not now', (tester) async {
      await pump(tester, notes: [note('a', 1)], dismissed: allBut([Hint.workLine]));
      expectOnly(Hint.workLine);
      expect(gotIt(Hint.workLine), findsNothing);
      expect(find.text('Got it'), findsNothing);
      expect(find.byKey(ConnectedHintBubble.workLineSaveKey), findsOneWidget);
      expect(find.byKey(ConnectedHintBubble.workLineNotNowKey), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('a tap anywhere on the bubble still dismisses it', (tester) async {
      await pump(tester, notes: [note('a', 1)]);
      await tapAndSettle(tester, find.textContaining('Your first note.'));
      expectOnly(null);
      expect(hints.stored, {Hint.firstNote});
      await unmount(tester);
    });
  });

  group('the first note, under the newest note', () {
    testWidgets('is shown under the card of the newest note with that note\'s own labels, Move Out among them',
        (tester) async {
      await pump(tester, notes: [note('a', 1, thoughts: 1), note('b', 2, thoughts: 3)]);
      expectOnly(Hint.firstNote);
      expect(
        find.text('Your first note. Tap the text to change it. From 3 thoughts shows what you said. If you want to shift a thought to a separate note, press Move Out on Edit screen for individual thoughts.'),
        findsOneWidget,
      );
      final card = tester.getRect(find.byKey(const Key('synthesis_cluster_card_b')));
      final hint = tester.getRect(bubble(Hint.firstNote));
      expect(hint.top, greaterThanOrEqualTo(card.bottom));
      expect(hint.top, lessThan(card.bottom + 16));
      expect(tester.getTopLeft(find.byKey(const Key('synthesis_cluster_card_a'))).dy, greaterThan(hint.bottom),
          reason: 'the older note is below it');
      await unmount(tester);
    });

    testWidgets('of one thought it promises nothing about moving a thought out: there is no such button',
        (tester) async {
      await pump(tester, notes: [note('a', 1, thoughts: 1)]);
      expect(find.text('Your first note. Tap the text to change it. From 1 thought shows what you said.'),
          findsOneWidget);
      expect(find.textContaining('Move Out'), findsNothing);
      expect(find.textContaining('Move out'), findsNothing);
      await unmount(tester);
    });

    testWidgets('a tap dismisses it, and nothing follows until the screen is shown again', (tester) async {
      await pump(tester, notes: [note('a', 1, thoughts: 2)]);
      await tapAndSettle(tester, bubble(Hint.firstNote));
      expect(hints.stored, {Hint.firstNote});
      expectOnly(null);

      await revisit(tester);
      expectOnly(Hint.editHasMore);
      expect(find.text('Edit has more: move a note to another folder, change its style, merge two notes, delete.'),
          findsOneWidget);
      expect(tester.getBottomLeft(bubble(Hint.editHasMore)).dy,
          lessThanOrEqualTo(tester.getTopLeft(find.byKey(const Key('synthesis_cluster_card_a'))).dy));
      expect(tester.getTopLeft(bubble(Hint.editHasMore)).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(find.byKey(const Key('synthesis_mode_toggle'))).dy));
      await unmount(tester);
    });

    testWidgets('a tap in the note\'s own text does not dismiss it', (tester) async {
      await pump(tester, notes: [note('a', 1, unread: true), note('b', 2, unread: true)], prefs: openReadPrefs);
      expectOnly(Hint.firstNote);
      await tapAndSettle(tester, find.byKey(const Key('note_text_tap_a')));
      expectOnly(Hint.firstNote);
      await unmount(tester);
    });

    testWidgets('is due but has no place when the folder shown holds no note: nothing else is shown instead',
        (tester) async {
      await pump(tester, notes: [note('a', 1, folder: 'Work')]);
      await tapAndSettle(tester, find.byKey(const Key('synthesis_folder_button')));
      await tapAndSettle(tester, find.byKey(const Key('folder_panel_row_Journal')));
      expectOnly(null);
      await unmount(tester);
    });
  });

  group('Edit has more, for a user who has not been in Edit mode', () {
    testWidgets('is not shown in Edit mode, and being in Edit mode dismisses it for good', (tester) async {
      await pump(tester, notes: [note('a', 1)], prefs: const NotesViewPrefs(readMode: false, notesOpenByDefault: false), dismissed: {Hint.firstNote});
      expect(bubble(Hint.editHasMore), findsNothing);
      expect(hints.stored, contains(Hint.editHasMore), reason: 'they found it');
      // Back in Read mode it does not come back.
      await tapAndSettle(tester, find.byKey(const Key('synthesis_mode_read')));
      expect(bubble(Hint.editHasMore), findsNothing);
      await revisit(tester);
      expect(bubble(Hint.editHasMore), findsNothing);
      await unmount(tester);
    });

    testWidgets('switching to Edit while it is shown takes it away for good', (tester) async {
      await pump(tester, notes: [note('a', 1)], dismissed: {Hint.firstNote});
      expectOnly(Hint.editHasMore);
      await tapAndSettle(tester, find.byKey(const Key('synthesis_mode_edit')));
      expect(bubble(Hint.editHasMore), findsNothing);
      expect(hints.stored, contains(Hint.editHasMore));
      await unmount(tester);
    });

    testWidgets('finding Edit does not count as the hint of the visit: the options can follow at once',
        (tester) async {
      await pump(
        tester,
        notes: [note('a', 1)],
        prefs: const NotesViewPrefs(readMode: true, notesOpenByDefault: true),
        dismissed: {Hint.firstNote},
      );
      expectOnly(Hint.editHasMore);
      await tapAndSettle(tester, find.byKey(const Key('synthesis_mode_edit')));
      expectOnly(Hint.editOptions);
      await unmount(tester);
    });

    testWidgets('is not shown for a user who was never in Edit mode but has no note', (tester) async {
      await pump(tester, dismissed: {Hint.firstNote});
      expectOnly(null);
      await unmount(tester);
    });
  });

  group('Edit mode with a note open: the options, under its actions', () {
    testWidgets('are four lines with two notes, directly under the action row of the open note', (tester) async {
      await pump(tester, notes: [note('a', 1), note('b', 2)], prefs: openEditPrefs, dismissed: {Hint.firstNote});
      expectOnly(Hint.editOptions);
      for (final line in [
        "Folder (the chip with the folder's name): Move this note to another folder.",
        'Style: Have it written again, for example as a journal entry.',
        'Edit text: Change the words yourself.',
        'Merge: Join it with another note.',
      ]) {
        expect(find.textContaining(line), findsOneWidget, reason: line);
      }
      expect(find.byKey(const Key('merge_button_b')), findsOneWidget, reason: 'the chip is there');
      // Under the first open note (the newest, `b`), under its actions and above its text.
      final actions = tester.getRect(find.byKey(const Key('edit_text_button_b')));
      final hint = tester.getRect(bubble(Hint.editOptions));
      expect(hint.top, greaterThanOrEqualTo(actions.bottom));
      expect(tester.getTopLeft(find.byKey(const Key('note_text_tap_b'))).dy, greaterThanOrEqualTo(hint.bottom));

      await tapAndSettle(tester, bubble(Hint.editOptions));
      expect(bubble(Hint.editOptions), findsNothing);
      expect(hints.stored, containsAll([Hint.firstNote, Hint.editOptions]));
      await unmount(tester);
    });

    testWidgets('are three with one note: the Merge chip is not there, and so is not told of', (tester) async {
      await pump(tester, notes: [note('a', 1)], prefs: openEditPrefs, dismissed: {Hint.firstNote});
      expectOnly(Hint.editOptions);
      expect(find.byKey(const Key('merge_button_a')), findsNothing);
      expect(find.textContaining('Merge:'), findsNothing);
      expect(find.textContaining('Join it with another note.'), findsNothing);
      for (final line in [
        "Folder (the chip with the folder's name): Move this note to another folder.",
        'Style: Have it written again, for example as a journal entry.',
        'Edit text: Change the words yourself.',
      ]) {
        expect(find.textContaining(line), findsOneWidget, reason: line);
      }
      await unmount(tester);
    });

    testWidgets('are not due in Read mode, nor in Edit mode with every note closed', (tester) async {
      await pump(tester, notes: [note('a', 1)], prefs: openReadPrefs, dismissed: allBut([Hint.editOptions]));
      expectOnly(null);
      await unmount(tester);
      await pump(tester, notes: [note('a', 1)], prefs: const NotesViewPrefs(readMode: false, notesOpenByDefault: false), dismissed: allBut([Hint.editOptions]));
      expectOnly(null);
      await unmount(tester);
    });
  });

  group('a note moved to another folder: the folder description belongs to its moment', () {
    testWidgets('is shown right after the move, with the button that edits the description of the new folder',
        (tester) async {
      await pump(
        tester,
        notes: [note('a', 1), note('b', 2)],
        prefs: openEditPrefs,
        dismissed: allBut([Hint.folderDescription]),
      );
      expectOnly(null);
      await moveTo(tester, 'a', 'Personal');
      expectOnly(Hint.folderDescription);
      expect(
        find.text("Wrong folder? Say in the folder's description what belongs there, and Eudae files the next ones better."),
        findsOneWidget,
      );
      final card = tester.getRect(find.byKey(const Key('synthesis_cluster_card_a')));
      final hint = tester.getRect(bubble(Hint.folderDescription));
      expect(hint.top, greaterThanOrEqualTo(card.bottom), reason: 'under the note that was moved');
      expect(hint.top, lessThan(card.bottom + 16));
      expect(tester.getTopLeft(find.byKey(const Key('synthesis_cluster_card_b'))).dy, lessThan(card.top),
          reason: 'the newer note is above the moved one');

      await tapAndSettle(tester, find.byKey(ConnectedHintBubble.editDescriptionKey));
      expect(find.byType(FolderEditorSheet), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const Key('folder_name_field'))).controller!.text, 'Personal',
          reason: 'the folder the note was moved to');
      expect(bubble(Hint.folderDescription), findsNothing, reason: 'using the button dismisses it');
      expect(hints.stored, Hint.values.toSet());
      await unmount(tester);
    });

    testWidgets('is shown ahead of any other hint due, and not only after it', (tester) async {
      await pump(tester, notes: [note('a', 1), note('b', 2)], prefs: openEditPrefs);
      expectOnly(Hint.firstNote);
      await moveTo(tester, 'a', 'Personal');
      expectOnly(Hint.folderDescription);
      await tapAndSettle(tester, bubble(Hint.folderDescription));
      // The hint of this visit was this one: the others wait for the next.
      expectOnly(null);
      await revisit(tester);
      expectOnly(Hint.firstNote);
      await unmount(tester);
    });

    testWidgets('is shown at once even when a hint was dismissed on the screen this visit', (tester) async {
      await pump(tester, notes: [note('a', 1), note('b', 2)], prefs: openEditPrefs);
      await tapAndSettle(tester, bubble(Hint.firstNote));
      expectOnly(null);
      await moveTo(tester, 'a', 'Personal');
      expectOnly(Hint.folderDescription);
      await unmount(tester);
    });

    testWidgets('comes after every move until it was dismissed once', (tester) async {
      await pump(
        tester,
        notes: [note('a', 1), note('b', 2)],
        prefs: openEditPrefs,
        dismissed: allBut([Hint.folderDescription]),
      );
      await moveTo(tester, 'a', 'Personal');
      expect(bubble(Hint.folderDescription), findsOneWidget);
      // Not dismissed, and another move: it is about that one now.
      await moveTo(tester, 'b', 'Journal');
      expectOnly(Hint.folderDescription);
      final card = tester.getRect(find.byKey(const Key('synthesis_cluster_card_b')));
      expect(tester.getTopLeft(bubble(Hint.folderDescription)).dy, greaterThanOrEqualTo(card.bottom));
      await tester.tap(bubble(Hint.folderDescription));
      await tester.pumpAndSettle();
      expect(bubble(Hint.folderDescription), findsNothing);
      // Dismissed once: never again.
      await moveTo(tester, 'a', 'Work');
      expectOnly(null);
      await unmount(tester);
    });

    testWidgets('a move that was not answered and then left behind (another visit) brings nothing later',
        (tester) async {
      await pump(tester, notes: [note('a', 1), note('b', 2)], prefs: openEditPrefs, dismissed: allBut([Hint.folderDescription]));
      await moveTo(tester, 'a', 'Personal');
      expectOnly(Hint.folderDescription);

      // The user goes to Capture and back: the moment is gone.
      container.read(selectedShellTabProvider.notifier).select(ShellTab.capture);
      await tester.pumpAndSettle();
      container.read(selectedShellTabProvider.notifier).select(ShellTab.synthesis);
      await tester.pumpAndSettle();
      expectOnly(null);
      expect(hints.stored, allBut([Hint.folderDescription]), reason: 'dropped, not dismissed');

      // And the next move brings it again.
      await moveTo(tester, 'b', 'Journal');
      expectOnly(Hint.folderDescription);
      await unmount(tester);
    });

    testWidgets('scrolling the note away drops it: it does not come back when the note does', (tester) async {
      await pump(
        tester,
        notes: [for (var i = 1; i <= 8; i++) note('n$i', i)],
        prefs: openEditPrefs,
        dismissed: allBut([Hint.folderDescription]),
        height: 800,
      );
      await moveTo(tester, 'n8', 'Personal');
      expectOnly(Hint.folderDescription);

      // A small scroll leaves the note in view and the hint where it is.
      await tester.drag(find.byType(ListView), const Offset(0, -60));
      await tester.pumpAndSettle();
      expectOnly(Hint.folderDescription);

      // Far away, the note is gone from the screen, and so is its hint for good.
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, 6000));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('synthesis_cluster_card_n8')), findsOneWidget, reason: 'the note is back in view');
      expectOnly(null);
      await unmount(tester);
    });

    testWidgets('any other action on a note drops it: closing the note, here', (tester) async {
      await pump(tester, notes: [note('a', 1), note('b', 2)], prefs: openEditPrefs, dismissed: allBut([Hint.folderDescription]));
      await moveTo(tester, 'a', 'Personal');
      expectOnly(Hint.folderDescription);
      await tapAndSettle(tester, find.byKey(const Key('note_row_b')));
      expectOnly(null);
      await tapAndSettle(tester, find.byKey(const Key('note_row_b')));
      expectOnly(null);
      await unmount(tester);
    });

    testWidgets('and so does opening the editor of a note\'s text', (tester) async {
      await pump(tester, notes: [note('a', 1), note('b', 2)], prefs: openEditPrefs, dismissed: allBut([Hint.folderDescription]));
      await moveTo(tester, 'a', 'Personal');
      expectOnly(Hint.folderDescription);
      await tapAndSettle(tester, find.byKey(const Key('edit_text_button_b')));
      expectOnly(null);
      await unmount(tester);
    });

    testWidgets('and so does choosing another folder to look at', (tester) async {
      await pump(tester, notes: [note('a', 1), note('b', 2)], prefs: openEditPrefs, dismissed: allBut([Hint.folderDescription]));
      await moveTo(tester, 'a', 'Personal');
      expectOnly(Hint.folderDescription);
      await tapAndSettle(tester, find.byKey(const Key('synthesis_folder_button')));
      await tapAndSettle(tester, find.byKey(const Key('folder_panel_row_Personal')));
      expectOnly(null);
      await tapAndSettle(tester, find.byKey(const Key('synthesis_folder_button')));
      await tapAndSettle(tester, find.byKey(const Key('folder_panel_all_notes')));
      expectOnly(null);
      await unmount(tester);
    });

    testWidgets('a move into Uncategorized, whose description cannot be edited, brings no hint', (tester) async {
      await pump(tester, notes: [note('a', 1)], prefs: openEditPrefs, dismissed: allBut([Hint.folderDescription]));
      await moveTo(tester, 'a', 'Uncategorized');
      expectOnly(null);
      await unmount(tester);
    });
  });

  group('two notes, and a note not read yet', () {
    testWidgets('merging notes is shown above the notes once two notes exist', (tester) async {
      await pump(tester, notes: [note('a', 1), note('b', 2)], dismissed: allBut([Hint.mergeNotes]));
      expectOnly(Hint.mergeNotes);
      expect(find.text('Two notes about the same thing? Edit, then Merge.'), findsOneWidget);
      expect(tester.getBottomLeft(bubble(Hint.mergeNotes)).dy,
          lessThanOrEqualTo(tester.getTopLeft(find.byKey(const Key('synthesis_cluster_card_b'))).dy));
      await tapAndSettle(tester, bubble(Hint.mergeNotes));
      expectOnly(null);
      await unmount(tester);
    });

    testWidgets('merging notes is not shown for one note', (tester) async {
      await pump(tester, notes: [note('a', 1)], dismissed: allBut([Hint.mergeNotes]));
      expectOnly(null);
      await unmount(tester);
    });

    testWidgets('the dot hint is under the first note that shows one', (tester) async {
      await pump(
        tester,
        notes: [note('a', 1, unread: true), note('b', 2), note('c', 3, unread: true)],
        dismissed: allBut([Hint.unreadDot]),
      );
      expectOnly(Hint.unreadDot);
      expect(find.text('A dot marks a note you have not read yet.'), findsOneWidget);
      // `c` is the newest, and unread; `b` is read; the hint is under `c`.
      final card = tester.getRect(find.byKey(const Key('synthesis_cluster_card_c')));
      expect(tester.getTopLeft(bubble(Hint.unreadDot)).dy, greaterThanOrEqualTo(card.bottom));
      expect(tester.getTopLeft(bubble(Hint.unreadDot)).dy, lessThan(card.bottom + 16));
      await tapAndSettle(tester, bubble(Hint.unreadDot));
      expectOnly(null);
      await unmount(tester);
    });

    testWidgets('the dot hint is not shown when every note is read', (tester) async {
      await pump(tester, notes: [note('a', 1), note('b', 2)], dismissed: allBut([Hint.unreadDot]));
      expectOnly(null);
      await unmount(tester);
    });
  });

  group('the line about what the user does, above the notes', () {
    Future<void> pumpWork(WidgetTester tester) =>
        pump(tester, notes: [note('a', 1)], dismissed: allBut([Hint.workLine]));

    testWidgets('is shown last, with a field, Save and Not now, and is the first thing of the list', (tester) async {
      await pumpWork(tester);
      expectOnly(Hint.workLine);
      expect(
        find.text('What do you do? One line helps Eudae tell your work from the rest. Adding folder description helps segregate notes into correct folders better. It stays on this phone.'),
        findsOneWidget,
      );
      expect(find.text('e.g. I run a small catering business'), findsOneWidget);
      expect(find.byKey(ConnectedHintBubble.workLineSaveKey), findsOneWidget);
      expect(find.byKey(ConnectedHintBubble.workLineNotNowKey), findsOneWidget);
      expect(tester.getBottomLeft(bubble(Hint.workLine)).dy,
          lessThanOrEqualTo(tester.getTopLeft(find.byKey(const Key('synthesis_cluster_card_a'))).dy));
      await unmount(tester);
    });

    testWidgets('a tap in the field, and typing, do not dismiss it', (tester) async {
      await pumpWork(tester);
      await tester.tap(find.byKey(ConnectedHintBubble.workLineFieldKey));
      await tester.pump();
      await tester.enterText(find.byKey(ConnectedHintBubble.workLineFieldKey), 'I run a bakery');
      await tester.pump();
      expectOnly(Hint.workLine);
      expect(hints.stored, allBut([Hint.workLine]));
      await unmount(tester);
    });

    testWidgets('Save gives describeWork the cleaned line and dismisses the bubble', (tester) async {
      await pumpWork(tester);
      await tester.enterText(find.byKey(ConnectedHintBubble.workLineFieldKey), '  I run   a bakery. \n');
      await tapAndSettle(tester, find.byKey(ConnectedHintBubble.workLineSaveKey));
      expect(folders.described, ['I run a bakery']);
      expectOnly(null);
      expect(hints.stored, Hint.values.toSet());
      await unmount(tester);
    });

    testWidgets('Save with nothing typed saves nothing and dismisses', (tester) async {
      await pumpWork(tester);
      await tapAndSettle(tester, find.byKey(ConnectedHintBubble.workLineSaveKey));
      expect(folders.described, isEmpty);
      expectOnly(null);
      await unmount(tester);
    });

    testWidgets('Not now saves nothing, even with a line typed, and dismisses', (tester) async {
      await pumpWork(tester);
      await tester.enterText(find.byKey(ConnectedHintBubble.workLineFieldKey), 'I run a bakery');
      await tapAndSettle(tester, find.byKey(ConnectedHintBubble.workLineNotNowKey));
      expect(folders.described, isEmpty);
      expectOnly(null);
      await unmount(tester);
    });

    testWidgets('a tap on its words dismisses it, as on any hint, and saves nothing', (tester) async {
      await pumpWork(tester);
      await tapAndSettle(tester, find.textContaining('What do you do?'));
      expect(folders.described, isEmpty);
      expectOnly(null);
      await unmount(tester);
    });

    testWidgets('fits at 1.3 times the text size on a 360 x 640 phone with the keyboard up', (tester) async {
      tester.view.viewInsets = const FakeViewPadding(bottom: 270);
      addTearDown(tester.view.resetViewInsets);
      await pump(tester, notes: [note('a', 1)], dismissed: allBut([Hint.workLine]), height: 640, textScale: 1.3);
      await tester.enterText(find.byKey(ConnectedHintBubble.workLineFieldKey), 'm' * 80);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });
  });

  group('one hint a visit, the next when the screen is shown again', () {
    testWidgets('after a hint was dismissed no other is shown on the screen, until it is shown again',
        (tester) async {
      await pump(tester, notes: [note('a', 1, unread: true), note('b', 2, unread: true)], prefs: openReadPrefs);
      await tapAndSettle(tester, bubble(Hint.firstNote));
      expectOnly(null);
      // Time passes on the screen and nothing else comes.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expectOnly(null);

      await revisit(tester);
      expectOnly(Hint.editHasMore);
      await tapAndSettle(tester, bubble(Hint.editHasMore));
      expectOnly(null);
      await unmount(tester);
    });

    testWidgets('opening the app again is another visit', (tester) async {
      await pump(tester, notes: [note('a', 1, thoughts: 2)]);
      await tapAndSettle(tester, bubble(Hint.firstNote));
      expectOnly(null);
      await unmount(tester);

      await pump(tester, notes: [note('a', 1, thoughts: 2)], reuseStore: true);
      expectOnly(Hint.editHasMore);
      await unmount(tester);
    });

    testWidgets('selecting the tab while it is not left changes nothing, leaving and selecting it again does',
        (tester) async {
      await pump(tester, notes: [note('a', 1)]);
      await tapAndSettle(tester, bubble(Hint.firstNote));
      container.read(selectedShellTabProvider.notifier).select(ShellTab.synthesis);
      await tester.pumpAndSettle();
      expectOnly(null);
      await revisit(tester);
      expectOnly(Hint.editHasMore);
      await unmount(tester);
    });

    testWidgets('with every moment come, one bubble is on the screen a visit, in the order of the table',
        (tester) async {
      await pump(
        tester,
        notes: [note('a', 1, unread: true), note('b', 2, unread: true)],
        prefs: openEditPrefs,
        pending: 2,
      );
      final order = <Hint>[];
      for (var i = 0; i < Hint.values.length + 1; i++) {
        final shown = [for (final h in Hint.values) if (bubble(h).evaluate().isNotEmpty) h];
        expect(shown.length, lessThanOrEqualTo(1), reason: 'never two at a time: $shown');
        if (shown.isEmpty) break;
        order.add(shown.single);
        await tester.tap(bubble(shown.single), warnIfMissed: false);
        await tester.pumpAndSettle();
        expectOnly(null);
        await revisit(tester);
      }
      // In Edit mode Edit has more was found, not shown; waiting thoughts do not count, notes exist.
      expect(order, [Hint.firstNote, Hint.editOptions, Hint.mergeNotes, Hint.unreadDot, Hint.workLine]);
      await unmount(tester);
    });

    testWidgets('a hint whose moment has not come is not shown: nothing on an empty screen', (tester) async {
      await pump(tester);
      expectOnly(null);
      await unmount(tester);
    });
  });

  group('while the dismissed hints are not known', () {
    testWidgets('nothing is shown until they have been read, then the hint due is', (tester) async {
      final slow = _SlowStore();
      await pump(tester, notes: [note('a', 1)], store: slow);
      expectOnly(null);
      slow.stored.complete({});
      await tester.pumpAndSettle();
      expectOnly(Hint.firstNote);
      await unmount(tester);
    });

    testWidgets('a hint read as dismissed never flashes on the screen', (tester) async {
      final slow = _SlowStore();
      await pump(tester, notes: [note('a', 1)], store: slow);
      slow.stored.complete({Hint.firstNote, Hint.editHasMore, Hint.workLine, Hint.unreadDot});
      await tester.pumpAndSettle();
      expectOnly(null);
      await unmount(tester);
    });
  });

  // TASK-157 (user decision 2026-12-13): while the tour of the tips is on, the screen of the tip shows that
  // tip's bubble in its place whatever was dismissed and whatever would make the ordinary hint due; no
  // ordinary hint is shown or dismissed; the tour opens, switches and reads nothing of the user's.
  group('while the tour of the tips is on', () {
    Finder tourBubble(Hint tip) => find.byKey(TourHintBubble.keyOf(tip));
    Finder card(String id) => find.byKey(Key('synthesis_cluster_card_$id'));
    final everythingDismissed = {...Hint.values};

    TipsTourNotifier tour() => container.read(tipsTourProvider.notifier);

    Future<void> start(WidgetTester tester, Hint tip) async {
      tour().start(tip);
      await tester.pumpAndSettle();
    }

    void expectNoOrdinaryHint() {
      for (final h in Hint.values) {
        expect(bubble(h), findsNothing, reason: h.id);
      }
    }

    void expectOnlyTour(Hint? tip) {
      for (final h in Hint.values) {
        expect(tourBubble(h), h == tip ? findsOneWidget : findsNothing, reason: h.id);
      }
    }

    testWidgets('automatic synthesis sits under the banner, though it was dismissed and nothing waits to be written',
        (tester) async {
      await pump(tester, pending: 2, dismissed: everythingDismissed);
      expectNoOrdinaryHint();
      await start(tester, Hint.automaticSynthesis);

      expectOnlyTour(Hint.automaticSynthesis);
      expect(find.text('Tip 3 of 10'), findsOneWidget);
      final banner = tester.getRect(find.byKey(const Key('pending_synthesis_batch_banner')));
      expect(tester.getTopLeft(tourBubble(Hint.automaticSynthesis)).dy, greaterThanOrEqualTo(banner.bottom));
      expect(tester.getTopLeft(tourBubble(Hint.automaticSynthesis)).dy, lessThan(banner.bottom + 24),
          reason: 'directly under it');
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('automatic synthesis tells the numbers of the settings now', (tester) async {
      await pump(tester, pending: 2, dismissed: everythingDismissed, settings: const SynthesisSettings(noteThreshold: 4, inactivityMinutes: 20));
      await start(tester, Hint.automaticSynthesis);
      expect(find.textContaining('after 4 thoughts, or 20 minutes after the last one'), findsOneWidget);
      await unmount(tester);
    });

    for (final tip in [Hint.editHasMore, Hint.mergeNotes, Hint.workLine]) {
      testWidgets('${tip.id} sits at the top, above the notes, though it was dismissed and is not due', (tester) async {
        // One note: merging is not due; Read mode with the note closed: Edit has more is not due either.
        await pump(
          tester,
          notes: [note('a', 1), note('b', 2)],
          prefs: const NotesViewPrefs(readMode: true, notesOpenByDefault: false),
          dismissed: everythingDismissed,
        );
        await start(tester, tip);
        expectOnlyTour(tip);
        expect(find.text(hintText(tip).plain), findsOneWidget);
        expect(tester.getBottomLeft(tourBubble(tip)).dy, lessThanOrEqualTo(tester.getTopLeft(card('b')).dy));
        expect(tester.getTopLeft(tourBubble(tip)).dy,
            greaterThanOrEqualTo(tester.getBottomLeft(find.byKey(const Key('synthesis_mode_toggle'))).dy));
        // Only its words, except the tip about work: it has its field and Save since the user's decision of
        // 2026-12-13 ("yes add the field and save option there"); until then it showed its words alone too.
        // Never Not now, which belongs to the one-time hint.
        expect(find.byType(TextField), tip == Hint.workLine ? findsOneWidget : findsNothing);
        expect(find.text(workLineSaveLabel), tip == Hint.workLine ? findsOneWidget : findsNothing);
        expect(find.text(workLineNotNowLabel), findsNothing);
        expect(tester.takeException(), isNull);
        await unmount(tester);
      });
    }

    testWidgets('the first note sits under the first listed note, with that note\'s number of thoughts, though dismissed',
        (tester) async {
      await pump(tester, notes: [note('a', 1, thoughts: 1), note('b', 2, thoughts: 3)], dismissed: everythingDismissed);
      await start(tester, Hint.firstNote);

      expectOnlyTour(Hint.firstNote);
      expect(find.textContaining('From 3 thoughts shows what you said.'), findsOneWidget);
      expect(find.textContaining('press Move Out'), findsOneWidget);
      final first = tester.getRect(card('b'));
      final box = tester.getRect(tourBubble(Hint.firstNote));
      expect(box.top, greaterThanOrEqualTo(first.bottom));
      expect(box.top, lessThan(first.bottom + 16));
      expect(tester.getTopLeft(card('a')).dy, greaterThan(box.bottom), reason: 'the older note is below it');
      await unmount(tester);
    });

    testWidgets('the first note of one thought does not speak of Move Out', (tester) async {
      await pump(tester, notes: [note('a', 1, thoughts: 1)], dismissed: everythingDismissed);
      await start(tester, Hint.firstNote);
      expect(find.textContaining('From 1 thought shows what you said.'), findsOneWidget);
      expect(find.textContaining('Move Out'), findsNothing);
      await unmount(tester);
    });

    for (final tip in [Hint.folderDescription, Hint.unreadDot]) {
      testWidgets('${tip.id} sits under the first listed note, though no note was moved and none is unread', (tester) async {
        await pump(tester, notes: [note('a', 1), note('b', 2)], dismissed: everythingDismissed);
        await start(tester, tip);

        expectOnlyTour(tip);
        expect(find.text(hintText(tip).plain), findsOneWidget);
        final first = tester.getRect(card('b'));
        final box = tester.getRect(tourBubble(tip));
        expect(box.top, greaterThanOrEqualTo(first.bottom));
        expect(box.top, lessThan(first.bottom + 16));
        expect(tester.getTopLeft(card('a')).dy, greaterThan(box.bottom));
        // Only its words: no Edit description, no Got it.
        expect(find.text(editDescriptionLabel), findsNothing);
        expect(find.text(gotItLabel), findsNothing);
        await unmount(tester);
      });
    }

    testWidgets('the options of Edit sit under the actions of the first listed note when Edit is on and it is open',
        (tester) async {
      await pump(tester, notes: [note('a', 1), note('b', 2)], prefs: openEditPrefs, dismissed: everythingDismissed);
      await start(tester, Hint.editOptions);

      expectOnlyTour(Hint.editOptions);
      expect(find.textContaining('Join it with another note.'), findsOneWidget, reason: 'two notes: the Merge chip is there');
      final actions = tester.getRect(find.byKey(const Key('edit_text_button_b')));
      final box = tester.getRect(tourBubble(Hint.editOptions));
      expect(box.top, greaterThanOrEqualTo(actions.bottom));
      expect(tester.getTopLeft(find.byKey(const Key('note_text_tap_b'))).dy, greaterThanOrEqualTo(box.bottom),
          reason: 'above the text of the note');
      await unmount(tester);
    });

    testWidgets('the options of Edit tell of no Merge chip when one note is all there is', (tester) async {
      await pump(tester, notes: [note('a', 1)], prefs: openEditPrefs, dismissed: everythingDismissed);
      await start(tester, Hint.editOptions);
      expect(find.byKey(const Key('merge_button_a')), findsNothing);
      expect(find.textContaining('Join it with another note.'), findsNothing);
      await unmount(tester);
    });

    testWidgets('the options of Edit sit under the first listed note in Read mode', (tester) async {
      await pump(tester, notes: [note('a', 1), note('b', 2)], prefs: openReadPrefs, dismissed: everythingDismissed);
      await start(tester, Hint.editOptions);
      expectOnlyTour(Hint.editOptions);
      final first = tester.getRect(card('b'));
      final box = tester.getRect(tourBubble(Hint.editOptions));
      expect(box.top, greaterThanOrEqualTo(first.bottom));
      expect(box.top, lessThan(first.bottom + 16));
      expect(find.byKey(const Key('edit_text_button_b')), findsNothing, reason: 'the tour did not switch to Edit');
      await unmount(tester);
    });

    testWidgets('the options of Edit sit under the first listed note in Edit mode with the note closed', (tester) async {
      await pump(
        tester,
        notes: [note('a', 1), note('b', 2)],
        prefs: const NotesViewPrefs(readMode: false, notesOpenByDefault: false),
        dismissed: everythingDismissed,
      );
      await start(tester, Hint.editOptions);
      expectOnlyTour(Hint.editOptions);
      final first = tester.getRect(card('b'));
      final box = tester.getRect(tourBubble(Hint.editOptions));
      expect(box.top, greaterThanOrEqualTo(first.bottom));
      expect(box.top, lessThan(first.bottom + 16));
      expect(find.byKey(const Key('edit_text_button_b')), findsNothing, reason: 'the tour did not open the note');
      await unmount(tester);
    });

    for (final tip in [Hint.firstNote, Hint.folderDescription, Hint.unreadDot, Hint.editOptions]) {
      testWidgets('${tip.id} falls back to the top when no note exists', (tester) async {
        await pump(tester, dismissed: everythingDismissed);
        await start(tester, tip);
        expectOnlyTour(tip);
        // No note, so no Merge chip for the options of Edit to tell of.
        expect(find.text(hintText(tip, mergeChipShown: false).plain), findsOneWidget);
        expect(tester.getTopLeft(tourBubble(tip)).dy,
            greaterThanOrEqualTo(tester.getBottomLeft(find.byKey(const Key('synthesis_mode_toggle'))).dy));
        expect(tester.takeException(), isNull);
        await unmount(tester);
      });
    }

    testWidgets('a tip at a note falls back to the top when the folder shown lists no note', (tester) async {
      await pump(tester, notes: [note('a', 1, folder: 'Work')], dismissed: everythingDismissed);
      await tapAndSettle(tester, find.byKey(const Key('synthesis_folder_button')));
      await tapAndSettle(tester, find.byKey(const Key('folder_panel_row_Journal')));
      expect(card('a'), findsNothing);
      await start(tester, Hint.firstNote);
      expectOnlyTour(Hint.firstNote);
      expect(find.textContaining('From 2 thoughts shows what you said.'), findsOneWidget, reason: 'no note to count: the longest');
      await unmount(tester);
    });

    testWidgets('a tip of Capture shows nothing on Synthesis, and no ordinary hint either', (tester) async {
      await pump(tester, notes: [note('a', 1)]);
      expectOnly(Hint.firstNote);
      await start(tester, Hint.firstThought);
      expectOnlyTour(null);
      expectNoOrdinaryHint();
      await unmount(tester);
    });

    testWidgets('no ordinary hint is shown, and the one due is back, not dismissed, when the tour ends', (tester) async {
      await pump(tester, notes: [note('a', 1, unread: true), note('b', 2, unread: true)], prefs: openReadPrefs);
      expectOnly(Hint.firstNote);

      await start(tester, Hint.mergeNotes);
      expectNoOrdinaryHint();
      expectOnlyTour(Hint.mergeNotes);

      tour().end();
      await tester.pumpAndSettle();
      expectOnlyTour(null);
      expectOnly(Hint.firstNote);
      expect(hints.stored, isEmpty);
      expect(hints.saves, 0);
      await unmount(tester);
    });

    testWidgets('the hint about a move is not shown during the tour either, and is shown after it', (tester) async {
      await pump(tester, notes: [note('a', 1), note('b', 2)], prefs: openEditPrefs, dismissed: allBut([Hint.folderDescription]));
      await moveTo(tester, 'a', 'Personal');
      expectOnly(Hint.folderDescription);

      await start(tester, Hint.mergeNotes);
      expectNoOrdinaryHint();
      expect(hints.stored, allBut([Hint.folderDescription]));
      await unmount(tester);
    });

    testWidgets('a tap on the tour\'s bubble dismisses nothing and stores nothing', (tester) async {
      await pump(tester, notes: [note('a', 1)]);
      await start(tester, Hint.firstNote);
      await tapAndSettle(tester, find.textContaining('Your first note.'));
      expectOnlyTour(Hint.firstNote);
      expect(container.read(tipsTourProvider), Hint.firstNote);
      expect(hints.stored, isEmpty);
      expect(hints.saves, 0);
      await unmount(tester);
    });

    testWidgets('being in Edit mode while the tour is on does not dismiss Edit has more: it is found afterwards',
        (tester) async {
      await pump(
        tester,
        notes: [note('a', 1)],
        prefs: const NotesViewPrefs(readMode: false, notesOpenByDefault: false),
        dismissed: {Hint.firstNote},
        tour: Hint.mergeNotes,
      );
      expect(hints.stored, {Hint.firstNote}, reason: 'the tour dismisses nothing, and nothing is dismissed for the user during it');
      expect(hints.saves, 0);

      tour().end();
      await tester.pumpAndSettle();
      expect(hints.stored, contains(Hint.editHasMore), reason: 'in Edit mode they have found it, as ever');
      await unmount(tester);
    });

    testWidgets('opens no note, switches no mode, reads nothing', (tester) async {
      await pump(
        tester,
        notes: [note('a', 1, unread: true), note('b', 2, unread: true)],
        prefs: const NotesViewPrefs(readMode: true, notesOpenByDefault: false),
        dismissed: everythingDismissed,
      );
      for (final tip in [Hint.firstNote, Hint.editOptions, Hint.unreadDot, Hint.mergeNotes]) {
        await start(tester, tip);
        expectOnlyTour(tip);
      }
      expect(find.byKey(const Key('note_text_tap_b')), findsNothing, reason: 'no note was opened');
      expect(container.read(notesViewPrefsProvider).readMode, isTrue);
      expect(container.read(notesViewPrefsProvider).notesOpenByDefault, isFalse);
      expect(container.read(synthesisRepositoryProvider).where((n) => n.isUnread), hasLength(2), reason: 'nothing was read');
      await unmount(tester);
    });

    testWidgets('Next walks from the tip about automatic synthesis to the first note, the bubble moving to its place',
        (tester) async {
      await pump(tester, notes: [note('a', 1)], pending: 2, dismissed: everythingDismissed);
      await start(tester, Hint.automaticSynthesis);
      expectOnlyTour(Hint.automaticSynthesis);

      await tapAndSettle(tester, find.byKey(TourHintBubble.nextKey));
      expectOnlyTour(Hint.firstNote);
      expect(find.text('Tip 4 of 10'), findsOneWidget);
      expect(tester.getTopLeft(tourBubble(Hint.firstNote)).dy, greaterThanOrEqualTo(tester.getBottomLeft(card('a')).dy));
      await unmount(tester);
    });

    testWidgets('the last tip has Done and no Next, and Done ends the tour', (tester) async {
      await pump(tester, notes: [note('a', 1)], dismissed: everythingDismissed);
      await start(tester, Hint.workLine);
      expect(find.byKey(TourHintBubble.doneKey), findsOneWidget);
      expect(find.byKey(TourHintBubble.nextKey), findsNothing);
      expect(find.byKey(TourHintBubble.endKey), findsNothing);
      expect(find.text('Tip 10 of 10'), findsOneWidget);
      await tapAndSettle(tester, find.byKey(TourHintBubble.doneKey));
      expectOnlyTour(null);
      expect(container.read(tipsTourProvider), isNull);
      await unmount(tester);
    });

    testWidgets('End tour ends it, and the user changing tabs ends it', (tester) async {
      await pump(tester, notes: [note('a', 1)], dismissed: everythingDismissed);
      await start(tester, Hint.firstNote);
      await tapAndSettle(tester, find.byKey(TourHintBubble.endKey));
      expectOnlyTour(null);

      await start(tester, Hint.firstNote);
      expectOnlyTour(Hint.firstNote);
      container.read(selectedShellTabProvider.notifier).select(ShellTab.capture);
      await tester.pumpAndSettle();
      expectOnlyTour(null);
      expect(container.read(tipsTourProvider), isNull);
      await unmount(tester);
    });

    testWidgets('ordinary hints have no Next, no End tour and no caption', (tester) async {
      await pump(tester, notes: [note('a', 1)]);
      expectOnly(Hint.firstNote);
      expect(find.text('Next'), findsNothing);
      expect(find.text('End tour'), findsNothing);
      expect(find.text('Done'), findsNothing);
      expect(find.textContaining('Tip '), findsNothing);
      expect(find.text('Got it'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('takes the list back to the top when a step starts, so the bubble is in view', (tester) async {
      await pump(
        tester,
        notes: [for (var i = 1; i <= 12; i++) note('n$i', i)],
        prefs: const NotesViewPrefs(readMode: true, notesOpenByDefault: false),
        dismissed: everythingDismissed,
        height: 800,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(card('n12'), findsNothing, reason: 'the newest is scrolled out of view');

      await start(tester, Hint.firstNote);
      final box = tester.getRect(tourBubble(Hint.firstNote));
      expect(box.top, greaterThanOrEqualTo(0));
      expect(box.bottom, lessThanOrEqualTo(800));
      expect(card('n12'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('scrolls itself into view when the first note is open and tall, the tip being below the fold',
        (tester) async {
      final tall = SynthesisCluster(
        clusterId: 'tall',
        sequenceNumber: '#S-09',
        folder: 'Work',
        synthesizedContent: '# A long note\n\n${List.filled(40, 'A paragraph of the long note that fills the screen.\n').join('\n')}',
        sessionStart: DateTime(2026, 11, 20, 12),
        sessionEnd: DateTime(2026, 11, 20, 12, 5),
        sessionDuration: const Duration(minutes: 5),
        originNotes: const [],
      );
      await pump(tester, notes: [tall], prefs: openReadPrefs, dismissed: everythingDismissed, height: 640);
      await start(tester, Hint.firstNote);
      await tester.pumpAndSettle();
      final box = tester.getRect(tourBubble(Hint.firstNote));
      expect(box.bottom, lessThanOrEqualTo(640), reason: 'the bubble is on screen, not below it');
      expect(box.top, greaterThanOrEqualTo(0));
      await unmount(tester);
    });

    testWidgets('fits a 360 dp wide screen at 1.3 times the text size, under a note', (tester) async {
      await pump(tester, notes: [note('a', 1)], dismissed: everythingDismissed, textScale: 1.3);
      await start(tester, Hint.firstNote);
      final box = tester.getRect(tourBubble(Hint.firstNote));
      expect(box.left, greaterThanOrEqualTo(0));
      expect(box.right, lessThanOrEqualTo(360));
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });
  });
}

/// Answers when the test says so.
class _SlowStore implements DismissedHintsStore {
  final stored = Completer<Set<Hint>?>();

  @override
  Future<Set<Hint>?> load() => stored.future;

  @override
  Future<void> save(Set<Hint> hints) async {}
}
