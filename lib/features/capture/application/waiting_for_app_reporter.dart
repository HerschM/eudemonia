import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/capture/native_capture_channel.dart';
import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';

// Round 8, answer r8-03 (user, 2026-12-12): notes are transcribed and written only while the app's engine is
// alive. With the app swiped away (or Android having restarted only the capture service) the capture
// notification says that thoughts wait for the app. Native code counts what sits in its inboxes; this tells
// it the rest: what the open app has taken and will still process by itself.

/// The thoughts the open app will still process by itself: the recordings to be transcribed, counted only
/// while a speech model is ready, and the thoughts waiting for Synthesis, counted only while a writing
/// model is ready. Without its model the app cannot work on them, so they are not the app's to finish
/// and are not announced as waiting. The inputs hold no failed recording and no failed thought (see
/// [thoughtsAppWillProcessProvider]): one the app cannot process must not produce a message the user
/// cannot clear.
int thoughtsAppWillProcess({
  required int recordingsToTranscribe,
  required bool speechModelReady,
  required int thoughtsWaitingForSynthesis,
  required bool writingModelReady,
}) =>
    (speechModelReady ? recordingsToTranscribe : 0) + (writingModelReady ? thoughtsWaitingForSynthesis : 0);

/// Sends a number through [send] each time it differs from the one sent before, and never throws: a
/// missing native side (tests, macOS) or a failing call is nothing the app can do anything about. A number
/// whose call failed is sent again the next time it is reported.
class WaitingForAppReporter {
  final Future<void> Function(int count) _send;
  int? _last;

  WaitingForAppReporter(this._send);

  void report(int count) {
    if (count == _last) return;
    _last = count;
    unawaited(_deliver(count));
  }

  Future<void> _deliver(int count) async {
    try {
      await _send(count);
    } catch (_) {
      if (_last == count) _last = null;
    }
  }
}

/// The number of [thoughtsAppWillProcess] from the app's own providers, so nothing is counted a second
/// way: the queue's pending recordings (which hold no failed one) and the thoughts waiting for Synthesis
/// (which hold no failed one, `isWaitingForSynthesis`). Null until those thoughts have been counted: a
/// number made of a guess is never sent.
final thoughtsAppWillProcessProvider = Provider<int?>((ref) {
  final waitingForSynthesis = ref.watch(rawNotesReadyToClusterCountProvider).value;
  if (waitingForSynthesis == null) return null;
  return thoughtsAppWillProcess(
    recordingsToTranscribe: ref.watch(pendingQueueCountProvider),
    speechModelReady: ref.watch(speechModelReadyProvider),
    thoughtsWaitingForSynthesis: waitingForSynthesis,
    writingModelReady: ref.watch(activeSynthesisProfileProvider) != null,
  );
});

/// Tells native code [thoughtsAppWillProcessProvider] each time it changes. Only read, once, at startup
/// (`main`), with no screen showing; the listener is the container's, as Riverpod pauses the listeners of a
/// provider nobody watches.
final waitingForAppReporterProvider = Provider<void>((ref) {
  final reporter = WaitingForAppReporter(ref.read(nativeCaptureChannelProvider).setWaitingForAppCount);
  void report(int? count) {
    if (count != null) reporter.report(count);
  }

  final subscription = ref.container.listen<int?>(
    thoughtsAppWillProcessProvider,
    (_, next) => report(next),
    fireImmediately: true,
  );
  ref.onDispose(subscription.close);
});
