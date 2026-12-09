import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_prompts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('buildOrganisePrompt', () {
    test('contains every folder name and description and numbered thoughts', () {
      final prompt = buildOrganisePrompt(['Buy milk.', 'Fix the login bug.']);
      for (final f in defaultFolders) {
        expect(prompt, contains('- ${f.name}: ${f.description}'));
      }
      expect(prompt, contains('Thoughts:\n1. Buy milk.\n2. Fix the login bug.\nAnswer:'));
      expect(prompt, startsWith('<|im_start|>system\n'));
      expect(prompt, endsWith('Answer:<|im_end|>\n<|im_start|>assistant\n'));
      expect(prompt, isNot(contains('Notes already in progress')));
    });

    test('includes open sessions when given', () {
      final prompt = buildOrganisePrompt(
        ['Also remove the second screen.'],
        openSessions: const [OpenSessionContext(folder: 'Work', note: 'Redesign onboarding.')],
      );
      expect(prompt, contains('Notes already in progress:\n[Work] Redesign onboarding.\n\nThoughts:'));
    });

    test('uses a custom folder list', () {
      final prompt = buildOrganisePrompt(['x'],
          folders: const [FolderDefinition(name: 'Gym', description: 'training.')]);
      expect(prompt, contains('- Gym: training.'));
      expect(prompt, isNot(contains('- Work:')));
    });
  });

  group('write prompts', () {
    test('write prompt numbers the thoughts', () {
      final prompt = buildWritePrompt(['One.', 'Two.']);
      expect(prompt, contains('Thoughts:\n1. One.\n2. Two.\n\nWrite the note.<|im_end|>'));
      expect(prompt, contains('All thoughts matter equally'));
    });

    test('chatmlNoThink opens the answer with an empty think block', () {
      for (final prompt in [
        buildStructuredWritePrompt(['One.'], format: ChatFormat.chatmlNoThink),
        buildOrganisePrompt(['One.'], format: ChatFormat.chatmlNoThink),
      ]) {
        expect(prompt, endsWith('<|im_start|>assistant\n<think>\n\n</think>\n\n'));
      }
      expect(buildWritePrompt(['One.']), endsWith('<|im_start|>assistant\n'));
    });

    // User decision 2026-12-09 (second review of 40 sessions: "you can proceed with finishing whatever
    // is pending"): the new forms are on for the shipped models. This asserted NoteStyle.structured
    // (the checklist form, chosen by 2026-12-07 `b-shape`, replaces it) and had no subject filing.
    test('the Qwen3-4B profile has checklist notes, a note for each subject and thinking off', () {
      const p = SynthesisModelProfile.qwen3_4b;
      expect(p.modelFileName, 'qwen3-4b.gguf');
      expect(p.chatFormat, ChatFormat.chatmlNoThink);
      expect(p.noteStyle, NoteStyle.checklist);
      expect(p.subjectNotes, isTrue);
    });

    // User decision 2026-12-09 as above, and 2026-12-07 `c-small`: the small model keeps today's
    // grouping by folder and time. The name said the 4B differed only in its file and write limit; it
    // differs in subject filing too.
    test('the Qwen3-1.7B profile differs from the 4B only in its file, shorter write limit and grouping by folder and time', () {
      const small = SynthesisModelProfile.qwen3_1_7b;
      const big = SynthesisModelProfile.qwen3_4b;
      expect(small.modelFileName, 'qwen3-1.7b.gguf');
      expect(small.chatFormat, big.chatFormat);
      expect(small.noteStyle, NoteStyle.checklist);
      expect(small.noteStyle, big.noteStyle);
      expect(small.subjectNotes, isFalse);
      expect(big.subjectNotes, isTrue);
      expect(small.recentSubjectCandidates, big.recentSubjectCandidates);
      expect(small.sharedWordSubjectCandidates, big.sharedWordSubjectCandidates);
      expect(small.writeWordLimit, 400);
      expect(small.organiseBatchSize, big.organiseBatchSize);
      expect(small.minOutputRatio, big.minOutputRatio);
      expect(small.maxOutputRatio, big.maxOutputRatio);
    });
  });

  group('parseOrganiseReply', () {
    test('accepts a correct reply, tolerating whitespace', () {
      expect(parseOrganiseReply('1: Work\n2:Personal \n 3 : Journal\n', 3, defaultFolders),
          ['Work', 'Personal', 'Journal']);
    });

    test('rejects a missing line', () {
      expect(parseOrganiseReply('1: Work\n2: Personal', 3, defaultFolders), isNull);
    });

    test('rejects an extra line', () {
      expect(parseOrganiseReply('1: Work\n2: Personal', 1, defaultFolders), isNull);
    });

    test('rejects wrong numbering', () {
      expect(parseOrganiseReply('1: Work\n3: Personal', 2, defaultFolders), isNull);
    });

    test('rejects an unknown folder', () {
      expect(parseOrganiseReply('1: Work\n2: Ideas', 2, defaultFolders), isNull);
      expect(parseOrganiseReply('1: work', 1, defaultFolders), isNull);
    });

    test('rejects an empty reply and lines without a number', () {
      expect(parseOrganiseReply('  \n', 1, defaultFolders), isNull);
      expect(parseOrganiseReply('Work', 1, defaultFolders), isNull);
      expect(parseOrganiseReply(': Work', 1, defaultFolders), isNull);
    });

    test('accepts a dot or bracket after the number and blank lines between entries', () {
      expect(parseOrganiseReply('1. Journal\n\n2) Personal\n3 . Work', 3, defaultFolders),
          ['Journal', 'Personal', 'Work']);
    });

    test('ignores one heading line before the entries', () {
      expect(parseOrganiseReply('Thoughts:\n1. Journal\n2. Personal', 2, defaultFolders), ['Journal', 'Personal']);
      expect(parseOrganiseReply('Here are the sorted thoughts:\n\n1: Work', 1, defaultFolders), ['Work']);
    });

    test('rejects any other extra text', () {
      // Two heading lines, a heading with a digit, text after the entries, a comment on an entry.
      expect(parseOrganiseReply('Sure.\nThoughts:\n1: Work', 1, defaultFolders), isNull);
      expect(parseOrganiseReply('The 2 thoughts:\n1: Work\n2: Work', 2, defaultFolders), isNull);
      expect(parseOrganiseReply('1: Work\nAll thoughts are about work.', 1, defaultFolders), isNull);
      expect(parseOrganiseReply('1: Work (the app)', 1, defaultFolders), isNull);
      expect(parseOrganiseReply('Thoughts:', 1, defaultFolders), isNull);
    });

    test('a heading does not excuse a wrong number of entries', () {
      final eight = 'Here are the sorted thoughts:\n${[for (var i = 1; i <= 8; i++) '$i. Work'].join('\n')}';
      expect(parseOrganiseReply(eight, 5, defaultFolders), isNull);
      expect(parseOrganiseReply('Thoughts:\n1. Work', 2, defaultFolders), isNull);
    });
  });

  group('buildOrganiseGrammar', () {
    test('exactly one numbered line per thought, each one of the folders, nothing after', () {
      expect(
        buildOrganiseGrammar(2, defaultFolders),
        'root ::= "1: " folder "\\n2: " folder\n'
        'folder ::= "Work" | "Personal" | "Journal" | "Uncategorized"\n',
      );
      expect(buildOrganiseGrammar(1, defaultFolders), startsWith('root ::= "1: " folder\n'));
    });

    test('folder names are escaped as GBNF string literals', () {
      const folders = [
        FolderDefinition(name: r'Say "hi" \ bye', description: ''),
        FolderDefinition(name: 'Two\nlines\tand\x01', description: ''),
        FolderDefinition(name: 'Café', description: ''),
      ];
      expect(
        buildOrganiseGrammar(1, folders),
        'root ::= "1: " folder\n'
        r'folder ::= "Say \"hi\" \\ bye" | "Two\nlines\tand\x01" | "Café"'
        '\n',
      );
    });

    test('a reply in the form the grammar allows is one parseOrganiseReply accepts', () {
      // One sentence of the grammar's language for 3 thoughts (the host test runs the real sampler).
      const reply = '1: Journal\n2: Work\n3: Uncategorized';
      expect(parseOrganiseReply(reply, 3, defaultFolders), ['Journal', 'Work', 'Uncategorized']);
    });

    test('user folder names with spaces, an apostrophe, quotes, a colon or a leading digit work end to end', () {
      const folders = [
        FolderDefinition(name: 'Side project', description: 'evenings.'),
        FolderDefinition(name: "Kid's school", description: 'homework.'),
        FolderDefinition(name: 'The "Big" Move', description: 'the flat.'),
        FolderDefinition(name: 'Work: Clients', description: 'customers.'),
        FolderDefinition(name: '2027 Goals', description: 'plans.'),
        FolderDefinition(name: 'Uncategorized', description: 'none.'),
      ];
      final prompt = buildOrganisePrompt(['x'], folders: folders);
      for (final f in folders) {
        expect(prompt, contains('- ${f.name}: ${f.description}\n'));
      }
      expect(
        buildOrganiseGrammar(1, folders),
        endsWith('folder ::= "Side project" | "Kid\'s school" | "The \\"Big\\" Move" | "Work: Clients" | '
            '"2027 Goals" | "Uncategorized"\n'),
      );
      const reply = '1: Side project\n2: Kid\'s school\n3: The "Big" Move\n4: Work: Clients\n5: 2027 Goals';
      expect(parseOrganiseReply(reply, 5, folders),
          ['Side project', "Kid's school", 'The "Big" Move', 'Work: Clients', '2027 Goals']);
      expect(parseOrganiseReply('1: Side Project', 1, folders), isNull, reason: 'names match exactly');
    });

    test('rejects a turn without thoughts or folders', () {
      expect(() => buildOrganiseGrammar(0, defaultFolders), throwsArgumentError);
      expect(() => buildOrganiseGrammar(2, const []), throwsArgumentError);
    });
  });

  test('output budgets', () {
    expect(organiseOutputBudget(3), 32);
    expect(writeOutputBudget(100), 256);
    expect(writeOutputBudget(10), 112);
    expect(structuredOutputBudget(100), 226);
  });

  // User decision 2026-12-07 (`c-levels`, FR11.40): "a folder may contain folders; there is no
  // third level". The model sees and answers a child as "Parent / Child"; a session stores the name.
  group('two-level folders', () {
    const folders = [
      FolderDefinition(name: 'Work', description: 'the job.'),
      FolderDefinition(name: 'Atlas', description: 'the Atlas project.', parent: 'Work'),
      FolderDefinition(name: 'Billing', description: 'invoices and payments.', parent: 'Work'),
      FolderDefinition(name: 'Home / Garden', description: 'plants.'),
      FolderDefinition(name: 'Uncategorized', description: 'none.'),
    ];

    test('the prompt lists a child as "- Parent / Child: description", in list order', () {
      final prompt = buildOrganisePrompt(['x'], folders: folders);
      expect(
        prompt,
        contains('- Work: the job.\n'
            '- Work / Atlas: the Atlas project.\n'
            '- Work / Billing: invoices and payments.\n'
            '- Home / Garden: plants.\n'
            '- Uncategorized: none.\n'),
      );
      expect(prompt, isNot(contains('- Atlas:')));
    });

    test('a note already in progress is shown under the label of its folder', () {
      final prompt = buildOrganisePrompt(
        ['x'],
        folders: folders,
        openSessions: const [
          OpenSessionContext(folder: 'Atlas', note: 'Ship the importer.'),
          OpenSessionContext(folder: 'Work', note: 'Plan the quarter.'),
          OpenSessionContext(folder: 'Old folder', note: 'Kept as it is.'),
        ],
      );
      expect(
        prompt,
        contains('Notes already in progress:\n[Work / Atlas] Ship the importer.\n[Work] Plan the quarter.\n'
            '[Old folder] Kept as it is.\n\nThoughts:'),
      );
    });

    test('the grammar offers every label, a child as "Parent / Child"', () {
      expect(
        buildOrganiseGrammar(1, folders),
        'root ::= "1: " folder\n'
        'folder ::= "Work" | "Work / Atlas" | "Work / Billing" | "Home / Garden" | "Uncategorized"\n',
      );
    });

    test('a reply in labels is read back as the folder names sessions store', () {
      expect(
        parseOrganiseReply('1: Work / Atlas\n2: Work\n3: Home / Garden\n4. Work / Billing', 4, folders),
        ['Atlas', 'Work', 'Home / Garden', 'Billing'],
      );
    });

    test('a child is only accepted by its full label, in its exact case', () {
      expect(parseOrganiseReply('1: Atlas', 1, folders), isNull, reason: 'the bare child name is not a label');
      expect(parseOrganiseReply('1: work / atlas', 1, folders), isNull);
      expect(parseOrganiseReply('1: Work / atlas', 1, folders), isNull);
      expect(parseOrganiseReply('1: Work/Atlas', 1, folders), isNull);
      expect(parseOrganiseReply('1: Home / Billing', 1, folders), isNull, reason: 'not under that parent');
      expect(parseOrganiseReply('1: Home', 1, folders), isNull);
    });

    test('the organise budget is unchanged for a single-level list and grows for the longest label', () {
      for (var n = 1; n <= 12; n++) {
        expect(organiseOutputBudget(n), 8 * n + 8);
        expect(organiseOutputBudget(n, defaultFolders), 8 * n + 8, reason: 'single level: as before');
      }
      const longTop = [
        FolderDefinition(name: 'A very long folder name!', description: 'x'),
        FolderDefinition(name: 'Uncategorized', description: 'none.'),
      ];
      expect(organiseOutputBudget(5, longTop), 48, reason: 'no child folder: as before, whatever the names');

      // The longest label is "Work / Billing" (14 bytes); a line is its number, ": ", the label and a line break.
      expect(organiseOutputBudget(5, folders), greaterThan(organiseOutputBudget(5)));
      expect(organiseOutputBudget(5, folders), greaterThanOrEqualTo(5 * (1 + 2 + 14 + 1)));
      expect(organiseOutputBudget(1, folders), greaterThanOrEqualTo(1 + 2 + 14 + 1));

      // A label's token count is at most its UTF-8 byte count: "Été / Café", 12 bytes for 10 characters.
      const accents = [
        FolderDefinition(name: 'Été', description: 'x'),
        FolderDefinition(name: 'Café', description: 'y', parent: 'Été'),
      ];
      expect(organiseOutputBudget(3, accents), greaterThanOrEqualTo(3 * (1 + 2 + 12 + 1)));
      // A short child label never makes the budget smaller than the single-level one.
      const short = [
        FolderDefinition(name: 'A', description: 'x'),
        FolderDefinition(name: 'B', description: 'y', parent: 'A'),
      ];
      expect(organiseOutputBudget(4, short), greaterThanOrEqualTo(organiseOutputBudget(4)));
    });
  });

  test('structured prompt shows a worked example and demands every thought', () {
    final prompt = buildStructuredWritePrompt(['One.', 'Two.']);
    expect(prompt, contains('Every numbered thought must appear in the note.'));
    expect(prompt, contains('Example:\nThoughts:\n1. Remind me to email Daniel'));
    expect(prompt, contains('- I am a bit worried about the noise from the main road.<|im_end|>'));
    expect(prompt, contains('Thoughts:\n1. One.\n2. Two.\n\nWrite the note.<|im_end|>'));
  });

  group('thought coverage', () {
    const shoes = 'I already purchased running shoes yesterday, and we will get one pair for her also.';

    test('a faithful sentence covers the thought whatever the word endings', () {
      expect(thoughtCoverage(shoes, '- I already purchased running shoes; we will get a pair for her.'),
          greaterThan(0.7));
      expect(thoughtsMissingFrom('- I already purchased running shoes; we will get a pair for her.', [shoes]), isEmpty);
    });

    test('a note about other thoughts leaves this one out', () {
      const note = '**Tasks**\n- I need to call the dentist tomorrow at 9:30.';
      expect(thoughtCoverage(shoes, note), lessThan(minThoughtCoverage));
      expect(thoughtsMissingFrom(note, ['Call the dentist tomorrow at nine thirty and book a cleaning.', shoes]), [2]);
    });

    test('thoughts with fewer than four distinctive words are not judged', () {
      expect(thoughtsMissingFrom('Something else entirely.', ['Okay.', 'Water the plants.']), isEmpty);
      expect(thoughtCoverage('', 'anything'), 1);
    });
  });

  group('long thoughts judged stretch by stretch', () {
    // Every word distinctive: the numbers 1000, 1001, ...
    String numbers(int from, int to) => [for (var i = from; i < to; i++) '${1000 + i}'].join(' ');

    test('a note that keeps every stretch of a long thought passes', () {
      final thought = numbers(0, 464);
      expect(longThoughtsWithMissingStretch(numbers(0, 464), [thought]), isEmpty);
    });

    test('a note that drops the second half of a long thought leaves out a stretch, though it passes as a whole', () {
      final thought = numbers(0, 464);
      final note = numbers(0, 232);
      expect(thoughtsMissingFrom(note, [thought]), isEmpty, reason: 'half the words: coverage 0.5');
      expect(longThoughtsWithMissingStretch(note, ['Short thought here today.', thought]), [2]);
    });

    test('stretches are about 100 words: a dropped final 100 words is found, a dropped final 40 is not', () {
      final thought = numbers(0, 300);
      expect(longThoughtsWithMissingStretch(numbers(0, 200), [thought]), [1]);
      expect(longThoughtsWithMissingStretch(numbers(0, 260), [thought]), isEmpty);
    });

    test('a thought under longThoughtWords words is judged only as a whole, as before', () {
      expect(longThoughtsWithMissingStretch(numbers(0, 40), [numbers(0, 149)]), isEmpty);
      expect(longThoughtsWithMissingStretch(numbers(0, 40), [numbers(0, 150)]), [1]);
    });
  });
}
