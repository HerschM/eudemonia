import 'dart:convert';
import 'dart:io';

import 'package:eudaemonia/features/synthesis/domain/checklist_arrange.dart';
import 'package:flutter_test/flutter_test.dart';

// The arranging of a checklist reply is a port of the fast lab's `w_todo11.py`; the lists, the patterns
// and the worked cases are the fixture's, and every one of them must come out exactly as in Python.
final Map<String, Object?> _fixture =
    jsonDecode(File('tool/synthesis_lab/prompts/write_checklist.json').readAsStringSync()) as Map<String, Object?>;

List<Map<String, Object?>> _cases(String key) =>
    [for (final c in (_fixture[key]! as List<Object?>).cast<Map<String, Object?>>()) c];

List<String> _strings(Object? list) => (list! as List<Object?>).cast<String>();

void main() {
  group('the lists of the lab', () {
    test('verbs, notSecond, notWill and notObliged are the fixture\'s', () {
      expect(checklistVerbs, _strings(_fixture['verbs']).toSet());
      expect(checklistNotSecond, _strings(_fixture['notSecond']).toSet());
      expect(checklistNotWill, _strings(_fixture['notWill']).toSet());
      expect(checklistNotObliged, _strings(_fixture['notObliged']).toSet());
      // The verb list grew from 147 (tenth version) after the owner's second review of 2026-12-09.
      expect(checklistVerbs, hasLength(265));
      expect(checklistNotObliged, hasLength(10));
    });

    test('the patterns, the currency words and the opening length are the fixture\'s', () {
      expect(checklistLeadPattern, _fixture['leadPattern']);
      expect(checklistFirstPersonPattern, _fixture['firstPersonPattern']);
      expect(checklistObligedPattern, _fixture['obligedPattern']);
      expect(checklistParticiplePattern, _fixture['participlePattern']);
      expect(checklistNarrationPattern, _fixture['narrationPattern']);
      expect(checklistNeedThingPattern, _fixture['needThingPattern']);
      expect(checklistMoneyWords, (_fixture['moneyWords']! as Map<String, Object?>).cast<String, String>());
      expect(checklistOpeningMinWords, _fixture['openingMinWords']);
      expect(checklistOpeningMinWords, 5);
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
      // Changed from the eighth version (user decision 2026-12-07 `b-shape`): "wonder" and "know" are no
      // listed verbs, so the sentence is the task as it was said instead of a guessed instruction.
      // (Eleventh version, owner's second review 2026-12-09: "lock" joined the list, so the examples
      // that were "lock the shed" and "lock up on Friday" use "wonder" and "ponder" now; "lock" is below.)
      expect(taskText("Don't forget to wonder about the shed."), "Don't forget to wonder about the shed.");
      expect(taskText('I need to know if the shed is dry.'), 'I need to know if the shed is dry.');
      expect(taskText('We have to ponder it on Friday.'), 'We have to ponder it on Friday.');
      expect(taskText('Remember to 3 things.'), 'Remember to 3 things.');
      expect(taskText('Remember to bring the camera.'), 'Bring the camera.');
      expect(taskText('Remind me to ask Sam.'), 'Ask Sam.');
    });

    // The tests below are of the eleventh version (owner's second review, 2026-12-09).
    test('an obligation with any subject is a thing to do, kept whole; "must have", "must not" and a past are not', () {
      for (final point in [
        'Dr. Hollis must deliver her report by Friday.',
        'The cash box has to come from the office.',
        'The kids have to bring their own towels.',
        'Maya needs to sign the form.',
        'Affidavits need to go out on Monday.',
      ]) {
        expect(taskText(point), point, reason: point);
      }
      expect(taskText('She must have left already.'), isNull);
      expect(taskText('The form must not be late.'), isNull);
      expect(taskText('The report was filed by Friday.'), isNull);
    });

    test('after "must be" only a participle counts: something done to a thing, not a state', () {
      expect(taskText('Affidavits must be exchanged by Monday.'), 'Affidavits must be exchanged by Monday.');
      expect(taskText('The report must be filed by Friday.'), 'The report must be filed by Friday.');
      expect(taskText('The soup must be hot before we serve it.'), isNull);
      expect(taskText('The room must be ready.'), isNull);
    });

    test('"I need <thing>" is a thing to do, kept as it was said; "I needed" is not', () {
      expect(taskText('I need at least 200 pieces of candy.'), 'I need at least 200 pieces of candy.');
      expect(taskText('We still need ice for the party.'), 'We still need ice for the party.');
      expect(taskText('I really need a lift on Friday.'), 'I really need a lift on Friday.');
      expect(taskText('I needed a nap after lunch.'), isNull);
    });

    test('a state of mind after "need to", "have to" or "must" is no thing to do', () {
      // Changed from the tenth version: "I have to stop doing everything myself" was shortened to
      // "Stop doing everything myself." and now is none (owner's second review, 2026-12-09).
      expect(taskText('I have to stop doing everything myself.'), isNull);
      expect(taskText('We need to relax this weekend.'), isNull);
      expect(taskText('You must sleep more.'), isNull);
      expect(taskText('I need to ask Sam.'), 'Ask Sam.');
    });

    test('"I\'m going to", "I will", "I have to" and the like count in the middle of a sentence, for a verb of the list', () {
      const ask = "The party is on Saturday so I'm going to ask the Pattersons.";
      expect(taskText(ask), ask);
      const will = 'The garden is a mess and tomorrow I will mow the lawn.';
      expect(taskText(will), will);
      expect(taskText('The party is on Saturday so I will be late.'), isNull);
      expect(taskText('The party is on Saturday so I will never ask them again.'), isNull);
      expect(taskText('The party is on Saturday so I will not call them.'), isNull);
      expect(taskText('The garden is a mess and I will wonder about it.'), isNull);
    });

    test('an instruction after a comma makes the point a thing to do, kept whole', () {
      const point = 'If the fever is still there on Sunday, take her to Dr Prakash.';
      expect(taskText(point), point);
      expect(taskText('Meena madam, ask her tonight.'), 'Meena madam, ask her tonight.');
      expect(taskText('Okay, so call her tonight about it.'), 'Okay, so call her tonight about it.');
      // Fewer than three words after the comma, or a second word that is no instruction: not one.
      expect(taskText('Sam, call Ana'), isNull);
      expect(taskText('The shop, closed late tonight'), isNull);
      expect(taskText('She said that, take is a verb'), isNull);
    });

    test('a clause that starts with "I" or "We" and a word tells what happened: the after-comma rule is not used', () {
      expect(taskText('I cleaned the kitchen, wiped the counters, and put on a podcast.'), isNull);
      expect(taskText('We went out, took the dog, and came back.'), isNull);
      expect(taskText('She cleaned the kitchen, wiped the counters, and put on a podcast.'),
          'She cleaned the kitchen, wiped the counters, and put on a podcast.');
    });

    test('a leading "so", "and", "then", "also", "but", "please", "plus" or "or" is taken off a clause before it is examined', () {
      // A point of one clause that is the instruction itself is kept whole, with its lead word...
      expect(taskText('So call Marta on Saturday.'), 'So call Marta on Saturday.');
      expect(taskText('And take the bins out.'), 'And take the bins out.');
      // ... one that is turned into the instruction loses it.
      expect(taskText('So I need to call Marta.'), 'Call Marta.');
      expect(taskText('so we will email the landlord'), 'Email the landlord');
      expect(taskText('So the rent is 1,800.'), isNull);
      expect(taskText('Sofa delivery is on Monday.'), isNull, reason: '"so" is a word of its own');
    });

    test('the verbs added in the eleventh version start an instruction', () {
      expect(taskText('Run the simulation again tonight.'), 'Run the simulation again tonight.');
      expect(taskText("Don't forget to lock the shed."), 'Lock the shed.');
      expect(taskText('We have to lock up on Friday.'), 'Lock up on Friday.');
      expect(taskText('I will lock the shed.'), 'Lock the shed.');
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

    test('a currency word that was never said is taken off a number, in any case, like the sign', () {
      // Eleventh version (owner's second review, 2026-12-09): "3,800 euros" that was never said.
      expect(stripUnsaidCurrency('Battery is 3,800 euros.', ['battery thirty eight hundred']), 'Battery is 3,800.');
      expect(stripUnsaidCurrency('It costs 40 Pounds and 5 DOLLARS.', ['it costs forty and five']), 'It costs 40 and 5.');
      expect(stripUnsaidCurrency('Paid 12 bucks and 7 quid.', ['twelve and seven']), 'Paid 12 and 7.');
      expect(stripUnsaidCurrency('Rent is 900 Euros a month.', ['rent is nine hundred']), 'Rent is 900 a month.');
      expect(stripUnsaidCurrency('It is 900 rupees.', ['nine hundred']), 'It is 900.');
      expect(stripUnsaidCurrency('£40 and 3 pounds.', ['forty and three']), '40 and 3.');
    });

    test('a currency word that was said, or that is not a word of its own or has no number, is kept', () {
      expect(stripUnsaidCurrency('It costs 40 pounds.', ['forty pounds']), 'It costs 40 pounds.');
      expect(stripUnsaidCurrency('It costs 40 pounds.', ['forty QUID']), 'It costs 40 pounds.');
      expect(stripUnsaidCurrency('It is 900 rupees.', ['it is 900 rupees']), 'It is 900 rupees.');
      expect(stripUnsaidCurrency('It is 40 poundsx.', ['forty']), 'It is 40 poundsx.');
      expect(stripUnsaidCurrency('It is 40 poundsé.', ['forty']), 'It is 40 poundsé.');
      expect(stripUnsaidCurrency('Eurostar is 40.', ['forty']), 'Eurostar is 40.');
      expect(stripUnsaidCurrency('A few euros, maybe.', ['a few']), 'A few euros, maybe.');
      expect(stripUnsaidCurrency('It is 40 euros.', ['forty pounds']), 'It is 40.', reason: 'only the currency that was said stays');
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
      // The first point has five words or more (eleventh version); a shorter one stays a point, see below.
      const reply =
          '**Flat**\n\n- I saw the flat on Park Street.\n- The rent is 1,800.\n- Call Marta on Saturday.\n- I need to measure the car.';
      expect(arrangeChecklistNote(reply, []),
          '**Flat**\n\nI saw the flat on Park Street.\n\n- The rent is 1,800.\n\n**To do**\n- [ ] Call Marta on Saturday.\n- [ ] Measure the car.');
    });

    test('the opening line is a first point of five words or more; a shorter one, such as the first item of a list, stays a point', () {
      // Eleventh version (owner's second review, 2026-12-09): "Tonight: dal." made the opening line.
      expect(arrangeChecklistNote('**Day**\n\n- I saw the flat yesterday.\n- The rent is 1,800.', []),
          '**Day**\n\nI saw the flat yesterday.\n\n- The rent is 1,800.');
      expect(arrangeChecklistNote('**Day**\n\n- I saw the flat.\n- The rent is 1,800.', []), '**Day**\n\n- I saw the flat.\n- The rent is 1,800.');
      expect(arrangeChecklistNote('**Dinner**\n\n- Tonight: dal.\n- Tomorrow: rice and beans for everyone.', []),
          '**Dinner**\n\n- Tonight: dal.\n- Tomorrow: rice and beans for everyone.');
      // Words are counted between any whitespace, not by spaces alone.
      expect(arrangeChecklistNote('**Day**\n\n- I\u00a0saw\u2003the flat yesterday.\n- Call Ana.', []),
          '**Day**\n\nI\u00a0saw\u2003the flat yesterday.\n\n**To do**\n- [ ] Call Ana.');
      // A short first point with a thing to do after it: the point stays a point, the task goes under To do.
      expect(arrangeChecklistNote('**Day**\n\n- I went out.\n- Call Ana.', []), '**Day**\n\n- I went out.\n\n**To do**\n- [ ] Call Ana.');
    });

    test('a note that starts with a thing to do has no opening line', () {
      expect(arrangeChecklistNote('**Day**\n\n- Call Ana.\n- I went out.\n- I came back.', []),
          '**Day**\n\n- I went out.\n- I came back.\n\n**To do**\n- [ ] Call Ana.');
    });

    test('a note of tasks alone is a title and the To do section', () {
      expect(arrangeChecklistNote('**Jobs**\n\n- Call Ana.\n- Buy milk.', []), '**Jobs**\n\n**To do**\n- [ ] Call Ana.\n- [ ] Buy milk.');
    });

    test('a task line the model wrote is unticked and kept under To do', () {
      expect(arrangeChecklistNote('**T**\n\n- I went to the shop.\n- [x] Call Ana.', []),
          '**T**\n\nI went to the shop.\n\n**To do**\n- [ ] Call Ana.');
    });

    test('other text lines are kept where they are among the plain lines', () {
      expect(arrangeChecklistNote('**T**\n\n- I went to the shop.\nAn odd line.\n- I came back.', []),
          '**T**\n\nI went to the shop.\n\nAn odd line.\n- I came back.');
    });

    test('a correction by a later thought is applied before the lines are told apart', () {
      expect(
          arrangeChecklistNote(
              '**Meeting**\n\n- I meet the owner on Thursday at 2.\n- Delia moved the meeting to Thursday at 3, not 2. Call Ana.\n- The rent is 1,800.',
              ['thursday at three']),
          '**Meeting**\n\nI meet the owner on Thursday at 3.\n\n- The rent is 1,800.\n\n**To do**\n- [ ] Delia moved the meeting to Thursday at 3. Call Ana.');
      expect(arrangeChecklistNote('**Q**\n\n- The guest list says it is 75 people, not 90.\n- 90 people expected.', ['x']),
          '**Q**\n\nThe guest list says it is 75 people.\n\n- 75 people expected.');
      // With no thought given the currency step is skipped, the correction is not.
      expect(arrangeChecklistNote('**Q**\n\n- The guest list says it is 75 people, not 90.\n- 90 people expected.', []),
          '**Q**\n\nThe guest list says it is 75 people.\n\n- 75 people expected.');
    });

    test('a currency sign that was never said is taken off, with the thoughts given', () {
      expect(arrangeChecklistNote('**Quote**\n\n- The quote for the repair is £900.', ['the quote is nine hundred']),
          '**Quote**\n\nThe quote for the repair is 900.');
      expect(arrangeChecklistNote('**Quote**\n\n- The quote for the repair is £900.', []), '**Quote**\n\nThe quote for the repair is £900.');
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
