import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/feedback/domain/feedback_ask.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';

/// When the card that asks for feedback is due (TASK-161, user decision 2026-12-13; TASK-164, the user,
/// 2026-12-14): once, after 20 thoughts with their text, and only when nothing else asks for the person's
/// attention on the screen and no thought is being recorded or transcribed.
void main() {
  bool due({
    int thoughts = 20,
    bool? answered = false,
    bool hintDue = false,
    bool hintDismissed = false,
    bool tour = false,
    bool busy = false,
  }) =>
      feedbackAskDue(
        thoughtsWithText: thoughts,
        captureBusy: busy,
        answered: answered,
        hintDue: hintDue,
        hintDismissedThisVisit: hintDismissed,
        tourRunning: tour,
      );

  test('the card comes after twenty thoughts (TASK-164, the user, 2026-12-14: it was fifteen)', () {
    expect(feedbackAskAfterThoughts, 20);
  });

  test('is due with twenty thoughts that have their text, not answered, and nothing else to show', () {
    expect(due(), isTrue);
  });

  test('is due with more than twenty thoughts', () {
    expect(due(thoughts: 21), isTrue);
    expect(due(thoughts: 500), isTrue);
  });

  test('is not due with nineteen thoughts or fewer', () {
    expect(due(thoughts: 19), isFalse);
    expect(due(thoughts: 15), isFalse);
    expect(due(thoughts: 1), isFalse);
    expect(due(thoughts: 0), isFalse);
  });

  test('is not due while a thought is being recorded or transcribed, and is due again when that is over', () {
    expect(due(busy: true), isFalse);
    expect(due(busy: true, thoughts: 500), isFalse);
    expect(due(busy: false), isTrue);
  });

  test('is not due once answered', () {
    expect(due(answered: true), isFalse);
  });

  test('is not due until it was read whether it was answered', () {
    expect(due(answered: null), isFalse);
  });

  test('is not due while a hint is due', () {
    expect(due(hintDue: true), isFalse);
  });

  test('is not due in a visit in which a hint was dismissed', () {
    expect(due(hintDismissed: true), isFalse);
  });

  test('is not due while the tour of the tips is on', () {
    expect(due(tour: true), isFalse);
  });

  group('which thoughts have their text', () {
    Note thought(ThoughtState state, {int id = 7}) => Note(rawText: 'x', correctedText: 'x', state: state)..id = id;

    test('a stored thought that is transcribed or written, or part of a note, has it', () {
      expect(thoughtHasText(thought(ThoughtState.processed)), isTrue);
      expect(thoughtHasText(thought(ThoughtState.synthesized)), isTrue);
    });

    test('one still waiting for its transcript, or that failed, has none', () {
      expect(thoughtHasText(thought(ThoughtState.enqueued)), isFalse);
      expect(thoughtHasText(thought(ThoughtState.failed)), isFalse);
    });

    test('a recording of the queue, which has no stored id (0 or below), has none, whatever its state', () {
      for (final state in ThoughtState.values) {
        expect(thoughtHasText(thought(state, id: 0)), isFalse, reason: '$state, id 0');
        expect(thoughtHasText(thought(state, id: -12)), isFalse, reason: '$state, id -12');
      }
    });
  });
}
