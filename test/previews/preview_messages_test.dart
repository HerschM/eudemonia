import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eudaemonia/features/notices/application/notice_log.dart';
import 'package:eudaemonia/features/notices/application/notice_log_store.dart';
import 'package:eudaemonia/features/notices/application/notices.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';
import '../../previews/preview_entries.dart';
import '../../previews/preview_stores.dart';
import '../../previews/preview_world.dart';
import 'preview_test_harness.dart';

/// The preview of the list of messages (Round 8, decision 5): the status chip with its red dot and
/// the sheet with one message of each kind, on the production widgets and the mock data. Reached the
/// way a user reaches it: a tap on the chip of the app entry.
void main() {
  setUpAll(loadPhoneFonts);

  final dot = find.byKey(const Key('top_ai_pipeline_message_dot'));

  group('the app entry', () {
    testWidgets('shows the red dot, and the sheet lists one message of each kind', (tester) async {
      await pumpPreview(tester);
      expect(dot, findsOneWidget);

      await tester.tap(find.byKey(const Key('top_ai_pipeline_pill')));
      await settle(tester, const Duration(milliseconds: 700));

      expect(find.text('Messages'), findsOneWidget);
      for (final id in ['failedThoughts', 'failedRecordings', 'unreadNotes', 'run']) {
        expect(find.byKey(Key('notice_row_$id')), findsOneWidget, reason: id);
      }
      expect(find.byKey(const Key('notice_row_rewrite:n22')), findsOneWidget);
      expect(find.text('1 thought could not be written into a note.'), findsOneWidget);
      expect(find.text('1 recording could not be transcribed.'), findsOneWidget);
      expect(find.textContaining('could not be rewritten as Journal entry. It is unchanged.'), findsOneWidget);
      expect(find.text('Synthesis stopped before it finished. What was waiting is still waiting.'), findsOneWidget);
      expect(find.textContaining('you have not read yet.'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('close_pipeline_hud_button')));
      await settle(tester, const Duration(milliseconds: 600));
      expect(dot, findsNothing, reason: 'the sheet was opened: every failure is seen');
      await leavePreview(tester);
    });

    testWidgets('five messages take no more than 360 dp, less than half of a 360 x 780 screen (phone font)', (tester) async {
      await pumpPreview(tester, size: const Size(360, 780));

      await tester.tap(find.byKey(const Key('top_ai_pipeline_pill')));
      await settle(tester, const Duration(milliseconds: 700));

      final ids = ['rewrite:n22', 'run', 'failedThoughts', 'failedRecordings', 'unreadNotes'];
      final rows = [for (final id in ids) tester.getRect(find.byKey(Key('notice_row_$id')))];
      final top = rows.map((r) => r.top).reduce((a, b) => a < b ? a : b);
      final bottom = rows.map((r) => r.bottom).reduce((a, b) => a > b ? a : b);
      final span = bottom - top;
      expect(span, lessThanOrEqualTo(360));
      expect(span, lessThan(780 / 2));
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('the sheet scrolls on a 360 x 640 phone', (tester) async {
      await pumpPreview(tester, size: const Size(360, 640));

      await tester.tap(find.byKey(const Key('top_ai_pipeline_pill')));
      await settle(tester, const Duration(milliseconds: 700));
      // The last line of the sheet is below the screen until the sheet is scrolled.
      expect(tester.getTopLeft(find.byKey(const Key('hud_memory_telemetry'))).dy, greaterThan(640));
      await tester.scrollUntilVisible(find.byKey(const Key('hud_memory_telemetry')), 80, scrollable: find.byType(Scrollable).last);
      expect(find.byKey(const Key('hud_memory_telemetry')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('a fresh install has no message and no dot', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.firstLaunchId);

      expect(dot, findsNothing);
      await leavePreview(tester);
    });
  });

  group('the world', () {
    test('keeps the messages in memory: shared preferences stay empty, whatever the user does with them', () async {
      SharedPreferences.setMockInitialValues({});
      final container = await PreviewWorld.create(PreviewWorldSpec.populated());
      addTearDown(container.dispose);
      expect(container.read(noticeLogStoreProvider), isA<PreviewNoticeLogStore>());
      await container.read(noticeLogProvider.notifier).ready;
      container.listen(noticesProvider, (_, _) {});

      final log = container.read(noticeLogProvider.notifier);
      log.dismiss(container.read(noticesProvider).firstWhere((n) => n.kind == NoticeKind.runFailed));
      log.markSeen(container.read(noticesProvider));
      await log.written;

      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    });

    test('a world with no data starts with no stored message', () async {
      final container = await PreviewWorld.create(PreviewWorldSpec.firstLaunch);
      addTearDown(container.dispose);

      await container.read(noticeLogProvider.notifier).ready;

      expect(container.read(noticeLogProvider).events, isEmpty);
    });
  });
}
