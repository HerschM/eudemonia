import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/application/failed_synthesis_thoughts.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/presentation/notes_view_prefs.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_notices.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_screen.dart';

import 'notes_view_test_support.dart';

// History: user decision 2026-11-28 (TASK-108 C, FR11.28) gave the Synthesis banner a second line that said
// why nothing was written; Round 8, decision 2 of the user's review of 2026-12-12 took it away ("there
// should not be a persistent error message always which cannot be dismissed. It's just occupying the screen
// space"), so the widget tests that asserted that line (in `synthesis_unwritten_notice_test.dart`: the line
// absent while no thought failed, singular and plural wording, the warning colour, appearing when a thought
// fails while mounted, left out while a run is on, fitting 360 dp) are replaced by the ones below. A thought
// Synthesis could not write is listed in Capture under Failed, and the banner counts only waiting thoughts.
Note _thought(String text, {String? reason, ThoughtState state = ThoughtState.processed}) =>
    Note(correctedText: text, rawText: text, state: state, failureReason: reason);

void main() {
  Future<NotesRepository> pump(WidgetTester tester, List<Note> notes) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = NotesRepository();
    for (final n in notes) {
      await repo.saveNote(n);
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notesRepositoryProvider.overrideWithValue(repo),
          notesViewPrefsStoreProvider.overrideWithValue(InMemoryNotesViewPrefsStore()),
          synthesisRepositoryProvider.overrideWith(() => SynthesisRepository(const [])),
        ],
        child: const MaterialApp(home: Scaffold(body: SynthesisScreen())),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  group('the Synthesis banner and a thought that could not be written', () {
    testWidgets('shows no failure line when a failed thought exists, and counts only the waiting ones', (tester) async {
      await pump(tester, [_thought('fresh'), _thought('failed before', reason: synthesisFailureReply)]);

      expect(find.byKey(const Key('pending_synthesis_batch_banner')), findsOneWidget);
      expect(find.text('1 thought ready for Synthesis'), findsOneWidget);
      expect(find.byKey(const Key('synthesis_unwritten_notice')), findsNothing);
      expect(find.textContaining('could not be written'), findsNothing);
      expect(find.textContaining('last time'), findsNothing);
      // The banner is its first line and the button, nothing else.
      expect(
        find.descendant(of: find.byKey(const Key('pending_synthesis_batch_banner')), matching: find.byType(Text)).evaluate().map((e) => (e.widget as Text).data),
        containsAll(['1 thought ready for Synthesis']),
      );
      expect(find.byKey(const Key('synthesize_now_banner_button')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a screen with only failed thoughts (none waiting) shows no banner at all', (tester) async {
      await pump(tester, [
        _thought('a', reason: synthesisFailureReply),
        _thought('b', reason: synthesisFailureStopped),
      ]);

      expect(find.byKey(const Key('pending_synthesis_batch_banner')), findsNothing);
      expect(find.byKey(const Key('synthesize_now_banner_button')), findsNothing);
      expect(find.textContaining('ready for Synthesis'), findsNothing);
      expect(find.textContaining('could not be written'), findsNothing);
      // TASK-163 (the user, 2026-12-14): a note's label reads #N-NN and the older words are gone.
      expect(find.text('No notes yet'), findsOneWidget);
      expect(find.text('Synthesize Thoughts Now'), findsNothing, reason: 'nothing waits');
      expect(tester.takeException(), isNull);
    });

    testWidgets('the banner follows a waiting thought failing while the screen is mounted, and goes with the last one', (tester) async {
      final repo = await pump(tester, [_thought('waiting'), _thought('another')]);
      expect(find.text('2 thoughts ready for Synthesis'), findsOneWidget);

      Future<void> fail(String text) async {
        await tester.runAsync(() async {
          final note = (await repo.getAllNotes()).firstWhere((n) => n.rawText == text);
          note.failureReason = synthesisFailureReply;
          await repo.saveNote(note);
        });
        // The in-memory repository has no change signal of its own; the app's one does.
        ProviderScope.containerOf(tester.element(find.byType(SynthesisScreen))).read(notesRevisionProvider.notifier).bump();
        await tester.pumpAndSettle();
      }

      await fail('waiting');
      expect(find.text('1 thought ready for Synthesis'), findsOneWidget);
      expect(find.byKey(const Key('synthesis_unwritten_notice')), findsNothing);

      await fail('another');
      expect(find.byKey(const Key('pending_synthesis_batch_banner')), findsNothing);
    });

    testWidgets('the banner is its count and its button, with or without a run on', (tester) async {
      for (final busy in [false, true]) {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: PendingThoughtsBanner(pendingThoughts: 2, busy: busy, onSynthesizeNow: () {})),
        ));
        expect(find.text('2 thoughts ready for Synthesis'), findsOneWidget);
        expect(find.byKey(const Key('synthesis_unwritten_notice')), findsNothing);
        expect(find.byKey(const Key('synthesize_now_banner_button')), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  // Round 8, decision 2: was 'the count provider counts waiting thoughts with at least one counted
  // attempt' (a thought with attempts 1 counted 1), then `unwrittenThoughtsCountProvider`; it counts the
  // thoughts marked failed, with either code, and is read by the last word of a manual run and by the
  // list of messages that is to name them.
  group('failedSynthesisThoughtsCountProvider', () {
    test('counts the processed thoughts marked failed, with either code', () async {
      final repo = NotesRepository();
      await repo.saveNote(_thought('a', reason: synthesisFailureReply));
      await repo.saveNote(_thought('b'));
      await repo.saveNote(_thought('c', reason: synthesisFailureReply, state: ThoughtState.failed));
      await repo.saveNote(_thought('d', reason: synthesisFailureStopped));
      await repo.saveNote(_thought('e')..synthesisAttempts = 2);
      await repo.saveNote(_thought('written already', reason: synthesisFailureReply, state: ThoughtState.synthesized));
      final container = ProviderContainer(overrides: [notesRepositoryProvider.overrideWithValue(repo)]);
      addTearDown(container.dispose);

      expect(await container.read(failedSynthesisThoughtsCountProvider.future), 2);
    });

    test('follows the stored thoughts when the notes change', () async {
      final repo = NotesRepository();
      await repo.saveNote(_thought('a'));
      final container = ProviderContainer(overrides: [
        notesRepositoryProvider.overrideWithValue(repo),
      ]);
      addTearDown(container.dispose);
      expect(await container.read(failedSynthesisThoughtsCountProvider.future), 0);

      final a = (await repo.getAllNotes()).single;
      a.failureReason = synthesisFailureStopped;
      await repo.saveNote(a);
      container.read(notesRevisionProvider.notifier).bump();

      expect(await container.read(failedSynthesisThoughtsCountProvider.future), 1);
    });
  });
}
