import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/data/journal_default_flag_store.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_session_store.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_hierarchy.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MemoryFolderStore implements FolderStore {
  List<FolderDefinition>? stored;
  int saves = 0;

  MemoryFolderStore([this.stored]);

  @override
  Future<List<FolderDefinition>?> load() async => stored;

  @override
  Future<void> save(List<FolderDefinition> folders) async {
    saves++;
    stored = List.of(folders);
  }
}

List<String> names(List<FolderDefinition> folders) => [for (final f in folders) f.name];

/// Keeps the lines in memory instead of writing a log file.
class _RecordingLogger extends AppLogger {
  final List<String> infos = [];
  final List<String> warnings = [];

  @override
  Future<void> info(String message) async => infos.add(message);

  @override
  Future<void> warning(String message) async => warnings.add(message);

  @override
  Future<void> error(String message, {dynamic error, StackTrace? stackTrace}) async {}
}

/// A flag store that can be told to fail, and counts its marks.
class FakeJournalFlag implements JournalDefaultFlagStore {
  bool done;
  int marks = 0;
  Object? readError;

  FakeJournalFlag({this.done = false});

  @override
  Future<bool> isJournalSwitched() async {
    final error = readError;
    if (error != null) throw error;
    return done;
  }

  @override
  Future<void> markJournalSwitched() async {
    marks++;
    done = true;
  }
}

void main() {
  // The tour of the tips offers its field for the line about work only while a line would be kept
  // (user decision 2026-12-13).
  group('workTakesALine', () {
    FolderDefinition work({String? description, String? parent}) {
      final starter = defaultFolders.firstWhere((f) => f.name == workFolderName);
      return FolderDefinition(
        name: workFolderName,
        description: description ?? starter.description,
        defaultStyleId: starter.defaultStyleId,
        parent: parent,
      );
    }

    test('the folders the app starts with take a line', () {
      expect(workTakesALine(defaultFolders), isTrue);
    });

    test('not once Work has a description of the user\'s own, also one made from a line', () {
      final others = defaultFolders.where((f) => f.name != workFolderName);
      expect(workTakesALine([work(description: 'My bakery.'), ...others]), isFalse);
      expect(workTakesALine([work(description: workDescriptionWith('I run a bakery')), ...others]), isFalse);
    });

    test('not without a Work folder at the top level', () {
      final others = defaultFolders.where((f) => f.name != workFolderName).toList();
      expect(workTakesALine(others), isFalse);
      expect(workTakesALine([work(parent: others.first.name), ...others]), isFalse);
    });
  });

  late MemoryFolderStore store;
  late SynthesisSessionStore sessionStore;

  setUp(() {
    store = MemoryFolderStore();
    sessionStore = SynthesisSessionStore();
  });

  ProviderContainer launch() {
    final c = ProviderContainer(overrides: [
      folderStoreProvider.overrideWithValue(store),
      notesRepositoryProvider.overrideWithValue(NotesRepository()),
      synthesisSessionStoreProvider.overrideWithValue(sessionStore),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  Future<FolderSettingsNotifier> loaded(ProviderContainer c) async {
    final n = c.read(foldersProvider.notifier);
    await n.loaded;
    return n;
  }

  test('starts with the default folders, Uncategorized last', () async {
    final c = launch();
    expect(names(c.read(foldersProvider)), ['Work', 'Personal', 'Journal', 'Uncategorized']);
    await loaded(c);
    expect(c.read(foldersProvider).map((f) => f.description), defaultFolders.map((f) => f.description));
  });

  test('changes are saved and restored on the next launch', () async {
    final first = launch();
    final n = await loaded(first);
    expect(await n.add('Garden', 'plants, the allotment, seeds.'), FolderChange.done);
    expect(await n.updateDescription('Work', 'the day job.'), FolderChange.done);

    final second = launch();
    await loaded(second);
    final restored = second.read(foldersProvider);
    expect(names(restored), ['Work', 'Personal', 'Journal', 'Garden', 'Uncategorized']);
    expect(restored.firstWhere((f) => f.name == 'Garden').description, 'plants, the allotment, seeds.');
    expect(restored.firstWhere((f) => f.name == 'Work').description, 'the day job.');
  });

  test('the shared-preferences store round-trips names and descriptions under synthesis.folders', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = SharedPreferencesFolderStore();
    expect(await prefs.load(), isNull);
    const folders = [
      FolderDefinition(name: "Kid's \"Big\" Plans", description: 'school, sport: weekends.'),
      FolderDefinition(name: 'Uncategorized', description: 'none.'),
    ];
    await prefs.save(folders);
    final back = await prefs.load();
    expect(names(back!), names(folders));
    expect(back.first.description, 'school, sport: weekends.');
    expect((await SharedPreferences.getInstance()).getString('synthesis.folders'), isNotNull);
  });

  group('default style', () {
    // User decision 2026-12-07 (`b-journal`): the notes of the Journal folder are diary entries, so
    // the Journal folder starts with the journal style; every other folder starts organised.
    test('every folder starts organised, except Journal, which starts as a journal entry', () async {
      final c = launch();
      await loaded(c);
      expect({for (final f in c.read(foldersProvider)) f.name: f.defaultStyleId},
          {'Work': 'organised', 'Personal': 'organised', 'Journal': 'journal', 'Uncategorized': 'organised'});
      expect(const FolderDefinition(name: 'X', description: 'x').defaultStyleId, 'organised');
    });

    test('the shared-preferences store round-trips the style; legacy JSON without it and unknown ids load organised',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = SharedPreferencesFolderStore();
      await prefs.save(const [
        FolderDefinition(name: 'Diary', description: 'd', defaultStyleId: 'journal'),
        FolderDefinition(name: 'Uncategorized', description: 'u', defaultStyleId: 'bullets'),
      ]);
      expect((await prefs.load())!.map((f) => f.defaultStyleId), ['journal', 'bullets']);

      SharedPreferences.setMockInitialValues({
        'synthesis.folders': '[{"name":"Old","description":"o"},'
            '{"name":"Odd","description":"x","defaultStyleId":"no-such-style"},'
            '{"name":"Hand","description":"h","defaultStyleId":"manual"},'
            '{"name":"Num","description":"n","defaultStyleId":3}]',
      });
      final legacy = await SharedPreferencesFolderStore().load();
      expect(names(legacy!), ['Old', 'Odd', 'Hand', 'Num']);
      expect(legacy.map((f) => f.defaultStyleId).toSet(), {'organised'});
    });

    test('updateDefaultStyle changes any folder, Uncategorized included, and is restored on the next launch',
        () async {
      final first = launch();
      final n = await loaded(first);
      expect(await n.updateDefaultStyle('Journal', 'journal'), FolderChange.done);
      expect(await n.updateDefaultStyle('Uncategorized', 'bullets'), FolderChange.done);
      expect(first.read(foldersProvider).last.name, 'Uncategorized');
      expect(first.read(foldersProvider).last.description, defaultFolders.last.description);

      final second = launch();
      await loaded(second);
      expect({for (final f in second.read(foldersProvider)) f.name: f.defaultStyleId},
          {'Work': 'organised', 'Personal': 'organised', 'Journal': 'journal', 'Uncategorized': 'bullets'});
    });

    test('updateDefaultStyle refuses an id that is not a selectable style, and an unknown folder', () async {
      final c = launch();
      final n = await loaded(c);
      expect(await n.updateDefaultStyle('Work', 'no-such-style'), FolderChange.styleUnknown);
      expect(await n.updateDefaultStyle('Work', 'manual'), FolderChange.styleUnknown);
      expect(await n.updateDefaultStyle('Nope', 'journal'), FolderChange.notFound);
      expect(c.read(foldersProvider).first.defaultStyleId, 'organised');
    });

    test('add takes a default style; an unknown one is refused', () async {
      final c = launch();
      final n = await loaded(c);
      expect(await n.add('Garden', 'plants.', defaultStyleId: 'casual'), FolderChange.done);
      expect(await n.add('Ideas', 'ideas.', defaultStyleId: 'manual'), FolderChange.styleUnknown);
      expect(c.read(foldersProvider).firstWhere((f) => f.name == 'Garden').defaultStyleId, 'casual');
      expect(names(c.read(foldersProvider)), isNot(contains('Ideas')));
    });

    test('Original words can be a folder default: add, update and the next launch keep it (Round 7, decision 7)',
        () async {
      final first = launch();
      final n = await loaded(first);
      expect(await n.add('Diary', 'days.', defaultStyleId: 'original'), FolderChange.done);
      expect(await n.updateDefaultStyle('Work', 'original'), FolderChange.done);
      expect(await n.updateDefaultStyle('Uncategorized', 'original'), FolderChange.done);
      expect(store.stored!.firstWhere((f) => f.name == 'Diary').defaultStyleId, 'original');

      final second = launch();
      await loaded(second);
      expect({for (final f in second.read(foldersProvider)) f.name: f.defaultStyleId},
          // Journal: the journal style by default since the user's decision 2026-12-07 (`b-journal`).
          {'Work': 'original', 'Personal': 'organised', 'Journal': 'journal', 'Diary': 'original', 'Uncategorized': 'original'});
      // A note edited by hand is still never a default.
      expect(await second.read(foldersProvider.notifier).updateDefaultStyle('Work', 'manual'), FolderChange.styleUnknown);
      expect(await second.read(foldersProvider.notifier).add('Hand', 'h.', defaultStyleId: 'manual'),
          FolderChange.styleUnknown);
    });

    test('the shared-preferences store round-trips Original words and still reads manual as organised', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = SharedPreferencesFolderStore();
      await prefs.save(const [
        FolderDefinition(name: 'Diary', description: 'd', defaultStyleId: 'original'),
        FolderDefinition(name: 'Hand', description: 'h', defaultStyleId: 'manual'),
      ]);
      expect((await prefs.load())!.map((f) => f.defaultStyleId), ['original', 'organised']);
    });

    test('rename and a new description keep the default style', () async {
      final c = launch();
      final n = await loaded(c);
      await n.updateDefaultStyle('Journal', 'journal');
      expect(await n.rename('Journal', 'Diary'), FolderChange.done);
      expect(await n.updateDescription('Diary', 'moods.'), FolderChange.done);
      expect(c.read(foldersProvider).firstWhere((f) => f.name == 'Diary').defaultStyleId, 'journal');
    });

    test('a stored list keeps each style, Uncategorized\'s too, and reads unknown ones as organised', () async {
      store.stored = const [
        FolderDefinition(name: 'Garden', description: 'plants.', defaultStyleId: 'actionable'),
        FolderDefinition(name: 'Odd', description: 'x', defaultStyleId: 'no-such-style'),
        FolderDefinition(name: 'Uncategorized', description: 'edited elsewhere.', defaultStyleId: 'concise'),
      ];
      final c = launch();
      await loaded(c);
      expect({for (final f in c.read(foldersProvider)) f.name: f.defaultStyleId},
          {'Garden': 'actionable', 'Odd': 'organised', 'Uncategorized': 'concise'});
      expect(c.read(foldersProvider).last.description, defaultFolders.last.description);
    });

    test('removing or renaming a folder does not restyle its sessions', () async {
      SynthesisCluster s(String id, String folder, String style) => SynthesisCluster(
            clusterId: id,
            sequenceNumber: '#S-01',
            folder: folder,
            synthesizedContent: 'Note',
            sessionStart: DateTime(2026, 11, 26, 9),
            sessionEnd: DateTime(2026, 11, 26, 9),
            sessionDuration: Duration.zero,
            originNotes: [
              SynthesisOriginNote(id: id.hashCode, formattedSequence: '#01', cleanedText: 't', timestamp: DateTime(2026, 11, 26, 9)),
            ],
            appliedStyleId: style,
          );
      await sessionStore.put(s('w', 'Work', 'journal'));
      await sessionStore.put(s('p', 'Personal', 'organised'));
      final c = launch();
      final n = await loaded(c);
      await n.updateDefaultStyle('Uncategorized', 'bullets');
      await n.updateDefaultStyle('Journal', 'casual');

      expect(await n.remove('Work'), FolderChange.done);
      expect(await n.rename('Personal', 'Journal 2'), FolderChange.done);

      final sessions = {for (final x in c.read(synthesisRepositoryProvider)) x.clusterId: x};
      expect(sessions['w']!.folder, 'Uncategorized');
      expect(sessions['w']!.appliedStyleId, 'journal');
      expect(sessions['w']!.isReprocessing, isFalse);
      expect(sessions['p']!.folder, 'Journal 2');
      expect(sessions['p']!.appliedStyleId, 'organised');
      expect(sessions['p']!.isReprocessing, isFalse);
    });
  });

  group('add', () {
    test('trims the name and description and inserts before Uncategorized', () async {
      final c = launch();
      final n = await loaded(c);
      expect(await n.add('  Side   project ', '  evenings.  '), FolderChange.done);
      expect(names(c.read(foldersProvider)), ['Work', 'Personal', 'Journal', 'Side project', 'Uncategorized']);
      expect(c.read(foldersProvider)[3].description, 'evenings.');
      expect(store.stored, isNotNull);
    });

    test('an empty description becomes a neutral default', () async {
      final c = launch();
      final n = await loaded(c);
      expect(await n.add('Garden', '   '), FolderChange.done);
      expect(c.read(foldersProvider).firstWhere((f) => f.name == 'Garden').description, 'Thoughts about Garden.');
    });

    test('a name must be 1 to 24 characters', () async {
      final c = launch();
      final n = await loaded(c);
      expect(await n.add('   ', 'x'), FolderChange.nameEmpty);
      expect(await n.add('A' * 25, 'x'), FolderChange.nameTooLong);
      expect(await n.add('A' * 24, 'x'), FolderChange.done);
      expect(await n.add('B', 'x'), FolderChange.done);
    });

    test('a name must be unique ignoring case, Uncategorized included', () async {
      final c = launch();
      final n = await loaded(c);
      expect(await n.add('work', 'x'), FolderChange.nameTaken);
      expect(await n.add('UNCATEGORIZED', 'x'), FolderChange.nameTaken);
      expect(names(c.read(foldersProvider)), names(defaultFolders));
    });

    test('a name cannot hold control characters', () async {
      final c = launch();
      final n = await loaded(c);
      expect(await n.add('Bad\u0007name', 'x'), FolderChange.nameInvalid);
    });

    // User decision 2026-12-09, FR11.41: the limit is 300 characters, where it was 200, so that the
    // Work description with the person's line in it fits (see `workDescriptionWith`).
    test('a description may be at most 300 characters', () async {
      final c = launch();
      final n = await loaded(c);
      expect(maxFolderDescriptionLength, 300);
      expect(await n.add('Long', 'd' * 301), FolderChange.descriptionTooLong);
      expect(await n.add('Long', 'd' * 300), FolderChange.done);
    });

    // User decision 2026-12-07 (`c-levels`, FR11.40: "a folder may contain folders; there is no
    // third level"): with two levels the limit is 24 folders in total, where it was 12.
    test('at most 24 folders in total', () async {
      final c = launch();
      final n = await loaded(c);
      for (var i = 0; i < 20; i++) {
        expect(await n.add('Extra $i', ''), FolderChange.done);
      }
      expect(c.read(foldersProvider).length, 24);
      expect(maxFolderCount, 24);
      expect(await n.add('One too many', ''), FolderChange.tooManyFolders);
      expect(c.read(foldersProvider).last.name, 'Uncategorized');
    });
  });

  group('updateDescription', () {
    test('changes any folder except Uncategorized and validates the description', () async {
      final c = launch();
      final n = await loaded(c);
      expect(await n.updateDescription('Journal', ' moods. '), FolderChange.done);
      expect(c.read(foldersProvider).firstWhere((f) => f.name == 'Journal').description, 'moods.');
      // User decision 2026-12-09, FR11.41: the limit is 300 characters, where it was 200.
      expect(await n.updateDescription('Journal', 'd' * 301), FolderChange.descriptionTooLong);
      expect(await n.updateDescription('Uncategorized', 'anything'), FolderChange.protectedFolder);
      expect(await n.updateDescription('Nope', 'x'), FolderChange.notFound);
    });
  });

  group('rename and remove move the stored sessions', () {
    SynthesisCluster session(String id, String folder) => SynthesisCluster(
          clusterId: id,
          sequenceNumber: '#S-01',
          folder: folder,
          synthesizedContent: 'Note',
          sessionStart: DateTime(2026, 11, 26, 9),
          sessionEnd: DateTime(2026, 11, 26, 9),
          sessionDuration: Duration.zero,
          originNotes: [
            SynthesisOriginNote(id: id.hashCode, formattedSequence: '#01', cleanedText: 't', timestamp: DateTime(2026, 11, 26, 9)),
          ],
        );

    Map<String, String> foldersOf(ProviderContainer c) =>
        {for (final s in c.read(synthesisRepositoryProvider)) s.clusterId: s.folder};

    test('rename changes the folder and every session filed under it, keeping its place', () async {
      await sessionStore.put(session('w', 'Work'));
      await sessionStore.put(session('p', 'Personal'));
      final c = launch();
      final n = await loaded(c);

      expect(await n.rename('Work', 'Job'), FolderChange.done);

      expect(names(c.read(foldersProvider)), ['Job', 'Personal', 'Journal', 'Uncategorized']);
      expect(foldersOf(c), {'w': 'Job', 'p': 'Personal'});
      await c.read(synthesisRepositoryProvider.notifier).pendingWrites;
      expect({for (final s in await sessionStore.loadAll()) s.clusterId: s.folder}, {'w': 'Job', 'p': 'Personal'});
    });

    test('rename validates the new name', () async {
      final c = launch();
      final n = await loaded(c);
      expect(await n.rename('Work', 'personal'), FolderChange.nameTaken);
      expect(await n.rename('Work', ''), FolderChange.nameEmpty);
      expect(await n.rename('Work', 'W' * 25), FolderChange.nameTooLong);
      expect(await n.rename('Nope', 'X'), FolderChange.notFound);
      expect(await n.rename('Work', 'WORK'), FolderChange.done, reason: 'its own name in another case');
      expect(names(c.read(foldersProvider)).first, 'WORK');
    });

    test('remove deletes the folder and moves its sessions to Uncategorized', () async {
      await sessionStore.put(session('w', 'Work'));
      await sessionStore.put(session('j', 'Journal'));
      final c = launch();
      final n = await loaded(c);

      expect(await n.remove('Work'), FolderChange.done);

      expect(names(c.read(foldersProvider)), ['Personal', 'Journal', 'Uncategorized']);
      expect(foldersOf(c), {'w': 'Uncategorized', 'j': 'Journal'});
      expect(await n.remove('Work'), FolderChange.notFound);
    });

    test('Uncategorized cannot be renamed or removed and stays last', () async {
      final c = launch();
      final n = await loaded(c);
      expect(await n.rename('Uncategorized', 'Misc'), FolderChange.protectedFolder);
      expect(await n.remove('Uncategorized'), FolderChange.protectedFolder);
      await n.add('Garden', '');
      expect(c.read(foldersProvider).last.name, 'Uncategorized');
    });
  });

  // User decision 2026-12-07 (`c-levels`, FR11.40): "a folder may contain folders; there is no
  // third level". A folder names its parent; names stay unique across both levels.
  group('two levels', () {
    SynthesisCluster session(String id, String folder) => SynthesisCluster(
          clusterId: id,
          sequenceNumber: '#S-01',
          folder: folder,
          synthesizedContent: 'Note',
          sessionStart: DateTime(2026, 12, 7, 9),
          sessionEnd: DateTime(2026, 12, 7, 9),
          sessionDuration: Duration.zero,
          originNotes: [
            SynthesisOriginNote(id: id.hashCode, formattedSequence: '#01', cleanedText: 't', timestamp: DateTime(2026, 12, 7, 9)),
          ],
        );

    Map<String, String> sessionFolders(ProviderContainer c) =>
        {for (final s in c.read(synthesisRepositoryProvider)) s.clusterId: s.folder};

    /// Every folder in list order as `Name` or `Parent>Name`.
    List<String> tree(ProviderContainer c) =>
        [for (final f in c.read(foldersProvider)) f.parent == null ? f.name : '${f.parent}>${f.name}'];

    const workTree = [
      FolderDefinition(name: 'Work', description: 'the job.'),
      FolderDefinition(name: 'Atlas', description: 'the Atlas project.', parent: 'Work'),
      FolderDefinition(name: 'Billing', description: 'invoices.', parent: 'Work'),
      FolderDefinition(name: 'Personal', description: 'home.'),
    ];

    group('storage', () {
      test('the shared-preferences store writes "parent" only for a child and reads it back', () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = SharedPreferencesFolderStore();
        await prefs.save(workTree);
        final raw = (await SharedPreferences.getInstance()).getString('synthesis.folders')!;
        expect(raw, contains('"parent":"Work"'));
        expect('"parent"'.allMatches(raw), hasLength(2), reason: 'absent for a top-level folder');
        expect([for (final f in (await prefs.load())!) f.parent], [null, 'Work', 'Work', null]);
      });

      test('legacy JSON without "parent" loads every folder at the top level, unchanged', () async {
        SharedPreferences.setMockInitialValues({
          'synthesis.folders': '[{"name":"Work","description":"w","defaultStyleId":"journal"},'
              '{"name":"Garden","description":"g"},'
              '{"name":"Odd","description":"o","parent":7},'
              '{"name":"Uncategorized","description":"u"}]',
        });
        final legacy = await SharedPreferencesFolderStore().load();
        expect(names(legacy!), ['Work', 'Garden', 'Odd', 'Uncategorized']);
        expect(legacy.map((f) => f.parent).toSet(), {null});
        expect(legacy.first.defaultStyleId, 'journal');

        store.stored = legacy;
        final c = launch();
        await loaded(c);
        expect(tree(c), ['Work', 'Garden', 'Odd', 'Uncategorized']);
      });

      test('a restart restores the tree', () async {
        final first = launch();
        final n = await loaded(first);
        expect(await n.add('Atlas', 'the project.', parent: 'Work'), FolderChange.done);
        final second = launch();
        await loaded(second);
        expect(tree(second), ['Work', 'Work>Atlas', 'Personal', 'Journal', 'Uncategorized']);
      });
    });

    group('a stored list is made valid on load', () {
      test('children are listed directly after their parent, in stored order; top-level order is kept', () async {
        store.stored = const [
          FolderDefinition(name: 'Atlas', description: 'a', parent: 'Work'),
          FolderDefinition(name: 'Personal', description: 'p'),
          FolderDefinition(name: 'Work', description: 'w'),
          FolderDefinition(name: 'Billing', description: 'b', parent: 'Work'),
          FolderDefinition(name: 'Uncategorized', description: 'u'),
        ];
        final c = launch();
        await loaded(c);
        expect(tree(c), ['Personal', 'Work', 'Work>Atlas', 'Work>Billing', 'Uncategorized']);
      });

      test('a dangling parent, Uncategorized as parent or the folder itself: the folder becomes top level', () async {
        store.stored = const [
          FolderDefinition(name: 'Gone', description: 'g', parent: 'No such folder'),
          FolderDefinition(name: 'Misc', description: 'm', parent: 'Uncategorized'),
          FolderDefinition(name: 'Self', description: 's', parent: 'Self'),
          FolderDefinition(name: 'Uncategorized', description: 'u'),
        ];
        final c = launch();
        await loaded(c);
        expect(tree(c), ['Gone', 'Misc', 'Self', 'Uncategorized']);
      });

      test('a three-level attempt: the folder whose parent is itself a child becomes top level', () async {
        store.stored = const [
          FolderDefinition(name: 'Work', description: 'w'),
          FolderDefinition(name: 'Atlas', description: 'a', parent: 'Work'),
          FolderDefinition(name: 'Sprint', description: 's', parent: 'Atlas'),
        ];
        final c = launch();
        await loaded(c);
        expect(tree(c), ['Work', 'Work>Atlas', 'Sprint', 'Uncategorized']);
      });

      test('two folders that name each other as parent both load at the top level', () async {
        store.stored = const [
          FolderDefinition(name: 'A', description: 'a', parent: 'B'),
          FolderDefinition(name: 'B', description: 'b', parent: 'A'),
        ];
        final c = launch();
        await loaded(c);
        expect(tree(c), ['A', 'B', 'Uncategorized']);
      });

      test('Uncategorized is top level and last, whatever parent was stored for it', () async {
        store.stored = const [
          FolderDefinition(name: 'Uncategorized', description: 'u', parent: 'Work'),
          FolderDefinition(name: 'Work', description: 'w'),
        ];
        final c = launch();
        await loaded(c);
        expect(tree(c), ['Work', 'Uncategorized']);
      });

      test('a child whose label another folder already has becomes top level', () async {
        store.stored = const [
          FolderDefinition(name: 'A', description: 'a'),
          FolderDefinition(name: 'A / B', description: 'ab'),
          FolderDefinition(name: 'B', description: 'b', parent: 'A'),
          FolderDefinition(name: 'B / C', description: 'bc', parent: 'A'),
          FolderDefinition(name: 'C', description: 'c', parent: 'A / B'),
        ];
        final c = launch();
        await loaded(c);
        // "A / B" (child B of A) repeats the top-level name; "A / B / C" is both B / C in A and C in A / B.
        expect(tree(c), ['A', 'A>B / C', 'A / B', 'B', 'C', 'Uncategorized']);
        final labels = [for (final f in c.read(foldersProvider)) folderModelLabel(f).toLowerCase()];
        expect(labels.toSet(), hasLength(labels.length));
      });

      test('more than 24 stored folders: the first 23 and Uncategorized', () async {
        store.stored = [for (var i = 0; i < 30; i++) FolderDefinition(name: 'F$i', description: 'd')];
        final c = launch();
        await loaded(c);
        expect(c.read(foldersProvider), hasLength(24));
        expect(names(c.read(foldersProvider)).take(2), ['F0', 'F1']);
        expect(c.read(foldersProvider).last.name, 'Uncategorized');
      });
    });

    group('add', () {
      test('a child is inserted after its parent\'s last child and saved with its parent', () async {
        final c = launch();
        final n = await loaded(c);
        expect(await n.add('Atlas', 'the project.', parent: 'Work'), FolderChange.done);
        expect(await n.add('Billing', 'invoices.', parent: 'Work', defaultStyleId: 'bullets'), FolderChange.done);
        expect(await n.add('Garden', 'plants.'), FolderChange.done);
        expect(tree(c), ['Work', 'Work>Atlas', 'Work>Billing', 'Personal', 'Journal', 'Garden', 'Uncategorized']);
        expect(store.stored!.firstWhere((f) => f.name == 'Billing').parent, 'Work');
        expect(c.read(foldersProvider).firstWhere((f) => f.name == 'Billing').defaultStyleId, 'bullets');
      });

      test('refuses a parent that does not exist, is itself a child or is Uncategorized', () async {
        store.stored = workTree;
        final c = launch();
        final n = await loaded(c);
        expect(await n.add('X', '', parent: 'Nope'), FolderChange.parentNotFound);
        expect(await n.add('X', '', parent: 'Atlas'), FolderChange.parentIsChild);
        expect(await n.add('X', '', parent: 'Uncategorized'), FolderChange.parentProtected);
        expect(names(c.read(foldersProvider)), isNot(contains('X')));
      });

      test('names stay unique across both levels, ignoring case', () async {
        store.stored = workTree;
        final c = launch();
        final n = await loaded(c);
        expect(await n.add('atlas', ''), FolderChange.nameTaken, reason: 'a child already has it');
        expect(await n.add('ATLAS', '', parent: 'Personal'), FolderChange.nameTaken, reason: 'also under another parent');
        expect(await n.add('personal', '', parent: 'Work'), FolderChange.nameTaken, reason: 'a top-level folder has it');
      });

      test('children count towards the 24 folders', () async {
        final c = launch();
        final n = await loaded(c);
        for (var i = 0; i < 20; i++) {
          expect(await n.add('Project $i', '', parent: 'Work'), FolderChange.done);
        }
        expect(c.read(foldersProvider), hasLength(24));
        expect(await n.add('One more', '', parent: 'Work'), FolderChange.tooManyFolders);
        expect(await n.add('One more', ''), FolderChange.tooManyFolders);
      });
    });

    group('setParent', () {
      test('moves a folder under a top-level folder, as its last child', () async {
        store.stored = workTree;
        final c = launch();
        final n = await loaded(c);
        await n.add('Garden', 'plants.');
        expect(await n.setParent('Garden', 'Work'), FolderChange.done);
        expect(tree(c), ['Work', 'Work>Atlas', 'Work>Billing', 'Work>Garden', 'Personal', 'Uncategorized']);
        expect(store.stored!.firstWhere((f) => f.name == 'Garden').parent, 'Work');
        expect(await n.setParent('Garden', 'Personal'), FolderChange.done);
        expect(tree(c), ['Work', 'Work>Atlas', 'Work>Billing', 'Personal', 'Personal>Garden', 'Uncategorized']);
      });

      test('back to the top level it stands right after its former parent\'s folders', () async {
        store.stored = workTree;
        final c = launch();
        final n = await loaded(c);
        expect(await n.setParent('Atlas', null), FolderChange.done);
        expect(tree(c), ['Work', 'Work>Billing', 'Atlas', 'Personal', 'Uncategorized']);
        expect(store.stored!.firstWhere((f) => f.name == 'Atlas').parent, isNull);
      });

      test('the same parent again changes and saves nothing', () async {
        store.stored = workTree;
        final c = launch();
        final n = await loaded(c);
        final saves = store.saves;
        expect(await n.setParent('Atlas', 'Work'), FolderChange.done);
        expect(await n.setParent('Personal', null), FolderChange.done);
        expect(store.saves, saves);
      });

      test('is refused for a folder with children, a target that is a child, Uncategorized, itself or missing', () async {
        store.stored = workTree;
        final c = launch();
        final n = await loaded(c);
        expect(await n.setParent('Work', 'Personal'), FolderChange.hasChildren);
        expect(await n.setParent('Personal', 'Atlas'), FolderChange.parentIsChild);
        expect(await n.setParent('Personal', 'Uncategorized'), FolderChange.parentProtected);
        expect(await n.setParent('Personal', 'Personal'), FolderChange.parentIsSelf);
        expect(await n.setParent('Personal', 'Nope'), FolderChange.parentNotFound);
        expect(await n.setParent('Nope', 'Work'), FolderChange.notFound);
        expect(await n.setParent('Uncategorized', 'Work'), FolderChange.protectedFolder);
        expect(tree(c), ['Work', 'Work>Atlas', 'Work>Billing', 'Personal', 'Uncategorized']);
      });

      test('moving a folder leaves its notes where they are', () async {
        await sessionStore.put(session('p', 'Personal'));
        store.stored = workTree;
        final c = launch();
        final n = await loaded(c);
        expect(await n.setParent('Personal', 'Work'), FolderChange.done);
        await c.read(synthesisRepositoryProvider.notifier).hydrated;
        expect(sessionFolders(c), {'p': 'Personal'});
      });
    });

    group('two folders never have the same label', () {
      test('a top-level name equal to a child\'s label is refused as taken, also in another case', () async {
        store.stored = const [
          FolderDefinition(name: 'A', description: 'a'),
          FolderDefinition(name: 'B', description: 'b', parent: 'A'),
          FolderDefinition(name: 'X', description: 'x'),
        ];
        final c = launch();
        final n = await loaded(c);
        expect(await n.add('A / B', ''), FolderChange.nameTaken);
        expect(await n.add('a / b', ''), FolderChange.nameTaken);
        expect(await n.rename('X', 'A / B'), FolderChange.nameTaken);
        expect(await n.add('A / C', ''), FolderChange.done, reason: 'no folder has this label');
      });

      test('a child whose label a top-level name already is, is refused as taken', () async {
        store.stored = const [
          FolderDefinition(name: 'A', description: 'a'),
          FolderDefinition(name: 'C', description: 'c', parent: 'A'),
          FolderDefinition(name: 'A / B', description: 'ab'),
          FolderDefinition(name: 'B', description: 'b'),
          FolderDefinition(name: 'P', description: 'p'),
          FolderDefinition(name: 'D', description: 'd', parent: 'P'),
        ];
        final c = launch();
        final n = await loaded(c);
        expect(await n.setParent('B', 'A'), FolderChange.nameTaken, reason: 'B in A would be "A / B"');
        expect(await n.remove('B'), FolderChange.done);
        expect(await n.rename('C', 'B'), FolderChange.nameTaken, reason: 'C in A renamed B would be "A / B"');
        expect(await n.add('B', '', parent: 'A'), FolderChange.nameTaken);
        expect(await n.rename('D', 'B'), FolderChange.done, reason: '"P / B" is free');
        expect(tree(c), ['A', 'A>C', 'A / B', 'P', 'P>B', 'Uncategorized']);
      });

      test('renaming a parent is refused when a child\'s new label would repeat another folder\'s', () async {
        store.stored = const [
          FolderDefinition(name: 'A / B', description: 'ab'),
          FolderDefinition(name: 'P', description: 'p'),
          FolderDefinition(name: 'B', description: 'b', parent: 'P'),
        ];
        final c = launch();
        final n = await loaded(c);
        expect(await n.rename('P', 'A'), FolderChange.nameTaken, reason: 'B in A would be "A / B"');
        expect(tree(c), ['A / B', 'P', 'P>B', 'Uncategorized']);
      });

      test('a child that would take another child\'s label at the top level is refused; removing its parent '
          'still leaves every label unique', () async {
        store.stored = const [
          FolderDefinition(name: 'X', description: 'x'),
          FolderDefinition(name: 'Y', description: 'y', parent: 'X'),
          FolderDefinition(name: 'P', description: 'p'),
          FolderDefinition(name: 'X / Y', description: 'xy', parent: 'P'),
        ];
        final c = launch();
        final n = await loaded(c);
        expect(await n.setParent('X / Y', null), FolderChange.nameTaken);
        expect(await n.remove('P'), FolderChange.done);
        final labels = [for (final f in c.read(foldersProvider)) folderModelLabel(f).toLowerCase()];
        expect(labels.toSet(), hasLength(labels.length));
        expect(names(c.read(foldersProvider)).toSet(), {'X', 'Y', 'X / Y', 'Uncategorized'});
      });
    });

    group('rename and remove', () {
      test('renaming a parent: its children follow it, and every note stays in its folder', () async {
        await sessionStore.put(session('w', 'Work'));
        await sessionStore.put(session('a', 'Atlas'));
        store.stored = workTree;
        final c = launch();
        final n = await loaded(c);

        expect(await n.rename('Work', 'Job'), FolderChange.done);

        expect(tree(c), ['Job', 'Job>Atlas', 'Job>Billing', 'Personal', 'Uncategorized']);
        expect([for (final f in store.stored!) f.parent], [null, 'Job', 'Job', null, null]);
        expect(sessionFolders(c), {'w': 'Job', 'a': 'Atlas'});
      });

      test('renaming a child keeps its parent and moves its notes to the new name', () async {
        await sessionStore.put(session('a', 'Atlas'));
        store.stored = workTree;
        final c = launch();
        final n = await loaded(c);
        expect(await n.rename('Atlas', 'Apollo'), FolderChange.done);
        expect(tree(c), ['Work', 'Work>Apollo', 'Work>Billing', 'Personal', 'Uncategorized']);
        expect(sessionFolders(c), {'a': 'Apollo'});
      });

      test('removing a parent: its children become top-level folders at its place and keep their notes; '
          'its own notes go to Uncategorized', () async {
        await sessionStore.put(session('w', 'Work'));
        await sessionStore.put(session('a', 'Atlas'));
        await sessionStore.put(session('b', 'Billing'));
        await sessionStore.put(session('p', 'Personal'));
        store.stored = const [
          FolderDefinition(name: 'Journal', description: 'j'),
          ...workTree,
        ];
        final c = launch();
        final n = await loaded(c);

        expect(await n.remove('Work'), FolderChange.done);

        expect(tree(c), ['Journal', 'Atlas', 'Billing', 'Personal', 'Uncategorized']);
        expect(store.stored!.map((f) => f.parent).toSet(), {null});
        expect(sessionFolders(c), {'w': 'Uncategorized', 'a': 'Atlas', 'b': 'Billing', 'p': 'Personal'});
      });

      test('removing a child: its notes go to Uncategorized, its parent and siblings stay', () async {
        await sessionStore.put(session('w', 'Work'));
        await sessionStore.put(session('a', 'Atlas'));
        store.stored = workTree;
        final c = launch();
        final n = await loaded(c);
        expect(await n.remove('Atlas'), FolderChange.done);
        expect(tree(c), ['Work', 'Work>Billing', 'Personal', 'Uncategorized']);
        expect(sessionFolders(c), {'w': 'Work', 'a': 'Uncategorized'});
      });

      test('a new description or default style keeps the parent', () async {
        store.stored = workTree;
        final c = launch();
        final n = await loaded(c);
        expect(await n.updateDescription('Atlas', 'the rewrite.'), FolderChange.done);
        expect(await n.updateDefaultStyle('Atlas', 'journal'), FolderChange.done);
        final atlas = c.read(foldersProvider).firstWhere((f) => f.name == 'Atlas');
        expect((atlas.parent, atlas.description, atlas.defaultStyleId), ('Work', 'the rewrite.', 'journal'));
      });
    });
  });

  test('a stored list without Uncategorized, or with it in the middle, loads with it last', () async {
    store.stored = const [
      FolderDefinition(name: 'Uncategorized', description: 'edited elsewhere.'),
      FolderDefinition(name: 'Garden', description: 'plants.'),
    ];
    final c = launch();
    await loaded(c);
    expect(names(c.read(foldersProvider)), ['Garden', 'Uncategorized']);
    expect(c.read(foldersProvider).last.description, defaultFolders.last.description);

    store.stored = const [FolderDefinition(name: 'Garden', description: 'plants.')];
    final d = launch();
    await loaded(d);
    expect(names(d.read(foldersProvider)), ['Garden', 'Uncategorized']);
  });

  // User decision 2026-12-07 (Journal): "let's switch and make journal entry as default for journal
  // folder". A Journal folder stored on Organised switches once, at the update, to Journal entry; the
  // user can change it back in Settings. A folder list that was never stored already has it.
  group('the one-time switch of the Journal folder to Journal entry (user decision 2026-12-07, Journal)', () {
    late FakeJournalFlag flag;
    late _RecordingLogger logger;

    setUp(() {
      flag = FakeJournalFlag();
      logger = _RecordingLogger();
    });

    ProviderContainer launchWithFlag() {
      final c = ProviderContainer(overrides: [
        folderStoreProvider.overrideWithValue(store),
        journalDefaultFlagStoreProvider.overrideWithValue(flag),
        appLoggerProvider.overrideWithValue(logger),
        notesRepositoryProvider.overrideWithValue(NotesRepository()),
        synthesisSessionStoreProvider.overrideWithValue(sessionStore),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    Map<String, String> styles(ProviderContainer c) => {for (final f in c.read(foldersProvider)) f.name: f.defaultStyleId};

    test('a stored Journal folder still on Organised becomes Journal entry, the list is saved and the flag set', () async {
      store.stored = const [
        FolderDefinition(name: 'Work', description: 'w.'),
        FolderDefinition(name: 'Journal', description: 'my own words for the diary.'),
        FolderDefinition(name: 'Uncategorized', description: 'u'),
      ];
      final c = launchWithFlag();
      await loaded(c);

      expect(styles(c), {'Work': 'organised', 'Journal': 'journal', 'Uncategorized': 'organised'});
      expect(c.read(foldersProvider).firstWhere((f) => f.name == 'Journal').description, 'my own words for the diary.');
      expect(store.saves, 1);
      expect({for (final f in store.stored!) f.name: f.defaultStyleId},
          {'Work': 'organised', 'Journal': 'journal', 'Uncategorized': 'organised'});
      expect(flag.done, isTrue);
      expect(flag.marks, 1);
      expect(logger.infos, ['[Synthesis] Switched the Journal folder to its default style.']);
    });

    test('a Journal folder stored without a style (before default styles) is on Organised and switches too', () async {
      SharedPreferences.setMockInitialValues({
        'synthesis.folders': '[{"name":"Work","description":"w"},{"name":"Journal","description":"j"}]',
      });
      final prefs = SharedPreferencesFolderStore();
      store = MemoryFolderStore(await prefs.load());
      final c = launchWithFlag();
      await loaded(c);

      expect(styles(c)['Journal'], 'journal');
    });

    test('it happens once: a user who sets Journal back to Organised keeps it on the next launches', () async {
      store.stored = const [
        FolderDefinition(name: 'Journal', description: 'j.'),
        FolderDefinition(name: 'Uncategorized', description: 'u'),
      ];
      final first = launchWithFlag();
      final n = await loaded(first);
      expect(styles(first)['Journal'], 'journal');
      expect(await n.updateDefaultStyle('Journal', 'organised'), FolderChange.done);
      expect(store.stored!.first.defaultStyleId, 'organised');

      final second = launchWithFlag();
      await loaded(second);
      expect(styles(second)['Journal'], 'organised');
      expect(store.stored!.first.defaultStyleId, 'organised');
      expect(flag.marks, 1, reason: 'the flag is not marked again');
    });

    test('a Journal folder on another style is left as it is, and the flag is set', () async {
      for (final style in ['journal', 'actionable', 'professional', 'bullets', originalWordsStyleId]) {
        flag = FakeJournalFlag();
        store = MemoryFolderStore([
          FolderDefinition(name: 'Journal', description: 'j.', defaultStyleId: style),
          const FolderDefinition(name: 'Uncategorized', description: 'u'),
        ]);
        final c = launchWithFlag();
        await loaded(c);

        expect(styles(c)['Journal'], style, reason: style);
        expect(store.saves, 0, reason: '$style: nothing to save');
        expect(flag.done, isTrue, reason: style);
      }
    });

    test('other folders are untouched, including one that only resembles Journal in its name', () async {
      store.stored = const [
        FolderDefinition(name: 'Work', description: 'w.'),
        FolderDefinition(name: 'journal', description: 'lower case.'),
        FolderDefinition(name: 'Journal notes', description: 'longer name.'),
        FolderDefinition(name: 'Diary', description: 'd.', defaultStyleId: 'concise'),
        FolderDefinition(name: 'Uncategorized', description: 'u'),
      ];
      final c = launchWithFlag();
      await loaded(c);

      expect(styles(c), {
        'Work': 'organised',
        'journal': 'organised',
        'Journal notes': 'organised',
        'Diary': 'concise',
        'Uncategorized': 'organised',
      });
      expect(store.saves, 0);
      expect(flag.done, isTrue);
    });

    group('with two folder levels', () {
      /// Every folder in list order as `Name` or `Parent>Name`, with its default style.
      List<String> tree(ProviderContainer c) => [
            for (final f in c.read(foldersProvider))
              '${f.parent == null ? f.name : '${f.parent}>${f.name}'}:${f.defaultStyleId}',
          ];

      test('a top-level Journal folder that holds folders is switched, and the tree is kept as stored and saved', () async {
        store.stored = const [
          FolderDefinition(name: 'Work', description: 'w.'),
          FolderDefinition(name: 'Atlas', description: 'a.', parent: 'Work'),
          FolderDefinition(name: 'Journal', description: 'my own words.'),
          FolderDefinition(name: 'Mood', description: 'how I feel.', parent: 'Journal', defaultStyleId: 'bullets'),
          FolderDefinition(name: 'Uncategorized', description: 'u'),
        ];
        final c = launchWithFlag();
        await loaded(c);

        expect(tree(c), [
          'Work:organised',
          'Work>Atlas:organised',
          'Journal:journal',
          'Journal>Mood:bullets',
          'Uncategorized:organised',
        ]);
        expect(store.saves, 1);
        expect([for (final f in store.stored!) '${f.parent}>${f.name}:${f.defaultStyleId}'], [
          'null>Work:organised',
          'Work>Atlas:organised',
          'null>Journal:journal',
          'Journal>Mood:bullets',
          'null>Uncategorized:organised',
        ]);
        expect(flag.done, isTrue);
      });

      test('a folder named Journal inside another folder is not the default Journal folder and is not switched', () async {
        store.stored = const [
          FolderDefinition(name: 'Work', description: 'w.'),
          FolderDefinition(name: 'Journal', description: 'the work log.', parent: 'Work'),
          FolderDefinition(name: 'Personal', description: 'p.'),
          FolderDefinition(name: 'Uncategorized', description: 'u'),
        ];
        final c = launchWithFlag();
        await loaded(c);

        expect(tree(c), ['Work:organised', 'Work>Journal:organised', 'Personal:organised', 'Uncategorized:organised']);
        expect(store.saves, 0, reason: 'nothing was switched, so nothing is saved');
        expect(flag.done, isTrue, reason: 'the switch is over for this install either way');
        expect(logger.infos, isEmpty);
      });

      test('an unarranged stored list is arranged and the top-level Journal folder still switches', () async {
        store.stored = const [
          FolderDefinition(name: 'Mood', description: 'how I feel.', parent: 'Journal'),
          FolderDefinition(name: 'Atlas', description: 'a.', parent: 'Work'),
          FolderDefinition(name: 'Journal', description: 'my own words.'),
          FolderDefinition(name: 'Work', description: 'w.'),
          FolderDefinition(name: 'Uncategorized', description: 'u'),
        ];
        final c = launchWithFlag();
        await loaded(c);

        expect(tree(c), [
          'Journal:journal',
          'Journal>Mood:organised',
          'Work:organised',
          'Work>Atlas:organised',
          'Uncategorized:organised',
        ]);
        expect(flag.done, isTrue);
      });

      test('a Journal folder inside another stays as it is on every launch', () async {
        store.stored = const [
          FolderDefinition(name: 'Work', description: 'w.'),
          FolderDefinition(name: 'Journal', description: 'the work log.', parent: 'Work'),
          FolderDefinition(name: 'Uncategorized', description: 'u'),
        ];
        final first = launchWithFlag();
        await loaded(first);
        final second = launchWithFlag();
        await loaded(second);

        expect(tree(second), ['Work:organised', 'Work>Journal:organised', 'Uncategorized:organised']);
        expect(store.saves, 0);
      });
    });

    test('nothing stored: the defaults apply, nothing is saved and the flag is set', () async {
      final c = launchWithFlag();
      await loaded(c);

      expect(styles(c), {'Work': 'organised', 'Personal': 'organised', 'Journal': 'journal', 'Uncategorized': 'organised'});
      expect(store.saves, 0);
      expect(store.stored, isNull);
      expect(flag.done, isTrue);
      expect(flag.marks, 1);
    });

    test('with the flag already set a stored Organised Journal folder stays Organised', () async {
      flag = FakeJournalFlag(done: true);
      store.stored = const [
        FolderDefinition(name: 'Journal', description: 'j.'),
        FolderDefinition(name: 'Uncategorized', description: 'u'),
      ];
      final c = launchWithFlag();
      await loaded(c);

      expect(styles(c)['Journal'], 'organised');
      expect(store.saves, 0);
      expect(flag.marks, 0);
    });

    test('a flag that cannot be read does not lose the folders; the switch is tried again next launch', () async {
      flag.readError = StateError('no preferences');
      store.stored = const [
        FolderDefinition(name: 'Journal', description: 'j.'),
        FolderDefinition(name: 'Garden', description: 'g.'),
        FolderDefinition(name: 'Uncategorized', description: 'u'),
      ];
      final c = launchWithFlag();
      await loaded(c);

      expect(names(c.read(foldersProvider)), ['Journal', 'Garden', 'Uncategorized']);
      expect(styles(c)['Journal'], 'organised');
      expect(store.saves, 0);
      expect(flag.done, isFalse);
      expect(logger.warnings.single, contains('Could not switch the Journal folder'));
    });

    test('the shared-preferences flag round-trips under synthesis.journalDefaultSwitched', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = SharedPreferencesJournalDefaultFlagStore();
      expect(await prefs.isJournalSwitched(), isFalse);
      await prefs.markJournalSwitched();
      expect(await prefs.isJournalSwitched(), isTrue);
      expect((await SharedPreferences.getInstance()).getBool('synthesis.journalDefaultSwitched'), isTrue);
    });

    test('without a database there is nothing from before the switch: the in-memory flag starts set', () async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(await c.read(journalDefaultFlagStoreProvider).isJournalSwitched(), isTrue);
      expect(await InMemoryJournalDefaultFlagStore().isJournalSwitched(), isFalse);
    });
  });

  // FR11.41, user decision 2026-12-09 (`fold-start`): the introduction asks one optional line about what
  // the person does, and it goes into the Work description (measured in the lab: 78 to 83 % against 70 %).
  group('describeWork puts the person\'s line into the Work description', () {
    const line = 'I run a small catering business';

    String workDescription(ProviderContainer c) =>
        c.read(foldersProvider).firstWhere((f) => f.name == 'Work').description;

    test('replaces the starter text with the composed description and saves it, to be restored on the next launch',
        () async {
      final first = launch();
      final n = await loaded(first);
      expect(await n.describeWork(line), FolderChange.done);

      expect(workDescription(first), workDescriptionWith(line));
      expect(store.saves, 1);
      expect(store.stored!.firstWhere((f) => f.name == 'Work').description, workDescriptionWith(line));
      expect(names(first.read(foldersProvider)), ['Work', 'Personal', 'Journal', 'Uncategorized']);
      expect(first.read(foldersProvider).firstWhere((f) => f.name == 'Personal').description,
          defaultFolders.firstWhere((f) => f.name == 'Personal').description);

      final second = launch();
      await loaded(second);
      expect(workDescription(second), workDescriptionWith(line));
    });

    test('cleans the line first', () async {
      final c = launch();
      final n = await loaded(c);
      expect(await n.describeWork('  I run   a bakery!  '), FolderChange.done);
      expect(workDescription(c), workDescriptionWith('I run a bakery'));
    });

    test('a line of 80 characters is saved: the composed description is within the limit', () async {
      final c = launch();
      final n = await loaded(c);
      expect(await n.describeWork('w' * 200), FolderChange.done);
      expect(workDescription(c), workDescriptionWith('w' * maxWorkLineLength));
    });

    test('a line that is empty or only spaces and marks does nothing', () async {
      final c = launch();
      final n = await loaded(c);
      for (final empty in ['', '   ', '\n\t', ' ... ?! ']) {
        expect(await n.describeWork(empty), FolderChange.done, reason: 'nothing to do is not a failure');
      }
      expect(workDescription(c), defaultFolders.first.description);
      expect(store.saves, 0);
      expect(store.stored, isNull);
    });

    test('leaves a description the user wrote', () async {
      store.stored = const [
        FolderDefinition(name: 'Work', description: 'the day job and clients.'),
        FolderDefinition(name: 'Uncategorized', description: 'u'),
      ];
      final c = launch();
      final n = await loaded(c);
      await n.describeWork(line);

      expect(workDescription(c), 'the day job and clients.');
      expect(store.saves, 0);
    });

    test('leaves a description that is the line already composed once', () async {
      final c = launch();
      final n = await loaded(c);
      await n.describeWork(line);
      await n.describeWork('I teach piano');

      expect(workDescription(c), workDescriptionWith(line));
      expect(store.saves, 1);
    });

    test('there is no Work folder: nothing changes', () async {
      store.stored = const [
        FolderDefinition(name: 'Office', description: 'the job.'),
        FolderDefinition(name: 'Uncategorized', description: 'u'),
      ];
      final c = launch();
      final n = await loaded(c);
      expect(await n.describeWork(line), FolderChange.notFound);

      expect(names(c.read(foldersProvider)), ['Office', 'Uncategorized']);
      expect(c.read(foldersProvider).first.description, 'the job.');
      expect(store.saves, 0);
    });

    test('a folder named Work inside another folder is the user\'s own and is left alone', () async {
      final starter = defaultFolders.first.description;
      store.stored = [
        const FolderDefinition(name: 'Office', description: 'the job.'),
        FolderDefinition(name: 'Work', description: starter, parent: 'Office'),
        const FolderDefinition(name: 'Uncategorized', description: 'u'),
      ];
      final c = launch();
      final n = await loaded(c);
      expect(await n.describeWork(line), FolderChange.notFound);

      final work = c.read(foldersProvider).firstWhere((f) => f.name == 'Work');
      expect(work.parent, 'Office');
      expect(work.description, starter);
      expect(store.saves, 0);
    });

    test('a call before the stored folders have loaded waits for them, and keeps what the user wrote', () async {
      store.stored = const [
        FolderDefinition(name: 'Work', description: 'the day job and clients.'),
        FolderDefinition(name: 'Uncategorized', description: 'u'),
      ];
      final c = launch();
      // Not awaited: the state is still the default folders, whose Work description is the starter text.
      final pending = c.read(foldersProvider.notifier).describeWork(line);
      expect(workDescription(c), defaultFolders.first.description);
      expect(await pending, FolderChange.done);

      expect(workDescription(c), 'the day job and clients.');
      expect(store.stored!.first.description, 'the day job and clients.');
      expect(store.saves, 0);
    });

    test('a call before the stored folders have loaded still describes the stored starter Work', () async {
      store.stored = [
        defaultFolders[0],
        defaultFolders[2],
        defaultFolders[3],
      ];
      final c = launch();
      expect(await c.read(foldersProvider.notifier).describeWork(line), FolderChange.done);

      expect(names(c.read(foldersProvider)), ['Work', 'Journal', 'Uncategorized']);
      expect(workDescription(c), workDescriptionWith(line));
      expect(store.stored!.first.description, workDescriptionWith(line));
    });
  });
}
