/// After how many thoughts with their text the app asks once for feedback (user decision 2026-12-13,
/// TASK-161: "after 10-15 entries of capture"; 15 is the number of the recommendation the user accepted).
const int feedbackAskAfterThoughts = 15;

/// Whether the card that asks for feedback is due on the first screen. It is only due when it was read that
/// the person has not answered it ([answered] false: null is not read yet, and nothing is due until it is),
/// the screen holds [feedbackAskAfterThoughts] thoughts with their text, and nothing else asks for the
/// person's attention there: no one-time hint is due ([hintDue]), none was dismissed in this visit
/// ([hintDismissedThisVisit]: one bubble per visit) and the tour of the tips is not on ([tourRunning]).
bool feedbackAskDue({
  required int thoughtsWithText,
  required bool? answered,
  required bool hintDue,
  required bool hintDismissedThisVisit,
  required bool tourRunning,
}) {
  if (answered != false) return false;
  if (thoughtsWithText < feedbackAskAfterThoughts) return false;
  return !hintDue && !hintDismissedThisVisit && !tourRunning;
}
