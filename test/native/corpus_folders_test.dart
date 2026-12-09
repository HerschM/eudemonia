import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/corpus_folders.dart';

// The corpus runner's folders (`EUDAEMONIA_EVAL_WRITE=checklist`: every Journal folder is written
// as a journal entry, user decision 2026-12-07 `b-journal`).
const _own = [
  {'name': 'Work', 'description': 'the job.'},
  {'name': 'Work / Atlas app', 'description': 'the app.'},
  {'name': 'Journal', 'description': 'how I feel.'},
  {'name': 'Home / journal', 'description': 'about the house.', 'style': 'casual'},
  {'name': 'Journals of Work', 'description': 'not a journal folder.'},
  {'name': 'Journal / Work', 'description': 'its last segment is Work.'},
  {'name': 'Uncategorized', 'description': 'the rest.'},
];

Map<String, String> _styles(List<FolderDefinition> folders) => {for (final f in folders) f.name: f.defaultStyleId};

void main() {
  group('isJournalFolder', () {
    test('is true for a last path segment of Journal, in any case, and for no other', () {
      for (final name in ['Journal', 'journal', 'JOURNAL', 'Home / Journal', 'Family / Kids / journal', ' Journal ']) {
        expect(isJournalFolder(name), isTrue, reason: name);
      }
      for (final name in ['Journals', 'Journal / Work', 'My Journal 2', 'Work', 'Uncategorized', '']) {
        expect(isJournalFolder(name), isFalse, reason: name);
      }
    });
  });

  group('corpusFolders', () {
    test('with the journal style, every Journal folder of a speaker\'s own list gets it, whatever style it had; the others keep theirs', () {
      expect(_styles(corpusFolders(_own, journalStyle: true)), {
        'Work': 'organised',
        'Work / Atlas app': 'organised',
        'Journal': 'journal',
        'Home / journal': 'journal',
        'Journals of Work': 'organised',
        'Journal / Work': 'organised',
        'Uncategorized': 'organised',
      });
    });

    test('without it a speaker\'s list is as it stands: the names, the descriptions and the styles it carries', () {
      final folders = corpusFolders(_own, journalStyle: false);
      expect(_styles(folders), {
        'Work': 'organised',
        'Work / Atlas app': 'organised',
        'Journal': 'organised',
        'Home / journal': 'casual',
        'Journals of Work': 'organised',
        'Journal / Work': 'organised',
        'Uncategorized': 'organised',
      });
      expect(folders.map((f) => f.name), [for (final f in _own) f['name']]);
      expect(folders.map((f) => f.description), [for (final f in _own) f['description']]);
    });

    test('the descriptions and names are kept when the style is set', () {
      final journal = corpusFolders(_own, journalStyle: true).firstWhere((f) => f.name == 'Journal');
      expect(journal.description, 'how I feel.');
    });

    test('the default folders: Journal is the journal style (the app\'s own default), the others are organised', () {
      for (final journalStyle in [false, true]) {
        expect(_styles(corpusFolders('default', journalStyle: journalStyle)),
            {'Work': 'organised', 'Personal': 'organised', 'Journal': 'journal', 'Uncategorized': 'organised'});
        expect(corpusFolders('default', journalStyle: journalStyle).map((f) => f.description),
            defaultFolders.map((f) => f.description));
      }
    });
  });
}
