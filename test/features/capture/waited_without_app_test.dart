import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/capture/application/waited_without_app.dart';
import 'package:eudaemonia/features/capture/native_capture_channel.dart';
import 'capture_test_doubles.dart';

// Round 8, answers r8-06 and r8-03 (user, 2026-12-12): the hint about the app having been closed is due when
// this start of the app found thoughts that had waited for it. Native code counts them the moment the engine
// attaches; Dart reads that number.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('org.hashilabs.eudaemonia/capture');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<int> read(ProviderContainer container) => container.read(waitedWithoutAppProvider.future);

  ProviderContainer containerWith(NativeCaptureChannel native) {
    final container = ProviderContainer(overrides: [nativeCaptureChannelProvider.overrideWithValue(native)]);
    addTearDown(container.dispose);
    return container;
  }

  test('holds the number native code answers', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => call.method == 'waitedWithoutApp' ? 4 : null);

    expect(await read(containerWith(NativeCaptureChannel())), 4);
  });

  test('is 0 when native code answers nothing, or something that is no number of thoughts', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    expect(await read(containerWith(NativeCaptureChannel())), 0);

    messenger.setMockMethodCallHandler(channel, (call) async => -3);
    expect(await read(containerWith(NativeCaptureChannel())), 0);
  });

  test('is 0 with no native side (tests, macOS) and when the call fails', () async {
    expect(await read(containerWith(NativeCaptureChannel())), 0);

    messenger.setMockMethodCallHandler(channel, (call) async => throw PlatformException(code: 'broken'));
    expect(await read(containerWith(NativeCaptureChannel())), 0);
  });

  test('is 0 when the channel itself throws', () async {
    expect(await read(containerWith(_ThrowingChannel())), 0);
  });

  test('is read once for the session', () async {
    var asked = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      asked++;
      return 2;
    });
    final container = containerWith(NativeCaptureChannel());

    expect(await read(container), 2);
    expect(await read(container), 2);
    expect(asked, 1);
  });

  test('can be overridden, as the tests and the preview do', () async {
    final container = ProviderContainer(overrides: [waitedWithoutAppProvider.overrideWith((ref) async => 7)]);
    addTearDown(container.dispose);

    expect(await read(container), 7);
  });

  test('the fake channel of the tests answers what it was given', () async {
    final fake = FakeNativeCaptureChannel()..waited = 5;

    expect(await read(containerWith(fake)), 5);
  });
}

class _ThrowingChannel extends FakeNativeCaptureChannel {
  @override
  Future<int> waitedWithoutApp() => throw StateError('no native side');
}
