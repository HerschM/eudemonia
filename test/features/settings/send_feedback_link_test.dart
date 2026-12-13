import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/platform/mail_composer.dart';
import 'package:eudaemonia/features/settings/presentation/send_feedback_link.dart';
import 'package:eudaemonia/features/settings/settings_screen.dart';

import 'settings_test_harness.dart';

/// Round 8, decision 15: a `Send feedback` row in Settings, directly above the privacy policy link.
void main() {
  setUp(mockHardwareChannel);

  const channel = MethodChannelMailComposer.defaultChannel;
  final link = find.byKey(const Key('settings_send_feedback_link'));
  final privacy = find.byKey(const Key('settings_privacy_policy_link'));

  /// Answers the mail channel with [opened] and returns the calls it received.
  List<MethodCall> mockMail({required bool opened}) {
    final calls = <MethodCall>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return opened;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    return calls;
  }

  test('the address and the subject are the product\'s published contact and one fixed subject', () {
    expect(SendFeedbackLink.address, 'hello@hashilabs.org');
    expect(SendFeedbackLink.subject, 'Eudae feedback');
    expect(SendFeedbackLink.couldNotOpenText, 'No mail app found. Write to hello@hashilabs.org');
  });

  testWidgets('Settings shows a small Send feedback link directly above the Privacy policy link', (tester) async {
    await pumpSettingsScreen(tester, height: 4000);

    expect(link, findsOneWidget);
    expect(find.text('Send feedback'), findsOneWidget);
    // A small link, not a card row, drawn like the privacy link.
    expect(find.descendant(of: find.byType(ListTile), matching: find.text('Send feedback')), findsNothing);
    final text = tester.widget<Text>(find.text('Send feedback'));
    expect(text.style!.fontSize, tester.widget<Text>(find.text('Privacy policy')).style!.fontSize);
    expect(tester.getSize(link).height, greaterThanOrEqualTo(48));

    // Directly above: the introduction link, then this one, then the privacy link, then the licences link.
    final order = [
      for (final key in ['settings_introduction_link', 'settings_send_feedback_link', 'settings_privacy_policy_link', 'settings_licences_link'])
        tester.getTopLeft(find.byKey(Key(key))).dy,
    ];
    expect(order, orderedEquals([...order]..sort()));
    expect(order.toSet().length, order.length);
    expect(tester.getBottomLeft(link).dy, closeTo(tester.getTopLeft(privacy).dy, 1), reason: 'directly above');
    // Centred like the other links.
    expect(tester.getCenter(link).dx, closeTo(tester.getCenter(privacy).dx, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping it asks the phone to write a draft to the address with the subject', (tester) async {
    final calls = mockMail(opened: true);
    await pumpSettingsScreen(tester, height: 4000);

    await tester.tap(link);
    await tester.pumpAndSettle();

    expect(calls.single.method, 'compose');
    expect(calls.single.arguments, {'to': 'hello@hashilabs.org', 'subject': 'Eudae feedback'});
    expect(find.text(SendFeedbackLink.couldNotOpenText), findsNothing);
  });

  testWidgets('the composer is asked through its provider, with exactly the address and the subject', (tester) async {
    final composer = _RecordingComposer(result: true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [mailComposerProvider.overrideWithValue(composer)],
        child: const MaterialApp(home: Scaffold(body: SendFeedbackLink())),
      ),
    );
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(composer.calls, [('hello@hashilabs.org', 'Eudae feedback')]);
  });

  testWidgets('when no mail app opens, the address is shown so it can still be written to', (tester) async {
    mockMail(opened: false);
    await pumpSettingsScreen(tester, height: 4000);

    await tester.tap(link);
    await tester.pump();

    expect(find.text('No mail app found. Write to hello@hashilabs.org'), findsOneWidget);
  });

  testWidgets('with an empty answer from the phone, the same text is shown', (tester) async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await pumpSettingsScreen(tester, height: 4000);
    await tester.tap(link);
    await tester.pump();
    expect(find.text(SendFeedbackLink.couldNotOpenText), findsOneWidget);
  });

  testWidgets('the link is in the Settings screen, not only on its own', (tester) async {
    await pumpSettingsScreen(tester, height: 4000);
    expect(find.descendant(of: find.byType(SettingsScreen), matching: link), findsOneWidget);
  });
}

class _RecordingComposer implements MailComposer {
  final bool result;
  final List<(String, String)> calls = [];

  _RecordingComposer({required this.result});

  @override
  Future<bool> compose({required String to, required String subject, String body = ''}) async {
    calls.add((to, subject));
    return result;
  }
}
