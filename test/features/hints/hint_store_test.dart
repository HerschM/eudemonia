import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eudaemonia/features/hints/application/hint_store.dart';
import 'package:eudaemonia/features/hints/domain/dismissed_hints.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';

class _MemoryStore implements DismissedHintsStore {
  /// Null: nothing was ever stored, as on an install from before the hints or a fresh one.
  Set<Hint>? stored;
  int saves = 0;

  _MemoryStore([Set<Hint> this.stored = const {}]);

  _MemoryStore.neverStored() : stored = null;

  @override
  Future<Set<Hint>?> load() async => stored == null ? null : {...stored!};

  @override
  Future<void> save(Set<Hint> hints) async {
    saves++;
    stored = {...hints};
  }
}

class _BrokenStore implements DismissedHintsStore {
  @override
  Future<Set<Hint>?> load() async => throw StateError('storage unreadable');

  @override
  Future<void> save(Set<Hint> hints) async => throw StateError('storage unwritable');
}

class _UnwritableStore implements DismissedHintsStore {
  final bool neverStored;

  _UnwritableStore({this.neverStored = false});

  @override
  Future<Set<Hint>?> load() async => neverStored ? null : {};

  @override
  Future<void> save(Set<Hint> hints) async => throw StateError('storage unwritable');
}

/// Answers only when told to, so a test can dismiss a hint while the stored ones are still being read.
class _SlowStore implements DismissedHintsStore {
  final completer = Completer<Set<Hint>?>();

  @override
  Future<Set<Hint>?> load() => completer.future;

  @override
  Future<void> save(Set<Hint> hints) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// What the phone holds when the store is first read: nothing, unless a test says so.
  ProviderContainer build(
    DismissedHintsStore store, {
    InstallContents holds = const InstallContents(hasThoughts: false, hasNotes: false),
    Future<InstallContents> Function()? reader,
  }) {
    final container = ProviderContainer(overrides: [
      dismissedHintsStoreProvider.overrideWithValue(store),
      installContentsReaderProvider.overrideWithValue(reader ?? () async => holds),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  DismissedHints read(ProviderContainer c) => c.read(dismissedHintsProvider);
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  group('the SharedPreferences store', () {
    test('keeps the dismissed hints as one list of ids under one key', () async {
      SharedPreferences.setMockInitialValues({});
      await SharedPreferencesDismissedHintsStore().save({Hint.workLine, Hint.firstThought});
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('hints.dismissed'), ['firstThought', 'workLine']);
    });

    test('nothing stored at all reads as null, an empty list as nothing dismissed', () async {
      SharedPreferences.setMockInitialValues({});
      final store = SharedPreferencesDismissedHintsStore();
      expect(await store.load(), isNull);
      await store.save({});
      expect(await store.load(), isEmpty);
      expect(await store.load(), isNotNull);
    });

    test('round trip', () async {
      SharedPreferences.setMockInitialValues({});
      final store = SharedPreferencesDismissedHintsStore();
      expect(await store.load(), isNull);
      await store.save({Hint.firstNote, Hint.editOptions, Hint.unreadDot});
      expect(await store.load(), {Hint.firstNote, Hint.editOptions, Hint.unreadDot});
    });

    test('an id this version does not know is ignored, the others are kept', () async {
      SharedPreferences.setMockInitialValues({
        'hints.dismissed': ['firstNote', 'aHintOfALaterVersion', 'workLine'],
      });
      expect(await SharedPreferencesDismissedHintsStore().load(), {Hint.firstNote, Hint.workLine});
    });

    test('content that is not a list of text reads as nothing dismissed', () async {
      for (final unreadable in <Object>['firstNote', 3, true, 1.5]) {
        SharedPreferences.setMockInitialValues({'hints.dismissed': unreadable});
        expect(await SharedPreferencesDismissedHintsStore().load(), isEmpty, reason: '$unreadable');
      }
    });
  });

  group('the dismissed hints', () {
    test('start unread: nothing is dismissed and nothing is loaded until the store answers', () async {
      final c = build(_MemoryStore({Hint.firstNote}));
      expect(read(c).loaded, isFalse);
      expect(read(c).dismissed, isEmpty);
      await settle();
      expect(read(c).loaded, isTrue);
      expect(read(c).dismissed, {Hint.firstNote});
    });

    test('dismissing a hint keeps it and saves it', () async {
      final store = _MemoryStore();
      final c = build(store);
      read(c);
      await settle();
      c.read(dismissedHintsProvider.notifier).dismiss(Hint.firstThought);
      await settle();
      expect(read(c).contains(Hint.firstThought), isTrue);
      expect(read(c).contains(Hint.firstNote), isFalse);
      expect(store.stored, {Hint.firstThought});
      expect(store.saves, 1);
    });

    test('dismissing the same hint again saves nothing more', () async {
      final store = _MemoryStore({Hint.mergeNotes});
      final c = build(store);
      read(c);
      await settle();
      c.read(dismissedHintsProvider.notifier).dismiss(Hint.mergeNotes);
      await settle();
      expect(store.saves, 0);
    });

    test('a store that cannot be read counts every hint as dismissed, so nothing nags on every start', () async {
      final c = build(_BrokenStore());
      c.read(dismissedHintsProvider);
      await settle();
      expect(read(c).loaded, isTrue);
      expect(read(c).dismissed, Hint.values.toSet());
    });

    test('a store that cannot be written does not lose the dismissal for this visit', () async {
      final c = build(_UnwritableStore());
      read(c);
      await settle();
      c.read(dismissedHintsProvider.notifier).dismiss(Hint.firstNote);
      await settle();
      expect(read(c).contains(Hint.firstNote), isTrue);
    });

    test('a hint dismissed before the stored ones arrive stays dismissed with them', () async {
      final store = _SlowStore();
      final c = build(store);
      c.read(dismissedHintsProvider);
      c.read(dismissedHintsProvider.notifier).dismiss(Hint.firstThought);
      store.completer.complete({Hint.workLine});
      await settle();
      expect(read(c).loaded, isTrue);
      expect(read(c).dismissed, {Hint.firstThought, Hint.workLine});
    });

    test('with the real store on empty preferences, a fresh user has dismissed nothing', () async {
      SharedPreferences.setMockInitialValues({});
      final c = ProviderContainer();
      addTearDown(c.dispose);
      c.read(dismissedHintsProvider);
      await settle();
      await settle();
      expect(read(c).loaded, isTrue);
      expect(read(c).dismissed, isEmpty);
    });

  // TASK-132, refinement 1: an install from before the hints holds thoughts and notes the first time the
  // store is read and has no stored key at all.
  group('the first time the store is read', () {
    test('a fresh install holds nothing: nothing is dismissed, and the empty list is stored', () async {
      final store = _MemoryStore.neverStored();
      final c = build(store);
      read(c);
      await settle();
      expect(read(c).loaded, isTrue);
      expect(read(c).dismissed, isEmpty);
      expect(store.stored, isEmpty, reason: 'stored, so a second start is not taken for the first');
      expect(store.saves, 1);
    });

    test('an install from before the hints that holds thoughts only has met the first thought', () async {
      final store = _MemoryStore.neverStored();
      final c = build(store, holds: const InstallContents(hasThoughts: true, hasNotes: false));
      read(c);
      await settle();
      expect(read(c).dismissed, {Hint.firstThought});
      expect(store.stored, {Hint.firstThought});
    });

    test('one that holds notes has met the first thought, automatic synthesis, the first note and the dot',
        () async {
      final store = _MemoryStore.neverStored();
      final c = build(store, holds: const InstallContents(hasThoughts: true, hasNotes: true));
      read(c);
      await settle();
      expect(read(c).dismissed, {Hint.firstThought, Hint.automaticSynthesis, Hint.firstNote, Hint.unreadDot});
      expect(store.stored, read(c).dismissed);
      expect(read(c).contains(Hint.editHasMore), isFalse, reason: 'what an existing user may not have found');
      expect(read(c).contains(Hint.workLine), isFalse);
    });

    test('nothing is loaded until what the phone holds has been read', () async {
      final completer = Completer<InstallContents>();
      final c = build(_MemoryStore.neverStored(), reader: () => completer.future);
      read(c);
      await settle();
      expect(read(c).loaded, isFalse);
      completer.complete(const InstallContents(hasThoughts: true, hasNotes: true));
      await settle();
      expect(read(c).loaded, isTrue);
      expect(read(c).contains(Hint.firstNote), isTrue);
    });

    test('a second start does nothing again: what was stored stays, the phone is not asked', () async {
      final store = _MemoryStore.neverStored();
      var asked = 0;
      Future<InstallContents> reader() async {
        asked++;
        return const InstallContents(hasThoughts: true, hasNotes: true);
      }

      final first = build(store, reader: reader);
      read(first);
      await settle();
      expect(asked, 1);
      first.dispose();

      final second = build(store, reader: reader);
      read(second);
      await settle();
      expect(asked, 1);
      expect(read(second).dismissed, {Hint.firstThought, Hint.automaticSynthesis, Hint.firstNote, Hint.unreadDot});
      expect(store.saves, 1);
    });

    test('a user who began after the update and holds data now is not taken for an old install', () async {
      final store = _MemoryStore.neverStored();
      final first = build(store);
      read(first);
      await settle();
      first.dispose();

      final later = build(store, holds: const InstallContents(hasThoughts: true, hasNotes: true));
      read(later);
      await settle();
      expect(read(later).dismissed, isEmpty);
    });

    test('a stored list, even an empty one, is never touched by it', () async {
      var asked = 0;
      final c = build(_MemoryStore({}), reader: () async {
        asked++;
        return const InstallContents(hasThoughts: true, hasNotes: true);
      });
      read(c);
      await settle();
      expect(asked, 0);
      expect(read(c).dismissed, isEmpty);
    });

    test('when what the phone holds cannot be read nothing is dismissed and nothing is stored, so it is tried again',
        () async {
      final store = _MemoryStore.neverStored();
      final c = build(store, reader: () async => throw StateError('database not open'));
      read(c);
      await settle();
      expect(read(c).loaded, isTrue);
      expect(read(c).dismissed, isEmpty);
      expect(store.stored, isNull);
      expect(store.saves, 0);
    });

    test('a store that cannot be written does not lose what an old install has met for this visit', () async {
      final c = build(_UnwritableStore(neverStored: true), holds: const InstallContents(hasThoughts: true, hasNotes: false));
      read(c);
      await settle();
      expect(read(c).dismissed, {Hint.firstThought});
    });
  });

  group('what the phone holds, as the app reads it', () {
    SynthesisCluster note() => SynthesisCluster(
          clusterId: 'a',
          sequenceNumber: '#S-01',
          folder: 'Work',
          synthesizedContent: '# A note',
          sessionStart: DateTime(2026, 11, 20, 9),
          sessionEnd: DateTime(2026, 11, 20, 9, 5),
          sessionDuration: const Duration(minutes: 5),
          originNotes: const [],
        );

    Future<InstallContents> read({required bool thought, required bool aNote}) async {
      final repo = NotesRepository();
      if (thought) await repo.saveNote(Note(correctedText: 'A thought.'));
      final c = ProviderContainer(overrides: [
        notesRepositoryProvider.overrideWithValue(repo),
        synthesisRepositoryProvider.overrideWith(() => SynthesisRepository(aNote ? [note()] : const [])),
      ]);
      addTearDown(c.dispose);
      return c.read(installContentsReaderProvider)();
    }

    test('nothing, a thought, a note, both', () async {
      var holds = await read(thought: false, aNote: false);
      expect((holds.hasThoughts, holds.hasNotes), (false, false));
      holds = await read(thought: true, aNote: false);
      expect((holds.hasThoughts, holds.hasNotes), (true, false));
      holds = await read(thought: false, aNote: true);
      expect((holds.hasThoughts, holds.hasNotes), (false, true));
      holds = await read(thought: true, aNote: true);
      expect((holds.hasThoughts, holds.hasNotes), (true, true));
    });
  });
  });
}
