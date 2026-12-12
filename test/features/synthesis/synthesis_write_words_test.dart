import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_engine.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:flutter_test/flutter_test.dart';

// Round 8, decision 12 (refinement): the time estimate is scaled by the words the write turns really
// read, which `SynthesisEngine.wordsReadByWrite` answers with the rule of `SynthesisEngine.write`.

final _t0 = DateTime(2026, 12, 12, 9);

/// A write limit of 10 words, so a few words are over it.
const _profile = SynthesisModelProfile(
  modelFileName: 'tiny.gguf',
  chatFormat: ChatFormat.chatml,
  noteStyle: NoteStyle.structured,
  organiseBatchSize: 5,
  writeWordLimit: 10,
  minOutputRatio: 0.4,
  maxOutputRatio: 1.3,
);

/// A thought of [words] words, each of them unique to the thought: 'a0 a1 a2' for prefix 'a'.
SynthesisThought _thought(int id, String prefix, int words) => SynthesisThought(
      id: id,
      text: [for (var i = 0; i < words; i++) '$prefix$i'].join(' '),
      time: _t0.add(Duration(minutes: id)),
    );

SessionPlan _plan({
  required List<SynthesisThought> earlier,
  required List<SynthesisThought> added,
  String? note,
  String styleId = defaultNoteStyleId,
}) =>
    SessionPlan(
      existingSessionId: note == null ? null : 's1',
      folder: 'Work',
      currentNote: note,
      thoughts: [...earlier, ...added],
      newThoughts: added,
      styleId: styleId,
    );

/// Writes [plan] with a model that records every prompt; returns the words of the thoughts of
/// [thoughts] whose first word stands in any of the prompts, which is what the model was given to read.
Future<int> _wordsSentToModel(SessionPlan plan) async {
  final prompts = <String>[];
  final engine = SynthesisEngine(
    profile: _profile,
    generate: (prompt, maxTokens, {grammar}) async {
      prompts.add(prompt);
      return (text: '**Title**\n\nsomething', hitOutputCap: false);
    },
  );
  await engine.write(plan);
  var words = 0;
  for (final t in plan.thoughts) {
    final first = t.text.split(' ').first;
    if (prompts.any((p) => RegExp('(^|\\s)$first(\\s|\$)').hasMatch(p))) words += SynthesisEngine.wordCount(t.text);
  }
  return words;
}

void main() {
  final engine = SynthesisEngine(generate: (p, m, {grammar}) async => throw StateError('never asked'), profile: _profile);

  test('the engine counts words as runs of characters between white space', () {
    expect(SynthesisEngine.wordCount(''), 0);
    expect(SynthesisEngine.wordCount('   '), 0);
    expect(SynthesisEngine.wordCount('one'), 1);
    expect(SynthesisEngine.wordCount(' one  two\nthree\t four '), 4);
  });

  group('a note written whole: every thought of the session is read', () {
    test('a new note', () {
      final plan = _plan(earlier: const [], added: [_thought(1, 'a', 3), _thought(2, 'b', 4)]);

      expect(engine.wordsReadByWrite(plan), 7);
    });

    test('a thought that joins an existing note is read with the thoughts already in it', () {
      final plan = _plan(earlier: [_thought(1, 'a', 5)], added: [_thought(2, 'b', 3)], note: 'Old note.');

      expect(engine.wordsReadByWrite(plan), 8);
    });

    test('exactly at the limit is still whole', () {
      final plan = _plan(earlier: [_thought(1, 'a', 7)], added: [_thought(2, 'b', 3)], note: 'Old note.');

      expect(engine.wordsReadByWrite(plan), 10);
    });

    test('a new note over the limit is written in pieces, all of its thoughts read', () {
      final plan = _plan(earlier: const [], added: [_thought(1, 'a', 6), _thought(2, 'b', 6)]);

      expect(engine.wordsReadByWrite(plan), 12);
    });

    test('a flagged note rewritten from all its thoughts (no current note, all thoughts new) reads them all', () {
      final all = [_thought(1, 'a', 6), _thought(2, 'b', 6)];
      final plan = SessionPlan(
        existingSessionId: 's1',
        folder: 'Work',
        currentNote: null,
        thoughts: all,
        newThoughts: all,
        styleId: 'journal',
      );

      expect(engine.wordsReadByWrite(plan), 12);
    });
  });

  group('only the new thoughts are read', () {
    test('a session over the write limit that has a current note', () {
      final plan = _plan(earlier: [_thought(1, 'a', 9)], added: [_thought(2, 'b', 3)], note: 'Old note.');

      expect(engine.wordsReadByWrite(plan), 3);
    });

    test('a current note that is blank does not count as one', () {
      final plan = _plan(earlier: [_thought(1, 'a', 9)], added: [_thought(2, 'b', 3)], note: '  \n ');

      expect(engine.wordsReadByWrite(plan), 12);
    });

    test('a note edited by hand, whatever its size', () {
      final plan = _plan(
        earlier: [_thought(1, 'a', 5)],
        added: [_thought(2, 'b', 3)],
        note: 'My own text.',
        styleId: manualStyleId,
      );

      expect(engine.wordsReadByWrite(plan), 3);
    });
  });

  group('no word is read when the model is not asked', () {
    test('a note in Original words is made from the thoughts at once', () {
      final plan = _plan(
        earlier: [_thought(1, 'a', 5)],
        added: [_thought(2, 'b', 3)],
        note: 'Old note.',
        styleId: originalWordsStyleId,
      );

      expect(engine.wordsReadByWrite(plan), 0);
    });

    test('a short summary of a session over one write turn is refused before any model call', () {
      final plan = _plan(earlier: [_thought(1, 'a', 9)], added: [_thought(2, 'b', 3)], note: 'Old note.', styleId: 'concise');

      expect(engine.unwritableReason(plan), isNotNull);
      expect(engine.wordsReadByWrite(plan), 0);
    });
  });

  group('agrees with what write sends to the model', () {
    final scenarios = <String, SessionPlan>{
      'new note': _plan(earlier: const [], added: [_thought(1, 'a', 3), _thought(2, 'b', 4)]),
      'joins a note': _plan(earlier: [_thought(1, 'a', 5)], added: [_thought(2, 'b', 3)], note: 'Old note.'),
      'joins a note, exactly at the limit':
          _plan(earlier: [_thought(1, 'a', 7)], added: [_thought(2, 'b', 3)], note: 'Old note.'),
      'joins a note over the limit':
          _plan(earlier: [_thought(1, 'a', 9)], added: [_thought(2, 'b', 3)], note: 'Old note.'),
      'new note over the limit': _plan(earlier: const [], added: [_thought(1, 'a', 6), _thought(2, 'b', 6)]),
      'edited by hand': _plan(
        earlier: [_thought(1, 'a', 5)],
        added: [_thought(2, 'b', 3)],
        note: 'My own text.',
        styleId: manualStyleId,
      ),
      'journal entry joins a note': _plan(
        earlier: [_thought(1, 'a', 4)],
        added: [_thought(2, 'b', 3)],
        note: 'Old note.',
        styleId: 'journal',
      ),
      'journal entry over the limit': _plan(
        earlier: [_thought(1, 'a', 9)],
        added: [_thought(2, 'b', 3)],
        note: 'Old note.',
        styleId: 'journal',
      ),
    };

    for (final entry in scenarios.entries) {
      test(entry.key, () async {
        expect(engine.wordsReadByWrite(entry.value), await _wordsSentToModel(entry.value));
      });
    }
  });
}
