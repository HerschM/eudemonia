import 'package:eudaemonia/features/synthesis/domain/python_pattern.dart';
import 'package:flutter_test/flutter_test.dart';

// The helpers are what the ports of the fast lab use to read text the way Python does (`\d`, `\b`,
// `\s`, `strip`, `split`, slices and `upper` all work on Unicode code points there).

// Every code point for which Python's `str.isspace()` (and so `\s` and `strip()`) is true.
const List<int> _pythonSpace = [
  0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x1c, 0x1d, 0x1e, 0x1f, 0x20, 0x85, 0xa0, 0x1680, //
  0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200a,
  0x2028, 0x2029, 0x202f, 0x205f, 0x3000,
];

void main() {
  group('pythonRegExp', () {
    test('\\s is the whitespace of Python: every code point, no more and no less', () {
      final space = pythonRegExp(r'^\s$');
      final notSpace = pythonRegExp(r'^\S$');
      final spaces = <int>[];
      var notSpaces = 0;
      for (var c = 0; c <= 0x10FFFF; c++) {
        if (c >= 0xD800 && c <= 0xDFFF) continue;
        final char = String.fromCharCode(c);
        if (space.hasMatch(char)) spaces.add(c);
        if (notSpace.hasMatch(char)) notSpaces++;
      }
      expect(spaces, _pythonSpace);
      expect(notSpaces, 0x110000 - 0x800 - _pythonSpace.length);
    });

    test('\\d matches any decimal digit, \\b is a boundary of letters and digits of any script', () {
      expect(pythonRegExp(r'^\d+$').hasMatch('٣٠'), isTrue);
      expect(RegExp(r'^\d+$').hasMatch('٣٠'), isFalse);
      expect(pythonRegExp(r'ask\b').hasMatch('ask é'), isTrue);
      expect(pythonRegExp(r'ask\b').hasMatch('askéé'), isFalse, reason: 'é continues the word');
      expect(pythonRegExp(r'ask\b').hasMatch('ask_'), isFalse, reason: 'an underscore continues the word');
      expect(pythonRegExp(r'ask\b').hasMatch('ask٣'), isFalse, reason: 'a digit continues the word');
      expect(pythonRegExp(r'\bask').hasMatch('éask'), isFalse);
      expect(pythonRegExp(r'\bask').hasMatch('-ask'), isTrue);
      expect(pythonRegExp(r'\bask\b').hasMatch('ask'), isTrue);
    });

    test('the digits of a class are Unicode too', () {
      expect(pythonRegExp(r'^(\d[\d,.]*)$').firstMatch('٣,٨٠٠')![1], '٣,٨٠٠');
    });

    test('a backslash that is escaped itself is not read as an escape', () {
      expect(pythonRegExp(r'\\d').hasMatch(r'\d'), isTrue);
      expect(pythonRegExp(r'\\d').hasMatch('5'), isFalse);
      expect(pythonRegExp(r'\$\s?(?=\d)').hasMatch(r'$ 5'), isTrue);
    });

    test('ignoreCase reads the dotted and dotless i, the long s and the Kelvin sign as Python does', () {
      expect(pythonRegExp(r'^[a-z]+$', ignoreCase: true).hasMatch('t\u0131m\u0130'), isTrue);
      expect(pythonRegExp(r'^i will$', ignoreCase: true).hasMatch('\u0130 will'), isTrue);
      expect(pythonRegExp(r'^I will$', ignoreCase: true).hasMatch('\u0131 will'), isTrue);
      expect(pythonRegExp(r'^(?:going|id)$', ignoreCase: true).hasMatch('go\u0131ng'), isTrue);
      expect(pythonRegExp(r'^(?<=^)[^i]x$', ignoreCase: true).hasMatch('\u0130x'), isFalse, reason: 'a class that excludes i excludes them');
      expect(pythonRegExp(r'^[a-z]+$', ignoreCase: true).hasMatch('\u212aeep'), isTrue);
      expect(pythonRegExp(r'^sort$', ignoreCase: true).hasMatch('\u017fort'), isTrue);
      expect(pythonRegExp(r'^i will$').hasMatch('\u0130 will'), isFalse, reason: 'only with ignoreCase');
    });

    test('ignoreCase and dotAll are as re.I and re.S', () {
      expect(pythonRegExp(r'^we need', ignoreCase: true).hasMatch('We NEED to'), isTrue);
      expect(pythonRegExp(r'^we need').hasMatch('We need to'), isFalse);
      expect(pythonRegExp(r'^a(.+)$', dotAll: true).hasMatch('a b\nc'), isTrue);
      expect(pythonRegExp(r'^a(.+)$').hasMatch('a b\nc'), isFalse);
    });
  });

  group('pythonStrip, pythonWords', () {
    test('strip takes off the whitespace of Python, never the byte order mark', () {
      expect(pythonStrip('\u001c\u0085 \u3000a b\u2003\u00a0'), 'a b');
      expect(pythonStrip('\u{feff}a\u{feff}'), '\u{feff}a\u{feff}');
      expect(pythonStrip('  a  ', right: false), 'a  ');
      expect(pythonStrip('  a  ', left: false), '  a');
      expect(pythonStrip(' \t\n'), '');
      expect(pythonStrip(''), '');
    });

    test('words are the runs of what is not whitespace', () {
      expect(pythonWords(' a\u00a0 b\u2003c\n'), ['a', 'b', 'c']);
      expect(pythonWords('   '), isEmpty);
      expect(pythonWords(''), isEmpty);
    });
  });

  group('pythonLower', () {
    test('lower-cases as Python does: the dotted capital I becomes an i and a combining dot above', () {
      expect(pythonLower('Call MARTA'), 'call marta');
      expect(pythonLower('F\u0130ND'), 'fi\u0307nd');
      expect(pythonLower('\u212aeep'), 'keep', reason: 'the Kelvin sign is a k');
      expect(pythonLower('\u0131'), '\u0131');
    });
  });

  group('pythonHead, pythonCapitalised', () {
    test('the head is a number of code points, not of UTF-16 units', () {
      expect(pythonHead('abcdef', 3), 'abc');
      expect(pythonHead('abc', 5), 'abc');
      expect(pythonHead('😀😀😀😀', 3), '😀😀😀');
      expect(pythonHead('', 3), '');
    });

    test('capitalised upper-cases the first code point only', () {
      expect(pythonCapitalised('call Marta'), 'Call Marta');
      expect(pythonCapitalised('Call'), 'Call');
      expect(pythonCapitalised('\u{10428}a'), '\u{10400}a');
      expect(pythonCapitalised('😀a'), '😀a');
      expect(pythonCapitalised('é'), 'É');
    });
  });
}
