import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/presentation/folder_panel.dart';
import '../../previews/gallery_shell.dart';
import '../../previews/preview_folder_store.dart';
import '../../previews/screens/settings_preview.dart';
import '../../previews/screens/synthesis_screen_preview.dart';
import '../../previews/synthesis_preview_data.dart';

/// The two-level folders in the preview sandbox (user decision 2026-12-07, `c-levels`, FR11.40:
/// "a folder may contain folders; there is no third level"): the mock list and notes, the Synthesis
/// preview's folder panel scenario, and the Settings preview running the production folder list
/// and editor (pumped under a plain `MaterialApp`: the preview carries its own scope). All on a
/// 360 dp phone.
void main() {
  group('the mock folders', () {
    test('are a valid two-level list: unique names, a child inside a top-level folder, Uncategorized last', () {
      final folders = SynthesisPreviewData.folders;
      final names = [for (final f in folders) f.name.toLowerCase()];
      expect(names.toSet(), hasLength(names.length));
      expect(folders.last.name, uncategorizedFolderName);
      expect(folders.last.parent, isNull);
      final top = {for (final f in folders) if (f.parent == null) f.name};
      for (final f in folders.where((f) => f.parent != null)) {
        expect(top, contains(f.parent), reason: '${f.name} is inside a top-level folder: no third level');
        expect(f.parent, isNot(uncategorizedFolderName));
      }
      expect([for (final f in folders) f.parent == null ? f.name : '${f.parent}>${f.name}'],
          ['Work', 'Work>Atlas', 'Work>Billing', 'Personal', 'Journal', 'Uncategorized']);
      expect(SynthesisPreviewData.folderNames, [for (final f in folders) f.name]);
      expect(SynthesisPreviewData.folderParents, {'Atlas': 'Work', 'Billing': 'Work'});
    });

    test('the Folder panel scenario has notes in Work and in the folders inside it', () {
      final notes = SynthesisPreviewData.scenarios[3].notes;
      final byFolder = <String, int>{};
      for (final n in notes) {
        byFolder[n.folder] = (byFolder[n.folder] ?? 0) + 1;
      }
      expect(byFolder['Work'], greaterThan(0));
      expect(byFolder['Atlas'], 2);
      expect(byFolder['Billing'], 1);
      expect(SynthesisPreviewData.scenarios[3].panelOpen, isTrue);
      // The other scenarios keep every note in a top-level folder, as before.
      for (final i in [0, 1, 2]) {
        expect(SynthesisPreviewData.scenarios[i].notes.map((n) => n.folder).toSet(),
            {'Work', 'Personal', 'Journal', 'Uncategorized'});
      }
    });

    test('the preview folder store keeps what was saved', () async {
      final store = PreviewFolderStore(SynthesisPreviewData.folders);
      expect((await store.load())!.map((f) => f.name), SynthesisPreviewData.folderNames);
      await store.save(const [FolderDefinition(name: 'Only', description: 'one.')]);
      expect((await store.load())!.single.name, 'Only');
    });
  });

  group('SynthesisScreenPreview, Folder panel scenario', () {
    Future<void> pumpPanelScenario(WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SynthesisScreenPreview(initialScenario: 3))));
      await tester.pumpAndSettle();
    }

    Finder nameIn(String name) =>
        find.descendant(of: find.byKey(Key('folder_panel_row_$name')), matching: find.text(name));
    String countOf(WidgetTester tester, String name) =>
        tester.widget<Text>(find.byKey(Key('folder_panel_row_${name}_count'))).data!;

    testWidgets('the panel lists the two folders inside Work under it, with totals for Work', (tester) async {
      await pumpPanelScenario(tester);

      expect(tester.getTopLeft(nameIn('Atlas')).dx - tester.getTopLeft(nameIn('Work')).dx, FolderPanel.childIndent);
      expect(tester.getTopLeft(nameIn('Billing')).dx, tester.getTopLeft(nameIn('Atlas')).dx);
      expect(tester.getTopLeft(nameIn('Personal')).dx, tester.getTopLeft(nameIn('Work')).dx);
      expect(countOf(tester, 'Atlas'), '2');
      expect(countOf(tester, 'Billing'), '1');
      expect(countOf(tester, 'Work'), '6', reason: 'its three own notes and the three inside it');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Work lists its own notes and those inside it; Atlas lists its own only', (tester) async {
      await pumpPanelScenario(tester);

      await tester.tap(find.byKey(const Key('folder_panel_row_Work')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('note_row_n24')), findsOneWidget);
      expect(find.byKey(const Key('note_row_n22')), findsNothing, reason: 'Journal');
      await tester.scrollUntilVisible(find.byKey(const Key('note_row_n18')), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.descendant(of: find.byKey(const Key('note_row_n18')), matching: find.text('Work › Atlas')),
          findsOneWidget);

      await tester.tap(find.byKey(const Key('synthesis_folder_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('folder_panel_row_Atlas')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('note_row_n18')), findsOneWidget);
      expect(find.byKey(const Key('note_row_n15')), findsOneWidget);
      expect(find.byKey(const Key('note_row_n13')), findsNothing, reason: 'Billing');
      expect(find.byKey(const Key('note_row_n24')), findsNothing, reason: 'a note of Work itself');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Edit mode: a note inside Work moves to a folder inside it by the production chooser', (tester) async {
      await pumpPanelScenario(tester);
      await tester.tap(find.byKey(const Key('folder_panel_row_Work')));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byKey(const Key('synthesis_mode_toggle')), matching: find.text('Edit')));
      await tester.pumpAndSettle();
      final row = find.byKey(const Key('note_row_n18'));
      await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(row);
      await tester.pumpAndSettle();

      final chip = find.byKey(const Key('cluster_folder_dropdown_n18'));
      expect(find.descendant(of: chip, matching: find.text('Work › Atlas')), findsOneWidget);
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('folder_option_Billing')));
      await tester.pumpAndSettle();
      expect(find.descendant(of: chip, matching: find.text('Work › Billing')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('SettingsPreview, the production folder list and editor', () {
    Future<void> pumpSettings(WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: SettingsPreview()));
      await tester.pumpAndSettle();
    }

    Finder row(String name) => find.byKey(Key('settings_folder_row_$name'));
    Finder nameIn(String name) => find.descendant(of: row(name), matching: find.text(name));

    testWidgets('lists the folders inside Work under it, indented, with no overflow', (tester) async {
      await pumpSettings(tester);

      final listed = [
        for (final e in find
            .byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('settings_folder_row_'))
            .evaluate())
          (e.widget.key as ValueKey<String>).value.substring('settings_folder_row_'.length),
      ];
      expect(listed, ['Work', 'Atlas', 'Billing', 'Personal', 'Journal', 'Uncategorized']);
      expect(tester.getTopLeft(nameIn('Atlas')).dx, greaterThan(tester.getTopLeft(nameIn('Work')).dx));
      expect(tester.getTopLeft(nameIn('Billing')).dx, tester.getTopLeft(nameIn('Atlas')).dx);
      expect(tester.getTopLeft(nameIn('Journal')).dx, tester.getTopLeft(nameIn('Work')).dx);
      expect(find.textContaining('how the speaker feels'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a new folder put Inside Work by the editor appears under Work', (tester) async {
      await pumpSettings(tester);

      await tester.tap(find.byKey(const Key('settings_add_folder_row')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('folder_parent_field')), findsOneWidget);
      await tester.tap(find.byKey(const Key('folder_parent_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('folder_parent_option_Work')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('folder_name_field')), 'Roadmap');
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('folder_save_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('folder_save_button')));
      await tester.pumpAndSettle();

      expect(row('Roadmap'), findsOneWidget);
      expect(tester.getTopLeft(row('Billing')).dy, lessThan(tester.getTopLeft(row('Roadmap')).dy));
      expect(tester.getTopLeft(row('Roadmap')).dy, lessThan(tester.getTopLeft(row('Personal')).dy));
      expect(tester.getTopLeft(nameIn('Roadmap')).dx, tester.getTopLeft(nameIn('Billing')).dx);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Work holds folders, so its Inside field is off; deleting it keeps them at the top level',
        (tester) async {
      await pumpSettings(tester);

      await tester.tap(row('Work'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('folder_parent_locked_note')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('folder_delete_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('folder_delete_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('folder_delete_confirm')));
      await tester.pumpAndSettle();

      expect(row('Work'), findsNothing);
      expect(tester.getTopLeft(nameIn('Atlas')).dx, tester.getTopLeft(nameIn('Personal')).dx);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the gallery opens it and its back button returns to the gallery', (tester) async {
      tester.view.physicalSize = const Size(360, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: GalleryShell()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_gear_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings_folder_list')), findsOneWidget);
      expect(row('Atlas'), findsOneWidget);

      await tester.tap(find.byKey(const Key('settings_back_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings_folder_list')), findsNothing);
      expect(find.byKey(const Key('settings_gear_button')), findsOneWidget);
    });
  });
}
