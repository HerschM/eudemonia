/// Repairs a correction given by a later thought ("Thursday at 3, not 2"; "it is 75 people, not
/// 90") when the old value still stands in another line of the note: the old value there is replaced
/// by the new one and ", not" with the old value is taken off the correcting line. Only numbers
/// (with their endings) and weekdays, and only when the old value stands beside the same word as the
/// new one ("at 2" / "at 3"; "90 people" / "75 people"), so that another, unrelated number is never
/// touched. Pure Dart. A port of `tool/synthesis_lab/fastlab/later.py`, line for line; the patterns
/// and the worked cases are in `tool/synthesis_lab/prompts/write_checklist.json` and a test runs
/// every case, so change both together.
library;

/// A weekday, as written in the lab (Python `re`).
const String laterDayPattern = r'(?:Mon|Tues|Wednes|Thurs|Fri|Satur|Sun)day';

/// A number with its ending (`3`, `1,800`, `10:30`, `£40`, `75%`, `29th`, `2pm`), as written in the lab.
const String laterNumberPattern = r'[£$€₹]?\d(?:[\d,.:]*\d)?(?:st|nd|rd|th|%|am|pm|mm|cm|k)?';

const String _value = '(?:$laterNumberPattern|$laterDayPattern)';

/// A value followed by ", not" and another value: the word before the first value (`before`), the
/// first value (`x`), up to two words after it (`mid`), the second value (`y`). As written in the lab.
const String laterPairPattern =
    '(?:(?P<before>[A-Za-z]+) )?(?P<x>$_value)(?P<mid>(?: [A-Za-z]+){0,2}?), not (?:the |at |on )?(?P<y>$_value)(?![\\d,.:]*\\d)';

// Dart differs from Python's `re` in two ways: a named group is `(?<name>...)`, not `(?P<name>...)`,
// and `\d` and `\w` match ASCII only, where Python's match every Unicode digit and letter. With
// `unicode: true` the patterns of the lab are used as they stand, only `(?P<` becomes `(?<` and
// `\d` becomes `\p{Nd}`; `\w` (only in the neighbour tests below) is written `[\p{L}\p{N}_]`.
RegExp _fromPython(String pattern) =>
    RegExp(pattern.replaceAll('(?P<', '(?<').replaceAll(r'\d', r'\p{Nd}'), unicode: true);

final RegExp _pair = _fromPython(laterPairPattern);
final RegExp _wordBefore = RegExp(r'([A-Za-z]+) $');
final RegExp _wordAfter = RegExp(r'^ ([A-Za-z]+)');

/// The places in [line] where [value] stands as a whole value: not after a letter, a digit, an
/// underscore, a currency sign or a separator (`.`, `,`, `:`), and not before a letter, a digit, an
/// underscore or a separator that is followed by a digit (so not inside a longer number or word).
List<RegExpMatch> _occurrences(String line, String value) => RegExp(
        r'(?<![\p{L}\p{N}_.,:£$€₹])' + RegExp.escape(value) + r'(?!\p{Nd}|[,.:]\p{Nd}|[\p{L}\p{N}_])',
        unicode: true)
    .allMatches(line)
    .toList();

/// [note] with the corrections of later thoughts applied, or [note] itself when there is nothing to
/// correct. A correcting line holds a new value and, after ", not", an old one ("... at 3, not 2").
/// When the old value stands in another line directly after the word that stands before the new
/// value (or directly before the word that stands after it), it becomes the new value there and
/// ", not" with the old value is taken off the correcting line. The words are compared in lower case.
String applyLaterCorrections(String note) {
  final lines = note.split('\n');
  var changed = false;
  for (var i = 0; i < lines.length; i++) {
    for (final pair in _pair.allMatches(lines[i]).toList()) {
      final x = pair.namedGroup('x')!;
      final y = pair.namedGroup('y')!;
      if (x.toLowerCase() == y.toLowerCase()) continue;
      final before = (pair.namedGroup('before') ?? '').toLowerCase();
      final after = (pair.namedGroup('mid') ?? '').trim().split(' ').first.toLowerCase();
      var fixed = false;
      for (var j = 0; j < lines.length; j++) {
        if (j == i) continue;
        var other = lines[j];
        for (final o in _occurrences(other, y).reversed) {
          final b = _wordBefore.firstMatch(other.substring(0, o.start));
          final a = _wordAfter.firstMatch(other.substring(o.end));
          if ((before.isNotEmpty && b != null && b[1]!.toLowerCase() == before) ||
              (after.isNotEmpty && a != null && a[1]!.toLowerCase() == after)) {
            other = other.substring(0, o.start) + x + other.substring(o.end);
            fixed = true;
          }
        }
        lines[j] = other;
      }
      if (fixed) {
        // Python's `str.replace(text, kept, 1)`: the first place the matched text stands in the line as
        // it is now (an earlier correction of the same line may have changed it).
        final text = pair[0]!;
        final at = lines[i].indexOf(text);
        if (at >= 0) {
          lines[i] = lines[i].replaceRange(at, at + text.length, text.substring(0, text.indexOf(', not ')));
        }
        changed = true;
      }
    }
  }
  return changed ? lines.join('\n') : note;
}
