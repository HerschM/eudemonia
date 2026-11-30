import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/platform/external_link_opener.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannelExternalLinkOpener.defaultChannel;
  final address = Uri.parse('https://hashilabs.org/eudae/privacy');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('sends the address to the native side and reports that a browser took it', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });

    expect(await const MethodChannelExternalLinkOpener().open(address), isTrue);
    expect(calls.single.method, 'open');
    expect(calls.single.arguments, {'url': 'https://hashilabs.org/eudae/privacy'});
  });

  test('reports failure when no browser took the address', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => false);
    expect(await const MethodChannelExternalLinkOpener().open(address), isFalse);
  });

  test('reports failure when the native side raises an error', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => throw PlatformException(code: 'failed'));
    expect(await const MethodChannelExternalLinkOpener().open(address), isFalse);
  });

  test('reports failure when nothing answers on the channel', () async {
    expect(await const MethodChannelExternalLinkOpener().open(address), isFalse);
  });
}
