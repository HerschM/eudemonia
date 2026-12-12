import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';

/// Asks Android to wake the app after a delay, so the next check of automatic synthesis happens
/// while the phone sleeps. A Dart timer does not advance in sleep and nothing wakes the phone for
/// it (Round 8, decision 1). At most one wake-up is pending: scheduling again replaces it.
abstract class SynthesisWakeScheduler {
  /// Replaces any pending wake-up. Never throws.
  Future<void> schedule(Duration delay);

  /// Never throws.
  Future<void> cancel();

  /// Told each time Android's wake-up arrives while the app's engine is attached; `null` removes it.
  void setListener(void Function()? onWake);
}

/// A phone, a test or a preview without wake-ups: the Dart timer alone covers the awake case.
class NoSynthesisWakeScheduler implements SynthesisWakeScheduler {
  const NoSynthesisWakeScheduler();

  @override
  Future<void> schedule(Duration delay) async {}

  @override
  Future<void> cancel() async {}

  @override
  void setListener(void Function()? onWake) {}
}

/// The `org.hashilabs.eudaemonia/synthesis_wake` channel: Dart sends `schedule` (with `delayMs`) and
/// `cancel`, native calls `onWake`. A platform without the plugin or one that answers with an error
/// is reported once through [onUnavailable] and otherwise ignored.
class MethodChannelSynthesisWakeScheduler implements SynthesisWakeScheduler {
  MethodChannelSynthesisWakeScheduler({this.channel = defaultChannel, this.onUnavailable});

  static const MethodChannel defaultChannel = MethodChannel('org.hashilabs.eudaemonia/synthesis_wake');

  final MethodChannel channel;
  final void Function(String message)? onUnavailable;

  void Function()? _listener;
  bool _reported = false;

  @override
  Future<void> schedule(Duration delay) =>
      _invoke('schedule', {'delayMs': delay.isNegative ? 0 : delay.inMilliseconds});

  @override
  Future<void> cancel() => _invoke('cancel');

  @override
  void setListener(void Function()? onWake) {
    _listener = onWake;
    try {
      channel.setMethodCallHandler(onWake == null ? null : _handleNativeCall);
    } catch (e) {
      // No binding (a plain test): nothing can call in either.
      _report('could not listen for wake-ups: $e');
    }
  }

  Future<Object?> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onWake') _listener?.call();
    return null;
  }

  Future<void> _invoke(String method, [Map<String, Object?>? arguments]) async {
    try {
      await channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      _report('no wake-up service on this platform');
    } on PlatformException catch (e) {
      _report('${e.code} ${e.message ?? ''}'.trim());
    } catch (e) {
      // No binding (a plain test): the Dart timer still covers the awake case.
      _report('$e');
    }
  }

  void _report(String reason) {
    if (_reported) return;
    _reported = true;
    onUnavailable?.call('[SynthesisWake] Android wake-ups are not available ($reason); only the in-app timer is used.');
  }
}

final synthesisWakeSchedulerProvider = Provider<SynthesisWakeScheduler>((ref) {
  final logger = ref.read(appLoggerProvider);
  return MethodChannelSynthesisWakeScheduler(onUnavailable: (message) => logger.warning(message));
});
