import 'package:eudaemonia/features/introduction/presentation/introduction_view.dart';
import 'package:eudaemonia/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'settings_test_harness.dart';

void main() {
  setUp(mockHardwareChannel);

  // Tall enough that the links at the foot of Settings are built without scrolling.
  const tall = 4000.0;

  testWidgets('the link sits above the privacy policy link', (tester) async {
    await pumpSettingsScreen(tester, height: tall);

    expect(find.text('Show introduction'), findsOneWidget);
    final linkY = tester.getTopLeft(find.byKey(const Key('settings_introduction_link'))).dy;
    final policyY = tester.getTopLeft(find.byKey(const Key('settings_privacy_policy_link'))).dy;
    expect(linkY, lessThan(policyY));
  });

  testWidgets('tapping opens the introduction with Done, and Done returns to Settings', (tester) async {
    await pumpSettingsScreen(tester, height: tall);
    await tester.tap(find.byKey(const Key('settings_introduction_link')));
    await tester.pumpAndSettle();

    expect(find.byType(IntroductionView), findsOneWidget);
    await tester.tap(find.byKey(const Key('introduction_begin')));
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byKey(const Key('introduction_next')));
      await tester.pumpAndSettle();
    }
    expect(find.text('Done'), findsOneWidget);
    await tester.tap(find.byKey(const Key('introduction_finish')));
    await tester.pumpAndSettle();

    expect(find.byType(IntroductionView), findsNothing);
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  // Round 8, decision 9: the line about what the person does is no longer asked in the introduction at
  // all (a later task asks it in a hint); the replay has no field, as before.
  testWidgets('the replay has no field for the line about the work on any step', (tester) async {
    await pumpSettingsScreen(tester, height: tall);
    await tester.tap(find.byKey(const Key('settings_introduction_link')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('introduction_begin')));
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      expect(find.byKey(const Key('introduction_work_field')), findsNothing, reason: 'step ${i + 1}');
      expect(find.text('What do you do? (optional)'), findsNothing, reason: 'step ${i + 1}');
      expect(find.byType(TextField), findsNothing, reason: 'step ${i + 1}');
      if (i < 4) {
        await tester.tap(find.byKey(const Key('introduction_next')));
        await tester.pumpAndSettle();
      }
    }
  });
}
