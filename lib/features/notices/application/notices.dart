import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/notices/application/notice_log.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';
import 'package:eudaemonia/features/synthesis/application/failed_synthesis_thoughts.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';

/// The list of messages (Round 8, decision 5), in the order the user reads it: the failures first,
/// the stored events newest first, then the ones derived from the state (thoughts, then
/// recordings), then the information.
///
/// A derived failure the user dismissed stays away until something new is wrong: for the thoughts,
/// a thought that was not among those failed then; for the recordings, a higher count. A derived
/// failure is seen when the user opened the list while it stood as it does now.
List<AppNotice> composeNotices({
  required NoticeLogState log,
  required Set<int> failedThoughtIds,
  required int failedRecordings,
  required int unreadNotes,
}) {
  final events = [...log.events]..sort((a, b) => b.time!.compareTo(a.time!));
  return [
    ...events,
    if (failedThoughtIds.any((id) => !log.dismissedThoughts.contains(id)))
      AppNotice.failedThoughts(failedThoughtIds, seen: log.seenThoughts.containsAll(failedThoughtIds)),
    if (failedRecordings > log.dismissedRecordings)
      AppNotice.failedRecordings(failedRecordings, seen: failedRecordings <= log.seenRecordings),
    if (unreadNotes > 0) AppNotice.unreadNotes(unreadNotes),
  ];
}

/// The messages the status sheet lists.
final noticesProvider = Provider<List<AppNotice>>((ref) {
  return composeNotices(
    log: ref.watch(noticeLogProvider),
    failedThoughtIds: ref.watch(failedSynthesisThoughtIdsProvider).value ?? const {},
    failedRecordings: ref.watch(failedQueueCountProvider),
    unreadNotes: ref.watch(synthesisRepositoryProvider.select((notes) => notes.where((n) => n.isUnread).length)),
  );
});

/// How many failure messages the user has not seen yet: the chip's red dot shows while it is above zero.
final unseenFailureCountProvider = Provider<int>((ref) {
  return ref.watch(noticesProvider).where((n) => n.isFailure && !n.seen).length;
});

/// How many notes the list of messages counts as not read yet: the chip's unread dot shows while it
/// is above zero and no failure is unseen (user decision 2026-12-13).
final unreadNotesMessageCountProvider = Provider<int>((ref) {
  return ref.watch(noticesProvider).where((n) => n.kind == NoticeKind.unreadNotes).firstOrNull?.count ?? 0;
});
