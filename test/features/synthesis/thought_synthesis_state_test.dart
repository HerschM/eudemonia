import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/failed_synthesis_thoughts.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_retry.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';

// Round 8, decision 2 (the user's review of 2026-12-12: "Thoughts that couldn't be synthesised should be
// marked as failed after a synthesis failure"; "the failed thoughts should not always keep showing '1
// thought pending synthesis'"): a thought Synthesis could not write is a stored state.
Note _thought(
  String text, {
  ThoughtState state = ThoughtState.processed,
  String? reason,
  int attempts = 0,
  String corrected = '',
}) =>
    Note(rawText: text, correctedText: corrected.isEmpty && text.isNotEmpty ? text : corrected, state: state, failureReason: reason)
      ..synthesisAttempts = attempts;

void main() {
  group('the codes', () {
    test('are the stored strings the screens and the next build read', () {
      expect(synthesisFailureReply, 'synthesis:reply');
      expect(synthesisFailureStopped, 'synthesis:stopped');
    });
  });

  group('isSynthesisFailed and isWaitingForSynthesis', () {
    test('a processed thought with either code is failed and not waiting', () {
      for (final reason in [synthesisFailureReply, synthesisFailureStopped]) {
        final n = _thought('a', reason: reason);
        expect(isSynthesisFailed(n), isTrue, reason: reason);
        expect(isWaitingForSynthesis(n), isFalse, reason: reason);
      }
    });

    test('a processed thought with a text and no code is waiting and not failed', () {
      final n = _thought('a');
      expect(isSynthesisFailed(n), isFalse);
      expect(isWaitingForSynthesis(n), isTrue);
    });

    test('the text is the corrected text, else the transcript; a blank one never waits', () {
      expect(isWaitingForSynthesis(Note(rawText: 'spoken', correctedText: '')), isTrue);
      expect(isWaitingForSynthesis(Note(rawText: '', correctedText: 'typed')), isTrue);
      expect(isWaitingForSynthesis(Note(rawText: 'spoken', correctedText: '  \n')), isFalse,
          reason: 'a corrected text of blanks is the text that is read');
      expect(isWaitingForSynthesis(Note(rawText: '', correctedText: '')), isFalse);
      expect(synthesisThoughtText(Note(rawText: 'spoken', correctedText: '')), 'spoken');
      expect(synthesisThoughtText(Note(rawText: 'spoken', correctedText: 'fixed')), 'fixed');
    });

    test('only a processed thought can be failed or waiting: a code on another state means nothing', () {
      for (final state in [ThoughtState.synthesized, ThoughtState.failed, ThoughtState.enqueued]) {
        final n = _thought('a', state: state, reason: synthesisFailureReply);
        expect(isSynthesisFailed(n), isFalse, reason: '$state');
        expect(isWaitingForSynthesis(n), isFalse, reason: '$state');
      }
      expect(isWaitingForSynthesis(_thought('a', state: ThoughtState.synthesized)), isFalse);
    });

    test('another failure reason of a processed thought is not a synthesis failure', () {
      final n = _thought('a', reason: 'Model crashed.');
      expect(isSynthesisFailed(n), isFalse);
      expect(isWaitingForSynthesis(n), isTrue);
    });
  });

  group('isSynthesisCandidate', () {
    test('takes a waiting thought below the limit, for a manual and an automatic run alike', () {
      for (final manual in [false, true]) {
        expect(isSynthesisCandidate(_thought('a'), manual: manual), isTrue);
        expect(isSynthesisCandidate(_thought('a', attempts: 2), manual: manual), isTrue);
        expect(isSynthesisCandidate(_thought('a', attempts: 3), manual: manual), isFalse, reason: 'at the limit');
        expect(isSynthesisCandidate(_thought('a', attempts: 1), manual: manual, maxAttempts: 1), isFalse);
        expect(isSynthesisCandidate(_thought('a', reason: synthesisFailureReply), manual: manual), isFalse);
        expect(isSynthesisCandidate(_thought('a', reason: synthesisFailureStopped), manual: manual), isFalse);
        expect(isSynthesisCandidate(_thought('a', state: ThoughtState.synthesized), manual: manual), isFalse);
      }
    });
  });

  group('the counts', () {
    late NotesRepository repo;
    late ProviderContainer container;

    setUp(() async {
      repo = NotesRepository();
      await repo.saveNote(_thought('fresh'));
      await repo.saveNote(_thought('tried once', attempts: 1));
      await repo.saveNote(_thought('reply', reason: synthesisFailureReply, attempts: 1));
      await repo.saveNote(_thought('stopped', reason: synthesisFailureStopped, attempts: 3));
      await repo.saveNote(_thought('written', state: ThoughtState.synthesized));
      await repo.saveNote(_thought('not transcribed', state: ThoughtState.failed, reason: synthesisFailureReply));
      await repo.saveNote(_thought(''));
      container = ProviderContainer(overrides: [notesRepositoryProvider.overrideWithValue(repo)]);
      addTearDown(container.dispose);
    });

    test('the ready count leaves out the failed thoughts, of both codes', () async {
      expect(await container.read(rawNotesReadyToClusterCountProvider.future), 2);
    });

    test('the failed count has both codes, and neither a waiting nor a written nor an untranscribed thought', () async {
      expect(await container.read(failedSynthesisThoughtsCountProvider.future), 2);
    });

    test('both follow the thoughts when one fails or is retried', () async {
      expect(await container.read(rawNotesReadyToClusterCountProvider.future), 2);
      final fresh = (await repo.getAllNotes()).firstWhere((n) => n.rawText == 'fresh');
      fresh.failureReason = synthesisFailureReply;
      await repo.saveNote(fresh);
      container.invalidate(rawNotesReadyToClusterCountProvider);
      container.invalidate(failedSynthesisThoughtsCountProvider);
      expect(await container.read(rawNotesReadyToClusterCountProvider.future), 1);
      expect(await container.read(failedSynthesisThoughtsCountProvider.future), 3);
    });
  });

  group('a new text on a thought', () {
    late NotesRepository repo;
    var changes = 0;

    Future<Note> store(Note n) async {
      await repo.saveNote(n);
      return n;
    }

    setUp(() {
      changes = 0;
      repo = NotesRepository(onChanged: () => changes++);
    });

    test('clears a failure and the attempts: the thought waits again', () async {
      for (final reason in [synthesisFailureReply, synthesisFailureStopped]) {
        final n = await store(_thought('old text', reason: reason, attempts: 3));
        await repo.updateNoteText(n.id, 'new text');
        final r = (await repo.getNoteById(n.id))!;
        expect(r.correctedText, 'new text', reason: reason);
        expect(r.failureReason, isNull, reason: reason);
        expect(r.synthesisAttempts, 0, reason: reason);
        expect(isWaitingForSynthesis(r), isTrue, reason: reason);
      }
    });

    test('also clears the attempts of a thought that has not failed yet', () async {
      final n = await store(_thought('old text', attempts: 2));
      await repo.updateNoteText(n.id, 'new text');
      expect((await repo.getNoteById(n.id))!.synthesisAttempts, 0);
    });

    test('the same text, as a run reads it, clears nothing', () async {
      final n = await store(_thought('same text', reason: synthesisFailureReply, attempts: 1));
      await repo.updateNoteText(n.id, 'same text');
      var r = (await repo.getNoteById(n.id))!;
      expect(r.failureReason, synthesisFailureReply);
      expect(r.synthesisAttempts, 1);

      // An empty correction falls back to the transcript, which is the text that was read.
      final spoken = await store(Note(rawText: 'spoken', correctedText: '', failureReason: synthesisFailureStopped)
        ..synthesisAttempts = 3);
      await repo.updateNoteText(spoken.id, '');
      r = (await repo.getNoteById(spoken.id))!;
      expect(r.failureReason, synthesisFailureStopped);
      expect(r.synthesisAttempts, 3);
      await repo.updateNoteText(spoken.id, 'spoken');
      expect((await repo.getNoteById(spoken.id))!.failureReason, synthesisFailureStopped);
    });

    test('a correction emptied to fall back to a different transcript is a new text', () async {
      final n = await store(Note(rawText: 'what was heard', correctedText: 'what I meant', failureReason: synthesisFailureReply)
        ..synthesisAttempts = 1);
      await repo.updateNoteText(n.id, '');
      final r = (await repo.getNoteById(n.id))!;
      expect(r.failureReason, isNull);
      expect(r.synthesisAttempts, 0);
    });

    test('leaves a thought that is not processed as it is, and tells the screens once', () async {
      final failedTranscription =
          await store(_thought('old', state: ThoughtState.failed, reason: 'Model crashed.', attempts: 1));
      final before = changes;
      await repo.updateNoteText(failedTranscription.id, 'new');
      final r = (await repo.getNoteById(failedTranscription.id))!;
      expect(r.correctedText, 'new');
      expect(r.failureReason, 'Model crashed.');
      expect(r.synthesisAttempts, 1);
      expect(changes, before + 1);
    });
  });

  group('SynthesisRetry', () {
    late NotesRepository repo;
    late SynthesisRetry retry;
    late List<Note> stored;

    setUp(() async {
      repo = NotesRepository();
      retry = SynthesisRetry(notes: repo);
      for (final n in [
        _thought('reply', reason: synthesisFailureReply, attempts: 1),
        _thought('stopped', reason: synthesisFailureStopped, attempts: 3),
        _thought('waiting', attempts: 2),
        _thought('written', state: ThoughtState.synthesized),
        _thought('not transcribed', state: ThoughtState.failed, reason: 'Model crashed.', attempts: 1),
      ]) {
        await repo.saveNote(n);
      }
      stored = await repo.getAllNotes();
    });

    Note byText(String text) => stored.firstWhere((n) => n.rawText == text);

    test('retryThought clears the failure and the attempts of one failed thought, and says 1', () async {
      expect(await retry.retryThought(byText('stopped').id), 1);

      final r = (await repo.getNoteById(byText('stopped').id))!;
      expect(r.failureReason, isNull);
      expect(r.synthesisAttempts, 0);
      expect(isWaitingForSynthesis(r), isTrue);
      expect(isSynthesisFailed((await repo.getNoteById(byText('reply').id))!), isTrue, reason: 'the others are left');
    });

    test('retryThought does nothing, and says 0, for a thought that is not failed or does not exist', () async {
      for (final text in ['waiting', 'written', 'not transcribed']) {
        expect(await retry.retryThought(byText(text).id), 0, reason: text);
      }
      expect(await retry.retryThought(987654), 0);
      expect((await repo.getNoteById(byText('waiting').id))!.synthesisAttempts, 2);
      final untranscribed = (await repo.getNoteById(byText('not transcribed').id))!;
      expect(untranscribed.failureReason, 'Model crashed.');
      expect(untranscribed.synthesisAttempts, 1);
    });

    test('retryAllFailed clears every failed thought and says how many, leaving the others alone', () async {
      expect(await retry.retryAllFailed(), 2);

      final all = await repo.getAllNotes();
      expect(all.where(isSynthesisFailed), isEmpty);
      expect(all.where(isWaitingForSynthesis).map((n) => n.rawText), unorderedEquals(['reply', 'stopped', 'waiting']));
      expect(all.firstWhere((n) => n.rawText == 'reply').synthesisAttempts, 0);
      expect(all.firstWhere((n) => n.rawText == 'stopped').synthesisAttempts, 0);
      expect(all.firstWhere((n) => n.rawText == 'waiting').synthesisAttempts, 2);
      expect(all.firstWhere((n) => n.rawText == 'written').state, ThoughtState.synthesized);

      expect(await retry.retryAllFailed(), 0, reason: 'nothing left to clear');
    });

    test('the provider builds it on the notes of the app, and a retry tells the screens', () async {
      var changes = 0;
      final observed = NotesRepository(onChanged: () => changes++);
      await observed.saveNote(_thought('a', reason: synthesisFailureReply));
      final container = ProviderContainer(overrides: [notesRepositoryProvider.overrideWithValue(observed)]);
      addTearDown(container.dispose);
      final before = changes;

      expect(await container.read(synthesisRetryProvider).retryAllFailed(), 1);

      expect(changes, greaterThan(before));
    });
  });
}
