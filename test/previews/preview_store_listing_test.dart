import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/screen_names.dart';
import 'package:eudaemonia/features/introduction/domain/introduction_content.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import '../../previews/preview_entries.dart';
import '../../previews/preview_gallery.dart';
import '../../previews/store_listing_data.dart';
import '../../previews/synthesis_preview_data.dart';
import 'preview_test_harness.dart';

/// The `store listing` entry of the previews (the user, 2026-12-14: "for the screenshots keep the example of
/// mom's birthday itself. don't let any other information creep in."): the production app on the introduction's
/// one example, and the launcher that shows it with no gallery strip, from which the pictures of the store
/// listing are taken (skill `eudaemonia-store-release`).
void main() {
  setUpAll(loadPhoneFonts);

  /// The shape of the pictures: 1080 x 1920 pixels at the emulator's 420 dpi.
  const pictureSize = Size(411, 731);

  /// The launcher's app (`main_store_screenshots.dart`): the entry alone, no strip.
  Future<void> pumpLauncher(WidgetTester tester) async {
    tester.view.physicalSize = pictureSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(PreviewEntryHost(entry: PreviewEntries.storeListing));
    await settle(tester);
  }

  /// Every text on screen, in one string (a `Text` draws through a `RichText`, so each is read once).
  String shown(WidgetTester tester) =>
      [for (final text in tester.widgetList<RichText>(find.byType(RichText))) text.text.toPlainText()].join('\n');

  group('the data set', () {
    final data = StoreListingData.build();

    test('holds the three thoughts of the introduction, in their order, and no other', () {
      expect([for (final t in data.thoughts) t.correctedText], [for (final t in IntroductionExample.thoughts) t.text]);
      expect([for (final t in data.thoughts) t.isWritten], [for (final t in IntroductionExample.thoughts) t.written]);
      expect([for (final t in data.thoughts) t.dailySequenceNumber], [1, 2, 3]);
      expect(data.thoughts.every((t) => t.state == ThoughtState.synthesized && t.isRead), isTrue);
      expect(data.queue, isEmpty);
    });

    test('holds the one note of the introduction, written from the three, read, in its folder', () {
      final note = data.notes.single;
      expect(note.folder, IntroductionExample.folder);
      expect(note.label, '#N-01');
      expect(note.isUnread, isFalse);
      expect(note.isReprocessing, isFalse);
      expect([for (final o in note.originNotes) o.cleanedText], [for (final t in IntroductionExample.thoughts) t.text]);
      expect(
        note.synthesizedContent,
        "**Mom's birthday**\n\nMom's birthday is on the 14th.\n\n**To do**\n"
        '- [ ] Book a table at the Italian place she likes.\n- [ ] Order a chocolate cake, no nuts.',
      );
    });

    test('is dated this morning, so the day reads as today and nothing is from another day', () {
      final now = DateTime.now();
      for (final t in data.thoughts) {
        expect(DateTime(t.createdAt!.year, t.createdAt!.month, t.createdAt!.day), DateTime(now.year, now.month, now.day));
        expect(t.createdAt!.hour, 9);
      }
    });

    // The user, 2026-12-14: "in the folder view show a nested folder view instead of the default current view."
    test('has the folders of a new install with two folders inside Work, and none of the mock folders', () {
      expect([for (final f in StoreListingData.folders) f.name],
          ['Work', 'Clients', 'Projects', 'Personal', 'Journal', 'Uncategorized']);
      expect([for (final f in StoreListingData.folders) if (f.parent != null) '${f.name} in ${f.parent}'],
          ['Clients in Work', 'Projects in Work']);
      expect([for (final f in StoreListingData.folders) if (f.parent == null) f], defaultFolders);
      expect(StoreListingData.insideWork.every((f) => f.description.isNotEmpty), isTrue);
      expect(SynthesisPreviewData.folderNames, contains('Atlas'));
      expect([for (final f in StoreListingData.folders) f.name], isNot(contains('Atlas')));
    });

    test('files nothing in the folders inside Work: the one note stays where the introduction shows it', () {
      expect(data.notes.single.folder, 'Personal');
    });
  });

  // The user, 2026-12-14: "add a small note so that we can see the merge option". For one picture only.
  group('the data set with a second note', () {
    final data = StoreListingData.build();
    final two = StoreListingData.build(secondNote: true);

    test('holds the example unchanged and one more note, of the day before, with its three thoughts', () {
      expect(two.notes, hasLength(2));
      expect(two.notes.first.synthesizedContent, data.notes.single.synthesizedContent);
      expect(two.notes.first.label, '#N-01');
      final second = two.notes.last;
      expect(second.synthesizedContent, startsWith('**Kitchen tap**'));
      expect(second.label, '#N-01', reason: 'the first note of its own day');
      expect(second.folder, 'Personal');
      expect(second.isUnread, isFalse);
      expect([for (final o in second.originNotes) o.cleanedText], [for (final t in StoreListingData.secondNoteThoughts) t.text]);
      expect(two.thoughts, hasLength(6));
      expect({for (final t in two.thoughts) t.id}, hasLength(6));
      final today = DateTime.now();
      final dayBefore = DateTime(today.year, today.month, today.day - 1);
      for (final t in two.thoughts.take(3)) {
        expect(DateTime(t.createdAt!.year, t.createdAt!.month, t.createdAt!.day), dayBefore);
      }
      expect(two.queue, isEmpty);
    });

    test('is not what the other pictures run on', () {
      expect(PreviewEntries.byId(PreviewEntries.storeListingId).world!.storeListingSecondNote, isFalse);
      expect(PreviewEntries.byId(PreviewEntries.storeListingSecondNoteId).world!.storeListingSecondNote, isTrue);
      expect(PreviewEntries.byId(PreviewEntries.storeListingSecondNoteId).world!.storeListing, isTrue);
      expect(data.notes, hasLength(1));
    });

    testWidgets('Edit mode shows Merge on the note, which the one-note app does not', (tester) async {
      tester.view.physicalSize = pictureSize;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(PreviewEntryHost(entry: PreviewEntries.storeListingSecondNote));
      await settle(tester);
      await tester.tap(find.text(notesScreenName));
      await settle(tester);
      await tester.tap(find.text(IntroductionExample.noteTitle));
      await settle(tester);
      await tester.tap(find.text('Edit'));
      await settle(tester);
      expect(find.byKey(const Key('merge_button_store-listing-note')), findsOneWidget);
      expect(find.text('Kitchen tap'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);

      await pumpLauncher(tester);
      await tester.tap(find.text(notesScreenName));
      await settle(tester);
      await tester.tap(find.text(IntroductionExample.noteTitle));
      await settle(tester);
      await tester.tap(find.text('Edit'));
      await settle(tester);
      expect(find.byKey(const Key('merge_button_store-listing-note')), findsNothing);
      await leavePreview(tester);
    });
  });

  group('the entry', () {
    test('is listed among the screens of the app and runs on the store listing world', () {
      final entry = PreviewEntries.byId(PreviewEntries.storeListingId);
      expect(PreviewEntries.production.map((e) => e.id), contains(PreviewEntries.storeListingId));
      expect(entry.world!.storeListing, isTrue);
      expect(PreviewEntries.byId(PreviewEntries.appId).world!.storeListing, isFalse);
    });

    testWidgets('shows in the gallery like every other entry', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.storeListingId, size: const Size(360, 800));
      expect(find.byKey(const Key('preview_gallery_menu')), findsOneWidget);
      expect(find.textContaining("Mom's birthday"), findsWidgets);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });
  });

  group('the launcher for the pictures', () {
    testWidgets('shows the app alone: no gallery strip', (tester) async {
      await pumpLauncher(tester);
      expect(find.byType(PreviewGallery), findsNothing);
      expect(find.byKey(const Key('preview_gallery_menu')), findsNothing);
      expect(find.text(thoughtsScreenName), findsOneWidget);
      expect(find.text(notesScreenName), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('both screens hold the example and not a word of the other entries, at the shape of the pictures',
        (tester) async {
      await pumpLauncher(tester);
      final others = SynthesisPreviewData.build();

      await tester.tap(find.text(thoughtsScreenName));
      await settle(tester);
      final thoughts = shown(tester);
      for (final t in IntroductionExample.thoughts) {
        expect(thoughts, contains(t.text));
      }
      expect('Synthesized in #N-01'.allMatches(thoughts), hasLength(3));
      for (final t in others.thoughts) {
        expect(thoughts, isNot(contains(t.correctedText)));
      }
      expect(tester.takeException(), isNull);

      await tester.tap(find.text(notesScreenName));
      await settle(tester);
      // The one note is listed closed, by its label, title, folder and time; a tap opens it.
      await tester.tap(find.text(IntroductionExample.noteTitle));
      await settle(tester);
      final notes = shown(tester);
      expect(notes, contains(IntroductionExample.noteTitle));
      expect(notes, contains(IntroductionExample.noteText));
      for (final task in IntroductionExample.noteTasks) {
        expect(notes, contains(task));
      }
      expect(notes, contains(IntroductionExample.noteOrigin));
      expect(notes, contains('#N-01'));
      expect(notes, isNot(contains('#N-02')));
      for (final n in others.notes) {
        expect(notes, isNot(contains(n.synthesizedContent.split('\n').first.replaceAll('*', ''))));
      }
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });
  });
}
