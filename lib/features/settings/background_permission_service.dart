import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

/// Why Android may hide the Record notification although the notification permission is granted:
/// the user turned off all of the app's notifications ([app]) or only the Record notification's own
/// channel, for example from its long-press menu ([channel]). The app cannot undo either; it can
/// open Android's page for it (user report 2026-12-04).
enum CaptureNotificationBlock { none, app, channel }

/// Immutable model representing what capture needs from the system: the microphone, the
/// notification that carries the lock-screen Record button, whether the capture service runs, and the
/// user's choice to keep capture ready in the background.
@immutable
class BackgroundPermissionStatus {
  final bool isMicrophoneGranted;
  final bool areNotificationsEnabled;
  final bool isForegroundServiceRunning;

  /// The user's stored choice behind Settings > `Keep capture ready in the background`.
  final bool keepCaptureReady;

  /// Whether Android blocks the Record notification beyond the notification permission.
  final CaptureNotificationBlock notificationBlock;

  const BackgroundPermissionStatus({
    required this.isMicrophoneGranted,
    required this.areNotificationsEnabled,
    this.isForegroundServiceRunning = false,
    this.keepCaptureReady = true,
    this.notificationBlock = CaptureNotificationBlock.none,
  });

  /// The Record button is in the notification shade and on the lock screen: the user wants it and
  /// Android lets it show.
  bool get isRecordButtonShown =>
      keepCaptureReady && areNotificationsEnabled && notificationBlock == CaptureNotificationBlock.none;

  /// The user wants the Record button and Android hides it, so something is theirs to fix.
  bool get needsNotificationAttention => keepCaptureReady && !isRecordButtonShown;

  BackgroundPermissionStatus copyWith({
    bool? isMicrophoneGranted,
    bool? areNotificationsEnabled,
    bool? isForegroundServiceRunning,
    bool? keepCaptureReady,
    CaptureNotificationBlock? notificationBlock,
  }) {
    return BackgroundPermissionStatus(
      isMicrophoneGranted: isMicrophoneGranted ?? this.isMicrophoneGranted,
      areNotificationsEnabled: areNotificationsEnabled ?? this.areNotificationsEnabled,
      isForegroundServiceRunning:
          isForegroundServiceRunning ?? this.isForegroundServiceRunning,
      keepCaptureReady: keepCaptureReady ?? this.keepCaptureReady,
      notificationBlock: notificationBlock ?? this.notificationBlock,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BackgroundPermissionStatus &&
          runtimeType == other.runtimeType &&
          isMicrophoneGranted == other.isMicrophoneGranted &&
          areNotificationsEnabled == other.areNotificationsEnabled &&
          isForegroundServiceRunning == other.isForegroundServiceRunning &&
          keepCaptureReady == other.keepCaptureReady &&
          notificationBlock == other.notificationBlock;

  @override
  int get hashCode => Object.hash(
        isMicrophoneGranted,
        areNotificationsEnabled,
        isForegroundServiceRunning,
        keepCaptureReady,
        notificationBlock,
      );

  @override
  String toString() =>
      'BackgroundPermissionStatus(microphone: $isMicrophoneGranted, notifications: $areNotificationsEnabled, foregroundServiceRunning: $isForegroundServiceRunning, keepCaptureReady: $keepCaptureReady, notificationBlock: ${notificationBlock.name})';
}

/// Runtime-permission access (`permission_handler`), injectable so tests never touch the plugin.
class RuntimePermissionGateway {
  const RuntimePermissionGateway();

  Future<PermissionStatus> status(Permission permission) => permission.status;

  Future<PermissionStatus> request(Permission permission) => permission.request();

  Future<bool> openSettings() => openAppSettings();
}

/// Service managing capture-readiness checks (microphone, notifications)
/// and the coordinated requests for them.
class BackgroundPermissionService {
  final MethodChannel channel;
  final RuntimePermissionGateway permissions;

  const BackgroundPermissionService({
    this.channel = const MethodChannel('org.hashilabs.eudaemonia/hardware_buttons'),
    this.permissions = const RuntimePermissionGateway(),
  });

  /// Checks the current state of every capture prerequisite. A query that fails reports `false`
  /// for that prerequisite only.
  Future<BackgroundPermissionStatus> checkStatus() async {
    final microphone = await _isGranted(Permission.microphone);
    final notifications = await _isGranted(Permission.notification);
    final readiness = await _queryReadiness();
    return BackgroundPermissionStatus(
      isMicrophoneGranted: microphone,
      areNotificationsEnabled: notifications,
      isForegroundServiceRunning: readiness.serviceRunning,
      keepCaptureReady: readiness.keepReady,
      notificationBlock: readiness.notificationBlock,
    );
  }

  /// One native call for the stored choice, whether the service runs and why Android may hide the
  /// notification. A failure or an unreadable answer reports the defaults: the choice on, no block,
  /// the service not running.
  Future<({bool keepReady, bool serviceRunning, CaptureNotificationBlock notificationBlock})>
      _queryReadiness() async {
    try {
      final map = await channel.invokeMapMethod<String, Object?>('captureReadiness');
      final keepReady = map?['keepReady'];
      final running = map?['serviceRunning'];
      return (
        keepReady: keepReady is bool ? keepReady : true,
        serviceRunning: running is bool ? running : false,
        notificationBlock: switch (map?['notificationBlock']) {
          'app' => CaptureNotificationBlock.app,
          'channel' => CaptureNotificationBlock.channel,
          _ => CaptureNotificationBlock.none,
        },
      );
    } catch (e) {
      debugPrint('[BackgroundPermissionService] Error querying captureReadiness: $e');
      return (keepReady: true, serviceRunning: false, notificationBlock: CaptureNotificationBlock.none);
    }
  }

  Future<bool> _isGranted(Permission permission) async {
    try {
      return (await permissions.status(permission)).isGranted;
    } catch (e) {
      debugPrint('[BackgroundPermissionService] Error querying $permission: $e');
      return false;
    }
  }

  /// Asks for the microphone; a permanently denied permission can only be changed in the
  /// system settings, so the user is sent there instead.
  Future<void> requestMicrophone() => _requestOrOpenSettings(Permission.microphone);

  /// Asks for the notification permission (needed for the lock-screen Record button).
  Future<void> requestNotifications() => _requestOrOpenSettings(Permission.notification);

  Future<void> _requestOrOpenSettings(Permission permission) async {
    try {
      final current = await permissions.status(permission);
      if (current.isGranted) return;
      if (current.isPermanentlyDenied) {
        await permissions.openSettings();
        return;
      }
      final result = await permissions.request(permission);
      if (result.isPermanentlyDenied) await permissions.openSettings();
    } catch (e) {
      debugPrint('[BackgroundPermissionService] Error requesting $permission: $e');
    }
  }

  /// The launch call. With `Keep capture ready in the background` on it starts the capture service
  /// (asking for the permissions it needs); with it off it starts nothing and only asks for the
  /// microphone, which the in-app Record button needs.
  Future<void> ensureCaptureService() async {
    try {
      await channel.invokeMethod('ensureCaptureService');
    } catch (e) {
      debugPrint('[BackgroundPermissionService] Error ensuring the capture service: $e');
    }
  }

  /// Stores the user's choice and applies it: on starts the capture service, off stops it for good.
  Future<void> setKeepCaptureReady(bool on) async {
    try {
      await channel.invokeMethod('setKeepCaptureReady', {'on': on});
    } catch (e) {
      debugPrint('[BackgroundPermissionService] Error setting keep capture ready to $on: $e');
    }
  }

  /// Opens Android's page for the Record notification (its own channel when only that is off).
  /// False when no screen took it.
  Future<bool> openCaptureNotificationSettings() async {
    try {
      return await channel.invokeMethod<bool>('openCaptureNotificationSettings') ?? false;
    } catch (e) {
      debugPrint('[BackgroundPermissionService] Error opening the notification settings: $e');
      return false;
    }
  }
}

final runtimePermissionGatewayProvider = Provider<RuntimePermissionGateway>((ref) {
  return const RuntimePermissionGateway();
});

final backgroundPermissionServiceProvider = Provider<BackgroundPermissionService>((ref) {
  return BackgroundPermissionService(permissions: ref.watch(runtimePermissionGatewayProvider));
});

final backgroundPermissionStatusProvider =
    FutureProvider<BackgroundPermissionStatus>((ref) async {
  final service = ref.watch(backgroundPermissionServiceProvider);
  return service.checkStatus();
});
