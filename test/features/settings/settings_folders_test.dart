import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/settings/presentation/folder_texts.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';

import 'settings_test_harness.dart';

void main() {
  setUp(mockHardwareChannel);

  late InMemoryFolderStore store;
  late ProviderContainer container;

  setUp(() => store = InMemoryFolderStore());

  Future<void> pumpFolders(WidgetTester tester) async {
    // Tall enough that the whole screen fits without scrolling; the Write tile row (user decision 2026-12-04) made it longer.
    // TASK-166: the choice of how many thoughts start Synthesis reads `3 thoughts`, which makes its row a little
    // taller; the window is taller by as much so that the whole of Settings is still built.
    container = await pumpSettingsScreen(tester, folderStore: store, height: 3600);
    await container.read(foldersProvider.notifier).loaded;
    await tester.pumpAndSettle();
  }

  Finder row(String name) => find.byKey(Key('settings_folder_row_$name'));
  List<String> names() => [for (final f in container.read(foldersProvider)) f.name];

  Future<void> openRow(WidgetTester tester, String name) async {
    await tester.ensureVisible(row(name));
    await tester.tap(row(name));
    await tester.pumpAndSettle();
  }

  Future<void> openAdd(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('settings_add_folder_row')));
    await tester.tap(find.byKey(const Key('settings_add_folder_row')));
    await tester.pumpAndSettle();
  }

  Future<void> typeName(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const Key('folder_name_field')), text);
    await tester.pump();
  }

  Future<void> typeDescription(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const Key('folder_description_field')), text);
    await tester.pump();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('folder_save_button')));
    await tester.tap(find.byKey(const Key('folder_save_button')));
    await tester.pumpAndSettle();
  }

  String? errorText(WidgetTester tester) {
    final finder = find.byKey(const Key('folder_error_text'));
    return finder.evaluate().isEmpty ? null : tester.widget<Text>(finder).data;
  }

  group('folder list', () {
    testWidgets('shows the intro, every folder with its description and an edit affordance', (tester) async {
      await pumpFolders(tester);

      expect(find.text('FOLDERS'), findsOneWidget);
      expect(
        find.text('Synthesis files each note in one of these folders. The description tells it what belongs there.'),
        findsOneWidget,
      );
      final list = find.byKey(const Key('settings_folder_list'));
      for (final folder in defaultFolders) {
        expect(find.descendant(of: list, matching: find.text(folder.name)), findsOneWidget);
        final description = tester.widget<Text>(find.descendant(of: list, matching: find.text(folder.description)));
        expect(description.maxLines, 2);
        expect(description.overflow, TextOverflow.ellipsis);
      }
      final name = tester.widget<Text>(find.descendant(of: list, matching: find.text('Work')));
      expect(name.style!.fontWeight, FontWeight.w700);
      expect(find.descendant(of: row('Work'), matching: find.byIcon(Icons.edit_outlined)), findsOneWidget);
      expect(find.text('Add folder'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows stored folders and their own descriptions', (tester) async {
      store.stored = const [
        FolderDefinition(name: 'Garden', description: 'plants and seeds.'),
        FolderDefinition(name: 'Uncategorized', description: 'ignored: fixed by the app.'),
      ];
      await pumpFolders(tester);

      expect(names(), ['Garden', 'Uncategorized']);
      expect(find.text('plants and seeds.'), findsOneWidget);
      expect(find.text('Work'), findsNothing);
    });
  });

  group('add', () {
    testWidgets('Add folder opens an empty editor; Save adds the folder at once', (tester) async {
      await pumpFolders(tester);
      await openAdd(tester);

      expect(find.text('New folder'), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const Key('folder_name_field'))).controller!.text, isEmpty);
      expect(find.byKey(const Key('folder_delete_button')), findsNothing);
      // Counters show the limits.
      expect(find.text('0/$maxFolderNameLength'), findsOneWidget);
      expect(find.text('0/$maxFolderDescriptionLength'), findsOneWidget);

      await typeName(tester, 'Garden');
      await typeDescription(tester, 'plants, the allotment, seeds.');
      await save(tester);

      expect(find.byKey(const Key('folder_name_field')), findsNothing, reason: 'sheet closed');
      expect(names(), ['Work', 'Personal', 'Journal', 'Garden', 'Uncategorized']);
      expect(find.text('plants, the allotment, seeds.'), findsOneWidget);
      expect(row('Garden'), findsOneWidget);
      expect(store.stored!.map((f) => f.name), contains('Garden'));
    });

    testWidgets('an empty name says to give the folder a name and keeps the editor open', (tester) async {
      await pumpFolders(tester);
      await openAdd(tester);
      await typeDescription(tester, 'something');
      await save(tester);

      expect(errorText(tester), 'Give the folder a name.');
      expect(names(), ['Work', 'Personal', 'Journal', 'Uncategorized']);
    });

    testWidgets('a name already in use says so, whatever the case', (tester) async {
      await pumpFolders(tester);
      await openAdd(tester);
      await typeName(tester, 'journal');
      await save(tester);
      // User decision 2026-12-09 (`fold-keywords`, FR11.41): the first Save of a new folder with an empty description asks for keywords; the second Save saves it as before.
      await save(tester);

      expect(errorText(tester), 'There is already a folder with this name.');
      expect(find.byKey(const Key('folder_name_field')), findsOneWidget);
    });

    testWidgets('the limit is enforced while typing and shown by the counters', (tester) async {
      await pumpFolders(tester);
      await openAdd(tester);

      await typeName(tester, 'x' * 40);
      // User decision 2026-12-09, FR11.41: the limit is 300 characters, where it was 200; this typed 300 to
      // see the field stop at the limit, so it types more than the limit now.
      await typeDescription(tester, 'y' * (maxFolderDescriptionLength + 100));

      expect(find.text('$maxFolderNameLength/$maxFolderNameLength'), findsOneWidget);
      expect(find.text('$maxFolderDescriptionLength/$maxFolderDescriptionLength'), findsOneWidget);
    });

    // User decision 2026-12-07 (`c-levels`, FR11.40: "a folder may contain folders; there is no third
    // level"): the limit is 24 folders in total, where it was 12; the hint names the new number (here
    // and in the two tests below that quoted "12").
    testWidgets('at the limit Add folder is disabled with a hint', (tester) async {
      store.stored = [
        for (var i = 1; i < maxFolderCount; i++) FolderDefinition(name: 'Folder $i', description: 'd$i'),
      ];
      await pumpFolders(tester);

      expect(container.read(foldersProvider), hasLength(maxFolderCount));
      expect(find.text('You can have up to 24 folders.'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('settings_add_folder_row')));
      await tester.tap(find.byKey(const Key('settings_add_folder_row')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('folder_name_field')), findsNothing);
    });

    testWidgets('below the limit there is no hint', (tester) async {
      await pumpFolders(tester);
      expect(find.text('You can have up to 24 folders.'), findsNothing);
      expect(find.byKey(const Key('settings_folder_limit_hint')), findsNothing);
    });
  });

  group('edit', () {
    testWidgets('the editor starts filled with the folder; a new description is saved without renaming',
        (tester) async {
      await pumpFolders(tester);
      await openRow(tester, 'Work');

      expect(find.text('Edit folder'), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const Key('folder_name_field'))).controller!.text, 'Work');
      expect(
        tester.widget<TextField>(find.byKey(const Key('folder_description_field'))).controller!.text,
        defaultFolders.first.description,
      );

      await typeDescription(tester, 'the day job and clients.');
      await save(tester);

      expect(names(), ['Work', 'Personal', 'Journal', 'Uncategorized']);
      expect(find.text('the day job and clients.'), findsOneWidget);
    });

    testWidgets('a new name renames the folder in the list at once', (tester) async {
      await pumpFolders(tester);
      await openRow(tester, 'Personal');
      await typeName(tester, 'Home');
      await save(tester);

      expect(names(), ['Work', 'Home', 'Journal', 'Uncategorized']);
      expect(find.byKey(const Key('settings_folder_row_Home')), findsOneWidget);
      expect(row('Personal'), findsNothing);
    });

    testWidgets('changing both renames first, then updates the description under the new name', (tester) async {
      await pumpFolders(tester);
      await openRow(tester, 'Journal');
      await typeName(tester, 'Diary');
      await typeDescription(tester, 'how I feel.');
      await save(tester);

      final diary = container.read(foldersProvider).firstWhere((f) => f.name == 'Diary');
      expect(diary.description, 'how I feel.');
      expect(names(), ['Work', 'Personal', 'Diary', 'Uncategorized']);
    });

    testWidgets('renaming to a taken name shows the message and changes nothing', (tester) async {
      await pumpFolders(tester);
      await openRow(tester, 'Work');
      await typeName(tester, 'Personal');
      await typeDescription(tester, 'should not be saved either.');
      await save(tester);

      expect(errorText(tester), 'There is already a folder with this name.');
      expect(names(), ['Work', 'Personal', 'Journal', 'Uncategorized']);
      expect(container.read(foldersProvider).first.description, defaultFolders.first.description);
    });

    testWidgets('an emptied name asks for a name', (tester) async {
      await pumpFolders(tester);
      await openRow(tester, 'Work');
      await typeName(tester, '   ');
      await save(tester);

      expect(errorText(tester), 'Give the folder a name.');
    });

    testWidgets('after a refused change a corrected Save goes through', (tester) async {
      await pumpFolders(tester);
      await openRow(tester, 'Work');
      await typeName(tester, 'Journal');
      await save(tester);
      expect(errorText(tester), isNotNull);

      await typeName(tester, 'Office');
      await save(tester);

      expect(names(), ['Office', 'Personal', 'Journal', 'Uncategorized']);
    });
  });

  group('delete', () {
    testWidgets('Delete folder asks first, naming where notes go; Cancel keeps the folder', (tester) async {
      await pumpFolders(tester);
      await openRow(tester, 'Personal');
      await tester.ensureVisible(find.byKey(const Key('folder_delete_button')));
      await tester.tap(find.byKey(const Key('folder_delete_button')));
      await tester.pumpAndSettle();

      expect(find.text('Notes in "Personal" will move to Uncategorized.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('folder_delete_cancel')));
      await tester.pumpAndSettle();

      expect(names(), contains('Personal'));
      expect(find.byKey(const Key('folder_name_field')), findsOneWidget, reason: 'editor still open');
    });

    testWidgets('confirming removes the folder from the list at once', (tester) async {
      await pumpFolders(tester);
      await openRow(tester, 'Personal');
      await tester.ensureVisible(find.byKey(const Key('folder_delete_button')));
      await tester.tap(find.byKey(const Key('folder_delete_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('folder_delete_confirm')));
      await tester.pumpAndSettle();

      expect(names(), ['Work', 'Journal', 'Uncategorized']);
      expect(row('Personal'), findsNothing);
      expect(find.byKey(const Key('folder_name_field')), findsNothing, reason: 'sheet closed');
    });
  });

  group('Uncategorized', () {
    testWidgets('opens read-only with its description and the note, and cannot be saved or deleted', (tester) async {
      await pumpFolders(tester);
      expect(find.descendant(of: row('Uncategorized'), matching: find.byIcon(Icons.lock_outline)), findsOneWidget);
      await openRow(tester, 'Uncategorized');

      expect(
        tester.widget<Text>(find.byKey(const Key('folder_readonly_description'))).data,
        defaultFolders.last.description,
      );
      expect(find.text('Catches whatever fits no other folder. It cannot be changed.'), findsOneWidget);
      expect(find.byKey(const Key('folder_name_field')), findsNothing);
      expect(find.byKey(const Key('folder_description_field')), findsNothing);
      expect(find.byKey(const Key('folder_save_button')), findsNothing);
      expect(find.byKey(const Key('folder_delete_button')), findsNothing);
    });
  });

  group('default style', () {
    Finder styleField() => find.byKey(const Key('folder_style_field'));

    Future<void> pickStyle(WidgetTester tester, String label) async {
      await tester.ensureVisible(styleField());
      await tester.tap(styleField());
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    String? rowStyle(WidgetTester tester, String name) {
      final finder = find.byKey(Key('settings_folder_style_$name'));
      return finder.evaluate().isEmpty ? null : tester.widget<Text>(finder).data;
    }

    // User decision 2026-12-07 (styles): "yes the styles you mentioned at launch are fine. we can hide
    // the rest of them". This test listed all seven styles by label; it lists the offered three.
    testWidgets('the editor lists the offered styles by label, starts on the folder\'s and describes it',
        (tester) async {
      await pumpFolders(tester);
      await openRow(tester, 'Work');

      expect(find.text('Default style'), findsOneWidget);
      expect(find.descendant(of: styleField(), matching: find.text('Organised')), findsOneWidget);
      expect(find.text(noteStyleById('organised').description), findsOneWidget);

      await tester.ensureVisible(styleField());
      await tester.tap(styleField());
      await tester.pumpAndSettle();
      for (final s in offeredNoteStyles) {
        expect(find.text(s.label), findsWidgets, reason: s.id);
      }
      for (final s in noteStyles.where((s) => !offeredNoteStyleIds.contains(s.id))) {
        expect(find.text(s.label), findsNothing, reason: '${s.id} is hidden');
      }
      expect(find.text(manualStyleLabel), findsNothing);
      await tester.tap(find.text('Journal entry').last);
      await tester.pumpAndSettle();
      expect(find.text(noteStyleById('journal').description), findsOneWidget);
    });

    testWidgets('Save stores a changed style; the row then shows it, organised rows show none', (tester) async {
      await pumpFolders(tester);
      expect(rowStyle(tester, 'Work'), isNull);
      await openRow(tester, 'Work');
      await pickStyle(tester, 'Journal entry');
      await save(tester);

      expect(find.byKey(const Key('folder_name_field')), findsNothing, reason: 'sheet closed');
      expect(container.read(foldersProvider).first.defaultStyleId, 'journal');
      expect(store.stored!.first.defaultStyleId, 'journal');
      expect(rowStyle(tester, 'Work'), 'Style: Journal entry');
      expect(rowStyle(tester, 'Personal'), isNull);
    });

    // User decision 2026-12-07 (styles): a folder that already uses a hidden style keeps it and keeps working.
    testWidgets('a folder on a hidden style keeps it when other fields are saved, and the picker lists it as an extra',
        (tester) async {
      store = InMemoryFolderStore(const [
        FolderDefinition(name: 'Notes', description: 'old words.', defaultStyleId: 'professional'),
        FolderDefinition(name: 'Uncategorized', description: 'u'),
      ]);
      await pumpFolders(tester);
      expect(rowStyle(tester, 'Notes'), 'Style: Professional');
      await openRow(tester, 'Notes');
      expect(find.descendant(of: styleField(), matching: find.text('Professional')), findsOneWidget);

      await tester.ensureVisible(styleField());
      await tester.tap(styleField());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('folder_style_option_professional')), findsOneWidget);
      for (final s in offeredNoteStyles) {
        expect(find.byKey(Key('folder_style_option_${s.id}')), findsOneWidget, reason: s.id);
      }
      expect(find.byKey(const Key('folder_style_option_casual')), findsNothing);
      expect(find.byKey(const Key('folder_style_option_bullets')), findsNothing);
      expect(find.byKey(const Key('folder_style_option_concise')), findsNothing);
      Navigator.of(tester.element(find.byKey(const Key('folder_style_option_professional')))).pop();
      await tester.pumpAndSettle();

      await typeDescription(tester, 'new words.');
      await save(tester);

      expect(find.byKey(const Key('folder_name_field')), findsNothing, reason: 'sheet closed');
      final notes = container.read(foldersProvider).firstWhere((f) => f.name == 'Notes');
      expect(notes.defaultStyleId, 'professional');
      expect(notes.description, 'new words.');
      expect(store.stored!.firstWhere((f) => f.name == 'Notes').defaultStyleId, 'professional');
      expect(rowStyle(tester, 'Notes'), 'Style: Professional');
    });

    testWidgets('a new folder is added with the style picked in its editor', (tester) async {
      await pumpFolders(tester);
      await openAdd(tester);
      await typeName(tester, 'Garden');
      // User decision 2026-12-09 (`style-actionable`, "then let's skip it"): this picked 'Actionable next
      // steps', which leaves the pickers; it picks 'Journal entry'.
      await pickStyle(tester, 'Journal entry');
      await save(tester);
      // User decision 2026-12-09 (`fold-keywords`, FR11.41): the first Save of a new folder with an empty description asks for keywords; the second Save saves it as before.
      await save(tester);

      expect(container.read(foldersProvider).firstWhere((f) => f.name == 'Garden').defaultStyleId, 'journal');
      expect(rowStyle(tester, 'Garden'), 'Style: Journal entry');
    });

    testWidgets('renaming and restyling together applies both', (tester) async {
      await pumpFolders(tester);
      await openRow(tester, 'Journal');
      await typeName(tester, 'Diary');
      // User decision 2026-12-07 (styles): this picked 'Casual note', which is hidden now; it picked
      // 'Actionable next steps'. User decision 2026-12-09 (`style-actionable`): that is hidden too. The
      // Journal folder is already on 'journal', so the restyle is to 'Organised'.
      await pickStyle(tester, 'Organised');
      await save(tester);

      final diary = container.read(foldersProvider).firstWhere((f) => f.name == 'Diary');
      expect(diary.defaultStyleId, 'organised');
    });

    testWidgets('Uncategorized keeps its name and description read-only but its style can be changed',
        (tester) async {
      await pumpFolders(tester);
      await openRow(tester, 'Uncategorized');

      expect(find.byKey(const Key('folder_name_field')), findsNothing);
      expect(find.byKey(const Key('folder_description_field')), findsNothing);
      // User decision 2026-12-07 (styles): this picked 'Key points', which is hidden now; it picks 'Journal entry'.
      await pickStyle(tester, 'Journal entry');

      expect(container.read(foldersProvider).last.defaultStyleId, 'journal');
      expect(container.read(foldersProvider).last.description, defaultFolders.last.description);
      await tester.tap(find.byKey(const Key('folder_editor_close')));
      await tester.pumpAndSettle();
      expect(rowStyle(tester, 'Uncategorized'), 'Style: Journal entry');
    });
  });

  group('Original words as a folder default (TASK-122, Round 7, decision 7)', () {
    testWidgets('the folder row names it on the 360 dp screen', (tester) async {
      store = InMemoryFolderStore(const [
        FolderDefinition(name: 'Diary', description: 'days.', defaultStyleId: originalWordsStyleId),
        FolderDefinition(name: 'Uncategorized', description: 'u'),
      ]);
      await pumpFolders(tester);

      final line = find.byKey(const Key('settings_folder_style_Diary'));
      expect(tester.widget<Text>(line).data, 'Style: Original words');
      expect(folderStyleLine(originalWordsStyleId), 'Style: Original words');
      expect(tester.getRect(line).right, lessThanOrEqualTo(360));
      expect(tester.takeException(), isNull);
    });
  });

  group('folder editor guidance (TASK-093, user review 2026-11-27)', () {
    // User decision 2026-12-09 (`fold-keywords`, FR11.41): the help text now says a few keywords are
    // enough; it said 'Add your own words — topics, people, projects — to make it more accurate.'
    testWidgets('the description field says Synthesis reads it to place notes and that a few keywords are enough',
        (tester) async {
      await pumpFolders(tester);
      await openRow(tester, 'Work');

      expect(
        tester.widget<Text>(find.byKey(const Key('folder_description_help'))).data,
        'Synthesis reads this description to decide which notes belong in this folder. A few keywords are enough: topics, people, projects.',
      );
      expect(folderDescriptionHelp, contains('A few keywords are enough'));
    });

    testWidgets('a new folder\'s editor shows it too; Uncategorized, which has no description field, does not',
        (tester) async {
      await pumpFolders(tester);
      await openAdd(tester);
      expect(find.byKey(const Key('folder_description_help')), findsOneWidget);
      await tester.tap(find.byKey(const Key('folder_editor_close')));
      await tester.pumpAndSettle();

      await openRow(tester, 'Uncategorized');
      expect(find.byKey(const Key('folder_description_help')), findsNothing);
      expect(find.text('Catches whatever fits no other folder. It cannot be changed.'), findsOneWidget);
    });

    testWidgets('every choice of the default-style picker carries its description under its name', (tester) async {
      await pumpFolders(tester);
      await openRow(tester, 'Work');
      await tester.ensureVisible(find.byKey(const Key('folder_style_field')));
      await tester.tap(find.byKey(const Key('folder_style_field')));
      await tester.pumpAndSettle();

      for (final s in offeredNoteStyles) {
        final label = find.text(s.label).last;
        final description = find.text(s.description).last;
        expect(description, findsOneWidget, reason: s.id);
        expect(tester.getTopLeft(description).dy, greaterThan(tester.getTopLeft(label).dy), reason: '${s.id}: under the name');
        expect(tester.getTopLeft(description).dx, tester.getTopLeft(label).dx, reason: '${s.id}: same column');
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('messages', () {
    test('every refusal has its own plain message', () {
      final messages = {
        for (final change in FolderChange.values.where((c) => c != FolderChange.done))
          change: folderChangeMessage(change),
      };
      expect(messages[FolderChange.nameEmpty], 'Give the folder a name.');
      expect(messages[FolderChange.nameTaken], 'There is already a folder with this name.');
      expect(messages[FolderChange.nameTooLong], 'A folder name can be up to 24 characters.');
      expect(messages[FolderChange.nameInvalid], 'A folder name must be a single line of text.');
      // User decision 2026-12-09, FR11.41: the limit of a description is 300 characters, where it was 200.
      expect(messages[FolderChange.descriptionTooLong], 'A description can be up to 300 characters.');
      expect(messages[FolderChange.tooManyFolders], 'You can have up to 24 folders.');
      expect(messages[FolderChange.protectedFolder], 'Uncategorized cannot be changed.');
      expect(messages[FolderChange.notFound], 'This folder no longer exists.');
      expect(messages[FolderChange.styleUnknown], 'Choose one of the listed styles.');
      // Two levels (user decision 2026-12-07, `c-levels`): why a folder cannot go inside another.
      expect(messages[FolderChange.parentNotFound], 'The folder to put it in no longer exists.');
      expect(messages[FolderChange.parentIsChild], 'That folder is inside another folder, so it cannot hold folders.');
      expect(messages[FolderChange.parentProtected], 'Uncategorized cannot hold folders.');
      expect(messages[FolderChange.parentIsSelf], 'A folder cannot be inside itself.');
      expect(messages[FolderChange.hasChildren], 'This folder has folders inside it, so it stays at the top level.');
      expect(messages.values.toSet(), hasLength(messages.length), reason: 'no two share a message');
      expect(folderChangeMessage(FolderChange.done), isEmpty);
    });
  });
}
