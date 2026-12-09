import 'dart:convert';
import 'dart:io';

import 'package:eudaemonia/features/synthesis/domain/later_corrections.dart';
import 'package:flutter_test/flutter_test.dart';

// The repair of a correction given by a later thought is a port of the fast lab's `later.py`; the
// patterns and the worked cases are the fixture's, and every case must come out exactly as in Python.
final Map<String, Object?> _fixture =
    jsonDecode(File('tool/synthesis_lab/prompts/write_checklist.json').readAsStringSync()) as Map<String, Object?>;

void main() {
  group('the patterns of the lab', () {
    test('day, number and pair are the fixture\'s', () {
      final patterns = _fixture['laterPatterns']! as Map<String, Object?>;
      expect(laterDayPattern, patterns['day']);
      expect(laterNumberPattern, patterns['number']);
      expect(laterPairPattern, patterns['pair']);
    });
  });

  group('applyLaterCorrections', () {
    test('every later case of the fixture comes out as in the lab', () {
      final cases = (_fixture['laterCases']! as List<Object?>).cast<Map<String, Object?>>();
      expect(cases.length, greaterThan(5));
      for (final c in cases) {
        expect(applyLaterCorrections(c['note']! as String), c['result'], reason: c['note']! as String);
      }
    });

    test('the old value that still stands in another line is replaced and ", not <old>" is taken off', () {
      expect(applyLaterCorrections('**T**\n\n- It is Thursday at 2.\n- Delia moved it to Thursday at 3, not 2. She texted.'),
          '**T**\n\n- It is Thursday at 3.\n- Delia moved it to Thursday at 3. She texted.');
    });

    test('two corrections in one note are both applied', () {
      expect(
          applyLaterCorrections('**T**\n\n- Meet at 2.\n- 90 people expected.\n- Delia moved the start, now at 3, not 2.\n- It is 75 people, not 90.'),
          '**T**\n\n- Meet at 3.\n- 75 people expected.\n- Delia moved the start, now at 3.\n- It is 75 people.');
    });

    test('an old value beside a different word is left alone, the one beside the same word is replaced', () {
      expect(applyLaterCorrections('**T**\n\n- The gate opens at 2.\n- I bought 2 tickets.\n- Delia moved the meeting to Thursday at 3, not 2.'),
          '**T**\n\n- The gate opens at 3.\n- I bought 2 tickets.\n- Delia moved the meeting to Thursday at 3.');
      // Nothing beside the same word anywhere: no line changes, not even the correcting one.
      const unrelated = '**T**\n\n- Dinner with Sam on Friday.\n- Dinner moved to Saturday, not Friday. He texted.';
      expect(applyLaterCorrections(unrelated), unrelated);
    });

    test('a weekday pair is corrected like a number', () {
      expect(applyLaterCorrections('**T**\n\n- The review is on Friday.\n- The review is on Thursday, not Friday.'),
          '**T**\n\n- The review is on Thursday.\n- The review is on Thursday.');
    });

    test('a note with nothing to correct is returned as the very same string', () {
      for (final note in [
        '**T**\n\n- The rent is 1,800.\n- Call Marta.',
        '**T**\n\n- It is 75 people, not 90.\n- Nothing else.',
        '**T**\n\n- It is 75 people, not 75.\n- 75 people',
        '**T**\n\n- Discount of 10% on the order.\n- It is 15% discount, not 10%.',
        '',
      ]) {
        expect(identical(applyLaterCorrections(note), note), isTrue, reason: note);
      }
    });
  });
}
