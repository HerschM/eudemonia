import 'dart:async';

import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_engine.dart' show SynthesisThought;
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_prompts.dart' hide wrapChat;
import 'package:flutter_test/flutter_test.dart';

import 'support/filing_lab.dart';

final DateTime _base = DateTime.utc(2026, 10, 13, 18);

SynthesisThought _t(int id, int minutes, [String? text]) =>
    SynthesisThought(id: id, text: text ?? 'thought $id', time: _base.add(Duration(minutes: minutes)));

const List<FolderDefinition> _folders = [
  FolderDefinition(name: 'Work', description: 'the job.'),
  FolderDefinition(name: 'Home', description: 'the house.'),
  FolderDefinition(name: 'Journal', description: 'feelings.'),
];

const List<FolderDefinition> _oddFolders = [
  FolderDefinition(name: 'Quotes & invoices', description: 'money in.'),
  FolderDefinition(name: 'Work / Atlas app', description: 'the app.'),
  FolderDefinition(name: 'Say "hi"', description: 'quotes.'),
];

const SynthesisModelProfile _profile = SynthesisModelProfile.qwen3_4b;

/// A model double: answers with the queued replies in order and fails the test on an unexpected call.
class _FakeModel {
  final List<String> replies;
  final List<String> prompts = [];
  final List<String?> grammars = [];
  final List<int> budgets = [];

  _FakeModel(this.replies);

  Future<({String text, bool hitOutputCap})> call(String prompt, int maxTokens, {String? grammar}) async {
    if (prompts.length >= replies.length) throw StateError('Unexpected model call ${prompts.length + 1}.');
    prompts.add(prompt);
    grammars.add(grammar);
    budgets.add(maxTokens);
    return (text: replies[prompts.length - 1], hitOutputCap: false);
  }
}

List<int> _idsOf(LabNote note) => [for (final t in note.thoughts) t.id];

void main() {
  group('open notes and their context', () {
    test('a note is joinable by today\'s time rule', () {
      final note = LabNote('S1', 'Work', _t(1, 0))..add(_t(2, 40));
      expect(note.canJoin(_base.add(const Duration(minutes: 85))), isTrue, reason: '45 minutes after the last thought');
      expect(note.canJoin(_base.add(const Duration(minutes: 86))), isFalse, reason: '46 minutes after the last thought');
      final long = LabNote('S2', 'Work', _t(1, 0))..add(_t(2, 40))..add(_t(3, 80));
      expect(long.canJoin(_base.add(const Duration(minutes: 119))), isTrue);
      expect(long.canJoin(_base.add(const Duration(minutes: 120))), isFalse, reason: 'the span is less than 2 hours');
      expect(note.canJoin(_base.subtract(const Duration(minutes: 1))), isFalse, reason: 'before the start');
    });

    test('open notes are lettered most recent first, at most 20, and a note out of time is not shown', () {
      final book = LabNoteBook();
      for (var i = 0; i < 22; i++) {
        book.start('Work', _t(i + 1, i)); // thought i+1 at minute i: S1 oldest, S22 newest
      }
      final open = book.openAt(_base.add(const Duration(minutes: 30)));
      expect(open, hasLength(20));
      expect(open.first.key, 'S22');
      expect(open.last.key, 'S3');
      expect(letterOf(0), 'A');
      expect(letterOf(19), 'T');

      final other = LabNoteBook();
      other.start('Work', _t(1, 0)); // S1 latest thought at minute 0
      other.start('Home', _t(2, 20)); // S2
      other.start('Work', _t(3, 10)); // S3
      expect([for (final n in other.openAt(_base.add(const Duration(minutes: 30)))) n.key], ['S2', 'S3', 'S1']);
      expect([for (final n in other.openAt(_base.add(const Duration(minutes: 30)), folder: 'Work')) n.key], ['S3', 'S1']);
      // 50 minutes: S1 (last thought at 0) is out of time.
      expect([for (final n in other.openAt(_base.add(const Duration(minutes: 50)))) n.key], ['S2', 'S3']);
    });

    test('a tie on the latest thought shows the note started later first', () {
      final book = LabNoteBook();
      book.start('Work', _t(1, 5));
      book.start('Home', _t(2, 5));
      expect([for (final n in book.openAt(_base.add(const Duration(minutes: 6)))) n.key], ['S2', 'S1']);
    });

    test('the context text joins the thoughts with a space and is cut to 40 words', () {
      final short = LabNote('S1', 'Work', _t(1, 0, 'Ask Dev   to move\nthe release.'))..add(_t(2, 1, 'Also Monday.'));
      expect(contextText(short), 'Ask Dev to move the release. Also Monday.');

      final fortyWords = List.generate(40, (i) => 'w${i + 1}').join(' ');
      expect(contextText(LabNote('S2', 'Work', _t(1, 0, fortyWords))), fortyWords, reason: '40 words are not cut');

      final fortyOne = '$fortyWords w41';
      expect(contextText(LabNote('S3', 'Work', _t(1, 0, fortyOne))), '$fortyWords…');

      final across = LabNote('S4', 'Work', _t(1, 0, List.generate(30, (i) => 'a${i + 1}').join(' ')))
        ..add(_t(2, 1, List.generate(30, (i) => 'b${i + 1}').join(' ')));
      final words = contextText(across).replaceAll('…', '').split(' ');
      expect(words, hasLength(40));
      expect(words.last, 'b10');
      expect(contextText(across).endsWith('…'), isTrue);
    });

    test('a thought added out of order goes in at its time', () {
      final note = LabNote('S1', 'Work', _t(2, 10))..add(_t(1, 0))..add(_t(3, 20));
      expect(_idsOf(note), [1, 2, 3]);
    });
  });

  group('chat wrapping', () {
    test('ChatML with the empty think block for chatmlNoThink', () {
      expect(wrapChat(ChatFormat.chatmlNoThink, 'SYS', 'USR'),
          '<|im_start|>system\nSYS<|im_end|>\n<|im_start|>user\nUSR<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n');
    });

    test('ChatML without the think block for chatml', () {
      expect(wrapChat(ChatFormat.chatml, 'SYS', 'USR'),
          '<|im_start|>system\nSYS<|im_end|>\n<|im_start|>user\nUSR<|im_end|>\n<|im_start|>assistant\n');
    });

    test('the output budget of a turn is 8 per thought and 8, and equals the app\'s folder turn', () {
      expect(labOutputBudget(5), 48);
      for (var n = 1; n <= 5; n++) {
        expect(labOutputBudget(n), organiseOutputBudget(n));
      }
    });
  });

  group('target: prompt', () {
    test('the system text is exactly the specified text with one line per folder', () {
      const expected = r'''You file the spoken thoughts of one person onto notes. The thoughts were transcribed by speech recognition, so some words may be wrong.

A note is about one matter: one project, event, person, problem, plan or list. Thoughts about the same matter go onto the same note. Thoughts about different matters go onto different notes, also when they belong in the same folder.

Folders (each is a subject area of the speaker's life):
- Work: the job.
- Home: the house.
- Journal: feelings.

Choose a folder by what the thought is about, not by whether it is a task, a reminder or an idea.

Give one answer for each thought:
- a letter, when the thought is about the same matter as that note in progress;
- "with" and a number, when it is about the same matter as the thought with that number above it;
- "new" and a folder, when it starts a different matter.
A short or unclear thought usually continues the matter of the thought just before it.

Example (another person, with the folders Garden, Band and Diary):
Notes in progress:
A [Band] The gig on the 14th: the set list is nearly done and the van is booked.
Thoughts:
1. The tomatoes need staking before the weekend.
2. Also ask Rhys if he can drive the van.
3. I keep wondering whether I am any good at my job.
4. And water the beans while I am out there.
5. Mum sounded tired on the phone, I should visit more often.
6. Honestly the job thing has been on my mind all month.
Answer:
1: new Garden
2: A
3: new Diary
4: with 1
5: new Diary
6: with 3''';
      final system = buildTargetSystem(_folders);
      expect(system, expected);
      for (final f in _folders) {
        expect(system, contains('- ${f.name}: ${f.description}\n'));
      }
    });

    test('the user text without open notes', () {
      expect(buildTargetUser(const [], ['Ask Dev.', 'Buy stamps.']), 'Thoughts:\n1. Ask Dev.\n2. Buy stamps.\nAnswer:');
    });

    test('the user text with open notes, lettered, with folder and context', () {
      expect(
        buildTargetUser(const [
          OpenNoteView(folder: 'Work', context: 'Release on Monday.'),
          OpenNoteView(folder: 'Home', context: 'Fix the tap…'),
        ], ['One.']),
        'Notes in progress:\nA [Work] Release on Monday.\nB [Home] Fix the tap…\n\nThoughts:\n1. One.\nAnswer:',
      );
    });

    test('the whole prompt is the wrapped system and user text', () {
      final prompt = buildTargetPrompt(['One.'], folders: _folders);
      expect(prompt, wrapChat(ChatFormat.chatmlNoThink, buildTargetSystem(_folders), buildTargetUser(const [], ['One.'])));
      expect(prompt, endsWith('<think>\n\n</think>\n\n'));
      expect(buildTargetPrompt(['One.'], folders: _folders, format: ChatFormat.chatml), isNot(contains('<think>')));
    });
  });

  group('target: grammar', () {
    test('one thought, no open notes: only a new note in a folder', () {
      expect(buildTargetGrammar(1, 0, _folders),
          'root ::= "1: " t1\n'
          't1 ::= "new " folder\n'
          'folder ::= "Work" | "Home" | "Journal"\n');
    });

    test('three thoughts, two letters', () {
      expect(buildTargetGrammar(3, 2, _folders),
          r'root ::= "1: " t1 "\n2: " t2 "\n3: " t3' '\n'
          't1 ::= letter | "new " folder\n'
          't2 ::= letter | "with 1" | "new " folder\n'
          't3 ::= letter | "with 1" | "with 2" | "new " folder\n'
          'letter ::= "A" | "B"\n'
          'folder ::= "Work" | "Home" | "Journal"\n');
    });

    test('without open notes the letter alternative is left out', () {
      final grammar = buildTargetGrammar(2, 0, _folders);
      expect(grammar, isNot(contains('letter')));
      expect(grammar, contains('t2 ::= "with 1" | "new " folder\n'));
    });

    test('a folder name with a space, a slash, an ampersand and quotes is escaped for GBNF', () {
      final grammar = buildTargetGrammar(1, 0, _oddFolders);
      expect(grammar, contains(r'folder ::= "Quotes & invoices" | "Work / Atlas app" | "Say \"hi\""'));
    });

    test('a count of thoughts or letters out of range or an empty folder list throws', () {
      expect(() => buildTargetGrammar(0, 0, _folders), throwsArgumentError);
      expect(() => buildTargetGrammar(1, 21, _folders), throwsArgumentError);
      expect(() => buildTargetGrammar(1, 0, const []), throwsArgumentError);
    });
  });

  group('target: reply parser', () {
    test('a valid reply with a letter, a new folder and with', () {
      final answers = parseTargetReply('1: new Work\n2: A\n3: with 1\n4: with 2\n5: new Home', 5, 2, _folders);
      expect(answers, [
        const FilingAnswer.newNote('Work'),
        const FilingAnswer.note(0),
        const FilingAnswer.withThought(1),
        const FilingAnswer.withThought(2),
        const FilingAnswer.newNote('Home'),
      ]);
    });

    test('blank lines are skipped and the number may be followed by . or )', () {
      expect(parseTargetReply('\n1. new Work\n\n2) B\n', 2, 2, _folders), [const FilingAnswer.newNote('Work'), const FilingAnswer.note(1)]);
    });

    test('a folder with a slash and an ampersand is read whole', () {
      expect(parseTargetReply('1: new Work / Atlas app\n2: new Quotes & invoices', 2, 0, _oddFolders),
          [const FilingAnswer.newNote('Work / Atlas app'), const FilingAnswer.newNote('Quotes & invoices')]);
    });

    test('a wrong count of lines returns null', () {
      expect(parseTargetReply('1: new Work', 2, 0, _folders), isNull);
      expect(parseTargetReply('1: new Work\n2: new Work\n3: new Work', 2, 0, _folders), isNull);
      expect(parseTargetReply('', 1, 0, _folders), isNull);
    });

    test('a wrong number or numbering returns null', () {
      expect(parseTargetReply('2: new Work\n1: new Work', 2, 0, _folders), isNull);
      expect(parseTargetReply('1: new Work\n3: new Work', 2, 0, _folders), isNull);
    });

    test('a with that points at itself or forward returns null', () {
      expect(parseTargetReply('1: new Work\n2: with 2', 2, 0, _folders), isNull);
      expect(parseTargetReply('1: with 2\n2: new Work', 2, 0, _folders), isNull);
      expect(parseTargetReply('1: with 1\n2: new Work', 2, 0, _folders), isNull);
      expect(parseTargetReply('1: new Work\n2: with 0', 2, 0, _folders), isNull);
      expect(parseTargetReply('1: new Work\n2: with 01', 2, 0, _folders), isNull);
    });

    test('an unknown letter returns null', () {
      expect(parseTargetReply('1: C', 1, 2, _folders), isNull);
      expect(parseTargetReply('1: A', 1, 0, _folders), isNull);
      expect(parseTargetReply('1: a', 1, 2, _folders), isNull, reason: 'a lower-case letter is not a note');
    });

    test('an unknown folder, a new without a folder or other text returns null', () {
      expect(parseTargetReply('1: new Garden', 1, 0, _folders), isNull);
      expect(parseTargetReply('1: new', 1, 0, _folders), isNull);
      expect(parseTargetReply('1: Work', 1, 0, _folders), isNull);
      expect(parseTargetReply('1: new Work please', 1, 0, _folders), isNull);
      expect(parseTargetReply('Thoughts:\n1: new Work', 1, 0, _folders), isNull);
    });
  });

  group('assignment', () {
    test('a letter joins that open note', () {
      final book = LabNoteBook();
      final a = book.start('Work', _t(1, 0));
      final b = book.start('Home', _t(2, 5));
      final shown = book.openAt(_base.add(const Duration(minutes: 10))); // [b, a]
      final batch = [_t(3, 10), _t(4, 11)];
      applyAnswers(batch: batch, answers: [const FilingAnswer.note(1), const FilingAnswer.note(0)], shown: shown, book: book);
      expect(_idsOf(a), [1, 3]);
      expect(_idsOf(b), [2, 4]);
      expect(book.notes, hasLength(2));
    });

    test('new starts a note in the folder, in order, with the next key', () {
      final book = LabNoteBook();
      final placed = applyAnswers(
        batch: [_t(1, 0), _t(2, 1)],
        answers: [const FilingAnswer.newNote('Work'), const FilingAnswer.newNote('Home')],
        shown: const [],
        book: book,
      );
      expect([for (final n in book.notes) '${n.key}:${n.folder}:${_idsOf(n)}'], ['S1:Work:[1]', 'S2:Home:[2]']);
      expect(placed, book.notes);
    });

    test('with chains: 3 with 2, 2 with 1, 1 new', () {
      final book = LabNoteBook();
      final placed = applyAnswers(
        batch: [_t(1, 0), _t(2, 1), _t(3, 2)],
        answers: [const FilingAnswer.newNote('Work'), const FilingAnswer.withThought(1), const FilingAnswer.withThought(2)],
        shown: const [],
        book: book,
      );
      expect(book.notes, hasLength(1));
      expect(_idsOf(book.notes.single), [1, 2, 3]);
      expect(placed.map((n) => n.key), ['S1', 'S1', 'S1']);
    });

    test('with follows a thought that joined an open note', () {
      final book = LabNoteBook();
      final a = book.start('Work', _t(1, 0));
      final shown = book.openAt(_base.add(const Duration(minutes: 5)));
      applyAnswers(
        batch: [_t(2, 5), _t(3, 6)],
        answers: [const FilingAnswer.note(0), const FilingAnswer.withThought(1)],
        shown: shown,
        book: book,
      );
      expect(_idsOf(a), [1, 2, 3]);
      expect(book.notes, hasLength(1));
    });

    test('a letter whose note the thought cannot join by time starts a new note in that note\'s folder', () {
      final book = LabNoteBook();
      final a = book.start('Work', _t(1, 0));
      final shown = [a];
      // The model saw note A when the batch began, but the thought is 50 minutes after its last thought.
      applyAnswers(batch: [_t(2, 50)], answers: [const FilingAnswer.note(0)], shown: shown, book: book);
      expect(_idsOf(a), [1]);
      expect(book.notes, hasLength(2));
      expect(book.notes.last.folder, 'Work');
      expect(_idsOf(book.notes.last), [2]);
    });

    test('a new note in twostep takes the folder of the turn', () {
      final book = LabNoteBook();
      applyAnswers(batch: [_t(1, 0)], answers: [const FilingAnswer.newNote()], shown: const [], book: book, folder: 'Journal');
      expect(book.notes.single.folder, 'Journal');
      expect(
        () => applyAnswers(batch: [_t(2, 1)], answers: [const FilingAnswer.newNote()], shown: const [], book: book),
        throwsStateError,
      );
    });

    test('a different number of answers and thoughts is refused', () {
      expect(() => applyAnswers(batch: [_t(1, 0)], answers: const [], shown: const [], book: LabNoteBook()), throwsArgumentError);
    });
  });

  group('twostep: grouping prompt, grammar and parser', () {
    test('the system text is exactly the specified text', () {
      const expected = r'''You sort the spoken thoughts of one person onto notes. All of these thoughts belong in the same folder. The thoughts were transcribed by speech recognition, so some words may be wrong.

A note is about one matter: one project, event, person, problem, plan or list. Thoughts about the same matter go onto the same note. Thoughts about different matters go onto different notes.

Give one answer for each thought:
- a letter, when the thought is about the same matter as that note in progress;
- "with" and a number, when it is about the same matter as the thought with that number above it;
- "new", when it starts a different matter.
A short or unclear thought usually continues the matter of the thought just before it.

Example (another person, folder Diary):
Notes in progress:
A Doubts about the job: I keep wondering whether I am any good at it.
Thoughts:
1. Mum sounded tired on the phone, I should visit more often.
2. Honestly the job thing has been on my mind all month.
3. She said the stairs are getting hard for her.
4. Slept badly again, three nights in a row now.
Answer:
1: new
2: A
3: with 1
4: new''';
      expect(groupSystem, expected);
    });

    test('the user text without and with open notes of the folder', () {
      const folder = FolderDefinition(name: 'Work', description: 'the job.');
      expect(buildGroupUser(folder, const [], ['One.', 'Two.']), 'Folder: Work: the job.\n\nThoughts:\n1. One.\n2. Two.\nAnswer:');
      expect(
        buildGroupUser(folder, const [
          OpenNoteView(folder: 'Work', context: 'Release on Monday.'),
          OpenNoteView(folder: 'Work', context: 'Hiring plan…'),
        ], ['One.']),
        'Folder: Work: the job.\n\nNotes in progress:\nA Release on Monday.\nB Hiring plan…\n\nThoughts:\n1. One.\nAnswer:',
      );
      final prompt = buildGroupPrompt(['One.'], folder: folder);
      expect(prompt, wrapChat(ChatFormat.chatmlNoThink, groupSystem, buildGroupUser(folder, const [], ['One.'])));
    });

    test('the grammar has new alone, with the letters and with the earlier numbers', () {
      expect(buildGroupGrammar(1, 0), 'root ::= "1: " t1\nt1 ::= "new"\n');
      expect(buildGroupGrammar(3, 2),
          r'root ::= "1: " t1 "\n2: " t2 "\n3: " t3' '\n'
          't1 ::= letter | "new"\n'
          't2 ::= letter | "with 1" | "new"\n'
          't3 ::= letter | "with 1" | "with 2" | "new"\n'
          'letter ::= "A" | "B"\n');
      expect(() => buildGroupGrammar(0, 0), throwsArgumentError);
    });

    test('the parser reads new alone, letters and with', () {
      expect(parseGroupReply('1: new\n2: A\n3: with 1\n4: new', 4, 1), [
        const FilingAnswer.newNote(),
        const FilingAnswer.note(0),
        const FilingAnswer.withThought(1),
        const FilingAnswer.newNote(),
      ]);
    });

    test('the parser refuses a folder after new, an unknown letter, a wrong count and a forward with', () {
      expect(parseGroupReply('1: new Work', 1, 0), isNull);
      expect(parseGroupReply('1: A', 1, 0), isNull);
      expect(parseGroupReply('1: new', 2, 0), isNull);
      expect(parseGroupReply('1: new\n2: with 3\n3: new', 3, 0), isNull);
      expect(parseGroupReply('1: new\n2: with 2', 2, 0), isNull);
    });
  });

  group('FilingLab target', () {
    FilingLab lab(_FakeModel model, {List<String>? rejections, FilingVariant variant = FilingVariant.target}) => FilingLab(
          variant: variant,
          profile: _profile,
          folders: _folders,
          generate: model.call,
          onRejected: (ids, reason) => rejections?.add('$ids $reason'),
        );

    test('one turn files a batch: new, a letter of a note from an earlier call and with', () async {
      final model = _FakeModel(['1: new Work', '1: A\n2: new Home\n3: with 2']);
      final l = lab(model);
      expect(await l.file([_t(1, 0)]), isEmpty);
      expect(await l.file([_t(2, 5), _t(3, 6), _t(4, 7)]), isEmpty);
      expect([for (final n in l.book.notes) '${n.key}:${n.folder}:${_idsOf(n)}'], ['S1:Work:[1, 2]', 'S2:Home:[3, 4]']);
      expect(model.budgets, [16, 32]);
      expect(model.prompts[0], isNot(contains('Notes in progress:\nA [Work]')), reason: 'no open notes in the first turn');
      expect(model.prompts[1], contains('Notes in progress:\nA [Work] thought 1\n\nThoughts:\n1. thought 2\n2. thought 3\n3. thought 4\nAnswer:'));
      expect(model.grammars[0], buildTargetGrammar(1, 0, _folders));
      expect(model.grammars[1], buildTargetGrammar(3, 1, _folders));
    });

    test('time groups and batches of five are cut as today', () async {
      // Six thoughts 5 minutes apart: a batch of 5 and a batch of 1; then one 60 minutes later: its own time group.
      final model = _FakeModel([
        '1: new Work\n2: with 1\n3: with 2\n4: with 3\n5: with 4',
        '1: A',
        '1: new Home',
      ]);
      final l = lab(model);
      final thoughts = [for (var i = 0; i < 6; i++) _t(i + 1, i * 5), _t(7, 25 + 5 * 6 + 45 + 10)];
      expect(await l.file(thoughts), isEmpty);
      expect(model.prompts, hasLength(3));
      expect(model.prompts[1], contains('Thoughts:\n1. thought 6\nAnswer:'));
      expect(model.prompts[2], contains('Thoughts:\n1. thought 7\nAnswer:'));
      expect(model.prompts[2], isNot(contains('Notes in progress:\nA [Work] thought')), reason: 'the first note is out of time');
      expect([for (final n in l.book.notes) _idsOf(n)], [
        [1, 2, 3, 4, 5, 6],
        [7],
      ]);
    });

    test('an invalid reply splits the batch in halves, each asked again with the notes so far', () async {
      final rejections = <String>[];
      final model = _FakeModel(['garbage', '1: new Work\n2: with 1', '1: A']);
      final l = lab(model, rejections: rejections);
      expect(await l.file([_t(1, 0), _t(2, 1), _t(3, 2)]), isEmpty);
      expect(model.prompts, hasLength(3));
      expect(model.prompts[1], contains('1. thought 1\n2. thought 2\nAnswer:'));
      expect(model.prompts[2], contains('Notes in progress:\nA [Work] thought 1 thought 2\n\nThoughts:\n1. thought 3\nAnswer:'));
      expect(_idsOf(l.book.notes.single), [1, 2, 3]);
      expect(rejections, hasLength(1));
      expect(rejections.single, startsWith('[1, 2, 3] not in the expected form: "garbage"'));
    });

    test('a single thought that still fails is unfiled; the others are filed', () async {
      final rejections = <String>[];
      final model = _FakeModel(['x', 'x', '1: new Home']);
      final l = lab(model, rejections: rejections);
      expect(await l.file([_t(1, 0), _t(2, 1)]), [1]);
      expect(_idsOf(l.book.notes.single), [2]);
      expect(rejections, hasLength(2));
    });

    test('a reply that hit the output limit is invalid even when it parses', () async {
      final replies = [(text: '1: new Work', hitOutputCap: true), (text: '1: new Work', hitOutputCap: false)];
      var calls = 0;
      final l = FilingLab(
        variant: FilingVariant.target,
        profile: _profile,
        folders: _folders,
        generate: (prompt, max, {grammar}) async => replies[calls++],
      );
      expect(await l.file([_t(1, 0)]), [1], reason: 'one thought cannot be split: it is unfiled');
      expect(l.book.notes, isEmpty);
      expect(calls, 1);
    });

    test('a letter whose note went out of time during the batch starts a new note in its folder', () async {
      // Note S1 (thought 1 at minute 0) is open for the batch starting at minute 40; thought 3 at minute 50 follows
      // thought 2 (minute 40) by 10 minutes, but thought 2 went elsewhere, so S1's last thought is 50 minutes old.
      final model = _FakeModel(['1: new Work', '1: new Home\n2: A']);
      final l = lab(model);
      await l.file([_t(1, 0)]);
      expect(await l.file([_t(2, 40), _t(3, 50)]), isEmpty);
      expect([for (final n in l.book.notes) '${n.folder}:${_idsOf(n)}'], ['Work:[1]', 'Home:[2]', 'Work:[3]']);
    });

    test('the model double refuses a call it was not given a reply for', () async {
      final l = lab(_FakeModel([]));
      await expectLater(l.file([_t(1, 0)]), throwsStateError);
    });
  });

  group('FilingLab twostep', () {
    FilingLab lab(_FakeModel model, {List<String>? rejections}) => FilingLab(
          variant: FilingVariant.twostep,
          profile: _profile,
          folders: _folders,
          generate: model.call,
          onRejected: (ids, reason) => rejections?.add('$ids $reason'),
        );

    test('a lone thought of a folder with no open note starts a note without a grouping turn', () async {
      final model = _FakeModel(['1: Work\n2: Home']);
      final l = lab(model);
      expect(await l.file([_t(1, 0), _t(2, 1)]), isEmpty);
      expect(model.prompts, hasLength(1));
      expect(model.prompts.single, contains('You sort the spoken thoughts of one person into folders.'), reason: "today's folder turn");
      expect([for (final n in l.book.notes) '${n.folder}:${_idsOf(n)}'], ['Work:[1]', 'Home:[2]']);
    });

    test('the folder turn is today\'s prompt with the open notes as sessions, then one grouping turn per folder in order', () async {
      final model = _FakeModel([
        '1: Work\n2: Home\n3: Work\n4: Work\n5: Journal', // folder turn
        '1: A\n2: new\n3: with 2', // grouping turn of Work (thoughts 3, 5, 6 renumbered 1..3)
        '1: new', // Home has one thought and an open note: a grouping turn
      ]);
      final l = lab(model);
      l.book
        ..start('Work', _t(1, 0))
        ..start('Home', _t(2, 1));
      expect(await l.file([_t(3, 5), _t(4, 6), _t(5, 7), _t(6, 8), _t(7, 9)]), isEmpty);

      // Today's folder turn, with the open notes (most recent first) as the sessions in progress.
      expect(model.prompts[0], contains('Notes already in progress:\n[Home] thought 2\n[Work] thought 1\n\n'));
      expect(model.prompts[0], contains('Thoughts:\n1. thought 3\n2. thought 4\n3. thought 5\n4. thought 6\n5. thought 7\nAnswer:'));
      expect(model.grammars[0], buildOrganiseGrammar(5, _folders));
      expect(model.budgets[0], 48);

      // Work (first thought 3): thoughts 3, 5, 6; the open Work note is A.
      expect(model.prompts[1], contains('Folder: Work: the job.\n\nNotes in progress:\nA thought 1\n\nThoughts:\n1. thought 3\n2. thought 5\n3. thought 6\nAnswer:'));
      expect(model.grammars[1], buildGroupGrammar(3, 1));
      expect(model.budgets[1], 32);
      // Home (first thought 4): one thought and one open note: a grouping turn.
      expect(model.prompts[2], contains('Folder: Home: the house.\n\nNotes in progress:\nA thought 2\n\nThoughts:\n1. thought 4\nAnswer:'));
      // Journal (thought 7): alone, no open note, no turn.
      expect(model.prompts, hasLength(3));
      expect([for (final n in l.book.notes) '${n.key}:${n.folder}:${_idsOf(n)}'],
          ['S1:Work:[1, 3]', 'S2:Home:[2]', 'S3:Work:[5, 6]', 'S4:Home:[4]', 'S5:Journal:[7]']);
    });

    test('open notes of the folder are re-lettered most recent first', () async {
      final model = _FakeModel(['1: Work\n2: Work', '1: B\n2: A']);
      final l = lab(model);
      l.book
        ..start('Work', _t(1, 0)) // S1, older
        ..start('Home', _t(2, 3))
        ..start('Work', _t(3, 5)); // S3, newer
      expect(await l.file([_t(4, 8), _t(5, 9)]), isEmpty);
      // In the Work grouping turn A is S3 (newer) and B is S1.
      expect(model.prompts[1], contains('Notes in progress:\nA thought 3\nB thought 1\n\n'));
      expect([for (final n in l.book.notes) _idsOf(n)], [
        [1, 4],
        [2],
        [3, 5],
      ]);
    });

    test('a grouping turn that is rejected is split in halves; a single thought that still fails starts a note', () async {
      final rejections = <String>[];
      final model = _FakeModel([
        '1: Work\n2: Work\n3: Work', // folder turn
        'nonsense', // grouping of 3 rejected
        '1: new\n2: with 1', // first half (thoughts 1, 2 renumbered) fine, no open notes
        'nonsense', // second half: thought 3 alone has an open note now, its turn fails
      ]);
      final l = lab(model, rejections: rejections);
      expect(await l.file([_t(1, 0), _t(2, 1), _t(3, 2)]), isEmpty, reason: 'filed, not unfiled');
      expect([for (final n in l.book.notes) '${n.folder}:${_idsOf(n)}'], ['Work:[1, 2]', 'Work:[3]']);
      expect(rejections, hasLength(2));
      expect(rejections.first, startsWith('[1, 2, 3] not in the expected form: "nonsense"'));
      expect(rejections.last, startsWith('[3] not in the expected form'));
    });

    test('a rejected folder turn is split like any batch and a single thought that fails is unfiled', () async {
      final model = _FakeModel(['nope', 'nope', '1: Home']);
      final l = lab(model);
      expect(await l.file([_t(1, 0), _t(2, 1)]), [1]);
      expect([for (final n in l.book.notes) _idsOf(n)], [
        [2],
      ]);
    });

    test('a letter in a grouping turn for a note that went out of time starts a new note in the folder', () async {
      final model = _FakeModel(['1: Work\n2: Work', '1: new\n2: A']);
      final l = lab(model);
      l.book.start('Work', _t(1, 0));
      // The note is open for the batch beginning at minute 40, but thought 3 at minute 50 is 50 minutes after its last thought.
      expect(await l.file([_t(2, 40), _t(3, 50)]), isEmpty);
      expect([for (final n in l.book.notes) _idsOf(n)], [
        [1],
        [2],
        [3],
      ]);
      expect([for (final n in l.book.notes) n.folder], ['Work', 'Work', 'Work']);
    });
  });

  group('folders variant', () {
    test('the order is stable, depends only on the ids and is not the input order', () {
      final ids = [for (var i = 1; i <= 40; i++) 'fl-nik-${i.toString().padLeft(2, '0')}'];
      final order = labOrder(ids);
      expect(order, hasLength(40));
      expect(order.toSet(), ids.toSet());
      expect(labOrder(ids.reversed), order);
      expect(labOrder([...ids]..shuffle()), order);
      expect(order, isNot(ids));
    });

    test('FNV-1a is the published 32-bit function', () {
      expect(fnv1a32(''), 0x811C9DC5);
      expect(fnv1a32('a'), 0xE40C292C);
      expect(fnv1a32('foobar'), 0xBF9CF968);
    });

    test('the lists: the app\'s default folders, the top-level ones of the speaker, the whole list', () {
      const own = [
        FolderDefinition(name: 'Work', description: 'w'),
        FolderDefinition(name: 'Work / Atlas app', description: 'a'),
        FolderDefinition(name: 'Journal', description: 'j'),
        FolderDefinition(name: 'Uncategorized', description: 'u'),
      ];
      expect(folderListFor(FolderListKind.defaultList, own), same(defaultFolders));
      expect([for (final f in folderListFor(FolderListKind.top, own)) f.name], ['Work', 'Journal', 'Uncategorized']);
      expect([for (final f in folderListFor(FolderListKind.full, own)) f.name], [for (final f in own) f.name]);
      expect(FolderListKind.values.map((k) => k.label), ['default', 'top', 'full']);
    });

    test('default: right when the chosen folder is in the thought\'s default list', () {
      bool right(String? chosen) => folderRight(FolderListKind.defaultList, chosen,
          defaultAccepted: ['Work'], fullAccepted: ['Work / Atlas app']);
      expect(right('Work'), isTrue);
      expect(right('Personal'), isFalse);
      expect(right(null), isFalse);
    });

    test('top: right when the chosen folder equals the part before / of one of the full folders', () {
      bool right(String? chosen, List<String> full) =>
          folderRight(FolderListKind.top, chosen, defaultAccepted: ['Work'], fullAccepted: full);
      expect(right('Work', ['Work / Atlas app']), isTrue);
      expect(right('Work', ['Work']), isTrue);
      expect(right('Work', ['Work / Hiring', 'Personal']), isTrue);
      expect(right('Personal', ['Work / Atlas app']), isFalse);
      expect(right('Work / Atlas app', ['Work / Atlas app']), isFalse, reason: 'the top list has no second level');
      expect(right(null, ['Work']), isFalse);
    });

    test('full: right when the chosen folder is in the full list; topRight compares the part before /', () {
      bool right(String? chosen, List<String> full) =>
          folderRight(FolderListKind.full, chosen, defaultAccepted: ['Work'], fullAccepted: full);
      bool topRight(String? chosen, List<String> full) =>
          folderTopRight(FolderListKind.full, chosen, defaultAccepted: ['Work'], fullAccepted: full);
      expect(right('Work / Atlas app', ['Work / Atlas app']), isTrue);
      expect(right('Work', ['Work / Atlas app']), isFalse);
      expect(right('Work / Hiring', ['Work / Atlas app']), isFalse);
      expect(topRight('Work / Hiring', ['Work / Atlas app']), isTrue);
      expect(topRight('Work', ['Work / Atlas app']), isTrue);
      expect(topRight('Work / Atlas app', ['Work']), isTrue);
      expect(topRight('Personal / Wedding', ['Work / Atlas app']), isFalse);
      expect(topRight(null, ['Work']), isFalse);
    });

    test('topRight of the default and top lists equals right', () {
      for (final kind in [FolderListKind.defaultList, FolderListKind.top]) {
        for (final chosen in ['Work', 'Personal', null]) {
          expect(
            folderTopRight(kind, chosen, defaultAccepted: ['Work'], fullAccepted: ['Work / Atlas app']),
            folderRight(kind, chosen, defaultAccepted: ['Work'], fullAccepted: ['Work / Atlas app']),
          );
        }
      }
    });

    test('chooseFolders asks today\'s folder turn in batches of five and splits invalid replies', () async {
      final texts = [for (var i = 1; i <= 7; i++) 'thought $i'];
      final model = _FakeModel([
        '1: Work\n2: Work\n3: Home\n4: Home\n5: Journal', // batch 1
        'bad', // batch 2 (two thoughts) rejected
        '1: Work', // thought 6 alone
        'bad', // thought 7 alone fails again
      ]);
      final rejected = <List<int>>[];
      final chosen = await chooseFolders(
        texts: texts,
        folders: _folders,
        profile: _profile,
        generate: model.call,
        onRejected: (positions, reason) => rejected.add(positions),
      );
      expect(chosen, ['Work', 'Work', 'Home', 'Home', 'Journal', 'Work', null]);
      expect(rejected, [
        [5, 6],
        [6],
      ]);
      expect(model.prompts[0], contains('Thoughts:\n1. thought 1\n2. thought 2\n3. thought 3\n4. thought 4\n5. thought 5\nAnswer:'));
      expect(model.prompts[0], isNot(contains('Notes already in progress')));
      expect(model.grammars[0], buildOrganiseGrammar(5, _folders));
    });
  });

  group('note book: keys and removal', () {
    test('a key is never used twice, also after a note was removed', () {
      final book = LabNoteBook();
      book.start('Work', _t(1, 0));
      final second = book.start('Home', _t(2, 1));
      book.start('Work', _t(3, 2));
      book.remove(second);
      expect([for (final n in book.notes) n.key], ['S1', 'S3']);
      expect(book.start('Work', _t(4, 3)).key, 'S4');
    });

    test('the folder of a note can be set after it was started', () {
      final note = LabNoteBook().start('', _t(1, 0));
      note.folder = 'Home';
      expect(note.folder, 'Home');
    });
  });

  group('single: cutting words', () {
    test('the texts are joined by a space, split on any white space and cut with …', () {
      expect(cutWords(['Ask Dev   to move\nthe release.', 'Also Monday.'], 40), 'Ask Dev to move the release. Also Monday.');
      expect(cutWords(['a b c d'], 4), 'a b c d', reason: 'exactly the limit is not cut');
      expect(cutWords(['a b c', 'd e'], 4), 'a b c d…');
      expect(cutWords(const [], 4), '');
    });

    test('the context text is the same cut at 40 words', () {
      final words = List.generate(41, (i) => 'w${i + 1}');
      expect(contextText(LabNote('S1', 'Work', _t(1, 0, words.join(' ')))), '${words.take(40).join(' ')}…');
    });

    test('the item text of a folder turn is the thoughts of the note cut to 80 words', () {
      final fifty = List.generate(50, (i) => 'a${i + 1}').join(' ');
      final note = LabNote('S1', '', _t(1, 0, fifty))..add(_t(2, 1, List.generate(50, (i) => 'b${i + 1}').join(' ')));
      final item = folderItemText(note);
      expect(item.endsWith('…'), isTrue);
      final words = item.replaceAll('…', '').split(' ');
      expect(words, hasLength(80));
      expect(words.first, 'a1');
      expect(words.last, 'b30');
      expect(defaultFolderWords, 80);

      final exact = LabNote('S2', '', _t(1, 0, List.generate(80, (i) => 'w${i + 1}').join(' ')));
      expect(folderItemText(exact).endsWith('…'), isFalse, reason: '80 words are not cut');
      expect(folderItemText(note, wordLimit: 3), 'a1 a2 a3…');
      expect(folderItemText(LabNote('S3', '', _t(1, 0, 'Short one.'))..add(_t(2, 1, 'And two.'))), 'Short one. And two.');
    });
  });

  group('single: prompt', () {
    test('the system text is exactly the specified text and has the three examples', () {
      const expected = r'''You keep the notes of one person in order. Each note is about one matter: one project, event, person, problem, plan or list. The person's thoughts were spoken and transcribed by speech recognition, so some words may be wrong.

You are shown the notes so far, each by its first words, and one new thought. Say where the new thought goes:
- the letter of a note, when the thought is about the same matter as that note: it continues it, adds a detail to it or corrects something in it;
- "new", when it is about a different matter from all of them.
Different matters stay on different notes, also when they are of the same kind: two different worries are two notes, two different clients are two notes. A short thought that would mean nothing on its own ("also the blue one") continues the note of the thought before it.

Example:
Notes so far:
A. The gig on the 14th, the set list is nearly done and the van is booked.
B. The tomatoes need staking before the weekend.
C. I keep wondering whether I am any good at my job.
The thought before this one went to: C
New thought: Also ask Rhys if he can drive the van.
Answer: A

Example:
Notes so far:
A. The gig on the 14th, the set list is nearly done and the van is booked.
B. The tomatoes need staking before the weekend.
C. I keep wondering whether I am any good at my job.
The thought before this one went to: A
New thought: Mum sounded tired on the phone, I should visit more often.
Answer: new

Example:
Notes so far:
A. The gig on the 14th, the set list is nearly done and the van is booked.
B. The tomatoes need staking before the weekend.
C. I keep wondering whether I am any good at my job.
The thought before this one went to: B
New thought: And the beans.
Answer: B''';
      expect(singleSystem, expected);
      expect('Example:\nNotes so far:\n'.allMatches(singleSystem), hasLength(3));
      expect(singleSystem, contains('New thought: Also ask Rhys if he can drive the van.\nAnswer: A\n'));
      expect(singleSystem, contains('New thought: Mum sounded tired on the phone, I should visit more often.\nAnswer: new\n'));
      expect(singleSystem, endsWith('New thought: And the beans.\nAnswer: B'));
    });

    test('the user text without the line about the thought before', () {
      expect(buildSingleUser(['A. Release on Monday.', 'B. Fix the tap…'], 'Ask Dev.'),
          'Notes so far:\nA. Release on Monday.\nB. Fix the tap…\nNew thought: Ask Dev.\nAnswer:');
    });

    test('the user text with the line about the thought before', () {
      expect(buildSingleUser(['A. Release on Monday.', 'C. Fix the tap…'], 'Ask Dev.', previousLetter: 'C'),
          'Notes so far:\nA. Release on Monday.\nC. Fix the tap…\nThe thought before this one went to: C\nNew thought: Ask Dev.\nAnswer:');
    });

    test('line breaks in a thought become spaces', () {
      expect(buildSingleUser(['A. One.'], 'Ask Dev\nto move it\r\nand\rmore.'),
          'Notes so far:\nA. One.\nNew thought: Ask Dev to move it and more.\nAnswer:');
    });

    test('the whole prompt is the wrapped system and user text', () {
      final prompt = buildSinglePrompt(['A. One.'], 'Two.', previousLetter: 'A');
      expect(prompt, wrapChat(ChatFormat.chatmlNoThink, singleSystem, buildSingleUser(['A. One.'], 'Two.', previousLetter: 'A')));
      expect(buildSinglePrompt(['A. One.'], 'Two.', format: ChatFormat.chatml), isNot(contains('<think>')));
      expect(singleOutputBudget, 4);
    });

    test('the user text of a turn starts with the notes block of the turn before when no note was created', () {
      final lines = ['A. One.', 'B. Two.'];
      final block = buildSingleNotesBlock(lines);
      expect(block, 'Notes so far:\nA. One.\nB. Two.\n');
      expect(buildSingleUser(lines, 'Three.'), startsWith(block));
      expect(buildSingleUser(lines, 'Four.', previousLetter: 'A'), startsWith(block));
      // So the whole prompt of the second turn starts with the system text and the block of the first.
      final shared = '<|im_start|>system\n$singleSystem<|im_end|>\n<|im_start|>user\n$block';
      expect(buildSinglePrompt(lines, 'Three.'), startsWith(shared));
      expect(buildSinglePrompt(lines, 'Four.', previousLetter: 'A'), startsWith(shared));
    });
  });

  group('single: grammar and parser', () {
    test('the grammar is one shown letter or new', () {
      expect(buildSingleGrammar(['A']), 'root ::= "A" | "new"\n');
      expect(buildSingleGrammar(['A', 'B', 'C']), 'root ::= "A" | "B" | "C" | "new"\n');
      expect(buildSingleGrammar(['B', 'D']), 'root ::= "B" | "D" | "new"\n', reason: 'letters are fixed, not consecutive');
      expect(() => buildSingleGrammar(const []), throwsArgumentError);
    });

    test('the parser accepts a shown letter and new, also with white space around', () {
      expect(parseSingleReply('A', ['A', 'C']), 'A');
      expect(parseSingleReply('C', ['A', 'C']), 'C');
      expect(parseSingleReply('new', ['A']), 'new');
      expect(parseSingleReply('  new\n', ['A']), 'new');
      expect(parseSingleReply(' B \n', ['B']), 'B');
    });

    test('the parser rejects a letter that is not shown, lower case and extra text', () {
      expect(parseSingleReply('B', ['A', 'C']), isNull, reason: 'B is not shown');
      expect(parseSingleReply('a', ['A']), isNull);
      expect(parseSingleReply('New', ['A']), isNull);
      expect(parseSingleReply('NEW', ['A']), isNull);
      expect(parseSingleReply('A.', ['A']), isNull);
      expect(parseSingleReply('A new', ['A']), isNull);
      expect(parseSingleReply('new note', ['A']), isNull);
      expect(parseSingleReply('A\nB', ['A', 'B']), isNull);
      expect(parseSingleReply('1: A', ['A']), isNull);
      expect(parseSingleReply('', ['A']), isNull);
      expect(parseSingleReply('AB', ['A', 'B']), isNull);
    });
  });

  group('single: letters and lines of one run', () {
    DateTime at(int minutes) => _base.add(Duration(minutes: minutes));
    String describe(List<ShownNote> shown) => [for (final s in shown) '${s.note.key}=${s.line}'].join(' | ');

    test('notes are shown oldest first with the next free letter, which they keep', () {
      final book = LabNoteBook();
      final letters = SingleRunLetters();
      book.start('', _t(1, 0, 'Gig on the 14th.'));
      expect(describe(letters.shownFor(at(5), book)), 'S1=A. Gig on the 14th.');
      book.start('', _t(2, 10, 'Tomatoes need staking.'));
      book.start('', _t(3, 20, 'Worry about the job.'));
      expect(describe(letters.shownFor(at(25), book)),
          'S1=A. Gig on the 14th. | S2=B. Tomatoes need staking. | S3=C. Worry about the job.');
      // Minute 52: note S1 (last thought at minute 0) is no longer open; S2 and S3 keep B and C.
      book.start('', _t(4, 50, 'Mum on the phone.'));
      expect(describe(letters.shownFor(at(52), book)),
          'S2=B. Tomatoes need staking. | S3=C. Worry about the job. | S4=D. Mum on the phone.');
    });

    test('a letter is not given to another note while its note is no longer open', () {
      final book = LabNoteBook();
      final letters = SingleRunLetters();
      book.start('', _t(1, 0, 'One.'));
      expect(describe(letters.shownFor(at(5), book)), 'S1=A. One.');
      // At minute 60 note S1 is no longer open: nothing is shown.
      expect(letters.shownFor(at(60), book), isEmpty);
      book.start('', _t(2, 60, 'Two.'));
      expect(describe(letters.shownFor(at(61), book)), 'S2=B. Two.');
    });

    test('the line of a note does not change when a thought is added', () {
      final book = LabNoteBook();
      final letters = SingleRunLetters();
      final s1 = book.start('', _t(1, 0, 'one two three'));
      expect(describe(letters.shownFor(at(5), book)), 'S1=A. one two three');
      s1.add(_t(2, 6, 'four five six'));
      expect(describe(letters.shownFor(at(10), book)), 'S1=A. one two three');
      expect(s1.thoughts, hasLength(2));
    });

    test('the seed is the first words of the thoughts the note held when it was first shown, cut with …', () {
      final book = LabNoteBook();
      final letters = SingleRunLetters(seedWords: 4);
      final held = book.start('', _t(1, 0, 'a b c'))..add(_t(2, 1, 'd e f'));
      final fits = book.start('', _t(3, 2, 'g\nh   i'))..add(_t(4, 3, 'j'));
      final shown = letters.shownFor(at(5), book);
      expect(describe(shown), 'S1=A. a b c d… | S2=B. g h i j');
      held.add(_t(5, 6, 'later words'));
      fits.add(_t(6, 7, 'more'));
      expect(describe(letters.shownFor(at(8), book)), 'S1=A. a b c d… | S2=B. g h i j');
      expect(defaultSeedWords, 30);
      // A new run reads the notes as they are then.
      expect(describe(SingleRunLetters().shownFor(at(9), book)), 'S1=A. a b c d e f later words | S2=B. g h i j more');
    });

    test('a new run starts again with A', () {
      final book = LabNoteBook()
        ..start('', _t(1, 0, 'One.'))
        ..start('', _t(2, 1, 'Two.'));
      final first = SingleRunLetters()..shownFor(at(5), book);
      expect(describe(first.shownFor(at(6), book)), 'S1=A. One. | S2=B. Two.');
      expect(describe(SingleRunLetters().shownFor(at(7), book)), 'S1=A. One. | S2=B. Two.');
    });

    test('more than 20 open notes: the 20 with the latest thought, listed oldest first', () {
      final book = LabNoteBook();
      for (var i = 0; i < 22; i++) {
        book.start('', _t(i + 1, i)); // S1 at minute 0 ... S22 at minute 21
      }
      book.notes.first.add(_t(23, 22)); // S1 now has the latest thought
      final letters = SingleRunLetters();
      final shown = letters.shownFor(at(30), book);
      expect(shown, hasLength(20));
      expect([for (final s in shown) s.note.key], ['S1', for (var k = 4; k <= 22; k++) 'S$k']);
      expect([for (final s in shown) s.letter], [for (var i = 0; i < 20; i++) letterOf(i)]);
      expect(shown.first.line, 'A. thought 1 thought 23');
      expect(shown[1].line, 'B. thought 4');
      // The same notes are shown with the same letters in the next turn.
      expect(describe(letters.shownFor(at(31), book)), describe(shown));
    });

    test('a note that was left out of the 20 keeps no letter until it is shown', () {
      final book = LabNoteBook();
      for (var i = 0; i < 21; i++) {
        book.start('', _t(i + 1, i)); // S1 ... S21
      }
      final letters = SingleRunLetters();
      expect([for (final s in letters.shownFor(at(25), book)) s.note.key].first, 'S2', reason: 'S1 has the oldest last thought');
      book.notes.first.add(_t(30, 26)); // S1 is the most recent now
      final shown = letters.shownFor(at(27), book);
      expect(shown.first.note.key, 'S1');
      expect(shown.first.letter, 'U', reason: 'the next free letter: S2 ... S21 are A to T');
      expect(shown.last.note.key, 'S21');
      expect(shown.any((s) => s.note.key == 'S2'), isFalse, reason: 'S2 has the oldest last thought now');
    });

    group('after the 26th letter', () {
      /// 26 notes started one minute apart, each shown once when it was started: S1 is A ... S26 is Z.
      (LabNoteBook, SingleRunLetters) twentySix() {
        final book = LabNoteBook();
        final letters = SingleRunLetters();
        for (var k = 0; k < 26; k++) {
          book.start('', _t(k + 1, k));
          letters.shownFor(at(k + 1), book);
        }
        return (book, letters);
      }

      test('the 27th note takes the letter of the earliest shown note that is no longer open', () {
        final (book, letters) = twentySix();
        book.start('', _t(27, 55)); // S27; S1 to S11 (last thought before minute 11) are closed at minute 56
        var shown = letters.shownFor(at(56), book);
        expect(shown.last.note.key, 'S27');
        expect(shown.last.letter, 'A');
        expect(shown.last.line, 'A. thought 27');
        expect(shown.first.note.key, 'S12');
        expect(shown.first.letter, 'L');
        expect({for (final s in shown) s.letter}, hasLength(shown.length), reason: 'no letter twice');
        // The next new note takes B, the letter of S2.
        book.start('', _t(28, 56));
        shown = letters.shownFor(at(57), book);
        expect(shown.last.note.key, 'S28');
        expect(shown.last.letter, 'B');
        expect({for (final s in shown) s.letter}, hasLength(shown.length));
      });

      test('when no letter is free the note is not shown', () {
        final (book, letters) = twentySix();
        book.start('', _t(27, 26));
        final shown = letters.shownFor(at(27), book); // S1 to S26 are all still open
        expect([for (final s in shown) s.note.key], [for (var k = 8; k <= 26; k++) 'S$k']);
        expect(shown.any((s) => s.note.key == 'S27'), isFalse);
        expect([for (final s in shown) s.letter], [for (var i = 7; i < 26; i++) letterOf(i)]);
      });
    });
  });

  group('FilingLab single', () {
    FilingLab lab(
      _FakeModel model, {
      List<String>? rejections,
      int seedWords = defaultSeedWords,
      int folderWords = defaultFolderWords,
    }) =>
        FilingLab(
          variant: FilingVariant.single,
          profile: _profile,
          folders: _folders,
          generate: model.call,
          onRejected: (ids, reason) => rejections?.add('$ids $reason'),
          seedWords: seedWords,
          folderWords: folderWords,
        );

    test('one turn per thought with the fixed notes block, then one folder turn for the new notes', () async {
      final model = _FakeModel([
        'new', // thought 2
        'A', // thought 3 goes to S1
        'B', // thought 4 goes to S2
        '1: Work\n2: Home', // the folder turn
      ]);
      final l = lab(model);
      expect(await l.file([_t(1, 0), _t(2, 5), _t(3, 6), _t(4, 7)]), isEmpty);
      // Thought 1 has no note to join: no model call.
      expect(model.prompts, hasLength(4));
      expect(model.prompts[0], buildSinglePrompt(['A. thought 1'], 'thought 2', previousLetter: 'A', format: _profile.chatFormat));
      expect(model.prompts[1],
          buildSinglePrompt(['A. thought 1', 'B. thought 2'], 'thought 3', previousLetter: 'B', format: _profile.chatFormat));
      expect(model.prompts[2],
          buildSinglePrompt(['A. thought 1', 'B. thought 2'], 'thought 4', previousLetter: 'A', format: _profile.chatFormat),
          reason: 'the line of A stays "thought 1" although thought 3 joined it');
      expect(model.budgets, [4, 4, 4, 24]);
      expect(model.grammars[0], buildSingleGrammar(['A']));
      expect(model.grammars[1], buildSingleGrammar(['A', 'B']));
      expect(model.grammars[2], buildSingleGrammar(['A', 'B']));
      expect(model.prompts[3], buildOrganisePrompt(['thought 1 thought 3', 'thought 2 thought 4'], folders: _folders, format: _profile.chatFormat));
      expect(model.prompts[3], isNot(contains('Notes already in progress')));
      expect(model.grammars[3], buildOrganiseGrammar(2, _folders));
      expect([for (final n in l.book.notes) '${n.key}:${n.folder}:${_idsOf(n)}'], ['S1:Work:[1, 3]', 'S2:Home:[2, 4]']);
    });

    test('the prompt of a turn is a prefix of the next while no note is created', () async {
      final model = _FakeModel(['A', 'A', '1: Work']);
      final l = lab(model);
      await l.file([_t(1, 0), _t(2, 5), _t(3, 6)]);
      final turn1 = model.prompts[0];
      final turn2 = model.prompts[1];
      expect(turn1, contains('Notes so far:\nA. thought 1\nThe thought before this one went to: A\nNew thought: thought 2\nAnswer:'));
      expect(turn2, contains('Notes so far:\nA. thought 1\nThe thought before this one went to: A\nNew thought: thought 3\nAnswer:'));
      final shared = turn1.substring(0, turn1.indexOf('New thought:'));
      expect(turn2, startsWith(shared));
    });

    test('thoughts are taken in time order', () async {
      final model = _FakeModel(['A', '1: Work']);
      final l = lab(model);
      expect(await l.file([_t(2, 5), _t(1, 0)]), isEmpty);
      expect([for (final n in l.book.notes) _idsOf(n)], [
        [1, 2],
      ]);
    });

    test('a reply that is not a shown letter or new is recorded and the thought starts a note', () async {
      final rejections = <String>[];
      final model = _FakeModel(['garbage', 'C', '1: Work\n2: Home\n3: Journal']);
      final l = lab(model, rejections: rejections);
      expect(await l.file([_t(1, 0), _t(2, 1), _t(3, 2)]), isEmpty);
      expect([for (final n in l.book.notes) '${n.key}:${n.folder}:${_idsOf(n)}'], ['S1:Work:[1]', 'S2:Home:[2]', 'S3:Journal:[3]']);
      expect(rejections, hasLength(2));
      expect(rejections[0], startsWith('[2] not in the expected form: "garbage"'));
      expect(rejections[1], startsWith('[3] not in the expected form: "C"'));
    });

    test('a reply that hit the output limit is invalid even when it parses', () async {
      final rejections = <String>[];
      final replies = [(text: 'A', hitOutputCap: true), (text: '1: Work\n2: Home', hitOutputCap: false)];
      var calls = 0;
      final l = FilingLab(
        variant: FilingVariant.single,
        profile: _profile,
        folders: _folders,
        generate: (prompt, max, {grammar}) async => replies[calls++],
        onRejected: (ids, reason) => rejections.add('$ids $reason'),
      );
      expect(await l.file([_t(1, 0), _t(2, 1)]), isEmpty);
      expect(l.book.notes, hasLength(2));
      expect(rejections.single, startsWith('[2] reached the output limit'));
    });

    test('a timed out turn is an invalid reply', () async {
      final rejections = <String>[];
      var calls = 0;
      final l = FilingLab(
        variant: FilingVariant.single,
        profile: _profile,
        folders: _folders,
        generate: (prompt, max, {grammar}) async {
          calls++;
          if (calls == 1) throw TimeoutException('slow');
          return (text: '1: Work\n2: Home', hitOutputCap: false);
        },
        onRejected: (ids, reason) => rejections.add('$ids $reason'),
      );
      expect(await l.file([_t(1, 0), _t(2, 1)]), isEmpty);
      expect(rejections.single, '[2] timed out');
      expect(l.book.notes, hasLength(2));
    });

    test('a thought of a later run joins a note of an earlier run, which keeps its folder; each run lettered anew', () async {
      final model = _FakeModel([
        '1: Work', // run 1: folder turn
        'A', // run 2: thought 2
        'A', // run 2: thought 3
        'A', // run 3: thought 4
      ]);
      final l = lab(model);
      expect(await l.file([_t(1, 0)]), isEmpty);
      expect(await l.file([_t(2, 10), _t(3, 11)]), isEmpty);
      expect(await l.file([_t(4, 12)]), isEmpty);
      expect(model.prompts, hasLength(4), reason: 'no folder turn in runs 2 and 3: no note was created');
      expect(model.prompts[1], buildSinglePrompt(['A. thought 1'], 'thought 2', format: _profile.chatFormat),
          reason: 'the first thought of a run has no "thought before" line');
      expect(model.prompts[2], buildSinglePrompt(['A. thought 1'], 'thought 3', previousLetter: 'A', format: _profile.chatFormat));
      expect(model.prompts[3], buildSinglePrompt(['A. thought 1 thought 2 thought 3'], 'thought 4', format: _profile.chatFormat),
          reason: 'the seed is built when the note is first shown in the run');
      expect([for (final n in l.book.notes) '${n.key}:${n.folder}:${_idsOf(n)}'], ['S1:Work:[1, 2, 3, 4]']);
    });

    test('a thought that is the first of its run and has nothing to join starts a note without a turn', () async {
      final model = _FakeModel(['1: Work']);
      final l = lab(model);
      await l.file([_t(1, 0)]);
      expect(model.prompts, hasLength(1));
      expect(model.prompts.single, contains('You sort the spoken thoughts of one person into folders.'));
    });

    test('folder turns come in batches of five over the new notes in creation order', () async {
      // Six thoughts 50 minutes apart: no note is open for the next one, so there is no turn per thought.
      final model = _FakeModel([
        '1: Work\n2: Work\n3: Home\n4: Home\n5: Journal',
        '1: Work',
      ]);
      final l = lab(model);
      expect(await l.file([for (var i = 0; i < 6; i++) _t(i + 1, i * 50)]), isEmpty);
      expect(model.prompts, hasLength(2));
      expect(model.prompts[0], contains('Thoughts:\n1. thought 1\n2. thought 2\n3. thought 3\n4. thought 4\n5. thought 5\nAnswer:'));
      expect(model.prompts[1], contains('Thoughts:\n1. thought 6\nAnswer:'));
      expect([for (final n in l.book.notes) n.folder], ['Work', 'Work', 'Home', 'Home', 'Journal', 'Work']);
    });

    test('an invalid folder reply splits the batch in halves; a single note that still fails is removed and unfiled', () async {
      final rejections = <String>[];
      final model = _FakeModel([
        'nonsense', // folder turn of three notes
        '1: Work\n2: Home', // first half: notes of thoughts 1 and 2
        'bad', // second half: the note of thought 3 alone
      ]);
      final l = lab(model, rejections: rejections);
      expect(await l.file([_t(1, 0), _t(2, 50), _t(3, 100)]), [3]);
      expect([for (final n in l.book.notes) '${n.key}:${n.folder}:${_idsOf(n)}'], ['S1:Work:[1]', 'S2:Home:[2]']);
      expect(rejections, hasLength(2));
      expect(rejections.first, startsWith('[1, 2, 3] not in the expected form: "nonsense"'));
      expect(rejections.last, startsWith('[3] not in the expected form: "bad"'));
      expect(l.book.start('Work', _t(9, 200)).key, 'S4', reason: 'the key of the removed note is not used again');
    });

    test('the thoughts of a removed note are all unfiled', () async {
      final model = _FakeModel(['A', 'bad']);
      final l = lab(model);
      expect(await l.file([_t(1, 0), _t(2, 1)]), [1, 2]);
      expect(l.book.notes, isEmpty);
    });

    test('the seed length and the folder item length are settings', () async {
      final model = _FakeModel(['A', '1: Work']);
      final l = lab(model, seedWords: 2, folderWords: 3);
      await l.file([
        _t(1, 0, 'one two three four'),
        _t(2, 1, 'five'),
      ]);
      expect(model.prompts[0], contains('Notes so far:\nA. one two…\nThe thought before this one went to: A\nNew thought: five\nAnswer:'));
      expect(model.prompts[1], contains('Thoughts:\n1. one two three…\nAnswer:'));
    });

    test('the model double refuses a turn it was not given a reply for', () async {
      final l = lab(_FakeModel([]));
      await expectLater(l.file([_t(1, 0), _t(2, 1)]), throwsStateError);
    });
  });

  group('label: prompt', () {
    LabelEntry entry(int id, String text, String letter) => LabelEntry(_t(id, id, text), letter);

    test('the system text is exactly the specified text', () {
      const expected = r'''You sort the spoken thoughts of one person onto notes. A note is about one matter: one project, event, person, problem, plan or list. Every thought gets the letter of its note.
- A thought about the same matter as an earlier thought gets that thought's letter: it continues it, adds a detail to it or corrects something in it.
- A thought about a different matter gets the next unused letter, also when it is of the same kind as an earlier one: two different worries are two notes, two different clients are two notes, two different errands are two notes.
- A short thought that means nothing on its own ("also the blue one") gets the letter of the thought just before it.
The thoughts were transcribed by speech recognition, so some words may be wrong.

Example:
Thought 1: The gig is on the 14th, the set list is nearly done and the van is booked.
Note: A
Thought 2: The tomatoes need staking before the weekend.
Note: B
Thought 3: Also ask Rhys if he can drive the van.
Note: A
Thought 4: I keep wondering whether I am any good at my job.
Note: C
Thought 5: And water the beans while I am out there.
Note: B
Thought 6: Mum sounded tired on the phone, I should visit more often.
Note: D
Thought 7: Honestly the job thing has been on my mind all month.
Note: C''';
      expect(labelSystem, expected);
      expect(labelAnswerBudget, 4);
    });

    test('a list of three earlier thoughts and the current one', () {
      expect(
        buildLabelUser([
          entry(1, 'The gig is on the 14th.', 'A'),
          entry(2, 'Tomatoes need staking.', 'B'),
          entry(3, 'Also ask Rhys.', 'A'),
        ], 'And the van.'),
        'Thought 1: The gig is on the 14th.\nNote: A\n'
        'Thought 2: Tomatoes need staking.\nNote: B\n'
        'Thought 3: Also ask Rhys.\nNote: A\n'
        'Thought 4: And the van.\nNote:',
      );
      expect(buildLabelUser(const [], 'First.'), 'Thought 1: First.\nNote:');
    });

    test('earlier thoughts are cut at listWords and the current one at currentWords, with …', () {
      expect(defaultListWords, 30);
      expect(defaultCurrentWords, 150);
      expect(defaultMaxListed, 40);
      final long = List.generate(160, (i) => 'w${i + 1}').join(' ');
      final user = buildLabelUser([entry(1, 'a b c d e', 'A'), entry(2, 'a b c', 'B')], 'x y z w v u', listWords: 3, currentWords: 4);
      expect(user, 'Thought 1: a b c…\nNote: A\nThought 2: a b c\nNote: B\nThought 3: x y z w…\nNote:');
      final defaults = buildLabelUser([entry(1, long, 'A')], long);
      final lines = defaults.split('\n');
      expect(lines[0], 'Thought 1: ${List.generate(30, (i) => 'w${i + 1}').join(' ')}…');
      expect(lines[2], 'Thought 2: ${List.generate(150, (i) => 'w${i + 1}').join(' ')}…');
      final exact = List.generate(150, (i) => 'w${i + 1}').join(' ');
      expect(buildLabelUser(const [], exact), 'Thought 1: $exact\nNote:', reason: '150 words are not cut');
    });

    test('line breaks inside a text become spaces', () {
      expect(buildLabelUser([entry(1, 'Ask Dev\nto move\r\nit', 'A')], 'And\nthen\rmore.'),
          'Thought 1: Ask Dev to move it\nNote: A\nThought 2: And then more.\nNote:');
    });

    test('the Earlier notes block comes first, one line per note, then an empty line', () {
      expect(
        buildLabelUser(
          [entry(1, 'Recent one.', 'A')],
          'Now.',
          earlierNotes: const [
            LabelOpenNote('B', 'The tomatoes need staking before the weekend.'),
            LabelOpenNote('D', 'One two three four five'),
          ],
          listWords: 3,
        ),
        'Earlier notes:\nB: The tomatoes need…\nD: One two three…\n\n'
        'Thought 1: Recent one.\nNote: A\nThought 2: Now.\nNote:',
      );
    });

    test('the whole prompt is the wrapped system and user text', () {
      final user = buildLabelUser(const [], 'First.');
      expect(buildLabelPrompt(user), wrapChat(ChatFormat.chatmlNoThink, labelSystem, user));
      expect(buildLabelPrompt(user, format: ChatFormat.chatml), isNot(contains('<think>')));
    });

    test('without a cap the user text of the next turn starts with the user text of this turn minus its last line', () {
      final first = [entry(1, 'The gig is on the 14th.', 'A'), entry(2, 'Tomatoes.', 'B')];
      final turn1 = buildLabelUser(first, 'Ask Rhys.');
      final turn2 = buildLabelUser([...first, entry(3, 'Ask Rhys.', 'A')], 'And the van.');
      expect(turn1, endsWith('\nNote:'));
      expect(turn2, startsWith(turn1.substring(0, turn1.length - 'Note:'.length)));
    });
  });

  group('label: cap on the list', () {
    LabelEntry entry(int id, String letter) => LabelEntry(_t(id, id), letter);
    const notes = [
      LabelOpenNote('D', 'first of D'),
      LabelOpenNote('B', 'first of B'),
      LabelOpenNote('A', 'first of A'),
      LabelOpenNote('C', 'first of C'),
    ];

    test('up to 40 earlier thoughts nothing is cut and there is no block', () {
      final listing = capLabelListing([for (var i = 1; i <= 40; i++) entry(i, 'ABCD'[i % 4])], notes);
      expect(listing.capped, isFalse);
      expect(listing.thoughts, hasLength(40));
      expect(listing.earlierNotes, isEmpty);
    });

    test('more than 40: the most recent 30 are kept, renumbered, and the notes with no kept thought are listed in letter order', () {
      // Thoughts 1 to 11 are of B and C; the 30 kept ones (12 to 41) are of A and D only.
      final all = [
        for (var i = 1; i <= 11; i++) entry(i, i.isEven ? 'B' : 'C'),
        for (var i = 12; i <= 41; i++) entry(i, i.isEven ? 'A' : 'D'),
      ];
      final listing = capLabelListing(all, notes);
      expect(listing.capped, isTrue);
      expect(listing.thoughts, hasLength(30));
      expect(listing.thoughts.first.thought.id, 12);
      expect(listing.thoughts.last.thought.id, 41);
      expect([for (final n in listing.earlierNotes) '${n.letter}=${n.firstText}'], ['B=first of B', 'C=first of C']);
      final user = buildLabelUser(listing.thoughts, 'Now.', earlierNotes: listing.earlierNotes);
      expect(user, startsWith('Earlier notes:\nB: first of B\nC: first of C\n\nThought 1: thought 12\nNote: A\nThought 2: thought 13\nNote: D\n'));
      expect(user, endsWith('Thought 30: thought 41\nNote: D\nThought 31: Now.\nNote:'));
    });

    test('a note that keeps a thought among the recent ones is not listed', () {
      final all = [
        for (var i = 1; i <= 11; i++) entry(i, 'B'),
        for (var i = 12; i <= 41; i++) entry(i, i == 20 ? 'C' : (i.isEven ? 'A' : 'D')),
      ];
      final listing = capLabelListing(all, notes);
      expect([for (final n in listing.earlierNotes) n.letter], ['B']);
    });

    test('a list that would keep fewer than one thought is refused', () {
      expect(() => capLabelListing([for (var i = 1; i <= 12; i++) entry(i, 'A')], notes, maxListed: 10), throwsArgumentError);
      expect(capLabelListing([for (var i = 1; i <= 12; i++) entry(i, 'A')], notes, maxListed: 11).thoughts, hasLength(1));
    });
  });

  group('label: grammar and parser', () {
    test('the grammar is a used letter or the next unused one', () {
      expect(buildLabelGrammar(['A'], 'B'), 'root ::= "A" | "B"\n');
      expect(buildLabelGrammar(['A', 'B', 'C'], 'D'), 'root ::= "A" | "B" | "C" | "D"\n');
      expect(buildLabelGrammar(['B', 'D'], 'E'), 'root ::= "B" | "D" | "E"\n', reason: 'the letter of a closed note is not offered');
      expect(() => buildLabelGrammar(const [], 'A'), throwsArgumentError);
    });

    test('the parser accepts a used letter and the next unused one', () {
      expect(parseLabelReply('A', ['A', 'B'], 'C'), 'A');
      expect(parseLabelReply('B', ['A', 'B'], 'C'), 'B');
      expect(parseLabelReply('C', ['A', 'B'], 'C'), 'C');
      expect(parseLabelReply(' C\n', ['A', 'B'], 'C'), 'C');
    });

    test('the parser rejects a later letter, the letter of a closed note, lower case and extra text', () {
      expect(parseLabelReply('D', ['A', 'B'], 'C'), isNull, reason: 'a later letter');
      expect(parseLabelReply('A', ['B'], 'C'), isNull, reason: 'the note of A is closed');
      expect(parseLabelReply('a', ['A'], 'B'), isNull);
      expect(parseLabelReply('b', ['A'], 'B'), isNull);
      expect(parseLabelReply('A.', ['A'], 'B'), isNull);
      expect(parseLabelReply('Note: A', ['A'], 'B'), isNull);
      expect(parseLabelReply('A B', ['A', 'B'], 'C'), isNull);
      expect(parseLabelReply('new', ['A'], 'B'), isNull);
      expect(parseLabelReply('', ['A'], 'B'), isNull);
    });
  });

  group('label: letters and list of one run', () {
    test('notes of earlier runs get letters in creation order when their thoughts are first listed', () {
      final book = LabNoteBook()
        ..start('Work', _t(1, 0, 'One.'))
        ..start('Home', _t(2, 1, 'Two.'));
      final run = LabelRun();
      final turn = run.turnFor(_t(3, 5, 'Three.'), book);
      expect(turn.used, ['A', 'B']);
      expect(turn.nextUnused, 'C');
      expect(turn.user, 'Thought 1: One.\nNote: A\nThought 2: Two.\nNote: B\nThought 3: Three.\nNote:');
      expect(turn.noteOf('A'), same(book.notes[0]));
      expect(turn.noteOf('B'), same(book.notes[1]));
      // A new note takes the next unused letter, and keeps it.
      final fresh = book.start('', _t(3, 5, 'Three.'));
      expect(run.letterForNewNote(fresh), 'C');
      expect(run.turnFor(_t(4, 6, 'Four.'), book).nextUnused, 'D');
    });

    test('a letter is kept when a note in between is no longer open, and is not given to another note', () {
      final book = LabNoteBook()
        ..start('', _t(1, 0, 'One.'))
        ..start('', _t(2, 20, 'Two.'));
      final run = LabelRun();
      expect(run.turnFor(_t(3, 25), book).used, ['A', 'B']);
      // Minute 52: the first note's last thought is 52 minutes old.
      final turn = run.turnFor(_t(4, 52, 'Four.'), book);
      expect(turn.used, ['B']);
      expect(turn.nextUnused, 'C');
      expect(turn.user, 'Thought 1: Two.\nNote: B\nThought 2: Four.\nNote:');
    });

    test('with no open note nothing is listed and the new note is lettered A', () {
      final run = LabelRun();
      final book = LabNoteBook();
      final turn = run.turnFor(_t(1, 0), book);
      expect(turn.used, isEmpty);
      expect(turn.nextUnused, 'A');
      expect(run.letterForNewNote(book.start('', _t(1, 0))), 'A');
    });

    test('the list holds the thoughts of all open notes in time order, not note by note', () {
      final book = LabNoteBook();
      final first = book.start('', _t(1, 0, 'a1'));
      final second = book.start('', _t(2, 1, 'b1'));
      first.add(_t(3, 2, 'a2'));
      second.add(_t(4, 3, 'b2'));
      final turn = LabelRun().turnFor(_t(5, 4, 'Now.'), book);
      expect(turn.user,
          'Thought 1: a1\nNote: A\nThought 2: b1\nNote: B\nThought 3: a2\nNote: A\nThought 4: b2\nNote: B\nThought 5: Now.\nNote:');
    });

    test('after the 26th letter there is no next unused letter', () {
      final book = LabNoteBook();
      for (var i = 0; i < 26; i++) {
        book.start('', _t(i + 1, i));
      }
      final run = LabelRun();
      final turn = run.turnFor(_t(30, 27), book);
      expect(turn.used, hasLength(26));
      expect(turn.used.last, 'Z');
      expect(turn.nextUnused, isNull);
      final extra = book.start('', _t(31, 27));
      expect(run.letterForNewNote(extra), isNull);
      expect(run.turnFor(_t(32, 28), book).used, hasLength(26), reason: 'a note without a letter is not listed');
    });

    test('the settings are checked', () {
      expect(() => LabelRun(listWords: 0), throwsArgumentError);
      expect(() => LabelRun(currentWords: 0), throwsArgumentError);
      expect(() => LabelRun(maxListed: 10), throwsArgumentError);
      expect(LabelRun(maxListed: 11), isA<LabelRun>());
    });
  });

  group('FilingLab label', () {
    FilingLab lab(
      _FakeModel model, {
      List<String>? rejections,
      int listWords = defaultListWords,
      int currentWords = defaultCurrentWords,
      int maxListed = defaultMaxListed,
      int folderWords = defaultFolderWords,
    }) =>
        FilingLab(
          variant: FilingVariant.label,
          profile: _profile,
          folders: _folders,
          generate: model.call,
          onRejected: (ids, reason) => rejections?.add('$ids $reason'),
          listWords: listWords,
          currentWords: currentWords,
          maxListed: maxListed,
          folderWords: folderWords,
        );

    String userOf(String prompt) {
      const start = '<|im_start|>user\n';
      final from = prompt.indexOf(start) + start.length;
      return prompt.substring(from, prompt.indexOf('<|im_end|>', from));
    }

    test('one turn per thought with the running list, then one folder turn for the new notes', () async {
      final model = _FakeModel([
        'B', // thought 2 starts a note
        'A', // thought 3 joins the first note
        'B', // thought 4 joins the second
        '1: Work\n2: Home', // the folder turn
      ]);
      final l = lab(model);
      expect(await l.file([_t(1, 0), _t(2, 5), _t(3, 6), _t(4, 7)]), isEmpty);
      // Thought 1 has no note to join: no model call.
      expect(model.prompts, hasLength(4));
      expect(model.prompts[0], wrapChat(_profile.chatFormat, labelSystem, 'Thought 1: thought 1\nNote: A\nThought 2: thought 2\nNote:'));
      expect(userOf(model.prompts[1]),
          'Thought 1: thought 1\nNote: A\nThought 2: thought 2\nNote: B\nThought 3: thought 3\nNote:');
      expect(userOf(model.prompts[2]),
          'Thought 1: thought 1\nNote: A\nThought 2: thought 2\nNote: B\nThought 3: thought 3\nNote: A\nThought 4: thought 4\nNote:');
      expect(model.budgets, [4, 4, 4, 24]);
      expect(model.grammars[0], buildLabelGrammar(['A'], 'B'));
      expect(model.grammars[1], buildLabelGrammar(['A', 'B'], 'C'));
      expect(model.grammars[2], buildLabelGrammar(['A', 'B'], 'C'));
      expect(model.prompts[3], buildOrganisePrompt(['thought 1 thought 3', 'thought 2 thought 4'], folders: _folders, format: _profile.chatFormat));
      expect(model.grammars[3], buildOrganiseGrammar(2, _folders));
      expect([for (final n in l.book.notes) '${n.key}:${n.folder}:${_idsOf(n)}'], ['S1:Work:[1, 3]', 'S2:Home:[2, 4]']);
    });

    test('the user text of a turn starts with the user text of the turn before minus its last line', () async {
      final model = _FakeModel(['A', 'A', 'A', '1: Work']);
      await lab(model).file([_t(1, 0), _t(2, 1), _t(3, 2), _t(4, 3)]);
      for (var k = 0; k < 2; k++) {
        final before = userOf(model.prompts[k]);
        expect(userOf(model.prompts[k + 1]), startsWith(before.substring(0, before.length - 'Note:'.length)));
      }
    });

    test('a thought that has no open note starts a note without a turn; a later run lists the open notes', () async {
      final model = _FakeModel(['1: Work\n2: Home', 'A']);
      final l = lab(model);
      expect(await l.file([_t(1, 0), _t(2, 50)]), isEmpty);
      expect(model.prompts, hasLength(1), reason: 'thought 2 has no open note: no model call');
      expect(await l.file([_t(3, 55)]), isEmpty);
      expect(model.prompts, hasLength(2), reason: 'the thought joined a note: no folder turn');
      expect(userOf(model.prompts[1]), 'Thought 1: thought 2\nNote: A\nThought 2: thought 3\nNote:', reason: 'the first note is closed');
      expect([for (final n in l.book.notes) '${n.folder}:${_idsOf(n)}'], ['Work:[1]', 'Home:[2, 3]']);
    });

    test('a reply that is not a used letter or the next unused one is recorded and the thought starts a note', () async {
      final rejections = <String>[];
      final model = _FakeModel(['garbage', 'D', 'a', '1: Work\n2: Home\n3: Journal\n4: Work']);
      final l = lab(model, rejections: rejections);
      expect(await l.file([_t(1, 0), _t(2, 1), _t(3, 2), _t(4, 3)]), isEmpty);
      expect([for (final n in l.book.notes) _idsOf(n)], [
        [1],
        [2],
        [3],
        [4],
      ]);
      expect(rejections, hasLength(3));
      expect(rejections[0], startsWith('[2] not in the expected form: "garbage"'));
      expect(rejections[1], startsWith('[3] not in the expected form: "D"'));
      expect(rejections[2], startsWith('[4] not in the expected form: "a"'));
      // The rejected thoughts got the letters B, C and D.
      expect(model.grammars[2], buildLabelGrammar(['A', 'B', 'C'], 'D'));
    });

    test('a reply that hit the output limit is invalid even when it parses', () async {
      final rejections = <String>[];
      final replies = [(text: 'A', hitOutputCap: true), (text: '1: Work\n2: Home', hitOutputCap: false)];
      var calls = 0;
      final l = FilingLab(
        variant: FilingVariant.label,
        profile: _profile,
        folders: _folders,
        generate: (prompt, max, {grammar}) async => replies[calls++],
        onRejected: (ids, reason) => rejections.add('$ids $reason'),
      );
      expect(await l.file([_t(1, 0), _t(2, 1)]), isEmpty);
      expect(l.book.notes, hasLength(2));
      expect(rejections.single, startsWith('[2] reached the output limit'));
    });

    test('a note of an earlier run is lettered when first listed; the folder of that note stays', () async {
      final model = _FakeModel([
        '1: Work', // run 1: folder turn
        'A', // run 2: thought 2 joins the old note
        'B', // run 2: thought 3 starts a note
        '1: Home', // run 2: folder turn for the new note only
      ]);
      final l = lab(model);
      await l.file([_t(1, 0)]);
      expect(await l.file([_t(2, 10), _t(3, 11)]), isEmpty);
      expect(userOf(model.prompts[1]), 'Thought 1: thought 1\nNote: A\nThought 2: thought 2\nNote:');
      expect(userOf(model.prompts[2]), 'Thought 1: thought 1\nNote: A\nThought 2: thought 2\nNote: A\nThought 3: thought 3\nNote:');
      expect(model.prompts[3], contains('Thoughts:\n1. thought 3\nAnswer:'));
      expect([for (final n in l.book.notes) '${n.key}:${n.folder}:${_idsOf(n)}'], ['S1:Work:[1, 2]', 'S2:Home:[3]']);
    });

    test('past the cap the list keeps the most recent thoughts and names the notes it dropped, until the next cap', () async {
      final model = _FakeModel([
        'B', // thought 2 starts B
        for (var i = 3; i <= 14; i++) 'A', // thoughts 3 to 14 join A
        '1: Work\n2: Home',
      ]);
      final l = lab(model, maxListed: 11); // more than 11 earlier thoughts: keep 1
      await l.file([for (var i = 1; i <= 14; i++) _t(i, i - 1)]);
      // Thought 12 (prompt 10) still sees 11 earlier thoughts: no cap.
      expect(userOf(model.prompts[10]).startsWith('Thought 1: thought 1\nNote: A\nThought 2: thought 2\nNote: B\n'), isTrue);
      // Thought 13 (prompt 11): 12 earlier thoughts, capped to thought 12 and the note B in front.
      expect(userOf(model.prompts[11]), 'Earlier notes:\nB: thought 2\n\nThought 1: thought 12\nNote: A\nThought 2: thought 13\nNote:');
      expect(model.grammars[11], buildLabelGrammar(['A', 'B'], 'C'), reason: 'B is offered although it is only in the block');
      // Thought 14 (prompt 12): the list only grows until the next cap.
      expect(userOf(model.prompts[12]),
          'Earlier notes:\nB: thought 2\n\nThought 1: thought 12\nNote: A\nThought 2: thought 13\nNote: A\nThought 3: thought 14\nNote:');
      final before = userOf(model.prompts[11]);
      expect(userOf(model.prompts[12]), startsWith(before.substring(0, before.length - 'Note:'.length)));
    });

    test('a thought with no letter free starts a note without a turn', () async {
      // 26 open notes, one minute apart; the next note has no letter to be given.
      final model = _FakeModel(['1: Work\n2: Work']);
      final l = lab(model);
      for (var i = 0; i < 26; i++) {
        l.book.start('Work', _t(i + 1, i));
      }
      expect(await l.file([_t(27, 27), _t(28, 28)]), isEmpty);
      expect(model.prompts, hasLength(1), reason: 'only the folder turn: no letter is free, so no turn is asked');
      expect(l.book.notes, hasLength(28));
    });

    test('the settings of the variant are checked', () {
      expect(() => lab(_FakeModel([]), maxListed: 10), throwsArgumentError);
    });

    test('the model double refuses a turn it was not given a reply for', () async {
      final l = lab(_FakeModel([]));
      await expectLater(l.file([_t(1, 0), _t(2, 1)]), throwsStateError);
    });
  });

  group('subject: prompt', () {
    test('the system text is exactly the specified text', () {
      const expected = r'''You keep the notes of one person in order. Each note is about one matter: one project, event, person, problem, plan or list, and has a short name. The person's thoughts were spoken and transcribed by speech recognition, so some words may be wrong.

You are shown the notes so far and one new thought. Answer with one line:
- the name of a note, exactly as written, when the thought is about the same matter as that note: it continues it, adds a detail to it or corrects something in it;
- "New:" and a name of two to five words for the matter, when the thought is about a different matter from all the notes.
Different matters get different notes, also when they are of the same kind: two different worries are two notes, two different clients are two notes, two different errands are two notes. A short thought that means nothing on its own ("also the blue one") continues the note that the thought before it went to.

Example:
Notes so far:
- Gig on the 14th: The gig is on the 14th, the set list is nearly done and the van is booked.
- Tomato plants: The tomatoes need staking before the weekend.
The thought before this one went to: Tomato plants
New thought: Also ask Rhys if he can drive the van.
Answer: Gig on the 14th

Example:
Notes so far:
- Gig on the 14th: The gig is on the 14th, the set list is nearly done and the van is booked.
- Tomato plants: The tomatoes need staking before the weekend.
The thought before this one went to: Gig on the 14th
New thought: I keep wondering whether I am any good at my job.
Answer: New: Doubts about my job

Example:
Notes so far:
- Gig on the 14th: The gig is on the 14th, the set list is nearly done and the van is booked.
- Tomato plants: The tomatoes need staking before the weekend.
- Doubts about my job: I keep wondering whether I am any good at my job.
The thought before this one went to: Tomato plants
New thought: And the beans.
Answer: Tomato plants

Example:
Notes so far:
- Gig on the 14th: The gig is on the 14th, the set list is nearly done and the van is booked.
- Tomato plants: The tomatoes need staking before the weekend.
- Doubts about my job: I keep wondering whether I am any good at my job.
The thought before this one went to: Doubts about my job
New thought: Mum sounded tired on the phone, I should visit more often.
Answer: New: Visiting Mum

Example:
Notes so far: none
New thought: Renew the car insurance, it runs out on the 30th.
Answer: New: Car insurance renewal''';
      expect(subjectSystem, expected);
      expect(subjectAnswerBudget, 20);
      expect(defaultSubjectSeedWords, 20);
    });

    test('the user text with notes, without and with the line about the thought before', () {
      const lines = ['- Dentist visit: Dentist on Tuesday.', '- Oat milk: Buy oat milk…'];
      expect(buildSubjectUser(lines, 'Also the card.'),
          'Notes so far:\n- Dentist visit: Dentist on Tuesday.\n- Oat milk: Buy oat milk…\nNew thought: Also the card.\nAnswer:');
      expect(buildSubjectUser(lines, 'Also the card.', previousName: 'Oat milk'),
          'Notes so far:\n- Dentist visit: Dentist on Tuesday.\n- Oat milk: Buy oat milk…\n'
          'The thought before this one went to: Oat milk\nNew thought: Also the card.\nAnswer:');
    });

    test('the user text with no note is one line', () {
      expect(buildSubjectUser(const [], 'Renew the insurance.'), 'Notes so far: none\nNew thought: Renew the insurance.\nAnswer:');
    });

    test('the current thought is cut at currentWords with …, with white space collapsed', () {
      expect(defaultCurrentWords, 150);
      final long = List.generate(151, (i) => 'w${i + 1}').join(' ');
      expect(buildSubjectUser(const [], long), 'Notes so far: none\nNew thought: ${List.generate(150, (i) => 'w${i + 1}').join(' ')}…\nAnswer:');
      expect(buildSubjectUser(const [], 'a  b\nc\r\nd e', currentWords: 4), 'Notes so far: none\nNew thought: a b c d…\nAnswer:');
    });

    test('a note line is its name and the first words of its first thought', () {
      expect(buildSubjectLine('Tomato plants', 'The tomatoes need staking   before\nthe weekend.', 20),
          '- Tomato plants: The tomatoes need staking before the weekend.');
      expect(buildSubjectLine('Tomato plants', 'The tomatoes need staking before the weekend.', 4),
          '- Tomato plants: The tomatoes need staking…');
    });

    test('the whole prompt is the wrapped system and user text', () {
      final user = buildSubjectUser(const [], 'One.');
      expect(buildSubjectPrompt(user), wrapChat(ChatFormat.chatmlNoThink, subjectSystem, user));
      expect(buildSubjectPrompt(user, format: ChatFormat.chatml), isNot(contains('<think>')));
    });
  });

  group('subject: grammar', () {
    const fresh = r'fresh ::= [A-Za-z0-9] [^\n]{1,47}';

    test('with no shown note the reply must be New: and a name', () {
      expect(buildSubjectGrammar(const []), 'root ::= "New: " fresh\n$fresh\n');
    });

    test('with shown notes: their names or New: and a name', () {
      expect(buildSubjectGrammar(['Gig on the 14th', 'Tomato plants']),
          'root ::= existing | "New: " fresh\nexisting ::= "Gig on the 14th" | "Tomato plants"\n$fresh\n');
    });

    test('a name with a quote or a slash is escaped for GBNF', () {
      expect(buildSubjectGrammar(['Say "hi"', 'Work / Atlas app', r'Back\slash']),
          r'root ::= existing | "New: " fresh' '\n'
          r'existing ::= "Say \"hi\"" | "Work / Atlas app" | "Back\\slash"' '\n'
          '$fresh\n');
    });
  });

  group('subject: parser', () {
    const shown = ['Gig on the 14th', 'Tomato plants'];
    const session = ['Gig on the 14th', 'Tomato plants', 'Old plumber'];
    SubjectAnswer? parse(String reply, {List<String> names = shown, List<String> all = session}) =>
        parseSubjectReply(reply, names, all);

    test('the exact name of a shown note joins it', () {
      final answer = parse('Tomato plants');
      expect(answer?.existing, 'Tomato plants');
      expect(answer?.fresh, isNull);
      expect(parse('  Gig on the 14th\n')?.existing, 'Gig on the 14th');
    });

    test('only the first line of the reply is read', () {
      expect(parse('Tomato plants\nand some more text')?.existing, 'Tomato plants');
    });

    test('New: and a fresh name starts a note with that name', () {
      final answer = parse('New: Doubts about my job');
      expect(answer?.fresh, 'Doubts about my job');
      expect(answer?.existing, isNull);
    });

    test('New: repeating the name of a shown note, in another case, joins that note', () {
      expect(parse('New: tomato PLANTS')?.existing, 'Tomato plants');
      expect(parse('New: Gig on the 14th')?.existing, 'Gig on the 14th');
    });

    test('New: with the name of a note that is not shown gets a number', () {
      expect(parse('New: Old plumber')?.fresh, 'Old plumber (2)');
      expect(parse('New: old PLUMBER')?.fresh, 'old PLUMBER (2)');
      expect(parse('New: Old plumber', all: [...session, 'Old plumber (2)'])?.fresh, 'Old plumber (3)');
    });

    test('a trailing full stop is removed, white space collapsed', () {
      expect(parse('New: Visiting Mum.')?.fresh, 'Visiting Mum');
      expect(parse('New:   Car   insurance\trenewal . ')?.fresh, 'Car insurance renewal');
    });

    test('a name of more than six words is cut to its first six', () {
      expect(parse('New: one two three four five six seven')?.fresh, 'one two three four five six');
      expect(parse('New: one two three four five six')?.fresh, 'one two three four five six');
    });

    test('an empty name is invalid', () {
      expect(parse('New:'), isNull);
      expect(parse('New:   '), isNull);
      expect(parse('New: .'), isNull);
    });

    test('anything else is invalid', () {
      expect(parse('Something else'), isNull);
      expect(parse('tomato plants'), isNull, reason: 'an existing name must be exact');
      expect(parse('new: Visiting Mum'), isNull, reason: 'New: with a capital N');
      expect(parse('Tomato plant'), isNull);
      expect(parse(''), isNull);
      expect(parse('A'), isNull);
    });

    test('with no shown note only New: is valid', () {
      expect(parse('Tomato plants', names: const [], all: const []), isNull);
      expect(parse('New: Tomato plants', names: const [], all: const [])?.fresh, 'Tomato plants');
    });
  });

  group('subject: lines of one run', () {
    LabNote started(LabNoteBook book, String name, SynthesisThought first) => book.start('', first)..name = name;

    test('notes are shown oldest first with their name and the seed of the first thought', () {
      final book = LabNoteBook();
      started(book, 'Gig', _t(1, 0, 'The gig is on the 14th and the van is booked.'));
      started(book, 'Tomatoes', _t(2, 10, 'The tomatoes need staking.'));
      final turn = SubjectRun(seedWords: 5).turnFor(_t(3, 20, 'Also the beans.'), null, book);
      expect(turn.names, ['Gig', 'Tomatoes']);
      expect(turn.user,
          'Notes so far:\n- Gig: The gig is on the…\n- Tomatoes: The tomatoes need staking.\nNew thought: Also the beans.\nAnswer:');
      expect(turn.noteNamed('Tomatoes'), same(book.notes[1]));
    });

    test('the line of a note does not change when a thought is added', () {
      final book = LabNoteBook();
      final note = started(book, 'Gig', _t(1, 0, 'one two three'));
      final run = SubjectRun();
      expect(run.turnFor(_t(2, 5, 'x'), null, book).user, contains('- Gig: one two three\n'));
      note.add(_t(3, 6, 'four five'));
      expect(run.turnFor(_t(5, 10, 'x'), null, book).user, contains('- Gig: one two three\n'));
      // Even when an earlier thought is added, the line of this run stays; a new run reads the note as it is then.
      note.add(_t(6, -1, 'earlier'));
      expect(run.turnFor(_t(7, 11, 'x'), null, book).user, contains('- Gig: one two three\n'));
      expect(SubjectRun().turnFor(_t(8, 11, 'x'), null, book).user, contains('- Gig: earlier\n'));
    });

    test('a note that is no longer open is not shown; at most 20 notes, the most recent, in creation order', () {
      final book = LabNoteBook();
      for (var i = 0; i < 22; i++) {
        started(book, 'N${i + 1}', _t(i + 1, i));
      }
      final shown = SubjectRun().turnFor(_t(40, 30), null, book).names;
      expect(shown, hasLength(20));
      expect(shown.first, 'N3');
      expect(shown.last, 'N22');
      // At minute 60 the notes up to the one with the last thought at minute 14 are closed.
      expect(SubjectRun().turnFor(_t(41, 60), null, book).names.first, 'N16');
    });

    test('the line about the thought before is given only when that note is shown, and only with the hint on', () {
      final book = LabNoteBook();
      final first = started(book, 'Gig', _t(1, 0, 'Gig.'));
      expect(SubjectRun().turnFor(_t(2, 5, 'Two.'), first, book).user, contains('The thought before this one went to: Gig\nNew thought: Two.'));
      expect(SubjectRun().turnFor(_t(2, 5, 'Two.'), null, book).user, isNot(contains('The thought before')));
      expect(SubjectRun(hint: false).turnFor(_t(2, 5, 'Two.'), first, book).user, isNot(contains('The thought before')));
      // The note is closed at minute 60: not shown, so no line.
      expect(SubjectRun().turnFor(_t(3, 60, 'Three.'), first, book).user, 'Notes so far: none\nNew thought: Three.\nAnswer:');
    });

    test('the item text of a folder turn has the name in front', () {
      final note = LabNote('S1', '', _t(1, 0, 'Renew it.'))
        ..name = 'Car insurance'
        ..add(_t(2, 1, 'It runs out on the 30th.'));
      expect(subjectFolderItemText(note), 'Car insurance: Renew it. It runs out on the 30th.');
      expect(subjectFolderItemText(note, wordLimit: 4), 'Car insurance: Renew it. It runs…', reason: 'the cut counts the thoughts only');
    });

    test('a unique name gets the next free number', () {
      expect(uniqueSubjectName('Plumber', ['Gig']), 'Plumber');
      expect(uniqueSubjectName('Plumber', ['plumber']), 'Plumber (2)');
      expect(uniqueSubjectName('Plumber', ['Plumber', 'Plumber (2)']), 'Plumber (3)');
    });
  });

  group('FilingLab subject', () {
    FilingLab lab(
      _FakeModel model, {
      List<String>? rejections,
      bool hint = true,
      int? seedWords,
      int folderWords = defaultFolderWords,
    }) =>
        FilingLab(
          variant: FilingVariant.subject,
          profile: _profile,
          folders: _folders,
          generate: model.call,
          onRejected: (ids, reason) => rejections?.add('$ids $reason'),
          hint: hint,
          seedWords: seedWords,
          folderWords: folderWords,
        );

    String userOf(String prompt) {
      const start = '<|im_start|>user\n';
      final from = prompt.indexOf(start) + start.length;
      return prompt.substring(from, prompt.indexOf('<|im_end|>', from));
    }

    String named(LabNote n) => '${n.key}:${n.name}:${n.folder}:${_idsOf(n)}';

    test('one turn per thought, also the first; names and fixed lines; one folder turn with the names', () async {
      final model = _FakeModel([
        'New: Dentist visit', // thought 1: no note is shown
        'New: Oat milk', // thought 2
        'Dentist visit', // thought 3 joins the first note
        'Oat milk', // thought 4 joins the second
        '1: Home\n2: Home', // the folder turn
      ]);
      final l = lab(model);
      expect(
        await l.file([
          _t(1, 0, 'Dentist on Tuesday.'),
          _t(2, 5, 'Buy oat milk.'),
          _t(3, 6, 'Also the insurance card.'),
          _t(4, 7, 'The oat milk should be the big carton.'),
        ]),
        isEmpty,
      );
      expect(model.prompts, hasLength(5));
      expect(model.prompts[0], wrapChat(_profile.chatFormat, subjectSystem, 'Notes so far: none\nNew thought: Dentist on Tuesday.\nAnswer:'));
      expect(userOf(model.prompts[1]),
          'Notes so far:\n- Dentist visit: Dentist on Tuesday.\nThe thought before this one went to: Dentist visit\nNew thought: Buy oat milk.\nAnswer:');
      expect(userOf(model.prompts[2]),
          'Notes so far:\n- Dentist visit: Dentist on Tuesday.\n- Oat milk: Buy oat milk.\n'
          'The thought before this one went to: Oat milk\nNew thought: Also the insurance card.\nAnswer:');
      expect(userOf(model.prompts[3]),
          'Notes so far:\n- Dentist visit: Dentist on Tuesday.\n- Oat milk: Buy oat milk.\n'
          'The thought before this one went to: Dentist visit\nNew thought: The oat milk should be the big carton.\nAnswer:',
          reason: 'the lines did not change when thought 3 joined the first note');
      expect(model.budgets, [20, 20, 20, 20, 24]);
      expect(model.grammars[0], buildSubjectGrammar(const []));
      expect(model.grammars[1], buildSubjectGrammar(['Dentist visit']));
      expect(model.grammars[3], buildSubjectGrammar(['Dentist visit', 'Oat milk']));
      expect(
        model.prompts[4],
        buildOrganisePrompt([
          'Dentist visit: Dentist on Tuesday. Also the insurance card.',
          'Oat milk: Buy oat milk. The oat milk should be the big carton.',
        ], folders: _folders, format: _profile.chatFormat),
      );
      expect(model.grammars[4], buildOrganiseGrammar(2, _folders));
      expect([for (final n in l.book.notes) named(n)], ['S1:Dentist visit:Home:[1, 3]', 'S2:Oat milk:Home:[2, 4]']);
    });

    test('the hint off leaves the line about the thought before out', () async {
      final model = _FakeModel(['New: One', 'New: Two', '1: Work\n2: Work']);
      await lab(model, hint: false).file([_t(1, 0), _t(2, 1)]);
      expect(userOf(model.prompts[1]), 'Notes so far:\n- One: thought 1\nNew thought: thought 2\nAnswer:');
    });

    test('a New: that repeats the name of a shown note, in another case, joins it', () async {
      final model = _FakeModel(['New: Plumber', 'New: PLUMBER', '1: Home']);
      final l = lab(model);
      expect(await l.file([_t(1, 0), _t(2, 1)]), isEmpty);
      expect([for (final n in l.book.notes) named(n)], ['S1:Plumber:Home:[1, 2]']);
    });

    test('names are unique in a session and stay across the runs', () async {
      final model = _FakeModel([
        'New: Car insurance', // run 1, thought 1
        '1: Work', // run 1: folder turn
        'New: Car insurance', // run 2, thought 2: the first note is closed, so it is not shown
        '1: Work', // run 2: folder turn
        'New: Car insurance', // run 3, thought 3: only the second note is open and shown
        '1: Home', // run 3: folder turn
      ]);
      final l = lab(model);
      await l.file([_t(1, 0, 'Renew the car insurance.')]);
      await l.file([_t(2, 100, 'Car insurance again.')]);
      expect(model.prompts[2], contains('Notes so far: none\n'), reason: 'the first note is no longer open');
      expect([for (final n in l.book.notes) n.name], ['Car insurance', 'Car insurance (2)']);
      expect(model.prompts[3], buildOrganisePrompt(['Car insurance (2): Car insurance again.'], folders: _folders, format: _profile.chatFormat));
      // Run 3: the second note is open and shown; "New: Car insurance" now clashes with the first (not shown).
      await l.file([_t(3, 110, 'Something else.')]);
      expect(userOf(model.prompts[4]), startsWith('Notes so far:\n- Car insurance (2): Car insurance again.\n'));
      expect([for (final n in l.book.notes) n.name], ['Car insurance', 'Car insurance (2)', 'Car insurance (3)']);
    });

    test('a reply that is not a name or New: is recorded and the thought starts a note named Note <key>', () async {
      final rejections = <String>[];
      final model = _FakeModel(['New: Plumber', 'garbage', '1: Home\n2: Home']);
      final l = lab(model, rejections: rejections);
      expect(await l.file([_t(1, 0), _t(2, 1)]), isEmpty);
      expect([for (final n in l.book.notes) named(n)], ['S1:Plumber:Home:[1]', 'S2:Note S2:Home:[2]']);
      expect(rejections.single, startsWith('[2] not in the expected form: "garbage"'));
      expect(model.prompts[2], contains('1. Plumber: thought 1\n2. Note S2: thought 2\nAnswer:'));
    });

    test('a reply that hit the output limit is invalid even when it parses', () async {
      final rejections = <String>[];
      final replies = [
        (text: 'New: Plumber', hitOutputCap: false),
        (text: 'Plumber', hitOutputCap: true),
        (text: '1: Home\n2: Home', hitOutputCap: false),
      ];
      var calls = 0;
      final l = FilingLab(
        variant: FilingVariant.subject,
        profile: _profile,
        folders: _folders,
        generate: (prompt, max, {grammar}) async => replies[calls++],
        onRejected: (ids, reason) => rejections.add('$ids $reason'),
      );
      expect(await l.file([_t(1, 0), _t(2, 1)]), isEmpty);
      expect(l.book.notes, hasLength(2));
      expect(rejections.single, startsWith('[2] reached the output limit'));
    });

    test('a folder turn that fails removes the note and the thoughts are unfiled; its name is free again', () async {
      final model = _FakeModel(['New: Plumber', 'bad', 'New: Plumber', '1: Home']);
      final l = lab(model);
      expect(await l.file([_t(1, 0)]), [1]);
      expect(l.book.notes, isEmpty);
      expect(await l.file([_t(1, 2)]), isEmpty);
      expect([for (final n in l.book.notes) named(n)], ['S2:Plumber:Home:[1]']);
    });

    test('the seed length is 20 words for this variant and 30 for the others', () {
      FilingLab of(FilingVariant v) => FilingLab(variant: v, profile: _profile, folders: _folders, generate: _FakeModel([]).call);
      expect(of(FilingVariant.subject).seedWords, 20);
      expect(of(FilingVariant.single).seedWords, 30);
      expect(of(FilingVariant.target).seedWords, 30);
      expect(FilingLab(variant: FilingVariant.subject, profile: _profile, folders: _folders, generate: _FakeModel([]).call, seedWords: 7).seedWords, 7);
    });

    test('the model double refuses a turn it was not given a reply for', () async {
      final l = lab(_FakeModel([]));
      await expectLater(l.file([_t(1, 0)]), throwsStateError);
    });
  });
}
