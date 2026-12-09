/// Arranges the reply of a checklist write turn (see `IMPLEMENTATION.md` 4.F) into the note: a
/// title, an opening line, the points, and the things to do as boxes under `**To do**`. The model
/// only writes a title and plain points; which point is a thing to do is decided here, in code,
/// by looking at the words of the point (`taskText`). Pure Dart. A port of `arrange` and its
/// helpers in `tool/synthesis_lab/fastlab/w_todo10.py`, line for line; the lists and the worked
/// cases are in `tool/synthesis_lab/prompts/write_checklist.json` and a test runs every case, so
/// change both together.
library;

import 'dart:math' as math;

import 'later_corrections.dart';

/// The verbs that start an instruction ("Call Marta", "Ask her about it"): a point that starts with
/// one of them, or that says `I will` and a verb, is a thing to do; "I need to" and a verb is shortened
/// to the instruction only for one of them.
const Set<String> checklistVerbs = {
    'add', 'apply', 'arrange', 'ask', 'attend', 'bake', 'board', 'book', 'borrow', 'bring', 'buy', 'call', 'cancel',
    'change', 'charge', 'chase', 'check', 'chop', 'clean', 'collect', 'compare', 'complete', 'confirm', 'cook',
    'courier', 'cover', 'cut', 'decide', 'default', 'deliver', 'do', 'double-check', 'download', 'draft', 'drill',
    'drive', 'drop', 'email', 'empty', 'feed', 'fetch', 'file', 'fill', 'finalise', 'finalize', 'find', 'finish',
    'fix', 'follow', 'get', 'give', 'go', 'grab', 'hang', 'hold', 'install', 'invite', 'invoice', 'keep', 'label',
    'learn', 'leave', 'lend', 'load', 'look', 'make', 'measure', 'meet', 'mention', 'message', 'mount', 'move',
    'offer', 'order', 'organise', 'organize', 'pack', 'paint', 'pay', 'phone', 'pick', 'plan', 'post', 'practice',
    'practise', 'prepare', 'print', 'push', 'put', 'quote', 'read', 'rebook', 'recheck', 'redo', 'refill',
    'register', 'remember', 'remind', 'remove', 'renew', 'reorder', 'replace', 'reply', 'reschedule', 'resend',
    'return', 'review', 'revise', 'ring', 'sand', 'schedule', 'send', 'set', 'share', 'show', 'sign', 'sort',
    'speak', 'start', 'stop', 'study', 'submit', 'swap', 'switch', 'tag', 'take', 'talk', 'tell', 'test', 'text',
    'tidy', 'transfer', 'try', 'turn', 'unload', 'update', 'upload', 'use', 'visit', 'wait', 'walk', 'wash', 'watch',
    'water', 'wear', 'wrap', 'write',
};

/// A second word that shows the first is not a verb of an instruction ("Call is ...", "Show of hands").
const Set<String> checklistNotSecond = {
  'is', 'are', 'was', 'were', 'has', 'have', 'had', 'will', 'would', 'can', 'could', 'should', 'may', 'might', 'did',
  'does', 'do', "isn't", "wasn't", 'of',
};

/// Verbs after `I will` that are no task: a promise to wait or to be, not a thing to do.
const Set<String> checklistNotWill = {'keep', 'stop', 'wait', 'leave', 'hold', 'remember', 'try', 'be', 'have'};

// The patterns of Python's `re` as in the lab, with `re.I | re.S`. In Dart `\b` is ASCII only
// (Python's is Unicode); no case of the lab differs.
final RegExp _need = RegExp(
    r"^(?:I|We)(?: still| really| also| just)? (?:need to|have to|must|should|ought to|have got to|'ve got to|gotta) (?!not\b)(.+)$",
    caseSensitive: false,
    dotAll: true);
final RegExp _soft = RegExp(r"^(?:Remember to|Don't forget to|Do not forget to|Need to|Must|Remind me to) (.+)$",
    caseSensitive: false, dotAll: true);
final RegExp _needs = RegExp(r'^Need (?!to\b)', caseSensitive: false);
final RegExp _will = RegExp(r"^(?:I will|I'll|I am going to|I'm going to|We will|We'll) (?!not\b|never\b)([a-z'-]+)\b(.*)$",
    caseSensitive: false, dotAll: true);
final RegExp _firstWords = RegExp(r"[A-Za-z'-]+");

/// A point that starts with one of these words reports something done ("Fixed the tap.") and is
/// never a thing to do, whatever else it says.
const String checklistDonePattern = r'^(?:Fixed|Done|Sorted|Booked|Paid|Sent|Ordered|Called|Finished)\b';
final RegExp _done = RegExp(checklistDonePattern, caseSensitive: false);

/// The clause ends of a point: a sentence end, a dash or plus sign between spaces, a semicolon, a
/// colon followed by a space ("Ask Hockley about: courtesy car" is the clauses "Ask Hockley about"
/// and "courtesy car"; "10:30" is no end).
final RegExp _clauseEnd = RegExp(r'(?<=[.?!])\s+|\s[-–+]\s|;\s|:\s');

String _capitalised(String text) => text[0].toUpperCase() + text.substring(1);

/// [sentence] as a thing to do, or null when it is none: "I need to call Marta" becomes "Call
/// Marta" when the verb after "need to" is one of [checklistVerbs]; with another verb ("I need to
/// know if ...") the sentence is the task as it was said. A sentence of fewer than two words is
/// never a task.
String? _sentenceTask(String sentence) {
  final need = _need.firstMatch(sentence) ?? _soft.firstMatch(sentence);
  if (need != null) {
    final rest = need.group(1)!;
    final first = _firstWords.firstMatch(rest.substring(0, math.min(40, rest.length)));
    return first != null && checklistVerbs.contains(first[0]!.toLowerCase()) ? _capitalised(rest) : sentence;
  }
  if (_needs.hasMatch(sentence)) return sentence;
  final will = _will.firstMatch(sentence);
  if (will != null) {
    final verb = will.group(1)!;
    final lower = verb.toLowerCase();
    if (checklistVerbs.contains(lower) && !checklistNotWill.contains(lower)) {
      return _capitalised(verb) + will.group(2)!;
    }
  }
  final words = [for (final m in _firstWords.allMatches(sentence.substring(0, math.min(60, sentence.length)))) m[0]!];
  if (words.length < 2) return null;
  final first = words.first.toLowerCase();
  if (first == "don't" || (first == 'do' && words[1].toLowerCase() == 'not')) return sentence;
  if (checklistVerbs.contains(first) && !checklistNotSecond.contains(words[1].toLowerCase())) return sentence;
  return null;
}

/// The thing to do [point] stands for, or null when it is no task. A point that starts with a
/// done-word ([checklistDonePattern]) is none. Otherwise it is a thing to do when any of its
/// sentences, or any clause after a dash, a colon, a semicolon or a plus sign, is one; a clause of
/// fewer than two words never is, so the label of "Phone: 0121 ..." is none, while "Ask Hockley
/// about: courtesy car" is one. A point of one clause is turned into the instruction ("I need to
/// call Marta" becomes "Call Marta"); a longer point is kept whole, so that what the instruction
/// refers to stays with it.
String? taskText(String point) {
  final whole = point.trim();
  if (_done.hasMatch(whole)) return null;
  final clauses = [
    for (final part in whole.split(_clauseEnd))
      if (part.trim().isNotEmpty) part.trim(),
  ];
  if (clauses.length == 1) return _sentenceTask(clauses.single);
  return clauses.any((clause) => _sentenceTask(_capitalised(clause)) != null) ? whole : null;
}

const Map<String, String> _currencies = {
  '£': r'£|\b(pounds?|quid|gbp|sterling)\b',
  r'$': r'\$|\b(dollars?|bucks?|usd)\b',
  '€': r'€|\b(euros?|eur)\b',
  '₹': r'₹|\b(rupees?|rs|inr)\b',
};

/// [note] with the currency sign taken off its numbers when that currency was never said in
/// [thoughts] (the model likes to add one): "£900" becomes "900" unless a thought has "pounds",
/// "quid", "gbp", "sterling" or the sign itself.
String stripUnsaidCurrency(String note, List<String> thoughts) {
  final said = thoughts.join(' ').toLowerCase();
  var result = note;
  for (final MapEntry(key: sign, value: pattern) in _currencies.entries) {
    if (result.contains(sign) && !RegExp(pattern).hasMatch(said)) {
      result = result.replaceAll(RegExp('${RegExp.escape(sign)}\\s?(?=\\d)'), '');
    }
  }
  return result;
}

final RegExp _taskLine = RegExp(r'^- \[[ xX]\] (.*)$');

/// The note of [reply], the reply of a checklist write turn to [thoughts]: its title line; the first
/// plain point as the opening line, only when the note starts with a plain point; the other plain
/// points; then `**To do**` and the things to do, each as `- [ ] ...` (a point that [taskText] says
/// is a thing to do). Any other text line is kept as it is. A currency sign that was never said
/// is taken off first ([stripUnsaidCurrency]), then a correction by a later thought whose old value
/// still stands in another line is applied ([applyLaterCorrections]).
///
/// A reply with no line starting `- ` (paragraphs, written with the long-thought text) is returned
/// unchanged: there is nothing in it to arrange.
String arrangeChecklistNote(String reply, List<String> thoughts) {
  if (!reply.split('\n').any((line) => line.trim().startsWith('- '))) return reply;
  final text = applyLaterCorrections(thoughts.isEmpty ? reply : stripUnsaidCurrency(reply, thoughts));
  final lines = [
    for (final line in text.trim().split('\n'))
      if (line.trim().isNotEmpty) line.trimRight(),
  ];
  if (lines.isEmpty) return text;
  final hasTitle = lines.first.startsWith('**');
  final title = hasTitle ? lines.first : null;
  final rest = hasTitle ? lines.sublist(1) : lines;
  final tasks = <String>[];
  var plain = <String>[];
  for (final line in rest) {
    final s = line.trim();
    final box = _taskLine.firstMatch(s);
    if (box != null) {
      tasks.add('- [ ] ${box.group(1)}');
      continue;
    }
    if (s.startsWith('- ')) {
      final task = taskText(s.substring(2).trim());
      if (task != null && task.isNotEmpty) {
        tasks.add('- [ ] $task');
        continue;
      }
    }
    plain.add(s);
  }
  String? opening;
  final first = rest.map((l) => l.trim()).firstWhere((l) => l.isNotEmpty, orElse: () => '');
  if (plain.isNotEmpty && plain.first.startsWith('- ') && plain.first == first) {
    opening = plain.first.substring(2);
    plain = plain.sublist(1);
  }
  final out = <String>[
    ?title,
    if (opening != null) ...['', opening],
    if (plain.isNotEmpty) ...['', ...plain],
    if (tasks.isNotEmpty) ...['', '**To do**', ...tasks],
  ];
  return out.join('\n').trim();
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
