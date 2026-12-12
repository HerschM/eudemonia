import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';

/// How many thoughts Synthesis could not write (Round 8, decisions 2 and 4): processed thoughts marked
/// failed by a run (see [isSynthesisFailed]). They are listed in Capture under Failed, each with a
/// `Try again`, and are not counted as waiting. Read by the last word of a manual run (how many more
/// failed than before) and by the list of messages that is to name them.
final failedSynthesisThoughtsCountProvider = FutureProvider<int>((ref) async {
  ref.watch(notesRevisionProvider);
  final notes = await ref.watch(notesRepositoryProvider).getAllNotes();
  return notes.where(isSynthesisFailed).length;
});

/// The ids of those thoughts, for the list of messages (Round 8, decision 5): its message about
/// them is dismissed for the thoughts that were failed then, and comes back for another one.
final failedSynthesisThoughtIdsProvider = FutureProvider<Set<int>>((ref) async {
  ref.watch(notesRevisionProvider);
  final notes = await ref.watch(notesRepositoryProvider).getAllNotes();
  return {for (final n in notes) if (isSynthesisFailed(n)) n.id};
});
