import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/notices/application/notice_log.dart';
import 'package:eudaemonia/features/notices/application/notice_log_store.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';
import 'package:eudaemonia/features/notices/presentation/notice_texts.dart';

import 'notice_test_support.dart';

class _QuietLogger extends AppLogger {
  @override
  Future<void> info(String message) async {}

  @override
  Future<void> warning(String message) async {}

  @override
  Future<void> error(String message, {dynamic error, StackTrace? stackTrace}) async {}
}

// Round 8, decision 5: the stored messages (a rewrite that failed, a run that failed) and what the
// user did to the messages the app derives (dismissed, seen).
void main() {
  late InMemoryNoticeLogStore store;
  late ProviderContainer container;

  ProviderContainer makeContainer([InMemoryNoticeLogStore? use]) {
    store = use ?? store;
    final c = ProviderContainer(overrides: [
      noticeLogStoreProvider.overrideWithValue(store),
      appLoggerProvider.overrideWithValue(_QuietLogger()),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  /// The log, loaded from the store.
  Future<NoticeLogNotifier> log() async {
    final notifier = container.read(noticeLogProvider.notifier);
    await notifier.ready;
    return notifier;
  }

  NoticeLogState state() => container.read(noticeLogProvider);

  setUp(() {
    store = InMemoryNoticeLogStore();
    container = makeContainer();
  });

  group('stored messages', () {
    test('starts empty', () async {
      await log();
      expect(state().events, isEmpty);
      expect(state().dismissedThoughts, isEmpty);
      expect(state().dismissedRecordings, 0);
    });

    test('adds a failed rewrite and keeps it across a restart', () async {
      final notifier = await log();
      notifier.add(rewriteNotice('c1'));
      await notifier.written;

      expect(state().events.map((e) => e.id), ['rewrite:c1']);
      expect(store.stored, isNotNull);

      final again = makeContainer(store);
      final reloaded = again.read(noticeLogProvider.notifier);
      await reloaded.ready;
      expect(again.read(noticeLogProvider).events, [rewriteNotice('c1')]);
    });

    test('a message stored with #S-01 before TASK-163 is kept as stored and read as #N-01', () async {
      final old = jsonEncode({
        'events': [
          {
            'kind': 'rewriteFailed',
            'time': DateTime(2026, 12, 12, 10).millisecondsSinceEpoch,
            'seen': false,
            'clusterId': 'c1',
            'label': '#S-01',
            'styleId': 'journal',
            'styleLabel': 'Journal entry',
            'rewrite': 'styleChange',
          },
        ],
      });
      final reloaded = makeContainer(InMemoryNoticeLogStore(old));
      await reloaded.read(noticeLogProvider.notifier).ready;

      final message = reloaded.read(noticeLogProvider).events.single;
      expect(message.label, '#S-01', reason: 'the log is not rewritten on load');
      expect(describeNotice(message), '#N-01 could not be rewritten as Journal entry. It is unchanged.');
    });

    test('one message per note: a newer failure replaces the older one', () async {
      final notifier = await log();
      notifier.add(rewriteNotice('c1', styleLabel: 'Journal entry', time: DateTime(2026, 12, 12, 9)));
      notifier.add(rewriteNotice('c2'));
      notifier.add(rewriteNotice('c1',
          styleId: 'concise', styleLabel: 'Concise', kind: RewriteFailureKind.again, time: DateTime(2026, 12, 12, 11)));

      final c1 = state().events.where((e) => e.clusterId == 'c1').toList();
      expect(c1, hasLength(1));
      expect(c1.single.styleId, 'concise');
      expect(c1.single.rewrite, RewriteFailureKind.again);
      expect(state().events, hasLength(2));
    });

    test('a failed run is one message: a second failure replaces the first', () async {
      final notifier = await log();
      notifier.add(AppNotice.runFailed(time: DateTime(2026, 12, 12, 9)));
      notifier.add(AppNotice.runFailed(time: DateTime(2026, 12, 12, 10)));

      expect(state().events, hasLength(1));
      expect(state().events.single.time, DateTime(2026, 12, 12, 10));
    });

    test('keeps at most 20 messages and drops the oldest', () async {
      final notifier = await log();
      for (var i = 0; i < 25; i++) {
        notifier.add(rewriteNotice('c$i', time: DateTime(2026, 12, 12, 8).add(Duration(minutes: i))));
      }

      expect(state().events, hasLength(20));
      expect(state().events.first.clusterId, 'c5');
      expect(state().events.last.clusterId, 'c24');
      await notifier.written;
      expect((jsonDecode(store.stored!) as Map)['events'] as List, hasLength(20));
    });

    test('a stored message is not a derived one', () async {
      final notifier = await log();
      expect(() => notifier.add(AppNotice.unreadNotes(2)), throwsArgumentError);
      expect(() => notifier.add(AppNotice.failedRecordings(2)), throwsArgumentError);
    });

    test('resolving a rewrite removes that note\'s message only', () async {
      final notifier = await log();
      notifier.add(rewriteNotice('c1'));
      notifier.add(rewriteNotice('c2'));
      notifier.add(AppNotice.runFailed(time: DateTime(2026, 12, 12, 10)));

      notifier.resolveRewrite('c1');

      expect(state().events.map((e) => e.id), ['rewrite:c2', 'run']);
    });

    test('resolving the run removes the failed-run message only', () async {
      final notifier = await log();
      notifier.add(rewriteNotice('c1'));
      notifier.add(AppNotice.runFailed(time: DateTime(2026, 12, 12, 10)));

      notifier.resolveRun();

      expect(state().events.map((e) => e.id), ['rewrite:c1']);
    });

    test('resolving what is not there changes and writes nothing', () async {
      final notifier = await log();
      notifier.add(rewriteNotice('c1'));
      await notifier.written;
      final saves = store.saves;

      notifier.resolveRewrite('nobody');
      notifier.resolveRun();
      notifier.markSeen(const []);
      await notifier.written;

      expect(store.saves, saves);
    });

    test('dismissing a stored message removes it', () async {
      final notifier = await log();
      notifier.add(rewriteNotice('c1'));
      notifier.add(AppNotice.runFailed(time: DateTime(2026, 12, 12, 10)));

      notifier.dismiss(rewriteNotice('c1'));
      expect(state().events.map((e) => e.id), ['run']);
      notifier.dismiss(AppNotice.runFailed(time: DateTime(2026, 12, 12, 10)));
      expect(state().events, isEmpty);
    });

    test('opening the list marks the stored messages seen', () async {
      final notifier = await log();
      notifier.add(rewriteNotice('c1'));
      notifier.add(rewriteNotice('c2'));
      expect(state().events.every((e) => !e.seen), isTrue);

      notifier.markSeen(state().events);

      expect(state().events.every((e) => e.seen), isTrue);
    });

    test('a message added after the list was opened is not seen', () async {
      final notifier = await log();
      notifier.add(rewriteNotice('c1'));
      notifier.markSeen(state().events);
      notifier.add(rewriteNotice('c2'));

      expect(state().events.firstWhere((e) => e.clusterId == 'c1').seen, isTrue);
      expect(state().events.firstWhere((e) => e.clusterId == 'c2').seen, isFalse);
    });
  });

  group('what the user did to derived messages', () {
    test('dismissing the failed thoughts remembers which thoughts they were', () async {
      final notifier = await log();

      notifier.dismiss(AppNotice.failedThoughts({4, 9}));

      expect(state().dismissedThoughts, {4, 9});
    });

    test('dismissing the failed recordings remembers how many there were', () async {
      final notifier = await log();

      notifier.dismiss(AppNotice.failedRecordings(3));

      expect(state().dismissedRecordings, 3);
    });

    test('dismissing unread notes changes nothing: information cannot be dismissed', () async {
      final notifier = await log();
      await notifier.written;
      final saves = store.saves;

      notifier.dismiss(AppNotice.unreadNotes(3));
      await notifier.written;

      expect(store.saves, saves);
    });

    test('opening the list marks the failed thoughts and recordings it showed as seen', () async {
      final notifier = await log();

      notifier.markSeen([AppNotice.failedThoughts({4, 9}), AppNotice.failedRecordings(2), AppNotice.unreadNotes(1)]);

      expect(state().seenThoughts, {4, 9});
      expect(state().seenRecordings, 2);
    });

    test('thoughts that no longer fail are forgotten, so that failing again is news', () async {
      final notifier = await log();
      notifier.dismiss(AppNotice.failedThoughts({4, 9}));
      notifier.markSeen([AppNotice.failedThoughts({4, 9})]);

      notifier.forgetResolvedThoughts({9, 12});

      expect(state().dismissedThoughts, {9});
      expect(state().seenThoughts, {9});
    });

    test('recordings that no longer fail are forgotten down to the count that still does', () async {
      final notifier = await log();
      notifier.dismiss(AppNotice.failedRecordings(3));
      notifier.markSeen([AppNotice.failedRecordings(3)]);

      notifier.forgetResolvedRecordings(1);

      expect(state().dismissedRecordings, 1);
      expect(state().seenRecordings, 1);
    });

    test('the dismissals survive a restart', () async {
      final notifier = await log();
      notifier.dismiss(AppNotice.failedThoughts({4, 9}));
      notifier.dismiss(AppNotice.failedRecordings(2));
      notifier.markSeen([AppNotice.failedThoughts({4, 9}), AppNotice.failedRecordings(2)]);
      await notifier.written;

      final again = makeContainer(store);
      await again.read(noticeLogProvider.notifier).ready;

      final restored = again.read(noticeLogProvider);
      expect(restored.dismissedThoughts, {4, 9});
      expect(restored.dismissedRecordings, 2);
      expect(restored.seenThoughts, {4, 9});
      expect(restored.seenRecordings, 2);
    });
  });

  group('unreadable or failing storage', () {
    for (final content in [
      'not json at all',
      '[]',
      '"text"',
      '{"events": "no"}',
      '{"events": [1, "a", null, {"kind": "rewriteFailed"}]}',
      '{"thoughts": {"dismissed": "x"}, "recordings": 5}',
      '',
    ]) {
      test('content ${jsonEncode(content)} gives an empty log and no error', () async {
        store = InMemoryNoticeLogStore(content);
        container = makeContainer(store);

        await log();

        expect(state().events, isEmpty);
        expect(state().dismissedThoughts, isEmpty);
        expect(state().dismissedRecordings, 0);
      });
    }

    test('a good message next to a broken one is kept', () async {
      final notifier = await log();
      notifier.add(rewriteNotice('c1'));
      await notifier.written;
      final good = (jsonDecode(store.stored!) as Map)['events'] as List;
      store = InMemoryNoticeLogStore(jsonEncode({'events': [...good, {'kind': 'rewriteFailed'}, 7]}));
      container = makeContainer(store);

      await log();

      expect(state().events.map((e) => e.id), ['rewrite:c1']);
    });

    test('a store that cannot be read gives an empty log and no error', () async {
      store = InMemoryNoticeLogStore()..failLoad = true;
      container = makeContainer(store);

      await log();

      expect(state().events, isEmpty);
    });

    test('a store that cannot be written keeps the message in memory and throws nothing', () async {
      store.failSave = true;
      final notifier = await log();

      notifier.add(rewriteNotice('c1'));
      await notifier.written;

      expect(state().events, hasLength(1));
    });

    test('a message added before the stored ones were read is kept beside them', () async {
      final first = InMemoryNoticeLogStore();
      final seed = makeContainer(first);
      final seeding = seed.read(noticeLogProvider.notifier);
      await seeding.ready;
      seeding.add(rewriteNotice('old', time: DateTime(2026, 12, 11, 9)));
      await seeding.written;

      container = makeContainer(first);
      final notifier = container.read(noticeLogProvider.notifier);
      notifier.add(rewriteNotice('new', time: DateTime(2026, 12, 12, 9)));
      await notifier.ready;

      expect(state().events.map((e) => e.clusterId).toSet(), {'old', 'new'});
    });
  });
}
