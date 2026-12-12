import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';

/// Brings thoughts Synthesis could not write back to waiting (Round 8, decision 2): their failure
/// and the attempts counted for them are cleared, so the next run takes them. It starts no run
/// itself; the caller decides whether one should follow.
class SynthesisRetry {
  final NotesRepository _notes;

  SynthesisRetry({required this._notes});

  /// Clears the failure of thought [id]; the number of thoughts cleared: 1, or 0 when it does not
  /// exist or is not a failed thought.
  Future<int> retryThought(int id) async {
    final note = await _notes.getNoteById(id);
    if (note == null || !isSynthesisFailed(note)) return 0;
    await _clear(note);
    return 1;
  }

  /// Clears the failure of every failed thought; how many were cleared.
  Future<int> retryAllFailed() async {
    var cleared = 0;
    for (final note in await _notes.getAllNotes()) {
      if (!isSynthesisFailed(note)) continue;
      await _clear(note);
      cleared++;
    }
    return cleared;
  }

  Future<void> _clear(Note note) async {
    note.failureReason = null;
    note.synthesisAttempts = 0;
    await _notes.saveNote(note);
  }
}

final synthesisRetryProvider = Provider<SynthesisRetry>((ref) {
  return SynthesisRetry(notes: ref.watch(notesRepositoryProvider));
});
