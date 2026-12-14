import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/home/presentation/edit_commit_frame.dart';
import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:eudaemonia/features/models/application/model_settings.dart';
import 'package:eudaemonia/features/models/data/model_files_channel.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/settings/background_permission_service.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/presentation/notes_view_prefs.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_screen.dart';

import '../models/model_test_doubles.dart';
import '../settings/fake_permission_gateway.dart';
import '../settings/settings_test_harness.dart';
import 'notes_view_test_support.dart';

class _Runner implements SynthesisRunner {
  int runs = 0;

  @override
  Future<SynthesisRunResult> run({required bool manual}) async {
    runs++;
    return SynthesisRunResult.busy;
  }

  @override
  Future<void> stopRewrite(String clusterId) async {}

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

SynthesisCluster _note(String id, {String style = defaultNoteStyleId}) => SynthesisCluster(
      clusterId: id,
      sequenceNumber: '#S-01',
      folder: 'Work',
      synthesizedContent: '**Flat visit**\n\n- I liked the flat.',
      sessionStart: DateTime(2026, 12, 12, 9),
      sessionEnd: DateTime(2026, 12, 12, 9),
      sessionDuration: Duration.zero,
      originNotes: [
        SynthesisOriginNote(id: 1, formattedSequence: '#01', cleanedText: 'I liked the flat.', timestamp: DateTime(2026, 12, 12, 9)),
      ],
      appliedStyleId: style,
    );

// Round 8, decision 5 (the user's review of 2026-12-12): a style chosen while no writing model is chosen
// is refused where it is chosen, like Synthesize Now, instead of being flagged for a rewrite that no run
// can ever do ("kept the note in 'organised' style itself. There was no identifier showing that the
// requested action had failed").
void main() {
  late ProviderContainer container;
  late _Runner runner;

  setUp(mockHardwareChannel);

  Future<void> pumpScreen(WidgetTester tester, SynthesisCluster note, {required bool withModel}) async {
    tester.view.physicalSize = const Size(360, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    runner = _Runner();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notesRepositoryProvider.overrideWithValue(NotesRepository()),
          notesViewPrefsStoreProvider.overrideWithValue(InMemoryNotesViewPrefsStore(openEditPrefs)),
          folderStoreProvider.overrideWithValue(_Folders()),
          runtimePermissionGatewayProvider.overrideWithValue(FakePermissionGateway()),
          synthesisRepositoryProvider.overrideWith(() => SynthesisRepository([note])),
          // No model chosen is the real thing: nothing selected in the model settings.
          modelFilesChannelProvider.overrideWithValue(FakeModelFilesChannel()),
          modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore(stored: const ModelSettings(setupShown: true))),
          if (withModel) activeSynthesisProfileProvider.overrideWithValue(ModelCatalogue.qwen3_4b.profile!),
          synthesisRunnerProvider.overrideWithValue(runner),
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

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  SynthesisCluster stored() => container.read(synthesisRepositoryProvider).single;

  Future<void> openStyleSheet(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('style_button_a')));
    await tester.pumpAndSettle();
    // TASK-165 (the user, 2026-12-14): the last older words are gone.
    expect(find.text('Change style'), findsOneWidget);
  }

  testWidgets('a style chosen with no writing model says so, with Choose, and applies nothing', (tester) async {
    await pumpScreen(tester, _note('a'), withModel: false);

    await openStyleSheet(tester);
    await tester.tap(find.text('Journal entry'));
    await tester.pumpAndSettle();

    expect(find.text('Choose a writing model first'), findsOneWidget);
    expect(find.text('Choose'), findsOneWidget);
    expect(stored().appliedStyleId, defaultNoteStyleId, reason: 'the style is not applied');
    expect(stored().isReprocessing, isFalse, reason: 'no rewrite is flagged');
    expect(runner.runs, 0);
    expect(find.textContaining('Applying style'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await unmount(tester);
  });

  testWidgets('Choose in that message opens the model setup', (tester) async {
    await pumpScreen(tester, _note('a'), withModel: false);
    await openStyleSheet(tester);
    await tester.tap(find.text('Journal entry'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Choose'));
    await tester.pumpAndSettle();

    expect(find.text('On-device models'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('Write again with no writing model says so and flags nothing', (tester) async {
    await pumpScreen(tester, _note('a', style: 'journal'), withModel: false);

    await openStyleSheet(tester);
    await tester.tap(find.byKey(const Key('style_write_again')));
    await tester.pumpAndSettle();

    expect(find.text('Choose a writing model first'), findsOneWidget);
    expect(stored().isReprocessing, isFalse);
    expect(runner.runs, 0);
    // TASK-163 (the user, 2026-12-14): a note's label reads #N-NN and the older words are gone.
    expect(find.textContaining('Writing #N-01 again'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await unmount(tester);
  });

  testWidgets('Original words needs no model: it is applied at once', (tester) async {
    await pumpScreen(tester, _note('a'), withModel: false);

    await openStyleSheet(tester);
    await tester.scrollUntilVisible(find.byKey(const Key('style_original_words')), 50,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(find.byKey(const Key('style_original_words')));
    await tester.pumpAndSettle();

    expect(find.text('Choose a writing model first'), findsNothing);
    expect(stored().appliedStyleId, originalWordsStyleId);
    expect(stored().synthesizedContent, '**Flat visit**\n\nI liked the flat.');
    await tester.pump(const Duration(seconds: 5));
    await unmount(tester);
  });

  testWidgets('with a writing model a style is applied as before', (tester) async {
    await pumpScreen(tester, _note('a'), withModel: true);

    await openStyleSheet(tester);
    await tester.tap(find.text('Journal entry'));
    await tester.pumpAndSettle();

    expect(find.text('Choose a writing model first'), findsNothing);
    expect(stored().appliedStyleId, 'journal');
    expect(stored().isReprocessing, isTrue);
    expect(runner.runs, 1);
    await tester.pump(const Duration(seconds: 5));
    await unmount(tester);
  });
}
