/// Joins two checklist notes (see `IMPLEMENTATION.md` 4.F) into one: the pieces of a session too
/// long for one write turn, and a note appended to a long note. Pure Dart. A checklist note is
/// what `arrangeChecklistNote` makes: a title, an opening line, points, and the things to do as
/// boxes under `**To do**`; a piece written with the long-thought text is paragraphs.
library;

final RegExp _taskLine = RegExp(r'^[-*]\s+\[([ xX])\]\s+(.+)$');
final RegExp _todoHeading = RegExp(r'^\*\*to do\*\*:?$', caseSensitive: false);
final RegExp _headingLine = RegExp(r'^(\*\*[^*]+\*\*:?|#{1,6}\s+.+)$');

/// The parts of a checklist note.
class _Parts {
  /// The first line when it starts with `**`.
  String? title;

  /// The first text line before any point or task, and only in a note that has points or tasks.
  String? opening;
  final List<String> points = [];

  /// The text that is neither the opening, a point nor a task, one entry for each block of lines.
  final List<String> paragraphs = [];
  final List<({bool done, String text})> tasks = [];

  /// Whether the note has a heading other than its title and `**To do**`: it is not a checklist note.
  bool foreign = false;

  _Parts();

  /// The parts of [note].
  _Parts.of(String note) {
    final lines = note.trim().split(RegExp(r'\r\n|\r|\n'));
    final hasTitle = lines.first.trim().startsWith('**') && !_todoHeading.hasMatch(lines.first.trim());
    if (hasTitle) title = lines.first.trim();
    final leading = <String>[];
    final later = <String>[];
    var structured = false;
    final block = <String>[];
    void endBlock() {
      if (block.isEmpty) return;
      (structured ? later : leading).add(block.join('\n'));
      block.clear();
    }

    for (final raw in lines.skip(hasTitle ? 1 : 0)) {
      final line = raw.trim();
      if (line.isEmpty) {
        endBlock();
        continue;
      }
      final task = _taskLine.firstMatch(line);
      if (task != null) {
        endBlock();
        structured = true;
        tasks.add((done: task.group(1) != ' ', text: task.group(2)!.trim()));
      } else if (line.startsWith('- ')) {
        endBlock();
        structured = true;
        points.add(line.substring(2).trim());
      } else if (_todoHeading.hasMatch(line)) {
        endBlock();
        structured = true;
      } else {
        if (_headingLine.hasMatch(line)) foreign = true;
        block.add(line);
      }
    }
    endBlock();
    // Paragraphs that stand alone are all paragraphs; with points or tasks, the first text before
    // them is the opening line.
    if (structured && leading.isNotEmpty) opening = leading.removeAt(0);
    paragraphs.addAll([...leading, ...later]);
  }

  String get text => [
        ?title,
        if (opening != null) ...['', opening!],
        if (points.isNotEmpty) ...['', for (final p in points) '- $p'],
        if (paragraphs.isNotEmpty) ...['', paragraphs.join('\n\n')],
        if (tasks.isNotEmpty) ...['', '**To do**', for (final t in tasks) '- [${t.done ? 'x' : ' '}] ${t.text}'],
      ].join('\n').trim();
}

/// [first] and [second], two checklist notes, as one: the title and the opening line of [first];
/// its points, then the opening line of [second] as a point (when it has one), then the points of
/// [second]; any paragraphs of either, in order, after the points; and one `**To do**` section
/// with the tasks of [first] and then those of [second], each with its own `[ ]` or `[x]`. The
/// title of [second] is dropped.
///
/// A note with a heading other than its title and `**To do**` is not a checklist note (a note
/// written in another form before the form of the model changed): the two are then kept as they
/// are, one after the other, and the title of [second] reads as a heading.
String joinChecklistNotes(String first, String second) {
  if (first.trim().isEmpty) return second.trim();
  if (second.trim().isEmpty) return first.trim();
  final a = _Parts.of(first);
  final b = _Parts.of(second);
  if (a.foreign || b.foreign) return '$first\n\n$second';
  final opening = b.opening;
  return (_Parts()
        ..title = a.title
        ..opening = a.opening
        ..points.addAll([...a.points, ?opening, ...b.points])
        ..paragraphs.addAll([...a.paragraphs, ...b.paragraphs])
        ..tasks.addAll([...a.tasks, ...b.tasks]))
      .text;
}
