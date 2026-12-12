import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/synthesis/domain/back_pointer.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_prompts.dart';

/// "the latter" and "the former" keep their sentences (Round 8, decision 6; TASK-146).
void main() {
  const pointing = [
    'It is whether I mention the money or not and whether I thank them for it or not.',
    'With the latter it feels like I am ignoring a favour.',
  ];
  const plain = ['I looked at it later that day.', 'My former flat was colder.'];

  group('withBackPointerRequest', () {
    test('adds the request after the given one only when a thought points back', () {
      expect(withBackPointerRequest('Write the note.', pointing), 'Write the note. $backPointerRequest');
      expect(withBackPointerRequest('Write the note.', plain), 'Write the note.');
      expect(withBackPointerRequest('Write the note.', const []), 'Write the note.');
    });
  });

  group('the Journal style', () {
    final journal = noteStyleById('journal');

    test('takes the request, in its plain, strict and correction requests, with its system text unchanged', () {
      expect(journal.keepsBackPointers, isTrue);
      final start = chatPromptStart(ChatFormat.chatml, journal.systemPromptFor(longThought: false));
      final prompts = {
        journal.request: buildStyleWritePrompt(pointing, journal),
        journal.strictRequest!: buildStyleWritePrompt(pointing, journal, strict: true),
        journal.slipStrictRequest!: buildStyleWritePrompt(pointing, journal, slipStrict: true),
      };
      prompts.forEach((request, prompt) {
        expect(prompt, contains('\n\n$request $backPointerRequest<|im_end|>'), reason: request);
        expect(prompt, startsWith(start), reason: request);
      });
    });

    test('a session without such a phrase gets the prompt it always got, to the byte', () {
      for (final (strict, slip) in [(false, false), (true, false), (false, true)]) {
        final request = slip
            ? journal.slipStrictRequest!
            : strict
                ? journal.strictRequest!
                : journal.request;
        expect(
          buildStyleWritePrompt(plain, journal, strict: strict, slipStrict: slip),
          wrapChat(ChatFormat.chatml, journal.systemPromptFor(longThought: false),
              'Thoughts:\n${numberedThoughts(plain)}\n\n$request'),
          reason: 'strict: $strict, slip: $slip',
        );
      }
    });
  });

  test('a style nothing was measured for never takes the request', () {
    for (final style in noteStyles.where((s) => s.id != 'journal')) {
      expect(style.keepsBackPointers, isFalse, reason: style.id);
      expect(buildStyleWritePrompt(pointing, style), isNot(contains(backPointerRequest)), reason: style.id);
    }
  });
}
