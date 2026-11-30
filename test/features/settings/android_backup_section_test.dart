import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/settings/android_backup_settings.dart';
import 'package:eudaemonia/features/settings/background_permission_service.dart';
import 'package:eudaemonia/features/settings/presentation/android_backup_section.dart';
import 'package:eudaemonia/features/settings/settings_screen.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';

import 'fake_permission_gateway.dart';
import 'settings_test_harness.dart';

class _InMemoryBackupStore implements AndroidBackupStore {
  bool? stored;
  _InMemoryBackupStore([this.stored]);

  @override
  Future<bool?> load() async => stored;

  @override
  Future<void> save(bool enabled) async => stored = enabled;
}

const _offText = 'Off. Your notes are not included in this phone\'s Google backup. '
    'Copying this phone directly to a new phone still brings them along.';
const _onText = 'On. Your notes and settings are included in this phone\'s Google backup, if backup is switched '
    'on in Android and the phone has a screen lock, so the backup is encrypted. Recordings and model files are '
    'not included; recordings only move when you copy this phone directly to a new phone.';

void main() {
  setUp(mockHardwareChannel);

  Future<ProviderContainer> pumpSettings(WidgetTester tester, _InMemoryBackupStore store) async {
    tester.view.physicalSize = const Size(360, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          runtimePermissionGatewayProvider.overrideWithValue(FakePermissionGateway()),
          folderStoreProvider.overrideWithValue(InMemoryFolderStore()),
          notesRepositoryProvider.overrideWithValue(NotesRepository()),
          synthesisRepositoryProvider.overrideWith(() => SynthesisRepository(const [])),
          androidBackupStoreProvider.overrideWithValue(store),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(SettingsScreen)));
  }

  SwitchListTile backupSwitch(WidgetTester tester) =>
      tester.widget<SwitchListTile>(find.byKey(const Key('android_backup_switch')));

  testWidgets('the backup section sits after Permissions, before the licences link, off by default with the off text',
      (tester) async {
    await pumpSettings(tester, _InMemoryBackupStore());

    double top(Finder finder) => tester.getTopLeft(finder).dy;
    expect(find.text('BACKUP'), findsOneWidget);
    expect(find.text('Google backup'), findsOneWidget);
    expect(top(find.text('PERMISSIONS')), lessThan(top(find.text('BACKUP'))));
    expect(top(find.byKey(const Key('android_backup_switch'))), lessThan(top(find.byKey(const Key('settings_licences_link')))));
    expect(backupSwitch(tester).value, isFalse);
    expect(find.text(_offText), findsOneWidget);
    expect(find.text(_onText), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('toggling stores the choice and shows the matching text', (tester) async {
    final store = _InMemoryBackupStore();
    final container = await pumpSettings(tester, store);

    await tester.tap(find.byKey(const Key('android_backup_switch')));
    await tester.pumpAndSettle();
    expect(backupSwitch(tester).value, isTrue);
    expect(container.read(androidBackupEnabledProvider), isTrue);
    expect(store.stored, isTrue);
    expect(find.text(_onText), findsOneWidget);
    expect(find.text(_offText), findsNothing);

    await tester.tap(find.byKey(const Key('android_backup_switch')));
    await tester.pumpAndSettle();
    expect(backupSwitch(tester).value, isFalse);
    expect(store.stored, isFalse);
    expect(find.text(_offText), findsOneWidget);
  });

  testWidgets('a stored choice is shown when Settings opens', (tester) async {
    await pumpSettings(tester, _InMemoryBackupStore(true));
    expect(backupSwitch(tester).value, isTrue);
    expect(find.text(_onText), findsOneWidget);
  });

  for (final enabled in [false, true]) {
    final state = enabled ? 'on' : 'off';

    testWidgets('the $state text does not overflow in Settings at 360 dp', (tester) async {
      await pumpSettings(tester, _InMemoryBackupStore(enabled));
      expect(find.text(enabled ? _onText : _offText), findsOneWidget);
      expect(tester.getSize(find.byKey(const Key('android_backup_switch'))).width, lessThanOrEqualTo(360));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the $state text does not overflow at 360 dp with large text', (tester) async {
      tester.view.physicalSize = const Size(360, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [androidBackupStoreProvider.overrideWithValue(_InMemoryBackupStore(enabled))],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: const Scaffold(body: SingleChildScrollView(child: AndroidBackupSection())),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(enabled ? _onText : _offText), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
