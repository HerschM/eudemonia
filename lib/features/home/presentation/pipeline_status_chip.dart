import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/home/application/pipeline_status.dart';
import 'package:eudaemonia/features/home/presentation/pipeline_hud_modal.dart';
import 'package:eudaemonia/features/synthesis/presentation/manual_synthesis.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:eudaemonia/features/theme/widgets/thinking_indicator.dart';

/// The visible circle of the shell's top-row controls (the pipeline chip and the Settings gear).
const double shellTopCircleSize = 44.0;

/// The touch box around each top-row circle: at least 48 x 48 whatever the circle's size.
const double shellTopTapSize = 48.0;

/// The pipeline status chip of the shell's top row, symbols only and one fixed size
/// ([shellTopCircleSize]) in every state: the spark standing still while everything is in sync
/// (Round 7, decision 4), a bolt with the number of waiting thoughts as a badge in its top-right
/// corner while thoughts wait, and the same spark turning while a synthesis run is on. The words (`In sync`, `N in pipeline`,
/// `Synthesizing`) are its tooltip and its semantic label. Tapping it opens the status sheet.
/// Drawn from [pipelineStatusProvider], the same picture the sheet shows.
class PipelineStatusChip extends ConsumerWidget {
  const PipelineStatusChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(pipelineStatusProvider);
    final synthesisBusy = status.synthesizing;
    final hasActivePipeline = status.pending > 0;
    final active = synthesisBusy || hasActivePipeline;
    final description = synthesisBusy
        ? 'Synthesizing'
        : hasActivePipeline
            ? '${status.pending} in pipeline'
            : 'In sync';
    final Widget symbol = synthesisBusy
        ? const ThinkingIndicator.iconOnly(semanticLabel: 'Synthesizing', iconSize: 22)
        : hasActivePipeline
            ? const Icon(Icons.bolt, size: 22.0, color: AppColors.accentAI)
            : const ThinkingIndicator.iconOnly(
                key: Key('top_ai_pipeline_idle_spark'),
                semanticLabel: 'In sync',
                iconSize: 22,
                color: AppColors.accentCapture,
                animate: false,
              );
    return Tooltip(
      message: description,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: description,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: const Key('top_ai_pipeline_pill'),
            customBorder: const CircleBorder(),
            onTap: () => PipelineHudModal.show(
              context,
              onSynthesizeNow: () => startManualSynthesis(context),
            ),
            child: SizedBox(
              width: shellTopTapSize,
              height: shellTopTapSize,
              child: Center(
                child: ExcludeSemantics(
                  child: Container(
                    key: const Key('top_ai_pipeline_circle'),
                    width: shellTopCircleSize,
                    height: shellTopCircleSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: active
                          ? AppColors.accentAI.withValues(alpha: 0.18)
                          : AppColors.accentCapture.withValues(alpha: 0.15),
                      border: Border.all(
                        color: active
                            ? AppColors.accentAI.withValues(alpha: 0.35)
                            : AppColors.accentCapture.withValues(alpha: 0.3),
                        width: 1.0,
                      ),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        symbol,
                        if (!synthesisBusy && hasActivePipeline)
                          Positioned(top: 1.0, right: 1.0, child: _CountBadge(status.pending)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The small count at the top-right corner of the chip's circle; `99+` beyond two digits.
class _CountBadge extends StatelessWidget {
  final int count;

  const _CountBadge(this.count);

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 16.0, minHeight: 16.0),
      padding: const EdgeInsets.symmetric(horizontal: 3.5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.accentAI,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: AppColors.background, width: 1.0),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        maxLines: 1,
        style: const TextStyle(fontSize: 10.0, height: 1.1, fontWeight: FontWeight.w700, color: AppColors.onAccent),
      ),
    );
  }
}
