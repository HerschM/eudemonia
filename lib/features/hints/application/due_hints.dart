import 'package:eudaemonia/features/hints/domain/dismissed_hints.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';

/// A note the user has just moved to the folder [folder] (the one it went to).
class MovedNote {
  final String noteId;
  final String folder;

  const MovedNote({required this.noteId, required this.folder});
}

/// What the Synthesis screen already knows and the hints depend on. Notes "listed" are the ones the
/// view shows now (the folder and the read filter applied), newest first.
class SynthesisHintFacts {
  /// Thoughts waiting for Synthesis.
  final int pendingThoughts;

  /// Every note, whatever the filter.
  final int noteCount;

  /// A writing model is chosen: without one nothing turns thoughts into notes.
  final bool hasWritingModel;

  /// A hint was dismissed on this screen since it was shown (the tab was selected, the app was opened):
  /// the next waits for the next visit. The hint about a move is the exception.
  final bool hintDismissedThisVisit;

  /// The first listed note (the newest one shown), where the hint of the first note sits.
  final String? firstListedId;

  /// The first listed note that is not read yet (it shows a dot).
  final String? firstUnreadListedId;

  /// Edit mode, not Read mode.
  final bool editMode;

  /// The first listed note that is open.
  final String? firstOpenListedId;

  /// The note the user moved last, until the hint about folder descriptions was dismissed.
  final MovedNote? moved;

  const SynthesisHintFacts({
    this.pendingThoughts = 0,
    this.noteCount = 0,
    this.hasWritingModel = false,
    this.hintDismissedThisVisit = false,
    this.firstListedId,
    this.firstUnreadListedId,
    this.editMode = false,
    this.firstOpenListedId,
    this.moved,
  });
}

/// The hint due on Synthesis and, for one that sits under a note, which note ([noteId]); one that
/// sits under the Read | Edit control, under the banner or above the list names none.
class DueHint {
  final Hint hint;
  final String? noteId;

  const DueHint(this.hint, [this.noteId]);

  @override
  bool operator ==(Object other) => other is DueHint && other.hint == hint && other.noteId == noteId;

  @override
  int get hashCode => Object.hash(hint, noteId);

  @override
  String toString() => 'DueHint(${hint.id}, $noteId)';
}

/// The hint due on Capture, or null. Both sit under the newest thought that has its text, so none is due
/// before Capture holds one ([thoughtsWithText], not counting a recording still being transcribed). The
/// first thought comes first; the hint about the app having been closed ([Hint.appWasClosed], Round 8,
/// answers r8-06 and r8-03) is due when this start of the app found thoughts that had waited for it
/// ([waitedWithoutApp] above 0), and comes after it was dismissed. One hint per visit: once one was
/// dismissed ([hintDismissedThisVisit]) the next waits for the screen to be shown again. Nothing is due
/// until the dismissed hints have been read.
Hint? dueCaptureHint({
  required DismissedHints dismissed,
  required int thoughtsWithText,
  int waitedWithoutApp = 0,
  bool hintDismissedThisVisit = false,
}) {
  if (!dismissed.loaded || hintDismissedThisVisit || thoughtsWithText <= 0) return null;
  if (!dismissed.contains(Hint.firstThought)) return Hint.firstThought;
  if (waitedWithoutApp > 0 && !dismissed.contains(Hint.appWasClosed)) return Hint.appWasClosed;
  return null;
}

/// Whether any hint of Synthesis can still be due: a screen that has dismissed them all, as every screen
/// of a user does in the end, need not work out what the hints depend on.
bool synthesisHintsLeft(DismissedHints dismissed) =>
    dismissed.loaded && Hint.values.any((h) => h.screen == HintScreen.synthesis && !dismissed.contains(h));

/// The one hint due on Synthesis, or null. The hint about a move ([Hint.folderDescription]) belongs to
/// its moment: it is due at once after a move, ahead of every other and whatever was dismissed this
/// visit, until it has been dismissed once. Of the others the first of [Hint.values] that is due and not
/// dismissed, so the next is only offered after the one before was dismissed, and not before the screen
/// is shown again ([SynthesisHintFacts.hintDismissedThisVisit]). Nothing is due until the dismissed
/// hints have been read.
DueHint? dueSynthesisHint(SynthesisHintFacts facts, DismissedHints dismissed) {
  if (!dismissed.loaded) return null;
  final moved = facts.moved;
  // The description of Uncategorized cannot be edited, so a move into it has nothing to say.
  if (moved != null && moved.folder != uncategorizedFolderName && !dismissed.contains(Hint.folderDescription)) {
    return DueHint(Hint.folderDescription, moved.noteId);
  }
  if (facts.hintDismissedThisVisit) return null;
  for (final hint in Hint.values) {
    if (hint.screen != HintScreen.synthesis || dismissed.contains(hint)) continue;
    final after = hint.after;
    if (after != null && !dismissed.contains(after)) continue;
    final due = _synthesisHint(hint, facts);
    if (due != null) return due;
  }
  return null;
}

DueHint? _synthesisHint(Hint hint, SynthesisHintFacts f) {
  return switch (hint) {
    Hint.automaticSynthesis =>
      f.pendingThoughts > 0 && f.noteCount == 0 && f.hasWritingModel ? DueHint(hint) : null,
    Hint.firstNote => f.noteCount >= 1 ? DueHint(hint, f.firstListedId) : null,
    // A user in Edit mode has found it.
    Hint.editHasMore => f.noteCount >= 1 && !f.editMode ? DueHint(hint) : null,
    Hint.workLine => f.noteCount >= 1 ? DueHint(hint) : null,
    Hint.editOptions => f.editMode && f.firstOpenListedId != null ? DueHint(hint, f.firstOpenListedId) : null,
    // Due at its moment only, see above.
    Hint.folderDescription => null,
    Hint.mergeNotes => f.noteCount >= 2 ? DueHint(hint) : null,
    Hint.unreadDot => f.firstUnreadListedId != null ? DueHint(hint, f.firstUnreadListedId) : null,
    // Hints of Capture.
    Hint.firstThought || Hint.appWasClosed => null,
  };
}
