import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/hints/domain/existing_install.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';

/// An install from before the hints already holds thoughts and notes (TASK-132, refinement 1): the hints
/// whose moment has long passed are not shown to it. The others point at things it may not have found.
void main() {
  test('a fresh install holds nothing and has passed no hint', () {
    expect(hintsAlreadyMet(hasThoughts: false, hasNotes: false), isEmpty);
  });

  test('an install with thoughts only has met the first thought', () {
    expect(hintsAlreadyMet(hasThoughts: true, hasNotes: false), {Hint.firstThought});
  });

  test('an install with notes has met the first thought, automatic synthesis, the first note and the dot', () {
    expect(hintsAlreadyMet(hasThoughts: true, hasNotes: true),
        {Hint.firstThought, Hint.automaticSynthesis, Hint.firstNote, Hint.unreadDot});
  });

  test('notes without a thought left in Capture (deleted since) are met all the same', () {
    expect(hintsAlreadyMet(hasThoughts: false, hasNotes: true),
        {Hint.automaticSynthesis, Hint.firstNote, Hint.unreadDot});
  });

  test('what points at things a user may not have found stays due, whatever the install holds', () {
    final kept = {Hint.editHasMore, Hint.editOptions, Hint.folderDescription, Hint.mergeNotes, Hint.workLine};
    for (final thoughts in [false, true]) {
      for (final notes in [false, true]) {
        expect(hintsAlreadyMet(hasThoughts: thoughts, hasNotes: notes).intersection(kept), isEmpty,
            reason: 'thoughts $thoughts, notes $notes');
      }
    }
  });

  // Round 8, answers r8-06 and r8-03 (user, 2026-12-12): the hint about the app having been closed is not one of
  // a first moment. It depends on how this start of the app began, so an existing install is not stored as
  // having met it.
  test('the hint about the app having been closed is never met in advance', () {
    for (final thoughts in [false, true]) {
      for (final notes in [false, true]) {
        expect(hintsAlreadyMet(hasThoughts: thoughts, hasNotes: notes), isNot(contains(Hint.appWasClosed)),
            reason: 'thoughts $thoughts, notes $notes');
      }
    }
  });
}
