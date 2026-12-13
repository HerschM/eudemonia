import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_item.dart';
import 'package:eudaemonia/features/feedback/domain/feedback_ask.dart';
import 'package:eudaemonia/features/feedback/presentation/feedback_card.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import '../../previews/preview_entries.dart';
import '../../previews/synthesis_preview_data.dart';
import 'preview_test_harness.dart';

/// The `feedback card` entries of the previews (TASK-161, user decision 2026-12-13; the second, on Notes, and the
/// number 20, TASK-164, the user, 2026-12-14): the app of a user with more than twenty thoughts who has seen every
/// hint and has not answered the card that asks for feedback, once with no note (the card is under the newest
/// thought) and once with notes (the card is at the top of the notes). Every other entry is the app of a user
/// who has answered it, so none of them changes.
void main() {
  setUpAll(loadPhoneFonts);

  Finder card() => find.byKey(FeedbackCard.cardKey);

  group('the entry', () {
    test('is listed, among the screens of the app, with its label', () {
      final entry = PreviewEntries.byId(PreviewEntries.feedbackCardId);
      expect(entry.label, 'Feedback card (after 20 thoughts)');
      expect(PreviewEntries.production.map((e) => e.id), contains(PreviewEntries.feedbackCardId));
      expect(entry.world!.feedbackAskPending, isTrue);
      expect(entry.world!.feedbackAskOnNotes, isFalse);
    });

    testWidgets('shows the card under the newest thought of the first screen, no hint beside it', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.feedbackCardId, size: const Size(360, 800));
      expect(card(), findsOneWidget);
      expect(find.byKey(const Key('feedback_card_field')), findsOneWidget);
      expect(find.byKey(const Key('feedback_card_send')), findsOneWidget);
      expect(find.byKey(const Key('feedback_card_not_now')), findsOneWidget);
      final newest = tester.getRect(find.text('Send the invoice to the venue before noon.'));
      expect(tester.getTopLeft(card()).dy, greaterThan(newest.bottom));
      expect(tester.getRect(card()).right, lessThanOrEqualTo(360));
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('Send hands the draft to a composer that opens nothing, and the card goes', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.feedbackCardId, size: const Size(360, 800));
      await tester.enterText(find.byKey(const Key('feedback_card_field')), 'The preview of what a person writes.');
      await tester.tap(find.byKey(const Key('feedback_card_send')));
      await settle(tester, const Duration(milliseconds: 400));
      expect(card(), findsNothing);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });
  });

  group('the data set of the entry', () {
    final data = SynthesisPreviewData.feedbackAsk();

    test('holds enough thoughts with their text for the card, and no note, so the app opens on Thoughts', () {
      expect(feedbackAskAfterThoughts, 20);
      expect(data.thoughts.length, greaterThanOrEqualTo(21));
      expect(data.thoughts.length, greaterThanOrEqualTo(feedbackAskAfterThoughts));
      expect(data.thoughts.every((t) => t.state == ThoughtState.processed), isTrue);
      expect(data.thoughts.every((t) => t.correctedText.isNotEmpty), isTrue);
      expect(data.notes, isEmpty);
      expect(data.queue, isEmpty);
    });

    test('has stored thoughts with ids of their own, daily numbers from 1 and none in the future', () {
      expect(data.thoughts.every((t) => t.id >= 1000), isTrue);
      expect({for (final t in data.thoughts) t.id}, hasLength(data.thoughts.length));
      expect(data.thoughts.every((t) => !t.createdAt!.isAfter(DateTime.now())), isTrue);
      final byDay = <String, List<int>>{};
      for (final t in data.thoughts) {
        byDay.putIfAbsent('${t.createdAt!.year}-${t.createdAt!.month}-${t.createdAt!.day}', () => []).add(t.dailySequenceNumber!);
      }
      for (final numbers in byDay.values) {
        expect(([...numbers]..sort()), [for (var i = 1; i <= numbers.length; i++) i]);
      }
    });

    test('is spoken and typed', () {
      expect(data.thoughts.any((t) => t.isWritten), isTrue);
      expect(data.thoughts.any((t) => !t.isWritten && t.originalAudioPath != null), isTrue);
    });
  });

  group('the entry on Notes', () {
    Finder firstNote() => find.byKey(const Key('synthesis_cluster_card_n24'));

    test('is listed with its label, among the screens of the app, right after the first one', () {
      final entry = PreviewEntries.byId(PreviewEntries.feedbackCardOnNotesId);
      expect(entry.label, 'Feedback card on Notes (after 20 thoughts)');
      final ids = PreviewEntries.production.map((e) => e.id).toList();
      expect(ids, contains(PreviewEntries.feedbackCardOnNotesId));
      expect(ids.indexOf(PreviewEntries.feedbackCardOnNotesId), ids.indexOf(PreviewEntries.feedbackCardId) + 1);
      expect(entry.world!.feedbackAskPending, isTrue);
      expect(entry.world!.feedbackAskOnNotes, isTrue);
    });

    testWidgets('opens on Notes with the card at the top of the list, above the first note', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.feedbackCardOnNotesId, size: const Size(360, 1000));
      expect(card(), findsOneWidget);
      expect(find.byKey(const Key('feedback_card_field')), findsOneWidget);
      expect(find.byKey(const Key('feedback_card_send')), findsOneWidget);
      expect(find.byKey(const Key('feedback_card_not_now')), findsOneWidget);
      final bar = tester.getBottomLeft(find.byKey(const Key('synthesis_mode_toggle'))).dy;
      expect(tester.getTopLeft(card()).dy, greaterThanOrEqualTo(bar));
      expect(tester.getTopLeft(card()).dy, lessThan(bar + 24), reason: 'directly under the bar');
      expect(firstNote(), findsOneWidget);
      expect(tester.getRect(card()).bottom, lessThanOrEqualTo(tester.getTopLeft(firstNote()).dy));
      expect(tester.getRect(card()).right, lessThanOrEqualTo(360));
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('Send hands the draft to a composer that opens nothing, and the card goes', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.feedbackCardOnNotesId, size: const Size(360, 1000));
      await tester.enterText(find.byKey(const Key('feedback_card_field')), 'The preview of what a person writes.');
      await tester.tap(find.byKey(const Key('feedback_card_send')));
      await settle(tester, const Duration(milliseconds: 400));
      expect(card(), findsNothing);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    group('its data set', () {
      final data = SynthesisPreviewData.feedbackAskWithNotes();

      test('holds more than twenty thoughts with their text, and notes, so the app opens on Notes', () {
        expect(data.thoughts.where(thoughtHasText).length, greaterThanOrEqualTo(21));
        expect(data.thoughts.where(thoughtHasText).length, greaterThanOrEqualTo(feedbackAskAfterThoughts));
        expect(data.notes, isNotEmpty);
        expect(data.thoughts.every((t) => t.id >= 1000), isTrue);
      });

      test('holds nothing on its way to its text: no thought waiting, no recording being transcribed', () {
        expect(data.thoughts.any((t) => t.state == ThoughtState.enqueued), isFalse);
        expect(
          data.queue.any((q) => q.status == AudioQueueStatus.pending || q.status == AudioQueueStatus.transcribing),
          isFalse,
          reason: 'the card waits for a thought on its way',
        );
      });

      test('is the populated app\'s data otherwise: the recording that failed stays', () {
        final populated = SynthesisPreviewData.build();
        expect(data.thoughts.length, populated.thoughts.length);
        expect(data.notes.length, populated.notes.length);
        expect(data.queue.map((q) => q.status), [AudioQueueStatus.failed]);
      });
    });
  });

  group('every other entry', () {
    for (final id in [PreviewEntries.appId, PreviewEntries.hintsId, PreviewEntries.synthesisRunId]) {
      testWidgets('$id shows no card', (tester) async {
        await pumpPreview(tester, entry: id, size: const Size(360, 800));
        expect(card(), findsNothing);
        await leavePreview(tester);
      });
    }

    test('none but the two feedback entries starts with the card unanswered', () {
      for (final entry in PreviewEntries.production) {
        expect(
          entry.world?.feedbackAskPending ?? false,
          entry.id == PreviewEntries.feedbackCardId || entry.id == PreviewEntries.feedbackCardOnNotesId,
          reason: entry.id,
        );
      }
    });
  });
}
