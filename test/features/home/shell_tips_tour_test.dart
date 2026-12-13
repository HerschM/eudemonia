import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/hints/application/tips_tour.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/home/application/shell_state.dart';

import 'shell_test_harness.dart';

// TASK-157 (user decision 2026-12-13): the tips are a guided tour. The shell brings the tab of the tip's
// screen to the front, in the app and not only in the shell's state, and the user changing tabs ends the tour.
void main() {
  setUp(mockShellChannels);
  tearDown(unmockShellChannels);

  final shell = ShellHarness();

  TabController tabs(WidgetTester tester) => tester.widget<TabBar>(find.byType(TabBar)).controller!;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('a tip of Synthesis brings the Synthesis tab to the front from Capture', (tester) async {
    await shell.pump(tester, initialIndex: 0);
    expect(tabs(tester).index, 0);

    shell.container.read(tipsTourProvider.notifier).start(Hint.firstNote);
    await settle(tester);

    expect(tabs(tester).index, 1, reason: 'the TabBarView follows, not only the provider');
    expect(shell.container.read(selectedShellTabProvider), ShellTab.synthesis);
    expect(shell.container.read(tipsTourProvider), Hint.firstNote, reason: 'the move is the tour\'s own: it goes on');
    await unmount(tester);
  });

  testWidgets('a tip of Capture brings the Capture tab back from Synthesis', (tester) async {
    await shell.pump(tester, initialIndex: 1);
    shell.container.read(tipsTourProvider.notifier).start(Hint.firstThought);
    await settle(tester);

    expect(tabs(tester).index, 0);
    expect(shell.container.read(tipsTourProvider), Hint.firstThought);
    await unmount(tester);
  });

  testWidgets('Next from the last tip of Capture crosses to the Synthesis tab, and the tour goes on', (tester) async {
    await shell.pump(tester, initialIndex: 0);
    final tour = shell.container.read(tipsTourProvider.notifier);
    tour.start(Hint.appWasClosed);
    await settle(tester);
    expect(tabs(tester).index, 0);

    tour.next();
    await settle(tester);
    expect(shell.container.read(tipsTourProvider), Hint.automaticSynthesis);
    expect(tabs(tester).index, 1);
    await unmount(tester);
  });

  testWidgets('the user tapping the other tab ends the tour', (tester) async {
    await shell.pump(tester, initialIndex: 0);
    shell.container.read(tipsTourProvider.notifier).start(Hint.firstNote);
    await settle(tester);
    expect(shell.container.read(tipsTourProvider), Hint.firstNote);

    // TASK-160 (the user, 2026-12-13, point 3): the screens are named Thoughts and Notes.
    await tester.tap(find.descendant(of: find.byType(TabBar), matching: find.textContaining('Thoughts')));
    await settle(tester);

    expect(tabs(tester).index, 0);
    expect(shell.container.read(tipsTourProvider), isNull);
    await unmount(tester);
  });

  testWidgets('swiping to the other tab ends the tour', (tester) async {
    await shell.pump(tester, initialIndex: 0);
    shell.container.read(tipsTourProvider.notifier).start(Hint.firstThought);
    await settle(tester);

    await tester.fling(find.byType(TabBarView), const Offset(-300, 0), 1000);
    await settle(tester);

    expect(tabs(tester).index, 1);
    expect(shell.container.read(tipsTourProvider), isNull);
    await unmount(tester);
  });

  testWidgets('a tip of the tab already in front changes no tab', (tester) async {
    await shell.pump(tester, initialIndex: 0);
    shell.container.read(tipsTourProvider.notifier).start(Hint.firstThought);
    await settle(tester);
    expect(tabs(tester).index, 0);
    expect(shell.container.read(tipsTourProvider), Hint.firstThought);
    await unmount(tester);
  });
}
