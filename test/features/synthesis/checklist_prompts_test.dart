import 'dart:convert';
import 'dart:io';

import 'package:eudaemonia/features/synthesis/domain/back_pointer.dart';
import 'package:eudaemonia/features/synthesis/domain/checklist_prompts.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_prompts.dart';
import 'package:flutter_test/flutter_test.dart';

/// The fast lab's texts of the checklist note form; the app's constants must be exactly these.
final Map<String, Object?> _fixture =
    jsonDecode(File('tool/synthesis_lab/prompts/write_checklist.json').readAsStringSync()) as Map<String, Object?>;

const List<String> _exampleThoughts = [
  'Remind me to email Daniel the contract before Friday.',
  'Okay so, um, the flat on Park Street, I liked it a lot.',
];
const String _exampleUser = 'Thoughts:\n'
    '1. Remind me to email Daniel the contract before Friday.\n'
    '2. Okay so, um, the flat on Park Street, I liked it a lot.\n'
    '\n'
    'Write the note.';

void main() {
  group('texts shared with the fast lab', () {
    test('the checklist system text', () {
      expect(checklistWriteSystem, _fixture['system']);
    });

    test('the checklist long-thought system text', () {
      expect(checklistLongWriteSystem, _fixture['longSystem']);
    });

    test('the requests of the fixture', () {
      expect(checklistWriteRequest, _fixture['request']);
      expect(checklistLongWriteRequest, _fixture['longRequest']);
      expect(checklistWriteRequest, 'Write the note.');
    });

    test('the strict request of the second try for a spoken correction left in is the fixture\'s', () {
      expect(checklistSlipStrictRequest, _fixture['slipStrictRequest']);
      expect(checklistSlipStrictRequest, startsWith('Write the note. '));
      expect(checklistSlipStrictRequest, contains('write only the corrected version'));
    });

    test('the two texts differ, and neither is a text of a visible note style', () {
      expect(checklistWriteSystem, isNot(checklistLongWriteSystem));
      for (final style in noteStyles) {
        expect(checklistWriteSystem, isNot(style.systemPrompt), reason: style.id);
        expect(checklistLongWriteSystem, isNot(style.systemPrompt), reason: style.id);
        expect(checklistLongWriteSystem, isNot(style.longThoughtSystemPrompt), reason: style.id);
      }
    });

    test('the long-thought limit of the fixture is the code\'s', () {
      expect(_fixture['longThoughtWords'], longThoughtWords);
    });
  });

  group('buildChecklistWritePrompt', () {
    test('wraps the checklist text and the numbered thoughts as buildStyleWritePrompt wraps its user text', () {
      final prompt = buildChecklistWritePrompt(_exampleThoughts);
      expect(prompt, contains(checklistWriteSystem));
      expect(prompt, isNot(contains(checklistLongWriteSystem)));
      expect(prompt, wrapChat(ChatFormat.chatml, checklistWriteSystem, _exampleUser));
      // The user part is the one the style turns build for the same thoughts.
      final organised = buildStyleWritePrompt(_exampleThoughts, noteStyleById(defaultNoteStyleId));
      expect(prompt.substring(prompt.indexOf('<|im_start|>user\n')), organised.substring(organised.indexOf('<|im_start|>user\n')));
    });

    test('numbers the thoughts as the other write turns do', () {
      expect(numberedThoughts(['First.', 'Second.']), '1. First.\n2. Second.');
      expect(buildChecklistWritePrompt(['First.', 'Second.']),
          contains('Thoughts:\n1. First.\n2. Second.\n\nWrite the note.<|im_end|>'));
    });

    test('with longThoughtText uses the long-thought text instead', () {
      final prompt = buildChecklistWritePrompt(_exampleThoughts, longThoughtText: true);
      expect(prompt, contains(checklistLongWriteSystem));
      expect(prompt, isNot(contains(checklistWriteSystem)));
      expect(prompt, wrapChat(ChatFormat.chatml, checklistLongWriteSystem, _exampleUser));
    });

    test('with slipStrict ends the user turn with the strict request and keeps the system text, for either text', () {
      for (final long in [false, true]) {
        final plain = buildChecklistWritePrompt(_exampleThoughts, longThoughtText: long);
        final strict = buildChecklistWritePrompt(_exampleThoughts, longThoughtText: long, slipStrict: true);
        final system = long ? checklistLongWriteSystem : checklistWriteSystem;
        expect(strict, wrapChat(ChatFormat.chatml, system, _exampleUser.replaceFirst('Write the note.', checklistSlipStrictRequest)),
            reason: 'long: $long');
        expect(strict, isNot(plain), reason: 'long: $long');
        // The same fixed start: the model's reading of the system text is reused for the second try.
        expect(strict, startsWith(chatPromptStart(ChatFormat.chatml, system)), reason: 'long: $long');
        expect(plain, startsWith(chatPromptStart(ChatFormat.chatml, system)), reason: 'long: $long');
      }
    });

    group('a thought that points back with "the latter" or "the former" (Round 8, decision 6)', () {
      const pointing = [
        'We can take the train or hire a minibus.',
        'The former is cheaper but the latter gets us to the door.',
      ];

      test('adds the request to keep both sentences word for word, after the usual request', () {
        final prompt = buildChecklistWritePrompt(pointing);
        expect(prompt, contains('\n\nWrite the note. $backPointerRequest<|im_end|>'));
        expect(prompt, startsWith(chatPromptStart(ChatFormat.chatml, checklistWriteSystem)));
      });

      test('adds it to the strict request and to the long-thought request too, with the system text unchanged', () {
        final strict = buildChecklistWritePrompt(pointing, slipStrict: true);
        expect(strict, contains('$checklistSlipStrictRequest $backPointerRequest<|im_end|>'));
        expect(strict, startsWith(chatPromptStart(ChatFormat.chatml, checklistWriteSystem)));
        final long = buildChecklistWritePrompt(pointing, longThoughtText: true);
        expect(long, contains('$checklistLongWriteRequest $backPointerRequest<|im_end|>'));
        expect(long, startsWith(chatPromptStart(ChatFormat.chatml, checklistLongWriteSystem)));
      });

      test('a session without such a phrase gets the prompt it always got, to the byte', () {
        const plain = ['I looked at it later that day.', 'The latest one was my former flat, formerly ours.'];
        expect(hasBackPointer(plain), isFalse);
        for (final long in [false, true]) {
          for (final strict in [false, true]) {
            final request = strict
                ? checklistSlipStrictRequest
                : long
                    ? checklistLongWriteRequest
                    : checklistWriteRequest;
            expect(
              buildChecklistWritePrompt(plain, longThoughtText: long, slipStrict: strict),
              wrapChat(ChatFormat.chatml, long ? checklistLongWriteSystem : checklistWriteSystem,
                  'Thoughts:\n${numberedThoughts(plain)}\n\n$request'),
              reason: 'long: $long, strict: $strict',
            );
          }
        }
      });

      test('the phrase is found whatever its case and wherever it stands, and nothing near it is taken for it', () {
        expect(hasBackPointer(['With the latter it is a stalemate.']), isTrue);
        expect(hasBackPointer(['First thought.', 'THE FORMER, I think.']), isTrue);
        expect(hasBackPointer(['Is it the Latter?']), isTrue);
        expect(hasBackPointer(['See you later.', 'The later train.', 'My former boss.', 'A latter stage.']), isFalse);
        expect(hasBackPointer(const []), isFalse);
        // Known and accepted: "the former owner" has the same words and gets the request too (a note
        // closer to the speech, nothing worse); telling the two uses apart needs more than a pattern.
        expect(hasBackPointer(['The former owner left the boiler manual.']), isTrue);
      });
    });

    test('is wrapped in the chat format it is given', () {
      for (final format in ChatFormat.values) {
        expect(buildChecklistWritePrompt(_exampleThoughts, format: format),
            wrapChat(format, checklistWriteSystem, _exampleUser),
            reason: '$format');
        expect(buildChecklistWritePrompt(_exampleThoughts, format: format, longThoughtText: true),
            wrapChat(format, checklistLongWriteSystem, _exampleUser),
            reason: '$format long');
      }
      expect(buildChecklistWritePrompt(_exampleThoughts, format: ChatFormat.chatmlNoThink),
          endsWith('<think>\n\n</think>\n\n'));
    });
  });
}
