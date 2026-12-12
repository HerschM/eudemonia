import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The step a Synthesis run is in (Round 8, decision 12: the screens name the exact step).
enum SynthesisStep {
  /// From the moment the run holds the language model slot until the model has loaded.
  preparing,

  /// The new thoughts are being sorted into the user's folders and notes (the organise turns).
  sorting,

  /// A note is being written from new thoughts.
  writing,

  /// A flagged note is being written again from its thoughts.
  rewriting,

  /// Not a Synthesis run: the app reads its fixed instruction texts once, right after a writing model
  /// is downloaded or chosen (Round 8, answer r8-07 of the user; `SynthesisRunner.prepareReadings`). It
  /// is told from the moment the model slot is held, while the model loads (index and total 0), then
  /// once for each text to read, [SynthesisProgress.index] of [SynthesisProgress.total].
  readingInstructions,
}

/// What a running Synthesis run is doing now, published by `SynthesisRunner`. Immutable, with value
/// equality; only the fields of the [step] are set, the others are 0.
@immutable
class SynthesisProgress {
  final SynthesisStep step;

  /// The words the run's write turns read, which is what the time estimate is scaled by
  /// (`estimateRun`). In [SynthesisStep.preparing] and [SynthesisStep.sorting] the figure of the
  /// start of the run: the texts of the thoughts waiting in Capture plus the thoughts of the notes
  /// flagged for rewrite. Once the notes to write are known, from [SynthesisStep.writing] on, what
  /// the turns will really read: all the thoughts of a note written whole (also those already in
  /// it), only the new ones when the engine writes only those, and the notes flagged since; a
  /// further pass over notes flagged during the run adds its words when it starts.
  final int words;

  /// The language model file of the profile the run resolved when it started (not necessarily the
  /// one chosen now): the earlier runs of this model are what its time is estimated from.
  final String modelFile;

  /// When the run took the language model slot.
  final DateTime startedAt;

  /// [SynthesisStep.sorting]: the number of thoughts being sorted.
  final int thoughts;

  /// [SynthesisStep.writing] and [SynthesisStep.rewriting]: the note being written, counted from 1,
  /// of [total] (the notes written from new thoughts by this run; the flagged notes of this pass).
  /// [SynthesisStep.readingInstructions]: the instruction text being read, of [total]; 0 of 0 while
  /// the model loads.
  final int index;
  final int total;

  const SynthesisProgress({
    required this.step,
    required this.words,
    required this.modelFile,
    required this.startedAt,
    this.thoughts = 0,
    this.index = 0,
    this.total = 0,
  });

  @override
  bool operator ==(Object other) =>
      other is SynthesisProgress &&
      other.step == step &&
      other.words == words &&
      other.modelFile == modelFile &&
      other.startedAt == startedAt &&
      other.thoughts == thoughts &&
      other.index == index &&
      other.total == total;

  @override
  int get hashCode => Object.hash(step, words, modelFile, startedAt, thoughts, index, total);

  @override
  String toString() => 'SynthesisProgress(${step.name}, words: $words, model: $modelFile, thoughts: $thoughts, '
      'index: $index, total: $total, startedAt: $startedAt)';
}

/// The step of the run in progress; null when no run works (the same moments as
/// `synthesisRunningProvider`, but it also says which step).
class SynthesisProgressNotifier extends Notifier<SynthesisProgress?> {
  @override
  SynthesisProgress? build() => null;

  void set(SynthesisProgress? progress) => state = progress;
}

final synthesisProgressProvider =
    NotifierProvider<SynthesisProgressNotifier, SynthesisProgress?>(SynthesisProgressNotifier.new);

/// The model file whose instruction texts the app is reading now (`SynthesisStep.readingInstructions`);
/// null while no reading works, also while a Synthesis run holds the same model. The model setup screen
/// says so on that model's card.
final readingInstructionsModelFileProvider = Provider<String?>(
  (ref) => ref.watch(synthesisProgressProvider
      .select((p) => p != null && p.step == SynthesisStep.readingInstructions ? p.modelFile : null)),
);
