import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_prompts.dart';
import 'package:flutter_test/flutter_test.dart';

/// The ground rules every style's prompt keeps from the organised prompt.
const _sharedRules = [
  'The thoughts were dictated by one person, in order, and transcribed by speech recognition.',
  'a title of at most six words',
  'Keep what has already happened, what is planned and what is only wished as the speaker said it',
  'When the speaker corrects themselves, keep only the corrected version.',
  'Add nothing that was not said.',
  'Output only the note.',
  'Example:\nThoughts:\n1. Remind me to email Daniel the contract before Friday.\n',
];

String? problem(String id, String note) => noteStyleById(id).formProblem(note);

void main() {
  group('the style table', () {
    test('has the seven styles in picker order with their labels, organised first and the default', () {
      expect(noteStyles.map((s) => s.id),
          ['organised', 'concise', 'bullets', 'professional', 'journal', 'actionable', 'casual']);
      expect({for (final s in noteStyles) s.id: s.label}, {
        'organised': 'Organised',
        'concise': 'Short summary',
        'bullets': 'Key points',
        'professional': 'Professional',
        'journal': 'Journal entry',
        'actionable': 'Actionable next steps',
        'casual': 'Casual note',
      });
      expect(defaultNoteStyleId, 'organised');
      for (final s in noteStyles) {
        expect(s.description, isNotEmpty, reason: s.id);
        expect(s.description, isNot(contains('\n')), reason: 'one line: ${s.id}');
      }
    });

    test('unknown ids read as organised', () {
      expect(noteStyleById('no-such-style').id, 'organised');
      expect(isKnownNoteStyle('journal'), isTrue);
      expect(isKnownNoteStyle('no-such-style'), isFalse);
    });

    test('a note edited by hand has its own id and label but is not a style that can be chosen', () {
      expect(manualStyleId, 'manual');
      expect(manualStyleLabel, 'Edited by hand');
      expect(noteStyles.map((s) => s.id), isNot(contains(manualStyleId)));
      expect(isKnownNoteStyle(manualStyleId), isFalse);
      expect(noteStyleLabel(manualStyleId), 'Edited by hand');
      expect(noteStyleLabel('journal'), 'Journal entry');
      expect(noteStyleLabel('no-such-style'), 'Organised');
    });

    test('every prompt keeps the shared ground rules and ends with its own worked example', () {
      for (final s in noteStyles) {
        // The journal text is the fast lab's own (user decision 2026-12-07, `b-journal`: notes in
        // Journal are diary entries): its own rules and two worked examples of its own thoughts.
        // Its text and the rest of its form are pinned in journal_style_test.dart.
        if (s.id != 'journal') {
          for (final rule in _sharedRules) {
            expect(s.systemPrompt, contains(rule), reason: '${s.id}: $rule');
          }
          expect(s.systemPrompt, contains('\nNote:\n**Contract and Park Street Flat**\n'), reason: s.id);
        } else {
          expect(s.systemPrompt, contains('\nExample:\nThoughts:\n'));
          expect(s.systemPrompt.split('\nNote:\n'), hasLength(3), reason: 'two worked examples');
        }
        expect(s.formProblem(s.systemPrompt.split('\nNote:\n').last), isNull,
            reason: 'the example of ${s.id} meets its own form');
      }
      // Each example is its own.
      expect(noteStyles.map((s) => s.systemPrompt.split('\nNote:\n').last).toSet(), hasLength(7));
    });

    test('the organised prompt is the tuned structured prompt, unchanged', () {
      final organised = noteStyleById('organised');
      expect(organised.systemPrompt, startsWith('You turn spoken thoughts into one organised written note.'));
      expect(organised.systemPrompt, contains('Every numbered thought must appear in the note.'));
      expect(organised.systemPrompt, endsWith('- I am a bit worried about the noise from the main road.'));
      expect(buildStructuredWritePrompt(['One.']), contains(organised.systemPrompt));
      expect(organised.minOutputRatio, isNull);
      expect(organised.maxOutputRatio, isNull);
      expect(organised.requiresEveryThought, isTrue);
      expect(organised.formProblem('anything at all'), isNull);
    });

    test('the user turn ends with the style\'s request; organised keeps "Write the note."', () {
      expect(noteStyleById('organised').request, 'Write the note.');
      expect(buildStructuredWritePrompt(['One.']), contains('Thoughts:\n1. One.\n\nWrite the note.<|im_end|>'));
      for (final s in noteStyles) {
        expect(buildStyleWritePrompt(['One.', 'Two.'], s), contains('Thoughts:\n1. One.\n2. Two.\n\n${s.request}<|im_end|>'),
            reason: s.id);
      }
      expect(noteStyleById('concise').request, contains('at most three short sentences'));
    });

    test('the actionable prompt asks for task lines and names the no-steps sentence', () {
      final p = noteStyleById('actionable').systemPrompt;
      expect(p, contains('"- [ ] "'));
      expect(p, contains(noNextStepsSentence));
      expect(p, contains('- [ ] Email Daniel the contract before Friday.'));
    });

    test('fact-keeping styles keep the profile ratios and the every-thought check; summary and steps do not', () {
      for (final id in ['organised', 'bullets', 'professional', 'journal', 'casual']) {
        final s = noteStyleById(id);
        expect(s.requiresEveryThought, isTrue, reason: id);
        expect(s.minOutputRatio, isNull, reason: id);
        expect(s.maxOutputRatio, isNull, reason: id);
        expect(s.splittable, isTrue, reason: id);
      }
      for (final id in ['concise', 'actionable']) {
        expect(noteStyleById(id).requiresEveryThought, isFalse, reason: id);
        expect(noteStyleById(id).minOutputRatio, 0, reason: id);
      }
      expect(noteStyleById('concise').maxOutputRatio, lessThan(1));
      expect(noteStyleById('concise').splittable, isFalse);
      expect(noteStyleById('actionable').splittable, isTrue);
    });

    test('fact-keeping styles have a long-thought text: the plain text with the long-thought rules after the every-thought rule', () {
      for (final rule in [
        'A thought can be long: a story, a description or something read aloud.',
        'Its opening words do not stand for the rest',
        'in the order it was told',
        'never a remark about the recording',
        'keeps its own point of view',
      ]) {
        expect(longThoughtRules, contains(rule));
      }
      const everyThought = 'including what the speaker says at the very end.\n';
      for (final s in noteStyles) {
        expect(s.systemPrompt, isNot(contains(longThoughtRules)), reason: s.id);
        expect(s.systemPromptFor(longThought: false), s.systemPrompt, reason: s.id);
        if (s.id == 'journal') {
          // User decision 2026-12-07 (`b-journal`): the journal has one text for every turn, a long
          // thought and a part of a split thought included.
          expect(s.longThoughtSystemPrompt, isNull);
          expect(s.systemPromptFor(longThought: true), s.systemPrompt);
        } else if (s.requiresEveryThought) {
          expect(s.longThoughtSystemPrompt, s.systemPrompt.replaceFirst(everyThought, '$everyThought$longThoughtRules'),
              reason: s.id);
          expect(s.systemPromptFor(longThought: true), s.longThoughtSystemPrompt, reason: s.id);
        } else {
          expect(s.longThoughtSystemPrompt, isNull, reason: s.id);
          expect(s.systemPromptFor(longThought: true), s.systemPrompt, reason: s.id);
        }
      }
    });

    test('a turn of short thoughts gets exactly the plain prompt of its style', () {
      for (final s in noteStyles) {
        expect(
            buildStyleWritePrompt(['One.', 'Two.'], s),
            '<|im_start|>system\n${s.systemPrompt}<|im_end|>\n'
            '<|im_start|>user\nThoughts:\n1. One.\n2. Two.\n\n${s.request}<|im_end|>\n'
            '<|im_start|>assistant\n',
            reason: s.id);
      }
    });

    // Orchestrator decision 2026-11-28: long text only for split parts or as a retry. The prompt
    // no longer picks it by word count; the engine asks for it (see synthesis_engine_test).
    test('the long-thought text is used only when asked for, never by the length of a thought', () {
      String words(int n) => List.filled(n, 'word').join(' ');
      expect(longThoughtWords, 150);
      for (final s in noteStyles) {
        final long = s.systemPromptFor(longThought: true);
        expect(buildStyleWritePrompt([words(275)], s), contains('system\n${s.systemPrompt}<|im_end|>'), reason: s.id);
        expect(buildStyleWritePrompt([words(275)], s), isNot(contains(longThoughtRules)), reason: s.id);
        expect(buildStyleWritePrompt(['A short part.'], s, longThoughtText: true), contains('system\n$long<|im_end|>'),
            reason: s.id);
      }
      expect(buildStyleWritePrompt(['One.'], noteStyleById('organised'), longThoughtText: true), contains(longThoughtRules));
      expect(buildStyleWritePrompt(['One.'], noteStyleById('concise'), longThoughtText: true), isNot(contains(longThoughtRules)));
    });
  });

  group('reply form rules', () {
    test('actionable: task lines or the exact no-steps sentence; no plain bullets, no other text', () {
      expect(problem('actionable', '**Plan**\n\n- [ ] Call Ana on Monday.\n- [ ] Buy 2 tickets.'), isNull);
      expect(problem('actionable', '**Plan**\n\n* [ ] Call Ana.\n- [x] Buy 2 tickets.'), isNull);
      expect(problem('actionable', '**Plan**\n\n**Work**\n- [ ] Call Ana.'), isNull, reason: 'headings may group steps');
      expect(problem('actionable', '**Thoughts**\n\n$noNextStepsSentence'), isNull);

      expect(problem('actionable', '**Plan**\n\n- Call Ana.\n- Buy tickets.'), isNotNull, reason: 'plain bullets');
      expect(problem('actionable', '**Plan**\n\n- [ ] Call Ana.\n- Buy tickets.'), isNotNull, reason: 'a plain bullet');
      expect(problem('actionable', '**Plan**\n\nI should call Ana.'), isNotNull, reason: 'no tasks');
      expect(problem('actionable', '**Plan**\n\n1. Call Ana.'), isNotNull, reason: 'numbered, not tasks');
      expect(problem('actionable', '**Plan**\n\n- [ ] Call Ana.\nI liked the flat a lot.'), isNotNull,
          reason: 'content that is not a step');
      expect(problem('actionable', '**Plan**\n\nNo next steps.'), isNotNull, reason: 'not the exact sentence');
      expect(problem('actionable', '**Plan**\n\n- [ ] Call Ana.\n$noNextStepsSentence'), isNotNull);
      expect(problem('actionable', ''), isNotNull);
    });

    test('journal and casual: no bullet or task lines', () {
      for (final id in ['journal', 'casual']) {
        expect(problem(id, '**Day**\n\nI went to the market. I felt calm.\n\nLater I called Mum.'), isNull, reason: id);
        expect(problem(id, '**Day**\n\n- I went to the market.'), isNotNull, reason: id);
        expect(problem(id, '**Day**\n\nI went out.\n* I called Mum.'), isNotNull, reason: id);
        expect(problem(id, '**Day**\n\n- [ ] Call Mum.'), isNotNull, reason: id);
        expect(problem(id, '**Day**\n\n• I went out.'), isNotNull, reason: id);
      }
    });

    test('bullets: at least one bullet and no heading after the title', () {
      expect(problem('bullets', '**Day**\n\n- I went to the market.\n- I called Mum.'), isNull);
      expect(problem('bullets', '**Day**\n\nI went to the market.'), isNotNull, reason: 'no bullet');
      expect(problem('bullets', '**Day**\n\n**Errands**\n- I went to the market.'), isNotNull, reason: 'a heading');
      expect(problem('bullets', '**Day**\n\n## Errands\n- I went to the market.'), isNotNull, reason: 'a heading');
      expect(problem('bullets', '**Day**\n\n- [ ] Call Mum.'), isNotNull, reason: 'tasks are not key points');
    });

    test('concise: no bullets or headings, one to three sentences', () {
      expect(problem('concise', '**Flat**\n\nI liked the flat. We decide by the 10th.'), isNull);
      expect(problem('concise', '**Flat**\n\nI liked the flat, which costs 1.5 times our rent. We decide soon! Sam sees it Sunday?'),
          isNull, reason: 'a decimal is not a sentence end; ! and ? are');
      expect(problem('concise', '**Flat**\n\nOne. Two. Three. Four.'), isNotNull, reason: 'four sentences');
      expect(problem('concise', '**Flat**\n\n- I liked the flat.'), isNotNull, reason: 'a bullet');
      expect(problem('concise', '**Flat**\n\n**Details**\nI liked it.'), isNotNull, reason: 'a heading');
      expect(problem('concise', '**Flat**'), isNotNull, reason: 'only a title');
    });

    test('professional and organised have no form rule beyond the word and thought checks', () {
      expect(problem('professional', '**Plan**\n\n**Tasks**\n- I will send the contract.'), isNull);
    });
  });

  group('joining pieces of a long session', () {
    test('organised and professional keep each piece as it is, later titles read as headings', () {
      for (final id in ['organised', 'professional']) {
        expect(noteStyleById(id).join('**A**\n- one', '**B**\n- two'), '**A**\n- one\n\n**B**\n- two', reason: id);
      }
    });

    test('bullets, journal and casual keep only the first title', () {
      expect(noteStyleById('bullets').join('**A**\n\n- one', '**B**\n\n- two'), '**A**\n\n- one\n\n- two');
      expect(noteStyleById('journal').join('**A**\n\nI went.', '# B\n\nI came back.'), '**A**\n\nI went.\n\nI came back.');
      expect(noteStyleById('casual').join('**A**\n\nHi.', 'No title here.'), '**A**\n\nHi.\n\nNo title here.',
          reason: 'a piece without a title loses nothing');
    });

    test('actionable keeps one title and drops the no-steps sentence when another piece has steps', () {
      final steps = noteStyleById('actionable');
      expect(steps.join('**A**\n\n- [ ] Call Ana.', '**B**\n\n$noNextStepsSentence'), '**A**\n\n- [ ] Call Ana.');
      expect(steps.join('**A**\n\n$noNextStepsSentence', '**B**\n\n- [ ] Call Ana.'), '**A**\n\n- [ ] Call Ana.');
      expect(steps.join('**A**\n\n$noNextStepsSentence', '**B**\n\n$noNextStepsSentence'), '**A**\n\n$noNextStepsSentence');
      final joined = steps.join('**A**\n\n- [ ] Call Ana.', '**B**\n\n- [ ] Buy 2 tickets.');
      expect(joined, '**A**\n\n- [ ] Call Ana.\n\n- [ ] Buy 2 tickets.');
      expect(steps.formProblem(joined), isNull);
    });
  });

  group('appending to a note edited by hand', () {
    test('adds an Added later heading and the fragment without its title, also without a trailing newline', () {
      expect(appendAddedLater('**My plan**\n\nI wrote this myself.', '**New bits**\n\n- Move it to Monday.'),
          '**My plan**\n\nI wrote this myself.\n\n**Added later**\n\n- Move it to Monday.');
      expect(appendAddedLater('Just my words.\n\n\n', '**New**\n- One.\n- Two.'),
          'Just my words.\n\n**Added later**\n\n- One.\n- Two.');
    });

    test('a fragment without a title is appended whole', () {
      expect(appendAddedLater('Mine.', 'Move it to Monday.'), 'Mine.\n\n**Added later**\n\nMove it to Monday.');
    });

    test('when Added later is already the last heading the body goes under it, without a second heading', () {
      const note = '**My plan**\n\nMine.\n\n**Added later**\n\n- Move it to Monday.';
      expect(appendAddedLater(note, '**Team**\n\n- Tell the team.'), '$note\n\n- Tell the team.');
      expect('**Added later**'.allMatches(appendAddedLater(note, '- Tell the team.')).length, 1);
    });

    test('when another heading follows Added later a new Added later heading is added', () {
      const note = '**My plan**\n\n**Added later**\n\n- Move it.\n\n**Shopping**\n- Milk.';
      expect(appendAddedLater(note, '**T**\n\n- Tell the team.'), '$note\n\n**Added later**\n\n- Tell the team.');
    });

    test('a fragment that is only a title keeps it, so nothing said is lost', () {
      expect(appendAddedLater('Mine.', '**Call Ana**'), 'Mine.\n\n**Added later**\n\n**Call Ana**');
    });
  });

  group('Original words, a note made without the model (TASK-113, Round 6, decision 10)', () {
    // Round 7, decision 7: Original words can now be a folder's default (see the group below); the
    // assertions are unchanged, only the title no longer says it cannot be.
    test('has its own id, label and description and is not a style with a prompt', () {
      expect(originalWordsStyleId, 'original');
      expect(noteStyleLabel(originalWordsStyleId), 'Original words');
      expect(originalWordsDescription,
          'Your thoughts exactly as you said or wrote them, in order. Nothing is rewritten.');
      expect(noteStyles.map((s) => s.id), isNot(contains(originalWordsStyleId)));
      expect(isKnownNoteStyle(originalWordsStyleId), isFalse);
    });

    test('the note is its title line, then every thought as captured, separated by blank lines', () {
      expect(originalWordsNote('**Flat visit**\n\n- I liked the flat.', ['I liked the flat.', '  Call the agent.  ']),
          '**Flat visit**\n\nI liked the flat.\n\nCall the agent.');
      expect(originalWordsNote('# Trip\nbody', ['One.']), '# Trip\n\nOne.');
    });

    test('a note without a title line gets none; empty thoughts are left out', () {
      expect(originalWordsNote('Plain words.', ['One.', '  ', 'Two.']), 'One.\n\nTwo.');
      expect(originalWordsNote('', ['One.']), 'One.');
    });

    // A note made in a folder whose default is Original words has no title; a thought that begins
    // with a heading must not gain a copy of that line each time the note is rebuilt (TASK-122).
    test('a first line that is the first thought\'s own heading is not repeated as a title', () {
      const thoughts = ['**Shopping**\nMilk and eggs.', 'Bread.'];
      final made = originalWordsNote('', thoughts);
      expect(made, '**Shopping**\nMilk and eggs.\n\nBread.');
      expect(originalWordsNote(made, thoughts), made, reason: 'rebuilding changes nothing');
      expect(originalWordsNote(made, [...thoughts, 'Tea.']), '$made\n\nTea.');
      expect(originalWordsNote('**Shopping**\n\n- organised', const []), '**Shopping**', reason: 'a title alone stays');
    });

    test('only Original words is made without the model', () {
      expect(noteWithoutModel(originalWordsStyleId, currentNote: '**T**', thoughtTexts: ['a']), '**T**\n\na');
      for (final id in [...noteStyles.map((s) => s.id), manualStyleId]) {
        expect(noteWithoutModel(id, currentNote: '**T**', thoughtTexts: ['a']), isNull, reason: id);
      }
    });
  });

  group('appending a merged note (TASK-113, Round 6, decision 10)', () {
    test('the source goes under the target after a blank line, its title kept as a heading', () {
      expect(appendMergedNote('**Big note**\n\n- a\n', '**Small note**\n\n- b'),
          '**Big note**\n\n- a\n\n**Small note**\n\n- b');
    });

    test('a source that is only a title leaves no empty heading: the title becomes plain text', () {
      expect(appendMergedNote('**Big note**\n\n- a', '**Call Ana**'), '**Big note**\n\n- a\n\nCall Ana');
      expect(appendMergedNote('**Big note**', '# Call Ana:'), '**Big note**\n\nCall Ana:');
    });

    test('a source without a title is appended as it is; an empty side leaves the other', () {
      expect(appendMergedNote('**Big note**', 'Just words.'), '**Big note**\n\nJust words.');
      expect(appendMergedNote('  ', '**Small**\n\n- b'), '**Small**\n\n- b');
      expect(appendMergedNote('**Big note**', '  '), '**Big note**');
    });
  });

  group('the styles a folder can default to (TASK-122, Round 7, decision 7)', () {
    test('every style with a prompt and Original words; never a note edited by hand or an unknown id', () {
      for (final s in noteStyles) {
        expect(isFolderDefaultStyle(s.id), isTrue, reason: s.id);
      }
      expect(isFolderDefaultStyle(originalWordsStyleId), isTrue);
      expect(isFolderDefaultStyle(manualStyleId), isFalse);
      expect(isFolderDefaultStyle('no-such-style'), isFalse);
      // A style with a prompt is still only one of [noteStyles].
      expect(isKnownNoteStyle(originalWordsStyleId), isFalse);
    });

    test('folderDefaultStyle keeps Original words and reads a hand-edit or unknown default as organised', () {
      const folders = [
        FolderDefinition(name: 'Diary', description: 'd', defaultStyleId: originalWordsStyleId),
        FolderDefinition(name: 'Hand', description: 'h', defaultStyleId: manualStyleId),
        FolderDefinition(name: 'Odd', description: 'o', defaultStyleId: 'no-such-style'),
        FolderDefinition(name: 'Work', description: 'w', defaultStyleId: 'journal'),
      ];
      expect(folderDefaultStyle(folders, 'Diary'), originalWordsStyleId);
      expect(folderDefaultStyle(folders, 'Hand'), defaultNoteStyleId);
      expect(folderDefaultStyle(folders, 'Odd'), defaultNoteStyleId);
      expect(folderDefaultStyle(folders, 'Work'), 'journal');
      expect(folderDefaultStyle(folders, 'Missing'), defaultNoteStyleId);
    });
  });

  // User decision 2026-12-07 (styles): "yes the styles you mentioned at launch are fine. we can hide
  // the rest of them". The pickers offered three styles; every stored id stays valid. User decision
  // 2026-12-09 (`style-actionable` = hide): "then let's skip it": Actionable next steps leaves the
  // pickers, so they offer two; a note or folder that already uses it keeps it and it keeps working.
  group('the styles the pickers offer (user decisions 2026-12-07, styles, and 2026-12-09, style-actionable)', () {
    test('Organised and Journal entry, in that order, from the table of valid styles', () {
      // 2026-12-09: this asserted ['organised', 'journal', 'actionable'] and the label 'Actionable next steps'.
      expect(offeredNoteStyleIds, ['organised', 'journal']);
      expect(offeredNoteStyles.map((s) => s.id), ['organised', 'journal']);
      expect(offeredNoteStyles.map((s) => s.label), ['Organised', 'Journal entry']);
      for (final s in offeredNoteStyles) {
        expect(identical(s, noteStyleById(s.id)), isTrue, reason: s.id);
      }
    });

    test('the hidden styles stay valid: stored ids keep working and every spec is still in the table', () {
      expect(noteStyles.map((s) => s.id),
          ['organised', 'concise', 'bullets', 'professional', 'journal', 'actionable', 'casual']);
      // 2026-12-09: 'actionable' joins the hidden styles; it stays a valid id and a valid folder default.
      for (final id in ['concise', 'bullets', 'professional', 'actionable', 'casual']) {
        expect(isKnownNoteStyle(id), isTrue, reason: id);
        expect(isFolderDefaultStyle(id), isTrue, reason: id);
        expect(offeredNoteStyleIds, isNot(contains(id)), reason: id);
      }
    });

    test('a picker lists the offered styles; a note or folder on a hidden style gets that style as an extra', () {
      for (final id in [...offeredNoteStyleIds, originalWordsStyleId, manualStyleId, 'no-such-style']) {
        expect(pickerNoteStyles(id).map((s) => s.id), ['organised', 'journal'], reason: id);
      }
      expect(pickerNoteStyles('professional').map((s) => s.id), ['organised', 'journal', 'professional']);
      for (final id in ['concise', 'bullets', 'casual', 'actionable']) {
        expect(pickerNoteStyles(id).map((s) => s.id), [...offeredNoteStyleIds, id], reason: id);
      }
    });

    test('a note on Actionable next steps still shows it, as the extra row after the offered styles', () {
      final rows = pickerNoteStyles('actionable');
      expect(rows.map((s) => s.id), ['organised', 'journal', 'actionable']);
      expect(rows.last.label, 'Actionable next steps');
      expect(identical(rows.last, noteStyleById('actionable')), isTrue);
      expect(offeredNoteStyles.map((s) => s.id), isNot(contains('actionable')));
      expect(pickerNoteStyles('organised').map((s) => s.id), isNot(contains('actionable')));
    });

    test('the organised style\'s description names the checklist', () {
      expect(noteStyleById('organised').description,
          'A title, an opening line, points and a checklist of what is still to do, with every detail kept.');
    });
  });
}
