import 'package:eudaemonia/features/synthesis/domain/checklist_join.dart';
import 'package:flutter_test/flutter_test.dart';

// The pieces of one note, and a note appended to a long note, share one title, one list of points
// and one To do section (see `joinChecklistNotes`).

const _flat = '**Flat**\n\nI saw the flat.\n\n- The rent is 1,800.\n\n**To do**\n- [ ] Call Marta.';
const _flatMore =
    '**Flat, later**\n\nSam wants to see it.\n\n- Parking is extra.\n\n**To do**\n- [ ] Measure the car.\n- [ ] Ask about the 50.';

void main() {
  group('joinChecklistNotes', () {
    test('both have tasks: the title and opening of the first, the points in order with the second\'s opening as a point, '
        'one To do section with the first\'s tasks and then the second\'s', () {
      expect(
        joinChecklistNotes(_flat, _flatMore),
        '**Flat**\n'
        '\n'
        'I saw the flat.\n'
        '\n'
        '- The rent is 1,800.\n'
        '- Sam wants to see it.\n'
        '- Parking is extra.\n'
        '\n'
        '**To do**\n'
        '- [ ] Call Marta.\n'
        '- [ ] Measure the car.\n'
        '- [ ] Ask about the 50.',
      );
    });

    test('only the first has tasks, or only the second: one section, none when neither has a task', () {
      const noTasks = '**Flat, later**\n\nSam wants to see it.\n\n- Parking is extra.';
      expect(joinChecklistNotes(_flat, noTasks),
          '**Flat**\n\nI saw the flat.\n\n- The rent is 1,800.\n- Sam wants to see it.\n- Parking is extra.\n\n**To do**\n- [ ] Call Marta.');
      expect(joinChecklistNotes(noTasks, _flat),
          '**Flat, later**\n\nSam wants to see it.\n\n- Parking is extra.\n- I saw the flat.\n- The rent is 1,800.\n\n**To do**\n- [ ] Call Marta.');
      final neither = joinChecklistNotes(noTasks, '**More**\n\nIt is far.\n\n- It rains.');
      expect(neither, '**Flat, later**\n\nSam wants to see it.\n\n- Parking is extra.\n- It is far.\n- It rains.');
      expect(neither, isNot(contains('To do')));
    });

    test('a task ticked in the first keeps its tick, in the first place; so does one ticked in the second', () {
      const first = '**Jobs**\n\n- Call Ana.\n\n**To do**\n- [x] Call Marta.\n- [ ] Buy milk.';
      const second = '**More**\n\n- Ring Sam.\n\n**To do**\n- [ ] Ask about the 50.\n- [X] Pay the deposit.';
      final joined = joinChecklistNotes(first, second);
      expect(joined, endsWith('**To do**\n- [x] Call Marta.\n- [ ] Buy milk.\n- [ ] Ask about the 50.\n- [x] Pay the deposit.'));
      expect('**To do**'.allMatches(joined), hasLength(1));
    });

    test('a second made of paragraphs (the long text) is kept in order after the points, before the To do section', () {
      const paragraphs = '**Story**\n\nMaya opened the door.\n\nShe went in.';
      expect(
        joinChecklistNotes(_flat.replaceFirst('[ ] Call', '[x] Call'), paragraphs),
        '**Flat**\n'
        '\n'
        'I saw the flat.\n'
        '\n'
        '- The rent is 1,800.\n'
        '\n'
        'Maya opened the door.\n'
        '\n'
        'She went in.\n'
        '\n'
        '**To do**\n'
        '- [x] Call Marta.',
      );
    });

    test('a first made of paragraphs has no opening: the second\'s opening is the first point, and its paragraphs follow the points',
        () {
      expect(
        joinChecklistNotes('**Story**\n\nMaya opened the door.', _flat),
        '**Story**\n'
        '\n'
        '- I saw the flat.\n'
        '- The rent is 1,800.\n'
        '\n'
        'Maya opened the door.\n'
        '\n'
        '**To do**\n'
        '- [ ] Call Marta.',
      );
      expect(joinChecklistNotes('**Story**\n\nMaya opened the door.', '**Next**\n\nShe went in.\n\nIt was dark.'),
          '**Story**\n\nMaya opened the door.\n\nShe went in.\n\nIt was dark.');
    });

    test('a first without an opening (a note that began with a task) takes the second\'s opening as a point', () {
      expect(
        joinChecklistNotes('**Jobs**\n\n**To do**\n- [ ] Call Ana.\n- [ ] Buy milk.',
            '**More**\n\nI went out.\n\n- It rained.\n\n**To do**\n- [ ] Ring Sam.'),
        '**Jobs**\n'
        '\n'
        '- I went out.\n'
        '- It rained.\n'
        '\n'
        '**To do**\n'
        '- [ ] Call Ana.\n'
        '- [ ] Buy milk.\n'
        '- [ ] Ring Sam.',
      );
    });

    test('a second without an opening adds its points only', () {
      expect(joinChecklistNotes(_flat, '**More**\n\n**To do**\n- [ ] Ring Sam.'),
          '**Flat**\n\nI saw the flat.\n\n- The rent is 1,800.\n\n**To do**\n- [ ] Call Marta.\n- [ ] Ring Sam.');
    });

    test('three pieces joined one after the other, with paragraphs between, still hold everything once', () {
      const a = '**T**\n\nOpening A.\n\n- a1\n\n**To do**\n- [ ] ta';
      const p = '**P**\n\nPara one.\n\nPara two.';
      const c = '**C**\n\nOpening C.\n\n- c1\n\n**To do**\n- [x] tc';
      const expected = '**T**\n'
          '\n'
          'Opening A.\n'
          '\n'
          '- a1\n'
          '- Opening C.\n'
          '- c1\n'
          '\n'
          'Para one.\n'
          '\n'
          'Para two.\n'
          '\n'
          '**To do**\n'
          '- [ ] ta\n'
          '- [x] tc';
      expect(joinChecklistNotes(joinChecklistNotes(a, p), c), expected);
      expect([a, p, c].reduce(joinChecklistNotes), expected);
    });

    test('a paragraph of several lines is kept as one paragraph', () {
      expect(joinChecklistNotes('**S**\n\nMaya opened\nthe door.', '**N**\n\nShe went in.'),
          '**S**\n\nMaya opened\nthe door.\n\nShe went in.');
    });

    test('a note without a title, or an empty one, loses nothing', () {
      expect(joinChecklistNotes('', _flat), _flat);
      expect(joinChecklistNotes(_flat, '  \n'), _flat);
      expect(joinChecklistNotes('I saw the flat.\n\n- The rent is 1,800.', '**More**\n\n- Parking.'),
          'I saw the flat.\n\n- The rent is 1,800.\n- Parking.');
      // A note that starts with its To do section has no title: that line is not one.
      expect(joinChecklistNotes('**To do**\n- [ ] Call Ana.', '**More**\n\n- Parking.\n\n**To do**\n- [ ] Ring Sam.'),
          '- Parking.\n\n**To do**\n- [ ] Call Ana.\n- [ ] Ring Sam.');
    });

    test('a note with a heading of another form is not a checklist note: both are kept as they are, one after the other', () {
      const old = '**Flat**\n\n**Tasks**\n- I need to call Marta.\n\n**Details**\n- It has two bedrooms.';
      expect(joinChecklistNotes(old, _flatMore), '$old\n\n$_flatMore');
      expect(joinChecklistNotes(_flat, old), '$_flat\n\n$old');
    });
  });
}
