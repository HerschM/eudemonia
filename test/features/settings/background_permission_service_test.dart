import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:eudaemonia/features/settings/background_permission_service.dart';

import 'fake_permission_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BackgroundPermissionStatus', () {
    test('copyWith updates only the named fields', () {
      const initial = BackgroundPermissionStatus(
        isMicrophoneGranted: false,
        areNotificationsEnabled: false,
        isForegroundServiceRunning: false,
      );
      final updated = initial.copyWith(
        isMicrophoneGranted: true,
        isForegroundServiceRunning: true,
      );
      expect(updated.isMicrophoneGranted, isTrue);
      expect(updated.areNotificationsEnabled, isFalse);
      expect(updated.isForegroundServiceRunning, isTrue);
    });

    test('equality covers every field', () {
      const a = BackgroundPermissionStatus(
        isMicrophoneGranted: true,
        areNotificationsEnabled: true,
      );
      expect(a, a.copyWith());
      expect(a.hashCode, a.copyWith().hashCode);
      expect(a, isNot(a.copyWith(areNotificationsEnabled: false)));
      expect(a, isNot(a.copyWith(keepCaptureReady: false)));
      expect(a, isNot(a.copyWith(notificationBlock: CaptureNotificationBlock.channel)));
      expect(a.copyWith(keepCaptureReady: false).keepCaptureReady, isFalse);
      expect(a.copyWith(notificationBlock: CaptureNotificationBlock.app).notificationBlock,
          CaptureNotificationBlock.app);
      expect(a.toString(), contains('keepCaptureReady: true'));
      expect(a.toString(), contains('notificationBlock: none'));
    });

    test('the choice defaults to on and the notification to unblocked', () {
      const a = BackgroundPermissionStatus(isMicrophoneGranted: true, areNotificationsEnabled: true);
      expect(a.keepCaptureReady, isTrue);
      expect(a.notificationBlock, CaptureNotificationBlock.none);
    });

    // user report 2026-12-04: the Record button is shown only when the user wants it AND Android lets it.
    test('isRecordButtonShown needs the choice, the permission and an unblocked channel', () {
      const shown = BackgroundPermissionStatus(isMicrophoneGranted: true, areNotificationsEnabled: true);
      expect(shown.isRecordButtonShown, isTrue);
      expect(shown.copyWith(keepCaptureReady: false).isRecordButtonShown, isFalse);
      expect(shown.copyWith(areNotificationsEnabled: false).isRecordButtonShown, isFalse);
      expect(shown.copyWith(notificationBlock: CaptureNotificationBlock.channel).isRecordButtonShown, isFalse);
      expect(shown.copyWith(notificationBlock: CaptureNotificationBlock.app).isRecordButtonShown, isFalse);
    });

    test('needsNotificationAttention is only for a user who wants the button while Android hides it', () {
      const shown = BackgroundPermissionStatus(isMicrophoneGranted: true, areNotificationsEnabled: true);
      expect(shown.needsNotificationAttention, isFalse);
      expect(shown.copyWith(notificationBlock: CaptureNotificationBlock.channel).needsNotificationAttention, isTrue);
      expect(shown.copyWith(areNotificationsEnabled: false).needsNotificationAttention, isTrue);
      final off = shown.copyWith(keepCaptureReady: false);
      expect(off.needsNotificationAttention, isFalse);
      expect(off.copyWith(notificationBlock: CaptureNotificationBlock.channel).needsNotificationAttention, isFalse);
      expect(off.copyWith(areNotificationsEnabled: false).needsNotificationAttention, isFalse);
    });
  });

  group('BackgroundPermissionService', () {
    const channel = MethodChannel('test_hardware_buttons');
    late BackgroundPermissionService service;
    late FakePermissionGateway permissions;
    late List<MethodCall> methodCalls;
    Object? readiness;

    setUp(() {
      methodCalls = [];
      readiness = {'keepReady': true, 'serviceRunning': true, 'notificationBlock': 'none'};
      permissions = FakePermissionGateway();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
        methodCalls.add(call);
        switch (call.method) {
          case 'captureReadiness':
            return readiness;
          default:
            return null;
        }
      });
      service = BackgroundPermissionService(channel: channel, permissions: permissions);
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('checkStatus reports every prerequisite and never asks native about accessibility', () async {
      final status = await service.checkStatus();

      expect(status.isMicrophoneGranted, isTrue);
      expect(status.areNotificationsEnabled, isTrue);
      expect(status.isForegroundServiceRunning, isTrue);
      // user report 2026-12-04: one `captureReadiness` call replaces `isForegroundServiceRunning`.
      expect(methodCalls.map((m) => m.method), ['captureReadiness']);
      expect(status.keepCaptureReady, isTrue);
      expect(status.notificationBlock, CaptureNotificationBlock.none);
    });

    test('checkStatus reads the stored choice and each kind of notification block', () async {
      for (final (wire, block) in [
        ('none', CaptureNotificationBlock.none),
        ('app', CaptureNotificationBlock.app),
        ('channel', CaptureNotificationBlock.channel),
      ]) {
        readiness = {'keepReady': false, 'serviceRunning': false, 'notificationBlock': wire};
        final status = await service.checkStatus();
        expect(status.keepCaptureReady, isFalse, reason: wire);
        expect(status.isForegroundServiceRunning, isFalse, reason: wire);
        expect(status.notificationBlock, block, reason: wire);
      }
    });

    test('a missing, partial or garbled answer reports the defaults', () async {
      for (final answer in <Object?>[
        null,
        true,
        'channel',
        <String, Object?>{},
        {'keepReady': 'no', 'serviceRunning': 1, 'notificationBlock': 7},
        {'notificationBlock': 'something new'},
      ]) {
        readiness = answer;
        final status = await service.checkStatus();
        expect(status.keepCaptureReady, isTrue, reason: '$answer');
        expect(status.isForegroundServiceRunning, isFalse, reason: '$answer');
        expect(status.notificationBlock, CaptureNotificationBlock.none, reason: '$answer');
      }
    });

    test('a partial answer keeps what it does say', () async {
      readiness = {'keepReady': false};
      final status = await service.checkStatus();
      expect(status.keepCaptureReady, isFalse);
      expect(status.notificationBlock, CaptureNotificationBlock.none);
    });

    test('checkStatus reflects denied runtime permissions', () async {
      permissions = FakePermissionGateway(
        microphone: PermissionStatus.denied,
        notification: PermissionStatus.permanentlyDenied,
      );
      service = BackgroundPermissionService(channel: channel, permissions: permissions);

      final status = await service.checkStatus();

      expect(status.isMicrophoneGranted, isFalse);
      expect(status.areNotificationsEnabled, isFalse);
    });

    test('a failing query reports false for that prerequisite only', () async {
      permissions.throwOn.add(Permission.notification);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'captureReadiness') {
          throw PlatformException(code: 'ERROR', message: 'Failed');
        }
        return true;
      });

      final status = await service.checkStatus();

      expect(status.isMicrophoneGranted, isTrue);
      expect(status.areNotificationsEnabled, isFalse);
      expect(status.isForegroundServiceRunning, isFalse);
      expect(status.keepCaptureReady, isTrue);
      expect(status.notificationBlock, CaptureNotificationBlock.none);
    });

    test('requestMicrophone asks once when denied and does nothing when already granted', () async {
      permissions.statuses[Permission.microphone] = PermissionStatus.denied;
      await service.requestMicrophone();
      expect(permissions.requested, [Permission.microphone]);
      expect(permissions.settingsOpened, 0);

      await service.requestMicrophone();
      expect(permissions.requested, [Permission.microphone]);
    });

    test('a permanently denied permission opens the system settings instead of asking', () async {
      permissions.statuses[Permission.microphone] = PermissionStatus.permanentlyDenied;
      await service.requestMicrophone();
      expect(permissions.requested, isEmpty);
      expect(permissions.settingsOpened, 1);
    });

    test('requestNotifications asks for the notification permission', () async {
      permissions.statuses[Permission.notification] = PermissionStatus.denied;
      await service.requestNotifications();
      expect(permissions.requested, [Permission.notification]);
    });

    // user report 2026-12-04: `startForegroundService` / `stopForegroundService` became the three calls below.
    test('ensureCaptureService invokes the launch call', () async {
      await service.ensureCaptureService();
      expect(methodCalls.map((m) => m.method), ['ensureCaptureService']);
    });

    test('setKeepCaptureReady sends the choice', () async {
      await service.setKeepCaptureReady(false);
      await service.setKeepCaptureReady(true);

      expect(methodCalls.map((m) => m.method), ['setKeepCaptureReady', 'setKeepCaptureReady']);
      expect(methodCalls.map((m) => m.arguments), [
        {'on': false},
        {'on': true},
      ]);
    });

    test('openCaptureNotificationSettings answers what native answers, false on failure', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => call.method == 'openCaptureNotificationSettings');
      expect(await service.openCaptureNotificationSettings(), isTrue);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => false);
      expect(await service.openCaptureNotificationSettings(), isFalse);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => throw PlatformException(code: 'ERROR'));
      expect(await service.openCaptureNotificationSettings(), isFalse);
    });

    test('the three calls never throw when native fails', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => throw PlatformException(code: 'ERROR'));

      await service.ensureCaptureService();
      await service.setKeepCaptureReady(true);
    });
  });
}
