import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/notices/application/notice_log.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';
import 'package:eudaemonia/features/synthesis/application/failed_synthesis_thoughts.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';

/// What the app notes for the list of messages on its own, whether or not a screen is showing
/// (Round 8, decision 5). Read once at startup, next to the other startup reads, so that an
/// automatic run that fails with the app in the background is recorded too.
///
/// - A run that ends `failed` stores the message about it; one that ends `completed` or with
///   `nothingToDo` removes it (nothing waits any more for what it says to be true).
/// - A note that goes (deleted, merged away) takes the message about its failed rewrite with it.
/// - Thoughts that no longer fail, and recordings that fail fewer, are forgotten by the log, so
///   that one that fails again after a retry is news again.
///
/// The messages about a failed rewrite are added by `SessionActions`, where the rewrite ends.
final noticeSourcesProvider = Provider<void>((ref) {
  final log = ref.read(noticeLogProvider.notifier);
  // Container listeners, not ref.listen: this provider is only read, and Riverpod pauses the
  // listeners of a provider nobody watches.
  final container = ref.container;
  final subscriptions = [
    container.listen(synthesisRunEndProvider, (_, end) {
      switch (end.result) {
        case SynthesisRunResult.failed:
          log.add(AppNotice.runFailed(time: DateTime.now()));
        case SynthesisRunResult.completed || SynthesisRunResult.nothingToDo:
          log.resolveRun();
        default:
          break;
      }
    }),
    container.listen(synthesisRepositoryProvider, (previous, next) {
      if (previous == null || previous.isEmpty) return;
      final remaining = {for (final c in next) c.clusterId};
      for (final gone in previous) {
        if (!remaining.contains(gone.clusterId)) log.resolveRewrite(gone.clusterId);
      }
    }),
    container.listen(failedSynthesisThoughtIdsProvider, (_, next) {
      if (next is AsyncData<Set<int>>) log.forgetResolvedThoughts(next.value);
    }),
    // Only a drop is read as recordings that no longer fail: the count is 0 until the queue is
    // loaded, which is not the same as nothing failing.
    container.listen(failedQueueCountProvider, (previous, next) {
      if (previous != null && next < previous) log.forgetResolvedRecordings(next);
    }),
  ];
  // What was dismissed in an earlier launch may be about thoughts that have been retried since.
  unawaited(log.ready.then((_) {
    final failed = container.read(failedSynthesisThoughtIdsProvider).value;
    if (failed != null) log.forgetResolvedThoughts(failed);
  }));
  ref.onDispose(() {
    for (final subscription in subscriptions) {
      subscription.close();
    }
  });
});
