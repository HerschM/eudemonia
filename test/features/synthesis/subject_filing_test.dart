import 'dart:async';

import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/subject_filing.dart';
import 'package:eudaemonia/features/synthesis/domain/subject_prompts.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_engine.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_prompts.dart';
import 'package:flutter_test/flutter_test.dart';

final _t0 = DateTime(2026, 1, 1, 9);

const _profile = SynthesisModelProfile.qwen3_4b;

SynthesisThought th(int id, int minutes, [String? text]) =>
    SynthesisThought(id: id, text: text ?? 'thought $id', time: _t0.add(Duration(minutes: minutes)));

SynthesisReply ok(String text) => (text: text, hitOutputCap: false);

final SynthesisReply same = ok('same');
final SynthesisReply other = ok('other');

/// Notes about six unrelated matters: no content word of one is in another or in the thoughts of the tests.
const _unrelated = [
  'Parking permit renewal.',
  'Mortgage review letter.',
  'Violin lesson Thursday.',
  'Passport photo appointment.',
  'Garden gate hinge.',
  'Vaccination booking confirmed.',
];

String words(int n, [String prefix = 'w']) => [for (var i = 1; i <= n; i++) '$prefix$i'].join(' ');

/// The user part of a prompt: the text between the user and the assistant turn.
String userOf(String prompt) {
  final start = prompt.lastIndexOf('<|im_start|>user\n') + '<|im_start|>user\n'.length;
  return prompt.substring(start, prompt.indexOf('<|im_end|>', start));
}

/// What the model was asked in a same-matter turn.
typedef Question = ({String note, String thought});

/// Scripted model: tells a same-matter turn from a folder turn by its user text, records every
/// call, and answers the first with [sameOf] and the second with [folderOf]. A null reply is a
/// timeout. A turn kind that is not scripted throws, so a test fails on an unexpected call.
class FakeModel {
  final List<String> prompts = [];
  final List<Question> questions = [];
  final List<List<String>> folderBatches = [];
  final List<int> budgets = [];
  final List<String?> grammars = [];
  final SynthesisReply? Function(Question question) sameOf;
  final SynthesisReply? Function(List<String> notes) folderOf;

  FakeModel({SynthesisReply? Function(Question question)? sameOf, SynthesisReply? Function(List<String> notes)? folderOf})
      : sameOf = sameOf ?? ((q) => throw StateError('Unexpected same-matter turn: ${q.thought}')),
        folderOf = folderOf ?? _allWork;

  static SynthesisReply _allWork(List<String> notes) => ok([for (var i = 1; i <= notes.length; i++) '$i: Work'].join('\n'));

  Future<SynthesisReply?> call(String prompt, int maxTokens, {String? grammar}) async {
    prompts.add(prompt);
    budgets.add(maxTokens);
    grammars.add(grammar);
    final user = userOf(prompt);
    if (user.contains('New thought:')) {
      final match = RegExp(r'^Note: (.*)\nNew thought: (.*)\nAnswer:$', dotAll: true).firstMatch(user)!;
      final question = (note: match[1]!, thought: match[2]!);
      questions.add(question);
      return sameOf(question);
    }
    if (user.startsWith('Notes:\n1. ')) {
      final notes = [
        for (final m in RegExp(r'^\d+\. (.*)$', multiLine: true).allMatches(user.substring('Notes:\n'.length))) m[1]!,
      ];
      folderBatches.add(notes);
      return folderOf(notes);
    }
    throw StateError('Unrecognised prompt: $user');
  }
}

class Rejection {
  final String kind;
  final List<int> ids;
  final String reason;
  Rejection(this.kind, this.ids, this.reason);
}

SubjectFiler filerFor(
  FakeModel model, {
  List<Rejection>? rejections,
  List<FolderDefinition> folders = defaultFolders,
  SynthesisModelProfile profile = _profile,
}) =>
    SubjectFiler(
      call: model.call,
      profile: profile,
      folders: folders,
      idleWindow: const Duration(minutes: 45),
      maxSpan: const Duration(hours: 2),
      onRejected: rejections == null ? null : (kind, ids, reason) => rejections.add(Rejection(kind, ids, reason)),
    );

ExistingSession session(String id, List<SynthesisThought> thoughts,
        {String folder = 'Work', String note = 'Written note.', String styleId = defaultNoteStyleId}) =>
    ExistingSession(id: id, folder: folder, note: note, thoughts: thoughts, styleId: styleId);

void main() {
  group('the profile flag', () {
    // User decision 2026-12-09 (second review of 40 sessions: "you can proceed with finishing whatever
    // is pending") switches subject filing on for the Qwen3 4B; this asserted it off for all three
    // shipped profiles. The small model keeps grouping by folder and time (2026-12-07 `c-small`).
    test('is on for the Qwen3 4B only; every shipped profile has 4 recent and 3 shared-word candidates', () {
      expect(SynthesisModelProfile.qwen3_4b.subjectNotes, isTrue);
      for (final p in [SynthesisModelProfile.qwen25_1_5b, SynthesisModelProfile.qwen3_1_7b]) {
        expect(p.subjectNotes, isFalse, reason: p.modelFileName);
      }
      for (final p in [SynthesisModelProfile.qwen25_1_5b, SynthesisModelProfile.qwen3_4b, SynthesisModelProfile.qwen3_1_7b]) {
        expect(p.recentSubjectCandidates, 4, reason: p.modelFileName);
        expect(p.sharedWordSubjectCandidates, 3, reason: p.modelFileName);
      }
    });

    test('withSubjectNotes changes only the flag', () {
      final on = SynthesisModelProfile.qwen3_4b.withSubjectNotes(true);
      expect(on.subjectNotes, isTrue);
      expect(on.modelFileName, SynthesisModelProfile.qwen3_4b.modelFileName);
      expect(on.chatFormat, SynthesisModelProfile.qwen3_4b.chatFormat);
      expect(on.noteStyle, SynthesisModelProfile.qwen3_4b.noteStyle);
      expect(on.organiseBatchSize, SynthesisModelProfile.qwen3_4b.organiseBatchSize);
      expect(on.writeWordLimit, SynthesisModelProfile.qwen3_4b.writeWordLimit);
      expect(on.minOutputRatio, SynthesisModelProfile.qwen3_4b.minOutputRatio);
      expect(on.maxOutputRatio, SynthesisModelProfile.qwen3_4b.maxOutputRatio);
      expect(on.recentSubjectCandidates, 4);
      expect(on.sharedWordSubjectCandidates, 3);
      expect(on.withSubjectNotes(false).subjectNotes, isFalse);
      // User decision 2026-12-09: the 4B has the flag on; this asserted it off. That a copy leaves the
      // profile itself alone is now shown with the 1.7B, which keeps it off.
      expect(SynthesisModelProfile.qwen3_4b.subjectNotes, isTrue);
      expect(SynthesisModelProfile.qwen3_1_7b.withSubjectNotes(true).subjectNotes, isTrue);
      expect(SynthesisModelProfile.qwen3_1_7b.subjectNotes, isFalse);
    });
  });

  group('organise by subject', () {
    test('without an open note every unrelated thought starts a note, and one folder turn files the new notes', () async {
      final model = FakeModel(
        sameOf: (_) => other,
        folderOf: (notes) => ok('1: Personal\n2: Personal\n3: Work'),
      );
      final out = await filerFor(model).organise([th(1, 0, 'Dentist on Thursday.'), th(2, 5, 'Tomatoes need staking.'), th(3, 10, 'Ask Dana to cover my shift.')], const []);
      // The first thought has nothing to be asked about; the second is asked about one note, the third about two, latest first.
      expect(model.questions, [
        (note: 'Dentist on Thursday.', thought: 'Tomatoes need staking.'),
        (note: 'Tomatoes need staking.', thought: 'Ask Dana to cover my shift.'),
        (note: 'Dentist on Thursday.', thought: 'Ask Dana to cover my shift.'),
      ]);
      expect(model.folderBatches, [
        ['Dentist on Thursday.', 'Tomatoes need staking.', 'Ask Dana to cover my shift.'],
      ]);
      expect(model.prompts.last, buildNoteFolderPrompt(model.folderBatches.single, format: _profile.chatFormat));
      expect(model.budgets.last, organiseOutputBudget(3));
      expect(model.grammars.last, buildOrganiseGrammar(3, defaultFolders));
      expect(out.failedThoughtIds, isEmpty);
      expect(out.plans.map((p) => p.folder), ['Personal', 'Personal', 'Work']);
      expect(out.plans.map((p) => p.existingSessionId), [null, null, null]);
      expect(out.plans.map((p) => p.currentNote), [null, null, null]);
      expect(out.plans.map((p) => p.newThoughts.map((t) => t.id).toList()), [
        [1],
        [2],
        [3],
      ]);
    });

    test('each question is shaped as the same-matter prompt, with its own budget and grammar', () async {
      final model = FakeModel(sameOf: (_) => other);
      await filerFor(model).organise([th(1, 0, 'Dentist on Thursday.'), th(2, 5, 'Tomatoes need staking.')], const []);
      expect(model.prompts.first, buildSameMatterPrompt(['Dentist on Thursday.'], 'Tomatoes need staking.', format: _profile.chatFormat));
      expect(model.budgets.first, sameMatterOutputBudget);
      expect(model.grammars.first, sameMatterGrammar);
    });

    test('a thought the model calls the same matter joins that note and the plan carries the session', () async {
      final model = FakeModel(sameOf: (_) => same);
      final existing = session('s1', [th(1, 0, 'Dentist on Thursday.'), th(2, 5, 'Bring the card.')],
          folder: 'Personal', note: 'Written note.', styleId: 'bullets');
      final out = await filerFor(model).organise([th(3, 10, 'And pay the bill.')], [existing]);
      expect(out.failedThoughtIds, isEmpty);
      final plan = out.plans.single;
      expect(plan.existingSessionId, 's1');
      expect(plan.folder, 'Personal');
      expect(plan.currentNote, 'Written note.');
      expect(plan.styleId, 'bullets');
      expect(plan.thoughts.map((t) => t.id), [1, 2, 3]);
      expect(plan.newThoughts.map((t) => t.id), [3]);
    });

    test('a thought in the middle of an existing note joins it in time order', () async {
      final model = FakeModel(sameOf: (_) => same);
      final existing = session('s1', [th(1, 0), th(2, 100)]);
      final out = await filerFor(model).organise([th(3, 50)], [existing]);
      expect(out.plans.single.thoughts.map((t) => t.id), [1, 3, 2]);
      expect(out.plans.single.newThoughts.map((t) => t.id), [3]);
    });

    test('a run that only continues existing notes makes no folder turn', () async {
      final model = FakeModel(sameOf: (_) => same);
      await filerFor(model).organise([th(3, 10), th(4, 12)], [session('s1', [th(1, 0)])]);
      expect(model.folderBatches, isEmpty);
      expect(model.prompts, hasLength(2));
    });

    test('a run in which nothing is filed makes no model call', () async {
      final model = FakeModel();
      final out = await filerFor(model).organise(const [], [session('s1', [th(1, 0)])]);
      expect(model.prompts, isEmpty);
      expect(out.plans, isEmpty);
      expect(out.failedThoughtIds, isEmpty);
    });

    test('every candidate is asked, also after one has answered same', () async {
      final model = FakeModel(sameOf: (q) => q.note.startsWith('Newest') ? same : other);
      final existing = [
        session('a', [th(1, 0, 'Oldest note.')]),
        session('b', [th(2, 10, 'Middle note.')]),
        session('c', [th(3, 20, 'Newest note.')]),
      ];
      final out = await filerFor(model).organise([th(4, 25, 'Continuing.')], existing);
      expect(model.questions.map((q) => q.note), ['Newest note.', 'Middle note.', 'Oldest note.']);
      expect(out.plans.single.existingSessionId, 'c');
    });

    test('with several notes answering same the one sharing more content words wins', () async {
      final model = FakeModel(sameOf: (_) => same);
      final existing = [
        session('printer', [th(1, 0, 'Brochure printing quote from Hartley.'), th(2, 20, 'Ask about the paper.')]),
        // Touched more recently, but shares no content word with the new thought.
        session('van', [th(3, 10, 'The van needs fuel and an oil check.'), th(4, 30, 'Book the garage.')]),
      ];
      final out = await filerFor(model).organise([th(5, 35, 'Hartley can do the brochure cheaper.')], existing);
      expect(model.questions, hasLength(2));
      expect(out.plans.single.existingSessionId, 'printer');
    });

    test('numbers count in the choice: two numbers shared with the older note beat one word shared with the newer', () async {
      final model = FakeModel(sameOf: (_) => same);
      final existing = [
        session('older', [th(1, 0, 'Invoice total was 900 for 11 weeks.')]),
        // Touched more recently, shares the one word Hartley.
        session('newer', [th(2, 10, 'Hartley brochure quote.')]),
      ];
      final out = await filerFor(model).organise([th(3, 15, 'Hartley asked, 900 or 11?')], existing);
      expect(model.questions.map((q) => q.note), ['Hartley brochure quote.', 'Invoice total was 900 for 11 weeks.']);
      expect(out.plans.single.existingSessionId, 'older');
    });

    test('with equal shares of content words the most recently touched note wins', () async {
      final model = FakeModel(sameOf: (_) => same);
      final existing = [
        session('older', [th(1, 0, 'Quote for the brochure.'), th(2, 20, 'Ask about the paper.')]),
        session('newer', [th(3, 10, 'Brochure deadline is Friday.'), th(4, 30, 'Book the garage.')]),
      ];
      final out = await filerFor(model).organise([th(5, 35, 'Brochure colours are wrong.')], existing);
      expect(out.plans.single.existingSessionId, 'newer');
      // And with no content word shared with either, the same note wins.
      final none = await filerFor(model).organise([th(6, 36, 'And call her.')], existing);
      expect(none.plans.single.existingSessionId, 'newer');
    });

    test('a tie of notes touched at the same time goes to the one created later', () async {
      final model = FakeModel(sameOf: (_) => same);
      final existing = [
        session('first', [th(1, 10, 'Alpha note.')]),
        session('second', [th(2, 10, 'Beta note.')]),
      ];
      final out = await filerFor(model).organise([th(3, 15, 'Continuing.')], existing);
      expect(model.questions.map((q) => q.note), ['Beta note.', 'Alpha note.']);
      expect(out.plans.single.existingSessionId, 'second');
    });

    test('candidates respect the session clock', () async {
      final model = FakeModel(sameOf: (_) => other);
      final existing = [
        // Idle for 46 minutes by the time of the new thought: not asked.
        session('idle', [th(1, 0, 'Idle note.'), th(2, 10, 'Idle two.')]),
        // Idle for exactly 45 minutes: asked.
        session('edge', [th(3, 11, 'Edge note.')]),
        // Started 120 minutes before: not asked, however recent its last thought.
        session('long', [th(4, -64, 'Long note.'), th(5, 100, 'Long two.'), th(6, 110, 'Long three.')]),
        // Started 119 minutes before: asked.
        session('almost', [th(7, -63, 'Almost note.'), th(8, 100, 'Almost two.')]),
        // Starts after the new thought: not asked.
        session('later', [th(9, 200, 'Later note.')]),
      ];
      await filerFor(model).organise([th(10, 56, 'The new one.')], existing);
      expect(model.questions.map((q) => q.note), ['Almost note. Almost two.', 'Edge note.']);
    });

    test('of six open notes only the four most recent are asked when no other shares a word with the thought', () async {
      final model = FakeModel(sameOf: (_) => other);
      final existing = [for (var i = 0; i < 6; i++) session('n$i', [th(i + 1, i * 3, _unrelated[i])])];
      await filerFor(model).organise([th(20, 25, 'Hartley brochure proofs.')], existing);
      expect(model.questions.map((q) => q.note), [_unrelated[5], _unrelated[4], _unrelated[3], _unrelated[2]]);
    });

    test('an older note sharing a word with the thought is asked too, after the recent ones', () async {
      final model = FakeModel(sameOf: (_) => other);
      final notes = [..._unrelated];
      notes[0] = 'Quote from Hartley for the flyers.';
      final existing = [for (var i = 0; i < 6; i++) session('n$i', [th(i + 1, i * 3, notes[i])])];
      await filerFor(model).organise([th(20, 25, 'Hartley brochure proofs.')], existing);
      // n1 is older than the four recent ones and shares nothing: not asked.
      expect(model.questions.map((q) => q.note), [notes[5], notes[4], notes[3], notes[2], notes[0]]);
    });

    test('an older note sharing only a number with the thought is asked too, after the recent ones', () async {
      final model = FakeModel(sameOf: (_) => other);
      final notes = [..._unrelated];
      notes[0] = 'Dentist moved to 17.';
      final existing = [for (var i = 0; i < 6; i++) session('n$i', [th(i + 1, i * 3, notes[i])])];
      await filerFor(model).organise([th(20, 25, 'It is 17, not 18.')], existing);
      // n1 is older than the four recent ones and shares nothing: not asked.
      expect(model.questions.map((q) => q.note), [notes[5], notes[4], notes[3], notes[2], notes[0]]);
    });

    test('at most three older notes are added, the most shared words first, then the most recent', () async {
      final model = FakeModel(sameOf: (_) => other);
      final notes = [
        'Hartley quote.', // shares one word
        'Hartley brochure laminate prices.', // shares three
        'Hartley brochure notes.', // shares two
        'Laminate sample.', // shares one, touched later than the first
        ..._unrelated.skip(2).take(4),
      ];
      final existing = [for (var i = 0; i < notes.length; i++) session('n$i', [th(i + 1, i * 3, notes[i])])];
      await filerFor(model).organise([th(20, 25, 'Hartley brochure laminate proofs.')], existing);
      expect(model.questions.map((q) => q.note), [
        notes[7], notes[6], notes[5], notes[4], // the four most recent
        notes[1], notes[2], notes[3], // the three most shared; the oldest one-word note is left out
      ]);
    });

    test('the counts of recent and shared-word candidates are the profile\'s', () async {
      const narrow = SynthesisModelProfile(
        modelFileName: 'narrow.gguf',
        chatFormat: ChatFormat.chatmlNoThink,
        noteStyle: NoteStyle.structured,
        organiseBatchSize: 5,
        writeWordLimit: 500,
        minOutputRatio: 0.4,
        maxOutputRatio: 1.3,
        subjectNotes: true,
        recentSubjectCandidates: 2,
        sharedWordSubjectCandidates: 1,
      );
      final model = FakeModel(sameOf: (_) => other);
      final notes = ['Hartley quote.', 'Hartley brochure notes.', ..._unrelated.skip(2).take(4)];
      final existing = [for (var i = 0; i < notes.length; i++) session('n$i', [th(i + 1, i * 3, notes[i])])];
      await filerFor(model, profile: narrow).organise([th(20, 25, 'Hartley brochure proofs.')], existing);
      expect(model.questions.map((q) => q.note), [notes[5], notes[4], notes[1]]);
    });

    test('with several notes answering same, shared words decide even when the better note is asked later', () async {
      final model = FakeModel(sameOf: (_) => same);
      // Four recent notes share one word each, the old one two; the old one is asked last.
      final existing = [
        session('old', [th(1, 0, 'Hartley brochure quote.')]),
        for (var i = 0; i < 4; i++) session('r$i', [th(i + 2, 5 + i, 'Hartley ${_unrelated[i]}')]),
      ];
      final out = await filerFor(model).organise([th(10, 15, 'Hartley brochure proofs.')], existing);
      expect(model.questions.last.note, 'Hartley brochure quote.');
      expect(out.plans.single.existingSessionId, 'old');
    });

    test('with equal shares the note touched last wins, whatever the order it was asked in', () async {
      final model = FakeModel(sameOf: (_) => same);
      // The old note shares one word, as do two recent ones; it is asked after both.
      final existing = [
        session('old', [th(1, 0, 'Hartley quote.')]),
        session('earlier', [th(2, 5, 'Hartley prices.')]),
        session('later', [th(3, 9, 'Hartley dates.')]),
        session('u1', [th(4, 10, _unrelated[0])]),
        session('u2', [th(5, 11, _unrelated[1])]),
      ];
      final out = await filerFor(model).organise([th(10, 15, 'Hartley proofs.')], existing);
      expect(model.questions.map((q) => q.note), [_unrelated[1], _unrelated[0], 'Hartley dates.', 'Hartley prices.', 'Hartley quote.']);
      expect(out.plans.single.existingSessionId, 'later');
    });

    test('with equal shares and equal last thoughts the note created later wins', () async {
      final model = FakeModel(sameOf: (_) => same);
      final existing = [
        session('first', [th(1, 5, 'Hartley quote.')]),
        session('second', [th(2, 5, 'Hartley prices.')]),
      ];
      final out = await filerFor(model).organise([th(10, 15, 'Hartley proofs.')], existing);
      expect(out.plans.single.existingSessionId, 'second');
    });

    test('a long note is shown to the question by the stretch that matches the thought', () async {
      final model = FakeModel(sameOf: (_) => other);
      final list = [for (var i = 0; i < 200; i++) i == 100 ? 'zeppelin' : 'a$i'];
      final thoughts = [th(1, 0, list.sublist(0, 100).join(' ')), th(2, 5, list.sublist(100).join(' '))];
      await filerFor(model).organise([th(3, 10, 'The zeppelin is back.')], [session('long', thoughts)]);
      final shown = model.questions.first.note;
      expect(shown, '${list.take(25).join(' ')} … ${list.sublist(75, 105).join(' ')} … ${list.sublist(175).join(' ')}');
      expect(shown, contains('zeppelin'));
      expect(shown, noteExcerpt([for (final t in thoughts) t.text], forThought: 'The zeppelin is back.'));
    });

    test('a thought joining a note created earlier in the same run ends in one plan and one folder turn', () async {
      final model = FakeModel(sameOf: (q) => same, folderOf: (n) => ok('1: Personal'));
      final out = await filerFor(model).organise([th(1, 0, 'Dentist on Thursday.'), th(2, 5, 'Bring the card.')], const []);
      expect(model.questions, [(note: 'Dentist on Thursday.', thought: 'Bring the card.')]);
      expect(model.folderBatches, [
        ['Dentist on Thursday. Bring the card.'],
      ]);
      final plan = out.plans.single;
      expect(plan.existingSessionId, isNull);
      expect(plan.folder, 'Personal');
      expect(plan.thoughts.map((t) => t.id), [1, 2]);
      expect(plan.newThoughts.map((t) => t.id), [1, 2]);
    });

    test('new thoughts are filed in time order whatever the order they are given in', () async {
      final model = FakeModel(sameOf: (_) => other);
      final out = await filerFor(model).organise([th(3, 30, 'Third.'), th(1, 10, 'First.'), th(2, 20, 'Second.')], const []);
      expect(model.questions.first, (note: 'First.', thought: 'Second.'));
      expect(model.folderBatches.single, ['First.', 'Second.', 'Third.']);
      expect(out.plans.map((p) => p.newThoughts.single.id), [1, 2, 3]);
    });

    test('an unparsable same-matter reply fails only that thought, and no further candidate is asked for it', () async {
      final rejections = <Rejection>[];
      final model = FakeModel(
        sameOf: (q) => q.thought == 'Second.' ? ok('maybe') : other,
        folderOf: (n) => ok([for (var i = 1; i <= n.length; i++) '$i: Work'].join('\n')),
      );
      final existing = [session('a', [th(1, -20, 'Older.')]), session('b', [th(2, -10, 'Newer.')])];
      final out = await filerFor(model, rejections: rejections).organise([th(3, 0, 'First.'), th(4, 5, 'Second.'), th(5, 10, 'Third.')], existing);
      expect(out.failedThoughtIds, [4]);
      // The second thought is asked about the most recent note only, then dropped; the third is filed.
      expect(model.questions.where((q) => q.thought == 'Second.'), hasLength(1));
      expect(rejections, hasLength(1));
      expect(rejections.single.kind, 'group');
      expect(rejections.single.ids, [4]);
      expect(rejections.single.reason, 'not in the expected form: "maybe"');
      expect(model.questions.where((q) => q.thought == 'Third.'), isNotEmpty);
      expect(out.plans.expand((p) => p.newThoughts).map((t) => t.id).toSet(), {3, 5});
    });

    test('a timed-out or capped same-matter reply fails that thought and reports why', () async {
      final rejections = <Rejection>[];
      final model = FakeModel(sameOf: (q) {
        if (q.thought == 'Second.') return null;
        if (q.thought == 'Third.') return (text: 'sam', hitOutputCap: true);
        return other;
      });
      final out = await filerFor(model, rejections: rejections)
          .organise([th(1, 0, 'First.'), th(2, 1, 'Second.'), th(3, 2, 'Third.'), th(4, 3, 'Fourth.')], const []);
      expect(out.failedThoughtIds, [2, 3]);
      expect(rejections.map((r) => '${r.kind} ${r.ids} ${r.reason}'), [
        'group [2] timed out',
        'group [3] reached the output limit: "sam"',
      ]);
      // The thought after the failures is still filed.
      expect(out.plans.expand((p) => p.newThoughts).map((t) => t.id).toList(), [1, 4]);
    });

    test('a candidate that answered same before a bad reply does not take the thought', () async {
      final model = FakeModel(sameOf: (q) => q.note == 'Newer.' ? same : ok('???'));
      final existing = [session('a', [th(1, -20, 'Older.')]), session('b', [th(2, -10, 'Newer.')])];
      final out = await filerFor(model).organise([th(3, 0, 'First.')], existing);
      expect(out.failedThoughtIds, [3]);
      expect(out.plans, isEmpty);
    });

    test('an invalid folder reply is retried per note, and a note that still gets none is dropped with its thoughts', () async {
      final rejections = <Rejection>[];
      final model = FakeModel(
        sameOf: (q) => q.thought == 'Third.' ? (q.note == 'Second.' ? same : other) : other,
        folderOf: (notes) {
          if (notes.length == 2) return ok('garbage');
          return notes.single == 'First.' ? ok('1: Journal') : ok('not a label');
        },
      );
      final out = await filerFor(model, rejections: rejections).organise([th(1, 0, 'First.'), th(2, 1, 'Second.'), th(3, 2, 'Third.')], const []);
      expect(model.folderBatches, [
        ['First.', 'Second. Third.'],
        ['First.'],
        ['Second. Third.'],
      ]);
      expect(rejections.map((r) => '${r.kind} ${r.ids}'), ['folder [1, 2, 3]', 'folder [2, 3]']);
      expect(rejections.first.reason, 'not in the expected form: "garbage"');
      expect(out.failedThoughtIds, [2, 3]);
      expect(out.plans, hasLength(1));
      expect(out.plans.single.folder, 'Journal');
      expect(out.plans.single.newThoughts.map((t) => t.id), [1]);
    });

    test('a timed-out folder turn is retried per note like an invalid reply', () async {
      final rejections = <Rejection>[];
      var calls = 0;
      final model = FakeModel(sameOf: (_) => other, folderOf: (notes) => ++calls == 1 ? null : ok('1: Work'));
      final out = await filerFor(model, rejections: rejections).organise([th(1, 0), th(2, 1)], const []);
      expect(rejections.single.reason, 'timed out');
      expect(out.failedThoughtIds, isEmpty);
      expect(out.plans, hasLength(2));
    });

    test('new notes are shown to the folder turn in batches of the organise batch size', () async {
      final model = FakeModel(sameOf: (_) => other);
      final out = await filerFor(model).organise([for (var i = 1; i <= 7; i++) th(i, i, 'Note $i.')], const []);
      expect(model.folderBatches, [
        [for (var i = 1; i <= 5; i++) 'Note $i.'],
        ['Note 6.', 'Note 7.'],
      ]);
      final folderCalls = [for (var i = 0; i < model.prompts.length; i++) if (userOf(model.prompts[i]).startsWith('Notes:')) i];
      expect([for (final i in folderCalls) model.budgets[i]], [organiseOutputBudget(5), organiseOutputBudget(2)]);
      expect([for (final i in folderCalls) model.grammars[i]], [buildOrganiseGrammar(5, defaultFolders), buildOrganiseGrammar(2, defaultFolders)]);
      expect(out.plans, hasLength(7));
    });

    test('plans are ordered by the first new thought, and a new note takes its folder default style', () async {
      const folders = [
        FolderDefinition(name: 'Work', description: 'the job.'),
        FolderDefinition(name: 'Journal', description: 'feelings.', defaultStyleId: originalWordsStyleId),
      ];
      final model = FakeModel(
        sameOf: (q) => q.thought == 'Joins the old one.' ? (q.note == 'The old note.' ? same : other) : other,
        folderOf: (notes) => ok('1: Journal'),
      );
      final existing = session('old', [th(1, -5, 'The old note.')], folder: 'Work', styleId: 'bullets');
      final out = await filerFor(model, folders: folders).organise([th(3, 30, 'Joins the old one.'), th(2, 10, 'A feeling.')], [existing]);
      expect(out.plans.map((p) => p.existingSessionId), [null, 'old']);
      expect(out.plans.first.folder, 'Journal');
      expect(out.plans.first.styleId, originalWordsStyleId);
      expect(out.plans.last.styleId, 'bullets');
    });

    group('two folder levels', () {
      const folders = [
        FolderDefinition(name: 'Work', description: 'the job.'),
        FolderDefinition(name: 'Atlas', description: 'the Atlas project.', parent: 'Work', defaultStyleId: 'journal'),
        FolderDefinition(name: 'Personal', description: 'my own life.'),
      ];

      test('the folder turn lists the folders by label, with the grammar and the budget of the labels', () async {
        final model = FakeModel(sameOf: (_) => other);
        await filerFor(model, folders: folders).organise([th(1, 0), th(2, 1)], const []);
        final folderCall = model.prompts.indexWhere((p) => userOf(p).startsWith('Notes:'));
        expect(model.prompts[folderCall], contains('- Work / Atlas: the Atlas project.\n'));
        expect(model.prompts[folderCall], isNot(contains('- Atlas:')));
        expect(model.grammars[folderCall], buildOrganiseGrammar(2, folders));
        expect(model.grammars[folderCall], contains('"Work / Atlas"'));
        expect(model.budgets[folderCall], organiseOutputBudget(2, folders));
      });

      test('a reply `Work / Atlas` files the note under Atlas with that folder default style', () async {
        final model = FakeModel(sameOf: (_) => other, folderOf: (notes) => ok('1: Work / Atlas'));
        final out = await filerFor(model, folders: folders).organise([th(1, 0, 'The Atlas launch date.')], const []);
        expect(out.plans.single.folder, 'Atlas');
        expect(out.plans.single.styleId, 'journal');
      });

      test('the bare name of a folder inside another is not a valid reply and is retried like any invalid reply', () async {
        final rejections = <Rejection>[];
        final model = FakeModel(sameOf: (_) => other, folderOf: (notes) => ok('1: Atlas'));
        final out = await filerFor(model, folders: folders, rejections: rejections).organise([th(1, 0)], const []);
        expect(rejections.map((r) => r.kind), ['folder']);
        expect(out.plans, isEmpty);
        expect(out.failedThoughtIds, [1]);
      });

      test('a note in progress in a folder inside another is a candidate and keeps its folder name', () async {
        final model = FakeModel(sameOf: (_) => same);
        final existing = session('atlas', [th(1, -5, 'The Atlas launch date.')], folder: 'Atlas', styleId: 'journal');
        final out = await filerFor(model, folders: folders).organise([th(2, 0, 'Also the Atlas budget.')], [existing]);
        expect(out.plans.single.existingSessionId, 'atlas');
        expect(out.plans.single.folder, 'Atlas');
        expect(model.folderBatches, isEmpty);
      });
    });

    test('a note is shown to the question by its raw thoughts, not by its written note', () async {
      final model = FakeModel(sameOf: (_) => other);
      final long = [th(1, 0, words(40)), th(2, 5, words(40, 'x'))];
      await filerFor(model).organise([th(3, 10, 'The new one.')], [session('s', long, note: 'WRITTEN NOTE TEXT')]);
      final shown = model.questions.single.note;
      expect(shown, noteExcerpt([words(40), words(40, 'x')]));
      expect(shown, startsWith('${words(30)} … '));
      expect(shown, endsWith(words(40, 'x')));
      expect(shown, isNot(contains('w31')));
      expect(shown, isNot(contains('WRITTEN NOTE TEXT')));
      expect(model.prompts, everyElement(isNot(contains('WRITTEN NOTE TEXT'))));
    });

    test('a note with no thoughts is not a candidate', () async {
      final model = FakeModel(sameOf: (_) => other);
      await filerFor(model).organise([th(2, 0)], [session('empty', const [])]);
      expect(model.questions, isEmpty);
    });

    test('a thought joining a note created in the run is shown the note with the thoughts that joined it', () async {
      final model = FakeModel(sameOf: (q) => q.thought == 'Second.' ? same : (q.thought == 'Third.' ? same : other));
      await filerFor(model).organise([th(1, 0, 'First.'), th(2, 1, 'Second.'), th(3, 2, 'Third.')], const []);
      expect(model.questions.map((q) => q.note), ['First.', 'First. Second.']);
    });
  });

  group('engine with the subject notes flag', () {
    final existing = session('s1', [th(1, 0, 'Dentist on Thursday.')], folder: 'Personal');

    test('organise files by subject when the flag is on', () async {
      final prompts = <String>[];
      final engine = SynthesisEngine(
        profile: SynthesisModelProfile.qwen3_4b.withSubjectNotes(true),
        generate: (prompt, maxTokens, {grammar}) async {
          prompts.add(prompt);
          return same;
        },
      );
      final out = await engine.organise([th(2, 5, 'Bring the card.')], [existing]);
      expect(prompts, [buildSameMatterPrompt(['Dentist on Thursday.'], 'Bring the card.', format: ChatFormat.chatmlNoThink)]);
      expect(out.plans.single.existingSessionId, 's1');
      expect(out.plans.single.newThoughts.map((t) => t.id), [2]);
    });

    test('organise keeps the filing by folder with the flag off', () async {
      final prompts = <String>[];
      final engine = SynthesisEngine(
        // User decision 2026-12-09: the shipped 4B files by subject; this took it with the flag off.
        profile: SynthesisModelProfile.qwen3_4b.withSubjectNotes(false),
        generate: (prompt, maxTokens, {grammar}) async {
          prompts.add(prompt);
          return ok('1: Personal');
        },
      );
      final out = await engine.organise([th(2, 5, 'Bring the card.')], [existing]);
      expect(prompts, [
        buildOrganisePrompt(
          ['Bring the card.'],
          openSessions: const [OpenSessionContext(folder: 'Personal', note: 'Written note.')],
          format: ChatFormat.chatmlNoThink,
        ),
      ]);
      expect(prompts.single, isNot(contains('New thought:')));
      expect(out.plans.single.existingSessionId, 's1');
    });

    test('a timeout of the model fails the thought and does not escape the engine', () async {
      final engine = SynthesisEngine(
        profile: SynthesisModelProfile.qwen3_4b.withSubjectNotes(true),
        generate: (prompt, maxTokens, {grammar}) async => throw TimeoutException('slow'),
      );
      final out = await engine.organise([th(2, 5, 'Bring the card.')], [existing]);
      expect(out.failedThoughtIds, [2]);
      expect(out.plans, isEmpty);
    });
  });
}
