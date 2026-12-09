import 'dart:convert';
import 'dart:io';

import 'package:eudaemonia/features/synthesis/domain/spoken_slip.dart';
import 'package:flutter_test/flutter_test.dart';

// A spoken correction left in a reply ("twelve percent, no, fifteen") is found by the pattern of the
// fast lab's `cues.py`; the pattern and the worked cases are the fixture's (user decision 2026-12-07
// `b-shape`: a correction spoken inside a thought is applied silently).
final Map<String, Object?> _fixture =
    jsonDecode(File('tool/synthesis_lab/prompts/write_checklist.json').readAsStringSync()) as Map<String, Object?>;

void main() {
  test('the pattern is the fixture\'s', () {
    expect(slipPattern, _fixture['slipPattern']);
    expect(slipPattern, r"(, no,|\bno,? wait\b|\bscratch that\b|, sorry,|(?:^|[.!?] |- )Sorry,|\bI mean,|\bactually no\b)");
  });

  test('every slip case of the fixture comes out as in the lab', () {
    final cases = (_fixture['slipCases']! as List<Object?>).cast<Map<String, Object?>>();
    expect(cases.length, greaterThanOrEqualTo(12));
    for (final c in cases) {
      expect(hasSlip(c['text']! as String), c['slip'], reason: c['text']! as String);
    }
    expect(cases.map((c) => c['slip']), containsAll([true, false]));
  });

  test('is case-insensitive and looks at every line of a note, not only its start', () {
    expect(hasSlip('**Flat**\n\n- The rent is down.\n- Sorry, the 19th.'), isTrue);
    expect(hasSlip('**Flat**\n\nThe rent is 12, NO, 15.'), isTrue);
    expect(hasSlip('**Flat**\n\nThe rent is 12.\nSorry, 15.'), isTrue);
    expect(hasSlip('Scratch That one.'), isTrue);
    expect(hasSlip('ACTUALLY NO, Tuesday.'), isTrue);
  });

  test('a clean note, an empty text and words that only look alike have no slip', () {
    expect(hasSlip(''), isFalse);
    expect(hasSlip('**Flat**\n\n- The rent is 1,800 a month.\n- Call Marta on Saturday.'), isFalse);
    expect(hasSlip('He said no. Wait for the plumber.'), isFalse);
    expect(hasSlip('She was sorry about it. I mean it kindly.'), isFalse);
    expect(hasSlip('There is no waiting list, no cost.'), isFalse);
  });
}
