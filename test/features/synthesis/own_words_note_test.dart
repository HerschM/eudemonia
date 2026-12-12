import 'dart:async';

import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_engine.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:eudaemonia/features/synthesis/presentation/style_rewriter_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

// Round 8, answer r8-01 of the user (2026-12-12): when the model cannot write a thought, the thought
// becomes a note in its own words (`ownWordsStyleId`). These tests are about the style itself and the
// engine's `rejectedTitle`; the run is in synthesis_runner_test.dart and the screen in
// own_words_screen_test.dart.

final _t0 = DateTime(2026, 12, 12, 9);

SynthesisThought _th(int id, String text) => SynthesisThought(id: id, text: text, time: _t0.add(Duration(minutes: id)));

SynthesisReply _ok(String text) => (text: text, hitOutputCap: false);

String _filler(int n) => List.filled(n, 'filler').join(' ');

SynthesisCluster _cluster(String style) => SynthesisCluster(
      clusterId: 'c',
      sequenceNumber: '#S-01',
      folder: 'Work',
      synthesizedContent: 'x',
      sessionStart: _t0,
      sessionEnd: _t0,
      sessionDuration: Duration.zero,
      originNotes: const [],
      appliedStyleId: style,
    );

/// A model that answers with [replies] in turn, the last one for every further turn.
class _Model {
  final List<String> prompts = [];
  final List<SynthesisReply> replies;
  _Model(this.replies);

  Future<SynthesisReply> call(String prompt, int maxTokens, {String? grammar}) async {
    final i = prompts.length;
    prompts.add(prompt);
    return replies[i < replies.length ? i : replies.length - 1];
  }
}

const _structured = SynthesisModelProfile(
  modelFileName: 'x.gguf',
  chatFormat: ChatFormat.chatml,
  noteStyle: NoteStyle.structured,
  organiseBatchSize: 5,
  writeWordLimit: 700,
  minOutputRatio: 0.5,
  maxOutputRatio: 1.3,
);

SessionPlan _plan(List<SynthesisThought> all, {String style = 'journal'}) => SessionPlan(
      existingSessionId: null,
      folder: 'Work',
      currentNote: null,
      thoughts: all,
      newThoughts: all,
      styleId: style,
    );

void main() {
  group('the style In your own words', () {
    test('has its own id and label, and every part of the app that names a style knows it', () {
      expect(ownWordsStyleId, 'own_words');
      expect(ownWordsLabel, 'In your own words');
      expect(noteStyleLabel(ownWordsStyleId), 'In your own words');
      expect(noteStyleLabel(originalWordsStyleId), 'Original words', reason: 'unchanged');
    });

    test('is made from the thoughts exactly like Original words, with no model', () {
      for (final texts in [
        ['Call the plumber.'],
        ['Call the plumber.', 'Ask about Thursday.'],
        <String>[],
      ]) {
        for (final current in ['**Plumber visit**\n\nold text', 'no title here', '']) {
          expect(
            noteWithoutModel(ownWordsStyleId, currentNote: current, thoughtTexts: texts),
            noteWithoutModel(originalWordsStyleId, currentNote: current, thoughtTexts: texts),
            reason: '$current / $texts',
          );
        }
      }
      expect(
        noteWithoutModel(ownWordsStyleId, currentNote: '**Plumber visit**', thoughtTexts: ['Call the plumber.']),
        '**Plumber visit**\n\nCall the plumber.',
      );
      expect(noteWithoutModel('journal', currentNote: '**T**', thoughtTexts: ['a']), isNull);
      expect(noteWithoutModel(manualStyleId, currentNote: '**T**', thoughtTexts: ['a']), isNull);
    });

    test('styleNeedsNoModel is true for Original words and In your own words only', () {
      expect(styleNeedsNoModel(originalWordsStyleId), isTrue);
      expect(styleNeedsNoModel(ownWordsStyleId), isTrue);
      for (final id in [...noteStyles.map((s) => s.id), manualStyleId]) {
        expect(styleNeedsNoModel(id), isFalse, reason: id);
      }
    });

    test('a note in it needs no model but is not Original words, and is not edited by hand', () {
      final own = _cluster(ownWordsStyleId);
      expect(own.isOwnWords, isTrue);
      expect(own.needsNoModel, isTrue);
      expect(own.isOriginalWords, isFalse);
      expect(own.isHandEdited, isFalse);
      final original = _cluster(originalWordsStyleId);
      expect(original.isOwnWords, isFalse);
      expect(original.needsNoModel, isTrue);
      for (final id in [...noteStyles.map((s) => s.id), manualStyleId]) {
        final c = _cluster(id);
        expect(c.isOwnWords, isFalse, reason: id);
        expect(c.needsNoModel, isFalse, reason: id);
      }
    });

    test('is never offered: not in a note\'s picker, not in a folder\'s styles, not a default for a folder', () {
      expect(isFolderDefaultStyle(ownWordsStyleId), isFalse);
      expect(isKnownNoteStyle(ownWordsStyleId), isFalse);
      expect(pickerNoteStyles(ownWordsStyleId).map((s) => s.id), offeredNoteStyleIds);
      expect(offeredNoteStyleIds, isNot(contains(ownWordsStyleId)));
      // The sheet of a note in it lists the offered styles and Original words, never its own style.
      final rows = [for (final p in StylePreset.presetsFor(ownWordsStyleId)) p.id, StylePreset.originalWords.id];
      expect(rows, [...offeredNoteStyleIds, originalWordsStyleId]);
      expect(rows.map(noteStyleLabel), isNot(contains('In your own words')));
    });
  });

  group('the engine tells the title of a rejected reply (rejectedTitle)', () {
    // A lone thought of three words: a reply of 100 words is over the ceiling, so it is rejected.
    final lone = [_th(1, 'Call the plumber.')];

    SynthesisEngine engineOf(_Model model) => SynthesisEngine(generate: model.call, profile: _structured);

    test('is null before any write', () {
      expect(engineOf(_Model([_ok('x')])).rejectedTitle, isNull);
    });

    test('is the bold title line of the most recent rejected reply', () async {
      final model = _Model([
        _ok('**First try**\n\n${_filler(100)}'),
        _ok('**Plumber visit**\n\n${_filler(100)}'),
      ]);
      final engine = engineOf(model);

      expect(await engine.write(_plan(lone)), isNull);

      expect(model.prompts, hasLength(2), reason: 'the journal asks again with its strict request');
      expect(engine.rejectedTitle, '**Plumber visit**');
    });

    test('is the title of the only reply when the style asks once', () async {
      final model = _Model([_ok('**Plumber visit**\n\n${_filler(100)}')]);
      final engine = engineOf(model);

      expect(await engine.write(_plan(lone, style: 'organised')), isNull);

      expect(model.prompts, hasLength(1));
      expect(engine.rejectedTitle, '**Plumber visit**');
    });

    test('is null when the rejected reply has no title line', () async {
      for (final reply in [_filler(100), '', '   \n  ', 'Plumber visit\n\n${_filler(100)}', '- **Plumber visit**\n${_filler(100)}']) {
        final engine = engineOf(_Model([_ok(reply)]));
        expect(await engine.write(_plan(lone, style: 'organised')), isNull, reason: reply);
        expect(engine.rejectedTitle, isNull, reason: reply);
      }
    });

    test('skips blank lines before the title, and trims it', () async {
      final engine = engineOf(_Model([_ok('\n  \n  **  Plumber visit  **  \n\n${_filler(100)}')]));
      expect(await engine.write(_plan(lone, style: 'organised')), isNull);
      expect(engine.rejectedTitle, '**Plumber visit**');
    });

    test('is null when the title has more than ten words; ten words are kept', () async {
      final eleven = List.generate(11, (i) => 'w$i').join(' ');
      final ten = List.generate(10, (i) => 'w$i').join(' ');
      final long = engineOf(_Model([_ok('**$eleven**\n\n${_filler(100)}')]));
      expect(await long.write(_plan(lone, style: 'organised')), isNull);
      expect(long.rejectedTitle, isNull);
      final kept = engineOf(_Model([_ok('**$ten**\n\n${_filler(100)}')]));
      expect(await kept.write(_plan(lone, style: 'organised')), isNull);
      expect(kept.rejectedTitle, '**$ten**');
    });

    test('a heading with # marks, an empty title and a line only partly bold are no title', () async {
      for (final first in ['# Plumber visit', '****', '**  **', '**Plumber** visit']) {
        final engine = engineOf(_Model([_ok('$first\n\n${_filler(100)}')]));
        expect(await engine.write(_plan(lone, style: 'organised')), isNull, reason: first);
        expect(engine.rejectedTitle, isNull, reason: first);
      }
    });

    test('is reset at the start of every write, and null after a successful one', () async {
      final model = _Model([
        _ok('**Plumber visit**\n\n${_filler(100)}'),
        _ok('no title and too long ${_filler(100)}'),
      ]);
      final engine = engineOf(model);

      expect(await engine.write(_plan(lone, style: 'organised')), isNull);
      expect(engine.rejectedTitle, '**Plumber visit**');

      expect(await engine.write(_plan(lone, style: 'organised')), isNull);
      expect(engine.rejectedTitle, isNull, reason: 'the next write starts without the earlier title');

      final model2 = _Model([_ok('**Plumber visit**\n\n${_filler(100)}'), _ok('**Plumber visit**\n\nCall the plumber.')]);
      final engine2 = engineOf(model2);
      expect(await engine2.write(_plan(lone, style: 'organised')), isNull);
      expect(engine2.rejectedTitle, '**Plumber visit**');
      expect(await engine2.write(_plan(lone, style: 'organised')), '**Plumber visit**\n\nCall the plumber.');
      expect(engine2.rejectedTitle, isNull, reason: 'a successful write leaves no rejected title');
    });

    test('a rejected strict second try of a reply that was valid leaves no title once the write succeeds', () async {
      final words = [for (var i = 0; i < 40; i++) '${1000 + i}'];
      final thought = words.join(' ');
      final model = _Model([
        // Valid but over the journal's length guard; the strict second try is rejected (not in the form).
        _ok('**Entry**\n\n${[...words, ...List.filled(20, 'filler')].join(' ')}'),
        _ok('**Entry two**\n\n- ${words.join(' ')}'),
      ]);
      final engine = engineOf(model);

      final note = await engine.write(_plan([_th(1, thought)]));

      expect(note, isNotNull);
      expect(model.prompts, hasLength(2));
      expect(engine.rejectedTitle, isNull);
    });

    test('a note made without the model has no rejected title', () async {
      final engine = engineOf(_Model([_ok('x')]));
      expect(await engine.write(_plan(lone, style: originalWordsStyleId)), 'Call the plumber.');
      expect(engine.rejectedTitle, isNull);
    });

    test('a timeout keeps the title of the rejected reply before it', () async {
      var calls = 0;
      final engine = SynthesisEngine(
        generate: (prompt, maxTokens, {grammar}) async {
          if (calls++ == 0) return _ok('**Plumber visit**\n\n${_filler(100)}');
          throw TimeoutException('slow');
        },
        profile: _structured,
      );
      expect(await engine.write(_plan(lone)), isNull);
      expect(calls, 2);
      expect(engine.rejectedTitle, '**Plumber visit**');
    });
  });
}
