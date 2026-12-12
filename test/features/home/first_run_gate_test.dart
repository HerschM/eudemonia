import 'package:eudaemonia/features/home/presentation/first_run_gate.dart';
import 'package:eudaemonia/features/home/presentation/main_navigation_shell.dart';
import 'package:eudaemonia/features/introduction/application/introduction_settings.dart';
import 'package:eudaemonia/features/introduction/domain/introduction_content.dart';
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

  /// Walks the first-run introduction to its last step with Next.
  Future<void> goToLastStep(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('introduction_begin')));
    await tester.pumpAndSettle();
    for (var i = 1; i < IntroductionContent.steps.length; i++) {
      await tester.tap(find.byKey(const Key('introduction_next')));
      await tester.pumpAndSettle();
    }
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

  // Round 8, decision 9: the question about what the person does is no longer asked in the
  // introduction (a later task asks it in a hint). The four tests that typed the line there are
  // removed; what `describeWork` does with a line stays covered by folder_settings_test.dart.
  testWidgets('the first-run introduction has no text field on any step, the last included (Round 8, decision 9)',
      (tester) async {
    await pumpGate(tester);
    expect(find.byType(TextField), findsNothing, reason: 'splash');
    await tester.tap(find.byKey(const Key('introduction_begin')));
    await tester.pumpAndSettle();
    for (var i = 0; i < IntroductionContent.steps.length; i++) {
      expect(find.byType(TextField), findsNothing, reason: 'step ${i + 1}');
      expect(find.byType(EditableText), findsNothing, reason: 'step ${i + 1}');
      expect(find.textContaining('What do you do'), findsNothing, reason: 'step ${i + 1}');
      if (i < IntroductionContent.steps.length - 1) {
        await tester.tap(find.byKey(const Key('introduction_next')));
        await tester.pumpAndSettle();
      }
    }
    expect(find.byKey(const Key('introduction_finish')), findsOneWidget, reason: 'this is the last step');
  });

  testWidgets('finishing or skipping the introduction leaves the folders as they are and saves nothing',
      (tester) async {
    await pumpGate(tester);
    await goToLastStep(tester);
    await tester.tap(find.byKey(const Key('introduction_finish')));
    await tester.pumpAndSettle();

    expect(find.byType(MainNavigationShell), findsOneWidget);
    expect(workDescription(), defaultFolders.first.description);
    expect(folderStore.saves, 0);
  });

  testWidgets('an install that has seen it goes straight to the shell', (tester) async {
    await pumpGate(tester, seen: true);

    expect(find.byType(IntroductionView), findsNothing);
    expect(find.byType(MainNavigationShell), findsOneWidget);
  });
}
