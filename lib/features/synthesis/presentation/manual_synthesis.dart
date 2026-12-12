import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/capture/capture_status_request.dart';
import 'package:eudaemonia/features/capture/presentation/capture_view_filter.dart';
import 'package:eudaemonia/features/models/presentation/model_setup_screen.dart';
import 'package:eudaemonia/features/synthesis/application/failed_synthesis_thoughts.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_texts.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// True from the tap on "Synthesize Now" until the run holds the model, or ended before it did
/// (nothing to do, busy, no model). Lets the buttons show the run at once, not after the runner's
/// first await.
class SynthesisStartingNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setStarting(bool value) => state = value;
}

final synthesisStartingProvider =
    NotifierProvider<SynthesisStartingNotifier, bool>(SynthesisStartingNotifier.new);

/// What the screens show as "synthesis is running": a run holds the model, or one was just asked for.
final synthesisBusyProvider = Provider<bool>(
  (ref) => ref.watch(synthesisRunningProvider) || ref.watch(synthesisStartingProvider),
);

/// Starts a manual synthesis run without waiting for it (a run takes minutes) and reports
/// whether it started. The busy state shows immediately and returns if the run does not start.
///
/// A run that completed has a last word when it failed thoughts (Round 8, decision 2): `Synthesis
/// finished. N thoughts could not be written.` with `View`, which opens the Capture view under
/// Failed. A run that holds the model first says `Synthesis started.` and gives that last word when it
/// ends, minutes later; a run that ends without failing a thought adds no message of its own.
Future<void> startManualSynthesis(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  if (container.read(synthesisBusyProvider)) {
    // What holds the model may be the reading of the app's instruction texts (Round 8, answer r8-07), not a run.
    _show(
      messenger,
      container.read(readingInstructionsModelFileProvider) != null
          ? synthesisGettingReadyMessage
          : 'Synthesis is already running.',
    );
    return;
  }

  // Before the first await: the buttons show the run now.
  final starting = container.read(synthesisStartingProvider.notifier)..setStarting(true);
  // Resolves with null once the run holds the model, or with the result of a run that ended before that.
  final outcome = Completer<SynthesisRunResult?>();
  final sub = container.listen<bool>(synthesisRunningProvider, (_, running) {
    if (running && !outcome.isCompleted) outcome.complete(null);
  });
  final int? failedBefore;
  final Future<SynthesisRunResult> run;
  final SynthesisRunResult? early;
  try {
    failedBefore = await _failedThoughts(container);
    run = container.read(synthesisRunnerProvider).run(manual: true);
    unawaited(run.then((result) {
      if (!outcome.isCompleted) outcome.complete(result);
    }));
    early = await outcome.future;
  } finally {
    sub.close();
    // The run now holds the model (running takes over), or it ended without starting.
    starting.setStarting(false);
  }

  if (early == SynthesisRunResult.noModel) {
    _show(
      messenger,
      chooseWritingModelFirst,
      actionLabel: 'Choose',
      onAction: () => openModelSetup(navigator),
    );
    return;
  }

  if (early == null) {
    _show(messenger, 'Synthesis started.');
    // The run goes on for minutes: what it could not write is said when it ends.
    unawaited(run.then((result) => _sayLastWord(container, messenger, result, failedBefore)));
    return;
  }
  if (early == SynthesisRunResult.completed && await _sayLastWord(container, messenger, early, failedBefore)) return;

  _show(
    messenger,
    switch (early) {
      SynthesisRunResult.busy => 'Capture is busy. Try again in a moment.',
      SynthesisRunResult.nothingToDo => 'Nothing to synthesize.',
      SynthesisRunResult.failed => 'Synthesis could not start.',
      SynthesisRunResult.completed || SynthesisRunResult.preempted => 'Synthesis finished.',
      SynthesisRunResult.noModel => chooseWritingModelFirst,
    },
  );
}

/// How many thoughts Synthesis could not write now, read fresh from the stored thoughts; null when
/// they cannot be read (then the run has no last word of its own).
Future<int?> _failedThoughts(ProviderContainer container) async {
  try {
    return await container.refresh(failedSynthesisThoughtsCountProvider.future);
  } catch (_) {
    return null;
  }
}

/// The last word of a run that completed, when it left more failed thoughts than [failedBefore]:
/// shown with `View`; true when it was shown. Never throws: the screen or the app may be gone by the
/// time a run ends.
Future<bool> _sayLastWord(
  ProviderContainer container,
  ScaffoldMessengerState messenger,
  SynthesisRunResult result,
  int? failedBefore,
) async {
  if (result != SynthesisRunResult.completed || failedBefore == null) return false;
  try {
    final after = await _failedThoughts(container);
    if (after == null || after <= failedBefore || !messenger.mounted) return false;
    _show(
      messenger,
      describeRunThatFailedThoughts(after - failedBefore),
      actionLabel: 'View',
      onAction: () => container.read(captureStatusRequestProvider.notifier).request(CaptureStatusFilter.failed),
    );
    return true;
  } catch (_) {
    return false;
  }
}

void _show(ScaffoldMessengerState messenger, String message, {String? actionLabel, VoidCallback? onAction}) {
  messenger.showSnackBar(
    SnackBar(
      backgroundColor: AppColors.surfaceElevated,
      content: Text(message, style: const TextStyle(color: AppColors.textPrimary)),
      duration: Duration(seconds: actionLabel == null ? 2 : 4),
      action: actionLabel == null || onAction == null
          ? null
          : SnackBarAction(label: actionLabel, textColor: AppColors.accentAction, onPressed: onAction),
    ),
  );
}
