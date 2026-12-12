import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_item.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import '../../previews/mock_data.dart';
import '../../previews/preview_world.dart';
import '../../previews/synthesis_preview_data.dart';

/// The mock data of the previews. Owner, 2026-12-08: the screens that had hand-made mock data (Capture,
/// Synthesis, Settings, the model setup) now run on production models; the mock capture notes, mock
/// synthesis clusters, style presets, pipeline status, settings config, folder manifestos and model
/// scenarios of the old previews are gone with them. What stays here are the design mocks of screens
/// that are not built, and the coherence of the one data set the production screens run on.
void main() {
  group('Design mocks data (Insights and Action, screens that are not built)', () {
    test('MockData provides Action commitments and Calendar Time Blocks', () {
      final actions = MockData.actionItems;
      expect(actions.isNotEmpty, isTrue);

      for (final action in actions) {
        expect(action.description.isNotEmpty, isTrue);
        expect(action.temporalAnchor, matches(r'^\d{2}/\d{2}\s\s\d{2}:\d{2}\s[AP]M$'));
        expect(['High', 'Normal', 'Low'], contains(action.urgency));
        expect(action.originSessionId.isNotEmpty, isTrue);
      }

      final blocks = MockData.calendarTimeBlocks;
      expect(blocks.isNotEmpty, isTrue);
      for (final block in blocks) {
        expect(block.title.isNotEmpty, isTrue);
        expect(block.timeRange.isNotEmpty, isTrue);
      }
    });

    test('MockData provides Insights emotional valence, topic density, and recurrent loops', () {
      final insights = MockData.insightsData;
      expect(insights.weeklyValence.length, equals(7));

      for (final day in insights.weeklyValence) {
        expect(day.valence, inInclusiveRange(-1.0, 1.0));
        expect(day.dayLabel.isNotEmpty, isTrue);
      }

      expect(insights.topicDensity.isNotEmpty, isTrue);
      expect(insights.recurrentPatterns.isNotEmpty, isTrue);
      for (final pattern in insights.recurrentPatterns) {
        expect(pattern.phrase.isNotEmpty, isTrue);
        expect(pattern.frequencyCount, greaterThan(1));
      }
    });
  });

  group('SynthesisPreviewData, the one data set of the app preview', () {
    final data = SynthesisPreviewData.build();

    test('every thought a note was written from is a stored thought with the same id, text, time and daily number', () {
      final stored = {for (final t in data.thoughts) t.id: t};
      for (final note in data.notes) {
        expect(note.originNotes, isNotEmpty, reason: note.clusterId);
        for (final origin in note.originNotes) {
          final thought = stored[origin.id];
          expect(thought, isNotNull, reason: '${note.clusterId}: thought ${origin.id}');
          expect(thought!.state, ThoughtState.synthesized);
          expect(thought.correctedText, origin.cleanedText);
          expect(thought.createdAt, origin.timestamp);
          expect(origin.formattedSequence, '#${thought.dailySequenceNumber.toString().padLeft(2, '0')}');
        }
      }
    });

    test('the daily numbers of a day run from 1 without a gap or a repeat, the queue included', () {
      final byDay = <String, List<int>>{};
      String dayOf(DateTime t) => '${t.year}-${t.month}-${t.day}';
      for (final t in data.thoughts) {
        byDay.putIfAbsent(dayOf(t.createdAt!), () => []).add(t.dailySequenceNumber!);
      }
      for (final q in data.queue) {
        byDay.putIfAbsent(dayOf(q.recordedAt), () => []).add(q.sequenceNumber!);
      }
      expect(byDay.length, 4, reason: 'today, yesterday and the two days before');
      for (final numbers in byDay.values) {
        expect(([...numbers]..sort()), [for (var i = 1; i <= numbers.length; i++) i]);
      }
    });

    test('the thoughts are in every state of Capture: written into a note, waiting, transcribing and failed', () {
      // Round 8, decision 4: was every processed thought (2); a thought Synthesis could not write is
      // processed too, and is counted apart.
      final waiting = data.thoughts.where(isWaitingForSynthesis).toList();
      expect(waiting, hasLength(2));
      expect(data.thoughts.where((t) => t.state == ThoughtState.processed), hasLength(3));
      expect(waiting.any((t) => t.isWritten), isTrue, reason: 'a typed thought waits too');
      expect(waiting.every((t) => !t.isRead), isTrue);
      expect(data.thoughts.where((t) => t.state == ThoughtState.synthesized && t.isWritten), isNotEmpty);
      expect(data.queue.map((q) => q.status), [AudioQueueStatus.failed, AudioQueueStatus.transcribing]);
      expect(data.queue.first.errorMessage, isNotEmpty);
      // The ids stay clear of the ones the in-memory notes store hands out to a new thought.
      expect(data.thoughts.every((t) => t.id >= 1000), isTrue);
      expect({for (final t in data.thoughts) t.id}, hasLength(data.thoughts.length));
    });

    // Round 8, answer r8-01 (2026-12-12): one mock note in the user's own words was added (the model could
    // not write it), so 17 notes became 18, and a note is organised or edited by hand or in its own words.
    test('the notes are every kind of card: unread, being rewritten, edited by hand, in their own words, a checklist, in a folder inside Work', () {
      final notes = data.notes;
      expect(notes, hasLength(18));
      expect({for (final n in notes) n.clusterId}, hasLength(18));
      expect(notes.where((n) => n.isUnread).map((n) => n.clusterId), ['n24', 'n23', 'n18']);
      expect(notes.where((n) => n.isReprocessing).map((n) => n.clusterId), ['n21']);
      expect(notes.where((n) => n.isHandEdited).map((n) => n.clusterId), ['n20']);
      expect(notes.where((n) => n.synthesizedContent.contains('- [ ]')).map((n) => n.clusterId), ['n23']);
      expect(notes.where((n) => n.folder == 'Atlas').map((n) => n.clusterId), ['n18', 'n15']);
      expect(notes.where((n) => n.folder == 'Billing').map((n) => n.clusterId), ['n13']);
      expect(notes.every((n) => SynthesisPreviewData.folderNames.contains(n.folder)), isTrue);
      expect(notes.every((n) => n.appliedStyleId == defaultNoteStyleId || n.isHandEdited || n.isOwnWords), isTrue);
      // The note in its own words is the model's title over the thought exactly as said, as a rebuild makes it.
      final own = notes.singleWhere((n) => n.isOwnWords);
      expect(own.clusterId, 'n25');
      expect(own.isUnread, isFalse);
      expect(own.originNotes, hasLength(1));
      expect(own.synthesizedContent,
          originalWordsNote('**Plumber visit**', [for (final o in own.originNotes) o.cleanedText]));
      for (final n in notes) {
        expect(n.sequenceNumber, matches(r'^#S-\d{2}$'));
      }
    });

    test('one thought is one Synthesis could not write: processed, with its reason, last of its day', () {
      final unwritten = data.thoughts.where(isSynthesisFailed).toList();
      expect(unwritten, hasLength(1));
      final thought = unwritten.single;
      expect(thought.failureReason, synthesisFailureReply);
      expect(thought.state, ThoughtState.processed);
      expect(thought.correctedText, isNotEmpty);
      expect(thought.originalAudioPath, isNotEmpty, reason: 'a voice thought: its recording can be played');
      expect(thought.isRead, isTrue);
      expect(isWaitingForSynthesis(thought), isFalse);
      final day = DateTime(thought.createdAt!.year, thought.createdAt!.month, thought.createdAt!.day);
      final sameDay = data.thoughts.where((t) {
        final at = t.createdAt!;
        return DateTime(at.year, at.month, at.day) == day && t.id != thought.id;
      });
      expect(sameDay, isNotEmpty);
      expect(sameDay.every((t) => t.createdAt!.isBefore(thought.createdAt!)), isTrue,
          reason: 'the daily numbers of the other thoughts are as they were; today\'s are untouched');
      expect(thought.createdAt!.isBefore(DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day)), isTrue,
          reason: 'under yesterday, below today\'s thoughts in the list');
    });

    test('every call builds fresh thoughts, so one world never changes another', () {
      final first = SynthesisPreviewData.build();
      final second = SynthesisPreviewData.build();
      first.thoughts.first.isRead = !second.thoughts.first.isRead;
      expect(first.thoughts.first.isRead, isNot(second.thoughts.first.isRead));
      expect(identical(first.thoughts.first, second.thoughts.first), isFalse);
    });
  });

  group('PreviewWorld, the app preview\'s container', () {
    test('fills the in-memory stores with the data set and publishes the queue', () async {
      final container = await PreviewWorld.create(PreviewWorldSpec.populated());
      addTearDown(container.dispose);
      final data = SynthesisPreviewData.build();

      expect(await container.read(notesRepositoryProvider).getAllNotes(), hasLength(data.thoughts.length));
      expect(container.read(synthesisRepositoryProvider), hasLength(data.notes.length));
      expect(container.read(queueItemsProvider), hasLength(2));
      expect(container.read(pendingQueueCountProvider), 1);
      expect(container.read(failedQueueCountProvider), 1);
    });

    test('a first launch has no thoughts, no notes and no queue', () async {
      final container = await PreviewWorld.create(PreviewWorldSpec.firstLaunch);
      addTearDown(container.dispose);

      expect(await container.read(notesRepositoryProvider).getAllNotes(), isEmpty);
      expect(container.read(synthesisRepositoryProvider), isEmpty);
      expect(container.read(queueItemsProvider), isEmpty);
    });
  });

  group('Model setup scenarios', () {
    test('cover nothing downloaded, speech downloading, 4B in use, a small phone and no fit', () {
      final scenarios = PreviewModelScenario.all;
      expect(scenarios.length, 5);
      expect(scenarios[0].availability, isEmpty);
      expect(scenarios[1].availability.values.single.fraction, greaterThan(0));
      expect(scenarios[2].selectedLanguageModelId, 'qwen3-4b');
      expect(scenarios[3].totalRamMb, lessThan(7000));
      expect(scenarios[3].totalRamMb, greaterThanOrEqualTo(5200));
      expect(scenarios[4].totalRamMb, lessThan(5200));
    });
  });
}
