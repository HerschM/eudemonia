import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/synthesis/application/app_foreground.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_run_history.dart';

/// How long the run in progress is likely to take, from this phone's own earlier runs (see
/// `synthesis_run_history.dart`): its typical time, and the range most runs fall in once ten earlier
/// runs back it (`SynthesisEstimate`). Null when no run works, or when the phone has too few earlier
/// runs of the run's model to say (the app then says nothing).
///
/// It follows the run's own model (`SynthesisProgress.modelFile`, the profile the run resolved
/// when it started), not the model chosen now, and the words the run's turns read (which are
/// refined once its notes are known). Worked out again when a run starts or ends, when those
/// words change, when the app goes to or comes back from the background, and when a run is
/// recorded; not at every step of a run.
final synthesisEstimateProvider = FutureProvider<SynthesisEstimate?>((ref) async {
  final run = ref.watch(synthesisProgressProvider.select((p) => p == null ? null : (words: p.words, modelFile: p.modelFile)));
  if (run == null) return null;
  final foreground = ref.watch(appForegroundProvider);
  final history = await ref.watch(synthesisRunHistoryProvider.future);
  return estimateRun(history: history, modelFile: run.modelFile, words: run.words, foreground: foreground);
});
