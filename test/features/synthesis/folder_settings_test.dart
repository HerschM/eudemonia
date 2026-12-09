import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/data/journal_default_flag_store.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_session_store.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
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

    test('a description may be at most 200 characters', () async {
      final c = launch();
      final n = await loaded(c);
      expect(await n.add('Long', 'd' * 201), FolderChange.descriptionTooLong);
      expect(await n.add('Long', 'd' * 200), FolderChange.done);
    });

    test('at most 12 folders in total', () async {
      final c = launch();
      final n = await loaded(c);
      for (var i = 0; i < 8; i++) {
        expect(await n.add('Extra $i', ''), FolderChange.done);
      }
      expect(c.read(foldersProvider).length, 12);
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
      expect(await n.updateDescription('Journal', 'd' * 201), FolderChange.descriptionTooLong);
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
}
