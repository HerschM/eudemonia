import 'package:eudaemonia/features/synthesis/domain/checklist_prompts.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/subject_prompts.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_engine.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_prompts.dart';
import 'package:flutter_test/flutter_test.dart';

// TASK-151, measured with the real library: reading every fixed start of the profile (13 for the shipped 4B)
// saves 13 files of about 145 KB per token, the store's limit (400 MiB at the time, 600 MiB since 2026-12-12) removes the least recently used as it
// goes, and the readings a run needs first were gone at the end. The preparation reads only the starts the
// first runs of a new user meet, the least important first and the organised note's text last.

SynthesisEngine _engine(SynthesisModelProfile profile, List<FolderDefinition> folders) =>
    SynthesisEngine(generate: (_, _, {grammar}) => throw StateError('not called'), profile: profile, folders: folders);

String _start(SynthesisModelProfile profile, String system) => chatPromptStart(profile.chatFormat, system);

String _styleStart(SynthesisModelProfile profile, String id) =>
    _start(profile, noteStyleById(id).systemPromptFor(longThought: false));

const _asOrganised = [
  FolderDefinition(name: 'Allotment', description: 'the vegetable plot, seeds and the shed.'),
  FolderDefinition(name: 'Choir', description: 'rehearsals and concerts.'),
  FolderDefinition(name: 'Letters', description: 'what is posted.', defaultStyleId: originalWordsStyleId),
];

final Map<String, SynthesisModelProfile> _profiles = {
  'Qwen2.5 1.5B (clean-up form)': SynthesisModelProfile.qwen25_1_5b,
  'Qwen3 4B as shipped (by subject, checklist)': SynthesisModelProfile.qwen3_4b,
  'Qwen3 1.7B as shipped': SynthesisModelProfile.qwen3_1_7b,
  'Qwen3 4B structured, by folder': SynthesisModelProfile.qwen3_4b.withNoteStyle(NoteStyle.structured).withSubjectNotes(false),
  'Qwen3 4B structured, by subject': SynthesisModelProfile.qwen3_4b.withNoteStyle(NoteStyle.structured).withSubjectNotes(true),
  'Qwen3 4B checklist, by folder': SynthesisModelProfile.qwen3_4b.withNoteStyle(NoteStyle.checklist).withSubjectNotes(false),
};

void main() {
  group('SynthesisEngine.promptStartsOfAnOrdinaryRun', () {
    test('the shipped 4B with the starter folders: the diary text, the folder text, the same-matter text, then the organised '
        'checklist text, four in all', () {
      const profile = SynthesisModelProfile.qwen3_4b;

      final starts = _engine(profile, defaultFolders).promptStartsOfAnOrdinaryRun();

      expect(starts, [
        _styleStart(profile, 'journal'),
        _start(profile, buildNoteFolderSystem(defaultFolders)),
        _start(profile, sameMatterSystem),
        _start(profile, checklistWriteSystem),
      ]);
      // The shipped profile has more fixed starts than these: the long variants, the other styles.
      expect(_engine(profile, defaultFolders).fixedPromptStarts().length, greaterThan(starts.length));
    });

    test('a profile that does not file by subject has no same-matter text, and its folder text is the organise turn', () {
      const profile = SynthesisModelProfile.qwen3_1_7b;
      expect(profile.subjectNotes, isFalse);

      final starts = _engine(profile, defaultFolders).promptStartsOfAnOrdinaryRun();

      expect(starts, [
        _styleStart(profile, 'journal'),
        _start(profile, buildOrganiseSystem(defaultFolders)),
        _start(profile, checklistWriteSystem),
      ]);
      expect(starts, isNot(contains(_start(profile, sameMatterSystem))));
    });

    test('the organised text is the profile\'s own form: clean-up, checklist or structured, never the long-thought variant', () {
      final cleanUp = SynthesisModelProfile.qwen25_1_5b;
      final structured = SynthesisModelProfile.qwen3_4b.withNoteStyle(NoteStyle.structured).withSubjectNotes(false);
      final organised = noteStyleById(defaultNoteStyleId);

      expect(_engine(cleanUp, defaultFolders).promptStartsOfAnOrdinaryRun().last, _start(cleanUp, cleanUpWriteSystem));
      expect(_engine(structured, defaultFolders).promptStartsOfAnOrdinaryRun().last,
          _start(structured, organised.systemPromptFor(longThought: false)));
      expect(_engine(structured, defaultFolders).promptStartsOfAnOrdinaryRun(),
          isNot(contains(_start(structured, organised.systemPromptFor(longThought: true)))));
      const shipped = SynthesisModelProfile.qwen3_4b;
      expect(_engine(shipped, defaultFolders).promptStartsOfAnOrdinaryRun(),
          isNot(contains(_start(shipped, checklistLongWriteSystem))));
    });

    test('folders whose defaults are all organised or Original words add no style text', () {
      const profile = SynthesisModelProfile.qwen3_4b;

      final starts = _engine(profile, _asOrganised).promptStartsOfAnOrdinaryRun();

      expect(starts, [
        _start(profile, buildNoteFolderSystem(_asOrganised)),
        _start(profile, sameMatterSystem),
        _start(profile, checklistWriteSystem),
      ]);
    });

    test('two folders with the same default style give its text once; other styles follow in the order of the folders', () {
      const profile = SynthesisModelProfile.qwen3_4b;
      const folders = [
        FolderDefinition(name: 'Diary', description: 'days.', defaultStyleId: 'journal'),
        FolderDefinition(name: 'Plans', description: 'to do.', defaultStyleId: 'bullets'),
        FolderDefinition(name: 'Feelings', description: 'moods.', defaultStyleId: 'journal'),
        FolderDefinition(name: 'Tidy', description: 'order.'),
        FolderDefinition(name: 'Short', description: 'brief.', defaultStyleId: 'concise'),
      ];

      final starts = _engine(profile, folders).promptStartsOfAnOrdinaryRun();

      expect(starts, [
        _styleStart(profile, 'journal'),
        _styleStart(profile, 'bullets'),
        _styleStart(profile, 'concise'),
        _start(profile, buildNoteFolderSystem(folders)),
        _start(profile, sameMatterSystem),
        _start(profile, checklistWriteSystem),
      ]);
      expect(starts.toSet(), hasLength(starts.length));
    });

    test('a folder default that is no style the app knows reads as organised and adds no text', () {
      const profile = SynthesisModelProfile.qwen3_4b;
      const folders = [
        FolderDefinition(name: 'Odd', description: 'a damaged value.', defaultStyleId: 'no-such-style'),
        FolderDefinition(name: 'Own', description: 'by hand.', defaultStyleId: ownWordsStyleId),
      ];

      expect(_engine(profile, folders).promptStartsOfAnOrdinaryRun(), [
        _start(profile, buildNoteFolderSystem(folders)),
        _start(profile, sameMatterSystem),
        _start(profile, checklistWriteSystem),
      ]);
    });

    test('the organised text is last, whatever the folders: it is the one every run needs', () {
      for (final MapEntry(key: name, value: profile) in _profiles.entries) {
        for (final folders in [defaultFolders, _asOrganised]) {
          final starts = _engine(profile, folders).promptStartsOfAnOrdinaryRun();
          final organised = switch (profile.noteStyle) {
            NoteStyle.cleanUp => cleanUpWriteSystem,
            NoteStyle.checklist => checklistWriteSystem,
            NoteStyle.structured => noteStyleById(defaultNoteStyleId).systemPromptFor(longThought: false),
          };
          expect(starts.last, _start(profile, organised), reason: name);
        }
      }
    });

    test('every start of it is one of the fixed starts a run declares, and none is repeated', () {
      const many = [
        FolderDefinition(name: 'Diary', description: 'days.', defaultStyleId: 'journal'),
        FolderDefinition(name: 'Plans', description: 'to do.', defaultStyleId: 'professional'),
        FolderDefinition(name: 'Short', description: 'brief.', defaultStyleId: 'concise'),
        FolderDefinition(name: 'Letters', description: 'posted.', defaultStyleId: originalWordsStyleId),
      ];
      for (final MapEntry(key: name, value: profile) in _profiles.entries) {
        for (final folders in [defaultFolders, _asOrganised, many]) {
          final engine = _engine(profile, folders);
          final starts = engine.promptStartsOfAnOrdinaryRun();

          expect(starts, isNotEmpty, reason: name);
          expect(engine.fixedPromptStarts().containsAll(starts), isTrue, reason: name);
          expect(starts.toSet(), hasLength(starts.length), reason: name);
          // Fewer than every fixed start: that is the point of it.
          expect(starts.length, lessThan(engine.fixedPromptStarts().length), reason: name);
        }
      }
    });

    test('depends on the profile and the folders alone, and holds no thought', () {
      const profile = SynthesisModelProfile.qwen3_4b;
      final engine = _engine(profile, defaultFolders);

      expect(engine.promptStartsOfAnOrdinaryRun(), engine.promptStartsOfAnOrdinaryRun());
      expect(_engine(profile, defaultFolders).promptStartsOfAnOrdinaryRun(), engine.promptStartsOfAnOrdinaryRun());
      expect(_engine(profile, _asOrganised).promptStartsOfAnOrdinaryRun(),
          isNot(engine.promptStartsOfAnOrdinaryRun()), reason: 'the folders are in the folder text');
    });
  });
}
