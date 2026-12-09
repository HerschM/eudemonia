import 'dart:convert';
import 'dart:io';

import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/subject_prompts.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_prompts.dart';
import 'package:flutter_test/flutter_test.dart';

/// The fast lab's texts of the subject filing; the app's constants must be exactly these.
final Map<String, Object?> _fixture =
    jsonDecode(File('tool/synthesis_lab/prompts/subject_filing.json').readAsStringSync()) as Map<String, Object?>;

List<Map<String, Object?>> _cases(String key) => [
      for (final c in _fixture[key] as List<Object?>) (c as Map).cast<String, Object?>(),
    ];

String _words(int n, [String prefix = 'w']) => [for (var i = 1; i <= n; i++) '$prefix$i'].join(' ');

/// [n] distinct words of three letters, none of them a number or a distinctive word: a note that
/// shares nothing with a thought unless the test puts it in.
List<String> _plain(int n) => [for (var i = 0; i < n; i++) 'q${String.fromCharCode(97 + i ~/ 26)}${String.fromCharCode(97 + i % 26)}'];

void main() {
  group('texts shared with the fast lab', () {
    test('the same-matter system text, grammar and budget', () {
      expect(sameMatterSystem, _fixture['sameMatterSystem']);
      expect(sameMatterGrammar, _fixture['sameMatterGrammar']);
      expect(sameMatterOutputBudget, 4);
    });

    test('the stop words', () {
      expect(subjectStopWords, (_fixture['stopWords'] as List<Object?>).cast<String>().toSet());
    });

    test('the excerpt limits of the fixture are the defaults', () {
      expect(_fixture['excerptWholeWords'], 70);
      expect(_fixture['excerptHeadWords'], 30);
      expect(_fixture['excerptTailWords'], 40);
      expect(_fixture['thoughtWordLimit'], 150);
      expect(_fixture['noteFolderWordLimit'], 80);
    });

    test('the focus limits and the candidate counts of the fixture are the code\'s', () {
      expect(_fixture['focusMinWords'], focusMinWords);
      expect(_fixture['focusHeadWords'], focusHeadWords);
      expect(_fixture['focusMidWords'], focusMidWords);
      expect(_fixture['focusTailWords'], focusTailWords);
      expect(_fixture['focusStepWords'], focusStepWords);
      expect(_fixture['recentCandidates'], SynthesisModelProfile.qwen3_4b.recentSubjectCandidates);
      expect(_fixture['sharedWordCandidates'], SynthesisModelProfile.qwen3_4b.sharedWordSubjectCandidates);
    });

    test('the focused excerpt of a long note, case by case', () {
      final cases = _cases('focusCases');
      expect(cases, hasLength(3));
      for (final c in cases) {
        final thoughts = (c['thoughts'] as List<Object?>).cast<String>();
        final thought = c['thought']! as String;
        expect(noteExcerpt(thoughts, forThought: thought), c['excerpt'], reason: thought);
        // The question shows exactly this excerpt.
        expect(buildSameMatterPrompt(thoughts, thought), contains('Note: ${c['excerpt']}\nNew thought: $thought\nAnswer:'));
      }
    });

    test('the excerpt of a note, case by case', () {
      final cases = _cases('excerptCases');
      expect(cases, isNotEmpty);
      for (final c in cases) {
        expect(noteExcerpt((c['thoughts'] as List<Object?>).cast<String>()), c['excerpt'], reason: '${c['thoughts']}');
      }
    });

    test('the focused excerpt of a note whose hidden middle holds a number of the thought, case by case', () {
      final cases = _cases('numberFocusCases');
      expect(cases, hasLength(5));
      for (final c in cases) {
        final thoughts = (c['thoughts'] as List<Object?>).cast<String>();
        final thought = c['thought']! as String;
        expect(noteExcerpt(thoughts, forThought: thought), c['excerpt'], reason: thought);
        // The question shows exactly this excerpt.
        expect(buildSameMatterPrompt(thoughts, thought), contains('Note: ${c['excerpt']}\nNew thought: $thought\nAnswer:'));
      }
    });

    test('the shortest number token of the fixture is the code\'s', () {
      expect(_fixture['numberTokenMinLength'], numberTokenMinLength);
      expect(numberTokenMinLength, 2);
    });

    test('the content stems of a text, case by case', () {
      final cases = _cases('stemCases');
      expect(cases, isNotEmpty);
      for (final c in cases) {
        expect(contentStems(c['text']! as String), (c['stems'] as List<Object?>).cast<String>().toSet(), reason: '${c['text']}');
      }
    });

    test('the same-matter prompt of the fixture example', () {
      final example = (_fixture['sameMatterUserExample'] as Map).cast<String, Object?>();
      final prompt = buildSameMatterPrompt(
        (example['noteThoughts'] as List<Object?>).cast<String>(),
        example['thought']! as String,
        format: ChatFormat.chatml,
      );
      expect(prompt, wrapChat(ChatFormat.chatml, _fixture['sameMatterSystem']! as String, example['user']! as String));
    });

    test('the folder system text of the default folders', () {
      expect(buildNoteFolderSystem(defaultFolders), _fixture['noteFolderSystemDefault']);
    });

    test('the folder prompt of the fixture example', () {
      final example = (_fixture['noteFolderUserExample'] as Map).cast<String, Object?>();
      final prompt = buildNoteFolderPrompt((example['notes'] as List<Object?>).cast<String>(), format: ChatFormat.chatml);
      expect(prompt, wrapChat(ChatFormat.chatml, _fixture['noteFolderSystemDefault']! as String, example['user']! as String));
    });
  });

  group('noteExcerpt', () {
    test('shows a note of exactly 70 words whole and one of 71 words cut', () {
      expect(noteExcerpt([_words(70)]), _words(70));
      final cut = noteExcerpt([_words(71)]);
      expect(cut, '${_words(30)} … ${[for (var i = 32; i <= 71; i++) 'w$i'].join(' ')}');
    });

    test('joins the thoughts with one space before counting', () {
      expect(noteExcerpt(['one two', 'three', ' four\n five ']), 'one two three four five');
    });

    test('a note of exactly 150 words is cut at its first 30 and last 40 words whatever the thought, unless a number of it is hidden', () {
      final note = [_words(150, 'a')];
      // The numbers a7 and a125 are in the first 30 or the last 40 words: shown, not hidden.
      expect(noteExcerpt(note, forThought: 'a7 a125'), '${_words(30, 'a')} … ${[for (var i = 111; i <= 150; i++) 'a$i'].join(' ')}');
      expect(noteExcerpt(note, forThought: 'a7 a125'), noteExcerpt(note));
    });

    test('a note of more than 150 words is cut at its first 30 and last 40 words when no thought is given', () {
      final note = [_words(200, 'a')];
      expect(noteExcerpt(note), '${_words(30, 'a')} … ${[for (var i = 161; i <= 200; i++) 'a$i'].join(' ')}');
    });

    test('a long note is shown by its first 25 words, the first best stretch of 30 words and its last 25 words', () {
      // The word zeppelin is in stretches starting at word 75, 85 and 95 (counting from 0): the first counts.
      final list = [for (var i = 0; i < 200; i++) i == 100 ? 'zeppelin' : 'a$i'];
      final excerpt = noteExcerpt([list.join(' ')], forThought: 'The zeppelin is back.');
      expect(excerpt, '${list.take(25).join(' ')} … ${list.sublist(75, 105).join(' ')} … ${list.sublist(175).join(' ')}');
    });

    test('a stretch that ends exactly where the tail starts is joined to it with one space', () {
      // 160 words: the last stretch starts at word 105 and ends at word 135, where the tail starts.
      final list = [for (var i = 0; i < 160; i++) i == 134 ? 'zeppelin' : 'a$i'];
      final excerpt = noteExcerpt([list.join(' ')], forThought: 'zeppelin');
      expect(excerpt, '${list.take(25).join(' ')} … ${list.sublist(105, 135).join(' ')} ${list.sublist(135).join(' ')}');
    });

    test('a thought that shares no word with any stretch gets the first 25 and the last 55 words', () {
      final list = [for (var i = 0; i < 200; i++) 'a$i'];
      final excerpt = noteExcerpt([list.join(' ')], forThought: 'Nothing in common, honestly.');
      expect(excerpt, '${list.take(25).join(' ')} … ${list.sublist(145).join(' ')}');
    });

    test('the stretch with the most shared words wins over an earlier one with fewer', () {
      final list = [for (var i = 0; i < 200; i++) 'a$i'];
      list[40] = 'brochure'; // the stretch from 35 shares one word
      list[120] = 'brochure';
      list[125] = 'laminate'; // the stretch from 105 and from 115 share two
      final excerpt = noteExcerpt([list.join(' ')], forThought: 'The brochure laminate.');
      expect(excerpt, '${list.take(25).join(' ')} … ${list.sublist(105, 135).join(' ')} … ${list.sublist(175).join(' ')}');
    });

    test('takes the limits as arguments', () {
      expect(noteExcerpt(['a b c d e f g h'], wholeWords: 4, headWords: 2, tailWords: 1), 'a b … h');
    });

    group('a number of the thought hidden in the middle of the note', () {
      /// [n] plain words with [number] at the words of [at] (0-based).
      String note(int n, Map<int, String> at) {
        final list = _plain(n);
        at.forEach((i, w) => list[i] = w);
        return list.join(' ');
      }

      test('a note of exactly 70 words is shown whole whatever the thought', () {
        final text = note(70, {40: '900'});
        expect(noteExcerpt([text], forThought: 'Not 900, it was 1,100.'), text);
      });

      test('a note of 71 words has one hidden word: a number there makes the note whole, since it is short', () {
        final text = note(71, {30: '900'});
        expect(noteExcerpt([text], forThought: 'Not 900.'), text);
        // Without the shared number the 71-word note is cut as ever.
        final list = _plain(71)..[30] = '900';
        expect(noteExcerpt([text], forThought: 'Not 800.'), '${list.take(30).join(' ')} … ${list.skip(31).join(' ')}');
      });

      test('a note of 150 words with a shared number hidden in the middle is shown by the focused excerpt', () {
        final list = _plain(150)..[60] = '900';
        final excerpt = noteExcerpt([list.join(' ')], forThought: 'Sorry, it was 900, not 800.');
        // The first stretch of 30 words that holds 900 starts at word 35.
        expect(excerpt, '${list.take(25).join(' ')} … ${list.sublist(35, 65).join(' ')} … ${list.sublist(125).join(' ')}');
      });

      test('a note of 150 words without a shared number in the middle is cut at its first 30 and last 40 words', () {
        final list = _plain(150);
        final cut = '${list.take(30).join(' ')} … ${list.skip(110).join(' ')}';
        // The same number is in the first 30 words, in the last 40 words, or is another number.
        for (final at in [10, 120]) {
          final noted = [...list]..[at] = '900';
          expect(noteExcerpt([noted.join(' ')], forThought: 'Sorry, it was 900.'), '${noted.take(30).join(' ')} … ${noted.skip(110).join(' ')}', reason: 'at $at');
        }
        final other = [...list]..[60] = '800';
        expect(noteExcerpt([other.join(' ')], forThought: 'Sorry, it was 900.'), '${other.take(30).join(' ')} … ${other.skip(110).join(' ')}');
        // A shared word that is not a number does not count.
        final word = [...list]..[60] = 'zeppelin';
        expect(noteExcerpt([word.join(' ')], forThought: 'The zeppelin is back.'), '${word.take(30).join(' ')} … ${word.skip(110).join(' ')}');
        expect(noteExcerpt([list.join(' ')]), cut);
      });

      test('without a thought a note is cut however many numbers it holds', () {
        final list = _plain(150)..[60] = '900';
        expect(noteExcerpt([list.join(' ')]), '${list.take(30).join(' ')} … ${list.skip(110).join(' ')}');
      });

      test('the number is found whatever the case, the punctuation or the thought it is spread over', () {
        final list = _plain(120)..[60] = '19th,';
        final excerpt = noteExcerpt([list.sublist(0, 50).join(' '), list.sublist(50).join(' ')], forThought: 'Make that the 19TH!');
        expect(excerpt, '${list.take(25).join(' ')} … ${list.sublist(35, 65).join(' ')} … ${list.sublist(95).join(' ')}');
      });

      test('a note of 80 words is shown whole by the focused excerpt and one of 81 words is cut', () {
        // The hidden middle of 80 words is words 30 to 39.
        final eighty = _plain(80)..[35] = '900';
        expect(noteExcerpt([eighty.join(' ')], forThought: 'Not 900.'), eighty.join(' '));
        // That of 81 words is words 30 to 40; the stretch of 30 words is the one from word 25.
        final eightyOne = _plain(81)..[40] = '900';
        expect(
          noteExcerpt([eightyOne.join(' ')], forThought: 'Not 900.'),
          '${eightyOne.take(25).join(' ')} … ${eightyOne.sublist(25, 55).join(' ')} … ${eightyOne.sublist(56).join(' ')}',
        );
      });
    });
  });

  group('buildSameMatterPrompt', () {
    test('shows a thought of up to 150 words whole', () {
      final prompt = buildSameMatterPrompt(['Note text.'], _words(150));
      expect(prompt, contains('New thought: ${_words(150)}\nAnswer:'));
      expect(prompt, isNot(contains('…')));
    });

    test('cuts a thought at 150 words and appends an ellipsis directly', () {
      final prompt = buildSameMatterPrompt(['Note text.'], _words(151));
      expect(prompt, contains('New thought: ${_words(150)}…\nAnswer:'));
      expect(prompt, isNot(contains('w151')));
    });

    test('collapses the white space of the thought', () {
      final prompt = buildSameMatterPrompt(['Note.'], '  two\n\nlines   here ');
      expect(prompt, contains('New thought: two lines here\nAnswer:'));
    });

    test('is wrapped in the chat format of the profile', () {
      final prompt = buildSameMatterPrompt(['Note.'], 'Thought.', format: ChatFormat.chatmlNoThink);
      expect(prompt, wrapChat(ChatFormat.chatmlNoThink, sameMatterSystem, 'Note: Note.\nNew thought: Thought.\nAnswer:'));
      expect(prompt, endsWith('<think>\n\n</think>\n\n'));
    });
  });

  group('parseSameMatterReply', () {
    test('reads same and other, with white space around them', () {
      expect(parseSameMatterReply('same'), isTrue);
      expect(parseSameMatterReply(' other\n'), isFalse);
      expect(parseSameMatterReply('\nsame  '), isTrue);
    });

    test('rejects anything else', () {
      expect(parseSameMatterReply('Same'), isNull);
      expect(parseSameMatterReply('OTHER'), isNull);
      expect(parseSameMatterReply(''), isNull);
      expect(parseSameMatterReply('same.'), isNull);
      expect(parseSameMatterReply('same other'), isNull);
    });
  });

  group('contentStems', () {
    test('keeps words of four letters or more that are not stop words, cut to six letters', () {
      expect(contentStems('The van is booked, Rhys drives; with the plan'), {'booked', 'rhys', 'drives', 'plan'});
    });

    test('lower-cases and reads digits as part of a word', () {
      expect(contentStems('INVOICE 2043 invoice'), {'invoic', '2043'});
    });

    test('is empty for a text of short and common words only', () {
      expect(contentStems('And the van is on it, with this'), isEmpty);
    });

    test('counts a run that holds a digit from two characters on, and cuts it to six', () {
      expect(contentStems('1,100 and 19th, B2 at 11, a 7 and 123456789'), {'100', '19th', 'b2', '11', '123456'});
    });

    test('does not count a single character or a short word without a digit', () {
      expect(contentStems('a 7 b is it 4 x'), isEmpty);
    });
  });

  group('numberTokens', () {
    test('gives the runs that hold a digit and are two characters or more, lower-case and uncut', () {
      expect(numberTokens('1,100'), {'100'});
      expect(numberTokens('The 19th, B2 and 900.'), {'19th', 'b2', '900'});
      expect(numberTokens('Flat 123456789 and ABC12345XYZ'), {'123456789', 'abc12345xyz'});
    });

    test('leaves out a single character and every run without a digit', () {
      expect(numberTokens('a 7 b, October, no 1 here'), isEmpty);
      expect(numberTokens('1 plus 2'), isEmpty);
    });

    test('is empty for an empty text', () {
      expect(numberTokens(''), isEmpty);
    });
  });

  group('note folder prompt', () {
    test('numbers the notes in the user text', () {
      final prompt = buildNoteFolderPrompt(['First.', 'Second.'], format: ChatFormat.chatmlNoThink);
      expect(prompt, wrapChat(ChatFormat.chatmlNoThink, buildNoteFolderSystem(defaultFolders), 'Notes:\n1. First.\n2. Second.\nAnswer:'));
    });

    test('lists the folders it is given, in order, as the organise prompt does', () {
      const folders = [
        FolderDefinition(name: 'Band', description: 'the gigs.'),
        FolderDefinition(name: 'Garden', description: 'the plants.'),
      ];
      final system = buildNoteFolderSystem(folders);
      expect(system, contains("Folders (each is a subject area of the speaker's life):\n- Band: the gigs.\n- Garden: the plants.\n"));
      expect(system, isNot(contains('- Work:')));
      expect(buildNoteFolderPrompt(['A.'], folders: folders), contains(system));
    });

    test('lists a folder inside another by its label `Parent / Child`, exactly as the organise prompt does', () {
      const folders = [
        FolderDefinition(name: 'Work', description: 'the job.'),
        FolderDefinition(name: 'Atlas', description: 'the Atlas project.', parent: 'Work'),
        FolderDefinition(name: 'Garden', description: 'the plants.'),
      ];
      final system = buildNoteFolderSystem(folders);
      expect(
        system,
        contains("Folders (each is a subject area of the speaker's life):\n"
            '- Work: the job.\n- Work / Atlas: the Atlas project.\n- Garden: the plants.\n'),
      );
      expect(system, isNot(contains('- Atlas:')));
      // The organise prompt lists the same lines.
      final organiseLines = RegExp(r'^- .*$', multiLine: true);
      expect(
        [for (final m in organiseLines.allMatches(buildOrganiseSystem(folders))) m[0]],
        [for (final m in organiseLines.allMatches(system)) m[0]],
      );
      expect(buildNoteFolderPrompt(['A.'], folders: folders), contains(system));
    });

    test('a list without a folder inside another is listed by the folder names alone', () {
      const folders = [
        FolderDefinition(name: 'Work', description: 'the job.'),
        FolderDefinition(name: 'Garden', description: 'the plants.'),
      ];
      expect(buildNoteFolderSystem(folders), contains('- Work: the job.\n- Garden: the plants.\n'));
      expect(buildNoteFolderSystem(folders), isNot(contains(' / ')));
    });

    test('the grammar of a two-level list allows the labels and the reply is read back to the folder name', () {
      const folders = [
        FolderDefinition(name: 'Work', description: 'the job.'),
        FolderDefinition(name: 'Atlas', description: 'the Atlas project.', parent: 'Work'),
      ];
      final grammar = buildOrganiseGrammar(2, folders);
      expect(grammar, contains('folder ::= "Work" | "Work / Atlas"'));
      expect(grammar, isNot(contains('"Atlas"')));
      expect(parseOrganiseReply('1: Work / Atlas\n2: Work', 2, folders), ['Atlas', 'Work']);
      expect(parseOrganiseReply('1: Atlas\n2: Work', 2, folders), isNull);
    });

    test('shows a note of up to 80 words whole and cuts a longer one with an ellipsis', () {
      expect(noteFolderItemText([_words(80)]), _words(80));
      expect(noteFolderItemText([_words(81)]), '${_words(80)}…');
    });

    test('joins the thoughts of a note with one space and collapses white space', () {
      expect(noteFolderItemText(['One  two.\n', ' Three.']), 'One two. Three.');
      expect(noteFolderItemText([_words(50), _words(50, 'x')], wordLimit: 60), '${_words(50)} ${_words(10, 'x')}…');
    });
  });
}
