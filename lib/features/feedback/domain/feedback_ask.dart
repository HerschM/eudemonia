import 'package:eudaemonia/features/notes/data/note_model.dart';

/// After how many thoughts with their text the app asks once for feedback (user decision 2026-12-13,
/// TASK-161: "after 10-15 entries of capture", first 15; TASK-164, the user, 2026-12-14: "Make the feedback
/// hint appear after 20 thoughts instead of 15").
const int feedbackAskAfterThoughts = 20;

/// A thought whose text is stored: transcribed (or written) and not a recording still being worked on. A
/// recording of the queue has no stored id (0 or below) and has no text yet, whatever it says.
bool thoughtHasText(Note note) =>
    note.id > 0 && (note.state == ThoughtState.processed || note.state == ThoughtState.synthesized);

/// Whether the card that asks for feedback is due on a screen (the first, and since TASK-164 the second). It is
/// only due when it was read that the person has not answered it ([answered] false: null is not read yet, and
/// nothing is due until it is), [feedbackAskAfterThoughts] thoughts have their text ([thoughtsWithText]), no
/// thought is being recorded or transcribed ([captureBusy]: the card waits and comes back when that is over,
/// the user, 2026-12-14), and nothing else asks for the person's attention there: no one-time hint is due
/// ([hintDue]), none was dismissed in this visit ([hintDismissedThisVisit]: one bubble per visit) and the
/// tour of the tips is not on ([tourRunning]).
bool feedbackAskDue({
  required int thoughtsWithText,
  required bool captureBusy,
  required bool? answered,
  required bool hintDue,
  required bool hintDismissedThisVisit,
  required bool tourRunning,
}) {
  if (answered != false) return false;
  if (thoughtsWithText < feedbackAskAfterThoughts) return false;
  if (captureBusy) return false;
  return !hintDue && !hintDismissedThisVisit && !tourRunning;
}
