import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_item.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/capture/capture_controller.dart';
import 'package:eudaemonia/features/feedback/domain/feedback_ask.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';

/// What the screens that may show the card that asks for feedback need to know about the thoughts (TASK-164,
/// the user, 2026-12-14), the same for both of them.
class FeedbackAskFacts {
  /// How many stored thoughts have their text (`thoughtHasText`).
  final int thoughtsWithText;

  /// A thought is being recorded or is on its way to having its text: the card waits until that is over.
  final bool captureBusy;

  const FeedbackAskFacts({required this.thoughtsWithText, required this.captureBusy});

  @override
  bool operator ==(Object other) =>
      other is FeedbackAskFacts && other.thoughtsWithText == thoughtsWithText && other.captureBusy == captureBusy;

  @override
  int get hashCode => Object.hash(thoughtsWithText, captureBusy);

  @override
  String toString() => 'FeedbackAskFacts($thoughtsWithText with text, busy: $captureBusy)';
}

/// The facts, from the sources the first screen lists its thoughts from: the stored thoughts, the queue of
/// recordings and the recorder. Until the stored thoughts are loaded none has its text, so nothing is due.
/// Busy: a recording is on, a recording of the queue is not done and has not failed, or a stored thought is
/// still waiting for its text (state `enqueued`). A recording that failed is no longer on its way.
final feedbackAskFactsProvider = Provider<FeedbackAskFacts>((ref) {
  final stored = ref.watch(recentNotesProvider).value ?? const <Note>[];
  final queue = ref.watch(queueItemsProvider);
  final recording = ref.watch(captureControllerProvider);
  final onItsWay = queue.any((i) => i.status != AudioQueueStatus.completed && i.status != AudioQueueStatus.failed) ||
      stored.any((n) => n.state == ThoughtState.enqueued);
  return FeedbackAskFacts(
    thoughtsWithText: stored.where(thoughtHasText).length,
    captureBusy: recording || onItsWay,
  );
});
