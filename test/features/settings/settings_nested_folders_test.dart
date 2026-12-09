import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/settings/presentation/folder_parent_sheet.dart';
import 'package:eudaemonia/features/settings/presentation/folder_texts.dart';
import 'package:eudaemonia/features/settings/presentation/folders_section.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';

import 'settings_test_harness.dart';

/// Two-level folders in Settings (user decision 2026-12-07, `c-levels`, FR11.40: "a folder may
/// contain folders; there is no third level"): the nested list, the editor's `Inside` field and its
/// chooser, all on a 360 x 800 phone.
void main() {
  setUp(mockHardwareChannel);

  late InMemoryFolderStore store;
  late ProviderContainer container;

  const workTree = [
    FolderDefinition(name: 'Work', description: 'the job.', defaultStyleId: 'bullets'),
    FolderDefinition(name: 'Atlas', description: 'the Atlas project.', parent: 'Work'),
    FolderDefinition(name: 'Billing', description: 'invoices.', parent: 'Work', defaultStyleId: 'journal'),
    FolderDefinition(name: 'Personal', description: 'home.'),
    FolderDefinition(name: 'Uncategorized', description: 'u'),
  ];

  setUp(() => store = InMemoryFolderStore(workTree));

  Future<void> pump(WidgetTester tester) async {
    container = await pumpSettingsScreen(tester, folderStore: store, height: 800);
    await container.read(foldersProvider.notifier).loaded;
    await tester.pumpAndSettle();
  }

  Finder row(String name) => find.byKey(Key('settings_folder_row_$name'));
  Finder nameIn(String name) => find.descendant(of: row(name), matching: find.text(name));
  final parentField = find.byKey(const Key('folder_parent_field'));
  Finder sheetText(String text) => find.descendant(of: find.byType(BottomSheet), matching: find.text(text));

  List<String> tree() => [
        for (final f in container.read(foldersProvider)) f.parent == null ? f.name : '${f.parent}>${f.name}',
      ];

  Future<void> openRow(WidgetTester tester, String name) async {
    await tester.scrollUntilVisible(row(name), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(row(name));
    await tester.pumpAndSettle();
  }

  Future<void> openAdd(WidgetTester tester) async {
    final add = find.byKey(const Key('settings_add_folder_row'));
    await tester.scrollUntilVisible(add, 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(add);
    await tester.pumpAndSettle();
  }

  Future<void> openParentSheet(WidgetTester tester) async {
    await tester.ensureVisible(parentField);
    await tester.pumpAndSettle();
    await tester.tap(parentField);
    await tester.pumpAndSettle();
  }

  Future<void> chooseParent(WidgetTester tester, String? name) async {
    await openParentSheet(tester);
    final option = find.byKey(name == null ? const Key('folder_parent_none') : Key('folder_parent_option_$name'));
    await tester.ensureVisible(option);
    await tester.pumpAndSettle();
    await tester.tap(option);
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('folder_save_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('folder_save_button')));
    await tester.pumpAndSettle();
  }

  List<String> offeredParents(WidgetTester tester) => [
        for (final e in find
            .byWidgetPredicate(
                (w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('folder_parent_option_'))
            .evaluate())
          (e.widget.key as ValueKey<String>).value.substring('folder_parent_option_'.length),
      ];

  group('the folder list', () {
    testWidgets('lists the folders inside a folder under it, indented, each with its own row', (tester) async {
      await pump(tester);

      for (final f in workTree) {
        expect(row(f.name), findsOneWidget, reason: f.name);
      }
      double top(String name) => tester.getTopLeft(row(name)).dy;
      expect(top('Work'), lessThan(top('Atlas')));
      expect(top('Atlas'), lessThan(top('Billing')));
      expect(top('Billing'), lessThan(top('Personal')));
      expect(top('Personal'), lessThan(top('Uncategorized')));

      double left(String name) => tester.getTopLeft(nameIn(name)).dx;
      expect(left('Atlas') - left('Work'), FoldersSection.childIndent);
      expect(left('Billing'), left('Atlas'));
      expect(left('Personal'), left('Work'));
      expect(left('Uncategorized'), left('Work'));
      // An indented row still has its description, its style line and its edit affordance inside 360 dp.
      expect(find.descendant(of: row('Billing'), matching: find.text('invoices.')), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('settings_folder_style_Billing'))).data, 'Style: Journal entry');
      expect(find.descendant(of: row('Atlas'), matching: find.byIcon(Icons.edit_outlined)), findsOneWidget);
      for (final f in workTree) {
        final r = tester.getRect(row(f.name));
        expect(r.left, greaterThanOrEqualTo(0), reason: f.name);
        expect(r.right, lessThanOrEqualTo(360), reason: f.name);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('a long name and description in an indented row do not overflow 360 dp', (tester) async {
      store = InMemoryFolderStore([
        const FolderDefinition(name: 'Work', description: 'the job.'),
        FolderDefinition(name: 'W' * 24, description: 'd' * 200, parent: 'Work', defaultStyleId: 'actionable'),
      ]);
      await pump(tester);
      expect(row('W' * 24), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the Inside field', () {
    testWidgets('has its caption above it like the other fields, and says None (top level) for a new folder',
        (tester) async {
      await pump(tester);
      await openAdd(tester);

      expect(parentField, findsOneWidget);
      expect(find.descendant(of: parentField, matching: find.text('None (top level)')), findsOneWidget);
      expect(find.descendant(of: parentField, matching: find.byIcon(Icons.unfold_more)), findsOneWidget);
      final caption = tester.getRect(sheetText('Inside'));
      final field = tester.getRect(parentField);
      expect(field.top - caption.bottom, closeTo(6, 0.5), reason: '6 between caption and field, as for Name');
      expect(caption.left, field.left);
      expect(field.left, greaterThanOrEqualTo(0));
      expect(field.right, lessThanOrEqualTo(360));
      expect(tester.getRect(sheetText('Name')).top - field.bottom, closeTo(16, 0.5), reason: '16 between field groups');
      expect(find.byKey(const Key('folder_parent_locked_note')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('opens a sheet with None (top level) and every top-level folder that can hold folders',
        (tester) async {
      await pump(tester);
      await openAdd(tester);
      await openParentSheet(tester);

      expect(find.byType(FolderParentSheet), findsOneWidget);
      expect(find.byKey(const Key('folder_parent_none')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('folder_parent_none')), matching: find.text(folderTopLevelLabel)),
          findsOneWidget);
      expect(offeredParents(tester), ['Work', 'Personal'], reason: 'no folder inside another, no Uncategorized');
      // The top level is the choice so far: it alone is checked.
      expect(find.descendant(of: find.byType(FolderParentSheet), matching: find.byIcon(Icons.check)), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('folder_parent_none')), matching: find.byIcon(Icons.check)),
          findsOneWidget);
      final sheet = tester.getRect(find.byType(FolderParentSheet));
      expect(sheet.left, greaterThanOrEqualTo(0));
      expect(sheet.right, lessThanOrEqualTo(360));
      expect(sheet.bottom, lessThanOrEqualTo(800));
      expect(tester.takeException(), isNull);
    });

    testWidgets('choosing a folder closes the sheet and names it in the field; Save adds the new folder inside it',
        (tester) async {
      await pump(tester);
      await openAdd(tester);
      await tester.enterText(find.byKey(const Key('folder_name_field')), 'Hiring');
      await tester.pump();
      await chooseParent(tester, 'Work');

      expect(find.byType(FolderParentSheet), findsNothing);
      expect(find.byKey(const Key('folder_name_field')), findsOneWidget, reason: 'the editor stays open');
      expect(find.descendant(of: parentField, matching: find.text('Work')), findsOneWidget);

      await save(tester);
      // User decision 2026-12-09 (`fold-keywords`, FR11.41): the first Save of a new folder with an empty description asks for keywords; the second Save saves it as before.
      await save(tester);
      expect(tree(), ['Work', 'Work>Atlas', 'Work>Billing', 'Work>Hiring', 'Personal', 'Uncategorized']);
      expect(store.stored!.firstWhere((f) => f.name == 'Hiring').parent, 'Work');
      await tester.scrollUntilVisible(row('Hiring'), 200, scrollable: find.byType(Scrollable).first);
      expect(tester.getTopLeft(nameIn('Hiring')).dx, tester.getTopLeft(nameIn('Atlas')).dx);
      expect(tester.takeException(), isNull);
    });

    testWidgets('dismissing the sheet keeps the choice', (tester) async {
      await pump(tester);
      await openAdd(tester);
      await openParentSheet(tester);
      Navigator.of(tester.element(find.byType(FolderParentSheet))).pop();
      await tester.pumpAndSettle();

      expect(find.byType(FolderParentSheet), findsNothing);
      expect(find.descendant(of: parentField, matching: find.text('None (top level)')), findsOneWidget);
    });

    testWidgets('a new folder takes the default style of the folder it is put inside while its style is untouched',
        (tester) async {
      await pump(tester);
      await openAdd(tester);
      final styleField = find.byKey(const Key('folder_style_field'));
      expect(find.descendant(of: styleField, matching: find.text(noteStyleLabel(defaultNoteStyleId))), findsOneWidget);

      await chooseParent(tester, 'Work');
      expect(find.descendant(of: styleField, matching: find.text(noteStyleLabel('bullets'))), findsOneWidget);
      await chooseParent(tester, 'Personal');
      expect(find.descendant(of: styleField, matching: find.text(noteStyleLabel(defaultNoteStyleId))), findsOneWidget);
      await chooseParent(tester, 'Work');
      await chooseParent(tester, null);
      expect(find.descendant(of: styleField, matching: find.text(noteStyleLabel(defaultNoteStyleId))), findsOneWidget,
          reason: 'back at the top level, back to the usual default');

      await chooseParent(tester, 'Work');
      await tester.enterText(find.byKey(const Key('folder_name_field')), 'Hiring');
      await tester.pump();
      await save(tester);
      // User decision 2026-12-09 (`fold-keywords`, FR11.41): the first Save of a new folder with an empty description asks for keywords; the second Save saves it as before.
      await save(tester);
      expect(container.read(foldersProvider).firstWhere((f) => f.name == 'Hiring').defaultStyleId, 'bullets');
    });

    testWidgets('a style picked by hand is kept when a folder is chosen afterwards', (tester) async {
      await pump(tester);
      await openAdd(tester);
      final styleField = find.byKey(const Key('folder_style_field'));
      await tester.ensureVisible(styleField);
      await tester.pumpAndSettle();
      await tester.tap(styleField);
      await tester.pumpAndSettle();
      // This picked 'casual', which the picker no longer offers (owner's decision 2026-12-09: the
      // pickers offer Organised, Journal entry and Original words); it picks 'journal' (Journal entry).
      await tester.ensureVisible(find.byKey(const Key('folder_style_option_journal')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('folder_style_option_journal')));
      await tester.pumpAndSettle();
      expect(find.descendant(of: styleField, matching: find.text(noteStyleLabel('journal'))), findsOneWidget);

      await chooseParent(tester, 'Work');
      expect(find.descendant(of: parentField, matching: find.text('Work')), findsOneWidget);
      expect(find.descendant(of: styleField, matching: find.text(noteStyleLabel('journal'))), findsOneWidget);
    });

    // Owner's decision 2026-12-09: the pickers offer Organised, Journal entry and Original words; a hidden
    // style that is set stays in its own picker as an extra row (`pickerNoteStyles`).
    List<String> styleOptions() => [
          for (final e in find
              .byWidgetPredicate(
                  (w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('folder_style_option_'))
              .evaluate())
            (e.widget.key as ValueKey<String>).value.substring('folder_style_option_'.length),
        ];

    Future<void> openStyleSheet(WidgetTester tester) async {
      final styleField = find.byKey(const Key('folder_style_field'));
      await tester.ensureVisible(styleField);
      await tester.pumpAndSettle();
      await tester.tap(styleField);
      await tester.pumpAndSettle();
    }

    testWidgets('a new folder put inside a folder on an offered style: the style sheet lists the offered styles only',
        (tester) async {
      await pump(tester);
      await openAdd(tester);
      await chooseParent(tester, 'Personal');
      await openStyleSheet(tester);

      expect(styleOptions(), [...offeredNoteStyleIds, originalWordsStyleId]);
      expect(styleOptions(), ['organised', 'journal', 'original']);
    });

    testWidgets('a new folder put inside a folder on a hidden style keeps that style, shown as an extra row of its sheet',
        (tester) async {
      await pump(tester);
      await openAdd(tester);
      await chooseParent(tester, 'Work');
      final styleField = find.byKey(const Key('folder_style_field'));
      expect(find.descendant(of: styleField, matching: find.text(noteStyleLabel('bullets'))), findsOneWidget);
      await openStyleSheet(tester);

      expect(styleOptions(), [...offeredNoteStyleIds, 'bullets', originalWordsStyleId]);

      // Picking an offered style takes the hidden one out of the sheet, and the new folder is saved with it.
      await tester.ensureVisible(find.byKey(const Key('folder_style_option_journal')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('folder_style_option_journal')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('folder_name_field')), 'Hiring');
      await tester.pump();
      await save(tester);
      // User decision 2026-12-09 (`fold-keywords`, FR11.41): the first Save of a new folder with an empty description asks for keywords; the second Save saves it as before.
      await save(tester);
      final hiring = container.read(foldersProvider).firstWhere((f) => f.name == 'Hiring');
      expect((hiring.parent, hiring.defaultStyleId), ('Work', 'journal'));
    });

    testWidgets('editing a folder inside another: the field names it; another folder or the top level can be chosen',
        (tester) async {
      await pump(tester);
      await openRow(tester, 'Atlas');
      expect(find.descendant(of: parentField, matching: find.text('Work')), findsOneWidget);
      // Its style is its own: choosing another folder for an existing folder leaves it alone.
      await chooseParent(tester, 'Personal');
      expect(find.descendant(of: find.byKey(const Key('folder_style_field')), matching: find.text('Organised')),
          findsOneWidget);
      await save(tester);
      expect(tree(), ['Work', 'Work>Billing', 'Personal', 'Personal>Atlas', 'Uncategorized']);

      await openRow(tester, 'Atlas');
      await openParentSheet(tester);
      expect(find.descendant(of: find.byKey(const Key('folder_parent_option_Personal')), matching: find.byIcon(Icons.check)),
          findsOneWidget);
      await tester.tap(find.byKey(const Key('folder_parent_none')));
      await tester.pumpAndSettle();
      expect(find.descendant(of: parentField, matching: find.text('None (top level)')), findsOneWidget);
      await save(tester);
      expect(tree(), ['Work', 'Work>Billing', 'Personal', 'Atlas', 'Uncategorized']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a top-level folder without folders can be put inside another, never inside itself', (tester) async {
      await pump(tester);
      await openRow(tester, 'Personal');
      expect(find.descendant(of: parentField, matching: find.text('None (top level)')), findsOneWidget);
      await openParentSheet(tester);
      expect(offeredParents(tester), ['Work']);
      await tester.tap(find.byKey(const Key('folder_parent_option_Work')));
      await tester.pumpAndSettle();
      await save(tester);
      expect(tree(), ['Work', 'Work>Atlas', 'Work>Billing', 'Work>Personal', 'Uncategorized']);
    });

    testWidgets('renaming and moving in one Save applies both', (tester) async {
      await pump(tester);
      await openRow(tester, 'Personal');
      await tester.enterText(find.byKey(const Key('folder_name_field')), 'Home');
      await tester.pump();
      await chooseParent(tester, 'Work');
      await save(tester);
      expect(tree(), ['Work', 'Work>Atlas', 'Work>Billing', 'Work>Home', 'Uncategorized']);
    });

    testWidgets('a folder that has folders inside it: the field is off and one line says why', (tester) async {
      await pump(tester);
      await openRow(tester, 'Work');

      expect(find.descendant(of: parentField, matching: find.text('None (top level)')), findsOneWidget);
      final note = find.byKey(const Key('folder_parent_locked_note'));
      expect(tester.widget<Text>(note).data, 'This folder has folders inside it, so it stays at the top level.');
      expect(tester.getRect(note).top, greaterThanOrEqualTo(tester.getRect(parentField).bottom));
      expect(tester.getRect(note).right, lessThanOrEqualTo(360));
      expect(tester.widget<InkWell>(parentField).onTap, isNull);
      await tester.tap(parentField, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(FolderParentSheet), findsNothing);
      // The rest of the editor still works.
      await tester.enterText(find.byKey(const Key('folder_description_field')), 'the day job.');
      await tester.pump();
      await save(tester);
      expect(container.read(foldersProvider).first.description, 'the day job.');
      expect(tree(), ['Work', 'Work>Atlas', 'Work>Billing', 'Personal', 'Uncategorized']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Uncategorized has no Inside field', (tester) async {
      await pump(tester);
      await openRow(tester, 'Uncategorized');
      expect(find.byKey(const Key('folder_protected_note')), findsOneWidget);
      expect(parentField, findsNothing);
      expect(sheetText('Inside'), findsNothing);
    });

    testWidgets('a move that would repeat another folder\'s label is refused inline and nothing changes',
        (tester) async {
      store = InMemoryFolderStore(const [
        FolderDefinition(name: 'A', description: 'a'),
        FolderDefinition(name: 'A / B', description: 'ab'),
        FolderDefinition(name: 'B', description: 'b'),
      ]);
      await pump(tester);
      await openRow(tester, 'B');
      await chooseParent(tester, 'A');
      await save(tester);

      expect(tester.widget<Text>(find.byKey(const Key('folder_error_text'))).data,
          'There is already a folder with this name.');
      expect(find.byKey(const Key('folder_name_field')), findsOneWidget, reason: 'the editor stays open');
      expect(tree(), ['A', 'A / B', 'B', 'Uncategorized']);
    });

    testWidgets('the chooser scrolls and stays on a 360 x 800 screen with the most folders there can be',
        (tester) async {
      store = InMemoryFolderStore([
        for (var i = 1; i < maxFolderCount; i++) FolderDefinition(name: 'Folder number $i', description: 'd'),
      ]);
      await pump(tester);
      await openRow(tester, 'Folder number 1');
      await openParentSheet(tester);

      expect(offeredParents(tester), hasLength(maxFolderCount - 2), reason: 'every other folder but Uncategorized');
      final sheet = tester.getRect(find.byType(FolderParentSheet));
      expect(sheet.top, greaterThanOrEqualTo(0));
      expect(sheet.bottom, lessThanOrEqualTo(800));
      final last = find.byKey(Key('folder_parent_option_Folder number ${maxFolderCount - 1}'));
      await tester.ensureVisible(last);
      await tester.pumpAndSettle();
      expect(tester.getRect(last).bottom, lessThanOrEqualTo(800));
      expect(tester.getRect(last).right, lessThanOrEqualTo(360));
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(find.descendant(of: parentField, matching: find.text('Folder number ${maxFolderCount - 1}')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('deleting', () {
    Future<void> tapDelete(WidgetTester tester) async {
      await tester.ensureVisible(find.byKey(const Key('folder_delete_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('folder_delete_button')));
      await tester.pumpAndSettle();
    }

    testWidgets('a folder that has folders inside it: the question says they stay, at the top level', (tester) async {
      await pump(tester);
      await openRow(tester, 'Work');
      await tapDelete(tester);

      expect(
        find.text('Notes in "Work" will move to Uncategorized. '
            'The folders inside it keep their notes and move to the top level.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull, reason: 'the dialog fits 360 dp');
      await tester.tap(find.byKey(const Key('folder_delete_confirm')));
      await tester.pumpAndSettle();

      expect(tree(), ['Atlas', 'Billing', 'Personal', 'Uncategorized']);
      expect(row('Work'), findsNothing);
      await tester.scrollUntilVisible(row('Atlas'), -200, scrollable: find.byType(Scrollable).first);
      expect(tester.getTopLeft(nameIn('Atlas')).dx, tester.getTopLeft(nameIn('Personal')).dx, reason: 'no longer indented');
    });

    testWidgets('a folder without folders inside it is asked about as before', (tester) async {
      await pump(tester);
      await openRow(tester, 'Atlas');
      await tapDelete(tester);
      expect(find.text('Notes in "Atlas" will move to Uncategorized.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('folder_delete_confirm')));
      await tester.pumpAndSettle();
      expect(tree(), ['Work', 'Work>Billing', 'Personal', 'Uncategorized']);
    });
  });

  test('the delete question names what happens to the folders inside only when there are some', () {
    expect(deleteFolderMessage('Work'), 'Notes in "Work" will move to Uncategorized.');
    expect(
      deleteFolderMessage('Work', hasFolders: true),
      'Notes in "Work" will move to Uncategorized. The folders inside it keep their notes and move to the top level.',
    );
  });
}
