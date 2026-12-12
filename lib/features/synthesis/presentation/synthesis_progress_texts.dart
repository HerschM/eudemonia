/// The words of a Synthesis run in progress (Round 8, decision 12: "exact steps (Sorting 5 thoughts,
/// Writing note 2 of 3) plus a rough range learned from the phone's own earlier runs ("usually about
/// 2 minutes")"). Pure functions of what the run published (`SynthesisProgress`) and of what this
/// phone has learned (`SynthesisEstimate`); the screens only place them.
library;

import 'dart:math';

import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_run_history.dart';

/// The step a run is in, in plain words: `Sorting 5 thoughts`, `Writing note 2 of 3`. A run that
/// writes one note says `Writing your note`, since "note 1 of 1" counts nothing.
String describeSynthesisStep(SynthesisProgress progress) => switch (progress.step) {
      SynthesisStep.preparing => 'Getting the writing model ready',
      SynthesisStep.sorting => 'Sorting ${progress.thoughts} ${progress.thoughts == 1 ? 'thought' : 'thoughts'}',
      SynthesisStep.writing =>
        progress.total <= 1 ? 'Writing your note' : 'Writing note ${progress.index} of ${progress.total}',
      SynthesisStep.rewriting =>
        progress.total <= 1 ? 'Rewriting your note' : 'Rewriting note ${progress.index} of ${progress.total}',
      // One text for every text read (Round 8, answer r8-07): the time so far is the run line's.
      SynthesisStep.readingInstructions => 'Reading the instructions for the first time',
    };

/// The time since the run started: `0:07 so far`, `1:10 so far`, `12:03 so far`. Minutes are not
/// padded and not wrapped into hours; a part of a second is dropped; a negative time (the clock was
/// set back) counts as zero.
String describeElapsed(Duration elapsed) {
  final total = elapsed.isNegative ? 0 : elapsed.inSeconds;
  return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')} so far';
}

/// How long runs usually take on this phone, in whole minutes (never seconds, never a countdown):
/// `usually about 2 min`, `usually 2 to 4 min`, `usually under a minute`.
///
/// A minute count is `max(1, round(seconds / 60))`. A range whose two ends are different minutes is
/// said as it is (`2 to 4`). Otherwise (no range, or both ends the same minute) the typical time is
/// said alone: `about N`, or `under a minute` when it is under 45 seconds (it would round to one
/// minute and overstate a run that is mostly short).
String describeUsualTime(SynthesisEstimate estimate) {
  int minutes(int seconds) => max(1, (seconds / 60).round());
  final low = estimate.lowSeconds;
  final high = estimate.highSeconds;
  if (low != null && high != null && minutes(low) != minutes(high)) {
    return 'usually ${minutes(low)} to ${minutes(high)} min';
  }
  if (estimate.typicalSeconds < 45) return 'usually under a minute';
  return 'usually about ${minutes(estimate.typicalSeconds)} min';
}
