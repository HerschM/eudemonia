import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_item.dart';
import 'package:eudaemonia/features/capture/presentation/capture_view_filter.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';

// Round 7, decision 6: "there should also be a field called empty. because the math needs to add up."
void main() {
  // The wording older builds wrote; still read as silent.
  const legacySilent = 'No speech detected in audio recording.';
  final reasons = <String?>[null, silentRecordingMessage, legacySilent, 'Model crashed.'];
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
}
