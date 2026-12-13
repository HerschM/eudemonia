import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/feedback/domain/feedback_ask.dart';

/// When the card that asks for feedback is due (TASK-161, user decision 2026-12-13): once, after 15 thoughts
/// with their text, and only when nothing else asks for the person's attention on the first screen.
void main() {
  bool due({
    int thoughts = 15,
    bool? answered = false,
    bool hintDue = false,
    bool hintDismissed = false,
    bool tour = false,
  }) =>
      feedbackAskDue(
        thoughtsWithText: thoughts,
        answered: answered,
        hintDue: hintDue,
        hintDismissedThisVisit: hintDismissed,
        tourRunning: tour,
      );

  test('the card comes after fifteen thoughts', () {
    expect(feedbackAskAfterThoughts, 15);
  });

  test('is due with fifteen thoughts that have their text, not answered, and nothing else to show', () {
    expect(due(), isTrue);
  });

  test('is due with more than fifteen thoughts', () {
    expect(due(thoughts: 16), isTrue);
    expect(due(thoughts: 500), isTrue);
  });

  test('is not due with fourteen thoughts or fewer', () {
    expect(due(thoughts: 14), isFalse);
    expect(due(thoughts: 1), isFalse);
    expect(due(thoughts: 0), isFalse);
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
}
