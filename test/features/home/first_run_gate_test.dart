import 'package:eudaemonia/features/home/presentation/first_run_gate.dart';
import 'package:eudaemonia/features/home/presentation/main_navigation_shell.dart';
import 'package:eudaemonia/features/introduction/application/introduction_settings.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_view.dart';
import 'package:eudaemonia/features/models/application/model_settings.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../models/model_test_doubles.dart';
import '../settings/settings_test_harness.dart' show InMemoryFolderStore;
import 'shell_test_harness.dart';

class _MemoryIntroductionStore implements IntroductionSettingsStore {
  IntroductionSettings stored;

  _MemoryIntroductionStore({bool seen = false}) : stored = IntroductionSettings(seen: seen);

  @override
  Future<IntroductionSettings> load() async => stored.copyWith(loaded: true);

  @override
  Future<void> save(IntroductionSettings settings) async => stored = settings;
}

/// The first screen picks the introduction on a fresh install. The shell must not be built under
/// it: building it starts the capture service, whose Android permission dialogs must come later.
void main() {
  const channel = MethodChannel('org.hashilabs.eudaemonia/hardware_buttons');
  final shell = ShellHarness();
  late List<String> calls;

  setUp(() {
    mockShellChannels();
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return call.method == 'isForegroundServiceRunning';
    });
  });

  tearDown(unmockShellChannels);

  late InMemoryFolderStore folderStore;

  setUp(() => folderStore = InMemoryFolderStore());

  Future<_MemoryIntroductionStore> pumpGate(WidgetTester tester, {bool seen = false}) async {
    final store = _MemoryIntroductionStore(seen: seen);
    await shell.pump(
      tester,
      home: const FirstRunGate(),
      overrides: [
        introductionSettingsStoreProvider.overrideWithValue(store),
        modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore()),
        folderStoreProvider.overrideWithValue(folderStore),
      ],
    );
    await tester.pumpAndSettle();
    return store;
  }

  /// Walks the introduction to its Synthesis step, where the line about the work is asked.
  Future<void> goToSynthesisStep(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('introduction_begin')));
    await tester.pumpAndSettle();
    for (var i = 1; i < 4; i++) {
      await tester.tap(find.byKey(const Key('introduction_next')));
      await tester.pumpAndSettle();
    }
  }

  Future<void> typeWorkLine(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.byKey(const Key('introduction_work_field')));
    await tester.enterText(find.byKey(const Key('introduction_work_field')), text);
    await tester.pump();
  }

  String workDescription() => shell.container.read(foldersProvider).firstWhere((f) => f.name == 'Work').description;

  testWidgets('a fresh install shows the introduction and does not build the shell', (tester) async {
    await pumpGate(tester);

    expect(find.byType(IntroductionView), findsOneWidget);
    expect(find.byType(MainNavigationShell), findsNothing);
    expect(calls, isNot(contains('ensureCaptureService')));
  });

  testWidgets('finishing stores seen and shows the shell', (tester) async {
    final store = await pumpGate(tester);

    await tester.tap(find.byKey(const Key('introduction_skip')));
    await tester.pumpAndSettle();

    expect(store.stored.seen, isTrue);
    expect(find.byType(IntroductionView), findsNothing);
    expect(find.byType(MainNavigationShell), findsOneWidget);
  });

  // FR11.41, user decision 2026-12-09 (`fold-start`): the introduction asks one optional line about
  // what the person does, and it goes into the Work folder's description.
  testWidgets('a line about the work typed in the introduction leaves the Work folder described with it', (tester) async {
    final store = await pumpGate(tester);
    await goToSynthesisStep(tester);
    await typeWorkLine(tester, 'I run a small catering business.');
    await tester.tap(find.byKey(const Key('introduction_next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('introduction_finish')));
    await tester.pumpAndSettle();

    expect(store.stored.seen, isTrue);
    expect(find.byType(MainNavigationShell), findsOneWidget);
    expect(workDescription(), workDescriptionWith('I run a small catering business'));
    expect(folderStore.stored!.firstWhere((f) => f.name == 'Work').description,
        workDescriptionWith('I run a small catering business'));
    expect(folderStore.stored!.firstWhere((f) => f.name == 'Personal').description,
        defaultFolders.firstWhere((f) => f.name == 'Personal').description);
  });

  testWidgets('skipping after typing the line describes the Work folder too', (tester) async {
    await pumpGate(tester);
    await goToSynthesisStep(tester);
    await typeWorkLine(tester, 'I teach piano');
    await tester.tap(find.byKey(const Key('introduction_skip')));
    await tester.pumpAndSettle();

    expect(find.byType(MainNavigationShell), findsOneWidget);
    expect(workDescription(), workDescriptionWith('I teach piano'));
  });

  testWidgets('with nothing typed the folders are left as they are and nothing is saved', (tester) async {
    await pumpGate(tester);
    await goToSynthesisStep(tester);
    await typeWorkLine(tester, '   ');
    await tester.tap(find.byKey(const Key('introduction_skip')));
    await tester.pumpAndSettle();

    expect(find.byType(MainNavigationShell), findsOneWidget);
    expect(workDescription(), defaultFolders.first.description);
    expect(folderStore.saves, 0);
  });

  testWidgets('a Work description the user already wrote is kept', (tester) async {
    folderStore.stored = const [
      FolderDefinition(name: 'Work', description: 'the day job and clients.'),
      FolderDefinition(name: 'Uncategorized', description: 'u'),
    ];
    await pumpGate(tester);
    await goToSynthesisStep(tester);
    await typeWorkLine(tester, 'I run a small catering business');
    await tester.tap(find.byKey(const Key('introduction_skip')));
    await tester.pumpAndSettle();

    expect(workDescription(), 'the day job and clients.');
    expect(folderStore.saves, 0);
  });

  testWidgets('an install that has seen it goes straight to the shell', (tester) async {
    await pumpGate(tester, seen: true);

    expect(find.byType(IntroductionView), findsNothing);
    expect(find.byType(MainNavigationShell), findsOneWidget);
  });
}
