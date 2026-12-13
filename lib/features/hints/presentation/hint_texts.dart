import 'package:eudaemonia/core/screen_names.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_texts.dart' show describeNoteOrigin;

/// A piece of a hint's words: plain, or the name of a control of the app ([label]), which the bubble
/// draws stronger.
class HintSpan {
  final String text;
  final bool label;

  const HintSpan(this.text, {this.label = false});
}

/// The words of one hint: plain text with the app's own labels marked out.
class HintText {
  final List<HintSpan> spans;

  const HintText(this.spans);

  /// [marked] is the text with every label between backticks: `Say `Edit`, then `Merge`.`.
  factory HintText.parse(String marked) {
    final parts = marked.split('`');
    return HintText([
      for (var i = 0; i < parts.length; i++)
        if (parts[i].isNotEmpty) HintSpan(parts[i], label: i.isOdd),
    ]);
  }

  /// The text as it reads, without the marks.
  String get plain => spans.map((s) => s.text).join();

  /// The labels in it, in order.
  List<String> get labels => [for (final s in spans) if (s.label) s.text];
}

/// The label of the button of the hint about folder descriptions: opens the editor of the folder the
/// note was moved to.
const String editDescriptionLabel = 'Edit description';

/// The small button at the lower right of every bubble but the one with a field: dismisses it.
const String gotItLabel = 'Got it';

/// The hint text of the field that asks what the user does, and its two buttons.
const String workLineFieldHint = 'e.g. I run a small catering business';
const String workLineSaveLabel = 'Save';
const String workLineNotNowLabel = 'Not now';

/// The line at the top of the Tips screen: a tap on a tip starts the tour of the tips (TASK-157).
const String tipsIntroLine = 'Tap a tip to see it in its place in the app.';

/// The small button at the lower right of every bubble of the Tips screen: starts the tour at that tip.
const String showMeLabel = 'Show me';

/// The buttons of a tip's bubble on the tour: on to the next tip, leave the tour, and on the last tip, finish.
const String tourNextLabel = 'Next';
const String tourEndLabel = 'End tour';
const String tourDoneLabel = 'Done';

/// The caption of a tip's bubble on the tour: which tip of how many it is, as `Tip 3 of 10`.
String tourCaption(int number, int count) => 'Tip $number of $count';

String _count(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// The words of [hint] (Round 8, answer r8-06: the list was approved, and the first thought, the first
/// note and the line about work are the user's own words; the one about the app having been closed is the
/// last item of that list, its words follow answer r8-03). A hint tells only what is there: [thoughtsInNote]
/// is how many thoughts the first note was written from (its `From N thoughts` label is the note's own,
/// see `describeNoteOrigin`; a note of one thought has no `Move Out`, so its hint does not speak of it;
/// where `Move Out` is found is in the user's words of 2026-12-13, "press Move Out on Edit screen for
/// individual thoughts"),
/// [mergeChipShown] whether the `Merge` chip is on the row of actions (two or more notes),
/// [noteThreshold] and [inactivityMinutes] the settings of automatic synthesis now. The Tips screen
/// shows the longest variants.
HintText hintText(
  Hint hint, {
  int thoughtsInNote = 2,
  bool mergeChipShown = true,
  int noteThreshold = 3,
  int inactivityMinutes = 15,
}) {
  return HintText.parse(switch (hint) {
    Hint.firstThought =>
      'This is what you said, word for word. Tap the text to correct it. Long press to copy it to clipboard',
    Hint.appWasClosed => 'Eudae writes notes while it stays in your recent apps. If you swipe it away, or Android '
        'closes it, that pauses until you open it again.',
    Hint.automaticSynthesis => 'Eudae turns thoughts into notes on its own: after '
        '${_count(noteThreshold, 'thought', 'thoughts')}, or ${_count(inactivityMinutes, 'minute', 'minutes')} '
        'after the last one. Change this in Settings.',
    Hint.firstNote => 'Your first note. Tap the text to change it. `${describeNoteOrigin(thoughtsInNote)}` '
        'shows what you said.'
        '${thoughtsInNote >= 2 ? ' If you want to shift a thought to a separate note, press `Move Out` on `Edit` screen for individual thoughts.' : ''}',
    Hint.editHasMore => '`Edit` has more: move a note to another folder, change its style, merge two notes, delete.',
    Hint.editOptions => "`Folder` (the chip with the folder's name): Move this note to another folder.\n"
        '`Style`: Have it written again, for example as a journal entry.\n'
        '`Edit text`: Change the words yourself.'
        '${mergeChipShown ? '\n`Merge`: Join it with another note.' : ''}',
    Hint.folderDescription =>
      "Wrong folder? Say in the folder's description what belongs there, and Eudae files the next ones better.",
    Hint.mergeNotes => 'Two notes about the same thing? `Edit`, then `Merge`.',
    Hint.unreadDot => 'A dot marks a note you have not read yet.',
    Hint.workLine => 'What do you do? One line helps Eudae tell your work from the rest. Adding folder '
        'description helps segregate notes into correct folders better. It stays on this phone.',
  });
}

/// The short heading of [hint] on the Tips screen in Settings.
String hintHeading(Hint hint) => switch (hint) {
      Hint.firstThought => thoughtsScreenName,
      Hint.appWasClosed => 'When the app was closed',
      Hint.automaticSynthesis => 'Synthesis',
      Hint.firstNote => 'Your first note',
      Hint.editHasMore => 'Edit',
      Hint.editOptions => 'In Edit',
      Hint.folderDescription => 'Wrong folder',
      Hint.mergeNotes => 'Merging notes',
      Hint.unreadDot => 'Unread notes',
      Hint.workLine => 'About your work',
    };
