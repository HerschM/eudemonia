import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:eudaemonia/features/capture/native_capture_channel.dart';
import 'package:eudaemonia/features/settings/background_permission_service.dart';
import 'package:eudaemonia/features/settings/settings_screen.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';

import '../capture/capture_test_doubles.dart';
import 'fake_permission_gateway.dart';
import 'settings_test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('org.hashilabs.eudaemonia/hardware_buttons');

  group('Settings capture-readiness rows', () {
    late List<MethodCall> methodCalls;
    late FakePermissionGateway permissions;
    late FakeNativeCaptureChannel capture;
    bool mockForegroundRunning = false;

    setUp(() {
      methodCalls = [];
      mockForegroundRunning = false;
      permissions = FakePermissionGateway(
        microphone: PermissionStatus.denied,
        notification: PermissionStatus.denied,
      );
      capture = FakeNativeCaptureChannel();

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
        methodCalls.add(call);
        switch (call.method) {
          case 'isForegroundServiceRunning':
            return mockForegroundRunning;
          default:
            return null;
        }
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    Future<void> pumpSettings(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            runtimePermissionGatewayProvider.overrideWithValue(permissions),
            nativeCaptureChannelProvider.overrideWithValue(capture),
            folderStoreProvider.overrideWithValue(InMemoryFolderStore()),
          ],
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    /// Permissions start collapsed; open them.
    Future<void> openPermissions(WidgetTester tester) => expandSection(tester, 'settings_permissions_header');

    Finder badgeIn(String rowKey) => find.descendant(
          of: find.byKey(Key(rowKey)),
          matching: find.byType(Chip),
        );

    testWidgets('shows Microphone and Notifications rows with Disabled badges, and no accessibility, volume or battery wording',
        (tester) async {
      await pumpSettings(tester);
      await openPermissions(tester);

      expect(find.text('Microphone'), findsOneWidget);
      expect(find.text('Notifications (lock-screen Record button)'), findsOneWidget);
      expect(find.text('PERMISSIONS'), findsOneWidget);
      expect(find.text('CAPTURE PERMISSIONS'), findsNothing);
      expect(find.textContaining('Battery'), findsNothing);
      expect(find.descendant(of: badgeIn('settings_microphone_row'), matching: find.text('Disabled')),
          findsOneWidget);
      expect(find.descendant(of: badgeIn('settings_notifications_row'), matching: find.text('Disabled')),
          findsOneWidget);
      expect(find.textContaining('Accessibility'), findsNothing);
      expect(find.textContaining('volume', findRichText: true), findsNothing);
      expect(find.textContaining('Grant Both'), findsNothing);
      expect(find.text('Active'), findsNothing);
      expect(find.text('Granted'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows Enabled badges once everything is granted', (tester) async {
      permissions = FakePermissionGateway();
      mockForegroundRunning = true;

      await pumpSettings(tester);
      await openPermissions(tester);

      expect(find.text('Enabled'), findsNWidgets(2));
      expect(find.text('Disabled'), findsNothing);
    });

    testWidgets('tapping the Microphone and Notifications rows requests the permissions', (tester) async {
      await pumpSettings(tester);
      await openPermissions(tester);

      await tester.ensureVisible(find.byKey(const Key('settings_microphone_row')));
      await tester.tap(find.byKey(const Key('settings_microphone_row')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('settings_notifications_row')));
      await tester.tap(find.byKey(const Key('settings_notifications_row')));
      await tester.pumpAndSettle();

      expect(permissions.requested, [Permission.microphone, Permission.notification]);
      expect(find.text('Enabled'), findsWidgets);
    });

    Future<void> showRow(WidgetTester tester, String key) async {
      final row = find.byKey(Key(key));
      await tester.scrollUntilVisible(row, 100, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
    }

    // user report 2026-12-04: the widget row opens a chooser of the three widgets instead of
    // pinning one at once, so the variations are visible in the app.
    testWidgets('the widget row offers the three widgets in a chooser and pins nothing yet', (tester) async {
      await pumpSettings(tester);
      await showRow(tester, 'settings_add_widget_row');

      expect(find.text('Add a widget to the home screen'), findsOneWidget);
      expect(find.text('Record, Write, or both together.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('settings_add_widget_row')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('add_widget_sheet')), findsOneWidget);
      expect(find.text('Choose a widget'), findsOneWidget);
      expect(find.byKey(const Key('add_widget_record')), findsOneWidget);
      expect(find.text('The microphone alone. One cell.'), findsOneWidget);
      expect(find.byKey(const Key('add_widget_write')), findsOneWidget);
      expect(find.text('The pen alone. One cell.'), findsOneWidget);
      expect(find.byKey(const Key('add_widget_both')), findsOneWidget);
      expect(find.text('Record & write'), findsOneWidget);
      expect(find.text('Both side by side. Two cells.'), findsOneWidget);
      expect(find.text('Any of them can be widened on the home screen.'), findsOneWidget);
      expect(capture.pinCalls, 0);
    });

    for (final (key, kind) in [
      ('add_widget_record', CaptureWidgetKind.record),
      ('add_widget_write', CaptureWidgetKind.write),
      ('add_widget_both', CaptureWidgetKind.both),
    ]) {
      testWidgets('choosing $key closes the sheet, asks the launcher to pin it and stays quiet on success',
          (tester) async {
        await pumpSettings(tester);
        await showRow(tester, 'settings_add_widget_row');
        await tester.tap(find.byKey(const Key('settings_add_widget_row')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();

        expect(capture.pinnedKinds, [kind]);
        expect(find.byKey(const Key('add_widget_sheet')), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
      });
    }

    testWidgets('when the launcher cannot pin, a SnackBar explains how to add the widget by hand',
        (tester) async {
      capture.pinSucceeds = false;
      await pumpSettings(tester);
      await showRow(tester, 'settings_add_widget_row');
      await tester.tap(find.byKey(const Key('settings_add_widget_row')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add_widget_both')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Long-press your home screen, choose Widgets, then Eudae.'), findsOneWidget);
    });

    testWidgets('closing the chooser without a choice pins nothing', (tester) async {
      await pumpSettings(tester);
      await showRow(tester, 'settings_add_widget_row');
      await tester.tap(find.byKey(const Key('settings_add_widget_row')));
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(195, 20));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('add_widget_sheet')), findsNothing);
      expect(capture.pinCalls, 0);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('the Write tile row sits under the Record tile row', (tester) async {
      await pumpSettings(tester);
      await showRow(tester, 'settings_add_write_tile_row');

      expect(find.text('Add Record tile to Quick Settings'), findsOneWidget);
      expect(find.text('Add Write tile to Quick Settings'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(const Key('settings_add_write_tile_row'))).dy,
        greaterThan(tester.getTopLeft(find.byKey(const Key('settings_add_tile_row'))).dy),
      );
    });

    // user report 2026-12-04: a tile request is never silent. Each row says what Android answered.
    for (final (rowKey, tile, name) in [
      ('settings_add_tile_row', CaptureTile.record, 'Record'),
      ('settings_add_write_tile_row', CaptureTile.write, 'Write'),
    ]) {
      for (final (result, text) in [
        (TileAddResult.added, 'The $name tile is now in Quick Settings.'),
        (TileAddResult.alreadyAdded, 'The $name tile is already in Quick Settings.'),
        (
          TileAddResult.notAdded,
          'Not added. You can also open Quick Settings, tap the pencil and drag "$name" into your tiles.'
        ),
        (TileAddResult.unavailable, 'Open Quick Settings, tap the pencil, then drag "$name" into your tiles.'),
      ]) {
        testWidgets('$rowKey answered ${result.name} says so', (tester) async {
          capture.tileAnswers[tile] = result;
          await pumpSettings(tester);
          await showRow(tester, rowKey);

          await tester.tap(find.byKey(Key(rowKey)));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));

          expect(capture.tileRequests, [tile]);
          expect(find.text(text), findsOneWidget);
        });
      }
    }
  });
}
