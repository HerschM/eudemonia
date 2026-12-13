import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_item.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/capture/capture_controller.dart';
import 'package:eudaemonia/features/feedback/application/feedback_ask_facts.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import '../capture/capture_screen_test.dart' show FakeQueueItemsNotifier;

/// The recorder as the capture controller tells it: [recording] from the first moment.
class _FakeRecorder extends CaptureController {
  final bool recording;
  _FakeRecorder(this.recording);

  @override
  bool build() => recording;

  /// The recorder starts or stops.
  void set(bool value) => state = value;
}

/// What the screens that may show the card that asks for feedback know about the thoughts (TASK-164, the user,
/// 2026-12-14): how many have their text, and whether one is being recorded or is on its way to having it.
void main() {
  AudioQueueItem queued(AudioQueueStatus status, {String id = '1'}) => AudioQueueItem(
        id: id,
        audioFilePath: '/rec/$id.wav',
        recordedAt: DateTime(2026, 12, 14, 9),
        status: status,
      );

  Note thought(ThoughtState state) => Note(rawText: 'x', correctedText: 'x', state: state);

  Future<ProviderContainer> build({
    List<Note> stored = const [],
    List<AudioQueueItem> queue = const [],
    bool recording = false,
    bool loaded = true,
  }) async {
    final repo = NotesRepository();
    for (final n in stored) {
      await repo.saveNote(n);
    }
    final container = ProviderContainer(overrides: [
      if (loaded) notesRepositoryProvider.overrideWithValue(repo),
      // The thoughts are never read: the future is not done.
      if (!loaded) recentNotesProvider.overrideWith((ref) => Completer<List<Note>>().future),
      queueItemsProvider.overrideWith(() => FakeQueueItemsNotifier(queue)),
      captureControllerProvider.overrideWith(() => _FakeRecorder(recording)),
    ]);
    addTearDown(container.dispose);
    if (loaded) await container.read(recentNotesProvider.future);
    return container;
  }

  FeedbackAskFacts facts(ProviderContainer c) => c.read(feedbackAskFactsProvider);

  group('the thoughts with their text', () {
    test('are counted from the stored thoughts: transcribed, written and part of a note', () async {
      final c = await build(stored: [
        thought(ThoughtState.processed),
        thought(ThoughtState.processed),
        thought(ThoughtState.synthesized),
        thought(ThoughtState.synthesized),
        thought(ThoughtState.enqueued),
        thought(ThoughtState.failed),
      ]);
      expect(facts(c).thoughtsWithText, 4);
    });

    test('are none when nothing is stored', () async {
      expect(facts(await build()).thoughtsWithText, 0);
    });

    test('are not counted from the queue: a recording not stored yet has no text', () async {
      final c = await build(queue: [queued(AudioQueueStatus.completed), queued(AudioQueueStatus.pending, id: '2')]);
      expect(facts(c).thoughtsWithText, 0);
    });

    test('are none while the stored thoughts are not loaded yet, so nothing is due', () async {
      final c = await build(loaded: false);
      expect(facts(c).thoughtsWithText, 0);
    });

    test('follow the stored thoughts when they change', () async {
      final repo = NotesRepository();
      await repo.saveNote(thought(ThoughtState.processed));
      final c = ProviderContainer(overrides: [
        notesRepositoryProvider.overrideWithValue(repo),
        queueItemsProvider.overrideWith(() => FakeQueueItemsNotifier(const [])),
        captureControllerProvider.overrideWith(() => _FakeRecorder(false)),
      ]);
      addTearDown(c.dispose);
      final seen = <int>[];
      c.listen(feedbackAskFactsProvider, (_, f) => seen.add(f.thoughtsWithText), fireImmediately: true);
      await c.read(recentNotesProvider.future);
      await c.pump();
      await repo.saveNote(thought(ThoughtState.processed));
      c.invalidate(recentNotesProvider);
      await c.read(recentNotesProvider.future);
      await c.pump();
      expect(seen, [0, 1, 2]);
    });
  });

  group('capture is busy', () {
    test('when nothing records, nothing waits and nothing is stored as waiting: it is not', () async {
      final c = await build(stored: [thought(ThoughtState.processed)], queue: [queued(AudioQueueStatus.completed)]);
      expect(facts(c).captureBusy, isFalse);
    });

    test('while a recording is on', () async {
      expect(facts(await build(recording: true)).captureBusy, isTrue);
    });

    test('while a recording waits in the queue for its text', () async {
      expect(facts(await build(queue: [queued(AudioQueueStatus.pending)])).captureBusy, isTrue);
    });

    test('while a recording is being transcribed', () async {
      expect(facts(await build(queue: [queued(AudioQueueStatus.transcribing)])).captureBusy, isTrue);
    });

    test('not for a recording that is done', () async {
      expect(facts(await build(queue: [queued(AudioQueueStatus.completed)])).captureBusy, isFalse);
    });

    test('not for a recording that failed: it is no longer on its way', () async {
      expect(facts(await build(queue: [queued(AudioQueueStatus.failed)])).captureBusy, isFalse);
    });

    test('a failed one beside one that works: busy', () async {
      final c = await build(queue: [queued(AudioQueueStatus.failed), queued(AudioQueueStatus.transcribing, id: '2')]);
      expect(facts(c).captureBusy, isTrue);
    });

    test('while a stored thought has not its text yet (state enqueued)', () async {
      expect(facts(await build(stored: [thought(ThoughtState.enqueued)])).captureBusy, isTrue);
    });

    test('not for a stored thought that failed', () async {
      expect(facts(await build(stored: [thought(ThoughtState.failed)])).captureBusy, isFalse);
    });

    test('is known before the stored thoughts are loaded: a recording that is on is busy', () async {
      final c = await build(loaded: false, recording: true);
      expect(facts(c), const FeedbackAskFacts(thoughtsWithText: 0, captureBusy: true));
    });

    test('follows the queue: busy while a recording waits, not busy when it is done', () async {
      final c = await build();
      final seen = <bool>[];
      c.listen(feedbackAskFactsProvider, (_, f) => seen.add(f.captureBusy), fireImmediately: true);
      c.read(queueItemsProvider.notifier).setItems([queued(AudioQueueStatus.transcribing)]);
      await c.pump();
      c.read(queueItemsProvider.notifier).setItems([queued(AudioQueueStatus.completed)]);
      await c.pump();
      expect(seen, [false, true, false]);
    });
  });

  group('the facts', () {
    test('are equal when they hold the same numbers, so a screen is not rebuilt for nothing', () {
      expect(const FeedbackAskFacts(thoughtsWithText: 3, captureBusy: false),
          const FeedbackAskFacts(thoughtsWithText: 3, captureBusy: false));
      expect(const FeedbackAskFacts(thoughtsWithText: 3, captureBusy: false).hashCode,
          const FeedbackAskFacts(thoughtsWithText: 3, captureBusy: false).hashCode);
      expect(const FeedbackAskFacts(thoughtsWithText: 3, captureBusy: false),
          isNot(const FeedbackAskFacts(thoughtsWithText: 3, captureBusy: true)));
      expect(const FeedbackAskFacts(thoughtsWithText: 3, captureBusy: false),
          isNot(const FeedbackAskFacts(thoughtsWithText: 4, captureBusy: false)));
    });
  });

  // Found by the independent check of 2026-12-14: between the recorder stopping and the recording standing in
  // the queue nothing else says that a thought is on its way, and the card would show for that moment.
  group('right after a recording ended', () {
    testWidgets('it still counts as on its way for the settle time, then no longer', (tester) async {
      final c = await tester.runAsync(() => build(recording: true));
      final recorder = c!.read(captureControllerProvider.notifier) as _FakeRecorder;
      c.listen(feedbackAskFactsProvider, (_, _) {});
      expect(facts(c).captureBusy, isTrue);

      recorder.set(false);
      await tester.pump();
      expect(facts(c).captureBusy, isTrue, reason: 'the recording is not in the queue yet');
      await tester.pump(feedbackAskSettleTime - const Duration(milliseconds: 100));
      expect(facts(c).captureBusy, isTrue);
      await tester.pump(const Duration(milliseconds: 200));
      expect(facts(c).captureBusy, isFalse);
    });

    testWidgets('a new recording inside the settle time starts the wait anew when it ends', (tester) async {
      final c = await tester.runAsync(() => build(recording: true));
      final recorder = c!.read(captureControllerProvider.notifier) as _FakeRecorder;
      c.listen(feedbackAskFactsProvider, (_, _) {});
      recorder.set(false);
      await tester.pump(const Duration(seconds: 2));
      recorder.set(true);
      await tester.pump(feedbackAskSettleTime);
      expect(facts(c).captureBusy, isTrue, reason: 'a recording is on');
      recorder.set(false);
      await tester.pump(feedbackAskSettleTime - const Duration(seconds: 1));
      expect(facts(c).captureBusy, isTrue);
      await tester.pump(const Duration(seconds: 2));
      expect(facts(c).captureBusy, isFalse);
    });

    testWidgets('a recorder that was never on makes nothing wait', (tester) async {
      final c = await tester.runAsync(() => build());
      c!.listen(feedbackAskFactsProvider, (_, _) {});
      await tester.pump();
      expect(facts(c).captureBusy, isFalse);
      expect(feedbackAskSettleTime, greaterThan(CaptureController.saveTimeout),
          reason: 'the recording stands in the queue before the wait is over');
    });
  });
}
