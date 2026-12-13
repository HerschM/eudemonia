import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/hints/presentation/hint_texts.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_texts.dart';

/// The words of the one-time hints, as the user approved them (Round 8, answer r8-06, 2026-12-12).
/// Three are the user's own wording: the first thought, the first note and the line about work.
void main() {
  test('the first thought (the user\'s words)', () {
    expect(
      hintText(Hint.firstThought).plain,
      'This is what you said, word for word. Tap the text to correct it. Long press to copy it to clipboard',
    );
    expect(hintText(Hint.firstThought).labels, isEmpty);
  });

  group('automatic synthesis', () {
    test('tells the thoughts and the minutes of the settings now', () {
      expect(
        hintText(Hint.automaticSynthesis, noteThreshold: 3, inactivityMinutes: 15).plain,
        'Eudae turns thoughts into notes on its own: after 3 thoughts, or 15 minutes after the last one. Change this in Settings.',
      );
      expect(
        hintText(Hint.automaticSynthesis, noteThreshold: 10, inactivityMinutes: 60).plain,
        'Eudae turns thoughts into notes on its own: after 10 thoughts, or 60 minutes after the last one. Change this in Settings.',
      );
    });

    test('says 1 thought, in the singular', () {
      expect(
        hintText(Hint.automaticSynthesis, noteThreshold: 1, inactivityMinutes: 5).plain,
        startsWith('Eudae turns thoughts into notes on its own: after 1 thought, or 5 minutes'),
      );
    });

    test('says 1 minute, in the singular', () {
      expect(hintText(Hint.automaticSynthesis, noteThreshold: 2, inactivityMinutes: 1).plain,
          contains('after 2 thoughts, or 1 minute after the last one'));
    });
  });

  // TASK-132, refinement 2: the note's hint only promises what is there. The sentence about moving a thought
  // out is the user's wording with the real label (`Move Out`) and `a thought`, and only for a note of two or
  // more thoughts: a note of one thought has no such button. Where the button is found is the user's wording
  // too (message of 2026-12-13, about 16:30, point 4: "press Move Out on Edit screen for individual thoughts").
  group('the first note (the user\'s words), with the real labels of that note', () {
    test('of two thoughts, with the sentence about moving a thought out', () {
      final text = hintText(Hint.firstNote, thoughtsInNote: 2);
      expect(
        text.plain,
        'Your first note. Tap the text to change it. From 2 thoughts shows what you said. If you want to shift a thought to a separate note, press Move Out on Edit screen for individual thoughts.',
      );
      expect(text.labels, ['From 2 thoughts', 'Move Out', 'Edit']);
    });

    test('of more thoughts, the same', () {
      final text = hintText(Hint.firstNote, thoughtsInNote: 5);
      expect(text.plain, contains('From 5 thoughts shows what you said. If you want to shift a thought'));
      expect(text.plain, endsWith('press Move Out on Edit screen for individual thoughts.'));
      expect(text.labels, ['From 5 thoughts', 'Move Out', 'Edit']);
    });

    test('of one thought it ends after what you said: nothing can be moved out of it', () {
      final text = hintText(Hint.firstNote, thoughtsInNote: 1);
      expect(text.plain, 'Your first note. Tap the text to change it. From 1 thought shows what you said.');
      expect(text.labels, ['From 1 thought']);
      expect(text.plain, isNot(contains('Move')));
    });

    test('the label of the note is the one the note shows, and Move Out the one of the button', () {
      for (final n in [1, 2, 5, 12]) {
        expect(hintText(Hint.firstNote, thoughtsInNote: n).labels.first, describeNoteOrigin(n));
      }
      expect(hintText(Hint.firstNote).labels, contains('Move Out'), reason: 'the Tips screen shows two thoughts');
    });
  });

  test('Edit has more', () {
    final text = hintText(Hint.editHasMore);
    expect(text.plain, 'Edit has more: move a note to another folder, change its style, merge two notes, delete.');
    expect(text.labels, ['Edit']);
  });

  // TASK-132, refinement 3: the options tell what the row shows. The folder chip carries the folder's
  // name, not the word, and the Merge chip is only there with two or more notes.
  group('the options of Edit, each led by the control it tells of', () {
    test('are four short lines with two or more notes', () {
      final text = hintText(Hint.editOptions);
      expect(text.plain.split('\n'), [
        "Folder (the chip with the folder's name): Move this note to another folder.",
        'Style: Have it written again, for example as a journal entry.',
        'Edit text: Change the words yourself.',
        'Merge: Join it with another note.',
      ]);
      expect(text.labels, ['Folder', 'Style', 'Edit text', 'Merge']);
      expect(hintText(Hint.editOptions, mergeChipShown: true).plain, text.plain);
    });

    test('are three when the Merge chip is not shown, with one note', () {
      final text = hintText(Hint.editOptions, mergeChipShown: false);
      expect(text.plain.split('\n'), [
        "Folder (the chip with the folder's name): Move this note to another folder.",
        'Style: Have it written again, for example as a journal entry.',
        'Edit text: Change the words yourself.',
      ]);
      expect(text.labels, ['Folder', 'Style', 'Edit text']);
      expect(text.plain, isNot(contains('Merge')));
    });
  });

  test('the folder description, and the button that edits it', () {
    expect(
      hintText(Hint.folderDescription).plain,
      "Wrong folder? Say in the folder's description what belongs there, and Eudae files the next ones better.",
    );
    expect(editDescriptionLabel, 'Edit description');
  });

  test('merging notes', () {
    final text = hintText(Hint.mergeNotes);
    expect(text.plain, 'Two notes about the same thing? Edit, then Merge.');
    expect(text.labels, ['Edit', 'Merge']);
  });

  // Round 8, answer r8-06 (user, 2026-12-12: the item "The app is opened after it was swiped away") and answer r8-03
  // (the app writes notes only while its screen stays in the recent apps; the user decided to say so).
  test('the hint about the app having been closed', () {
    expect(
      hintText(Hint.appWasClosed).plain,
      'Eudae writes notes while it stays in your recent apps. If you swipe it away, or Android closes it, that pauses until you open it again.',
    );
    expect(hintText(Hint.appWasClosed).labels, isEmpty);
    expect(hintHeading(Hint.appWasClosed), 'When the app was closed');
  });

  test('the unread dot', () {
    expect(hintText(Hint.unreadDot).plain, 'A dot marks a note you have not read yet.');
  });

  test('the button every bubble has to dismiss it', () {
    expect(gotItLabel, 'Got it');
  });

  test('the line about work (the user\'s words), its field and its buttons', () {
    expect(
      hintText(Hint.workLine).plain,
      'What do you do? One line helps Eudae tell your work from the rest. Adding folder description helps segregate notes into correct folders better. It stays on this phone.',
    );
    expect(workLineFieldHint, 'e.g. I run a small catering business');
    expect(workLineSaveLabel, 'Save');
    expect(workLineNotNowLabel, 'Not now');
    expect(maxWorkLineLength, 80, reason: 'the field takes the line `describeWork` keeps');
  });

  test('every hint has words and a short heading of its own', () {
    for (final hint in Hint.values) {
      expect(hintText(hint).plain, isNotEmpty, reason: hint.id);
      expect(hintHeading(hint), isNotEmpty, reason: hint.id);
    }
    expect({for (final h in Hint.values) hintHeading(h)}.length, Hint.values.length);
    // TASK-160 (the user, 2026-12-13, point 3): the screens are named Thoughts and Notes.
    expect(hintHeading(Hint.firstThought), 'Thoughts');
    expect(hintHeading(Hint.automaticSynthesis), 'Synthesis');
  });

  test('no text carries the marks used to write it', () {
    for (final hint in Hint.values) {
      expect(hintText(hint).plain, isNot(contains('`')), reason: hint.id);
    }
  });

  test('a text is told apart into plain and label spans that read as the plain text', () {
    final text = HintText.parse('Say `Edit`, then `Merge`.');
    expect([for (final s in text.spans) (s.text, s.label)], [
      ('Say ', false),
      ('Edit', true),
      (', then ', false),
      ('Merge', true),
      ('.', false),
    ]);
    expect(text.plain, 'Say Edit, then Merge.');
    expect(HintText.parse('Nothing marked.').spans.single.label, isFalse);
  });
}
