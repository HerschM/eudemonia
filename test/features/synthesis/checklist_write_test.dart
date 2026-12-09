import 'dart:async';

import 'package:eudaemonia/features/synthesis/domain/checklist_arrange.dart';
import 'package:eudaemonia/features/synthesis/domain/checklist_join.dart';
import 'package:eudaemonia/features/synthesis/domain/checklist_prompts.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/spoken_slip.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_engine.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_prompts.dart';
import 'package:flutter_test/flutter_test.dart';

import 'synthesis_engine_test.dart' show FakeModel, ok, th;

// The checklist form of the organised note (TASK-140): chosen per model profile, used by both shipped
// Qwen3 profiles since the user's decision of 2026-12-09. These tests run the engine with the Qwen3-4B
// profile set to NoteStyle.checklist (what it ships with) and, for the contrast, set back to
// NoteStyle.structured (what it shipped with before that decision). The
// model writes a title and plain points; the engine arranges the accepted reply into the note
// (`arrangeChecklistNote`) and joins pieces with `joinChecklistNotes`.

final SynthesisModelProfile _checklist = SynthesisModelProfile.qwen3_4b.withNoteStyle(NoteStyle.checklist);
// User decision 2026-12-09: the shipped 4B profile writes the checklist form, and files by subject. This
// was `SynthesisModelProfile.qwen3_4b` itself; it is the same profile with its old form and filing back.
final SynthesisModelProfile _structured =
    SynthesisModelProfile.qwen3_4b.withNoteStyle(NoteStyle.structured).withSubjectNotes(false);
const ChatFormat _format = ChatFormat.chatmlNoThink;

final NoteStyleSpec _organised = noteStyleById(defaultNoteStyleId);

/// [n] distinct numbers as words: a thought of [n] words that the every-thought checks can tell apart.
List<String> _numbers(int n) => [for (var i = 0; i < n; i++) '${1000 + i}'];

SessionPlan _plan(List<SynthesisThought> all, {String styleId = defaultNoteStyleId, List<SynthesisThought>? added, String? note}) =>
    SessionPlan(
      existingSessionId: note == null ? null : 's',
      folder: 'Work',
      currentNote: note,
      thoughts: all,
      newThoughts: added ?? all,
      styleId: styleId,
    );

SynthesisEngine _engine(FakeModel model, {SynthesisModelProfile? profile, List<String>? rejected}) =>
    SynthesisEngine(
      generate: model.call,
      profile: profile ?? _checklist,
      onRejected: rejected == null ? null : (kind, ids, reason) => rejected.add('$kind $ids $reason'),
    );

/// The prompt of a checklist turn of [texts] under the profile's chat format; [slip] ends it with the
/// strict request of the second try for a spoken correction left in the reply.
String _checklistPrompt(List<String> texts, {bool long = false, bool slip = false}) =>
    buildChecklistWritePrompt(texts, format: _format, longThoughtText: long, slipStrict: slip);

/// The numbered thoughts of a prompt, one text each.
List<String> _thoughtsOf(String prompt) =>
    [for (final m in RegExp(r'^\d+\. (.*)$', multiLine: true).allMatches(prompt.split('Thoughts:\n').last)) m[1]!];

/// Echoes the thoughts of a turn as a note: it keeps every fact, so every check passes.
SynthesisReply _echo(String prompt) => ok('**Title**\n\n${_thoughtsOf(prompt).map((l) => '- $l').join('\n')}');

/// Like [_echo] for a style whose note is paragraphs (the key points and the professional style keep bullets).
SynthesisReply _echoIn(String styleId, String prompt) => ['bullets', 'professional'].contains(styleId)
    ? _echo(prompt)
    : ok('**Title**\n\n${_thoughtsOf(prompt).join(' ')}');

void main() {
  group('the organised style under the checklist profile', () {
    test('short thoughts are asked with the checklist text, not the organised text', () async {
      final texts = ['Email Daniel the contract before Friday.', 'Book the van for the gig on the fourteenth.'];
      final model = FakeModel((p, _) => _echo(p));
      final rejected = <String>[];
      final note = await _engine(model, rejected: rejected).write(_plan([th(1, 0, texts[0]), th(2, 1, texts[1])]));
      expect(note, isNotNull);
      expect(model.prompts, [_checklistPrompt(texts)]);
      expect(model.prompts.single, contains(checklistWriteSystem));
      expect(model.prompts.single, isNot(contains(checklistLongWriteSystem)));
      expect(model.prompts.single, isNot(contains(_organised.systemPrompt)));
      // The output budget is the one of every structured turn; a note is free text.
      expect(model.budgets.single, structuredOutputBudget(15));
      expect(model.grammars.single, isNull);
      expect(rejected, isEmpty);
    });

    test('a thought of at least 150 words is asked with the long-thought checklist text on the first and only turn', () async {
      for (final (n, long) in [(149, false), (150, true), (275, true)]) {
        final thought = _numbers(n).join(' ');
        final model = FakeModel((p, _) => ok(thought));
        final rejected = <String>[];
        expect(await _engine(model, rejected: rejected).write(_plan([th(4, 0, thought)])), thought, reason: '$n words');
        expect(model.prompts, [_checklistPrompt([thought], long: long)], reason: '$n words');
        expect(model.prompts.single, contains(long ? checklistLongWriteSystem : checklistWriteSystem), reason: '$n words');
        expect(model.prompts.single, isNot(contains(long ? checklistWriteSystem : checklistLongWriteSystem)), reason: '$n words');
        expect(model.budgets.single, structuredOutputBudget(n), reason: '$n words');
        expect(rejected, isEmpty, reason: '$n words');
      }
    });

    test('one long thought among short ones makes the whole turn use the long-thought text', () async {
      final long = _numbers(200).join(' ');
      final texts = ['Call Marta on Saturday.', long];
      final model = FakeModel((p, _) => _echo(p));
      expect(await _engine(model).write(_plan([th(1, 0, texts[0]), th(2, 1, texts[1])])), isNotNull);
      expect(model.prompts, [_checklistPrompt(texts, long: true)]);
    });

    test('a thought over the write limit is split and every part is asked with the long-thought text', () async {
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
        _checklistPrompt([texts[0]]),
        for (final part in parts) _checklistPrompt([part], long: true),
        _checklistPrompt([texts[4]]),
      ]);
      expect([for (final p in model.prompts) p.contains(checklistLongWriteSystem)], [false, true, true, true, false]);
      // The replies are paragraphs without a title: nothing is arranged, and the pieces join as paragraphs.
      expect(result, texts.join('\n\n'));
      expect(result, texts.reduce(joinChecklistNotes));
    });
  });

  group('the reply of the checklist form is arranged into the note', () {
    const shorts = [
      'I saw the flat on Park Street and liked it a lot.',
      'The rent is eighteen hundred a month.',
      'I need to call Marta on Saturday.',
    ];
    final all = [for (var i = 0; i < shorts.length; i++) th(i + 1, i, shorts[i])];

    test('a reply of points becomes the title, an opening line, the points and the things to do as boxes', () async {
      final model = FakeModel((p, _) => ok(
          '**Flat on Park Street**\n\n- I saw the flat on Park Street and liked it a lot.\n- The rent is 1,800 a month.\n- Call Marta on Saturday.'));
      final rejected = <String>[];
      expect(await _engine(model, rejected: rejected).write(_plan(all)),
          '**Flat on Park Street**\n'
          '\n'
          'I saw the flat on Park Street and liked it a lot.\n'
          '\n'
          '- The rent is 1,800 a month.\n'
          '\n'
          '**To do**\n'
          '- [ ] Call Marta on Saturday.');
      expect(model.prompts, hasLength(1));
      expect(rejected, isEmpty);
    });

    test('the arranged text is the note, and the checks ran on the reply as the model wrote it', () async {
      // "I need to" is not in the note once arranged, but the checks saw the model's own words.
      // (The first point has five words: a shorter one is no opening line since the eleventh version, owner's review 2026-12-09.)
      final reply = '**Calls**\n\n- I went out for a walk.\n- I need to call Marta on Saturday.\n- I need to measure the car.';
      final model = FakeModel((p, _) => ok(reply));
      final note = await _engine(model).write(_plan([
        th(1, 0, 'I went out for a walk.'),
        th(2, 1, 'I need to call Marta on Saturday.'),
        th(3, 2, 'I need to measure the car.'),
      ]));
      expect(note, '**Calls**\n\nI went out for a walk.\n\n**To do**\n- [ ] Call Marta on Saturday.\n- [ ] Measure the car.');
      expect(note, arrangeChecklistNote(reply, ['I went out for a walk.', 'I need to call Marta on Saturday.', 'I need to measure the car.']));
    });

    test('a currency sign the speaker never said is taken off the note', () async {
      final model = FakeModel((p, _) => ok('**Quote**\n\n- The quote for the roof is £900 plus the deposit.'));
      expect(await _engine(model).write(_plan([th(1, 0, 'The quote for the roof is nine hundred plus the deposit.')])),
          '**Quote**\n\nThe quote for the roof is 900 plus the deposit.');
    });

    test('a reply of paragraphs, from the long-thought text, is the note as written', () async {
      final sentences = [for (var k = 0; k < 20; k++) 'Sentence $k has a few more words in it now.'];
      final thought = sentences.join(' ');
      final reply = '**A long story**\n\n${sentences.take(10).join(' ')}\n\n${sentences.skip(10).join(' ')}';
      final model = FakeModel((p, _) => ok(reply));
      final rejected = <String>[];
      final note = await _engine(model, rejected: rejected).write(_plan([th(1, 0, thought)]));
      expect(note, reply);
      expect(model.prompts, [_checklistPrompt([thought], long: true)]);
      expect(rejected, isEmpty);
    });

    test('a reply of paragraphs to a short turn is the note as written too: nothing in it is arranged', () async {
      const reply = '**Flat**\n\nI saw the flat on Park Street and liked it a lot. I need to call Marta.';
      final model = FakeModel((p, _) => ok(reply));
      expect(await _engine(model).write(_plan([th(1, 0, 'I saw the flat on Park Street and liked it a lot.'), th(2, 1, 'I need to call Marta.')])), reply);
    });

    test('a heading other than the title is rejected, with the reason named, and the halves are written instead', () async {
      final model = FakeModel((p, i) => i == 0
          ? ok('**Flat**\n\n**Costs**\n- ${shorts[0]}\n- ${shorts[1]}\n- ${shorts[2]}')
          : ok('**Part**\n\n${[for (final t in _thoughtsOf(p)) '- $t'].join('\n')}'));
      final rejected = <String>[];
      final note = await _engine(model, rejected: rejected).write(_plan(all));
      expect(rejected, ['write [1, 2, 3] a heading in a checklist note']);
      expect(model.prompts, [
        _checklistPrompt(shorts),
        _checklistPrompt(shorts.sublist(0, 2)),
        _checklistPrompt(shorts.sublist(2)),
      ]);
      expect(note, isNotNull);
      expect(note, isNot(contains('Costs')));
    });

    test('a heading is rejected for one thought too: the write fails after one call', () async {
      final model = FakeModel((p, _) => ok('**Flat**\n\n## Costs\n- ${shorts[0]}'));
      final rejected = <String>[];
      expect(await _engine(model, rejected: rejected).write(_plan([all[0]])), isNull);
      expect(model.prompts, hasLength(1));
      expect(rejected, ['write [1] a heading in a checklist note']);
    });

    test('a turn with the long-thought text is not judged for headings: its reply is arranged as it is', () async {
      final thought = _numbers(275).join(' ');
      final model = FakeModel((p, _) => ok('**T**\n\n**Heading**\n- $thought'));
      final rejected = <String>[];
      final note = await _engine(model, rejected: rejected).write(_plan([th(4, 0, thought)]));
      expect(model.prompts, [_checklistPrompt([thought], long: true)]);
      expect(rejected, isEmpty);
      expect(note, '**T**\n\n**Heading**\n- $thought');
    });

    test('two pieces of a session over the write limit are joined into one note with one To do section', () async {
      final first = _numbers(400).join(' ');
      final second = [for (var i = 0; i < 400; i++) '${2000 + i}'].join(' ');
      final replies = [
        '**Part one**\n\n- $first\n- I need to call Marta on Saturday.',
        '**Part two**\n\n- $second\n- I need to ring Sam about the van.',
      ];
      final model = FakeModel((p, i) => ok(replies[i]));
      final rejected = <String>[];
      final note = await _engine(model, rejected: rejected).write(_plan([th(1, 0, first), th(2, 1, second)]));
      expect(model.prompts, hasLength(2));
      expect(note, '**Part one**\n\n$first\n\n- $second\n\n**To do**\n- [ ] Call Marta on Saturday.\n- [ ] Ring Sam about the van.');
      expect('**To do**'.allMatches(note!), hasLength(1));
      expect(rejected, isEmpty);
    });

    test('the halves of a rejected turn are joined with one To do section as well', () async {
      final texts = [
        'I saw the flat on Park Street yesterday and liked it a lot.',
        'I need to call Marta about the dentist appointment on Saturday.',
        'The rent is eighteen hundred a month and parking costs fifty extra.',
        'I need to ring Sam about borrowing the van for the gig.',
      ];
      // The reply to all four leaves three of them out; the replies to the halves are valid.
      final model = FakeModel((p, i) => i == 0
          ? ok('**Flat**\n\n- ${texts[0]}')
          : ok('**Half**\n\n${[for (final t in _thoughtsOf(p)) '- $t'].join('\n')}'));
      final note = await _engine(model).write(_plan([for (var i = 0; i < 4; i++) th(i + 1, i, texts[i])]));
      expect(model.prompts, [
        _checklistPrompt(texts),
        _checklistPrompt(texts.sublist(0, 2)),
        _checklistPrompt(texts.sublist(2)),
      ]);
      expect(
          note,
          '**Half**\n'
          '\n'
          '${texts[0]}\n'
          '\n'
          '- The rent is eighteen hundred a month and parking costs fifty extra.\n'
          '\n'
          '**To do**\n'
          '- [ ] Call Marta about the dentist appointment on Saturday.\n'
          '- [ ] Ring Sam about borrowing the van for the gig.');
    });

    test('new thoughts written for a note over the write limit are joined to it with one To do section', () async {
      const note = '**Flat**\n\nI saw the flat.\n\n- The rent is 1,800 a month.\n\n**To do**\n- [x] Call Marta on Saturday.';
      final old = _numbers(600).join(' ');
      final model = FakeModel((p, _) => ok('**More**\n\n- The landlord rang.\n- I need to ring Sam about the van.'));
      final all = [th(1, 0, old), th(2, 1, 'The landlord rang. I need to ring Sam about the van.')];
      final written = await _engine(model).write(_plan(all, added: [all[1]], note: note));
      expect(model.prompts, [_checklistPrompt([all[1].text])]);
      expect(written,
          '**Flat**\n\nI saw the flat.\n\n- The rent is 1,800 a month.\n- The landlord rang.\n\n**To do**\n- [x] Call Marta on Saturday.\n- [ ] Ring Sam about the van.');
    });

    test('the other forms still join their pieces as before: the organised join, and the style\'s own', () async {
      final texts = [_numbers(400).join(' '), [for (var i = 0; i < 400; i++) '${2000 + i}'].join(' ')];
      final structured = FakeModel((p, i) => ok('**Part ${i + 1}**\n\n- ${texts[i]}'));
      final note = await _engine(structured, profile: _structured).write(_plan([th(1, 0, texts[0]), th(2, 1, texts[1])]));
      expect(note, '**Part 1**\n\n- ${texts[0]}\n\n**Part 2**\n\n- ${texts[1]}');
    });
  });

  group('a spoken correction left in the reply gets one strict second try', () {
    // The same thoughts as above; a reply that is valid in every other way.
    const shorts = [
      'I saw the flat on Park Street and liked it a lot.',
      'The rent is eighteen hundred a month.',
      'I need to call Marta on Saturday.',
    ];
    final all = [for (var i = 0; i < shorts.length; i++) th(i + 1, i, shorts[i])];
    const clean =
        '**Flat on Park Street**\n\n- I saw the flat on Park Street and liked it a lot.\n- The rent is 1,800 a month.\n- Call Marta on Saturday.';
    const slipped =
        '**Flat on Park Street**\n\n- I saw the flat on Park Street and liked it a lot.\n- The rent is 1,500, no, 1,800 a month.\n- Call Marta on Saturday.';
    final slippedPrompts = [_checklistPrompt(shorts), _checklistPrompt(shorts, slip: true)];

    test('a reply without a slip is the note after one turn', () async {
      final model = FakeModel((p, _) => ok(clean));
      final rejected = <String>[];
      expect(await _engine(model, rejected: rejected).write(_plan(all)), arrangeChecklistNote(clean, shorts));
      expect(model.prompts, [_checklistPrompt(shorts)]);
      expect(rejected, isEmpty);
    });

    test('a reply with a slip is asked again once with the strict request, and a clean valid second reply is arranged as the note', () async {
      final model = FakeModel((p, i) => ok(i == 0 ? slipped : clean));
      final rejected = <String>[];
      final note = await _engine(model, rejected: rejected).write(_plan(all));
      expect(note,
          '**Flat on Park Street**\n'
          '\n'
          'I saw the flat on Park Street and liked it a lot.\n'
          '\n'
          '- The rent is 1,800 a month.\n'
          '\n'
          '**To do**\n'
          '- [ ] Call Marta on Saturday.');
      expect(note, arrangeChecklistNote(clean, shorts));
      expect(model.prompts, slippedPrompts);
      expect(model.prompts.last, contains(checklistSlipStrictRequest));
      expect(model.budgets, [structuredOutputBudget(26), structuredOutputBudget(26)]);
      expect(model.grammars, [null, null]);
      // Both prompts begin with the one system text: the model's reading of it is reused.
      final start = chatPromptStart(_format, checklistWriteSystem);
      expect(model.prompts.every((p) => p.startsWith(start)), isTrue);
      expect(rejected, isEmpty, reason: 'a slip never rejects on its own');
    });

    test('the slip is looked for in the reply as the model wrote it, before it is arranged', () async {
      // Arranged, this point is a box ("- [ ] Sorry, ...") and no longer shows the slip; the reply had it.
      const texts = ['I went out.', 'Sorry, the 19th. Call Marta on Saturday.'];
      const reply = '**Calls**\n\n- I went out.\n- Sorry, the 19th. Call Marta on Saturday.';
      const second = '**Calls**\n\n- I went out.\n- Call Marta on Saturday, the 19th.';
      expect(hasSlip(reply), isTrue);
      expect(hasSlip(arrangeChecklistNote(reply, texts)), isFalse, reason: 'the premise: the arranged note shows no slip');
      final model = FakeModel((p, i) => ok(i == 0 ? reply : second));
      final note = await _engine(model).write(_plan([th(1, 0, texts[0]), th(2, 1, texts[1])]));
      expect(model.prompts, [_checklistPrompt(texts), _checklistPrompt(texts, slip: true)]);
      expect(note, arrangeChecklistNote(second, texts));
    });

    test('a second reply that still has a slip, is rejected by a check, or does not come keeps the first, arranged, without a rejection', () async {
      for (final (name, second) in <(String, FutureOr<SynthesisReply> Function())>[
        ('still has a slip', () => ok(slipped.replaceFirst('1,500, no, 1,800', '1,800, sorry, 1,800'))),
        ('has a heading', () => ok(clean.replaceFirst('- I saw', '**Costs**\n- I saw'))),
        ('leaves the thoughts out', () => ok('**Flat**\n\n- Something else entirely.')),
        ('empty', () => ok('')),
        ('hit the output cap', () => (text: clean, hitOutputCap: true)),
        ('timed out', () => throw TimeoutException('slow')),
      ]) {
        final model = FakeModel((p, i) => i == 0 ? ok(slipped) : second());
        final rejected = <String>[];
        final note = await _engine(model, rejected: rejected).write(_plan(all));
        expect(note, arrangeChecklistNote(slipped, shorts), reason: name);
        expect(model.prompts, slippedPrompts, reason: name);
        expect(rejected, isEmpty, reason: name);
      }
    });

    test('a long thought, written with the paragraph text, gets the same second try with the same strict request', () async {
      final thought = _numbers(275).join(' ');
      final first = '**Long**\n\n$thought 12, no, 15.';
      final model = FakeModel((p, i) => ok(i == 0 ? first : thought));
      final rejected = <String>[];
      expect(await _engine(model, rejected: rejected).write(_plan([th(4, 0, thought)])), thought);
      expect(model.prompts, [_checklistPrompt([thought], long: true), _checklistPrompt([thought], long: true, slip: true)]);
      for (final p in model.prompts) {
        expect(p, contains(checklistLongWriteSystem));
        expect(p, isNot(contains(checklistWriteSystem)));
      }
      expect(model.prompts.last, contains(checklistSlipStrictRequest));
      expect(rejected, isEmpty);

      // A second reply that still has the slip keeps the first, and there is no third turn.
      final stubborn = FakeModel((p, i) => ok(i == 0 ? first : '$thought 12, no, 16.'));
      expect(await _engine(stubborn).write(_plan([th(4, 0, thought)])), first);
      expect(stubborn.prompts, hasLength(2));
    });

    test('a rejected first reply is not asked for again for its slip: the usual rules apply', () async {
      final withHeading = slipped.replaceFirst('- I saw', '**Costs**\n- I saw');
      final model = FakeModel((p, i) => i == 0 ? ok(withHeading) : _echo(p));
      final rejected = <String>[];
      final note = await _engine(model, rejected: rejected).write(_plan(all));
      expect(note, isNotNull);
      expect(model.prompts, [
        _checklistPrompt(shorts),
        _checklistPrompt(shorts.sublist(0, 2)),
        _checklistPrompt(shorts.sublist(2)),
      ]);
      expect(rejected, ['write [1, 2, 3] a heading in a checklist note']);
    });

    test('the second try of one piece of a long session is its own: the other piece is asked once', () async {
      final first = _numbers(400).join(' ');
      final second = [for (var i = 0; i < 400; i++) '${2000 + i}'].join(' ');
      final replies = ['**Part one**\n\n- $first', '**Part two**\n\n- $second 12, no, 15.', '**Part two**\n\n- $second'];
      final model = FakeModel((p, i) => ok(replies[i]));
      final note = await _engine(model).write(_plan([th(1, 0, first), th(2, 1, second)]));
      expect(model.prompts, [
        _checklistPrompt([first], long: true),
        _checklistPrompt([second], long: true),
        _checklistPrompt([second], long: true, slip: true),
      ]);
      expect(note, joinChecklistNotes(arrangeChecklistNote(replies[0], [first]), arrangeChecklistNote(replies[2], [second])));
      expect(note, isNot(contains('no,')), reason: 'the second try of the second piece is the one joined');
    });

    test('the organised style under the structured profile is never asked again for a slip', () async {
      final model = FakeModel((p, _) => ok(slipped));
      await _engine(model, profile: _structured).write(_plan(all));
      expect(model.prompts, [buildStyleWritePrompt(shorts, _organised, format: _format)]);
    });
  });

  group('a rejected reply under the checklist profile', () {
    // Four short thoughts of at least four distinctive words each; a reply that keeps three of them.
    final shorts = [
      'Email Daniel the contract before Friday.',
      'Book the van for the gig on the fourteenth.',
      'Buy stamps and post the heavy parcel.',
      'Ask Marta about the dentist appointment.',
    ];
    final all = [for (var i = 0; i < shorts.length; i++) th(i + 1, i, shorts[i])];

    test('on a short session is not retried with another text: the halves are written, each with the checklist text', () async {
      final model = FakeModel((p, i) => i == 0 ? ok('**Title**\n\n- Email Daniel the contract before Friday.') : _echo(p));
      final rejected = <String>[];
      final note = await _engine(model, rejected: rejected).write(_plan(all));
      expect(note, isNotNull);
      expect(model.prompts, [
        _checklistPrompt(shorts),
        _checklistPrompt(shorts.sublist(0, 2)),
        _checklistPrompt(shorts.sublist(2)),
      ]);
      expect([for (final p in model.prompts) p.contains(checklistWriteSystem)], [true, true, true]);
      expect(rejected, hasLength(1));
      expect(rejected.single, startsWith('write [1, 2, 3, 4] the note leaves out thought(s)'));
      expect(rejected.single, isNot(contains('retrying')));
    });

    test('of one short thought fails the write, reported once, after one call', () async {
      final model = FakeModel((p, _) => ok('**Title**\n\n- Something else entirely.'));
      final rejected = <String>[];
      expect(await _engine(model, rejected: rejected).write(_plan([all[0]])), isNull);
      expect(model.prompts, [_checklistPrompt([shorts[0]])]);
      expect(rejected, ['write [1] the note leaves out thought(s) [1]']);
    });

    test('of one long thought is not retried with the long-thought text: it had that text from the first try', () async {
      final thought = _numbers(275).join(' ');
      final model = FakeModel((p, _) => ok(_numbers(10).join(' ')));
      final rejected = <String>[];
      expect(await _engine(model, rejected: rejected).write(_plan([th(4, 0, thought)])), isNull);
      expect(model.prompts, [_checklistPrompt([thought], long: true)]);
      expect(rejected, ['write [4] 10 words written from 275']);

      // The same thought under the structured profile is still retried once with its long text.
      final control = FakeModel((p, _) => ok(_numbers(10).join(' ')));
      final controlRejected = <String>[];
      expect(await _engine(control, profile: _structured, rejected: controlRejected).write(_plan([th(4, 0, thought)])), isNull);
      expect(control.prompts, [
        buildStyleWritePrompt([thought], _organised, format: _format),
        buildStyleWritePrompt([thought], _organised, format: _format, longThoughtText: true),
      ]);
      expect(controlRejected.first, endsWith('retrying with the long-thought rules'));
    });

    test('of a short and a long thought: each half decides long or short for itself', () async {
      final long = _numbers(200).join(' ');
      final texts = ['Call Marta about the dentist appointment.', long];
      // The turn of both is rejected for leaving the long thought out; its halves are valid.
      final model = FakeModel((p, i) => i == 0 ? ok('**Title**\n\n- Call Marta about the dentist appointment.') : _echo(p));
      final rejected = <String>[];
      final note = await _engine(model, rejected: rejected).write(_plan([th(1, 0, texts[0]), th(2, 1, texts[1])]));
      expect(note, isNotNull);
      expect(model.prompts, [
        _checklistPrompt(texts, long: true),
        _checklistPrompt([texts[0]]),
        _checklistPrompt([texts[1]], long: true),
      ]);
      expect(rejected, hasLength(1));
      expect(rejected.single, isNot(contains('retrying')));
    });
  });

  group('everything else under the checklist profile is written as without it', () {
    test('a session in another style is asked exactly as under the structured profile', () async {
      final sentences = [for (var k = 0; k < 120; k++) 'Sentence $k has a few more words in it now.'];
      final longThought = _numbers(275).join(' ');
      final shorts = [th(1, 0, 'Email Daniel the contract before Friday.'), th(2, 1, 'Book the van for the gig on the fourteenth.')];
      // A style, the thoughts, and whether the first reply is one that leaves the thoughts out.
      final scenarios = <(String, List<SynthesisThought>, bool)>[
        ('journal', shorts, false),
        ('journal', shorts, true),
        // A long thought: its plain first reply is too short, so it is retried once with the long-thought text
        // (the Journal style has one text only since `b-journal`, 2026-12-07: it is asked once).
        ('journal', [th(3, 0, longThought)], false),
        ('bullets', [th(4, 0, longThought)], false),
        // A thought over the write limit: its parts get the long-thought text.
        ('casual', [th(5, 0, 'First short thought.'), th(6, 1, sentences.join(' '))], false),
        ('professional', [shorts.first], false),
        ('concise', [shorts.first], false),
        ('actionable', [shorts.first], false),
      ];
      for (final (i, (styleId, thoughts, rejectFirst)) in scenarios.indexed) {
        SynthesisReply reply(String prompt, int call) {
          final plainLongTurn = prompt.split(RegExp(r'\s+')).length > 150 && !prompt.contains(longThoughtRules);
          return (rejectFirst && call == 0) || plainLongTurn ? ok('**T**\n\nShort.') : _echoIn(styleId, prompt);
        }

        final withChecklist = FakeModel(reply);
        final withStructured = FakeModel(reply);
        final rejectedChecklist = <String>[];
        final rejectedStructured = <String>[];
        final a = await _engine(withChecklist, rejected: rejectedChecklist).write(_plan(thoughts, styleId: styleId));
        final b = await _engine(withStructured, profile: _structured, rejected: rejectedStructured)
            .write(_plan(thoughts, styleId: styleId));
        final reason = 'scenario $i: $styleId';
        expect(withChecklist.prompts, withStructured.prompts, reason: reason);
        expect(withChecklist.budgets, withStructured.budgets, reason: reason);
        expect(a, b, reason: reason);
        expect(rejectedChecklist, rejectedStructured, reason: reason);
        expect(withChecklist.prompts, isNotEmpty, reason: reason);
        for (final p in withChecklist.prompts) {
          expect(p, isNot(contains(checklistWriteSystem)), reason: reason);
          expect(p, isNot(contains(checklistLongWriteSystem)), reason: reason);
        }
      }
    });

    test('a long thought in another style is still retried once with the style\'s long-thought text', () async {
      // The Casual style: the Journal style has no long-thought text of its own since the user's
      // decision 2026-12-07 (`b-journal`), so it is written with its one text and not retried.
      final casual = noteStyleById('casual');
      final thought = _numbers(275).join(' ');
      final model = FakeModel((p, i) => i == 0 ? ok(_numbers(10).join(' ')) : ok(thought));
      expect(await _engine(model).write(_plan([th(4, 0, thought)], styleId: 'casual')), thought);
      expect(model.prompts, [
        buildStyleWritePrompt([thought], casual, format: _format),
        buildStyleWritePrompt([thought], casual, format: _format, longThoughtText: true),
      ]);
    });

    test('a note edited by hand gets its new thoughts written in the organised style, so with the checklist text', () async {
      final all = [th(1, 0, 'plan the release'), th(2, 5, 'move the release to Monday')];
      final plan = _plan(all, styleId: manualStyleId, added: [all[1]], note: '**My plan**\n\nI wrote this myself.');
      final reply = ok('**New bits**\n\n- I need to move the release to Monday.');

      final model = FakeModel((p, _) => reply);
      final note = await _engine(model).write(plan);
      expect(model.prompts, [_checklistPrompt(['move the release to Monday'])]);
      expect(model.prompts.single, contains(checklistWriteSystem));
      // The reply is arranged before it is appended (user decision 2026-12-07, `b-shape`: a thing to do
      // is a box under To do); the append itself is the one of a note edited by hand.
      expect(note,
          '**My plan**\n\nI wrote this myself.\n\n**Added later**\n\n**To do**\n- [ ] Move the release to Monday.');

      // Under the structured profile the same append is asked with the organised text, and not arranged.
      final control = FakeModel((p, _) => reply);
      expect(await _engine(control, profile: _structured).write(plan),
          '**My plan**\n\nI wrote this myself.\n\n**Added later**\n\n- I need to move the release to Monday.');
      expect(control.prompts, [buildStyleWritePrompt(['move the release to Monday'], _organised, format: _format)]);
      expect(control.prompts.single, contains(_organised.systemPrompt));
    });

    test('a note edited by hand keeps the every-thought check under the checklist profile', () async {
      final rejected = <String>[];
      final model = FakeModel((p, _) => ok('**New**\n\n- Something else entirely.'));
      final all = [th(1, 0, 'plan'), th(2, 5, 'Call the dentist tomorrow morning about the broken crown.')];
      final note = await _engine(model, rejected: rejected)
          .write(_plan(all, styleId: manualStyleId, added: [all[1]], note: 'Mine.'));
      expect(note, isNull);
      expect(rejected, ['write [2] the note leaves out thought(s) [1]']);
    });

    test('the structured and the clean-up profiles still write the organised style as before', () async {
      final texts = ['Email Daniel the contract before Friday.'];
      final structured = FakeModel((p, _) => _echo(p));
      await _engine(structured, profile: _structured).write(_plan([th(1, 0, texts[0])]));
      expect(structured.prompts, [buildStyleWritePrompt(texts, _organised, format: _format)]);
      expect(structured.budgets, [structuredOutputBudget(6)]);

      final cleanUp = FakeModel((p, _) => ok('Email Daniel the contract before Friday.'));
      await _engine(cleanUp, profile: SynthesisModelProfile.qwen25_1_5b).write(_plan([th(1, 0, texts[0])]));
      expect(cleanUp.prompts, [buildWritePrompt(texts)]);
      expect(cleanUp.budgets, [writeOutputBudget(6)]);
    });
  });

  group('the profile', () {
    // User decision 2026-12-09 (second review of 40 sessions: "you can proceed with finishing whatever
    // is pending") switches the checklist form on for both Qwen3 models (2026-12-07 `b-shape`,
    // `c-small`); this asserted `structured` for both.
    test('the Qwen3 profiles write the checklist; the Qwen2.5 profile keeps its note style', () {
      expect(SynthesisModelProfile.qwen3_4b.noteStyle, NoteStyle.checklist);
      expect(SynthesisModelProfile.qwen3_1_7b.noteStyle, NoteStyle.checklist);
      expect(SynthesisModelProfile.qwen25_1_5b.noteStyle, NoteStyle.cleanUp);
      expect(NoteStyle.values, [NoteStyle.cleanUp, NoteStyle.structured, NoteStyle.checklist]);
    });

    test('withNoteStyle changes the note style and keeps every other field, the subject ones included', () {
      const original = SynthesisModelProfile(
        modelFileName: 'other.gguf',
        chatFormat: ChatFormat.llama3,
        noteStyle: NoteStyle.cleanUp,
        organiseBatchSize: 3,
        writeWordLimit: 321,
        minOutputRatio: 0.11,
        maxOutputRatio: 2.2,
        subjectNotes: true,
        recentSubjectCandidates: 7,
        sharedWordSubjectCandidates: 9,
      );
      for (final style in NoteStyle.values) {
        final changed = original.withNoteStyle(style);
        expect(changed.noteStyle, style);
        expect(changed.modelFileName, 'other.gguf');
        expect(changed.chatFormat, ChatFormat.llama3);
        expect(changed.organiseBatchSize, 3);
        expect(changed.writeWordLimit, 321);
        expect(changed.minOutputRatio, 0.11);
        expect(changed.maxOutputRatio, 2.2);
        expect(changed.subjectNotes, isTrue);
        expect(changed.recentSubjectCandidates, 7);
        expect(changed.sharedWordSubjectCandidates, 9);
      }
      // The profile itself is not touched, and the other switch keeps the note style.
      expect(original.noteStyle, NoteStyle.cleanUp);
      final both = SynthesisModelProfile.qwen3_4b.withNoteStyle(NoteStyle.checklist).withSubjectNotes(true);
      expect(both.noteStyle, NoteStyle.checklist);
      expect(both.subjectNotes, isTrue);
      // User decision 2026-12-09: the 4B files by subject now (this asserted false); the 1.7B does not.
      expect(SynthesisModelProfile.qwen3_4b.withNoteStyle(NoteStyle.checklist).subjectNotes, isTrue);
      expect(SynthesisModelProfile.qwen3_1_7b.withNoteStyle(NoteStyle.checklist).subjectNotes, isFalse);
    });
  });
}
