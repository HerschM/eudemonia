import 'package:eudaemonia/features/hints/domain/hint.dart';

/// The hints whose moment has long passed on an install that already holds [hasThoughts] and [hasNotes],
/// that is, one from before the hints: they are stored as dismissed the first time the store is read
/// (TASK-132, refinement 1). The first thought, the first note, the dot and automatic synthesis are all
/// behind a user who has notes. What points at things an existing user may not have found (what Edit
/// has, the options, a folder's description, merging, the line about work) stays due. A fresh install
/// holds nothing and is not touched.
Set<Hint> hintsAlreadyMet({required bool hasThoughts, required bool hasNotes}) => {
      if (hasThoughts) Hint.firstThought,
      if (hasNotes) ...{Hint.automaticSynthesis, Hint.firstNote, Hint.unreadDot},
    };
