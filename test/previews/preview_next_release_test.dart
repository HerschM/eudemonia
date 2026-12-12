import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eudaemonia/features/ai_processing/llm_config.dart';
import 'package:eudaemonia/features/ai_processing/prompt_readings_setup.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/data/journal_default_flag_store.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import '../../previews/preview_world.dart';
import '../../previews/synthesis_preview_data.dart';

/// The preview world on what the next release added to `lib/` (the checklist form of the shipped
/// profiles, the kept prompt readings, the one-time switch of the Journal folder, the offered
/// styles). The preview runs the production app on stand-ins and must never start a model, a
/// database or touch a file, whatever `lib/` gains.
void main() {
  group('the synthesis run of the preview writes the form the shipped profile writes', () {
    test('the shipped profile writes the checklist form (the form the preview note is checked against)', () {
      expect(SynthesisModelProfile.qwen3_4b.noteStyle, NoteStyle.checklist);
    });

    test('the waiting thoughts become one note: a title, the points, and what is to do as boxes under To do', () async {
      final container = await PreviewWorld.create(PreviewWorldSpec.populated());
      addTearDown(container.dispose);
      await container.read(foldersProvider.notifier).loaded;

      final result = await container.read(synthesisRunnerProvider).run(manual: true);
      expect(result, SynthesisRunResult.completed);

      final made = container.read(synthesisRepositoryProvider).firstWhere((c) => c.sequenceNumber == '#S-07');
      expect(made.folder, 'Uncategorized');
      expect(made.appliedStyleId, defaultNoteStyleId);
      expect(made.synthesizedContent.split('\n').first, '**New note**');
      // The first plain point is the opening line (the production arrangement); "Renew the passport ..."
      // is a thing to do, so a box.
      expect(
        made.synthesizedContent,
        '**New note**\n'
        '\n'
        'Maybe ask Sam whether the staging build can wait until Monday.\n'
        '\n'
        '**To do**\n'
        '- [ ] Renew the passport before the trip, the form takes three weeks.',
      );
    });
  });

  group('the synthesis run of the preview leaves a thought that could not be written alone', () {
    test('as the real run does (Round 8, decision 2): it stays processed and failed, and is in no note', () async {
      final container = await PreviewWorld.create(PreviewWorldSpec.populated());
      addTearDown(container.dispose);
      await container.read(foldersProvider.notifier).loaded;
      final before = (await container.read(notesRepositoryProvider).getAllNotes()).where(isSynthesisFailed).single;

      await container.read(synthesisRunnerProvider).run(manual: true);

      final after = (await container.read(notesRepositoryProvider).getNoteById(before.id))!;
      expect(isSynthesisFailed(after), isTrue);
      expect(
        [for (final c in container.read(synthesisRepositoryProvider)) for (final o in c.originNotes) o.id],
        isNot(contains(before.id)),
      );
    });
  });

  group('the mock data of the preview holds only what the pickers offer', () {
    test('every mock folder defaults to Organised, Journal entry or Original words (owner\'s decision 2026-12-09)', () {
      const offered = {...offeredNoteStyleIds, originalWordsStyleId};
      expect(offered, {'organised', 'journal', 'original'});
      for (final folder in SynthesisPreviewData.folders) {
        expect(offered, contains(folder.defaultStyleId), reason: folder.name);
      }
    });

    test('the Journal folder starts as a journal entry, as the default Journal folder does', () {
      expect(SynthesisPreviewData.folders.firstWhere((f) => f.name == 'Journal').defaultStyleId, 'journal');
    });
  });

  group('the preview world keeps what the production main() sets up out of the preview', () {
    test('the one-time switch of the Journal folder reads no shared preferences and changes no mock folder', () async {
      SharedPreferences.setMockInitialValues({});
      final container = await PreviewWorld.create(PreviewWorldSpec.populated());
      addTearDown(container.dispose);
      await container.read(foldersProvider.notifier).loaded;

      final flag = container.read(journalDefaultFlagStoreProvider);
      expect(flag, isA<InMemoryJournalDefaultFlagStore>());
      expect(await flag.isJournalSwitched(), isTrue, reason: 'nothing to switch: the mock folders are the preview\'s own');
      expect(
        [for (final f in container.read(foldersProvider)) (f.name, f.parent, f.defaultStyleId)],
        [for (final f in SynthesisPreviewData.folders) (f.name, f.parent, f.defaultStyleId)],
      );
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    });

    test('no prompt reading is kept and none is ever deleted from a disk, even where the app would name a directory', () async {
      final readings = await Directory.systemTemp.createTemp('preview_readings_');
      addTearDown(() {
        if (readings.existsSync()) readings.deleteSync(recursive: true);
      });
      final reading = File('${readings.path}/model-key/reading.bin')..createSync(recursive: true);

      final container = await PreviewWorld.create(PreviewWorldSpec.populated());
      addTearDown(container.dispose);
      expect(container.read(llmConfigProvider).promptReadingsDirectory, isNull);

      // Even if a configuration named a directory, as `main()` builds one, the cleaner deletes nothing.
      container.read(llmConfigProvider.notifier).updateConfig(LLMConfig(promptReadingsDirectory: readings.path));
      await container.read(promptReadingsCleanerProvider)();
      expect(reading.existsSync(), isTrue);
    });
  });
}
