/// Carries the ticks of a checklist note over to its rewrite (see `IMPLEMENTATION.md` 4.F): the
/// things to do the user ticked off must stay ticked when the note is written again. Pure Dart.
library;

final RegExp _tickedLine = RegExp(r'^[-*]\s+\[[xX]\]\s+(.+)$');
final RegExp _openLine = RegExp(r'^[-*]\s+\[ \]\s+(.+)$');
final RegExp _todoHeading = RegExp(r'^\*\*to do\*\*:?$', caseSensitive: false);

/// A task of the old note and a task of the new one are the same thing to do when their words are
/// this much alike (the share of all their words of at least four letters that both have).
const double minTaskOverlap = 0.6;

/// The words of [text], lower case, as letters and digits only.
final RegExp _wordPattern = RegExp(r'[\p{L}\p{N}]+', unicode: true);

String _letters(String text) => _wordPattern.allMatches(text.toLowerCase()).map((m) => m[0]!).join();

Set<String> _longWords(String text) => {
      for (final m in _wordPattern.allMatches(text.toLowerCase()))
        if (m[0]!.length >= 4) m[0]!,
    };

/// How alike [a] and [b] are by their words of four letters or more (Jaccard: shared over all);
/// 0 when neither has one.
double _overlap(String a, String b) {
  final x = _longWords(a);
  final y = _longWords(b);
  final all = x.union(y).length;
  return all == 0 ? 0 : x.intersection(y).length / all;
}

/// [newNote], the rewrite of [oldNote], with every task the user ticked in [oldNote] (`- [x] ...`,
/// any case of x) ticked again. The ticked task looks for the unticked task of [newNote] it matches
/// best: the same text in lower case and reduced to letters and digits, or else the one whose words
/// of four letters or more overlap most, when that is at least [minTaskOverlap]. A task of
/// [newNote] is matched at most once, in the order of the ticks of [oldNote]; the match keeps its
/// new wording and gets the tick.
///
/// A ticked task that matches nothing is, with [keepUnmatched], added with its tick at the end of
/// the `**To do**` section of [newNote] (created at the end when it has none); otherwise it is
/// dropped. An [oldNote] without a ticked task leaves [newNote] unchanged.
String carryTicks(String oldNote, String newNote, {required bool keepUnmatched}) {
  final ticked = [
    for (final line in oldNote.split('\n'))
      if (_tickedLine.firstMatch(line.trim()) case final m?) m.group(1)!.trim(),
  ];
  if (ticked.isEmpty) return newNote;
  final lines = newNote.split('\n');
  final open = <int, String>{
    for (var i = 0; i < lines.length; i++)
      if (_openLine.firstMatch(lines[i].trim()) case final m?) i: m.group(1)!.trim(),
  };
  final unmatched = <String>[];
  for (final task in ticked) {
    final index = _bestMatch(task, open);
    if (index == null) {
      unmatched.add(task);
      continue;
    }
    open.remove(index);
    lines[index] = lines[index].replaceFirst('[ ]', '[x]');
  }
  if (keepUnmatched && unmatched.isNotEmpty) _appendTicked(lines, unmatched);
  return lines.join('\n');
}

/// How the ticks of a session's note carry over to the note the model wrote to replace it (see
/// [carryTicksOnRewrite]).
enum TickCarry {
  /// None: the note is stored as written (a note edited by hand, or made without the model).
  none,

  /// A ticked task whose text no longer appears is dropped: something was taken away or changed (a
  /// thought was edited, deleted or moved out, the style or the folder changed, or the note was
  /// written again).
  dropUnmatched,

  /// A ticked task whose text no longer appears is kept, ticked, at the end of the list: only
  /// thoughts were added, so nothing the user ticked was taken away.
  keepUnmatched,
}

/// [carryTicks] for [newNote], a note the model wrote to replace [oldNote]. A tick that [newNote]
/// already shows (a note that kept [oldNote] and had text added after it) is not carried a second
/// time: the ticked tasks of [oldNote] are first matched against the ticked tasks of [newNote], by
/// their letters and digits (by their text when they have none), each of them once, and only the
/// ticks left over are carried. [oldNote] and [newNote] without any left over: [newNote] exactly.
String carryTicksOnRewrite(String oldNote, String newNote, {required bool keepUnmatched}) {
  final shown = [
    for (final line in newNote.split('\n'))
      if (_tickedLine.firstMatch(line.trim()) case final m?) _sameTask(m.group(1)!.trim()),
  ];
  final left = <String>[];
  for (final line in oldNote.split('\n')) {
    final m = _tickedLine.firstMatch(line.trim());
    if (m == null) continue;
    final task = m.group(1)!.trim();
    if (!shown.remove(_sameTask(task))) left.add(task);
  }
  if (left.isEmpty) return newNote;
  return carryTicks([for (final task in left) '- [x] $task'].join('\n'), newNote, keepUnmatched: keepUnmatched);
}

/// What makes two ticked tasks the same one: their letters and digits, or their text without any.
String _sameTask(String task) {
  final letters = _letters(task);
  return letters.isEmpty ? task : letters;
}

/// The line of [open] (line index to task text) that [task] matches best, or null.
int? _bestMatch(String task, Map<int, String> open) {
  final letters = _letters(task);
  int? best;
  var bestOverlap = 0.0;
  for (final MapEntry(key: index, value: text) in open.entries) {
    if (letters.isNotEmpty && _letters(text) == letters) return index;
    final overlap = _overlap(task, text);
    if (overlap >= minTaskOverlap && overlap > bestOverlap) {
      best = index;
      bestOverlap = overlap;
    }
  }
  return best;
}

/// Adds [tasks] as ticked tasks to [lines] after the last task of the `**To do**` section, or in a
/// new section at the end when [lines] has none.
void _appendTicked(List<String> lines, List<String> tasks) {
  final ticked = [for (final task in tasks) '- [x] $task'];
  final heading = lines.indexWhere((l) => _todoHeading.hasMatch(l.trim()));
  if (heading < 0) {
    while (lines.isNotEmpty && lines.last.trim().isEmpty) {
      lines.removeLast();
    }
    lines.addAll([if (lines.isNotEmpty) '', '**To do**', ...ticked]);
    return;
  }
  var end = heading + 1;
  while (end < lines.length && (_openLine.hasMatch(lines[end].trim()) || _tickedLine.hasMatch(lines[end].trim()))) {
    end++;
  }
  lines.insertAll(end, ticked);
}
