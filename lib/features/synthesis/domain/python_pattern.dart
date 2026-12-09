/// The few places where Dart reads text differently from Python, for the ports of the fast lab
/// (`tool/synthesis_lab/fastlab/`) that must come out exactly as the Python they were written from:
/// in Python `\d`, `\b` and `\s` know every script, `strip()` and `split()` use the same whitespace,
/// and slices and `upper()` work on code points. In Dart `\d`, `\b` and `\s` are narrower or
/// different, `trim()` has another whitespace set, and indices count UTF-16 units. Pure Dart.
library;

/// Python's whitespace (`str.isspace()`, which `\s`, `strip()` and `split()` use), as the inside of
/// a class: the ASCII whitespace, the separators `U+001C` to `U+001F`, `U+0085`, `U+00A0`, and the
/// Unicode space, line and paragraph separators. Not the byte order mark, which Dart's `trim()` takes.
const String pythonWhitespace = r'\t\n\x0b\x0c\r\x1c-\x1f \x85\xa0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000';

// Python's `\w` is a letter, a digit of any script or an underscore (`str.isalnum()` or `_`).
const String _wordCharacter = r'[\p{L}\p{N}_]';
const String _boundary = '(?:(?<=$_wordCharacter)(?!$_wordCharacter)|(?<!$_wordCharacter)(?=$_wordCharacter))';

final RegExp _escape = RegExp(r'\\(.)', dotAll: true);

/// With `re.I` Python reads `İ` (dotted capital) and `ı` (dotless) as an `i`, which Dart does not:
/// every `i` or `I` of [pattern], and every character class that holds one, gets both. Escapes are
/// left alone.
String _withTurkishI(String pattern) {
  final out = StringBuffer();
  var i = 0;
  while (i < pattern.length) {
    final c = pattern[i];
    if (c == r'\') {
      out.write(pattern.substring(i, i + 2));
      i += 2;
    } else if (c == '[') {
      var end = i + 1;
      while (end < pattern.length && pattern[end] != ']') {
        end += pattern[end] == r'\' ? 2 : 1;
      }
      var body = pattern.substring(i + 1, end);
      if (body.contains(RegExp('[iI]|a-z|A-Z'))) {
        // At the start of the class, where a `-` at its end cannot turn them into a range.
        body = body.startsWith('^') ? '^ıİ${body.substring(1)}' : 'ıİ$body';
      }
      out.write('[$body]');
      i = end + 1;
    } else if (pattern.startsWith('(?', i)) {
      // The start of a group (`(?:`, `(?=`, `(?!`, `(?<=`, `(?<!`): nothing in it is a letter to read.
      final length = pattern.startsWith('(?<', i) ? 4 : 3;
      out.write(pattern.substring(i, i + length));
      i += length;
    } else {
      out.write(c == 'i' || c == 'I' ? '[iIıİ]' : c);
      i++;
    }
  }
  return out.toString();
}

/// [pattern], written for Python's `re`, as a [RegExp] that matches the way Python does: `\d` is any
/// decimal digit, `\b` a boundary of letters, digits and underscores of any script, `\s` and `\S`
/// Python's whitespace ([pythonWhitespace]); the flags are `re.I` and `re.S`. Every other escape is
/// left as it stands. The pattern is compiled in Unicode mode, where a letter and its case variants
/// (also `\u017F` for `s` and `\u212A` for `k`, as in Python) are one; with [ignoreCase] `İ` and `ı`
/// are an `i` too. Only for patterns that use `\d`, `\b`, `\s` and `\S` outside a character class, or
/// `\d` inside one, and have no named group; the patterns of the lab do.
RegExp pythonRegExp(String pattern, {bool ignoreCase = false, bool dotAll = false}) => RegExp(
      (ignoreCase ? _withTurkishI(pattern) : pattern).replaceAllMapped(_escape, (m) {
        return switch (m[1]) {
          'd' => r'\p{Nd}',
          'b' => _boundary,
          's' => '[$pythonWhitespace]',
          'S' => '[^$pythonWhitespace]',
          _ => m[0]!,
        };
      }),
      unicode: true,
      caseSensitive: !ignoreCase,
      dotAll: dotAll,
    );

bool _isSpace(int unit) => switch (unit) {
      >= 0x09 && <= 0x0d || >= 0x1c && <= 0x20 || 0x85 || 0xa0 || 0x1680 => true,
      >= 0x2000 && <= 0x200a || 0x2028 || 0x2029 || 0x202f || 0x205f || 0x3000 => true,
      _ => false,
    };

/// Python's `text.strip()` (`left` and `right` choose the ends: `lstrip()`, `rstrip()`).
String pythonStrip(String text, {bool left = true, bool right = true}) {
  var start = 0;
  var end = text.length;
  if (left) {
    while (start < end && _isSpace(text.codeUnitAt(start))) {
      start++;
    }
  }
  if (right) {
    while (end > start && _isSpace(text.codeUnitAt(end - 1))) {
      end--;
    }
  }
  return text.substring(start, end);
}

final RegExp _spaces = pythonRegExp(r'\s+');

/// Python's `text.split()`: the runs of what is not whitespace.
List<String> pythonWords(String text) => [
      for (final word in text.split(_spaces))
        if (word.isNotEmpty) word,
    ];

/// Python's `text.lower()`: Dart's `toLowerCase()` with the one letter it maps differently, `İ`
/// (Python gives `i` and a combining dot above, Dart `i`).
String pythonLower(String text) => text.replaceAll('\u0130', 'i\u0307').toLowerCase();

/// Python's `text[:count]`: the first [count] code points.
String pythonHead(String text, int count) =>
    text.length <= count ? text : String.fromCharCodes(text.runes.take(count));

/// Python's `text[0].upper() + text[1:]` for a text that is not empty: the first code point in
/// upper case, the rest as it is. Not exact for the few letters whose upper case is two letters
/// (`ß`, `ﬁ`, `ŉ`...): Python gives `SS`, Dart leaves the letter as it is.
String pythonCapitalised(String text) {
  final first = text.runes.first;
  return String.fromCharCode(first).toUpperCase() + text.substring(first > 0xFFFF ? 2 : 1);
}
