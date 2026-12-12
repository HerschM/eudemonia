import 'package:eudaemonia/core/platform/synthesis_wake_scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final channel = MethodChannelSynthesisWakeScheduler.defaultChannel;
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  /// What native does: calls `onWake` on the channel.
  Future<void> nativeSendsWake() => messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(const MethodCall('onWake')),
        (_) {},
      );

  test('the channel is the one native registers', () {
    expect(channel.name, 'org.hashilabs.eudaemonia/synthesis_wake');
  });

  test('schedule sends the delay in milliseconds and cancel sends cancel', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    final scheduler = MethodChannelSynthesisWakeScheduler();

    await scheduler.schedule(const Duration(minutes: 14, seconds: 30));
    await scheduler.cancel();

    expect(calls.map((c) => c.method), ['schedule', 'cancel']);
    expect(calls.first.arguments, {'delayMs': 870000});
  });

  test('a negative delay is sent as zero', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });

    await MethodChannelSynthesisWakeScheduler().schedule(const Duration(seconds: -3));

    expect(calls.single.arguments, {'delayMs': 0});
  });

  test('onWake from native reaches the listener; removing the listener stops it', () async {
    final scheduler = MethodChannelSynthesisWakeScheduler();
    var wakes = 0;

    scheduler.setListener(() => wakes++);
    await nativeSendsWake();
    expect(wakes, 1);

    scheduler.setListener(null);
    await nativeSendsWake();
    expect(wakes, 1);
  });

  test('a missing plugin does not throw and is reported once', () async {
    final reports = <String>[];
    final scheduler = MethodChannelSynthesisWakeScheduler(onUnavailable: reports.add);

    await scheduler.schedule(const Duration(minutes: 1));
    await scheduler.cancel();
    await scheduler.schedule(const Duration(minutes: 2));

    expect(reports, hasLength(1));
  });

  test('an error raised by native does not throw and is reported once', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => throw PlatformException(code: 'failed'));
    final reports = <String>[];
    final scheduler = MethodChannelSynthesisWakeScheduler(onUnavailable: reports.add);

    await scheduler.schedule(const Duration(minutes: 1));
    await scheduler.cancel();

    expect(reports, hasLength(1));
  });
}
