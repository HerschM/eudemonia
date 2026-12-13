import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/formatting/thought_timestamp.dart';
import 'package:eudaemonia/features/home/presentation/edit_commit_frame.dart';
import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/settings/background_permission_service.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/data/session_numbering_flag_store.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_session_record.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_session_store.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/session_numbering.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/presentation/notes_view_prefs.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_screen.dart';

import '../settings/fake_permission_gateway.dart';
import '../settings/settings_test_harness.dart';
import 'notes_view_test_support.dart';

// TASK-163 (the user, 2026-12-14): a note's label reads #N-NN wherever the user sees it, and what is
// stored stays #S-NN: old builds, backups and phone-to-phone copies read the same identifier.

class _DoneFlag implements SessionNumberingFlagStore {
  @override
  Future<bool> isDailyNumbering() async => true;

  @override
  Future<void> markDailyNumbering() async {}
}

class _Runner implements SynthesisRunner {
  @override
  Future<SynthesisRunResult> run({required bool manual}) async => SynthesisRunResult.busy;

  @override
  bool get isRunning => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

class _Folders implements FolderStore {
  @override
  Future<List<FolderDefinition>?> load() async => const [FolderDefinition(name: 'Work', description: 'the job.')];

  @override
  Future<void> save(List<FolderDefinition> folders) async {}
}

SynthesisOriginNote _origin(int id, DateTime at) =>
    SynthesisOriginNote(id: id, formattedSequence: '#0$id', cleanedText: 'Thought $id', timestamp: at);

SynthesisCluster _note(String id, String number, DateTime start, {List<SynthesisOriginNote>? thoughts}) => SynthesisCluster(
      clusterId: id,
      sequenceNumber: number,
      folder: 'Work',
      synthesizedContent: '**Note $id**\n\n- Body of $id.',
      sessionStart: start,
      sessionEnd: start,
      sessionDuration: Duration.zero,
      originNotes: thoughts ?? [_origin(id.hashCode.abs() % 1000 * 10 + 1, start), _origin(id.hashCode.abs() % 1000 * 10 + 2, start)],
    );

DateTime _at(int daysAgo, int hour) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day - daysAgo, hour);
}

void main() {
  group('The label the user reads', () {
    test('noteLabel turns a stored #S-NN into #N-NN', () {
      expect(noteLabel('#S-07'), '#N-07');
      expect(noteLabel('#S-123'), '#N-123');
      expect(noteLabel('#S-01 · 23/11'), '#N-01 · 23/11');
    });

    test('noteLabel is idempotent and leaves anything else unchanged', () {
      expect(noteLabel('#N-07'), '#N-07');
      expect(noteLabel(noteLabel('#S-07')), '#N-07');
      expect(noteLabel('S-07'), 'S-07');
      expect(noteLabel('not a label'), 'not a label');
      expect(noteLabel(''), '');
    });

    test('sessionLabelNumber reads the number of both forms and 0 of the rest', () {
      expect(sessionLabelNumber('#S-07'), 7);
      expect(sessionLabelNumber('#N-07'), 7);
      expect(sessionLabelNumber('#S-123'), 123);
      expect(sessionLabelNumber('nonsense'), 0);
      expect(sessionLabelNumber(''), 0);
    });

    test('formatSessionLabel is still the stored form', () {
      expect(formatSessionLabel(7), '#S-07');
      expect(formatSessionLabel(12), '#S-12');
    });

    test('a cluster keeps #S-NN as its sequenceNumber and reads #N-NN as its label', () {
      final note = _note('a', '#S-07', DateTime(2026, 11, 23, 9));

      expect(note.sequenceNumber, '#S-07');
      expect(note.label, '#N-07');
      expect(note.copyWith(folder: 'Ideas').sequenceNumber, '#S-07');
    });

    test('a thought refers to its note by the reading label, with the day when it is another day', () {
      final note = _note('a', '#S-02', DateTime(2026, 11, 23, 23, 50));

      expect(sessionReferenceLabel(note, relativeTo: DateTime(2026, 11, 23, 23, 55)), '#N-02');
      expect(sessionReferenceLabel(note, relativeTo: DateTime(2026, 11, 24, 0, 10)), '#N-02 · ${formatDayMonth(DateTime(2026, 11, 23))}');
    });
  });

  group('What is stored stays #S-NN', () {
    test('a record made from a cluster and read back holds #S-07 byte for byte', () {
      final record = SynthesisSessionRecord.fromCluster(_note('a', '#S-07', DateTime(2026, 11, 23, 9)));

      expect(record.sequenceNumber, '#S-07');
      expect(record.toCluster().sequenceNumber, '#S-07');
      expect(record.toCluster().label, '#N-07');
    });

    test('the store keeps the stored label of every note it is given', () async {
      final store = SynthesisSessionStore();
      await store.put(_note('a', '#S-07', DateTime(2026, 11, 23, 9)));

      expect((await store.loadAll()).single.sequenceNumber, '#S-07');
    });

    group('through the repository', () {
      late SynthesisSessionStore store;

      setUp(() => store = SynthesisSessionStore());

      Future<(ProviderContainer, SynthesisRepository)> launch() async {
        final container = ProviderContainer(overrides: [
          notesRepositoryProvider.overrideWithValue(NotesRepository()),
          synthesisSessionStoreProvider.overrideWithValue(store),
          sessionNumberingFlagStoreProvider.overrideWithValue(_DoneFlag()),
        ]);
        addTearDown(container.dispose);
        final repo = container.read(synthesisRepositoryProvider.notifier);
        await repo.hydrated;
        return (container, repo);
      }

      test('a new note gets #S-NN from the one allocation path and stores it', () async {
        final (container, repo) = await launch();

        final first = repo.createSession(folder: 'Work', note: 'One', origins: [_origin(1, DateTime(2026, 11, 25, 9))]);
        final second = repo.createSession(folder: 'Work', note: 'Two', origins: [_origin(2, DateTime(2026, 11, 25, 10))]);
        await repo.pendingWrites;

        expect([first, second].map((s) => s.sequenceNumber), ['#S-01', '#S-02']);
        expect([first, second].map((s) => s.label), ['#N-01', '#N-02']);
        expect(container.read(synthesisRepositoryProvider).map((s) => s.sequenceNumber), ['#S-02', '#S-01']);
        expect((await store.loadAll()).map((s) => s.sequenceNumber), ['#S-02', '#S-01']);
      });

      test('a note split off by ejection stores #S-NN too', () async {
        final (_, repo) = await launch();
        final source = repo.createSession(
          folder: 'Work',
          note: 'One',
          origins: [_origin(1, DateTime(2026, 11, 25, 9)), _origin(2, DateTime(2026, 11, 25, 9, 5))],
        );

        repo.ejectRawNoteToIndependent(source.clusterId, 2);
        await repo.pendingWrites;

        expect((await store.loadAll()).map((s) => s.sequenceNumber), ['#S-02', '#S-01']);
      });

      test('stored #S-NN notes of two days load, sort and number the next note as before', () async {
        await store.put(_note('a', '#S-01', DateTime(2026, 11, 25, 9)));
        await store.put(_note('b', '#S-02', DateTime(2026, 11, 25, 12)));
        await store.put(_note('c', '#S-01', DateTime(2026, 11, 26, 9)));

        final (container, repo) = await launch();

        expect(container.read(synthesisRepositoryProvider).map((s) => s.clusterId), ['c', 'b', 'a']);
        expect(container.read(synthesisRepositoryProvider).map((s) => s.sequenceNumber), ['#S-01', '#S-02', '#S-01']);
        expect(nextSessionNumber(container.read(synthesisRepositoryProvider), DateTime(2026, 11, 25, 20)), 3);
        expect(nextSessionNumber(container.read(synthesisRepositoryProvider), DateTime(2026, 11, 26, 20)), 2);

        final next = repo.createSession(folder: 'Work', note: 'Three', origins: [_origin(3, DateTime(2026, 11, 25, 20))]);
        await repo.pendingWrites;

        expect(next.sequenceNumber, '#S-03');
        expect((await store.loadAll()).map((s) => s.sequenceNumber), ['#S-01', '#S-03', '#S-02', '#S-01']);
        expect((await store.loadAll()).where((s) => s.sequenceNumber.startsWith('#N-')), isEmpty);
      });

      test('a list that holds #N-NN, as a hand-made copy might, still sorts and numbers by its number', () async {
        await store.put(_note('a', '#N-01', DateTime(2026, 11, 25, 9)));
        await store.put(_note('b', '#N-02', DateTime(2026, 11, 25, 12)));

        final (container, _) = await launch();

        expect(container.read(synthesisRepositoryProvider).map((s) => s.clusterId), ['b', 'a']);
        expect(nextSessionNumber(container.read(synthesisRepositoryProvider), DateTime(2026, 11, 25, 20)), 3);
      });
    });
  });

  group('On the Synthesis screen the label of a note reads #N-NN', () {
    late ProviderContainer container;

    setUp(mockHardwareChannel);

    Future<void> pumpScreen(WidgetTester tester, List<SynthesisCluster> clusters) async {
      tester.view.physicalSize = const Size(360, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            notesRepositoryProvider.overrideWithValue(NotesRepository()),
            notesViewPrefsStoreProvider.overrideWithValue(InMemoryNotesViewPrefsStore(openEditPrefs)),
            folderStoreProvider.overrideWithValue(_Folders()),
            runtimePermissionGatewayProvider.overrideWithValue(FakePermissionGateway()),
            synthesisRepositoryProvider.overrideWith(() => SynthesisRepository(clusters)),
            activeSynthesisProfileProvider.overrideWithValue(ModelCatalogue.qwen3_4b.profile!),
            synthesisRunnerProvider.overrideWithValue(_Runner()),
          ],
          child: const MaterialApp(home: Scaffold(body: EditCommitFrame(child: SynthesisScreen()))),
        ),
      );
      container = ProviderScope.containerOf(tester.element(find.byType(SynthesisScreen)));
      await container.read(foldersProvider.notifier).loaded;
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();
    }

    Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    }

    final notes = [
      _note('a', '#S-01', _at(0, 9)),
      _note('b', '#S-02', _at(0, 11)),
      _note('y', '#S-01', _at(1, 9)),
    ];

    testWidgets('the rows and the open notes', (tester) async {
      await pumpScreen(tester, notes);

      expect(find.text('#N-01'), findsNWidgets(2));
      expect(find.text('#N-02'), findsOneWidget);
      expect(find.textContaining('#S-'), findsNothing);
      expect(container.read(synthesisRepositoryProvider).map((s) => s.sequenceNumber).toSet(), {'#S-01', '#S-02'},
          reason: 'only what is shown changes, not what the repository holds');
      await unmount(tester);
    });

    testWidgets('the merge sheet: its title, its sentence, its targets and the message after a merge', (tester) async {
      await pumpScreen(tester, notes);

      await tapAndSettle(tester, find.byKey(const Key('merge_button_a')));
      expect(find.text('Merge note #N-01'), findsOneWidget);
      expect(find.textContaining('Move every thought of #N-01 into another note.'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('merge_target_b')), matching: find.text('#N-02')), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const Key('merge_target_y')), matching: find.text('#N-01 · ${formatDayMonth(_at(1, 9))}')),
        findsOneWidget,
        reason: 'another day: the day is named',
      );
      expect(find.textContaining('#S-'), findsNothing);

      await tester.tap(find.byKey(const Key('merge_target_b')));
      await tester.pumpAndSettle();
      expect(find.text('Merged [#N-01] into #N-02'), findsOneWidget);
      expect(find.textContaining('#S-'), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await unmount(tester);
    });

    testWidgets('the Move Out sheet: the list of notes to move a thought to', (tester) async {
      await pumpScreen(tester, notes);

      await tapAndSettle(tester, find.byKey(const Key('expand_raw_notes_a')));
      final thought = notes.first.originNotes.first;
      await tapAndSettle(tester, find.byKey(Key('move_out_note_${thought.id}')));
      expect(find.textContaining('#S-'), findsNothing);

      await tester.tap(find.byKey(const Key('ejection_move_to_another_clubbed_note_button')));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byKey(const Key('target_cluster_b')), matching: find.text('#N-02')), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const Key('target_cluster_y')), matching: find.text('#N-01 · ${formatDayMonth(_at(1, 9))}')),
        findsOneWidget,
      );
      expect(find.textContaining('#S-'), findsNothing);

      await tester.tap(find.byKey(const Key('target_cluster_b')));
      await tester.pumpAndSettle();
      expect(find.text('Moved [${thought.formattedSequence}] to #N-02'), findsOneWidget);
      expect(find.textContaining('#S-'), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await unmount(tester);
    });

    testWidgets('the question before a note is deleted', (tester) async {
      await pumpScreen(tester, notes);

      await tapAndSettle(tester, find.byKey(const Key('delete_cluster_a')));
      expect(find.text('Delete note #N-01 "Note a"?'), findsOneWidget);
      expect(find.textContaining('#S-'), findsNothing);

      await tapAndSettle(tester, find.byKey(const Key('confirm_delete_cancel')));
      await unmount(tester);
    });

    testWidgets('the style sheet and the message after a style is chosen', (tester) async {
      await pumpScreen(tester, notes);

      await tapAndSettle(tester, find.byKey(const Key('style_button_a')));
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('#N-01')), findsOneWidget);
      expect(find.textContaining('#S-'), findsNothing);

      await tester.tap(find.text('Journal entry'));
      await tester.pumpAndSettle();
      expect(find.text('Applying style "Journal entry" to #N-01...'), findsOneWidget);
      expect(find.textContaining('#S-'), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await unmount(tester);
    });
  });
}
