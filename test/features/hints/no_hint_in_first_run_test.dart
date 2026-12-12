import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/hints/application/hint_store.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/hints/presentation/connected_hint_bubble.dart';
import 'package:eudaemonia/features/home/presentation/first_run_gate.dart';
import 'package:eudaemonia/features/home/presentation/main_navigation_shell.dart';
import 'package:eudaemonia/features/introduction/application/introduction_settings.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_view.dart';
import 'package:eudaemonia/features/models/application/model_settings.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import '../home/shell_test_harness.dart';
import '../models/model_test_doubles.dart';
import '../settings/settings_test_harness.dart' show InMemoryFolderStore;
import 'hint_test_support.dart';

class _Introduction implements IntroductionSettingsStore {
  IntroductionSettings stored;

  _Introduction({required bool seen}) : stored = IntroductionSettings(seen: seen);

  @override
  Future<IntroductionSettings> load() async => stored.copyWith(loaded: true);

  @override
  Future<void> save(IntroductionSettings settings) async => stored = settings;
}

/// Nothing of the one-time hints (Round 8, decision 10) is shown during the introduction: the shell, and
/// so Capture and Synthesis that carry the hints, is not built under it; it is the app that shows them.
void main() {
  setUp(() {
    mockShellChannels();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('org.hashilabs.eudaemonia/hardware_buttons'),
      (call) async => call.method == 'isForegroundServiceRunning',
    );
  });
  tearDown(unmockShellChannels);

  Future<void> pumpGate(WidgetTester tester, {required bool seen}) async {
    await ShellHarness().pump(
      tester,
      home: const FirstRunGate(),
      notes: [Note(correctedText: 'A thought that waits.')],
      overrides: [
        introductionSettingsStoreProvider.overrideWithValue(_Introduction(seen: seen)),
        modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore()),
        folderStoreProvider.overrideWithValue(InMemoryFolderStore()),
        dismissedHintsStoreProvider.overrideWithValue(MemoryDismissedHintsStore()),
      ],
    );
    await tester.pumpAndSettle();
  }

  int hintsShown() => [
        for (final hint in Hint.values)
          if (find.byKey(ConnectedHintBubble.keyOf(hint)).evaluate().isNotEmpty) hint,
      ].length;

  testWidgets('a fresh install shows the introduction and no hint, though a thought waits', (tester) async {
    await pumpGate(tester, seen: false);
    expect(find.byType(IntroductionView), findsOneWidget);
    expect(find.byType(MainNavigationShell), findsNothing);
    expect(hintsShown(), 0);
  });

  testWidgets('the app, once the introduction was seen, shows the hint due', (tester) async {
    await pumpGate(tester, seen: true);
    expect(find.byType(MainNavigationShell), findsOneWidget);
    expect(find.byKey(ConnectedHintBubble.keyOf(Hint.firstThought)), findsOneWidget);
    expect(hintsShown(), 1);
  });
}
