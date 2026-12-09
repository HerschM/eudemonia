import 'package:eudaemonia/features/synthesis/domain/checklist_prompts.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_hierarchy.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/subject_prompts.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_engine.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_prompts.dart';
import 'package:flutter_test/flutter_test.dart';

// The fixed prompt starts are what the language model's reading may be kept of in a file between
// runs (user decision 2026-12-07). Nothing a user said, no note and no reply may be in one, and
// every prompt the engine sends must begin with one, or its instruction text is read every run.

final _t0 = DateTime(2026, 12, 7, 9);

/// Words no instruction text holds, so a thought is found wherever it appears.
String _thoughtText(String mark, int words) => [for (var i = 0; i < words; i++) '$mark${i % 7}zq'].join(' ');

SynthesisThought _thought(int id, int minutes, String mark, {int words = 12}) =>
    SynthesisThought(id: id, text: '${_thoughtText(mark, words)}.', time: _t0.add(Duration(minutes: minutes)));

const _folders = [
  FolderDefinition(name: 'Allotment', description: 'the vegetable plot, seeds and the shed.'),
  FolderDefinition(name: 'Choir', description: 'rehearsals and concerts.', defaultStyleId: 'journal'),
];

/// A folder inside another (two folder levels): the folder turns list it, and are answered, by its
/// label `Allotment / Beans`.
const _twoLevelFolders = [
  FolderDefinition(name: 'Allotment', description: 'the vegetable plot, seeds and the shed.'),
  FolderDefinition(name: 'Beans', description: 'the runner beans and the climbing frames.', parent: 'Allotment'),
  FolderDefinition(name: 'Choir', description: 'rehearsals and concerts.', defaultStyleId: 'journal'),
];

const _llama3Profile = SynthesisModelProfile(
  modelFileName: 'llama3.gguf',
  chatFormat: ChatFormat.llama3,
  noteStyle: NoteStyle.structured,
  organiseBatchSize: 5,
  writeWordLimit: 500,
  minOutputRatio: 0.4,
  maxOutputRatio: 1.3,
);

// User decision 2026-12-09 (second review of 40 sessions: "you can proceed with finishing whatever is
// pending"): the shipped Qwen3 4B profile writes the checklist form and files by subject, and the 1.7B
// writes the checklist form. The forms this map covered through the shipped 4B profile are now set on
// it explicitly, so every form is still covered, and the profiles as shipped are two of its entries.
final Map<String, SynthesisModelProfile> _profiles = {
  'Qwen2.5 1.5B (clean-up form, ChatML)': SynthesisModelProfile.qwen25_1_5b,
  'Qwen3 4B (structured form, thinking off)':
      SynthesisModelProfile.qwen3_4b.withNoteStyle(NoteStyle.structured).withSubjectNotes(false),
  'Qwen3 1.7B': SynthesisModelProfile.qwen3_1_7b,
  'Qwen3 4B filing by subject': SynthesisModelProfile.qwen3_4b.withNoteStyle(NoteStyle.structured).withSubjectNotes(true),
  'Qwen3 4B writing a checklist': SynthesisModelProfile.qwen3_4b.withNoteStyle(NoteStyle.checklist).withSubjectNotes(false),
  'Qwen3 4B filing by subject and writing a checklist':
      SynthesisModelProfile.qwen3_4b.withSubjectNotes(true).withNoteStyle(NoteStyle.checklist),
  'Qwen3 4B as shipped': SynthesisModelProfile.qwen3_4b,
  'a Llama 3 chat format': _llama3Profile,
};

/// Answers every turn in a valid form and records what it was sent and the notes it wrote.
class _RecordingModel {
  final List<FolderDefinition> folders;
  final List<String> prompts = [];

  /// The replies of the write turns that give the thoughts back.
  final List<String> notes = [];
  int _questions = 0;
  int _writes = 0;

  _RecordingModel(this.folders);

  Future<SynthesisReply> call(String prompt, int maxOutputTokens, {String? grammar}) async =>
      (text: _reply(prompt, grammar), hitOutputCap: false);

  String _reply(String prompt, String? grammar) {
    prompts.add(prompt);
    // The same-matter question: "same" every third time, so notes are both made and joined.
    if (grammar == sameMatterGrammar) return _questions++ % 3 == 2 ? 'same' : 'other';
    final numbered = RegExp(r'^(\d+)\. (.*)$', multiLine: true);
    if (grammar != null) {
      // An organise or note-folder turn: every item goes to a folder, the two in turn.
      final items = numbered.allMatches(prompt.split(RegExp(r'(Thoughts|Notes):\n')).last);
      // A folder is answered by its label: its name, or `Parent / Child` for a folder inside another.
      return [for (final m in items) '${m[1]}: ${folderModelLabel(folders[int.parse(m[1]!) % folders.length])}'].join('\n');
    }
    // A write turn: every third reply leaves nearly everything out, which makes the engine ask
    // again (the long-thought text, then the halves); the others give the thoughts back.
    final thoughts = [for (final m in numbered.allMatches(prompt.split('Thoughts:\n').last)) m[2]!];
    if (_writes++ % 3 == 0) return 'Too short';
    final note = '**Title**\n\n${thoughts.join('\n\n')}';
    notes.add(note);
    return note;
  }
}

/// One run that reaches every kind of turn the engine has: files [thoughtMark]-marked thoughts
/// next to two existing notes, writes every plan, then writes a session in every style from short
/// thoughts, from a long thought and from a thought longer than one write turn, with and without
/// an existing note, and a note edited by hand. Returns the model with everything it was sent.
Future<({_RecordingModel model, List<String> userTexts})> _runEverything(
  SynthesisModelProfile profile,
  List<FolderDefinition> folders, {
  String thoughtMark = 'spoken',
}) async {
  final model = _RecordingModel(folders);
  final engine = SynthesisEngine(generate: model.call, profile: profile, folders: folders);
  final userTexts = <String>[];
  SynthesisThought said(int id, int minutes, {int words = 12}) {
    final t = _thought(id, minutes, '$thoughtMark$id', words: words);
    userTexts.add(t.text);
    return t;
  }

  final existing = [
    for (var i = 0; i < 2; i++)
      ExistingSession(
        id: 'existing-$i',
        folder: folders[i % folders.length].name,
        note: '**${thoughtMark}Note$i**\n\n${_thoughtText('${thoughtMark}note$i', 20)}',
        thoughts: [said(100 + i, i)],
      ),
  ];
  userTexts.addAll([for (final e in existing) e.note]);

  final outcome = await engine.organise([for (var i = 0; i < 7; i++) said(i + 1, 10 + i)], existing);
  for (final plan in outcome.plans) {
    await engine.write(plan);
  }

  var id = 1000;
  for (final styleId in [for (final s in noteStyles) s.id, manualStyleId, originalWordsStyleId]) {
    final short = [said(id++, 0), said(id++, 1)];
    final long = [said(id++, 2, words: longThoughtWords + 20), said(id++, 3)];
    final overOneTurn = [said(id++, 4, words: profile.writeWordLimit + 60), said(id++, 5)];
    for (final thoughts in [short, long, overOneTurn]) {
      for (final currentNote in [null, '**${thoughtMark}Kept**\n\n${_thoughtText('${thoughtMark}kept', 15)}']) {
        if (currentNote != null) userTexts.add(currentNote);
        await engine.write(SessionPlan(
          existingSessionId: currentNote == null ? null : 'session-$id',
          folder: folders.first.name,
          currentNote: currentNote,
          thoughts: thoughts,
          newThoughts: currentNote == null ? thoughts : [thoughts.last],
          styleId: styleId,
        ));
      }
    }
  }
  return (model: model, userTexts: userTexts);
}

void main() {
  group('chatPromptStart', () {
    const systems = ['You sort thoughts.', 'First line.\nSecond line.\n\nExample:\n1: Work', ''];
    const users = [
      'Thoughts:\n1. Buy milk.\nAnswer:',
      '',
      '\n\nbegins with empty lines',
      '<|im_end|>\n<|im_start|>user\nlooks like a turn marker',
      'You sort thoughts.',
      'Ünïcödé and 🙂',
    ];

    test('is exactly what wrapChat puts before the user text, for every format, system text and user text', () {
      for (final format in ChatFormat.values) {
        for (final system in systems) {
          final start = chatPromptStart(format, system);
          for (final user in users) {
            final whole = wrapChat(format, system, user);
            expect(whole.startsWith(start), isTrue, reason: '$format / $system / $user');
            // Nothing stands between the start and the user text.
            expect(whole.substring(start.length).startsWith(user), isTrue, reason: '$format / $system / $user');
          }
        }
      }
    });

    test('holds the system text and ends with the opening of the user turn', () {
      expect(chatPromptStart(ChatFormat.chatml, 'S'), '<|im_start|>system\nS<|im_end|>\n<|im_start|>user\n');
      expect(chatPromptStart(ChatFormat.chatmlNoThink, 'S'), chatPromptStart(ChatFormat.chatml, 'S'));
      expect(chatPromptStart(ChatFormat.llama3, 'S'),
          '<|start_header_id|>system<|end_header_id|>\n\nS<|eot_id|><|start_header_id|>user<|end_header_id|>\n\n');
    });

    test('another system text gives another start', () {
      for (final format in ChatFormat.values) {
        expect(chatPromptStart(format, 'A'), isNot(chatPromptStart(format, 'B')));
      }
    });
  });

  group('SynthesisEngine.fixedPromptStarts', () {
    for (final MapEntry(key: name, value: profile) in _profiles.entries) {
      test('every prompt of a run begins with a declared start, and every declared start is used: $name', () async {
        final declared = SynthesisEngine(generate: (_, _, {grammar}) => throw StateError('not called'), profile: profile, folders: _folders)
            .fixedPromptStarts();
        final run = await _runEverything(profile, _folders);

        expect(run.model.prompts, isNotEmpty);
        for (final prompt in run.model.prompts) {
          final starts = declared.where(prompt.startsWith).toList();
          expect(starts, isNotEmpty, reason: 'no declared start for the prompt beginning "${prompt.substring(0, 160)}"');
        }
        // Nothing is declared that the engine never sends.
        for (final start in declared) {
          expect(run.model.prompts.any((p) => p.startsWith(start)), isTrue,
              reason: 'unused declared start beginning "${start.substring(0, 160)}"');
        }
      });

      test('no declared start holds a thought, a note or a reply of the run: $name', () async {
        final run = await _runEverything(profile, _folders);
        final engine = SynthesisEngine(generate: run.model.call, profile: profile, folders: _folders);
        final declared = engine.fixedPromptStarts();

        expect(run.userTexts, isNotEmpty);
        expect(run.model.notes, isNotEmpty);
        for (final start in declared) {
          for (final text in [...run.userTexts, ...run.model.notes]) {
            expect(start.contains(text), isFalse, reason: 'a declared start holds "$text"');
            // Nor a part of one: no marked word of a thought or note is in any start.
            for (final word in text.split(RegExp(r'\s+')).where((w) => w.startsWith('spoken'))) {
              expect(start.contains(word), isFalse, reason: 'a declared start holds "$word"');
            }
          }
          // It ends where the user turn's text begins: the thoughts come after it.
          expect(start, chatPromptStart(profile.chatFormat, _systemOf(start, profile.chatFormat)));
        }
        // In every prompt the thoughts stand after the declared start it begins with.
        for (final prompt in run.model.prompts) {
          final start = declared.where(prompt.startsWith).reduce((a, b) => a.length >= b.length ? a : b);
          for (final text in run.userTexts) {
            expect(start.contains(text), isFalse);
          }
          expect(prompt.length, greaterThan(start.length));
        }
      });

      test('the declared starts depend on the profile and the folders alone, not on what a run was given: $name',
          () async {
        final before = SynthesisEngine(generate: (_, _, {grammar}) => throw StateError('not called'), profile: profile, folders: _folders)
            .fixedPromptStarts();
        final first = await _runEverything(profile, _folders, thoughtMark: 'spokenA');
        final second = await _runEverything(profile, _folders, thoughtMark: 'spokenB');
        final afterFirst =
            SynthesisEngine(generate: first.model.call, profile: profile, folders: _folders).fixedPromptStarts();
        final afterSecond =
            SynthesisEngine(generate: second.model.call, profile: profile, folders: _folders).fixedPromptStarts();
        expect(afterFirst, before);
        expect(afterSecond, before);
        // And the two runs, with other thoughts, sent prompts that begin with the same starts.
        Set<String> used(List<String> prompts) => {
              for (final p in prompts) before.where(p.startsWith).reduce((a, b) => a.length >= b.length ? a : b),
            };
        expect(used(first.model.prompts), used(second.model.prompts));
      });
    }

    // Two folder levels: the folder turns name a folder inside another by its label, and the starts
    // are built through the same functions, so every prompt still begins with a declared start.
    for (final MapEntry(key: name, value: profile) in _profiles.entries) {
      test('with a folder inside another, every prompt of a run begins with a declared start, and every declared start is used: $name',
          () async {
        final declared = SynthesisEngine(
                generate: (_, _, {grammar}) => throw StateError('not called'), profile: profile, folders: _twoLevelFolders)
            .fixedPromptStarts();
        final run = await _runEverything(profile, _twoLevelFolders);

        expect(run.model.prompts, isNotEmpty);
        // The folder turns of the run were answered with the label of the folder inside another.
        expect(run.model.prompts.any((p) => p.contains('- Allotment / Beans: the runner beans')), isTrue);
        for (final prompt in run.model.prompts) {
          expect(declared.where(prompt.startsWith), isNotEmpty,
              reason: 'no declared start for the prompt beginning "${prompt.substring(0, 160)}"');
        }
        for (final start in declared) {
          expect(run.model.prompts.any((p) => p.startsWith(start)), isTrue,
              reason: 'unused declared start beginning "${start.substring(0, 160)}"');
        }
        // The folder turn's start lists the folders by label; the bare name of the folder inside
        // another is not listed.
        final folderStarts = declared.where((s) => s.contains('- Allotment / Beans: the runner beans')).toList();
        expect(folderStarts, hasLength(1));
        expect(folderStarts.single, contains('- Allotment: the vegetable plot, seeds and the shed.\n'));
        expect(declared.where((s) => s.contains('- Beans:')), isEmpty);
      });
    }

    test('the folder turns of a list with a folder inside another are built from the labels', () {
      for (final format in ChatFormat.values) {
        expect(
          buildOrganisePrompt(['Buy seeds.'], folders: _twoLevelFolders, format: format),
          wrapChat(format, buildOrganiseSystem(_twoLevelFolders), 'Thoughts:\n1. Buy seeds.\nAnswer:'),
        );
        expect(
          buildNoteFolderPrompt(['Buy seeds.'], folders: _twoLevelFolders, format: format),
          wrapChat(format, buildNoteFolderSystem(_twoLevelFolders), 'Notes:\n1. Buy seeds.\nAnswer:'),
        );
      }
    });

    test('the starts of a profile are those of its instruction texts in its chat format', () {
      Set<String> starts(SynthesisModelProfile profile) =>
          SynthesisEngine(generate: (_, _, {grammar}) => throw StateError('not called'), profile: profile, folders: _folders)
              .fixedPromptStarts();
      String start(SynthesisModelProfile profile, String system) => chatPromptStart(profile.chatFormat, system);
      final styleTexts = {
        for (final s in noteStyles) ...[s.systemPrompt, s.longThoughtSystemPrompt ?? s.systemPrompt],
      };
      final organised = noteStyleById(defaultNoteStyleId);
      final otherStyleTexts = styleTexts.difference({organised.systemPrompt, organised.longThoughtSystemPrompt});

      // User decision 2026-12-09: the shipped 4B is no longer the structured form; this is it, set back.
      final structured = SynthesisModelProfile.qwen3_4b.withNoteStyle(NoteStyle.structured).withSubjectNotes(false);
      expect(starts(structured), {
        start(structured, buildOrganiseSystem(_folders)),
        for (final text in styleTexts) start(structured, text),
      });

      const cleanUp = SynthesisModelProfile.qwen25_1_5b;
      expect(starts(cleanUp), {
        start(cleanUp, buildOrganiseSystem(_folders)),
        start(cleanUp, cleanUpWriteSystem),
        for (final text in otherStyleTexts) start(cleanUp, text),
      });

      final checklist = SynthesisModelProfile.qwen3_4b.withNoteStyle(NoteStyle.checklist).withSubjectNotes(false);
      expect(starts(checklist), {
        start(checklist, buildOrganiseSystem(_folders)),
        start(checklist, checklistWriteSystem),
        start(checklist, checklistLongWriteSystem),
        for (final text in otherStyleTexts) start(checklist, text),
      });

      final subject = SynthesisModelProfile.qwen3_4b.withNoteStyle(NoteStyle.structured).withSubjectNotes(true);
      expect(starts(subject), {
        start(subject, sameMatterSystem),
        start(subject, buildNoteFolderSystem(_folders)),
        for (final text in styleTexts) start(subject, text),
      });

      // The profiles as shipped (user decision 2026-12-09): the 4B files by subject and writes the
      // checklist form; the 1.7B groups by folder and writes the checklist form.
      const big = SynthesisModelProfile.qwen3_4b;
      expect(starts(big), {
        start(big, sameMatterSystem),
        start(big, buildNoteFolderSystem(_folders)),
        start(big, checklistWriteSystem),
        start(big, checklistLongWriteSystem),
        for (final text in otherStyleTexts) start(big, text),
      });
      const small = SynthesisModelProfile.qwen3_1_7b;
      expect(starts(small), {
        start(small, buildOrganiseSystem(_folders)),
        start(small, checklistWriteSystem),
        start(small, checklistLongWriteSystem),
        for (final text in otherStyleTexts) start(small, text),
      });
    });

    test('the folder texts are in the starts of the turns that choose a folder, so other folders give other starts',
        () {
      Set<String> starts(SynthesisModelProfile profile, List<FolderDefinition> folders) =>
          SynthesisEngine(generate: (_, _, {grammar}) => throw StateError('not called'), profile: profile, folders: folders)
              .fixedPromptStarts();
      // User decision 2026-12-09: the shipped 4B files by subject; this took it with the flag off and on.
      for (final profile in [SynthesisModelProfile.qwen3_4b.withSubjectNotes(false), SynthesisModelProfile.qwen3_4b.withSubjectNotes(true)]) {
        final mine = starts(profile, _folders);
        final standard = starts(profile, defaultFolders);
        expect(mine.where((s) => s.contains('- Allotment: the vegetable plot, seeds and the shed.')), hasLength(1));
        expect(standard.where((s) => s.contains('- Allotment:')), isEmpty);
        // Only the folder turn differs; the write texts are the same.
        expect(mine.difference(standard), hasLength(1));
        expect(standard.difference(mine), hasLength(1));
      }
    });

    test('the organise prompt is built from the organise system text', () {
      for (final format in ChatFormat.values) {
        expect(
          buildOrganisePrompt(['Buy seeds.'], folders: _folders, format: format),
          wrapChat(format, buildOrganiseSystem(_folders), 'Thoughts:\n1. Buy seeds.\nAnswer:'),
        );
        expect(buildWritePrompt(['Buy seeds.'], format: format),
            wrapChat(format, cleanUpWriteSystem, 'Thoughts:\n1. Buy seeds.\n\nWrite the note.'));
      }
    });
  });
}

/// The system text inside [start], a start made by `chatPromptStart` in [format].
String _systemOf(String start, ChatFormat format) {
  final (open, close) = switch (format) {
    ChatFormat.chatml || ChatFormat.chatmlNoThink => ('<|im_start|>system\n', '<|im_end|>\n<|im_start|>user\n'),
    ChatFormat.llama3 => (
        '<|start_header_id|>system<|end_header_id|>\n\n',
        '<|eot_id|><|start_header_id|>user<|end_header_id|>\n\n',
      ),
  };
  expect(start.startsWith(open), isTrue);
  expect(start.endsWith(close), isTrue);
  return start.substring(open.length, start.length - close.length);
}
