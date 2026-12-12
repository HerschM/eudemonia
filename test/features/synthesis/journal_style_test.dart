import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_engine.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_prompts.dart';
import 'package:flutter_test/flutter_test.dart';

import 'synthesis_engine_test.dart' show FakeModel, ok, th;

// The journal style (user decisions 2026-12-07: `b-journal` the notes of Journal are diary entries
// in paragraphs and in the speaker's own voice, and the Journal folder's default style is the
// journal style; `b-english` fully corrected English): its texts are the fast lab's
// (`write_journal.json`, from `w_journal5.py`), and a reply longer than the thoughts allow, or one that
// still holds a spoken correction (user decision 2026-12-07 `b-shape`), gets one strict second try.
final Map<String, Object?> _fixture =
    jsonDecode(File('tool/synthesis_lab/prompts/write_journal.json').readAsStringSync()) as Map<String, Object?>;

final NoteStyleSpec _journal = noteStyleById('journal');
// User decision 2026-12-09 (second review of 40 sessions: "you can proceed with finishing whatever is
// pending"): the shipped 4B profile writes the checklist form and files by subject. These tests of the
// journal style, and of the organised style under the structured form, were written with the shipped 4B
// profile; it is the same profile with its old form and filing back.
final SynthesisModelProfile _profile =
    SynthesisModelProfile.qwen3_4b.withNoteStyle(NoteStyle.structured).withSubjectNotes(false);
const ChatFormat _format = ChatFormat.chatmlNoThink;

/// [n] distinct numbers as words, [from] on: a thought of [n] words that the every-thought checks can tell apart.
List<String> _numbers(int n, [int from = 1000]) => [for (var i = 0; i < n; i++) '${from + i}'];

/// The thoughts' words again, then [extra] words of filler: a valid reply, [extra] words longer than the thoughts.
String _reply(List<String> thoughtWords, int extra) => '**Entry**\n\n${[...thoughtWords, ...List.filled(extra, 'filler')].join(' ')}';

SessionPlan _plan(List<SynthesisThought> all) =>
    SessionPlan(existingSessionId: null, folder: 'Journal', currentNote: null, thoughts: all, newThoughts: all, styleId: 'journal');

SynthesisEngine _engine(FakeModel model, {List<String>? rejected, SynthesisModelProfile? profile}) =>
    SynthesisEngine(
      generate: model.call,
      profile: profile ?? _profile,
      onRejected: rejected == null ? null : (kind, ids, reason) => rejected.add('$kind $ids $reason'),
    );

void main() {
  group('texts shared with the fast lab', () {
    test('the journal system text, request and strict request are the fixture\'s', () {
      expect(_journal.systemPrompt, _fixture['system']);
      expect(_journal.request, _fixture['request']);
      expect(_journal.strictRequest, _fixture['strictRequest']);
      expect(_journal.request, 'Write the diary entry.');
    });

    test('the strict request for a spoken correction left in is the fixture\'s, and only the journal has one', () {
      expect(_journal.slipStrictRequest, _fixture['slipStrictRequest']);
      expect(_journal.slipStrictRequest, startsWith('Write the diary entry. '));
      expect(_journal.slipStrictRequest, contains('write only the corrected version'));
      expect(_journal.slipStrictRequest, isNot(_journal.strictRequest));
      for (final s in noteStyles.where((s) => s.id != 'journal')) {
        expect(s.slipStrictRequest, isNull, reason: s.id);
      }
    });

    test('the length guard of the fixture: its ratio and slack words, and every case', () {
      expect(_journal.tooLongRatio, _fixture['tooLongRatio']);
      expect(_journal.tooLongSlackWords, _fixture['tooLongSlackWords']);
      expect((_journal.tooLongRatio, _journal.tooLongSlackWords), (1.2, 5));
      final cases = (_fixture['tooLongCases']! as List<Object?>).cast<Map<String, Object?>>();
      expect(cases, hasLength(4));
      for (final c in cases) {
        final thoughts = (c['thoughts']! as List<Object?>).cast<String>();
        expect(_journal.isTooLong(c['note']! as String, thoughts), c['tooLong'], reason: c['note']! as String);
      }
      expect(cases.map((c) => c['tooLong']), containsAll([true, false]));
    });

    test('the journal has no separate long-thought text: a long thought and a part of a split thought use the one text', () {
      expect(_journal.longThoughtSystemPrompt, isNull);
      expect(_journal.systemPromptFor(longThought: true), _journal.systemPrompt);
      expect(_journal.systemPromptFor(longThought: false), _journal.systemPrompt);
      expect(buildStyleWritePrompt(['One.'], _journal, longThoughtText: true), buildStyleWritePrompt(['One.'], _journal));
      expect(_journal.systemPrompt, isNot(contains(longThoughtRules)));
    });

    test('the journal keeps its form: paragraphs in the speaker\'s voice, every thought, no bullet or task line', () {
      expect(_journal.requiresEveryThought, isTrue);
      expect(_journal.splittable, isTrue);
      expect(_journal.formProblem('**Day**\n\nI went to the market. I felt calm.\n\nLater I called Mum.'), isNull);
      expect(_journal.formProblem('**Day**\n\n- I went to the market.'), isNotNull);
      for (final example in _journal.systemPrompt.split('\nNote:\n').skip(1)) {
        expect(_journal.formProblem(example.split('\n\nExample:').first), isNull, reason: 'an example of the text meets the form');
      }
    });

    test('no other style has the length guard', () {
      for (final s in noteStyles.where((s) => s.id != 'journal')) {
        expect(s.strictRequest, isNull, reason: s.id);
        expect(s.tooLongRatio, isNull, reason: s.id);
        expect(s.tooLongSlackWords, 0, reason: s.id);
        expect(s.isTooLong('**T**\n\n${List.filled(500, 'w').join(' ')}', ['one two']), isFalse, reason: s.id);
      }
    });
  });

  group('isTooLong', () {
    String note(int bodyWords) => '**Title of the entry here**\n\n${List.filled(bodyWords, 'w').join(' ')}';

    test('counts the words without the first line, against the ratio times the spoken words plus the slack', () {
      final thoughts = [_numbers(40).join(' ')]; // 1.2 * 40 + 5 = 53
      expect(_journal.isTooLong(note(53), thoughts), isFalse);
      expect(_journal.isTooLong(note(54), thoughts), isTrue);
      expect(_journal.isTooLong(note(0), thoughts), isFalse);
      // The words of every thought count.
      expect(_journal.isTooLong(note(54), [_numbers(20).join(' '), _numbers(20).join(' ')]), isTrue);
      expect(_journal.isTooLong(note(53), [_numbers(20).join(' '), _numbers(20).join(' ')]), isFalse);
    });

    test('a note of one line has no body, whatever its length; a note with paragraphs counts them all', () {
      expect(_journal.isTooLong(List.filled(500, 'w').join(' '), ['one']), isFalse);
      expect(_journal.isTooLong('**T**\n\n${List.filled(30, 'w').join(' ')}\n\n${List.filled(30, 'w').join(' ')}', [_numbers(40).join(' ')]), isTrue);
    });
  });

  group('the Journal folder', () {
    test('has the journal style as its default; the other default folders keep the organised style', () {
      expect({for (final f in defaultFolders) f.name: f.defaultStyleId},
          {'Work': 'organised', 'Personal': 'organised', 'Journal': 'journal', 'Uncategorized': 'organised'});
      expect(folderDefaultStyle(defaultFolders, 'Journal'), 'journal');
      expect(folderDefaultStyle(defaultFolders, 'Work'), defaultNoteStyleId);
    });
  });

  group('the strict prompt', () {
    test('has the same system text, so the same fixed start, and the strict request as the last line', () {
      final plain = buildStyleWritePrompt(['One.', 'Two.'], _journal, format: _format);
      final strict = buildStyleWritePrompt(['One.', 'Two.'], _journal, format: _format, strict: true);
      final start = chatPromptStart(_format, _journal.systemPrompt);
      expect(plain, startsWith(start));
      expect(strict, startsWith(start));
      expect(plain, contains('Thoughts:\n1. One.\n2. Two.\n\nWrite the diary entry.<|im_end|>'));
      expect(strict, contains('Thoughts:\n1. One.\n2. Two.\n\n${_journal.strictRequest}<|im_end|>'));
      expect(strict, isNot(plain));
      expect(SynthesisEngine(generate: (_, _, {grammar}) => throw StateError('not called'), profile: _profile).fixedPromptStarts(),
          contains(start));
    });

    test('a style without a strict request is asked with its own request', () {
      final casual = noteStyleById('casual');
      expect(buildStyleWritePrompt(['One.'], casual, strict: true), buildStyleWritePrompt(['One.'], casual));
      expect(buildStyleWritePrompt(['One.'], casual, slipStrict: true), buildStyleWritePrompt(['One.'], casual));
    });

    test('the slip request has the same system text, so the same fixed start, and its own request as the last line', () {
      final plain = buildStyleWritePrompt(['One.', 'Two.'], _journal, format: _format);
      final slip = buildStyleWritePrompt(['One.', 'Two.'], _journal, format: _format, slipStrict: true);
      final start = chatPromptStart(_format, _journal.systemPrompt);
      expect(slip, startsWith(start));
      expect(slip, contains('Thoughts:\n1. One.\n2. Two.\n\n${_journal.slipStrictRequest}<|im_end|>'));
      expect(slip, isNot(plain));
      expect(slip, isNot(buildStyleWritePrompt(['One.', 'Two.'], _journal, format: _format, strict: true)));
    });
  });

  group('the length guard in a write turn', () {
    final words = _numbers(40); // 40 spoken words: more than 53 words after the title is too long
    final thought = words.join(' ');
    String prompt({bool strict = false, bool long = false}) =>
        buildStyleWritePrompt([thought], _journal, format: _format, strict: strict, longThoughtText: long);

    test('a reply within the limit is the note after one turn', () async {
      final reply = _reply(words, 13); // 53 words after the title
      final model = FakeModel((p, _) => ok(reply));
      final rejected = <String>[];
      expect(await _engine(model, rejected: rejected).write(_plan([th(1, 0, thought)])), reply);
      expect(model.prompts, [prompt()]);
      expect(rejected, isEmpty);
    });

    test('a reply over the limit is asked again once with the strict request, and the shorter valid second reply is the note', () async {
      final first = _reply(words, 14); // 54 words: too long
      final second = _reply(words, 6); // valid and shorter
      final model = FakeModel((p, i) => ok(i == 0 ? first : second));
      final rejected = <String>[];
      expect(await _engine(model, rejected: rejected).write(_plan([th(1, 0, thought)])), second);
      expect(model.prompts, [prompt(), prompt(strict: true)]);
      expect(model.budgets, [structuredOutputBudget(40), structuredOutputBudget(40)]);
      expect(model.grammars, [null, null]);
      // Both prompts begin with the one system text: the model's reading of it is reused.
      final start = chatPromptStart(_format, _journal.systemPrompt);
      expect(model.prompts.every((p) => p.startsWith(start)), isTrue);
      expect(rejected, isEmpty, reason: 'the guard never rejects on its own');
    });

    test('the second reply is kept even when it is still over the limit, as long as it is valid and shorter', () async {
      final first = _reply(words, 30);
      final second = _reply(words, 20);
      final model = FakeModel((p, i) => ok(i == 0 ? first : second));
      expect(await _engine(model).write(_plan([th(1, 0, thought)])), second);
      expect(model.prompts, hasLength(2), reason: 'never a third turn');
    });

    test('a second reply that is invalid keeps the first, without a rejection', () async {
      final first = _reply(words, 20);
      for (final (name, second) in <(String, FutureOr<SynthesisReply> Function())>[
        ('leaves the thoughts out', () => ok('**Entry**\n\nThe landlord rang.')),
        ('not in the form', () => ok('**Entry**\n\n- ${words.join(' ')}')),
        ('empty', () => ok('')),
        ('hit the output cap', () => (text: _reply(words, 3), hitOutputCap: true)),
        ('timed out', () => throw TimeoutException('slow')),
      ]) {
        final model = FakeModel((p, i) => i == 0 ? ok(first) : second());
        final rejected = <String>[];
        expect(await _engine(model, rejected: rejected).write(_plan([th(1, 0, thought)])), first, reason: name);
        expect(model.prompts, [prompt(), prompt(strict: true)], reason: name);
        expect(rejected, isEmpty, reason: name);
      }
    });

    test('a second reply that is valid but not shorter keeps the first', () async {
      final first = _reply(words, 20);
      for (final extra in [20, 21, 40]) {
        final second = _reply(words, extra).replaceFirst('**Entry**', '**Another title**');
        final model = FakeModel((p, i) => ok(i == 0 ? first : second));
        expect(await _engine(model).write(_plan([th(1, 0, thought)])), first, reason: '$extra');
        expect(model.prompts, hasLength(2), reason: '$extra');
      }
    });

    test('a first reply that is rejected is not asked for again by the guard: the usual rules apply', () async {
      final model = FakeModel((p, i) => ok(i == 0 ? '**Entry**\n\nShort.' : _reply(words, 0)));
      final rejected = <String>[];
      // One thought: nothing to split; the reply left everything out; the long-thought text has no
      // retry for the journal (it has one text).
      expect(await _engine(model, rejected: rejected).write(_plan([th(1, 0, thought)])), isNull);
      expect(model.prompts, [prompt()]);
      expect(rejected, hasLength(1));
      expect(rejected.single, startsWith('write [1] '));
    });

    test('the parts of a thought over the write limit are written with the same text as the short thoughts around them', () async {
      // 120 sentences of 10 words: 1200 words, with the 500-word write limit of the profile three parts.
      // User decision 2026-12-04 (consent to update the tests that pin today's numbers and texts of the
      // write workflow): the parts were the greedy 50, 50 and 20 sentences; they are of equal size now,
      // each closed at the first sentence end at or after 400 words: 40, 40 and 40 sentences.
      final sentences = [for (var k = 0; k < 120; k++) 'Sentence $k has a few more words in it now.'];
      final parts = [
        sentences.sublist(0, 40).join(' '),
        sentences.sublist(40, 80).join(' '),
        sentences.sublist(80).join(' '),
      ];
      final texts = ['First short thought.', ...parts, 'Last short thought.'];
      final model = FakeModel((p, i) => ok(texts[i]));
      final all = [th(1, 0, texts.first), th(2, 1, sentences.join(' ')), th(3, 2, texts.last)];
      final result = await _engine(model).write(_plan(all));
      expect(model.prompts, [
        buildStyleWritePrompt([texts[0]], _journal, format: _format),
        for (final part in parts) buildStyleWritePrompt([part], _journal, format: _format, longThoughtText: true),
        buildStyleWritePrompt([texts[4]], _journal, format: _format),
      ]);
      expect({for (final p in model.prompts) p.substring(0, p.indexOf('<|im_start|>user\n'))}, hasLength(1),
          reason: 'one system text for every turn');
      expect(result, texts.reduce(_journal.join));
    });

    test('a long thought and the parts of a split thought are written with the one text, and are guarded too', () async {
      final longWords = _numbers(200);
      final longThought = longWords.join(' '); // 1.2 * 200 + 5 = 245
      final first = _reply(longWords, 46);
      final second = _reply(longWords, 10);
      final model = FakeModel((p, i) => ok(i == 0 ? first : second));
      expect(await _engine(model).write(_plan([th(1, 0, longThought)])), second);
      expect(model.prompts, [
        buildStyleWritePrompt([longThought], _journal, format: _format),
        buildStyleWritePrompt([longThought], _journal, format: _format, strict: true),
      ]);
      for (final p in model.prompts) {
        expect(p, contains(_journal.systemPrompt));
        expect(p, isNot(contains(longThoughtRules)));
      }
    });

    test('the pieces of a long session are guarded each for itself and joined as before', () async {
      final a = _numbers(300);
      final b = _numbers(300, 2000);
      // Piece one is within the limit; piece two is over it and answered shorter the second time.
      final replies = [_reply(a, 10), _reply(b, 100), _reply(b, 5)];
      final model = FakeModel((p, i) => ok(replies[i]));
      final note = await _engine(model).write(_plan([th(1, 0, a.join(' ')), th(2, 1, b.join(' '))]));
      expect(model.prompts, [
        buildStyleWritePrompt([a.join(' ')], _journal, format: _format),
        buildStyleWritePrompt([b.join(' ')], _journal, format: _format),
        buildStyleWritePrompt([b.join(' ')], _journal, format: _format, strict: true),
      ]);
      expect(note, _journal.join(replies[0], replies[2]));
    });

    test('a style without the fields never asks twice, however long the valid reply', () async {
      for (final id in ['casual', 'bullets', 'professional']) {
        final style = noteStyleById(id);
        // Valid (at most 1.3 times the spoken words plus 30) and well over the journal's limit.
        final reply = id == 'bullets' ? '**T**\n\n- ${words.join(' ')} ${'filler ' * 38}' : _reply(words, 38);
        final model = FakeModel((p, _) => ok(reply));
        final note = await _engine(model).write(SessionPlan(
            existingSessionId: null, folder: 'Work', currentNote: null, thoughts: [th(1, 0, thought)], newThoughts: [th(1, 0, thought)], styleId: id));
        expect(note, reply.trim(), reason: id);
        expect(model.prompts, [buildStyleWritePrompt([thought], style, format: _format)], reason: id);
      }
      // Nor does the organised style under the structured or the checklist form.
      for (final profile in [_profile, _profile.withNoteStyle(NoteStyle.checklist)]) {
        final model = FakeModel((p, _) => ok(_reply(words, 38)));
        await _engine(model, profile: profile).write(SessionPlan(
            existingSessionId: null, folder: 'Work', currentNote: null, thoughts: [th(1, 0, thought)], newThoughts: [th(1, 0, thought)]));
        expect(model.prompts, hasLength(1), reason: '${profile.noteStyle}');
      }
    });
  });

  // Round 8, decision 2 (user review 2026-12-12: "Thoughts that couldn't be synthesised should be marked as
  // failed after a synthesis failure"): a lone journal thought of a few words is padded with invented
  // sentences by the model, so its plain reply is over the ceiling and the thought could never be written.
  // A piece that cannot be split gets one more try with the style's strict request.
  group('a dead end that was too long gets one more try with the strict request', () {
    final words = _numbers(7); // the ceiling of the profile: 1.3 * 7 + 30 = 39 words
    final thought = words.join(' ');
    String prompt({bool strict = false}) => buildStyleWritePrompt([thought], _journal, format: _format, strict: strict);
    const again = '; asking again with the strict request';

    test('a plain reply over the ceiling is asked again with the strict request, whose valid reply is the note', () async {
      final first = _reply(words, 50); // 58 words with the title
      final second = _reply(words, 5);
      final model = FakeModel((p, i) => ok(i == 0 ? first : second));
      final rejected = <String>[];
      expect(await _engine(model, rejected: rejected).write(_plan([th(1, 0, thought)])), second);
      expect(model.prompts, [prompt(), prompt(strict: true)]);
      expect(model.prompts[1], contains('\n\n${_journal.strictRequest}<|im_end|>'));
      expect(model.budgets, [structuredOutputBudget(7), structuredOutputBudget(7)]);
      expect(model.grammars, [null, null]);
      final start = chatPromptStart(_format, _journal.systemPrompt);
      expect(model.prompts.every((p) => p.startsWith(start)), isTrue, reason: 'one system text, one reading of it');
      expect(rejected, ['write [1] 58 words written from 7$again']);
    });

    test('a plain reply that reached the output limit is asked again the same way', () async {
      final second = _reply(words, 5);
      final model = FakeModel((p, i) => i == 0 ? (text: _reply(words, 30), hitOutputCap: true) : ok(second));
      final rejected = <String>[];
      expect(await _engine(model, rejected: rejected).write(_plan([th(1, 0, thought)])), second);
      expect(model.prompts, [prompt(), prompt(strict: true)]);
      expect(rejected, ['write [1] reached the output limit$again']);
    });

    test('a strict reply that is also too long ends the write: two rejections, no third call', () async {
      final model = FakeModel((p, i) => ok(i == 0 ? _reply(words, 50) : _reply(words, 40)));
      final rejected = <String>[];
      expect(await _engine(model, rejected: rejected).write(_plan([th(1, 0, thought)])), isNull);
      expect(model.prompts, [prompt(), prompt(strict: true)]);
      expect(rejected, ['write [1] 58 words written from 7$again', 'write [1] 48 words written from 7']);
    });

    test('a strict reply that hits the output limit or times out ends the write too', () async {
      for (final (name, second, reason) in <(String, FutureOr<SynthesisReply> Function(), String)>[
        ('output limit', () => (text: _reply(words, 3), hitOutputCap: true), 'write [1] reached the output limit'),
        ('timeout', () => throw TimeoutException('slow'), 'write [1] timed out'),
      ]) {
        final model = FakeModel((p, i) => i == 0 ? ok(_reply(words, 50)) : second());
        final rejected = <String>[];
        expect(await _engine(model, rejected: rejected).write(_plan([th(1, 0, thought)])), isNull, reason: name);
        expect(model.prompts, hasLength(2), reason: name);
        expect(rejected, ['write [1] 58 words written from 7$again', reason], reason: name);
      }
    });

    test('a strict reply that passes every check is the note even when the length guard would still call it long', () async {
      final second = _reply(words, 25); // 33 words: within the ceiling, over 1.2 * 7 + 5 for the guard
      expect(_journal.isTooLong(second, [thought]), isTrue);
      final model = FakeModel((p, i) => ok(i == 0 ? _reply(words, 50) : second));
      expect(await _engine(model).write(_plan([th(1, 0, thought)])), second);
      expect(model.prompts, [prompt(), prompt(strict: true)], reason: 'never a third turn');
    });

    test('a plain reply rejected for another reason is not asked again', () async {
      for (final (name, first) in <(String, FutureOr<SynthesisReply> Function())>[
        ('empty', () => ok('')),
        ('not in the form', () => ok('**Entry**\n\n- ${words.join(' ')}')),
        ('leaves the thought out', () => ok('**Entry**\n\nThe landlord rang.')),
        ('timed out', () => throw TimeoutException('slow')),
      ]) {
        final model = FakeModel((p, i) => i == 0 ? first() : ok(_reply(words, 2)));
        final rejected = <String>[];
        expect(await _engine(model, rejected: rejected).write(_plan([th(1, 0, thought)])), isNull, reason: name);
        expect(model.prompts, [prompt()], reason: name);
        expect(rejected, hasLength(1), reason: name);
        expect(rejected.single, isNot(contains(again)), reason: name);
      }
    });

    test('a style without a strict request, or written with the organised prompt, is not asked again', () async {
      final tooLong = '**T**\n\n${[...words, ...List.filled(50, 'filler')].join(' ')}';
      final casual = noteStyleById('casual');
      for (final (name, plan, profile) in <(String, SessionPlan, SynthesisModelProfile)>[
        (
          'casual',
          SessionPlan(existingSessionId: null, folder: 'Work', currentNote: null, thoughts: [th(1, 0, thought)], newThoughts: [th(1, 0, thought)], styleId: casual.id),
          _profile
        ),
        (
          'organised, structured form',
          SessionPlan(existingSessionId: null, folder: 'Work', currentNote: null, thoughts: [th(1, 0, thought)], newThoughts: [th(1, 0, thought)]),
          _profile
        ),
        (
          'organised, checklist form',
          SessionPlan(existingSessionId: null, folder: 'Work', currentNote: null, thoughts: [th(1, 0, thought)], newThoughts: [th(1, 0, thought)]),
          _profile.withNoteStyle(NoteStyle.checklist)
        ),
      ]) {
        final model = FakeModel((p, _) => ok(tooLong));
        final rejected = <String>[];
        expect(await _engine(model, rejected: rejected, profile: profile).write(plan), isNull, reason: name);
        expect(model.prompts, hasLength(1), reason: name);
        expect(rejected.single, isNot(contains(again)), reason: name);
      }
    });

    test('a piece of two thoughts whose plain reply is too long is halved as before, with no strict call on the whole piece', () async {
      final a = _numbers(7);
      final b = _numbers(7, 2000);
      final replyA = _reply(a, 2);
      final replyB = _reply(b, 2);
      // The pair: 14 words, a ceiling of 1.3 * 14 + 30 = 48 words; 65 words are too long.
      final model = FakeModel((p, i) => ok(switch (i) { 0 => _reply([...a, ...b], 50), 1 => replyA, _ => replyB }));
      final rejected = <String>[];
      expect(await _engine(model, rejected: rejected).write(_plan([th(1, 0, a.join(' ')), th(2, 1, b.join(' '))])),
          _journal.join(replyA, replyB));
      expect(model.prompts, [
        buildStyleWritePrompt([a.join(' '), b.join(' ')], _journal, format: _format),
        buildStyleWritePrompt([a.join(' ')], _journal, format: _format),
        buildStyleWritePrompt([b.join(' ')], _journal, format: _format),
      ]);
      expect(rejected, ['write [1, 2] 65 words written from 14']);
    });

    test('a half that is a lone thought gets its own strict try', () async {
      final a = _numbers(7);
      final b = _numbers(7, 2000);
      final replyA = _reply(a, 2);
      final replyB = _reply(b, 3);
      final model = FakeModel((p, i) => ok(switch (i) { 0 => _reply([...a, ...b], 50), 1 => _reply(a, 50), 2 => replyA, _ => replyB }));
      final rejected = <String>[];
      expect(await _engine(model, rejected: rejected).write(_plan([th(1, 0, a.join(' ')), th(2, 1, b.join(' '))])),
          _journal.join(replyA, replyB));
      expect(model.prompts, [
        buildStyleWritePrompt([a.join(' '), b.join(' ')], _journal, format: _format),
        buildStyleWritePrompt([a.join(' ')], _journal, format: _format),
        buildStyleWritePrompt([a.join(' ')], _journal, format: _format, strict: true),
        buildStyleWritePrompt([b.join(' ')], _journal, format: _format),
      ]);
      expect(rejected, ['write [1, 2] 65 words written from 14', 'write [1] 58 words written from 7$again']);
    });
  });

  group('a spoken correction left in the entry', () {
    final words = _numbers(40); // 40 spoken words: more than 53 words after the title is too long
    final thought = words.join(' ');
    String prompt({bool strict = false, bool slip = false}) =>
        buildStyleWritePrompt([thought], _journal, format: _format, strict: strict, slipStrict: slip);

    /// A valid entry of the 40 words that still holds "..., no, ...": 40 + [extra] + 5 words after the title.
    String slipReply(int extra) => '${_reply(words, extra)} I paid 12, no, 15.';

    test('a clean entry within the limit is the note after one turn', () async {
      final model = FakeModel((p, _) => ok(_reply(words, 6)));
      expect(await _engine(model).write(_plan([th(1, 0, thought)])), _reply(words, 6));
      expect(model.prompts, [prompt()]);
    });

    test('an entry with a slip, within the limit, is asked again once with the slip request, and a clean valid second reply is the note', () async {
      final first = slipReply(3); // 48 words after the title, not too long
      final second = _reply(words, 6);
      final model = FakeModel((p, i) => ok(i == 0 ? first : second));
      final rejected = <String>[];
      expect(await _engine(model, rejected: rejected).write(_plan([th(1, 0, thought)])), second);
      expect(model.prompts, [prompt(), prompt(slip: true)]);
      expect(model.budgets, [structuredOutputBudget(40), structuredOutputBudget(40)]);
      expect(model.grammars, [null, null]);
      final start = chatPromptStart(_format, _journal.systemPrompt);
      expect(model.prompts.every((p) => p.startsWith(start)), isTrue, reason: 'one system text, one reading of it');
      expect(rejected, isEmpty, reason: 'a slip never rejects on its own');
    });

    test('a second reply that is not clean, not valid, or too long keeps the first, without a rejection', () async {
      final first = slipReply(3);
      for (final (name, second) in <(String, FutureOr<SynthesisReply> Function())>[
        ('still has a slip', () => ok(_reply(words, 4).replaceFirst('filler', '12, no, 15'))),
        ('still has a slip, in another form', () => ok('${_reply(words, 4)} Scratch that, 15.')),
        ('too long', () => ok(_reply(words, 20))),
        ('leaves the thoughts out', () => ok('**Entry**\n\nThe landlord rang.')),
        ('not in the form', () => ok('**Entry**\n\n- ${words.join(' ')}')),
        ('empty', () => ok('')),
        ('hit the output cap', () => (text: _reply(words, 3), hitOutputCap: true)),
        ('timed out', () => throw TimeoutException('slow')),
      ]) {
        final model = FakeModel((p, i) => i == 0 ? ok(first) : second());
        final rejected = <String>[];
        expect(await _engine(model, rejected: rejected).write(_plan([th(1, 0, thought)])), first, reason: name);
        expect(model.prompts, [prompt(), prompt(slip: true)], reason: name);
        expect(rejected, isEmpty, reason: name);
      }
    });

    test('a clean second reply is taken even when it is not shorter than the first', () async {
      final first = slipReply(0); // 45 words
      final second = _reply(words, 12).replaceFirst('**Entry**', '**Another title**'); // 52 words
      final model = FakeModel((p, i) => ok(i == 0 ? first : second));
      expect(await _engine(model).write(_plan([th(1, 0, thought)])), second);
    });

    test('an entry that is too long is asked for with the length request first, and a slip then never gives a third turn', () async {
      final first = '${_reply(words, 20)} I paid 12, no, 15.'; // too long and a slip
      final second = _reply(words, 6).replaceFirst('filler', '12, no, 15'); // shorter and valid; the slip does not matter here
      final model = FakeModel((p, i) => ok(i == 0 ? first : second));
      expect(await _engine(model).write(_plan([th(1, 0, thought)])), second);
      expect(model.prompts, [prompt(), prompt(strict: true)], reason: 'too long has priority; at most one second try');
    });

    test('a too long entry whose second reply is no better keeps the first, and asks only once more', () async {
      final first = '${_reply(words, 20)} I paid 12, no, 15.';
      final model = FakeModel((p, i) => ok(i == 0 ? first : '**Entry**\n\nThe landlord rang.'));
      expect(await _engine(model).write(_plan([th(1, 0, thought)])), first);
      expect(model.prompts, [prompt(), prompt(strict: true)]);
    });

    test('a first reply that is rejected is not asked for again for its slip: the usual rules apply', () async {
      final model = FakeModel((p, i) => ok(i == 0 ? '**Entry**\n\nI paid 12, no, 15.' : _reply(words, 0)));
      final rejected = <String>[];
      expect(await _engine(model, rejected: rejected).write(_plan([th(1, 0, thought)])), isNull);
      expect(model.prompts, [prompt()]);
      expect(rejected, hasLength(1));
    });

    test('the pieces of a long session are asked about their slips each for itself and joined as before', () async {
      final a = _numbers(300);
      final b = _numbers(300, 2000);
      final replies = [_reply(a, 10), '${_reply(b, 10)} I paid 12, no, 15.', _reply(b, 5)];
      final model = FakeModel((p, i) => ok(replies[i]));
      final note = await _engine(model).write(_plan([th(1, 0, a.join(' ')), th(2, 1, b.join(' '))]));
      expect(model.prompts, [
        buildStyleWritePrompt([a.join(' ')], _journal, format: _format),
        buildStyleWritePrompt([b.join(' ')], _journal, format: _format),
        buildStyleWritePrompt([b.join(' ')], _journal, format: _format, slipStrict: true),
      ]);
      expect(note, _journal.join(replies[0], replies[2]));
    });

    test('a style without the slip request never asks twice, whatever the reply holds', () async {
      for (final id in ['casual', 'bullets', 'professional']) {
        final style = noteStyleById(id);
        final reply = id == 'bullets' ? '**T**\n\n- ${words.join(' ')} I paid 12, no, 15.' : slipReply(0);
        final model = FakeModel((p, _) => ok(reply));
        final note = await _engine(model).write(SessionPlan(
            existingSessionId: null, folder: 'Work', currentNote: null, thoughts: [th(1, 0, thought)], newThoughts: [th(1, 0, thought)], styleId: id));
        expect(note, reply.trim(), reason: id);
        expect(model.prompts, [buildStyleWritePrompt([thought], style, format: _format)], reason: id);
      }
      // Nor does the organised style under the structured form.
      final model = FakeModel((p, _) => ok(slipReply(0)));
      await _engine(model).write(SessionPlan(
          existingSessionId: null, folder: 'Work', currentNote: null, thoughts: [th(1, 0, thought)], newThoughts: [th(1, 0, thought)]));
      expect(model.prompts, hasLength(1));
    });
  });
}
