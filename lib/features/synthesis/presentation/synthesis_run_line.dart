import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_run_estimate.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_progress_texts.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// The clock the time so far of a run is counted on (the runner's own clock is `DateTime.now`, which
/// stamps `SynthesisProgress.startedAt`). A provider so a test moves it by hand.
final synthesisRunClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// What a Synthesis run is doing, in two lines of secondary text (Round 8, decision 12):
///
///     Writing note 2 of 3
///     1:10 so far · usually about 2 min
///
/// The step and the time so far are shown from the first moment the run holds the writing model; the
/// `usually` part only from the first write turn on (before it the words the run will read are not
/// known, so what this phone has learned cannot be said of this run) and only when the phone has
/// learned enough from its earlier runs (`synthesisEstimateProvider` is not null). Builds nothing
/// while no run works. Place it where a run is told; it makes no decision about where.
class SynthesisRunLine extends ConsumerStatefulWidget {
  const SynthesisRunLine({super.key});

  @override
  ConsumerState<SynthesisRunLine> createState() => _SynthesisRunLineState();
}

class _SynthesisRunLineState extends ConsumerState<SynthesisRunLine> {
  /// Redraws the time so far once a second. It exists only while a run works: made when the run
  /// begins, cancelled when it ends and when the widget goes.
  Timer? _tick;

  /// The clock as the last tick read it; null before the first one.
  DateTime? _now;

  @override
  void initState() {
    super.initState();
    ref.listenManual(synthesisProgressProvider, (_, progress) => _follow(progress != null), fireImmediately: true);
  }

  DateTime _clock() => ref.read(synthesisRunClockProvider)();

  void _follow(bool running) {
    if (!running) {
      _tick?.cancel();
      _tick = null;
      return;
    }
    if (_tick != null) return;
    _now = _clock();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = _clock());
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = ref.watch(synthesisProgressProvider);
    if (progress == null) return const SizedBox.shrink();
    // Asked for from the first step, so it is ready when the first note is being written.
    final estimate = ref.watch(synthesisEstimateProvider).value;
    final writes = progress.step == SynthesisStep.writing || progress.step == SynthesisStep.rewriting;
    return SynthesisRunLineView(
      step: describeSynthesisStep(progress),
      time: [
        describeElapsed((_now ?? _clock()).difference(progress.startedAt)),
        if (writes && estimate != null) describeUsualTime(estimate),
      ].join(' · '),
    );
  }
}

/// The two lines of [SynthesisRunLine]: [step] over [time]. Pure; both wrap, so it never overflows,
/// and a screen reader reads them as one sentence (not as a live region: the time changes every
/// second and is not announced).
class SynthesisRunLineView extends StatelessWidget {
  final String step;
  final String time;

  const SynthesisRunLineView({super.key, required this.step, required this.time});

  static final TextStyle _style = TextStyle(fontSize: 11.5, color: AppColors.textSecondary.withValues(alpha: 0.9));

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '$step. $time',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(step, key: const Key('synthesis_run_step'), style: _style),
          Text(time, key: const Key('synthesis_run_time'), style: _style),
        ],
      ),
    );
  }
}
