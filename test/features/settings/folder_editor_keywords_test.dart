import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/settings/presentation/folder_texts.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';

import 'settings_test_harness.dart';

/// FR11.41, user decision 2026-12-09 (`fold-keywords`): the folder editor asks for a few keywords
/// when a folder is created. Before, a new folder with an empty description was saved at once and got
/// the description `Thoughts about <name>.` without a word said.
void main() {
  setUp(mockHardwareChannel);

  late InMemoryFolderStore store;
  late ProviderContainer container;

  setUp(() => store = InMemoryFolderStore());

  const askKey = Key('folder_description_ask');
  const ask = 'Add a few keywords so Synthesis knows what belongs here, or tap Save again to keep it empty.';

  Future<void> pumpFolders(WidgetTester tester, {double height = 3200}) async {
    container = await pumpSettingsScreen(tester, folderStore: store, height: height);
    await container.read(foldersProvider.notifier).loaded;
    await tester.pumpAndSettle();
  }

  List<String> names() => [for (final f in container.read(foldersProvider)) f.name];

  String descriptionOf(String name) => container.read(foldersProvider).firstWhere((f) => f.name == name).description;

  Future<void> openAdd(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('settings_add_folder_row')));
    await tester.tap(find.byKey(const Key('settings_add_folder_row')));
    await tester.pumpAndSettle();
  }

  Future<void> openRow(WidgetTester tester, String name) async {
    final row = find.byKey(Key('settings_folder_row_$name'));
    await tester.ensureVisible(row);
    await tester.tap(row);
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

  bool editorOpen() => find.byKey(const Key('folder_name_field')).evaluate().isNotEmpty;

  group('the description field', () {
    testWidgets('has the hint and the help text that ask for a few keywords', (tester) async {
      await pumpFolders(tester);
      await openAdd(tester);

      expect(
        tester.widget<TextField>(find.byKey(const Key('folder_description_field'))).decoration!.hintText,
        'A few keywords, e.g. clients, invoices, staff rota',
      );
      expect(find.text('A few keywords, e.g. clients, invoices, staff rota'), findsOneWidget);
      // User decision 2026-12-09, FR11.41: replaces 'Synthesis reads this description to decide which
      // notes belong in this folder. Add your own words — topics, people, projects — to make it more accurate.'
      const help =
          'Synthesis reads this description to decide which notes belong in this folder. A few keywords are enough: topics, people, projects.';
      expect(folderDescriptionHelp, help);
      expect(tester.widget<Text>(find.byKey(const Key('folder_description_help'))).data, help);
    });

    testWidgets('the hint is there when an existing folder\'s description is emptied, and the help too', (tester) async {
      await pumpFolders(tester);
      await openRow(tester, 'Work');

      expect(find.byKey(const Key('folder_description_help')), findsOneWidget);
      await typeDescription(tester, '');
      expect(find.text('A few keywords, e.g. clients, invoices, staff rota'), findsOneWidget);
    });
  });

  group('a new folder with an empty description', () {
    testWidgets('the first Save does not save and asks for keywords under the field; the second Save saves', (tester) async {
      await pumpFolders(tester);
      await openAdd(tester);
      expect(find.byKey(askKey), findsNothing, reason: 'nothing is asked before Save');
      await typeName(tester, 'Garden');
      await save(tester);

      expect(editorOpen(), isTrue, reason: 'the sheet stays open');
      expect(names(), ['Work', 'Personal', 'Journal', 'Uncategorized']);
      expect(store.saves, 0);
      expect(tester.widget<Text>(find.byKey(askKey)).data, ask);
      expect(find.byKey(const Key('folder_error_text')), findsNothing, reason: 'it is not an error');
      // Under the description field, above the help text.
      final field = tester.getRect(find.byKey(const Key('folder_description_field')));
      final line = tester.getRect(find.byKey(askKey));
      expect(line.top, greaterThanOrEqualTo(field.bottom - 24), reason: 'under the field (its counter shares the row)');
      expect(line.top, lessThan(tester.getRect(find.byKey(const Key('folder_description_help'))).top));
      expect(line.left, greaterThanOrEqualTo(0));
      expect(line.right, lessThanOrEqualTo(360));

      await save(tester);

      expect(editorOpen(), isFalse, reason: 'sheet closed');
      expect(names(), ['Work', 'Personal', 'Journal', 'Garden', 'Uncategorized']);
      expect(descriptionOf('Garden'), 'Thoughts about Garden.', reason: 'saved as before');
      expect(store.stored!.map((f) => f.name), contains('Garden'));
    });

    testWidgets('a description of spaces only is empty too', (tester) async {
      await pumpFolders(tester);
      await openAdd(tester);
      await typeName(tester, 'Garden');
      await typeDescription(tester, '  \n  ');
      await save(tester);

      expect(find.byKey(askKey), findsOneWidget);
      expect(names(), ['Work', 'Personal', 'Journal', 'Uncategorized']);
    });

    testWidgets('typing anything clears the line and the pending state', (tester) async {
      await pumpFolders(tester);
      await openAdd(tester);
      await typeName(tester, 'Garden');
      await save(tester);
      expect(find.byKey(askKey), findsOneWidget);

      await typeDescription(tester, 'p');
      expect(find.byKey(askKey), findsNothing);

      // Emptied again, the first Save asks again instead of saving on the strength of the old ask.
      await typeDescription(tester, '');
      await save(tester);
      expect(editorOpen(), isTrue);
      expect(find.byKey(askKey), findsOneWidget);
      expect(names(), ['Work', 'Personal', 'Journal', 'Uncategorized']);

      await typeDescription(tester, 'plants, the allotment, seeds.');
      expect(find.byKey(askKey), findsNothing);
      await save(tester);
      expect(editorOpen(), isFalse);
      expect(descriptionOf('Garden'), 'plants, the allotment, seeds.');
    });

    testWidgets('typing in the name does not clear it', (tester) async {
      await pumpFolders(tester);
      await openAdd(tester);
      await typeName(tester, 'Garden');
      await save(tester);
      await typeName(tester, 'Gardens');

      expect(find.byKey(askKey), findsOneWidget);
      await save(tester);
      expect(names(), ['Work', 'Personal', 'Journal', 'Gardens', 'Uncategorized']);
    });

    testWidgets('the second Save shows what the notifier refuses, as before (an empty name)', (tester) async {
      await pumpFolders(tester);
      await openAdd(tester);
      await save(tester);
      expect(find.byKey(askKey), findsOneWidget);
      await save(tester);

      expect(find.byKey(const Key('folder_error_text')), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('folder_error_text'))).data, 'Give the folder a name.');
      expect(editorOpen(), isTrue);
    });
  });

  group('everything else is saved at once, as before', () {
    testWidgets('a new folder with a description is not asked', (tester) async {
      await pumpFolders(tester);
      await openAdd(tester);
      await typeName(tester, 'Garden');
      await typeDescription(tester, 'plants, the allotment, seeds.');
      await save(tester);

      expect(find.byKey(askKey), findsNothing);
      expect(editorOpen(), isFalse);
      expect(descriptionOf('Garden'), 'plants, the allotment, seeds.');
    });

    testWidgets('editing an existing folder is not asked, whatever its description', (tester) async {
      await pumpFolders(tester);
      await openRow(tester, 'Personal');
      await typeName(tester, 'Home');
      await typeDescription(tester, '');
      await save(tester);

      expect(find.byKey(askKey), findsNothing);
      expect(editorOpen(), isFalse, reason: 'saved at once');
      expect(names(), ['Work', 'Home', 'Journal', 'Uncategorized']);
      expect(descriptionOf('Home'), 'Thoughts about Home.');
    });

    testWidgets('an existing folder saved without a change is not asked', (tester) async {
      await pumpFolders(tester);
      await openRow(tester, 'Journal');
      await save(tester);

      expect(find.byKey(askKey), findsNothing);
      expect(editorOpen(), isFalse);
    });
  });

  group('the limit of a description is 300 characters', () {
    testWidgets('300 is accepted and the field takes no more than that', (tester) async {
      await pumpFolders(tester);
      await openAdd(tester);
      await typeName(tester, 'Garden');
      await typeDescription(tester, 'y' * 301);

      expect(tester.widget<TextField>(find.byKey(const Key('folder_description_field'))).controller!.text.length, 300);
      expect(find.text('$maxFolderDescriptionLength/$maxFolderDescriptionLength'), findsOneWidget);
      expect(maxFolderDescriptionLength, 300);
      await save(tester);

      expect(editorOpen(), isFalse);
      expect(descriptionOf('Garden'), 'y' * 300);
    });

    testWidgets('the message of a refused description names 300', (tester) async {
      expect(folderChangeMessage(FolderChange.descriptionTooLong), 'A description can be up to 300 characters.');
    });
  });

  group('the longest Work description at 360 dp', () {
    // The composed description with a line of 80 characters is 287 characters.
    final long = workDescriptionWith('w' * maxWorkLineLength);

    setUp(() {
      store.stored = [
        FolderDefinition(name: 'Work', description: long),
        const FolderDefinition(name: 'Personal', description: 'home.'),
        const FolderDefinition(name: 'Uncategorized', description: 'u'),
      ];
    });

    testWidgets('its Settings row is cut at two lines and stays on the screen', (tester) async {
      await pumpFolders(tester, height: 1400);

      final row = find.byKey(const Key('settings_folder_row_Work'));
      expect(row, findsOneWidget);
      final text = tester.widget<Text>(find.descendant(of: row, matching: find.text(long)));
      expect(text.maxLines, 2);
      expect(text.overflow, TextOverflow.ellipsis);
      final rect = tester.getRect(row);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(360));
      expect(tester.getRect(find.descendant(of: row, matching: find.text(long))).height, lessThan(60));
      expect(tester.takeException(), isNull);
    });

    testWidgets('its editor shows it whole with the counter and lays out, with the keyboard up too', (tester) async {
      await pumpFolders(tester, height: 800);
      await openRow(tester, 'Work');

      expect(tester.widget<TextField>(find.byKey(const Key('folder_description_field'))).controller!.text, long);
      expect(find.text('${long.length}/$maxFolderDescriptionLength'), findsOneWidget);
      expect(tester.takeException(), isNull);
      for (final key in ['folder_name_field', 'folder_description_field', 'folder_style_field']) {
        final r = tester.getRect(find.byKey(Key(key)));
        expect(r.left, greaterThanOrEqualTo(0), reason: key);
        expect(r.right, lessThanOrEqualTo(360), reason: key);
      }

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(const Key('folder_save_button')));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(const Key('folder_save_button'))).bottom, lessThanOrEqualTo(800 - 300));
    });
  });

  group('the ask on a small phone', () {
    testWidgets('lays out at 360 x 800 with the keyboard up, the line in the part the keyboard leaves', (tester) async {
      await pumpFolders(tester, height: 800);
      await openAdd(tester);
      await typeName(tester, 'Garden');
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await save(tester);

      expect(tester.takeException(), isNull);
      final line = tester.getRect(find.byKey(askKey));
      expect(line.left, greaterThanOrEqualTo(0));
      expect(line.right, lessThanOrEqualTo(360));
      expect(line.top, greaterThanOrEqualTo(0));
      expect(line.bottom, lessThanOrEqualTo(800 - 300), reason: 'above the keyboard');
    });
  });
}
