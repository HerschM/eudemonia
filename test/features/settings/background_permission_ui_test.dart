import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:eudaemonia/features/capture/native_capture_channel.dart';
import 'package:eudaemonia/features/settings/background_permission_service.dart';
import 'package:eudaemonia/features/settings/settings_screen.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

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
    Object? readiness;

    setUp(() {
      methodCalls = [];
      mockForegroundRunning = false;
      readiness = null;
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
          case 'captureReadiness':
            return readiness;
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

    // user decision 2026-12-04: "let's remove the write tile option altogether. the interface is not at
    // all user friendly ... the record option is fine as it records in place."
    testWidgets('one Record tile row asks directly; there is no Write tile anywhere', (tester) async {
      await pumpSettings(tester);
      await showRow(tester, 'settings_tiles_row');

      expect(find.byKey(const Key('settings_tiles_row')), findsOneWidget);
      expect(find.text('Add Record tile to Quick Settings'), findsOneWidget);
      expect(find.text('One swipe and one tap records a thought, also on the lock screen.'), findsOneWidget);
      expect(find.text('Add a Quick Settings tile'), findsNothing);
      expect(find.textContaining('Write tile'), findsNothing);
      expect(find.byKey(const Key('settings_add_write_tile_row')), findsNothing);
      expect(capture.tileRequests, 0);
    });

    // user report 2026-12-04: a tile request is never silent. The tap says what Android answered.
    for (final (result, text) in [
      (TileAddResult.added, 'The Record tile is now in Quick Settings.'),
      (TileAddResult.alreadyAdded, 'The Record tile is already in Quick Settings.'),
      (TileAddResult.notAdded, 'The Record tile was not added.'),
      (
        TileAddResult.blocked,
        'Android has stopped offering the Record tile because the request was declined a few times. '
            'To add it, swipe down twice from the top, tap the pencil and drag "Record" up.'
      ),
      (TileAddResult.unavailable, 'Open Quick Settings, tap the pencil, then drag "Record" into your tiles.'),
    ]) {
      testWidgets('tapping the tile row answered ${result.name} says so and opens no sheet', (tester) async {
        capture.tileAnswer = result;
        await pumpSettings(tester);
        await showRow(tester, 'settings_tiles_row');

        await tester.tap(find.byKey(const Key('settings_tiles_row')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(capture.tileRequests, 1);
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.text(text), findsOneWidget);
        expect(find.textContaining('Write tile'), findsNothing);
      });
    }

    // user report 2026-12-04: the switch is the user's stored choice and says why the Record button
    // is not there; the Notifications row can open Android's page for a blocked channel.
    Map<String, Object?> readinessOf({bool keepReady = true, String block = 'none'}) =>
        {'keepReady': keepReady, 'serviceRunning': keepReady, 'notificationBlock': block};

    SwitchListTile keepReadySwitch(WidgetTester tester) =>
        tester.widget<SwitchListTile>(find.byKey(const Key('settings_keep_ready_switch')));

    Icon keepReadyIcon(WidgetTester tester) => tester.widget<Icon>(find.descendant(
        of: find.byKey(const Key('settings_keep_ready_switch')), matching: find.byType(Icon)));

    Finder keepReadyText(String text) =>
        find.descendant(of: find.byKey(const Key('settings_keep_ready_switch')), matching: find.text(text));

    Iterable<String> nativeCalls() => methodCalls.map((c) => c.method).where((m) => m != 'captureReadiness');

    testWidgets('the Record button shown: switch on, cloud_done in the accent, the usual subtitle', (tester) async {
      permissions = FakePermissionGateway();
      readiness = readinessOf();
      await pumpSettings(tester);
      await showRow(tester, 'settings_keep_ready_switch');

      expect(find.text('Keep capture ready in the background'), findsOneWidget);
      expect(keepReadySwitch(tester).value, isTrue);
      expect(keepReadyIcon(tester).icon, Icons.cloud_done);
      expect(keepReadyIcon(tester).color, AppColors.accentCapture);
      // Round 8, answer r8-03 (user, 2026-12-12: Settings says only what happens): the notes are finished
      // while the app stays in the recent apps; swiped away, they wait until it is opened.
      expect(
        keepReadyText(
            'Instant capture from your notifications and lock screen. Your notes are finished in the background while Eudae stays in your recent apps. Uses very little battery while idle, under 1% a day. Android lists Eudae as an active app while this is on.'),
        findsOneWidget,
      );
      // User 2026-12-04: the switch's sentences are justified, not left-aligned.
      final subtitle = tester.widget<Text>(find.descendant(
        of: find.byKey(const Key('settings_keep_ready_switch')),
        matching: find.textContaining('Instant capture from your notifications'),
      ));
      expect(subtitle.textAlign, TextAlign.justify);
    });

    testWidgets('the choice off: switch off, cloud_off in the secondary colour, says what still records',
        (tester) async {
      permissions = FakePermissionGateway();
      readiness = readinessOf(keepReady: false);
      await pumpSettings(tester);
      await showRow(tester, 'settings_keep_ready_switch');

      expect(keepReadySwitch(tester).value, isFalse);
      expect(keepReadyIcon(tester).icon, Icons.cloud_off);
      expect(keepReadyIcon(tester).color, AppColors.textSecondary);
      expect(
        keepReadyText(
            'Off. No background activity, which saves that bit of battery. No Record button in your notifications or on the lock screen, and notes are only processed while the app is open. The app and the widgets still record; the Quick Settings tile needs this on.'),
        findsOneWidget,
      );
    });

    for (final (name, block, notificationsGranted) in [
      ('its channel turned off in Android', 'channel', true),
      ('all notifications turned off in Android', 'app', true),
      ('the notification permission missing', 'none', false),
    ]) {
      testWidgets('the choice on but Android hiding the notification ($name): switch off, warning icon and subtitle',
          (tester) async {
        permissions = FakePermissionGateway(notification: notificationsGranted ? PermissionStatus.granted : PermissionStatus.denied);
        readiness = readinessOf(block: block);
        await pumpSettings(tester);
        await showRow(tester, 'settings_keep_ready_switch');

        expect(keepReadySwitch(tester).value, isFalse);
        expect(keepReadyIcon(tester).icon, Icons.notifications_off);
        expect(keepReadyIcon(tester).color, AppColors.accentWarning);
        expect(
          keepReadyText("Android is hiding the Record notification. Turn this on to open Android's settings and allow it."),
          findsOneWidget,
        );
      });
    }

    testWidgets('turning the switch off stores the choice and opens nothing', (tester) async {
      permissions = FakePermissionGateway();
      readiness = readinessOf();
      await pumpSettings(tester);
      await showRow(tester, 'settings_keep_ready_switch');

      await tester.tap(find.byKey(const Key('settings_keep_ready_switch')));
      await tester.pumpAndSettle();

      expect(nativeCalls(), ['setKeepCaptureReady']);
      expect(methodCalls.firstWhere((c) => c.method == 'setKeepCaptureReady').arguments, {'on': false});
    });

    testWidgets('turning it on while Android blocks the channel stores the choice then opens its settings',
        (tester) async {
      permissions = FakePermissionGateway();
      readiness = readinessOf(block: 'channel');
      await pumpSettings(tester);
      await showRow(tester, 'settings_keep_ready_switch');

      await tester.tap(find.byKey(const Key('settings_keep_ready_switch')));
      await tester.pumpAndSettle();

      expect(nativeCalls(), ['setKeepCaptureReady', 'openCaptureNotificationSettings']);
      expect(methodCalls.firstWhere((c) => c.method == 'setKeepCaptureReady').arguments, {'on': true});
    });

    testWidgets('turning it on after switching it off, nothing blocked, only stores the choice', (tester) async {
      permissions = FakePermissionGateway();
      readiness = readinessOf(keepReady: false);
      await pumpSettings(tester);
      await showRow(tester, 'settings_keep_ready_switch');

      await tester.tap(find.byKey(const Key('settings_keep_ready_switch')));
      await tester.pumpAndSettle();

      expect(nativeCalls(), ['setKeepCaptureReady']);
      expect(methodCalls.firstWhere((c) => c.method == 'setKeepCaptureReady').arguments, {'on': true});
    });

    testWidgets('turning it on with the permission missing leaves the dialog to the native start', (tester) async {
      permissions = FakePermissionGateway(notification: PermissionStatus.denied);
      readiness = readinessOf(block: 'none');
      await pumpSettings(tester);
      await showRow(tester, 'settings_keep_ready_switch');

      await tester.tap(find.byKey(const Key('settings_keep_ready_switch')));
      await tester.pumpAndSettle();

      expect(nativeCalls(), ['setKeepCaptureReady']);
    });

    testWidgets('the Notifications row of a blocked channel says so and opens Android settings on tap',
        (tester) async {
      permissions = FakePermissionGateway();
      readiness = readinessOf(block: 'channel');
      await pumpSettings(tester);
      await openPermissions(tester);

      expect(find.text("The Capture notification is turned off in Android's settings. Tap to open them."),
          findsOneWidget);
      expect(find.descendant(of: badgeIn('settings_notifications_row'), matching: find.text('Disabled')),
          findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('settings_notifications_row')));
      await tester.tap(find.byKey(const Key('settings_notifications_row')));
      await tester.pumpAndSettle();

      expect(nativeCalls(), ['openCaptureNotificationSettings']);
      expect(permissions.requested, isEmpty);
    });

    testWidgets('the Notifications row stays as it was when nothing is blocked', (tester) async {
      permissions = FakePermissionGateway();
      readiness = readinessOf();
      await pumpSettings(tester);
      await openPermissions(tester);

      expect(find.text('Start a capture from the lock screen.'), findsOneWidget);
      expect(find.descendant(of: badgeIn('settings_notifications_row'), matching: find.text('Enabled')),
          findsOneWidget);
    });

    group('the Needs attention badge', () {
      final badge = find.byKey(const Key('settings_permissions_attention_badge'));

      testWidgets('nothing wrong: no badge', (tester) async {
        permissions = FakePermissionGateway();
        readiness = readinessOf();
        await pumpSettings(tester);
        await showRow(tester, 'settings_permissions_header');
        expect(badge, findsNothing);
      });

      testWidgets('the choice on and Android blocking the channel: badge', (tester) async {
        permissions = FakePermissionGateway();
        readiness = readinessOf(block: 'channel');
        await pumpSettings(tester);
        await showRow(tester, 'settings_permissions_header');
        expect(badge, findsOneWidget);
      });

      testWidgets('the choice off: no badge for the notification, blocked or not permitted', (tester) async {
        permissions = FakePermissionGateway(notification: PermissionStatus.denied);
        readiness = readinessOf(keepReady: false, block: 'channel');
        await pumpSettings(tester);
        await showRow(tester, 'settings_permissions_header');
        expect(badge, findsNothing);
      });

      testWidgets('the microphone missing: badge, whatever the choice', (tester) async {
        permissions = FakePermissionGateway(microphone: PermissionStatus.denied);
        readiness = readinessOf(keepReady: false);
        await pumpSettings(tester);
        await showRow(tester, 'settings_permissions_header');
        expect(badge, findsOneWidget);
      });
    });
  });
}
