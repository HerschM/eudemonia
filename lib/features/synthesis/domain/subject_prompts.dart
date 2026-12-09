/// Prompt texts and small pure helpers for filing thoughts by subject (see `IMPLEMENTATION.md` 4.E):
/// the question "is the new thought about the same matter as this note?", the choice between notes
/// that answered yes, and the folder turn over whole notes. Pure Dart. The texts are the ones of
/// the fast lab, `tool/synthesis_lab/prompts/subject_filing.json`; a test compares them, so change
/// both together.
library;

import 'folder_definition.dart';
import 'folder_hierarchy.dart';
import 'synthesis_model_profile.dart';
import 'synthesis_prompts.dart';

/// The system text of the question asked once per candidate note and new thought.
const String sameMatterSystem =
    "You sort one person's spoken thoughts into notes. A note is about one matter: one task, event, "
    'problem, plan, decision or feeling. You are shown one note and one new thought. Decide whether '
    'the new thought belongs in that note.\n'
    'Answer "same" when the new thought continues the matter of the note, adds a detail to it or '
    'corrects something in it.\n'
    'Answer "other" when the new thought is about another matter, also when both involve the same '
    'person, client, project or place, or are the same kind of thing (two different errands, two '
    'different worries).\n'
    '\n'
    'Example:\n'
    'Note: The gig is on the 14th, the set list is nearly done and the van is booked.\n'
    'New thought: Also ask Rhys if he can drive the van.\n'
    'Answer: same\n'
    '\n'
    'Example:\n'
    'Note: The gig is on the 14th, the set list is nearly done and the van is booked.\n'
    'New thought: The tomatoes need staking before the weekend.\n'
    'Answer: other\n'
    '\n'
    'Example:\n'
    'Note: The invoice for the Harlow kitchen is still unpaid, send a reminder on Monday.\n'
    'New thought: Harlow also want a quote for their bathroom, measure up on Tuesday.\n'
    'Answer: other\n'
    '\n'
    'Example:\n'
    'Note: The tomatoes need staking before the weekend.\n'
    'New thought: And the beans.\n'
    'Answer: same\n'
    '\n'
    'Example:\n'
    'Note: I keep wondering whether I am any good at my job.\n'
    'New thought: Mum sounded tired on the phone, I should visit more often.\n'
    'Answer: other\n'
    '\n'
    'Example:\n'
    'Note: Dentist on Thursday at 8.30, bring the insurance card.\n'
    'New thought: No, the dentist is Friday, not Thursday.\n'
    'Answer: same';

/// GBNF grammar of the reply to the question: `same` or `other`, nothing else.
const String sameMatterGrammar = 'root ::= "same" | "other"\n';

/// Output token budget of the question: one short word.
const int sameMatterOutputBudget = 4;

/// A new thought longer than this many words is shown to the question cut at this many.
const int sameMatterThoughtWords = 150;

/// A note longer than this many words (or one of up to this many whose hidden middle holds a number
/// of the new thought) is shown to a question by the stretch that matches the new thought (see
/// [noteExcerpt]): its first [focusHeadWords] words, a stretch of [focusMidWords] words, its last
/// [focusTailWords] words; a note of at most the sum of the three is shown whole. The stretches
/// tried start [focusStepWords] words apart.
const int focusMinWords = 150;
const int focusHeadWords = 25;
const int focusMidWords = 30;
const int focusTailWords = 25;
const int focusStepWords = 10;

/// The note's thoughts as the question shows them: joined by one space with all white space
/// collapsed. A note of at most [wholeWords] words is shown whole. A longer one is shown by its
/// first [headWords] words, ` … ` and its last [tailWords] words, unless [forThought] is given and
/// either the note has more than [focusMinWords] words or the words between those two ends (the
/// hidden middle) hold a number that [forThought] also holds (see [numberTokens]; a thought that
/// corrects a number must see it). Then the note is shown by its first [focusHeadWords] words, the
/// stretch of [focusMidWords] words that shares the most distinctive words (see [contentStems],
/// numbers included) with [forThought] (the first of equal ones; none when no stretch shares any) and
/// its last [focusTailWords] words. Without such a stretch the end is the last
/// [focusMidWords] + [focusTailWords] words; a note of at most [focusHeadWords] + [focusMidWords] +
/// [focusTailWords] words is shown whole.
String noteExcerpt(List<String> thoughts,
    {String? forThought, int wholeWords = 70, int headWords = 30, int tailWords = 40}) {
  final words = _wordsOf(thoughts.join(' '));
  if (words.length <= wholeWords) return words.join(' ');
  if (forThought != null &&
      (words.length > focusMinWords || _hiddenMiddleHoldsNumberOf(words, forThought, headWords, tailWords))) {
    return _focusedExcerpt(words, forThought);
  }
  return '${words.take(headWords).join(' ')} … ${words.skip(words.length - tailWords).join(' ')}';
}

/// Whether the words of [words] after the first [headWords] and before the last [tailWords] hold a
/// number token that [forThought] holds.
bool _hiddenMiddleHoldsNumberOf(List<String> words, String forThought, int headWords, int tailWords) {
  final middleEnd = words.length - tailWords;
  if (middleEnd <= headWords) return false;
  return numberTokens(forThought).intersection(numberTokens(words.sublist(headWords, middleEnd).join(' '))).isNotEmpty;
}

String _focusedExcerpt(List<String> words, String forThought) {
  final count = words.length;
  if (count <= focusHeadWords + focusMidWords + focusTailWords) return words.join(' ');
  final head = words.take(focusHeadWords).join(' ');
  final own = contentStems(forThought);
  var bestStart = -1;
  var bestScore = 0;
  for (var start = focusHeadWords; start <= count - focusTailWords - focusMidWords; start += focusStepWords) {
    final score = own.intersection(contentStems(words.sublist(start, start + focusMidWords).join(' '))).length;
    if (score > bestScore) {
      bestStart = start;
      bestScore = score;
    }
  }
  if (bestStart < 0) return '$head … ${words.skip(count - focusMidWords - focusTailWords).join(' ')}';
  final end = bestStart + focusMidWords;
  final gap = end < count - focusTailWords ? ' … ' : ' ';
  return '$head … ${words.sublist(bestStart, end).join(' ')}$gap${words.skip(count - focusTailWords).join(' ')}';
}

/// The question for one candidate note: [noteThoughts] (the note's thoughts in time order, never
/// its written note; a long one is shown by the stretch that matches [thought], see [noteExcerpt])
/// and the new [thought], which is cut at [sameMatterThoughtWords] words with a directly
/// appended `…`.
String buildSameMatterPrompt(List<String> noteThoughts, String thought, {ChatFormat format = ChatFormat.chatml}) {
  final user = 'Note: ${noteExcerpt(noteThoughts, forThought: thought)}\n'
      'New thought: ${_cutWords([thought], sameMatterThoughtWords)}\n'
      'Answer:';
  return wrapChat(format, sameMatterSystem, user);
}

/// True for the reply `same`, false for `other` (white space around it is ignored), null for
/// anything else.
bool? parseSameMatterReply(String reply) => switch (reply.trim()) {
      'same' => true,
      'other' => false,
      _ => null,
    };

/// Words too common to tell two matters apart; the choice between notes that answered `same`
/// does not count them.
const Set<String> subjectStopWords = {
  'about', 'after', 'again', 'also', 'back', 'because', 'been', 'before', 'could', 'from', 'going', 'have', 'into',
  'just', 'more', 'need', 'only', 'over', 'really', 'should', 'some', 'still', 'than', 'that', 'their', 'them',
  'then', 'there', 'they', 'thing', 'things', 'think', 'this', 'today', 'tomorrow', 'tonight', 'very', 'want',
  'week', 'were', 'what', 'when', 'where', 'which', 'will', 'with', 'would', 'your',
};

/// A run of letters and digits that holds a digit counts as a distinctive word, and as a number
/// token (see [numberTokens]), from this many characters on: "19th", "B2" and "900" count, "7" does not.
const int numberTokenMinLength = 2;

/// The distinctive words of [text], each cut to its first six characters so that word endings do
/// not matter: the lower-case runs of letters and digits that are of four characters or more and
/// not in [subjectStopWords], or that hold a digit and are of [numberTokenMinLength] characters or
/// more (a number or a date in a thought is often what ties it to a note).
Set<String> contentStems(String text) => {
      for (final m in RegExp(r'[a-z0-9]+').allMatches(text.toLowerCase()))
        if ((m[0]!.length >= 4 && !subjectStopWords.contains(m[0])) || _isNumberToken(m[0]!))
          m[0]!.length > 6 ? m[0]!.substring(0, 6) : m[0]!,
    };

/// The number tokens of [text], uncut: the lower-case runs of letters and digits that hold a digit
/// and are of [numberTokenMinLength] characters or more. "1,100" gives "100" only.
Set<String> numberTokens(String text) => {
      for (final m in RegExp(r'[a-z0-9]+').allMatches(text.toLowerCase()))
        if (_isNumberToken(m[0]!)) m[0]!,
    };

bool _isNumberToken(String run) => run.length >= numberTokenMinLength && run.contains(RegExp(r'[0-9]'));

const String _noteFolderIntro = 'You sort the spoken notes of one person into folders. They were transcribed by speech '
    'recognition, so some words may be wrong.\n'
    '\n'
    "Folders (each is a subject area of the speaker's life):\n";

const String _noteFolderRules = '\n'
    'Choose by what the note is about, not by whether it is a task, a reminder or an idea. Each note '
    'is a separate matter; choose its folder on its own.\n'
    '\n'
    'Example:\n'
    'Notes:\n'
    '1. Ask Dana to cover my shift on Friday.\n'
    '2. Buy stamps and post the letter.\n'
    '3. Also the Hughes order has to go out on Monday.\n'
    '4. Slept badly, feeling low today.\n'
    'Answer:\n'
    '1: Work\n'
    '2: Personal\n'
    '3: Work\n'
    '4: Journal';

/// The system text of the folder turn over whole notes: the folders as the organise turn lists
/// them, without its rule that a short thought continues the subject of its neighbours. Every
/// folder is named by its label ([folderModelLabel]: a folder inside another is `Parent / Child`),
/// exactly as in the organise turn. The reply is the organise reply (`1: Folder` per note, the
/// folder by its label), checked by [parseOrganiseReply].
String buildNoteFolderSystem(List<FolderDefinition> folders) {
  final lines = StringBuffer();
  for (final f in folders) {
    lines.write('- ${folderModelLabel(f)}: ${f.description}\n');
  }
  return '$_noteFolderIntro$lines$_noteFolderRules';
}

/// The folder turn for [notes], one text per note (see [noteFolderItemText]), numbered from 1.
String buildNoteFolderPrompt(
  List<String> notes, {
  List<FolderDefinition> folders = defaultFolders,
  ChatFormat format = ChatFormat.chatml,
}) {
  final numbered = [for (var i = 0; i < notes.length; i++) '${i + 1}. ${notes[i]}'].join('\n');
  return wrapChat(format, buildNoteFolderSystem(folders), 'Notes:\n$numbered\nAnswer:');
}

/// A note as the folder turn shows it: its thoughts joined by one space with white space
/// collapsed, cut at [wordLimit] words with a directly appended `…` when longer.
String noteFolderItemText(List<String> thoughts, {int wordLimit = 80}) => _cutWords(thoughts, wordLimit);

List<String> _wordsOf(String text) => text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

/// [texts] joined by one space with white space collapsed, cut at [limit] words with a directly
/// appended `…` when longer.
String _cutWords(List<String> texts, int limit) {
  final words = _wordsOf(texts.join(' '));
  return words.length > limit ? '${words.take(limit).join(' ')}…' : words.join(' ');
}
