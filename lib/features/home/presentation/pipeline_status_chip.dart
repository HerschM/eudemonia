import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/home/application/pipeline_status.dart';
import 'package:eudaemonia/features/home/presentation/pipeline_hud_modal.dart';
import 'package:eudaemonia/features/notices/application/notices.dart';
import 'package:eudaemonia/features/notices/presentation/notice_texts.dart';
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
/// `Synthesizing`, and `Getting ready` while the app reads its instruction texts) are its tooltip and its
/// semantic label. Tapping it opens the status sheet.
/// Drawn from [pipelineStatusProvider], the same picture the sheet shows.
///
/// It is also the app's notification icon (Round 8, decision 5): a small red dot in the circle's
/// top-left corner (the count badge has the top-right) while a failure message has not been
/// seen, and `, N messages` after the state in its semantic label. Opening the sheet, which
/// lists the messages, sees them. While no failure is unseen and notes are not read yet, the same
/// corner carries the dot of an unread note (user decision 2026-12-13) and the label says
/// `, N unread notes`: that dot stays until the notes are read, as the count in the Synthesis tab does.
class PipelineStatusChip extends ConsumerWidget {
  const PipelineStatusChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(pipelineStatusProvider);
    final unseenMessages = ref.watch(unseenFailureCountProvider);
    final unreadNotes = ref.watch(unreadNotesMessageCountProvider);
    final synthesisBusy = status.synthesizing;
    final hasActivePipeline = status.pending > 0;
    final active = synthesisBusy || hasActivePipeline;
    final description = synthesisBusy
        // The two minutes in which the app reads its instruction texts hold the model like a run, but are no
        // Synthesis (Round 8, answer r8-07); the symbol is the same turning spark.
        ? (status.gettingReady ? 'Getting ready' : 'Synthesizing')
        : hasActivePipeline
            ? '${status.pending} in pipeline'
            : 'In sync';
    final Widget symbol = synthesisBusy
        ? ThinkingIndicator.iconOnly(semanticLabel: description, iconSize: 22)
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
        label: [
          description,
          if (unseenMessages > 0) describeChipMessages(unseenMessages),
          if (unreadNotes > 0) describeChipUnread(unreadNotes),
        ].join(),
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
                        if (unseenMessages > 0)
                          const Positioned(top: 3.0, left: 3.0, child: _MessageDot())
                        else if (unreadNotes > 0)
                          const Positioned(top: 3.0, left: 3.0, child: _UnreadDot()),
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

/// The red dot of a failure message that was not seen yet, at the top-left corner of the chip's circle.
class _MessageDot extends StatelessWidget {
  const _MessageDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('top_ai_pipeline_message_dot'),
      width: 10.0,
      height: 10.0,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.accentError,
        border: Border.all(color: AppColors.background, width: 1.0),
      ),
    );
  }
}

/// The dot of notes not read yet, in the place and size of the red one and in the colour of a note's own dot.
class _UnreadDot extends StatelessWidget {
  const _UnreadDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('top_ai_pipeline_unread_dot'),
      width: 10.0,
      height: 10.0,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.unreadDot,
        border: Border.all(color: AppColors.background, width: 1.0),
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
