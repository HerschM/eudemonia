import 'package:eudaemonia/features/notes/data/note_model.dart';

// Round 8, decision 2 (the user's review of 2026-12-12: "there should not be a persistent error
// message always which cannot be dismissed"; "show this thought from the first failure itself of
// synthesis in the failure folder on capture screen. right now it stays in processed"; "the failed
// thoughts should not always keep showing '1 thought pending synthesis'"; "Thoughts that couldn't be
// synthesised should be marked as failed after a synthesis failure."): a thought Synthesis could not
// write is a stored state, not a guess from an attempt count.

/// `Note.failureReason` of a processed thought whose reply could not be used: the model's reply
/// could not file it in a folder or write it into a note.
const String synthesisFailureReply = 'synthesis:reply';

/// `Note.failureReason` of a processed thought that Synthesis stopped on as often as automatic runs
/// allow (runs that died or failed) before it was written.
const String synthesisFailureStopped = 'synthesis:stopped';

/// The text a run reads for [note]: its corrected text, the transcript when that is empty.
String synthesisThoughtText(Note note) => note.correctedText.isNotEmpty ? note.correctedText : note.rawText;

/// True when Synthesis could not write [note]: it is a processed thought marked with one of the two
/// failure reasons. It stays in Capture, in the failed view, until it is retried or its text changes.
bool isSynthesisFailed(Note note) =>
    note.state == ThoughtState.processed &&
    (note.failureReason == synthesisFailureReply || note.failureReason == synthesisFailureStopped);

/// True when [note] waits in Capture for Synthesis: processed, with a text, and not failed.
bool isWaitingForSynthesis(Note note) =>
    note.state == ThoughtState.processed && synthesisThoughtText(note).trim().isNotEmpty && !isSynthesisFailed(note);
