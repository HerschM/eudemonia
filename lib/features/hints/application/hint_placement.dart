import 'package:eudaemonia/features/hints/application/due_hints.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';

/// Where the bubble of a hint of Synthesis sits.
enum HintPlace {
  /// First of the list, directly under the bar with the `Read | Edit` control.
  top,

  /// Directly under the banner of the thoughts that wait.
  underBanner,

  /// Directly under the card of the note it names.
  underNote,

  /// Directly under the actions of the open note it names.
  underActions,
}

/// A [place] and, for one that sits at a note ([HintPlace.underNote], [HintPlace.underActions]), which note.
class HintPlacement {
  final HintPlace place;
  final String? noteId;

  const HintPlacement(this.place, [this.noteId]);

  @override
  bool operator ==(Object other) => other is HintPlacement && other.place == place && other.noteId == noteId;

  @override
  int get hashCode => Object.hash(place, noteId);

  @override
  String toString() => 'HintPlacement($place, $noteId)';
}

/// The place of the hint due on Synthesis ([due], see `dueSynthesisHint`); null for a hint of Capture. One
/// that sits at a note and names none (the note is not listed) is placed at no note: nothing shows it.
HintPlacement? placementOfDueHint(DueHint due) => switch (due.hint) {
      Hint.editHasMore || Hint.mergeNotes || Hint.workLine => const HintPlacement(HintPlace.top),
      Hint.automaticSynthesis => const HintPlacement(HintPlace.underBanner),
      Hint.firstNote || Hint.folderDescription || Hint.unreadDot => HintPlacement(HintPlace.underNote, due.noteId),
      Hint.editOptions => HintPlacement(HintPlace.underActions, due.noteId),
      Hint.firstThought || Hint.appWasClosed => null,
    };

/// The place of [tip] when the tour shows it on Synthesis, whatever was dismissed and whatever would make the
/// ordinary hint due (a hint of Capture has none here: null). What the screen knows: [firstListedId] is the
/// first note listed now (null when none is), [editMode] whether Edit is on, [firstListedOpen] whether that
/// first note is open. Tips about a note sit under the first listed note, the one about the options of Edit
/// under that note's actions when Edit is on and the note is open; with no note listed they sit at the top.
HintPlacement? tourPlacement(
  Hint tip, {
  String? firstListedId,
  bool editMode = false,
  bool firstListedOpen = false,
}) {
  final first = firstListedId;
  return switch (tip) {
    Hint.automaticSynthesis => const HintPlacement(HintPlace.underBanner),
    Hint.editHasMore || Hint.mergeNotes || Hint.workLine => const HintPlacement(HintPlace.top),
    Hint.firstNote || Hint.folderDescription || Hint.unreadDot =>
      first == null ? const HintPlacement(HintPlace.top) : HintPlacement(HintPlace.underNote, first),
    Hint.editOptions => first == null
        ? const HintPlacement(HintPlace.top)
        : HintPlacement(editMode && firstListedOpen ? HintPlace.underActions : HintPlace.underNote, first),
    Hint.firstThought || Hint.appWasClosed => null,
  };
}
