/// Arranges the reply of a checklist write turn (see `IMPLEMENTATION.md` 4.F) into the note: a
/// title, an opening line, the points, and the things to do as boxes under `**To do**`. The model
/// only writes a title and plain points; which point is a thing to do is decided here, in code,
/// by looking at the words of the point (`taskText`). Pure Dart. A port of `arrange` and its
/// helpers in `tool/synthesis_lab/fastlab/w_todo11.py` (and the pieces it takes from `w_todo10.py`),
/// line for line; the lists, the patterns and the worked cases are in
/// `tool/synthesis_lab/prompts/write_checklist.json` and a test runs every case, so change both
/// together. The patterns, the case changes and the strips are read the way Python reads them
/// (`python_pattern.dart`); the one difference left is the first letter of a clause whose upper case
/// is two letters (`ß`, `ﬁ`, `ŉ`...).
library;

import 'later_corrections.dart';
import 'python_pattern.dart';

/// The verbs that start an instruction ("Call Marta", "Ask her about it"): a point that starts with
/// one of them, or that says `I will` and a verb, is a thing to do; "I need to" and a verb is shortened
/// to the instruction only for one of them.
const Set<String> checklistVerbs = {
    'accept', 'add', 'apologise', 'apologize', 'apply', 'approve', 'arrange', 'ask', 'assemble', 'attend', 'bake',
    'board', 'boil', 'book', 'borrow', 'brief', 'bring', 'build', 'buy', 'calculate', 'call', 'cancel', 'carry',
    'change', 'charge', 'chase', 'check', 'choose', 'chop', 'clean', 'clear', 'close', 'collect', 'commit', 'compare',
    'complete', 'confirm', 'congratulate', 'connect', 'cook', 'courier', 'cover', 'cut', 'decide', 'decline',
    'default', 'defrost', 'delete', 'deliver', 'deploy', 'describe', 'disconnect', 'do', 'donate', 'double-check',
    'download', 'draft', 'drill', 'drive', 'drop', 'edit', 'email', 'empty', 'enrol', 'enroll', 'explain', 'extend',
    'feed', 'fetch', 'file', 'fill', 'film', 'finalise', 'finalize', 'find', 'finish', 'fix', 'follow', 'forward',
    'fry', 'get', 'give', 'glue', 'go', 'grab', 'greet', 'grill', 'hang', 'harvest', 'hire', 'hold', 'hoover',
    'inform', 'install', 'invite', 'invoice', 'iron', 'keep', 'label', 'learn', 'leave', 'lend', 'let', 'lift',
    'listen', 'load', 'lock', 'look', 'loosen', 'make', 'marinate', 'measure', 'meet', 'memorise', 'memorize', 'mend',
    'mention', 'merge', 'message', 'mop', 'mount', 'move', 'mow', 'negotiate', 'notify', 'nudge', 'offer', 'oil',
    'open', 'order', 'organise', 'organize', 'pack', 'paint', 'pay', 'phone', 'photocopy', 'photograph', 'pick',
    'ping', 'plan', 'plug', 'post', 'postpone', 'practice', 'practise', 'prep', 'prepare', 'print', 'proofread',
    'prune', 'publish', 'pull', 'purchase', 'push', 'put', 'quote', 'read', 'rebook', 'reboot', 'recalculate',
    'recharge', 'recheck', 'redo', 'refill', 'refuel', 'register', 'rehearse', 'remeasure', 'remember', 'remind',
    'remove', 'rename', 'renew', 'reorder', 'replace', 'reply', 'reprint', 'reschedule', 'resend', 'reserve', 'reset',
    'respond', 'restart', 'resubmit', 'return', 'review', 'revise', 'rewrite', 'ring', 'rinse', 'run', 'sand', 'save',
    'scan', 'schedule', 'scrub', 'select', 'sell', 'send', 'set', 'sew', 'share', 'sharpen', 'ship', 'show', 'shred',
    'shut', 'sign', 'soak', 'sort', 'speak', 'start', 'stop', 'study', 'submit', 'subscribe', 'swap', 'sweep',
    'switch', 'sync', 'tag', 'take', 'talk', 'tape', 'teach', 'tell', 'test', 'text', 'thank', 'tidy', 'tighten',
    'train', 'transcribe', 'transfer', 'translate', 'try', 'turn', 'uninstall', 'unload', 'unlock', 'unpack',
    'unplug', 'unsubscribe', 'update', 'upgrade', 'upload', 'use', 'vacuum', 'validate', 'verify', 'visit', 'wait',
    'walk', 'warn', 'wash', 'watch', 'water', 'wear', 'weed', 'weigh', 'wipe', 'withdraw', 'wrap', 'write',
};

/// A second word that shows the first is not a verb of an instruction ("Call is ...", "Show of hands").
const Set<String> checklistNotSecond = {
  'is', 'are', 'was', 'were', 'has', 'have', 'had', 'will', 'would', 'can', 'could', 'should', 'may', 'might', 'did',
  'does', 'do', "isn't", "wasn't", 'of',
};

/// Verbs after `I will` that are no task: a promise to wait or to be, not a thing to do.
const Set<String> checklistNotWill = {'keep', 'stop', 'wait', 'leave', 'hold', 'remember', 'try', 'be', 'have'};

/// After "need to", "have to", "must" or "should", these are states of mind, not things to do
/// ("I have to stop doing everything myself").
const Set<String> checklistNotObliged = {
  'stop', 'feel', 'think', 'admit', 'accept', 'calm', 'relax', 'rest', 'sleep', 'breathe',
};

/// A word that leads a clause into the next ("So call Marta", "Also tell Sam"): one is taken off a
/// clause before the clause is looked at.
const String checklistLeadPattern = r'^(?:so|and|then|also|but|please|plus|or|and then|so then)\s+';

/// In the middle of a sentence the speaker says what they will or have to do: "... so I'm going to
/// ask the Pattersons". The verb is the first group.
const String checklistFirstPersonPattern =
    r"\b(?:I'm going to|I am going to|I will|I'll|I have to|I need to|I must|I should|we need to|we have to|we must|we should|we will|we'll)\s+(?!not\b|never\b)([a-z'-]+)";

/// An obligation with any subject: "Dr. Hollis must deliver ...", "the cash box has to come ...",
/// "the report must be filed". The optional "be" is the first group, the verb the second.
const String checklistObligedPattern = r"\b(?:must|has to|have to|needs to|need to)\s+(?!have\b|not\b)(be\s+)?([a-z'-]+)";

/// After "must be", only something that is done to a thing counts ("must be filed"), not a state
/// ("must be three days old"): the word has to end like a participle.
const String checklistParticiplePattern = r'(?:ed|en|ne|wn|nt|ld|id|pt|ft|ught|aid|ade|old|one)$';

/// A clause that starts with "I" or "We" and a word tells what happened ("I cleaned the kitchen, ...,
/// and put on a podcast"): the instructions-after-a-comma rule is not used on it.
const String checklistNarrationPattern = r'^(?:I|We)\s+[a-z]+';

/// "I need" and a thing ("I need at least 200 pieces of candy"): a thing to do, kept as it was said.
const String checklistNeedThingPattern = r'^(?:I|We)(?: still| really| also| just)? need (?!to\b)\S';

/// The words of each currency that are taken off a number (like its sign) when that currency was
/// never said, in any case.
const Map<String, String> checklistMoneyWords = {
  '£': 'pounds?|quid',
  r'$': 'dollars?|bucks?',
  '€': 'euros?',
  '₹': 'rupees?',
};

/// The first plain point is the opening line only when it has at least this many words: a short one
/// is the first item of a list ("Tonight: dal.") and stays a point.
const int checklistOpeningMinWords = 5;

final RegExp _need = pythonRegExp(
    r"^(?:I|We)(?: still| really| also| just)? (?:need to|have to|must|should|ought to|have got to|'ve got to|gotta) (?!not\b)(.+)$",
    ignoreCase: true,
    dotAll: true);
final RegExp _soft = pythonRegExp(r"^(?:Remember to|Don't forget to|Do not forget to|Need to|Must|Remind me to) (.+)$",
    ignoreCase: true, dotAll: true);
final RegExp _needs = pythonRegExp(r'^Need (?!to\b)', ignoreCase: true);
final RegExp _needThing = pythonRegExp(checklistNeedThingPattern, ignoreCase: true);
final RegExp _will = pythonRegExp(r"^(?:I will|I'll|I am going to|I'm going to|We will|We'll) (?!not\b|never\b)([a-z'-]+)\b(.*)$",
    ignoreCase: true, dotAll: true);
final RegExp _firstPerson = pythonRegExp(checklistFirstPersonPattern, ignoreCase: true);
final RegExp _obliged = pythonRegExp(checklistObligedPattern, ignoreCase: true);
final RegExp _participle = pythonRegExp(checklistParticiplePattern, ignoreCase: true);
final RegExp _narration = pythonRegExp(checklistNarrationPattern, ignoreCase: true);
final RegExp _lead = pythonRegExp(checklistLeadPattern, ignoreCase: true);
final RegExp _firstWords = RegExp(r"[A-Za-z'-]+");

/// A point that starts with one of these words reports something done ("Fixed the tap.") and is
/// never a thing to do, whatever else it says.
const String checklistDonePattern = r'^(?:Fixed|Done|Sorted|Booked|Paid|Sent|Ordered|Called|Finished)\b';
final RegExp _done = pythonRegExp(checklistDonePattern, ignoreCase: true);

/// The clause ends of a point: a sentence end, a dash or plus sign between spaces, a semicolon, a
/// colon followed by a space ("Ask Hockley about: courtesy car" is the clauses "Ask Hockley about"
/// and "courtesy car"; "10:30" is no end).
final RegExp _clauseEnd = pythonRegExp(r'(?<=[.?!])\s+|\s[-–+]\s|;\s|:\s');

/// The words of [text] made of ASCII letters, apostrophes and hyphens, in order.
List<String> _words(String text) => [for (final m in _firstWords.allMatches(text)) m[0]!];

/// [sentence] as a thing to do, or null when it is none: "I need to call Marta" becomes "Call
/// Marta" when the verb after "need to" is one of [checklistVerbs]; with another verb ("I need to
/// know if ...") the sentence is the task as it was said, and after "need to" a state of mind
/// ([checklistNotObliged]) is no task. "I need" and a thing is a task as it was said, and so is a sentence
/// that starts with a verb of the list (not followed by a word of [checklistNotSecond]), or says
/// anywhere what the speaker will or has to do ([checklistFirstPersonPattern]) or that something must
/// be done ([checklistObligedPattern]). Other sentences, and any of fewer than two words, are none.
String? _sentenceTask(String sentence) {
  final need = _need.firstMatch(sentence) ?? _soft.firstMatch(sentence);
  if (need != null) {
    final rest = need.group(1)!;
    final words = _words(pythonHead(rest, 40));
    final first = words.isEmpty ? null : pythonLower(words.first);
    if (first != null && checklistNotObliged.contains(first)) return null;
    return first != null && checklistVerbs.contains(first) ? pythonCapitalised(rest) : sentence;
  }
  if (_needs.hasMatch(sentence) || _needThing.hasMatch(sentence)) return sentence;
  final will = _will.firstMatch(sentence);
  if (will != null) {
    final verb = will.group(1)!;
    final lower = pythonLower(verb);
    if (checklistVerbs.contains(lower) && !checklistNotWill.contains(lower)) {
      return pythonCapitalised(verb) + will.group(2)!;
    }
  }
  final words = _words(pythonHead(sentence, 60));
  if (words.length < 2) return null;
  final first = pythonLower(words.first);
  if (first == "don't" || (first == 'do' && pythonLower(words[1]) == 'not')) return sentence;
  if (checklistVerbs.contains(first) && !checklistNotSecond.contains(pythonLower(words[1]))) return sentence;
  for (final m in _firstPerson.allMatches(sentence)) {
    final verb = pythonLower(m.group(1)!);
    if (checklistVerbs.contains(verb) && !checklistNotWill.contains(verb) && !checklistNotObliged.contains(verb)) {
      return sentence;
    }
  }
  for (final m in _obliged.allMatches(sentence)) {
    final verb = pythonLower(m.group(2)!);
    if (checklistNotObliged.contains(verb)) continue;
    if (m.group(1) != null && !_participle.hasMatch(verb)) continue;
    return sentence;
  }
  return null;
}

/// Whether [clause] holds an instruction after a comma: "If the fever is still there on Sunday, take
/// her to Dr Prakash", "Meena madam, ask her tonight". A part after a comma counts when, with a
/// leading "so", "and" and the like taken off, it has three words or more and starts with a verb of
/// the list that is no promise to wait or to be ([checklistNotWill]) and is not followed by a word
/// of [checklistNotSecond]. A clause that starts with "I" or "We" and a word tells what happened and
/// never counts ([checklistNarrationPattern]).
bool _afterComma(String clause) {
  if (_narration.hasMatch(clause)) return false;
  for (final raw in clause.split(', ').skip(1)) {
    final part = pythonStrip(raw).replaceFirst(_lead, '');
    final words = _words(pythonHead(part, 60));
    if (words.length < 3) continue;
    final first = pythonLower(words.first);
    if (checklistVerbs.contains(first) && !checklistNotWill.contains(first) && !checklistNotSecond.contains(pythonLower(words[1]))) {
      return true;
    }
  }
  return false;
}

final RegExp _leadingColon = RegExp(r'^[: ]+');

/// The thing to do [point] stands for, or null when it is no task. A point that starts with a
/// done-word ([checklistDonePattern]) is none. Otherwise it is a thing to do when any of its
/// sentences, or any clause after a dash, a colon, a semicolon or a plus sign, is one (a leading
/// "so", "and" and the like is taken off each clause first); a clause of fewer than two words never
/// is, so the label of "Phone: 0121 ..." is none, while "Ask Hockley about: courtesy car" is one.
/// A clause is also one when an instruction follows a comma in it ([_afterComma]). A point of one
/// clause that is the instruction itself is turned into it ("I need to call Marta" becomes "Call
/// Marta") and one that is a thing to do as it was said, such as "So call Marta", is kept whole; a
/// longer point is kept whole, so that what the instruction refers to stays with it.
String? taskText(String point) {
  final whole = pythonStrip(point);
  if (_done.hasMatch(whole)) return null;
  final clauses = [
    for (final part in whole.split(_clauseEnd))
      if (pythonStrip(part).isNotEmpty) pythonStrip(part).replaceFirst(_lead, ''),
  ].where((clause) => clause.isNotEmpty).toList();
  if (clauses.length == 1) {
    final clause = clauses.single;
    final task = _sentenceTask(clause);
    // A colon left at the start of the point is no part of it (": call Ana").
    if (task != null) return clause == whole.replaceFirst(_leadingColon, '') || task != clause ? task : whole;
    return _afterComma(clause) ? whole : null;
  }
  return clauses.any((clause) => _sentenceTask(pythonCapitalised(clause)) != null || _afterComma(clause)) ? whole : null;
}

/// A currency: its [sign], the pattern of its words and signs in what was said, and the pattern of
/// its words after a number of the note.
final List<({String sign, RegExp said, RegExp signAndNumber, RegExp wordAfterNumber})> _currencies = [
  for (final (sign, said) in const [
    ('£', r'£|\b(pounds?|quid|gbp|sterling)\b'),
    (r'$', r'\$|\b(dollars?|bucks?|usd)\b'),
    ('€', r'€|\b(euros?|eur)\b'),
    ('₹', r'₹|\b(rupees?|rs|inr)\b'),
  ])
    (
      sign: sign,
      said: pythonRegExp(said),
      signAndNumber: pythonRegExp('${RegExp.escape(sign)}\\s?(?=\\d)'),
      wordAfterNumber: pythonRegExp('(\\d[\\d,.]*) (?:${checklistMoneyWords[sign]})\\b', ignoreCase: true),
    ),
];

/// [note] with the currency sign, and the currency word, taken off its numbers when that currency
/// was never said in [thoughts] (the model likes to add one): "£900" becomes "900" and "900 euros"
/// becomes "900" unless a thought has the currency: "pounds", "quid", "gbp", "sterling" or the sign
/// for the pound, and so on for the dollar, the euro and the rupee. The words are taken in any case.
String stripUnsaidCurrency(String note, List<String> thoughts) {
  final said = pythonLower(thoughts.join(' '));
  var result = note;
  for (final currency in _currencies) {
    if (currency.said.hasMatch(said)) continue;
    if (result.contains(currency.sign)) result = result.replaceAll(currency.signAndNumber, '');
    result = result.replaceAllMapped(currency.wordAfterNumber, (m) => m[1]!);
  }
  return result;
}

/// The first point can stand as the opening line: a sentence of [checklistOpeningMinWords] words or
/// more, not the first item of a list.
bool _openingOk(String point) => pythonWords(point).length >= checklistOpeningMinWords;

final RegExp _taskLine = RegExp(r'^- \[[ xX]\] (.*)$', dotAll: true);

/// The note of [reply], the reply of a checklist write turn to [thoughts]: its title line; the first
/// plain point as the opening line, only when the note starts with a plain point of at least
/// [checklistOpeningMinWords] words (a shorter one, the first item of a list, stays a point); the
/// other plain points; then `**To do**` and the things to do, each as `- [ ] ...` (a point that
/// [taskText] says is a thing to do). Any other text line is kept as it is. A currency sign or word
/// that was never said is taken off first ([stripUnsaidCurrency]), then a correction by a later
/// thought whose old value still stands in another line is applied ([applyLaterCorrections]).
///
/// A reply with no line starting `- ` (paragraphs, written with the long-thought text) is returned
/// unchanged: there is nothing in it to arrange.
String arrangeChecklistNote(String reply, List<String> thoughts) {
  if (!reply.split('\n').any((line) => pythonStrip(line).startsWith('- '))) return reply;
  final text = applyLaterCorrections(thoughts.isEmpty ? reply : stripUnsaidCurrency(reply, thoughts));
  final lines = [
    for (final line in pythonStrip(text).split('\n'))
      if (pythonStrip(line).isNotEmpty) pythonStrip(line, left: false),
  ];
  if (lines.isEmpty) return text;
  final hasTitle = lines.first.startsWith('**');
  final title = hasTitle ? lines.first : null;
  final rest = hasTitle ? lines.sublist(1) : lines;
  final tasks = <String>[];
  var plain = <String>[];
  for (final line in rest) {
    final s = pythonStrip(line);
    final box = _taskLine.firstMatch(s);
    if (box != null) {
      tasks.add('- [ ] ${box.group(1)}');
      continue;
    }
    if (s.startsWith('- ')) {
      final task = taskText(pythonStrip(s.substring(2)));
      if (task != null && task.isNotEmpty) {
        tasks.add('- [ ] $task');
        continue;
      }
    }
    plain.add(s);
  }
  String? opening;
  final first = rest.map(pythonStrip).firstWhere((l) => l.isNotEmpty, orElse: () => '');
  if (plain.isNotEmpty && plain.first.startsWith('- ') && plain.first == first && _openingOk(plain.first.substring(2))) {
    opening = plain.first.substring(2);
    plain = plain.sublist(1);
  }
  final out = <String>[
    ?title,
    if (opening != null) ...['', opening],
    if (plain.isNotEmpty) ...['', ...plain],
    if (tasks.isNotEmpty) ...['', '**To do**', ...tasks],
  ];
  return pythonStrip(out.join('\n'));
}

/// The reason a checklist reply with a heading is rejected for.
const String checklistHeadingProblem = 'a heading in a checklist note';

final RegExp _headingLine = RegExp(r'^(\*\*[^*]+\*\*:?|#{1,6}\s+.+)$');

/// Why a checklist reply of points is not accepted before it is arranged, or null when it is: a
/// heading (`**Costs**` or `## Costs`) other than its title, the first line. The text for points
/// says "No headings"; one would be kept as a plain line between the points. A reply written with
/// the long-thought text is not asked this: the engine only checks a reply of points.
String? checklistReplyProblem(String reply) {
  final lines = [
    for (final line in reply.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ];
  return lines.skip(1).any(_headingLine.hasMatch) ? checklistHeadingProblem : null;
}
