import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';
import 'package:eudaemonia/features/notices/presentation/notice_list.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

import 'notice_test_support.dart';

// Round 8, decision 5: the rows of the list of messages: a dot, the text, one action, and a `×` on the
// failures. A pure widget: what is tapped goes out through callbacks.
void main() {
  final failedThoughts = AppNotice.failedThoughts({1, 2});
  final rewrite = rewriteNotice('c1');
  final run = AppNotice.runFailed(time: DateTime(2026, 12, 12, 10));
  final unread = AppNotice.unreadNotes(3);

  Future<void> pump(
    WidgetTester tester,
    List<AppNotice> notices, {
    ValueChanged<AppNotice>? onAction,
    ValueChanged<AppNotice>? onDismiss,
    double textScale = 1.0,
    Size size = const Size(360, 640),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: NoticeList(notices: notices, onAction: onAction ?? (_) {}, onDismiss: onDismiss ?? (_) {}),
          ),
        ),
      ),
    ));
  }

  testWidgets('one row per message with its text and its action', (tester) async {
    await pump(tester, [failedThoughts, rewrite, run, unread]);

    expect(find.text('2 thoughts could not be written into notes.'), findsOneWidget);
    // TASK-163 (the user, 2026-12-14): a note's label reads #N-NN and the older words are gone.
    expect(find.text('#N-01 could not be rewritten as Journal entry. It is unchanged.'), findsOneWidget);
    expect(find.text('Synthesis stopped before it finished. What was waiting is still waiting.'), findsOneWidget);
    expect(find.text('3 notes you have not read yet.'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('notice_row_failedThoughts')), matching: find.text('View')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('notice_row_rewrite:c1')), matching: find.text('Try again')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('notice_row_run')), matching: find.text('Try again')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('notice_row_unreadNotes')), matching: find.text('View')), findsOneWidget);
  });

  testWidgets('a message stored before the label changed (#S-01) is shown with #N-01 (TASK-163)', (tester) async {
    await pump(tester, [rewriteNotice('c1', label: '#S-01'), rewriteNotice('c2', label: '#S-02 · 23/11', kind: RewriteFailureKind.again)]);

    expect(find.text('#N-01 could not be rewritten as Journal entry. It is unchanged.'), findsOneWidget);
    expect(find.text('#N-02 · 23/11 could not be written again. It is unchanged.'), findsOneWidget);
    expect(find.textContaining('#S-'), findsNothing);
  });

  testWidgets('a failure has a red dot and a dismiss button; information has the unread dot and none', (tester) async {
    await pump(tester, [failedThoughts, unread]);

    Color dot(String id) =>
        (tester.widget<Container>(find.byKey(Key('notice_dot_$id'))).decoration! as BoxDecoration).color!;
    expect(dot('failedThoughts'), AppColors.accentError);
    expect(dot('unreadNotes'), AppColors.unreadDot);
    expect(find.byKey(const Key('notice_dismiss_failedThoughts')), findsOneWidget);
    expect(find.byKey(const Key('notice_dismiss_unreadNotes')), findsNothing);
  });

  testWidgets('the action and the dismiss button hand the message to their callbacks', (tester) async {
    final acted = <String>[];
    final dismissed = <String>[];
    await pump(tester, [failedThoughts, rewrite, unread],
        onAction: (n) => acted.add(n.id), onDismiss: (n) => dismissed.add(n.id));

    await tester.tap(find.byKey(const Key('notice_action_rewrite:c1')));
    await tester.tap(find.byKey(const Key('notice_action_unreadNotes')));
    await tester.tap(find.byKey(const Key('notice_dismiss_failedThoughts')));

    expect(acted, ['rewrite:c1', 'unreadNotes']);
    expect(dismissed, ['failedThoughts']);
  });

  testWidgets('the action is a compact button of about 32 dp, left-aligned under the text', (tester) async {
    await pump(tester, [failedThoughts]);

    final text = tester.getRect(find.text('2 thoughts could not be written into notes.'));
    final action = tester.getRect(find.byKey(const Key('notice_action_failedThoughts')));
    expect(action.height, 32);
    expect(action.left, closeTo(text.left, 0.5), reason: 'under the text, not under the dot');
    expect(action.top, greaterThanOrEqualTo(text.bottom - 0.5));
    expect(action.top - text.bottom, lessThan(6), reason: 'directly under the text');
  });

  testWidgets('the × sits at the right end of the row, on the first line, in a 44 dp box', (tester) async {
    await pump(tester, [failedThoughts]);

    final row = tester.getRect(find.byKey(const Key('notice_row_failedThoughts')));
    final dismiss = tester.getRect(find.byKey(const Key('notice_dismiss_failedThoughts')));
    final text = tester.getRect(find.text('2 thoughts could not be written into notes.'));
    expect(dismiss.size, const Size(44, 44));
    // The row's 1 dp border is outside it.
    expect(dismiss.right, closeTo(row.right - 1, 0.5));
    expect(dismiss.top, closeTo(row.top + 1, 0.5));
    expect(text.right, lessThanOrEqualTo(dismiss.left), reason: 'the text never runs under the ×');
  });

  testWidgets('the touch target of the action is at least 44 dp high although it is drawn 32 dp high', (tester) async {
    final acted = <String>[];
    await pump(tester, [rewrite], onAction: (n) => acted.add(n.id));
    final action = tester.getRect(find.byKey(const Key('notice_action_rewrite:c1')));
    expect(action.height, 32);

    // 6 dp above its top and 4 dp below its bottom, still on it; 12 dp above is the text.
    await tester.tapAt(Offset(action.left + 10, action.top - 6));
    await tester.tapAt(Offset(action.left + 10, action.bottom + 3));
    expect(acted, ['rewrite:c1', 'rewrite:c1']);

    acted.clear();
    await tester.tapAt(Offset(action.left + 10, action.top - 20));
    expect(acted, isEmpty, reason: 'the text above it is not a button');
  });

  testWidgets('a note too long for a short summary has its text and its ×, and no action', (tester) async {
    final tooLong = rewriteNotice('c9', label: '#S-09', kind: RewriteFailureKind.tooLong);
    final dismissed = <String>[];
    await pump(tester, [tooLong], onDismiss: (n) => dismissed.add(n.id));

    expect(find.text('#N-09: This note is too long for a short summary. It is unchanged.'), findsOneWidget);
    expect(find.byKey(const Key('notice_action_rewrite:c9')), findsNothing);
    expect(find.text('Try again'), findsNothing);
    await tester.tap(find.byKey(const Key('notice_dismiss_rewrite:c9')));
    expect(dismissed, ['rewrite:c9']);
  });

  testWidgets('five messages with long labels fit 360 dp at text scale 1.0 and 1.3 without overflow', (tester) async {
    final five = [
      AppNotice.failedThoughts({for (var i = 0; i < 128; i++) i}),
      AppNotice.failedRecordings(112),
      rewriteNotice('c1', label: '#S-12 · 23/11', styleLabel: 'A rather long style label'),
      rewriteNotice('c2', label: '#S-13 · 23/11', kind: RewriteFailureKind.tooLong),
      AppNotice.runFailed(time: DateTime(2026, 12, 12, 10)),
    ];
    for (final scale in [1.0, 1.3]) {
      await pump(tester, five, textScale: scale);
      expect(tester.takeException(), isNull, reason: 'scale $scale');
      final width = tester.getSize(find.byType(NoticeList)).width;
      expect(width, lessThanOrEqualTo(360));
      for (final n in five) {
        final row = tester.getRect(find.byKey(Key('notice_row_${n.id}')));
        expect(row.right, lessThanOrEqualTo(360), reason: '${n.id} at $scale');
      }
    }
  });
}
