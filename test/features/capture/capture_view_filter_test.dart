import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_item.dart';
import 'package:eudaemonia/features/capture/presentation/capture_view_filter.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';

// Round 7, decision 6: "there should also be a field called empty. because the math needs to add up."
// Round 8, decision 4: a thought Synthesis could not write is listed under Failed from its first
// failure ("show this thought from the first failure itself of synthesis in the failure folder on
// capture screen. right now it stays in processed screen."), and every thought still has one status.
void main() {
  // The wording older builds wrote; still read as silent.
  const legacySilent = 'No speech detected in audio recording.';
  final reasons = <String?>[
    null,
    silentRecordingMessage,
    legacySilent,
    'Model crashed.',
    synthesisFailureReply,
    synthesisFailureStopped,
  ];
  final others = CaptureStatusFilter.values.where((s) => s != CaptureStatusFilter.all).toList();

  Note note(ThoughtState state, String? reason, {bool read = false}) =>
      Note(correctedText: '', state: state, failureReason: reason, isRead: read);

  test('Empty is the last status and has its word', () {
    expect(CaptureStatusFilter.values.last, CaptureStatusFilter.empty);
    expect(captureStatusLabel(CaptureStatusFilter.empty), 'Empty');
    expect(captureViewTitle(CaptureTriageFilter.all, CaptureStatusFilter.empty), 'Empty');
    expect(captureViewTitle(CaptureTriageFilter.unread, CaptureStatusFilter.empty), 'Unread · Empty');
  });

  test('every state with every failure reason matches exactly one status besides Any status', () {
    for (final state in ThoughtState.values) {
      for (final reason in reasons) {
        final n = note(state, reason);
        final matching = others.where((s) => matchesCaptureStatus(n, s)).toList();
        expect(matching, hasLength(1), reason: '$state / $reason matched $matching');
        expect(matchesCaptureStatus(n, CaptureStatusFilter.all), isTrue);
      }
    }
  });

  test('only a failed recording with a silent reason is Empty, and then it is not Failed', () {
    for (final state in ThoughtState.values) {
      for (final reason in reasons) {
        final n = note(state, reason);
        final silent = state == ThoughtState.failed && (reason == silentRecordingMessage || reason == legacySilent);
        expect(matchesCaptureStatus(n, CaptureStatusFilter.empty), silent, reason: '$state / $reason');
        if (silent) expect(matchesCaptureStatus(n, CaptureStatusFilter.failed), isFalse);
      }
    }
  });

  test('for a mixed list the status counts add up to Any status under every Show choice', () {
    final thoughts = [
      for (final state in ThoughtState.values)
        for (final reason in reasons)
          for (final read in [false, true]) note(state, reason, read: read),
    ];
    for (final triage in CaptureTriageFilter.values) {
      final counts = CaptureViewCounts.of(thoughts, triage: triage, statusFilter: CaptureStatusFilter.all);
      final sum = others.fold<int>(0, (a, s) => a + counts.status[s]!);
      expect(sum, counts.status[CaptureStatusFilter.all], reason: 'Show: $triage');
      expect(counts.status[CaptureStatusFilter.empty], greaterThan(0));
    }
  });

  group('a thought Synthesis could not write (Round 8, decision 4)', () {
    const codes = [synthesisFailureReply, synthesisFailureStopped];

    test('a processed thought with either code is Failed, and no longer Captured', () {
      for (final code in codes) {
        final n = note(ThoughtState.processed, code);
        expect(matchesCaptureStatus(n, CaptureStatusFilter.failed), isTrue, reason: code);
        expect(matchesCaptureStatus(n, CaptureStatusFilter.processed), isFalse, reason: code);
        expect(matchesCaptureStatus(n, CaptureStatusFilter.empty), isFalse, reason: code);
        expect(matchesCaptureStatus(n, CaptureStatusFilter.processing), isFalse, reason: code);
        expect(matchesCaptureStatus(n, CaptureStatusFilter.synthesized), isFalse, reason: code);
      }
    });

    test('a processed thought without a code, or with another reason, stays under Captured', () {
      for (final reason in <String?>[null, 'Model crashed.']) {
        final n = note(ThoughtState.processed, reason);
        expect(matchesCaptureStatus(n, CaptureStatusFilter.processed), isTrue, reason: '$reason');
        expect(matchesCaptureStatus(n, CaptureStatusFilter.failed), isFalse, reason: '$reason');
      }
    });

    test('a code on a thought that is not processed means nothing: it is where its own state puts it', () {
      for (final code in codes) {
        expect(matchesCaptureStatus(note(ThoughtState.synthesized, code), CaptureStatusFilter.synthesized), isTrue);
        expect(matchesCaptureStatus(note(ThoughtState.synthesized, code), CaptureStatusFilter.failed), isFalse);
        expect(matchesCaptureStatus(note(ThoughtState.enqueued, code), CaptureStatusFilter.processing), isTrue);
        // A failed recording is Failed, as it was.
        expect(matchesCaptureStatus(note(ThoughtState.failed, code), CaptureStatusFilter.failed), isTrue);
      }
    });

    test('the Failed count has the failed recordings and the thoughts that could not be written; Captured leaves them', () {
      final thoughts = [
        note(ThoughtState.processed, null),
        note(ThoughtState.processed, synthesisFailureReply),
        note(ThoughtState.processed, synthesisFailureStopped, read: true),
        note(ThoughtState.failed, 'Model crashed.', read: true),
        note(ThoughtState.failed, silentRecordingMessage, read: true),
        note(ThoughtState.synthesized, null, read: true),
      ];
      final all = CaptureViewCounts.of(thoughts, triage: CaptureTriageFilter.all, statusFilter: CaptureStatusFilter.all);
      expect(all.status[CaptureStatusFilter.failed], 3);
      expect(all.status[CaptureStatusFilter.processed], 1);
      expect(all.status[CaptureStatusFilter.all], 6);

      final unread = CaptureViewCounts.of(thoughts, triage: CaptureTriageFilter.unread, statusFilter: CaptureStatusFilter.all);
      expect(unread.status[CaptureStatusFilter.failed], 1, reason: 'only the unread one of the two that could not be written');
      expect(unread.status[CaptureStatusFilter.processed], 1);

      final underFailed = CaptureViewCounts.of(thoughts, triage: CaptureTriageFilter.all, statusFilter: CaptureStatusFilter.failed);
      expect(underFailed.show[CaptureTriageFilter.all], 3);
      expect(underFailed.show[CaptureTriageFilter.unread], 1);
      expect(underFailed.show[CaptureTriageFilter.read], 2);
    });

    test('the title names Failed for it', () {
      expect(captureViewTitle(CaptureTriageFilter.all, CaptureStatusFilter.failed), 'Failed');
    });
  });
}
