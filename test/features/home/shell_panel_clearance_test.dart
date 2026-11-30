import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/home/presentation/shell_action_bar.dart';

import 'shell_test_harness.dart';

/// Round 6, decision 4: the panels of both tabs (Synthesis folders, Capture view) end above the
/// floating row of bubbles, so nothing they hold is covered by it. Real shell at 360 x 640.
void main() {
  setUp(mockShellChannels);
  tearDown(unmockShellChannels);

  final shell = ShellHarness();
  final actionBar = find.byType(ShellActionBar);

  Future<void> pumpAt640(WidgetTester tester, {int initialIndex = 0, int folders = 1}) async {
    await shell.pump(tester, initialIndex: initialIndex, clusters: [
      for (var i = 0; i < folders; i++) shellTestCluster(i + 1).copyWith(folder: 'Folder ${i + 1}'),
    ]);
    tester.view.physicalSize = const Size(360, 640);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('Synthesis: Manage folders and the + sit above the bubble row', (tester) async {
    await pumpAt640(tester, initialIndex: 1, folders: 3);
    await tester.tap(find.byKey(const Key('synthesis_folder_button')));
    await tester.pumpAndSettle();

    final bar = tester.getRect(actionBar);
    final manage = tester.getRect(find.byKey(const Key('manage_folders_link')));
    final add = tester.getRect(find.byKey(const Key('folder_panel_add')));
    expect(manage.overlaps(bar), isFalse, reason: 'Manage folders $manage vs bubbles $bar');
    expect(add.overlaps(bar), isFalse, reason: '+ $add vs bubbles $bar');
    expect(tester.getRect(find.text('Manage folders')).bottom, lessThanOrEqualTo(bar.top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Synthesis: with many folders the list still scrolls, between the chips and the footer', (tester) async {
    await pumpAt640(tester, initialIndex: 1, folders: 30);
    await tester.tap(find.byKey(const Key('synthesis_folder_button')));
    await tester.pumpAndSettle();

    final bar = tester.getRect(actionBar);
    final first = find.byKey(const Key('folder_panel_row_Folder 1'));
    final last = find.byKey(const Key('folder_panel_row_Folder 30'));
    final firstTop = tester.getRect(first).top;
    expect(last, findsNothing, reason: 'the last folder is not built or visible yet');

    await tester.drag(first, const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(last, findsOneWidget);
    expect(tester.getRect(last).bottom, lessThanOrEqualTo(tester.getRect(find.byKey(const Key('manage_folders_link'))).top));
    expect(tester.getRect(find.byKey(const Key('manage_folders_link'))).overlaps(bar), isFalse);
    expect(firstTop, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Capture: the last rows of the view panel can be scrolled clear of the bubble row', (tester) async {
    await pumpAt640(tester);
    await tester.tap(find.byKey(const Key('capture_view_title')));
    await tester.pumpAndSettle();

    final bar = tester.getRect(actionBar);
    final failed = find.byKey(const Key('capture_view_status_failed'));
    final list = find.descendant(of: find.byKey(const Key('capture_view_panel')), matching: find.byType(ListView));
    await tester.drag(list, const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(tester.getRect(failed).overlaps(bar), isFalse, reason: 'Failed ${tester.getRect(failed)} vs bubbles $bar');
    expect(tester.getRect(failed).bottom, lessThanOrEqualTo(bar.top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('with a bottom system inset the panel still ends above the bubble row', (tester) async {
    tester.view.padding = const FakeViewPadding(bottom: 24);
    tester.view.viewPadding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    await pumpAt640(tester, initialIndex: 1, folders: 3);
    await tester.tap(find.byKey(const Key('synthesis_folder_button')));
    await tester.pumpAndSettle();

    final bar = tester.getRect(actionBar);
    expect(640 - bar.top, closeTo(shellActionBarClearance + 24, 0.01));
    final manage = tester.getRect(find.byKey(const Key('manage_folders_link')));
    expect(manage.overlaps(bar), isFalse);
    expect(manage.bottom, lessThanOrEqualTo(bar.top));
  });

  testWidgets('the clearance is the bubble row plus its float margin, plus the bottom safe area', (tester) async {
    await pumpAt640(tester);
    final bar = tester.getRect(actionBar);
    expect(640 - bar.top, closeTo(shellActionBarClearance, 0.01));
    expect(bar.height, closeTo(shellActionBarHeight, 0.01));
  });
}
