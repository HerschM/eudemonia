import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:flutter_test/flutter_test.dart';

/// FR11.41, user decisions 2026-12-09 (`fold-start`, `fold-keywords`): the starter folders have
/// neutral descriptions, and the one line the person gives in the introduction about what they do goes
/// into the Work description. Measured in the lab: the neutral texts file as well as the earlier ones
/// (69.9 % against 69.7 %); with the line inside the Work description, 78 to 83 %.
void main() {
  FolderDefinition starter(String name) => defaultFolders.firstWhere((f) => f.name == name);

  group('the starter folders', () {
    test('keep their names and order; Journal keeps its style, the others and Uncategorized the default', () {
      expect([for (final f in defaultFolders) f.name], ['Work', 'Personal', 'Journal', 'Uncategorized']);
      expect(workFolderName, 'Work');
      expect(starter('Journal').defaultStyleId, 'journal');
      expect(starter('Work').defaultStyleId, 'organised');
      expect(starter('Personal').defaultStyleId, 'organised');
      expect(starter('Uncategorized').defaultStyleId, 'organised');
    });

    test('have the neutral descriptions, character for character', () {
      expect(
        starter('Work').description,
        "the speaker's job, business, trade or studies, whatever it is: customers and clients, orders, "
        'colleagues and staff, projects, deadlines, money earned or owed for work.',
      );
      expect(
        starter('Personal').description,
        "the speaker's private life: home, family and friends, household shopping and errands, appointments, "
        'hobbies, private money, things to remember.',
      );
      expect(
        starter('Journal').description,
        'how the speaker feels: mood, worries, anger or joy about a day or a person, sleep and health, '
        'doubts and pride, reflections on life. Also when the feeling is about work or family.',
      );
      expect(starter('Uncategorized').description, 'only when the text fits none of these or makes no sense.');
    });

    test('every description is within the limit of a description', () {
      for (final f in defaultFolders) {
        expect(f.description.length, lessThanOrEqualTo(maxFolderDescriptionLength), reason: f.name);
      }
    });
  });

  group('cleanWorkLine', () {
    test('turns runs of whitespace, line breaks included, into one space and trims', () {
      expect(cleanWorkLine('  I   run\ta  small\n\ncatering   business  '), 'I run a small catering business');
    });

    test('removes the full stops, exclamation and question marks and spaces at the end, and nothing else', () {
      expect(cleanWorkLine('I run a bakery.'), 'I run a bakery');
      expect(cleanWorkLine('I run a bakery !?.. '), 'I run a bakery');
      expect(cleanWorkLine('I run a bakery. I love it.'), 'I run a bakery. I love it');
      expect(cleanWorkLine('Bakery, cafe; and more...'), 'Bakery, cafe; and more');
      expect(cleanWorkLine('IT: 3-4 clients (UK)'), 'IT: 3-4 clients (UK)');
    });

    test('is empty for nothing, whitespace or only the marks at the end', () {
      expect(cleanWorkLine(''), '');
      expect(cleanWorkLine('   \n\t '), '');
      expect(cleanWorkLine(' ... ?! '), '');
    });

    test('cuts a long line to $maxWorkLineLength characters and trims again', () {
      expect(maxWorkLineLength, 80);
      final eighty = List.filled(maxWorkLineLength, 'a').join();
      expect(cleanWorkLine(eighty), eighty);
      expect(cleanWorkLine('${eighty}b'), eighty);
      expect(cleanWorkLine('${'a' * 100}.'), 'a' * maxWorkLineLength);
      // The cut falls on a space: it is trimmed away.
      final spaced = '${'a' * 79} bcd';
      expect(cleanWorkLine(spaced), 'a' * 79);
      // The marks at the end are removed before the cut, so a long line ending in one is not shortened by it.
      expect(cleanWorkLine('${'a' * 80}!!!'), 'a' * 80);
    });

    test('never cuts a character in two', () {
      final line = '${'a' * 79}\u{1F600}\u{1F600}';
      final cut = cleanWorkLine(line);
      expect(cut, 'a' * 79);
      expect(cut.length, lessThanOrEqualTo(maxWorkLineLength));
    });
  });

  group('workDescriptionWith', () {
    test('composes the Work description from a cleaned line, word for word', () {
      expect(
        workDescriptionWith('I run a small catering business'),
        "the speaker's job and everything done for it. About the job: I run a small catering business. "
        'Its customers and clients, the jobs, orders and events done for them, suppliers, staff and colleagues, '
        'deadlines, money earned or owed for work.',
      );
    });

    test('with a line of $maxWorkLineLength characters stays within the limit of a description', () {
      final composed = workDescriptionWith('a' * maxWorkLineLength);
      expect(composed.length, 287);
      expect(composed.length, lessThanOrEqualTo(maxFolderDescriptionLength));
      expect(maxFolderDescriptionLength, 300);
    });

    test('a line the cleaning cut, whatever it was made of, stays within the limit too', () {
      final composed = workDescriptionWith(cleanWorkLine('\u{1F600}' * 200));
      expect(composed.length, lessThanOrEqualTo(maxFolderDescriptionLength));
    });
  });
}
