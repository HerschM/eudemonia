import 'package:eudaemonia/core/formatting/thought_timestamp.dart';
import 'package:eudaemonia/core/screen_names.dart';
import 'package:eudaemonia/features/synthesis/presentation/note_markdown.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_filtering.dart';

/// The one wording for how many thoughts are waiting for Synthesis, with correct singular and plural.
/// Shared by the Synthesis banner, the Pipeline HUD and Settings.
String describeThoughtsReadyForSynthesis(int count) =>
    '$count ${count == 1 ? 'thought' : 'thoughts'} ready for Synthesis';

/// Said to a Synthesis asked for while the app reads its instruction texts into the writing model, once, right
/// after it is set up (Round 8, answer r8-07 of the user, 2026-12-12), in place of `Synthesis is already running.`
const String synthesisGettingReadyMessage =
    'Eudae is getting ready for your first notes. Try again in a minute or two.';

/// The text of the Synthesis view button: names what is listed, `All notes` or the folder, with
/// the read filter in front while one is on (`Unread · All notes`, `Read · Work`), in the
/// wording of Capture's title (Round 6, decision 2).
String synthesisViewTitle(String? folder, SynthesisTriage triage) {
  final where = folder ?? 'All notes';
  return switch (triage) {
    SynthesisTriage.all => where,
    SynthesisTriage.unread => 'Unread · $where',
    SynthesisTriage.read => 'Read · $where',
  };
}

/// The quiet line under the actions of a hand-edited note.
const String handEditedNotice =
    'Edited by hand. It is not rewritten automatically; new thoughts are added underneath.';

/// The quiet line under a note in its own words (Round 8, answer r8-01 of the user, 2026-12-12): the
/// model could not write the note, so it is the user's sentence exactly as said, under the model's title.
const String ownWordsNotice = 'In your own words. The model\'s version did not keep to what you said.';

/// The text button beside [ownWordsNotice]: asks the model again, in the folder's default style.
const String ownWordsWriteAgain = 'Write again';

/// Asked before a style rewrite of a hand-edited note.
const String rewriteReplacesEditsWarning = 'Rewriting in a style replaces your own edits to this note.';

/// Asked before a note is deleted from Synthesis.
String deleteNoteQuestion(String number, String title) => 'Delete note $number "$title"?';

/// What deleting a note does to its thoughts (`SynthesisRepository.deleteCluster`): they are not
/// deleted, they go back to waiting for Synthesis.
String deleteNoteConsequence(int thoughtCount) => thoughtCount == 1
    ? 'Its 1 thought stays in $thoughtsScreenName and becomes ready for Synthesis again.'
    : 'Its $thoughtCount thoughts stay in $thoughtsScreenName and become ready for Synthesis again.';

/// Shown in the text editor when an empty text is refused.
const String emptyNoteRefusal = 'A note cannot be empty.';

/// Said when a second note is asked to be edited while another one is being edited.
const String finishEditingFirstNotice = 'Save or cancel the note you are editing first.';

/// What a run, or the choice of a style, that needs a writing model says when none is chosen; its
/// action `Choose` opens the model setup (FR16.5).
const String chooseWritingModelFirst = 'Choose a writing model first';

/// The last word of a manual run that completed and failed [count] more thoughts than it began with
/// (Round 8, decision 2): said once, in a message that goes by itself, with `View` beside it.
String describeRunThatFailedThoughts(int count) =>
    'Synthesis finished. $count ${count == 1 ? 'thought' : 'thoughts'} could not be written.';

/// `From 3 thoughts`, the link that reveals the thoughts a note was written from.
String describeNoteOrigin(int thoughtCount) => 'From $thoughtCount ${thoughtCount == 1 ? 'thought' : 'thoughts'}';

/// A note's time on its row: `02:35 PM`.
String formatNoteTime(DateTime time) => formatThoughtTimestamp(time).split('  ').last;

/// Start time of a note, plus the time its thoughts span once that reaches a minute: `8 min of thoughts`,
/// `1 h 5 min of thoughts` (TASK-165, the user, 2026-12-14; it read `8m session`).
String describeSessionSpan(DateTime start, Duration length) {
  final date = formatThoughtTimestamp(start);
  if (length.inMinutes < 1) return date;
  final minutes = length.inMinutes;
  final text =
      minutes < 60 ? '$minutes min of thoughts' : '${length.inHours} h ${minutes % 60} min of thoughts';
  return '$date • ⏱️ $text';
}

/// The title block of [markdown] (its first heading), or null when the note does not start with one.
String? noteHeadingTitle(String markdown) {
  final blocks = parseNoteMarkdown(markdown);
  if (blocks.isNotEmpty && blocks.first.kind == NoteBlockKind.title && blocks.first.text.trim().isNotEmpty) {
    return blocks.first.text.trim();
  }
  return null;
}

/// The title a note is listed under: its title block, else its first words.
String noteListTitle(String markdown, {int maxWords = 8}) {
  final heading = noteHeadingTitle(markdown);
  if (heading != null) return heading;
  final words = plainNotePreview(markdown).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return 'Empty note';
  final shown = words.take(maxWords).join(' ');
  return words.length > maxWords ? '$shown…' : shown;
}
