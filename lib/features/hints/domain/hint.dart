/// The screen a hint is shown on. A screen shows one hint at a time.
enum HintScreen { capture, synthesis }

/// The one-time hints (Round 8, decision 10), in the order they are offered: on one screen the first
/// one that is due and not yet dismissed is shown, the next only after it was dismissed and the screen
/// was shown again. What makes each one due is told by `dueCaptureHint` and `dueSynthesisHint`; here is
/// what each one needs to be due, apart from not having been dismissed.
enum Hint {
  /// Capture holds its first thought (one with its text, not a recording still being transcribed).
  firstThought(HintScreen.capture),

  /// This start of the app found thoughts that had waited for it: the app was swiped away or closed by Android
  /// while it had thoughts to process (Round 8, answers r8-06 and r8-03). It is not a hint of a first moment:
  /// a user who already holds thoughts or notes has it due all the same (`hintsAlreadyMet` leaves it out).
  appWasClosed(HintScreen.capture),

  /// Thoughts wait for Synthesis for the first time: no note exists yet, and a writing model is chosen.
  automaticSynthesis(HintScreen.synthesis),

  /// The first note exists.
  firstNote(HintScreen.synthesis),

  /// After [firstNote] was dismissed, while a note exists and the user is not in Edit mode (one who is has
  /// found it): Edit has more than Read.
  editHasMore(HintScreen.synthesis, after: firstNote),

  /// The user is in Edit mode with a note open.
  editOptions(HintScreen.synthesis),

  /// The user has just moved a note to another folder: shown at once, ahead of every other hint, for
  /// every move until it was dismissed once.
  folderDescription(HintScreen.synthesis),

  /// Two or more notes exist.
  mergeNotes(HintScreen.synthesis),

  /// A note not read yet is listed, so its dot is on the screen.
  unreadDot(HintScreen.synthesis),

  /// After [firstNote] was dismissed, while a note exists: asks what the user does.
  workLine(HintScreen.synthesis, after: firstNote);

  /// The screen that shows this hint.
  final HintScreen screen;

  /// A hint that is not due before this one was dismissed.
  final Hint? after;

  const Hint(this.screen, {this.after});

  /// What is stored for a dismissed hint: stable, never to be renamed.
  String get id => name;

  /// The hint stored under [id], or null for an id this version does not know.
  static Hint? fromId(String id) => values.where((h) => h.id == id).firstOrNull;
}
