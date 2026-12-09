import 'package:eudaemonia/features/synthesis/domain/checklist_ticks.dart';
import 'package:flutter_test/flutter_test.dart';

// The ticks of a note survive its rewrite (see `carryTicks`); `carryTicksOnRewrite` is the form the
// rewrites of a session use (user decision 2026-12-07 `b-shape`; FR11.17 and FR11.19: ticks are stored in
// the note's text, ticking a box is not an edit).

String _note(List<String> tasks, {String intro = 'I saw the flat.'}) =>
    '**Flat**\n\n$intro\n\n**To do**\n${tasks.join('\n')}';

void main() {
  group('carryTicks', () {
    test('a ticked task matches the new task with the same text, whatever the case and the punctuation', () {
      final old = _note(['- [x] Call Marta on Saturday.', '- [ ] Buy milk.']);
      final fresh = _note(['- [ ] Buy milk.', '- [ ] CALL MARTA, on saturday']);
      expect(carryTicks(old, fresh, keepUnmatched: false), _note(['- [ ] Buy milk.', '- [x] CALL MARTA, on saturday']));
      expect(carryTicks(old, fresh, keepUnmatched: true), _note(['- [ ] Buy milk.', '- [x] CALL MARTA, on saturday']));
    });

    test('any case of x ticks, in the old note and in the tick written', () {
      final old = _note(['- [X] Call Marta.', '- * [x] not a task', '- [x] Buy milk.']);
      final fresh = _note(['- [ ] Call Marta.', '- [ ] Buy milk.']);
      expect(carryTicks(old, fresh, keepUnmatched: false), _note(['- [x] Call Marta.', '- [x] Buy milk.']));
    });

    test('an unticked task of the old note is not carried', () {
      final old = _note(['- [ ] Call Marta.', '- [x] Buy milk.']);
      final fresh = _note(['- [ ] Call Marta.', '- [ ] Buy milk.']);
      expect(carryTicks(old, fresh, keepUnmatched: true), _note(['- [ ] Call Marta.', '- [x] Buy milk.']));
    });

    test('otherwise the new task with the most words of four letters or more in common, at least 0.6 of them', () {
      // Old words of four letters or more: measure, whether, fits, parking, space (5).
      final old = _note(['- [x] Measure whether the car fits in the parking space.']);
      final fresh = _note([
        '- [ ] Ask about the parking.', // 1 of 6 shared: 0.17
        '- [ ] Measure the parking space.', // 3 of 5: 0.6
        '- [ ] Measure whether the parking space is big enough.', // 4 of 6: 0.67, the best
      ]);
      expect(carryTicks(old, fresh, keepUnmatched: false), _note([
        '- [ ] Ask about the parking.',
        '- [ ] Measure the parking space.',
        '- [x] Measure whether the parking space is big enough.',
      ]));
    });

    test('an overlap of exactly 0.6 matches and one below it does not', () {
      // Words of four letters or more: {alpha, bravo, charlie} against {alpha, bravo, delta, echo}: 2 of 5 = 0.4.
      expect(carryTicks(_note(['- [x] Alpha bravo charlie.']), _note(['- [ ] Alpha bravo delta echo.']), keepUnmatched: false),
          _note(['- [ ] Alpha bravo delta echo.']));
      // {alpha, bravo, charlie} against {alpha, bravo, charlie, delta, echo}: 3 of 5 = 0.6.
      expect(carryTicks(_note(['- [x] Alpha bravo charlie.']), _note(['- [ ] Alpha bravo charlie delta echo.']), keepUnmatched: false),
          _note(['- [x] Alpha bravo charlie delta echo.']));
    });

    test('words of fewer than four letters count for nothing: such a task matches only the same text', () {
      expect(carryTicks(_note(['- [x] Buy a map.']), _note(['- [ ] Buy the map.']), keepUnmatched: false), _note(['- [ ] Buy the map.']));
      expect(carryTicks(_note(['- [x] Buy a map.']), _note(['- [ ] Buy a map']), keepUnmatched: false), _note(['- [x] Buy a map']));
    });

    test('the same text beats a task with more overlap that comes first', () {
      final old = _note(['- [x] Call Marta about the dentist.']);
      final fresh = _note(['- [ ] Call Marta about the dentist appointment.', '- [ ] Call Marta about the dentist.']);
      expect(carryTicks(old, fresh, keepUnmatched: false),
          _note(['- [ ] Call Marta about the dentist appointment.', '- [x] Call Marta about the dentist.']));
    });

    test('a new task is matched at most once, in the order of the old ticks', () {
      final old = _note(['- [x] Call Marta about the dentist.', '- [x] Call Marta about the dentist today.']);
      final fresh = _note(['- [ ] Call Marta about the dentist.']);
      expect(carryTicks(old, fresh, keepUnmatched: false), _note(['- [x] Call Marta about the dentist.']));
      expect(carryTicks(old, fresh, keepUnmatched: true),
          _note(['- [x] Call Marta about the dentist.', '- [x] Call Marta about the dentist today.']));
      // Two ticks of the same text take the two new tasks of that text, the first one first.
      final twice = carryTicks(_note(['- [x] Pack the bags.', '- [x] Pack the bags.']), _note(['- [ ] Pack the bags.', '- [ ] Pack the bags.', '- [ ] Pack the bags.']),
          keepUnmatched: false);
      expect(twice, _note(['- [x] Pack the bags.', '- [x] Pack the bags.', '- [ ] Pack the bags.']));
    });

    test('a task already ticked in the new note is not a candidate and stays ticked', () {
      final old = _note(['- [x] Call Marta.']);
      final fresh = _note(['- [x] Call Marta.', '- [ ] Buy milk.']);
      expect(carryTicks(old, fresh, keepUnmatched: false), fresh);
      expect(carryTicks(old, fresh, keepUnmatched: true), _note(['- [x] Call Marta.', '- [ ] Buy milk.', '- [x] Call Marta.']));
    });

    test('an old tick without a match is dropped, or with keepUnmatched added with its tick to the end of the To do section', () {
      final old = _note(['- [x] Book the removal van for the move.', '- [ ] Buy milk.']);
      final fresh = _note(['- [ ] Buy milk.', '- [ ] Ring Sam.']);
      expect(carryTicks(old, fresh, keepUnmatched: false), fresh);
      expect(carryTicks(old, fresh, keepUnmatched: true),
          _note(['- [ ] Buy milk.', '- [ ] Ring Sam.', '- [x] Book the removal van for the move.']));
    });

    test('keepUnmatched adds the tick before what follows the To do section, and creates the section when there is none', () {
      final old = _note(['- [x] Book the removal van for the move.']);
      const after = '**Flat**\n\nI saw it.\n\n**To do**\n- [ ] Ring Sam.\n\nA closing line.';
      expect(carryTicks(old, after, keepUnmatched: true),
          '**Flat**\n\nI saw it.\n\n**To do**\n- [ ] Ring Sam.\n- [x] Book the removal van for the move.\n\nA closing line.');
      const none = '**Flat**\n\nI saw it.\n\n- It has two bedrooms.\n';
      expect(carryTicks(old, none, keepUnmatched: true),
          '**Flat**\n\nI saw it.\n\n- It has two bedrooms.\n\n**To do**\n- [x] Book the removal van for the move.');
      expect(carryTicks(old, none, keepUnmatched: false), none);
      expect(carryTicks(old, '**To do**\n', keepUnmatched: true), '**To do**\n- [x] Book the removal van for the move.\n');
    });

    test('several unmatched ticks are added in the order of the old note', () {
      final old = _note(['- [x] Pay the deposit.', '- [x] Book the van.']);
      expect(carryTicks(old, _note(['- [ ] Ring Sam.']), keepUnmatched: true),
          _note(['- [ ] Ring Sam.', '- [x] Pay the deposit.', '- [x] Book the van.']));
    });

    test('an old note without a ticked task leaves the new note exactly as it is', () {
      const fresh = '**Flat**\n\nI saw it.  \n\n\n**To do**\n- [ ] Call Marta.\n';
      expect(carryTicks('**Flat**\n\nI saw it.', fresh, keepUnmatched: true), fresh);
      expect(carryTicks(_note(['- [ ] Call Marta.']), fresh, keepUnmatched: true), fresh);
      expect(carryTicks('', fresh, keepUnmatched: false), fresh);
      // A new note without task lines is also unchanged when nothing is to be kept.
      expect(carryTicks(_note(['- [x] Call Marta.']), '**Flat**\n\nI saw it.', keepUnmatched: false), '**Flat**\n\nI saw it.');
    });

    test('the rest of the new note is untouched, down to the line ends', () {
      const old = '**Flat**\r\n\r\n**To do**\r\n- [x] Call Marta.\r\n';
      const fresh = '**Flat**\r\n\r\nNew words.\r\n\r\n**To do**\r\n- [ ] Call Marta.\r\n- [ ] Buy milk.\r\n';
      expect(carryTicks(old, fresh, keepUnmatched: true),
          '**Flat**\r\n\r\nNew words.\r\n\r\n**To do**\r\n- [x] Call Marta.\r\n- [ ] Buy milk.\r\n');
    });
  });

  group('carryTicksOnRewrite', () {
    test('is carryTicks for a rewrite that has no tick of its own', () {
      final old = _note(['- [x] Book the removal van for the move.', '- [x] Call Marta on Saturday.', '- [ ] Buy milk.']);
      final fresh = _note(['- [ ] Buy milk.', '- [ ] CALL MARTA, on saturday', '- [ ] Ring Sam.']);
      for (final keep in [true, false]) {
        expect(carryTicksOnRewrite(old, fresh, keepUnmatched: keep), carryTicks(old, fresh, keepUnmatched: keep), reason: 'keep $keep');
      }
      expect(carryTicksOnRewrite(old, fresh, keepUnmatched: false),
          _note(['- [ ] Buy milk.', '- [x] CALL MARTA, on saturday', '- [ ] Ring Sam.']));
      expect(carryTicksOnRewrite(old, fresh, keepUnmatched: true),
          _note(['- [ ] Buy milk.', '- [x] CALL MARTA, on saturday', '- [ ] Ring Sam.', '- [x] Book the removal van for the move.']));
    });

    test('a note without a tick, or a rewrite of a note without one, is returned exactly as it is', () {
      const fresh = '**Flat**\n\nI saw it.  \n\n\n**To do**\n- [ ] Call Marta.\n';
      expect(carryTicksOnRewrite('**Flat**\n\nI saw it.', fresh, keepUnmatched: true), fresh);
      expect(carryTicksOnRewrite('', fresh, keepUnmatched: false), fresh);
    });

    test('a tick the new note already shows is not carried a second time: a note that kept the old one and had text added', () {
      final old = _note(['- [x] Call Marta.', '- [ ] Buy milk.']);
      final joined = _note(['- [x] Call Marta.', '- [ ] Buy milk.', '- [ ] Call Marta about the dentist appointment.']);
      for (final keep in [true, false]) {
        expect(carryTicksOnRewrite(old, joined, keepUnmatched: keep), joined, reason: 'keep $keep');
      }
    });

    test('only the ticks the new note does not show are carried, the others are not doubled', () {
      final old = _note(['- [x] Call Marta.', '- [x] Pack the bags.', '- [x] Pack the bags.']);
      final fresh = _note(['- [x] Call Marta.', '- [ ] Pack the bags.', '- [ ] Pack the bags to go.', '- [ ] Ring Sam.']);
      // "Call Marta." is shown ticked. Of the two ticks of "Pack the bags." the first takes the new
      // task of the same text, the second the one with the most words in common.
      expect(carryTicksOnRewrite(old, fresh, keepUnmatched: true),
          _note(['- [x] Call Marta.', '- [x] Pack the bags.', '- [x] Pack the bags to go.', '- [ ] Ring Sam.']));
    });

    test('a tick shown twice in the new note takes two ticks of the old one; a third is carried', () {
      final old = _note(['- [x] Pack the bags.', '- [x] Pack the bags.', '- [x] Pack the bags.']);
      final fresh = _note(['- [x] Pack the bags.', '- [x] pack the bags', '- [ ] Ring Sam.']);
      expect(carryTicksOnRewrite(old, fresh, keepUnmatched: true),
          _note(['- [x] Pack the bags.', '- [x] pack the bags', '- [ ] Ring Sam.', '- [x] Pack the bags.']));
      expect(carryTicksOnRewrite(old, fresh, keepUnmatched: false), fresh);
    });

    test('a tick without letters or digits is compared by its text', () {
      final old = _note(['- [x] ???']);
      expect(carryTicksOnRewrite(old, _note(['- [x] ???', '- [ ] Buy milk.']), keepUnmatched: true),
          _note(['- [x] ???', '- [ ] Buy milk.']));
    });
  });
}
