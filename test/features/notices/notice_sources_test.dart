import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/notices/application/notice_log.dart';
import 'package:eudaemonia/features/notices/application/notice_log_store.dart';
import 'package:eudaemonia/features/notices/application/notice_sources.dart';
import 'package:eudaemonia/features/notices/application/notices.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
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

SynthesisCluster _note(String id) => SynthesisCluster(
      clusterId: id,
      sequenceNumber: '#S-01',
      folder: 'Work',
      synthesizedContent: 'Note $id',
      sessionStart: DateTime(2026, 12, 12, 9),
      sessionEnd: DateTime(2026, 12, 12, 9),
      sessionDuration: Duration.zero,
      originNotes: const [],
    );

// Round 8, decision 5: what the app records on its own, with no screen showing (the startup reads
// this provider next to the other startup reads).
void main() {
  late ProviderContainer container;
  late NotesRepository repo;
  late InMemoryNoticeLogStore store;

  Future<void> start({String? stored, List<SynthesisCluster> notes = const []}) async {
    repo = NotesRepository();
    store = InMemoryNoticeLogStore(stored);
    container = ProviderContainer(overrides: [
      notesRepositoryProvider.overrideWithValue(repo),
      noticeLogStoreProvider.overrideWithValue(store),
      appLoggerProvider.overrideWithValue(_QuietLogger()),
      synthesisRepositoryProvider.overrideWith(() => SynthesisRepository(notes)),
    ]);
    addTearDown(container.dispose);
    container.read(noticeSourcesProvider);
    await container.read(noticeLogProvider.notifier).ready;
  }

  NoticeLogState log() => container.read(noticeLogProvider);

  void runEnded(SynthesisRunResult result) => container.read(synthesisRunEndProvider.notifier).ended(result);

  Future<Note> failedThought() async {
    final n = Note(rawText: 'x', correctedText: 'x', state: ThoughtState.processed, failureReason: synthesisFailureReply);
    await repo.saveNote(n);
    container.read(notesRevisionProvider.notifier).bump();
    return n;
  }

  Future<void> settle() async {
    for (var i = 0; i < 3; i++) {
      await container.pump();
      await Future<void>.delayed(Duration.zero);
    }
  }

  group('a run that ends', () {
    test('failed: a message is stored, with no screen showing', () async {
      await start();

      runEnded(SynthesisRunResult.failed);

      expect(log().events.map((e) => e.id), ['run']);
      expect(log().events.single.seen, isFalse);
    });

    test('failed twice: still one message, the newer', () async {
      await start();

      runEnded(SynthesisRunResult.failed);
      final first = log().events.single.time!;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      runEnded(SynthesisRunResult.failed);

      expect(log().events, hasLength(1));
      expect(log().events.single.time!.isAfter(first), isTrue);
    });

    test('completed: the message about the failed run goes', () async {
      await start();
      runEnded(SynthesisRunResult.failed);

      runEnded(SynthesisRunResult.completed);

      expect(log().events, isEmpty);
    });

    test('nothing to do: the message goes too, nothing waits any more for it to be true', () async {
      await start();
      runEnded(SynthesisRunResult.failed);

      runEnded(SynthesisRunResult.nothingToDo);

      expect(log().events, isEmpty);
    });

    test('nothing to do keeps the message about a failed rewrite', () async {
      await start();
      container.read(noticeLogProvider.notifier).add(rewriteNotice('c1'));
      runEnded(SynthesisRunResult.failed);

      runEnded(SynthesisRunResult.nothingToDo);

      expect(log().events.map((e) => e.id), ['rewrite:c1']);
    });

    for (final result in [
      SynthesisRunResult.busy,
      SynthesisRunResult.preempted,
      SynthesisRunResult.noModel,
    ]) {
      test('${result.name}: nothing is added or removed', () async {
        await start();
        runEnded(SynthesisRunResult.failed);

        runEnded(result);

        expect(log().events.map((e) => e.id), ['run']);
      });

      test('${result.name} with nothing stored: adds nothing', () async {
        await start();

        runEnded(result);

        expect(log().events, isEmpty);
      });
    }
  });

  group('a note that goes', () {
    test('deleting it takes the message about its failed rewrite away', () async {
      await start(notes: [_note('a'), _note('b')]);
      final notifier = container.read(noticeLogProvider.notifier);
      notifier.add(rewriteNotice('a'));
      notifier.add(rewriteNotice('b'));

      await container.read(synthesisRepositoryProvider.notifier).deleteCluster('a');

      expect(log().events.map((e) => e.clusterId), ['b']);
    });

    test('deleting another note leaves the message of a note that is not loaded alone', () async {
      await start(notes: [_note('a')]);
      container.read(noticeLogProvider.notifier).add(rewriteNotice('not-loaded'));

      await container.read(synthesisRepositoryProvider.notifier).deleteCluster('a');

      expect(log().events.map((e) => e.clusterId), ['not-loaded']);
    });
  });

  group('what the user dismissed or saw stops counting when the failure is over', () {
    test('a thought that was retried is forgotten, so that it failing again is news', () async {
      await start();
      final kept = await failedThought();
      final retried = await failedThought();
      await settle();
      container.read(noticeLogProvider.notifier)
        ..dismiss(AppNotice.failedThoughts({kept.id, retried.id}))
        ..markSeen([AppNotice.failedThoughts({kept.id, retried.id})]);
      expect(log().dismissedThoughts, {kept.id, retried.id});

      // `Try again` on one of them clears its failure.
      retried.failureReason = null;
      await repo.saveNote(retried);
      container.read(notesRevisionProvider.notifier).bump();
      await settle();

      expect(log().dismissedThoughts, {kept.id});
      expect(log().seenThoughts, {kept.id});

      // It fails again: the message is back, as the thought is not among those dismissed.
      retried.failureReason = synthesisFailureReply;
      await repo.saveNote(retried);
      container.read(notesRevisionProvider.notifier).bump();
      await settle();
      final shown = container.read(noticesProvider).where((n) => n.kind == NoticeKind.failedThoughts);
      expect(shown.single.count, 2);
      expect(shown.single.seen, isFalse);
    });

    test('recordings that fail fewer are forgotten down to that count; the first reading is not a drop', () async {
      final seeded = const NoticeLogState(dismissedRecordings: 3, seenRecordings: 3).encode();
      await start(stored: seeded);

      // The queue is read after the start: 0 to 3 is not a drop.
      container.read(failedQueueCountProvider.notifier).setCount(3);
      expect(log().dismissedRecordings, 3);

      container.read(failedQueueCountProvider.notifier).setCount(1);
      expect(log().dismissedRecordings, 1);
      expect(log().seenRecordings, 1);
      expect((jsonDecode((await _stored(store))) as Map)['recordings'], {'dismissed': 1, 'seen': 1});
    });
  });
}

Future<String> _stored(InMemoryNoticeLogStore store) async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
  return store.stored!;
}
