import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/notices/application/notice_log.dart';
import 'package:eudaemonia/features/notices/application/notice_log_store.dart';
import 'package:eudaemonia/features/notices/application/notices.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';
import 'package:eudaemonia/features/synthesis/application/failed_synthesis_thoughts.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';

import 'notice_test_support.dart';

class _QuietLogger extends AppLogger {
  @override
  Future<void> info(String message) async {}

  @override
  Future<void> warning(String message) async {}

  @override
  Future<void> error(String message, {dynamic error, StackTrace? stackTrace}) async {}
}

// Round 8, decision 5: the messages the app lists, derived from its state and its stored events.
void main() {
  List<AppNotice> compose({
    NoticeLogState log = NoticeLogState.empty,
    Set<int> failedThoughts = const {},
    int failedRecordings = 0,
    int unreadNotes = 0,
  }) =>
      composeNotices(
        log: log,
        failedThoughtIds: failedThoughts,
        failedRecordings: failedRecordings,
        unreadNotes: unreadNotes,
      );

  group('the messages derived from the state', () {
    test('nothing wrong and nothing unread: no message', () {
      expect(compose(), isEmpty);
    });

    test('failed thoughts: one message with how many, unseen', () {
      final notices = compose(failedThoughts: {3, 5});

      expect(notices.single.kind, NoticeKind.failedThoughts);
      expect(notices.single.count, 2);
      expect(notices.single.thoughtIds, {3, 5});
      expect(notices.single.isFailure, isTrue);
      expect(notices.single.seen, isFalse);
    });

    test('dismissed for the same thoughts: gone; one thought that was not among them fails: back, counting all', () {
      const dismissed = NoticeLogState(dismissedThoughts: {3, 5});

      expect(compose(log: dismissed, failedThoughts: {3, 5}), isEmpty);
      expect(compose(log: dismissed, failedThoughts: {3}), isEmpty, reason: 'fewer failed than dismissed');
      final back = compose(log: dismissed, failedThoughts: {3, 5, 8});
      expect(back.single.kind, NoticeKind.failedThoughts);
      expect(back.single.count, 3, reason: 'it counts every thought failed now');
    });

    test('no thought failed: the message goes by itself, dismissed or not', () {
      expect(compose(log: const NoticeLogState(dismissedThoughts: {3}), failedThoughts: {}), isEmpty);
      expect(compose(failedThoughts: {}), isEmpty);
    });

    test('failed thoughts are seen only when every one of them was on the list the user opened', () {
      const opened = NoticeLogState(seenThoughts: {3, 5});

      expect(compose(log: opened, failedThoughts: {3, 5}).single.seen, isTrue);
      expect(compose(log: opened, failedThoughts: {3}).single.seen, isTrue);
      expect(compose(log: opened, failedThoughts: {3, 5, 8}).single.seen, isFalse, reason: 'a new one failed');
    });

    test('failed recordings: one message with how many; dismissed by count, back when the count rises', () {
      expect(compose(failedRecordings: 2).single.kind, NoticeKind.failedRecordings);
      expect(compose(failedRecordings: 2).single.count, 2);
      const dismissed = NoticeLogState(dismissedRecordings: 2);
      expect(compose(log: dismissed, failedRecordings: 2), isEmpty);
      expect(compose(log: dismissed, failedRecordings: 1), isEmpty);
      expect(compose(log: dismissed, failedRecordings: 3).single.count, 3);
      expect(compose(log: dismissed, failedRecordings: 0), isEmpty);
    });

    test('failed recordings are seen while their count is at most the one the user saw', () {
      const opened = NoticeLogState(seenRecordings: 2);

      expect(compose(log: opened, failedRecordings: 2).single.seen, isTrue);
      expect(compose(log: opened, failedRecordings: 3).single.seen, isFalse);
    });

    test('unread notes: information, never a failure, never dismissed, nothing to see', () {
      final notices = compose(
        log: const NoticeLogState(dismissedThoughts: {1}, dismissedRecordings: 9),
        unreadNotes: 4,
      );

      expect(notices.single.kind, NoticeKind.unreadNotes);
      expect(notices.single.count, 4);
      expect(notices.single.isFailure, isFalse);
      expect(notices.single.canDismiss, isFalse);
      expect(notices.single.seen, isTrue);
    });
  });

  group('the stored messages', () {
    test('a failed rewrite and a failed run are listed as stored', () {
      final run = AppNotice.runFailed(time: DateTime(2026, 12, 12, 9));
      final notices = compose(log: NoticeLogState(events: [rewriteNotice('c1'), run]));

      expect(notices, containsAll([rewriteNotice('c1'), run]));
    });
  });

  group('the order', () {
    test('failures first, the stored ones newest first, then the derived ones, then information', () {
      final older = rewriteNotice('c1', time: DateTime(2026, 12, 12, 8));
      final newer = rewriteNotice('c2', time: DateTime(2026, 12, 12, 11));
      final run = AppNotice.runFailed(time: DateTime(2026, 12, 12, 10));

      final notices = compose(
        log: NoticeLogState(events: [older, run, newer]),
        failedThoughts: {1},
        failedRecordings: 1,
        unreadNotes: 2,
      );

      expect(notices.map((n) => n.id), [
        'rewrite:c2',
        'run',
        'rewrite:c1',
        'failedThoughts',
        'failedRecordings',
        'unreadNotes',
      ]);
      expect(notices.map((n) => n.isFailure), [true, true, true, true, true, false]);
    });
  });

  group('the providers', () {
    late NotesRepository repo;
    late InMemoryNoticeLogStore store;
    late ProviderContainer container;

    SynthesisCluster note(String id, {bool unread = false}) => SynthesisCluster(
          clusterId: id,
          sequenceNumber: '#S-01',
          folder: 'Work',
          synthesizedContent: 'Note $id',
          sessionStart: DateTime(2026, 12, 12, 9),
          sessionEnd: DateTime(2026, 12, 12, 9),
          sessionDuration: Duration.zero,
          originNotes: const [],
          isUnread: unread,
        );

    Future<void> setUpWorld({List<SynthesisCluster> notes = const []}) async {
      repo = NotesRepository();
      store = InMemoryNoticeLogStore();
      container = ProviderContainer(overrides: [
        notesRepositoryProvider.overrideWithValue(repo),
        noticeLogStoreProvider.overrideWithValue(store),
        appLoggerProvider.overrideWithValue(_QuietLogger()),
        synthesisRepositoryProvider.overrideWith(() => SynthesisRepository(notes)),
      ]);
      addTearDown(container.dispose);
      container.listen(noticesProvider, (_, _) {});
      await container.read(noticeLogProvider.notifier).ready;
    }

    Future<Note> failedThought(String text) async {
      final n = Note(rawText: text, correctedText: text, state: ThoughtState.processed, failureReason: synthesisFailureReply);
      await repo.saveNote(n);
      // The in-memory repository does not tell the app that thoughts changed; the real one does.
      container.read(notesRevisionProvider.notifier).bump();
      return n;
    }

    Future<void> settle() async {
      await container.pump();
      await Future<void>.delayed(Duration.zero);
      await container.pump();
    }

    test('list the failed thoughts, the failed recordings and the unread notes of the app', () async {
      await setUpWorld(notes: [note('a', unread: true), note('b', unread: true), note('c')]);
      await failedThought('one');
      await failedThought('two');
      container.read(failedQueueCountProvider.notifier).setCount(1);
      await container.read(failedSynthesisThoughtIdsProvider.future);
      await settle();

      final notices = container.read(noticesProvider);
      expect(notices.map((n) => (n.kind, n.count)), [
        (NoticeKind.failedThoughts, 2),
        (NoticeKind.failedRecordings, 1),
        (NoticeKind.unreadNotes, 2),
      ]);
      expect(container.read(unseenFailureCountProvider), 2, reason: 'the unread notes are no failure');
    });

    test('dismissing the failed thoughts takes the message away until another thought fails', () async {
      await setUpWorld();
      await failedThought('one');
      await container.read(failedSynthesisThoughtIdsProvider.future);
      await settle();
      final shown = container.read(noticesProvider).single;
      expect(shown.kind, NoticeKind.failedThoughts);

      container.read(noticeLogProvider.notifier).dismiss(shown);
      await settle();
      expect(container.read(noticesProvider), isEmpty);

      await failedThought('two');
      await container.read(failedSynthesisThoughtIdsProvider.future);
      await settle();
      expect(container.read(noticesProvider).single.count, 2);
    });

    test('opening the list sees the messages: the count of unseen failures goes to zero and a new failure counts again',
        () async {
      await setUpWorld();
      await failedThought('one');
      container.read(noticeLogProvider.notifier).add(rewriteNotice('c1'));
      await container.read(failedSynthesisThoughtIdsProvider.future);
      await settle();
      expect(container.read(unseenFailureCountProvider), 2);

      container.read(noticeLogProvider.notifier).markSeen(container.read(noticesProvider));
      await settle();
      expect(container.read(unseenFailureCountProvider), 0);
      expect(container.read(noticesProvider), hasLength(2), reason: 'the messages stay');

      container.read(noticeLogProvider.notifier).add(rewriteNotice('c2'));
      await settle();
      expect(container.read(unseenFailureCountProvider), 1);
    });
  });
}
