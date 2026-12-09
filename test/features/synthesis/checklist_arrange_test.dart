import 'dart:convert';
import 'dart:io';

import 'package:eudaemonia/features/synthesis/domain/checklist_arrange.dart';
import 'package:flutter_test/flutter_test.dart';

// The arranging of a checklist reply is a port of the fast lab's `w_todo10.py`; the lists and the
// worked cases are the fixture's, and every one of them must come out exactly as in Python.
final Map<String, Object?> _fixture =
    jsonDecode(File('tool/synthesis_lab/prompts/write_checklist.json').readAsStringSync()) as Map<String, Object?>;

List<Map<String, Object?>> _cases(String key) =>
    [for (final c in (_fixture[key]! as List<Object?>).cast<Map<String, Object?>>()) c];

List<String> _strings(Object? list) => (list! as List<Object?>).cast<String>();

void main() {
  group('the lists of the lab', () {
    test('verbs, notSecond and notWill are the fixture\'s', () {
      expect(checklistVerbs, _strings(_fixture['verbs']).toSet());
      expect(checklistNotSecond, _strings(_fixture['notSecond']).toSet());
      expect(checklistNotWill, _strings(_fixture['notWill']).toSet());
      expect(checklistVerbs, hasLength(147));
    });

    test('the pattern of a point that reports something done is the fixture\'s', () {
      expect(checklistDonePattern, _fixture['donePattern']);
      expect(checklistDonePattern, r'^(?:Fixed|Done|Sorted|Booked|Paid|Sent|Ordered|Called|Finished)\b');
    });
  });

  group('taskText', () {
    test('every task case of the fixture comes out as in the lab', () {
      final cases = _cases('taskCases');
      expect(cases.length, greaterThan(100));
      var tasks = 0;
      for (final c in cases) {
        expect(taskText(c['point']! as String), c['task'], reason: c['point']! as String);
        if (c['task'] != null) tasks++;
      }
      // Both kinds are in the fixture: points that are tasks and points that are not.
      expect(tasks, greaterThan(20));
      expect(cases.length - tasks, greaterThan(20));
    });

    test('a point of one clause that is a thing to do is turned into the instruction', () {
      expect(taskText('I need to call Marta on Saturday.'), 'Call Marta on Saturday.');
      expect(taskText('We have to book the van.'), 'Book the van.');
      expect(taskText('I still must pay the deposit.'), 'Pay the deposit.');
      expect(taskText('Remember to bring the camera.'), 'Bring the camera.');
      expect(taskText("Don't forget to pack the tent."), 'Pack the tent.');
      expect(taskText('I will ask Sam about it.'), 'Ask Sam about it.');
      expect(taskText("I'll email the landlord tomorrow."), 'Email the landlord tomorrow.');
      expect(taskText('Call Marta on Saturday.'), 'Call Marta on Saturday.');
      expect(taskText('Need milk and eggs.'), 'Need milk and eggs.');
    });

    test('"I need to X" is shortened to X only when the first word of X is in the verb list', () {
      // Changed from the eighth version (user decision 2026-12-07 `b-shape`): "lock" and "know" are no
      // listed verbs, so the sentence is the task as it was said instead of a guessed instruction.
      expect(taskText("Don't forget to lock the shed."), "Don't forget to lock the shed.");
      expect(taskText('I need to know if the shed is dry.'), 'I need to know if the shed is dry.');
      expect(taskText('We have to lock up on Friday.'), 'We have to lock up on Friday.');
      expect(taskText('Remember to 3 things.'), 'Remember to 3 things.');
      expect(taskText('Remember to bring the camera.'), 'Bring the camera.');
      expect(taskText('Remind me to ask Sam.'), 'Ask Sam.');
    });

    test('a point that starts with a done-word is never a task, in any case and whatever follows', () {
      expect(taskText('Fixed the boiler. Call Marta on Saturday.'), isNull);
      expect(taskText('Done. I need to call Marta.'), isNull);
      expect(taskText('booked the van - call Sam'), isNull);
      expect(taskText('  Paid the deposit; ring the landlord.  '), isNull);
      for (final word in ['Fixed', 'Done', 'Sorted', 'Booked', 'Paid', 'Sent', 'Ordered', 'Called', 'Finished']) {
        expect(taskText('$word it. Call Marta.'), isNull, reason: word);
      }
      // A word that only starts like one is no done-word; a done-word later in the point does not matter.
      expect(taskText('Donations are due. Call Marta.'), 'Donations are due. Call Marta.');
      expect(taskText('Call Marta. Fixed the boiler.'), 'Call Marta. Fixed the boiler.');
    });

    test('a colon ends a clause again: a label of one word is no task, an instruction before a colon is', () {
      // Tenth version: the ninth's "Label: rest" handling is gone; the clauses are split at ": " and a
      // clause of fewer than two words is never a task, which keeps "Phone: ..." out.
      expect(taskText('Phone: 0121 496 0000'), isNull);
      expect(taskText('Ask Hockley about: courtesy car, tyre depth'), 'Ask Hockley about: courtesy car, tyre depth');
      expect(taskText('Hockley: courtesy car, tyre depth'), isNull);
      expect(taskText('Parking: measure whether the car fits'), 'Parking: measure whether the car fits');
      expect(taskText('Call: the agent said no.'), isNull);
      expect(taskText('Costs: it is fine. Call Marta.'), 'Costs: it is fine. Call Marta.');
      expect(taskText('Note: tell Sam: it is ready'), 'Note: tell Sam: it is ready');
      // A label with nothing after it is judged whole.
      expect(taskText('Call:'), isNull);
      // A colon with no space after it ends no clause ("10:30", "http://...").
      expect(taskText('Call at 10:30'), 'Call at 10:30');
      // A leading colon leaves one clause, which is then the whole thing judged as it stands.
      expect(taskText(': call Ana'), 'call Ana');
    });

    test('a clause of fewer than two words is never a task', () {
      expect(taskText('Call.'), isNull);
      expect(taskText('Pay'), isNull);
      expect(taskText('Parking. Call.'), isNull);
      expect(taskText('Call Ana.'), 'Call Ana.');
      expect(taskText('Parking. Call Ana.'), 'Parking. Call Ana.');
      expect(taskText("Don't."), isNull);
    });

    test('the clauses end at sentence ends, dashes and plus signs between spaces, and semicolons', () {
      for (final point in ['Parking - ask Sam', 'Parking – ask Sam', 'Parking + ask Sam', 'Parking; ask Sam', 'Parking. Ask Sam']) {
        expect(taskText(point), point, reason: point);
      }
      // No space around the hyphen: one clause, whose first word is "Parking-ask".
      expect(taskText('Parking-ask Sam'), isNull);
    });

    test('a longer point with a thing to do in it is kept whole', () {
      const point = 'The boiler is noisy again. I need to call the landlord.';
      expect(taskText(point), point);
      const dashed = 'Parking - measure whether the car fits';
      expect(taskText(dashed), dashed);
    });

    test('a point that is no task, or says it will not be done, is null', () {
      expect(taskText('The rent is 1,800 a month.'), isNull);
      expect(taskText('I will keep the receipts.'), isNull);
      expect(taskText('I will be there at six.'), isNull);
      expect(taskText('I need to not forget'), isNull);
      expect(taskText('Call is the word she used.'), isNull);
      expect(taskText(''), isNull);
    });
  });

  group('stripUnsaidCurrency', () {
    test('every currency case of the fixture comes out as in the lab', () {
      for (final c in _cases('currencyCases')) {
        expect(stripUnsaidCurrency(c['note']! as String, _strings(c['thoughts'])), c['result'], reason: c['note']! as String);
      }
    });

    test('keeps a sign that was said, in words or as the sign, and only takes it off numbers', () {
      expect(stripUnsaidCurrency('It is £40.', ['forty quid']), 'It is £40.');
      expect(stripUnsaidCurrency('It is £40.', ['it is £40']), 'It is £40.');
      expect(stripUnsaidCurrency('It is £ 40.', ['forty']), 'It is 40.');
      expect(stripUnsaidCurrency('Pounds of £ flour.', ['forty']), 'Pounds of £ flour.');
    });
  });

  group('arrangeChecklistNote', () {
    test('every arrange case of the fixture comes out as in the lab', () {
      final cases = _cases('arrangeCases');
      expect(cases.length, greaterThan(30));
      for (final c in cases) {
        expect(arrangeChecklistNote(c['reply']! as String, _strings(c['thoughts'])), c['note'], reason: c['reply']! as String);
      }
    });

    test('the first plain point is the opening line, other plain points stay points, tasks go under To do', () {
      const reply = '**Flat**\n\n- I saw the flat.\n- The rent is 1,800.\n- Call Marta on Saturday.\n- I need to measure the car.';
      expect(arrangeChecklistNote(reply, []),
          '**Flat**\n\nI saw the flat.\n\n- The rent is 1,800.\n\n**To do**\n- [ ] Call Marta on Saturday.\n- [ ] Measure the car.');
    });

    test('a note that starts with a thing to do has no opening line', () {
      expect(arrangeChecklistNote('**Day**\n\n- Call Ana.\n- I went out.\n- I came back.', []),
          '**Day**\n\n- I went out.\n- I came back.\n\n**To do**\n- [ ] Call Ana.');
    });

    test('a note of tasks alone is a title and the To do section', () {
      expect(arrangeChecklistNote('**Jobs**\n\n- Call Ana.\n- Buy milk.', []), '**Jobs**\n\n**To do**\n- [ ] Call Ana.\n- [ ] Buy milk.');
    });

    test('a task line the model wrote is unticked and kept under To do', () {
      expect(arrangeChecklistNote('**T**\n\n- I went.\n- [x] Call Ana.', []), '**T**\n\nI went.\n\n**To do**\n- [ ] Call Ana.');
    });

    test('other text lines are kept where they are among the plain lines', () {
      expect(arrangeChecklistNote('**T**\n\n- I went.\nAn odd line.\n- I came back.', []),
          '**T**\n\nI went.\n\nAn odd line.\n- I came back.');
    });

    test('a correction by a later thought is applied before the lines are told apart', () {
      expect(
          arrangeChecklistNote(
              '**Meeting**\n\n- I meet the owner on Thursday at 2.\n- Delia moved the meeting to Thursday at 3, not 2. Call Ana.\n- The rent is 1,800.',
              ['thursday at three']),
          '**Meeting**\n\nI meet the owner on Thursday at 3.\n\n- The rent is 1,800.\n\n**To do**\n- [ ] Delia moved the meeting to Thursday at 3. Call Ana.');
      expect(arrangeChecklistNote('**Q**\n\n- It is 75 people, not 90.\n- 90 people expected.', ['x']), '**Q**\n\nIt is 75 people.\n\n- 75 people expected.');
      // With no thought given the currency step is skipped, the correction is not.
      expect(arrangeChecklistNote('**Q**\n\n- It is 75 people, not 90.\n- 90 people expected.', []), '**Q**\n\nIt is 75 people.\n\n- 75 people expected.');
    });

    test('a currency sign that was never said is taken off, with the thoughts given', () {
      expect(arrangeChecklistNote('**Quote**\n\n- The quote is £900.', ['the quote is nine hundred']), '**Quote**\n\nThe quote is 900.');
      expect(arrangeChecklistNote('**Quote**\n\n- The quote is £900.', []), '**Quote**\n\nThe quote is £900.');
    });

    test('a reply with no line starting with "- " is returned unchanged, whatever it holds', () {
      const paragraphs = '**Review**\n\nThe review was today. I keep going over it.\n\nOn the way home I rang nobody.';
      expect(arrangeChecklistNote(paragraphs, ['the review was today']), paragraphs);
      const odd = '  **Review**  \n\n\nCall Ana. I need to go.\n\n';
      expect(arrangeChecklistNote(odd, ['x']), odd);
      expect(arrangeChecklistNote('', []), '');
      // A currency sign is not taken off either: nothing is arranged.
      expect(arrangeChecklistNote('**Q**\n\nIt cost £900.', ['nine hundred']), '**Q**\n\nIt cost £900.');
    });
  });

  group('checklistReplyProblem', () {
    test('a heading other than the title is a problem; the title and points are not', () {
      expect(checklistReplyProblem('**Flat**\n\n- One.\n- Two.'), isNull);
      expect(checklistReplyProblem('**Flat**\n\nParagraph one.\n\nParagraph two.'), isNull);
      expect(checklistReplyProblem('- One.\n- Two.'), isNull);
      expect(checklistReplyProblem('**Flat**\n\n**Costs**\n- One.'), checklistHeadingProblem);
      expect(checklistReplyProblem('**Flat**\n\n- One.\n\n**To do**\n- [ ] Call Ana.'), checklistHeadingProblem);
      expect(checklistReplyProblem('**Flat**\n\n## Costs\n- One.'), checklistHeadingProblem);
      expect(checklistReplyProblem('# Flat\n\n- One.\n\n### Later\n- Two.'), checklistHeadingProblem);
      expect(checklistReplyProblem('**Flat**\n- **Bold** start of a point.'), isNull);
      expect(checklistHeadingProblem, 'a heading in a checklist note');
    });
  });
}
