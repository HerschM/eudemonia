import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/home/presentation/edit_commit_frame.dart';
import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/settings/background_permission_service.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_hierarchy.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/presentation/folder_panel.dart';
import 'package:eudaemonia/features/synthesis/presentation/note_ejection_sheet.dart';
import 'package:eudaemonia/features/synthesis/presentation/note_folder_sheet.dart';
import 'package:eudaemonia/features/synthesis/presentation/note_merge_sheet.dart';
import 'package:eudaemonia/features/synthesis/presentation/notes_view_prefs.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_filtering.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_screen.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_view.dart';

import '../settings/fake_permission_gateway.dart';
import '../settings/settings_test_harness.dart';
import 'notes_view_test_support.dart';

/// Two-level folders in the Synthesis tab (user decision 2026-12-07, `c-levels`, FR11.40: "a folder
/// may contain folders; there is no third level"): what a folder lists and counts, the indented
/// panel and chooser, and `Parent › Child` where a note's folder is text. All at 360 x 800.

const _folders = [
  FolderDefinition(name: 'Work', description: 'the job.'),
  FolderDefinition(name: 'Atlas', description: 'the Atlas project.', parent: 'Work'),
  FolderDefinition(name: 'Billing', description: 'invoices.', parent: 'Work'),
  FolderDefinition(name: 'Personal', description: 'home.'),
  FolderDefinition(name: 'Uncategorized', description: 'none.'),
];

final List<String> _names = [for (final f in _folders) f.name];
final Map<String, String> _parents = folderParentsOf(_folders);

DateTime _today(int hour) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, hour);
}

SynthesisCluster _note(String id, int number, String folder, {bool unread = false, String? title, int thoughts = 2}) {
  final start = _today(8 + number);
  return SynthesisCluster(
    clusterId: id,
    sequenceNumber: '#S-0$number',
    folder: folder,
    synthesizedContent: '**${title ?? 'Note $id'}**\n\n- Text of $id.',
    sessionStart: start,
    sessionEnd: start,
    sessionDuration: Duration.zero,
    originNotes: [
      for (var i = 1; i <= thoughts; i++)
        SynthesisOriginNote(id: number * 10 + i, formattedSequence: '#0$i', cleanedText: 'Thought $i of $id', timestamp: start),
    ],
    isUnread: unread,
  );
}

List<SynthesisCluster> _notes() => [
      _note('w', 1, 'Work', unread: true),
      _note('a1', 2, 'Atlas', unread: true),
      _note('a2', 3, 'Atlas'),
      _note('b', 4, 'Billing'),
      _note('p', 5, 'Personal', unread: true),
      _note('o', 6, 'Ideas'),
    ];

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// The production [SynthesisView] with the folder selection, the panel and the mode held here.
class _Host extends StatefulWidget {
  final List<SynthesisCluster> notes;
  final bool readMode;
  final bool notesOpen;
  final bool panelOpen;

  const _Host({required this.notes, this.readMode = true, this.notesOpen = false, this.panelOpen = false});

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  String? _folder;
  late bool _panelOpen = widget.panelOpen;
  late List<SynthesisCluster> _all = widget.notes;

  @override
  Widget build(BuildContext context) {
    return SynthesisView(
      notes: _all,
      folderNames: _names,
      folderParents: _parents,
      folder: _folder,
      triage: SynthesisTriage.all,
      readMode: widget.readMode,
      panelOpen: _panelOpen,
      isOpen: (_) => widget.notesOpen,
      hasWritingModel: true,
      pendingThoughts: 0,
      synthesisBusy: false,
      onFolderButton: () => setState(() => _panelOpen = !_panelOpen),
      onDismissPanel: () => setState(() => _panelOpen = false),
      onToggleAll: (_, _) {},
      onReadModeChanged: (_) {},
      onSelectAllNotes: () => setState(() {
        _folder = null;
        _panelOpen = false;
      }),
      onSelectFolder: (name) => setState(() {
        _folder = name;
        _panelOpen = false;
      }),
      onTriageChanged: (_) {},
      onManageFolders: () {},
      onAddFolder: () {},
      onChooseModel: () {},
      onSynthesizeNow: () {},
      onToggleNote: (_) {},
      onNoteRead: (_) {},
      onTaskToggled: (_, _, _) {},
      onToggleThoughts: (_) {},
      onFolderChanged: (id, name) =>
          setState(() => _all = [for (final n in _all) n.clusterId == id ? n.copyWith(folder: name) : n]),
      onStyle: (_) {},
      onEditText: (_) {},
      onMerge: (_) {},
      onDelete: (_) {},
      onMoveOut: (_, _) {},
    );
  }
}

Future<void> _pumpHost(WidgetTester tester, _Host host) async {
  _phone(tester);
  await tester.pumpWidget(ProviderScope(child: MaterialApp(home: Scaffold(body: host))));
  await tester.pumpAndSettle();
}

Finder _row(String id) => find.byKey(Key('note_row_$id'));

List<String> _listedNotes(WidgetTester tester) => [
      for (final id in ['w', 'a1', 'a2', 'b', 'p', 'o'])
        if (_row(id).evaluate().isNotEmpty) id,
    ];

List<String> _offeredFolders(WidgetTester tester) => [
      for (final e in find
          .byWidgetPredicate(
              (w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('folder_option_'))
          .evaluate())
        (e.widget.key as ValueKey<String>).value.substring('folder_option_'.length),
    ];

class _StoredFolders implements FolderStore {
  final List<FolderDefinition> folders;
  _StoredFolders(this.folders);

  @override
  Future<List<FolderDefinition>?> load() async => folders;

  @override
  Future<void> save(List<FolderDefinition> folders) async {}
}

void main() {
  group('what a folder lists and counts', () {
    final notes = _notes();

    test('a folder holds its own notes and those of the folders inside it; a folder inside holds only its own', () {
      List<String> ids(String? folder) =>
          [for (final n in notes) if (matchesFolder(n, folder, parents: _parents)) n.clusterId];
      expect(ids(null), ['w', 'a1', 'a2', 'b', 'p', 'o']);
      expect(ids('Work'), ['w', 'a1', 'a2', 'b']);
      expect(ids('work'), ['w', 'a1', 'a2', 'b'], reason: 'names are compared without case');
      expect(ids('Atlas'), ['a1', 'a2']);
      expect(ids('Billing'), ['b']);
      expect(ids('Personal'), ['p']);
      expect(ids('Ideas'), ['o'], reason: 'a folder that is not in the list still lists its notes');
      // Without the hierarchy a folder lists only its own notes, as before.
      expect([for (final n in notes) if (matchesFolder(n, 'Work')) n.clusterId], ['w']);
    });

    test('a note whose folder is written in another case still counts under that folder\'s parent', () {
      final odd = _note('x', 7, 'atlas');
      expect(matchesFolder(odd, 'Work', parents: _parents), isTrue);
      expect(matchesFolder(odd, 'Atlas', parents: _parents), isTrue);
      expect(matchesFolder(odd, 'Billing', parents: _parents), isFalse);
    });

    test('visibleNotes follows the same rule, newest first', () {
      List<String> ids(String folder, [SynthesisTriage triage = SynthesisTriage.all]) =>
          [for (final n in visibleNotes(notes, folder: folder, triage: triage, parents: _parents)) n.clusterId];
      expect(ids('Work'), ['b', 'a2', 'a1', 'w']);
      expect(ids('Work', SynthesisTriage.unread), ['a1', 'w']);
      expect(ids('Atlas', SynthesisTriage.read), ['a2']);
      expect(
        [for (final n in visibleNotes(notes, folder: 'Work', triage: SynthesisTriage.unread, keep: {'b'}, parents: _parents)) n.clusterId],
        ['b', 'a1', 'w'],
        reason: 'a kept note of a folder inside stays listed under its parent',
      );
    });

    test('folder counts: a parent totals its own notes and those inside it; each entry names its parent', () {
      final counts = folderCounts(notes, _names, parents: _parents);
      expect([for (final c in counts) c.name], ['Work', 'Atlas', 'Billing', 'Personal', 'Uncategorized', 'Ideas']);
      expect([for (final c in counts) c.count], [4, 2, 1, 1, 0, 1]);
      expect([for (final c in counts) c.unread], [2, 1, 0, 1, 0, 0]);
      expect([for (final c in counts) c.parent], [null, 'Work', 'Work', null, null, null]);
      // Without the hierarchy every folder counts only its own, as before.
      expect([for (final c in folderCounts(notes, _names)) c.count], [1, 2, 1, 1, 0, 1]);
      expect(folderCounts(notes, _names).every((c) => c.parent == null), isTrue);
    });
  });

  group('FolderPanel', () {
    Widget panel({String? selected, List<String>? picked, List<FolderCount>? folders}) => SizedBox(
          width: 288,
          child: FolderPanel(
            triage: SynthesisTriage.all,
            onTriageChanged: (_) {},
            selectedFolder: selected,
            totalCount: 6,
            totalUnread: 3,
            folders: folders ?? folderCounts(_notes(), _names, parents: _parents),
            onSelectAll: () {},
            onSelectFolder: (n) => picked?.add(n),
            onManageFolders: () {},
            onAddFolder: () {},
          ),
        );

    Future<void> pumpPanel(WidgetTester tester, Widget child) async {
      _phone(tester);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
    }

    Finder nameIn(String name) =>
        find.descendant(of: find.byKey(Key('folder_panel_row_$name')), matching: find.text(name));

    testWidgets('a folder inside another is indented under it; counts and badges stay in their column', (tester) async {
      await pumpPanel(tester, panel());

      double left(String name) => tester.getTopLeft(nameIn(name)).dx;
      double top(String name) => tester.getTopLeft(find.byKey(Key('folder_panel_row_$name'))).dy;
      expect(left('Atlas') - left('Work'), FolderPanel.childIndent);
      expect(left('Billing'), left('Atlas'));
      expect(left('Personal'), left('Work'));
      expect(left('Ideas'), left('Work'), reason: 'a folder that left the list is at the top level');
      expect(top('Work'), lessThan(top('Atlas')));
      expect(top('Atlas'), lessThan(top('Billing')));
      expect(top('Billing'), lessThan(top('Personal')));

      String countOf(String name) => tester.widget<Text>(find.byKey(Key('folder_panel_row_${name}_count'))).data!;
      expect(countOf('Work'), '4', reason: 'its own note and the three inside it');
      expect(countOf('Atlas'), '2');
      expect(countOf('Billing'), '1');
      String unreadOf(String name) => tester
          .widget<Text>(find.descendant(of: find.byKey(Key('folder_panel_row_${name}_unread')), matching: find.byType(Text)))
          .data!;
      expect(unreadOf('Work'), '2');
      expect(unreadOf('Atlas'), '1');
      expect(find.byKey(const Key('folder_panel_row_Billing_unread')), findsNothing);
      final workCount = tester.getRect(find.byKey(const Key('folder_panel_row_Work_count')));
      final atlasCount = tester.getRect(find.byKey(const Key('folder_panel_row_Atlas_count')));
      expect(atlasCount.right, workCount.right);
      expect(atlasCount.right, lessThanOrEqualTo(288));
      // No collapse control: every row is a plain folder row.
      expect(find.byIcon(Icons.expand_more), findsNothing);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('each row reports its own folder, and the chosen one is marked whichever level it is on', (tester) async {
      final picked = <String>[];
      await pumpPanel(tester, panel(selected: 'Atlas', picked: picked));

      await tester.tap(find.byKey(const Key('folder_panel_row_Atlas')));
      await tester.tap(find.byKey(const Key('folder_panel_row_Work')));
      expect(picked, ['Atlas', 'Work']);
      expect(tester.widget<Text>(nameIn('Atlas')).style!.fontWeight, FontWeight.w700);
      expect(tester.widget<Text>(nameIn('Work')).style!.fontWeight, FontWeight.w600);
    });

    testWidgets('the longest name inside a folder, with a badge and a large count, does not overflow', (tester) async {
      final long = 'W' * 24;
      await pumpPanel(
        tester,
        panel(folders: [
          const FolderCount(name: 'Work', count: 1200, unread: 99),
          FolderCount(name: long, count: 1100, unread: 88, parent: 'Work'),
        ]),
      );
      final name = tester.widget<Text>(nameIn(long));
      expect(name.maxLines, 1);
      expect(name.overflow, TextOverflow.ellipsis);
      expect(tester.getRect(find.byKey(Key('folder_panel_row_${long}_count'))).right, lessThanOrEqualTo(288));
      expect(tester.takeException(), isNull);
    });
  });

  group('SynthesisView', () {
    Finder labelIn(String id, String text) => find.descendant(of: _row(id), matching: find.text(text));

    testWidgets('under All notes a row names its folder, "Parent › Child" for a folder inside another', (tester) async {
      await _pumpHost(tester, _Host(notes: _notes()));

      expect(labelIn('a1', 'Work › Atlas'), findsOneWidget);
      expect(labelIn('b', 'Work › Billing'), findsOneWidget);
      expect(labelIn('w', 'Work'), findsOneWidget);
      expect(labelIn('p', 'Personal'), findsOneWidget);
      expect(labelIn('o', 'Ideas'), findsOneWidget);
      final label = tester.widget<Text>(labelIn('a1', 'Work › Atlas'));
      expect(label.maxLines, 1);
      expect(label.overflow, TextOverflow.ellipsis);
      expect(tester.takeException(), isNull);
    });

    testWidgets('choosing a folder in the panel lists its notes and those inside it; a folder inside lists its own',
        (tester) async {
      await _pumpHost(tester, _Host(notes: _notes(), panelOpen: true));
      expect(tester.widget<Text>(find.byKey(const Key('folder_panel_row_Work_count'))).data, '4');

      await tester.tap(find.byKey(const Key('folder_panel_row_Work')));
      await tester.pumpAndSettle();
      expect(_listedNotes(tester), ['w', 'a1', 'a2', 'b']);
      expect(find.descendant(of: find.byKey(const Key('synthesis_folder_button')), matching: find.text('Work')), findsOneWidget);
      // The list mixes folders, so every row still says which one.
      expect(labelIn('a1', 'Work › Atlas'), findsOneWidget);
      expect(labelIn('w', 'Work'), findsOneWidget);

      await tester.tap(find.byKey(const Key('synthesis_folder_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('folder_panel_row_Atlas')));
      await tester.pumpAndSettle();
      expect(_listedNotes(tester), ['a1', 'a2']);
      expect(find.descendant(of: find.byKey(const Key('synthesis_folder_button')), matching: find.text('Atlas')), findsOneWidget);
      expect(labelIn('a1', 'Work › Atlas'), findsNothing, reason: 'one folder only: no folder line, as before');
      expect(labelIn('a1', 'Atlas'), findsNothing);

      await tester.tap(find.byKey(const Key('synthesis_folder_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('folder_panel_row_Personal')));
      await tester.pumpAndSettle();
      expect(_listedNotes(tester), ['p']);
      expect(labelIn('p', 'Personal'), findsNothing, reason: 'a folder without folders inside lists one folder');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Edit mode: the folder chip says "Parent › Child", and moving to a folder inside another works',
        (tester) async {
      await _pumpHost(tester, _Host(notes: [_note('a1', 2, 'Atlas'), _note('p', 5, 'Personal')], readMode: false, notesOpen: true));

      final chip = find.byKey(const Key('cluster_folder_dropdown_a1'));
      expect(find.descendant(of: chip, matching: find.text('Work › Atlas')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('cluster_folder_dropdown_p')), matching: find.text('Personal')),
          findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('cluster_folder_dropdown_p')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cluster_folder_dropdown_p')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('folder_option_Billing')));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byKey(const Key('cluster_folder_dropdown_p')), matching: find.text('Work › Billing')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the longest "Parent › Child" ends in an ellipsis on the chip and the row instead of overflowing',
        (tester) async {
      _phone(tester);
      final parent = 'P' * 24;
      final child = 'C' * 24;
      final parents = {child: parent};
      SynthesisView view({required bool readMode, required bool open}) => SynthesisView(
            notes: [_note('a1', 2, child, title: 'T')],
            folderNames: [parent, child],
            folderParents: parents,
            folder: null,
            triage: SynthesisTriage.all,
            readMode: readMode,
            panelOpen: false,
            isOpen: (_) => open,
            hasWritingModel: true,
            pendingThoughts: 0,
            synthesisBusy: false,
            onFolderButton: () {},
            onDismissPanel: () {},
            onToggleAll: (_, _) {},
            onReadModeChanged: (_) {},
            onSelectAllNotes: () {},
            onSelectFolder: (_) {},
            onTriageChanged: (_) {},
            onManageFolders: () {},
            onAddFolder: () {},
            onChooseModel: () {},
            onSynthesizeNow: () {},
            onToggleNote: (_) {},
            onNoteRead: (_) {},
            onTaskToggled: (_, _, _) {},
            onToggleThoughts: (_) {},
            onFolderChanged: (_, _) {},
            onStyle: (_) {},
            onEditText: (_) {},
            onMerge: (_) {},
            onDelete: (_) {},
            onMoveOut: (_, _) {},
          );
      await tester.pumpWidget(ProviderScope(child: MaterialApp(home: Scaffold(body: view(readMode: false, open: true)))));
      await tester.pumpAndSettle();

      final path = '$parent › $child';
      final onChip = find.descendant(of: find.byKey(const Key('cluster_folder_dropdown_a1')), matching: find.text(path));
      expect(tester.widget<Text>(onChip).overflow, TextOverflow.ellipsis);
      expect(tester.getRect(find.byKey(const Key('cluster_folder_dropdown_a1'))).right, lessThanOrEqualTo(360));
      final onRow = find.descendant(of: _row('a1'), matching: find.text(path));
      expect(tester.widget<Text>(onRow).overflow, TextOverflow.ellipsis);
      expect(tester.getRect(onRow).right, lessThanOrEqualTo(360));
      expect(tester.takeException(), isNull);
    });
  });

  group('Move to folder', () {
    String? chosen;
    setUp(() => chosen = null);

    Future<void> Function() openSheet(WidgetTester tester, {String current = 'Personal'}) {
      return () async {
        _phone(tester);
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async => chosen =
                    await NoteFolderSheet.show(context, current: current, folderNames: _names, folderParents: _parents),
                child: const Text('open'),
              ),
            ),
          ),
        ));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
      };
    }

    Finder option(String name) => find.byKey(Key('folder_option_$name'));
    Finder textIn(String name, String text) => find.descendant(of: option(name), matching: find.text(text));

    testWidgets('lists the folders inside a folder under it, indented, the note\'s own checked', (tester) async {
      await openSheet(tester, current: 'Atlas')();

      expect(_offeredFolders(tester), ['Work', 'Atlas', 'Billing', 'Personal', 'Uncategorized']);
      expect(tester.getRect(option('Atlas')).left - tester.getRect(option('Work')).left, NoteFolderSheet.childIndent);
      expect(tester.getRect(option('Billing')).left, tester.getRect(option('Atlas')).left);
      expect(tester.getRect(option('Personal')).left, tester.getRect(option('Work')).left);
      expect(tester.getRect(option('Atlas')).right, tester.getRect(option('Work')).right, reason: 'the right edges line up');
      expect(tester.getRect(option('Atlas')).right, lessThanOrEqualTo(360));
      expect(textIn('Atlas', 'Atlas'), findsOneWidget, reason: 'under its parent it is named alone');
      expect(find.descendant(of: option('Atlas'), matching: find.byIcon(Icons.check)), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the search matches the names of both levels: a parent match also lists the folders inside it',
        (tester) async {
      await openSheet(tester)();

      await tester.enterText(find.byKey(const Key('folder_search_field')), 'WOR');
      await tester.pump();
      expect(_offeredFolders(tester), ['Work', 'Atlas', 'Billing']);
      expect(tester.getRect(option('Atlas')).left - tester.getRect(option('Work')).left, NoteFolderSheet.childIndent);

      // A folder inside another found by its own name is listed without its parent, named with it.
      await tester.enterText(find.byKey(const Key('folder_search_field')), 'atl');
      await tester.pump();
      expect(_offeredFolders(tester), ['Atlas']);
      expect(textIn('Atlas', 'Work › Atlas'), findsOneWidget);
      expect(tester.getRect(option('Atlas')).left, 20, reason: 'not indented: the sheet\'s own margin');

      // Descriptions never count.
      await tester.enterText(find.byKey(const Key('folder_search_field')), 'invoices');
      await tester.pump();
      expect(_offeredFolders(tester), isEmpty);
      expect(find.text('No folder matches'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('choosing a folder inside another returns its name', (tester) async {
      final open = openSheet(tester);
      await open();
      await tester.tap(option('Billing'));
      await tester.pumpAndSettle();
      expect(find.byType(NoteFolderSheet), findsNothing);
      expect(chosen, 'Billing', reason: 'the folder\'s name, not "Work › Billing"');
    });

    test('matching: own name or the name of the folder it is inside, ignoring case; an empty query lists all', () {
      expect(NoteFolderSheet.matching(_names, '', parents: _parents), _names);
      expect(NoteFolderSheet.matching(_names, 'work', parents: _parents), ['Work', 'Atlas', 'Billing']);
      expect(NoteFolderSheet.matching(_names, 'ill', parents: _parents), ['Billing']);
      expect(NoteFolderSheet.matching(_names, 'work'), ['Work'], reason: 'without the hierarchy: names only, as before');
    });
  });

  group('merge and move-out choosers', () {
    testWidgets('a note to merge into names its folder as "Parent › Child"', (tester) async {
      _phone(tester);
      final notes = [_note('p', 5, 'Personal'), _note('a1', 2, 'Atlas'), _note('w', 1, 'Work')];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: NoteMergeModal(
            sourceCluster: notes.first,
            availableClusters: notes,
            onMergeToTargetCluster: (_) {},
            folderParents: _parents,
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.descendant(of: find.byKey(const Key('merge_target_a1')), matching: find.text('Work › Atlas')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('merge_target_w')), matching: find.text('Work')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a note to move a thought to names its folder as "Parent › Child"', (tester) async {
      _phone(tester);
      final notes = [_note('p', 5, 'Personal'), _note('a1', 2, 'Atlas'), _note('w', 1, 'Work')];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: NoteEjectionModal(
              rawNote: notes.first.originNotes.first,
              currentCluster: notes.first,
              availableClusters: notes,
              onMoveToTargetCluster: (_) {},
              onMakeIndependent: () {},
              folderParents: _parents,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ejection_move_to_another_clubbed_note_button')));
      await tester.pumpAndSettle();

      expect(find.text('Work › Atlas'), findsOneWidget);
      expect(find.text('Work'), findsOneWidget);
      expect(tester.widget<Text>(find.text('Work › Atlas')).overflow, TextOverflow.ellipsis);
      expect(tester.takeException(), isNull);
    });
  });

  group('SynthesisScreen with the stored folders', () {
    setUp(mockHardwareChannel);

    testWidgets('reads both levels from the folder list: panel, selection, row labels and the chooser', (tester) async {
      _phone(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            notesRepositoryProvider.overrideWithValue(NotesRepository()),
            notesViewPrefsStoreProvider.overrideWithValue(InMemoryNotesViewPrefsStore(const NotesViewPrefs(readMode: false))),
            folderStoreProvider.overrideWithValue(_StoredFolders(_folders)),
            runtimePermissionGatewayProvider.overrideWithValue(FakePermissionGateway()),
            synthesisRepositoryProvider.overrideWith(() => SynthesisRepository(_notes())),
            activeSynthesisProfileProvider.overrideWithValue(ModelCatalogue.qwen3_4b.profile!),
          ],
          child: const MaterialApp(home: Scaffold(body: EditCommitFrame(child: SynthesisScreen()))),
        ),
      );
      final container = ProviderScope.containerOf(tester.element(find.byType(SynthesisScreen)));
      await container.read(foldersProvider.notifier).loaded;
      await tester.pumpAndSettle();

      expect(find.descendant(of: _row('a1'), matching: find.text('Work › Atlas')), findsOneWidget);

      await tester.tap(find.byKey(const Key('synthesis_folder_button')));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.byKey(const Key('folder_panel_row_Work_count'))).data, '4');
      expect(tester.widget<Text>(find.byKey(const Key('folder_panel_row_Atlas_count'))).data, '2');
      await tester.tap(find.byKey(const Key('folder_panel_row_Work')));
      await tester.pumpAndSettle();
      expect(_listedNotes(tester), ['w', 'a1', 'a2', 'b']);

      // Open a note of a folder inside Work and move it with the chooser.
      await tester.tap(_row('b'));
      await tester.pumpAndSettle();
      final chip = find.byKey(const Key('cluster_folder_dropdown_b'));
      expect(find.descendant(of: chip, matching: find.text('Work › Billing')), findsOneWidget);
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(_offeredFolders(tester), ['Work', 'Atlas', 'Billing', 'Personal', 'Uncategorized']);
      await tester.tap(find.byKey(const Key('folder_option_Atlas')));
      await tester.pumpAndSettle();
      expect(container.read(synthesisRepositoryProvider).firstWhere((n) => n.clusterId == 'b').folder, 'Atlas');
      expect(_listedNotes(tester), ['w', 'a1', 'a2', 'b'], reason: 'still inside Work');
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  });
}
