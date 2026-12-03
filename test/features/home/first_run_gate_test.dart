import 'package:eudaemonia/features/home/presentation/first_run_gate.dart';
import 'package:eudaemonia/features/home/presentation/main_navigation_shell.dart';
import 'package:eudaemonia/features/introduction/application/introduction_settings.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_view.dart';
import 'package:eudaemonia/features/models/application/model_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../models/model_test_doubles.dart';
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

  Future<_MemoryIntroductionStore> pumpGate(WidgetTester tester, {bool seen = false}) async {
    final store = _MemoryIntroductionStore(seen: seen);
    await shell.pump(
      tester,
      home: const FirstRunGate(),
      overrides: [
        introductionSettingsStoreProvider.overrideWithValue(store),
        modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore()),
      ],
    );
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('a fresh install shows the introduction and does not build the shell', (tester) async {
    await pumpGate(tester);

    expect(find.byType(IntroductionView), findsOneWidget);
    expect(find.byType(MainNavigationShell), findsNothing);
    expect(calls, isNot(contains('startForegroundService')));
  });

  testWidgets('finishing stores seen and shows the shell', (tester) async {
    final store = await pumpGate(tester);

    await tester.tap(find.byKey(const Key('introduction_skip')));
    await tester.pumpAndSettle();

    expect(store.stored.seen, isTrue);
    expect(find.byType(IntroductionView), findsNothing);
    expect(find.byType(MainNavigationShell), findsOneWidget);
  });

  testWidgets('an install that has seen it goes straight to the shell', (tester) async {
    await pumpGate(tester, seen: true);

    expect(find.byType(IntroductionView), findsNothing);
    expect(find.byType(MainNavigationShell), findsOneWidget);
  });
}
