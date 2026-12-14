import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/home/presentation/edit_commit_frame.dart';
import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/settings/background_permission_service.dart';
import 'package:eudaemonia/features/settings/presentation/folder_style_sheet.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:eudaemonia/features/synthesis/presentation/notes_view_prefs.dart';
import 'package:eudaemonia/features/synthesis/presentation/style_rewriter_sheet.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_screen.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_texts.dart';
import 'package:eudaemonia/features/capture/presentation/thought_delete_wording.dart';

import '../settings/fake_permission_gateway.dart';
import '../settings/settings_test_harness.dart';
import 'notes_view_test_support.dart';

// Round 8, answer r8-01 of the user (2026-12-12): a thought the model cannot write becomes a note in its
// own words (`ownWordsStyleId`). On the screen such a note says so, once, in a small line under its
// text, and offers `Write again`; the style sheets never list it.

/// Counts the runs a style choice starts; they never finish.
class _Runner implements SynthesisRunner {
  int runs = 0;

  @override
  Future<void> stopRewrite(String clusterId) async {}

  @override
  Future<SynthesisRunResult> run({required bool manual}) async {
    runs++;
    return SynthesisRunResult.busy;
  }

  @override
  bool get isRunning => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

class _Folders implements FolderStore {
  final List<FolderDefinition> folders;
  _Folders(this.folders);

  @override
  Future<List<FolderDefinition>?> load() async => folders;

  @override
  Future<void> save(List<FolderDefinition> folders) async {}
}

/// Work has no default style of its own (organised), Journal's is the Journal entry, Diary's is Original words.
const _folders = [
  FolderDefinition(name: 'Work', description: 'the job.'),
  FolderDefinition(name: 'Journal', description: 'feelings.', defaultStyleId: 'journal'),
  FolderDefinition(name: 'Diary', description: 'days.', defaultStyleId: originalWordsStyleId),
];

DateTime _at(int hour) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, hour);
}

const _ownNote = '**Plumber visit**\n\nCall the plumber about the tap, he said Thursday.';

SynthesisCluster _note(
  String id,
  int hour, {
  String folder = 'Work',
  String content = _ownNote,
  String style = ownWordsStyleId,
  bool reprocessing = false,
}) =>
    SynthesisCluster(
      clusterId: id,
      sequenceNumber: '#S-0$hour',
      folder: folder,
      synthesizedContent: content,
      sessionStart: _at(hour),
      sessionEnd: _at(hour),
      sessionDuration: Duration.zero,
      originNotes: [
        SynthesisOriginNote(
          id: hour * 10,
          formattedSequence: '#01',
          cleanedText: 'Call the plumber about the tap, he said Thursday.',
          timestamp: _at(hour),
        ),
      ],
      appliedStyleId: style,
      isReprocessing: reprocessing,
    );

void main() {
  late ProviderContainer container;
  late _Runner runner;

  setUp(mockHardwareChannel);

  Future<void> pumpScreen(
    WidgetTester tester,
    List<SynthesisCluster> clusters, {
    NotesViewPrefs prefs = openReadPrefs,
    double width = 360,
    double height = 1400,
    double textScale = 1.0,
    SynthesisModelProfile? profile,
    bool noModel = false,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    runner = _Runner();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notesRepositoryProvider.overrideWithValue(NotesRepository()),
          notesViewPrefsStoreProvider.overrideWithValue(InMemoryNotesViewPrefsStore(prefs)),
          folderStoreProvider.overrideWithValue(_Folders(_folders)),
          runtimePermissionGatewayProvider.overrideWithValue(FakePermissionGateway()),
          synthesisRepositoryProvider.overrideWith(() => SynthesisRepository(clusters)),
          activeSynthesisProfileProvider.overrideWithValue(noModel ? null : profile ?? ModelCatalogue.qwen3_4b.profile!),
          synthesisRunnerProvider.overrideWithValue(runner),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const Scaffold(body: EditCommitFrame(child: SynthesisScreen())),
        ),
      ),
    );
    container = ProviderScope.containerOf(tester.element(find.byType(SynthesisScreen)));
    await container.read(foldersProvider.notifier).loaded;
    await tester.pump();
    await tester.pump(); // the stored view preferences arrive
    await tester.pumpAndSettle();
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  SynthesisCluster stored(String id) => container.read(synthesisRepositoryProvider).firstWhere((c) => c.clusterId == id);

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  const noticeText = 'In your own words. The model\'s version did not keep to what you said.';

  group('the marker of a note in its own words', () {
    for (final (mode, prefs) in [('Read', openReadPrefs), ('Edit', openEditPrefs)]) {
      testWidgets('$mode mode: one small line says so, with Write again beside it', (tester) async {
        await pumpScreen(tester, [_note('a', 9)], prefs: prefs);

        final notice = find.byKey(const Key('own_words_notice_a'));
        expect(notice, findsOneWidget);
        expect(tester.widget<Text>(notice).data, noticeText);
        expect(ownWordsNotice, noticeText);
        expect(find.byKey(const Key('own_words_write_again_a')), findsOneWidget);
        expect(find.descendant(of: find.byKey(const Key('own_words_write_again_a')), matching: find.text('Write again')),
            findsOneWidget);
        // Under the note's text and above the thoughts link.
        final text = tester.getTopLeft(find.byKey(const Key('note_text_tap_a'))).dy;
        expect(tester.getTopLeft(notice).dy, greaterThan(text));
        expect(tester.getTopLeft(notice).dy, lessThan(tester.getTopLeft(find.byKey(const Key('expand_raw_notes_a'))).dy));
        await unmount(tester);
      });
    }

    testWidgets('a note written in any other way has no marker', (tester) async {
      await pumpScreen(tester, [
        _note('a', 9, style: defaultNoteStyleId),
        _note('b', 10, style: originalWordsStyleId),
        _note('c', 11, style: manualStyleId),
        _note('d', 12, style: 'journal'),
      ]);

      for (final id in ['a', 'b', 'c', 'd']) {
        expect(find.byKey(Key('own_words_notice_$id')), findsNothing, reason: id);
        expect(find.byKey(Key('own_words_write_again_$id')), findsNothing, reason: id);
      }
      await unmount(tester);
    });

    testWidgets('Edit mode shows the style label In your own words on the Style control', (tester) async {
      await pumpScreen(tester, [_note('a', 9)], prefs: openEditPrefs);

      expect(find.descendant(of: find.byKey(const Key('style_button_a')), matching: find.text('In your own words')),
          findsOneWidget);
      await unmount(tester);
    });

    testWidgets('the note is as the model left it: the title on its row and the thought as said in the text', (tester) async {
      await pumpScreen(tester, [_note('a', 9)]);

      expect(find.descendant(of: find.byKey(const Key('note_row_a')), matching: find.text('Plumber visit')), findsOneWidget);
      expect(find.text('Call the plumber about the tap, he said Thursday.'), findsOneWidget);
      await unmount(tester);
    });

    for (final (width, height, scale) in [(360.0, 640.0, 1.0), (360.0, 640.0, 1.3)]) {
      for (final (mode, prefs) in [('Read', openReadPrefs), ('Edit', openEditPrefs)]) {
        testWidgets('$mode mode fits ${width.toInt()}x${height.toInt()} at text scale $scale: no overflow, Write again on screen',
            (tester) async {
          await pumpScreen(tester, [_note('a', 9)], prefs: prefs, width: width, height: height, textScale: scale);

          final write = find.byKey(const Key('own_words_write_again_a'));
          await tester.ensureVisible(write);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final notice = tester.getRect(find.byKey(const Key('own_words_notice_a')));
          expect(notice.left, greaterThanOrEqualTo(0));
          expect(notice.right, lessThanOrEqualTo(width));
          final button = tester.getRect(write);
          expect(button.left, greaterThanOrEqualTo(0));
          expect(button.right, lessThanOrEqualTo(width));
          expect(button.height, greaterThanOrEqualTo(40), reason: 'a tap target the thumb can hit');
          await unmount(tester);
        });
      }
    }
  });

  group('Write again from the marker', () {
    testWidgets('asks for the folder\'s default style through the style change: flagged, a run started, a message', (tester) async {
      await pumpScreen(tester, [_note('a', 9, folder: 'Journal')]);

      await tapAndSettle(tester, find.byKey(const Key('own_words_write_again_a')));

      expect(stored('a').appliedStyleId, 'journal');
      expect(stored('a').isReprocessing, isTrue);
      expect(stored('a').synthesizedContent, _ownNote, reason: 'the note is as it was until the model has written');
      expect(runner.runs, 1);
      // TASK-163 (the user, 2026-12-14): a note's label reads #N-NN and the older words are gone.
      expect(find.text('Writing #N-09 again as "Journal entry"...'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await unmount(tester);
    });

    testWidgets('in a folder without a style of its own it asks for Organised', (tester) async {
      await pumpScreen(tester, [_note('a', 9, folder: 'Work')]);

      await tapAndSettle(tester, find.byKey(const Key('own_words_write_again_a')));

      expect(stored('a').appliedStyleId, defaultNoteStyleId);
      expect(stored('a').isReprocessing, isTrue);
      expect(runner.runs, 1);
      expect(find.text('Writing #N-09 again as "Organised"...'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await unmount(tester);
    });

    testWidgets('works in Edit mode too', (tester) async {
      await pumpScreen(tester, [_note('a', 9, folder: 'Work')], prefs: openEditPrefs);

      await tapAndSettle(tester, find.byKey(const Key('own_words_write_again_a')));

      expect(stored('a').isReprocessing, isTrue);
      expect(runner.runs, 1);
      await tester.pump(const Duration(seconds: 5));
      await unmount(tester);
    });

    testWidgets('without a chosen writing model it asks to choose one and changes nothing', (tester) async {
      await pumpScreen(tester, [_note('a', 9, folder: 'Work')], noModel: true);

      await tapAndSettle(tester, find.byKey(const Key('own_words_write_again_a')));

      expect(find.text(chooseWritingModelFirst), findsOneWidget);
      expect(stored('a').appliedStyleId, ownWordsStyleId);
      expect(stored('a').isReprocessing, isFalse);
      expect(runner.runs, 0);
      await tester.pump(const Duration(seconds: 5));
      await unmount(tester);
    });

    testWidgets('in a folder whose default is Original words it needs no model: the note is made at once', (tester) async {
      await pumpScreen(tester, [_note('a', 9, folder: 'Diary')], noModel: true);

      await tapAndSettle(tester, find.byKey(const Key('own_words_write_again_a')));

      expect(stored('a').appliedStyleId, originalWordsStyleId);
      expect(stored('a').isReprocessing, isFalse);
      expect(runner.runs, 0);
      expect(find.byKey(const Key('own_words_notice_a')), findsNothing, reason: 'it is Original words now');
      await tester.pump(const Duration(seconds: 5));
      await unmount(tester);
    });
  });

  group('the style sheet of a note in its own words', () {
    Future<void> openStyleSheet(WidgetTester tester, String id) async {
      await tapAndSettle(tester, find.byKey(Key('style_button_$id')));
      // TASK-165 (the user, 2026-12-14): the last older words are gone.
      expect(find.text('Change style'), findsOneWidget);
    }

    testWidgets('lists the offered styles and Original words, never In your own words, and has no Write again row',
        (tester) async {
      await pumpScreen(tester, [_note('a', 9)], prefs: openEditPrefs);

      await openStyleSheet(tester, 'a');

      final sheet = find.byType(StyleRewriterModal);
      for (final s in offeredNoteStyles) {
        expect(find.descendant(of: sheet, matching: find.text(s.label)), findsOneWidget, reason: s.id);
      }
      expect(find.descendant(of: sheet, matching: find.text('Original words')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('In your own words')), findsNothing);
      expect(find.byKey(const Key('style_write_again')), findsNothing);
      expect(find.text('Active'), findsNothing, reason: 'no row of the sheet is the note\'s own style');
      await tester.pump(const Duration(seconds: 5));
      await unmount(tester);
    });

    testWidgets('choosing a style works as for any note: the note is flagged in it and a run starts', (tester) async {
      await pumpScreen(tester, [_note('a', 9)], prefs: openEditPrefs);

      await openStyleSheet(tester, 'a');
      await tester.tap(find.text('Journal entry'));
      await tester.pumpAndSettle();

      expect(stored('a').appliedStyleId, 'journal');
      expect(stored('a').isReprocessing, isTrue);
      expect(runner.runs, 1);
      await tester.pump(const Duration(seconds: 5));
      await unmount(tester);
    });

    testWidgets('choosing Original words makes the note Original words at once', (tester) async {
      await pumpScreen(tester, [_note('a', 9)], prefs: openEditPrefs);

      await openStyleSheet(tester, 'a');
      await tester.scrollUntilVisible(find.byKey(const Key('style_original_words')), 50, scrollable: find.byType(Scrollable).last);
      await tester.tap(find.byKey(const Key('style_original_words')));
      await tester.pumpAndSettle();

      expect(stored('a').appliedStyleId, originalWordsStyleId);
      expect(stored('a').synthesizedContent, _ownNote, reason: 'the same text: title, then the thought as said');
      expect(runner.runs, 0);
      expect(find.byKey(const Key('own_words_notice_a')), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await unmount(tester);
    });
  });

  group('a folder\'s style picker', () {
    testWidgets('never lists In your own words, whatever style the folder holds', (tester) async {
      for (final selected in [defaultNoteStyleId, 'journal', originalWordsStyleId, ownWordsStyleId]) {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: FolderStyleSheet(selectedId: selected))));
        await tester.pumpAndSettle();

        expect(find.text('In your own words'), findsNothing, reason: selected);
        expect(find.text('Original words'), findsOneWidget, reason: selected);
        for (final s in offeredNoteStyles) {
          expect(find.text(s.label), findsOneWidget, reason: '$selected / ${s.id}');
        }
      }
    });
  });

  group('deleting a thought of a note in its own words', () {
    test('is said as for Original words: the note loses the words of the thought, no rewrite', () {
      final session = SynthesisCluster(
        clusterId: 'c',
        sequenceNumber: '#S-02',
        folder: 'Work',
        synthesizedContent: _ownNote,
        sessionStart: DateTime(2026, 12, 12, 9),
        sessionEnd: DateTime(2026, 12, 12, 9),
        sessionDuration: Duration.zero,
        originNotes: [
          for (final id in [1, 2])
            SynthesisOriginNote(id: id, formattedSequence: '#0$id', cleanedText: 't$id', timestamp: DateTime(2026, 12, 12, 9)),
        ],
        appliedStyleId: ownWordsStyleId,
      );

      final said = describeThoughtDeleteConsequence(
          session: session, noteId: 1, thoughtCreatedAt: DateTime(2026, 12, 12, 9, 5));

      expect(said, endsWith('will lose the words of this thought.'));
      expect(said, isNot(contains('rewritten')));
    });
  });
}
