import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/platform/external_link_opener.dart';
import 'package:eudaemonia/features/settings/presentation/privacy_policy_link.dart';

import 'settings_test_harness.dart';

void main() {
  setUp(mockHardwareChannel);

  const channel = MethodChannelExternalLinkOpener.defaultChannel;
  final link = find.byKey(const Key('settings_privacy_policy_link'));

  /// Answers the browser channel with [opened] and returns the calls it received.
  List<MethodCall> mockBrowser({required bool opened}) {
    final calls = <MethodCall>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return opened;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    return calls;
  }

  testWidgets('Settings ends with a small Privacy policy link above the licences link', (tester) async {
    await pumpSettingsScreen(tester, height: 4000);

    expect(link, findsOneWidget);
    expect(find.text('Privacy policy'), findsOneWidget);
    // A small link, not a card row.
    expect(find.descendant(of: find.byType(ListTile), matching: find.text('Privacy policy')), findsNothing);
    expect(tester.widget<Text>(find.text('Privacy policy')).style!.fontSize, inInclusiveRange(12, 13));

    final top = tester.getTopLeft(link).dy;
    expect(tester.getTopLeft(find.byKey(const Key('android_backup_switch'))).dy, lessThan(top));
    expect(top, lessThan(tester.getTopLeft(find.byKey(const Key('settings_licences_link'))).dy));
    // Large enough to tap.
    expect(tester.getSize(link).height, greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping it hands the policy address on the website to the browser', (tester) async {
    final calls = mockBrowser(opened: true);
    await pumpSettingsScreen(tester, height: 4000);

    await tester.tap(link);
    await tester.pumpAndSettle();

    expect(calls.single.method, 'open');
    expect(calls.single.arguments, {'url': 'https://hashilabs.org/eudae/privacy'});
    expect(find.text(PrivacyPolicyLink.couldNotOpenText), findsNothing);
  });

  testWidgets('when no browser opens it, the address is shown so it can be typed', (tester) async {
    mockBrowser(opened: false);
    await pumpSettingsScreen(tester, height: 4000);

    await tester.tap(link);
    await tester.pump();

    expect(find.text(PrivacyPolicyLink.couldNotOpenText), findsOneWidget);
    expect(PrivacyPolicyLink.couldNotOpenText, contains('hashilabs.org/eudae/privacy'));
  });
}
