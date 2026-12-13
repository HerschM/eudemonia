import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/platform/mail_composer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannelMailComposer.defaultChannel;
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('has a channel of its own, not the one of the web address opener', () {
    expect(channel.name, 'org.hashilabs.eudaemonia/mail');
  });

  test('sends the address and the subject to the native side and reports that a mail app took them', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });

    expect(await const MethodChannelMailComposer().compose(to: 'hello@hashilabs.org', subject: 'Eudae feedback'), isTrue);
    expect(calls.single.method, 'compose');
    expect(calls.single.arguments, {'to': 'hello@hashilabs.org', 'subject': 'Eudae feedback'});
  });

  test('carries the words the person typed as the body, whole', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });

    const typed = 'The widget is slow.\nAnd the "Send" button is small & hard to hit; café ☕';
    expect(
      await const MethodChannelMailComposer().compose(to: 'hello@hashilabs.org', subject: 'Eudae feedback', body: typed),
      isTrue,
    );
    expect(calls.single.arguments, {'to': 'hello@hashilabs.org', 'subject': 'Eudae feedback', 'body': typed});
  });

  test('an empty body is not sent: the native side writes the draft with room to write', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });

    await const MethodChannelMailComposer().compose(to: 'hello@hashilabs.org', subject: 's', body: '');
    expect((calls.single.arguments as Map).containsKey('body'), isFalse);
  });

  test('reports failure when no mail app took the draft', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => false);
    expect(await const MethodChannelMailComposer().compose(to: 'hello@hashilabs.org', subject: 's'), isFalse);
  });

  test('reports failure when the native side answers nothing', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    expect(await const MethodChannelMailComposer().compose(to: 'hello@hashilabs.org', subject: 's'), isFalse);
  });

  test('reports failure when the native side raises an error', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => throw PlatformException(code: 'failed'));
    expect(await const MethodChannelMailComposer().compose(to: 'hello@hashilabs.org', subject: 's'), isFalse);
  });

  test('reports failure when nothing answers on the channel', () async {
    expect(await const MethodChannelMailComposer().compose(to: 'hello@hashilabs.org', subject: 's'), isFalse);
  });
}
