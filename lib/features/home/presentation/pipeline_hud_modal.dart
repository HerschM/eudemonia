import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/ai_processing/resident_model.dart';
import 'package:eudaemonia/features/home/application/pipeline_status.dart';
import 'package:eudaemonia/features/notices/presentation/notice_section.dart';
import 'package:eudaemonia/features/settings/system_telemetry_service.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_run_line.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_texts.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:eudaemonia/features/theme/widgets/busy_action_button.dart';
import 'package:eudaemonia/features/theme/app_icons.dart';

/// How often the memory line is read again while the sheet is open (never while it is closed).
const Duration pipelineHudRefreshInterval = Duration(seconds: 2);

/// The sheet's memory line: the model in memory and the latest OS reading; nothing is estimated.
String describePipelineMemoryLine(ResidentModel model, SystemTelemetry? telemetry) {
  final parts = <String>[describeResidentModel(model)];
  final appMemory = telemetry?.appMemoryLabel;
  final deviceMemory = telemetry?.deviceMemoryLabel;
  if (appMemory != null) parts.add('App memory $appMemory');
  if (deviceMemory != null) parts.add('Device $deviceMemory');
  if (appMemory == null && deviceMemory == null) parts.add('live memory reading unavailable');
  return parts.join(' • ');
}

String _notes(int count) => '$count ${count == 1 ? 'note' : 'notes'}';

/// The Synthesis stage line. A run going says so, also a rewrite or restyle with no new thoughts.
String describeSynthesisStage({required int readyThoughts, required int rewriting, required bool synthesizing}) {
  if (readyThoughts > 0) return describeThoughtsReadyForSynthesis(readyThoughts);
  if (synthesizing) return rewriting > 0 ? 'Rewriting ${_notes(rewriting)}' : 'Writing your notes';
  if (rewriting > 0) return '${_notes(rewriting)} waiting to be rewritten';
  return 'All thoughts are in notes';
}

class PipelineHudModal extends StatelessWidget {
  final int captureTranscribingCount;
  final int synthesisReadyCount;

  /// Notes flagged to be rewritten.
  final int rewritingCount;
  final VoidCallback onSynthesizeNow;

  /// The memory line; null until the first reading, so opening never waits on it.
  final String? memoryLine;

  /// A synthesis run is going: the button is disabled and shows the AI thinking in its place.
  final bool synthesizing;

  /// The `Messages` section (Round 8, decision 5): shown above the stage tiles, with its own gap
  /// below. Null, or one that draws nothing, while there is nothing to say.
  final Widget? messages;

  /// The step and time of the run that holds the model (`SynthesisRunLine`, Round 8, decision 12):
  /// told in Stage 2 in place of `Writing your notes` / `Rewriting N notes`, or under the count of
  /// the thoughts waiting. Null while no run holds the model, and the stage says what it said before.
  final Widget? runLine;

  const PipelineHudModal({
    super.key,
    required this.captureTranscribingCount,
    required this.synthesisReadyCount,
    required this.onSynthesizeNow,
    this.memoryLine,
    this.rewritingCount = 0,
    this.synthesizing = false,
    this.messages,
    this.runLine,
  });

  /// Opens the sheet. It reads the live status itself ([pipelineStatusProvider]) for as long as
  /// it is open.
  static void show(BuildContext context, {required VoidCallback onSynthesizeNow}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppColors.modalRadius),
        ),
      ),
      // The sheet stays open while a run starts and ends, so it follows the pipeline itself.
      builder: (context) => LivePipelineHud(onSynthesizeNow: onSynthesizeNow),
    );
  }

  @override
  Widget build(BuildContext context) {
    // A run line is only told while a run works; thoughts that wait keep their count above it.
    final tellRun = runLine != null && synthesizing;
    return SafeArea(
      // The sheet scrolls: with several messages it is taller than a small screen.
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.textTertiary.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(AppIcons.mark,
                    color: AppColors.accentAI, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Mind Pipeline Status',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('close_pipeline_hud_button'),
                  icon: const Icon(Icons.close,
                      size: 20, color: AppColors.textSecondary),
                  onPressed: () => Navigator.pop(context),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Everything is processed on this phone',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 18),

            // Round 8, decision 5: what the app has to say, above what it is doing.
            ?messages,

            // Stage 1: Capture STT
            _buildStageTile(
              stageNumber: '1',
              stageName: 'Capture',
              description: captureTranscribingCount > 0
                  ? '$captureTranscribingCount ${captureTranscribingCount == 1 ? 'recording' : 'recordings'} being transcribed'
                  : 'All recordings transcribed',
              statusColor: captureTranscribingCount > 0
                  ? AppColors.accentWarning
                  : AppColors.accentCapture,
              icon: captureTranscribingCount > 0
                  ? Icons.hourglass_top
                  : Icons.check_circle_outline,
            ),
            const SizedBox(height: 10),

            // Stage 2: Synthesis Clustering
            _buildStageTile(
              stageNumber: '2',
              stageName: 'Synthesis',
              description: tellRun && synthesisReadyCount == 0
                  ? null
                  : describeSynthesisStage(
                      readyThoughts: synthesisReadyCount,
                      rewriting: rewritingCount,
                      synthesizing: synthesizing,
                    ),
              runLine: tellRun ? runLine : null,
              statusColor: synthesisReadyCount > 0
                  ? AppColors.accentAction
                  : synthesizing || rewritingCount > 0
                      ? AppColors.accentAI
                      : AppColors.accentCapture,
              icon: synthesisReadyCount > 0
                  ? Icons.extension_outlined
                  : synthesizing || rewritingCount > 0
                      ? Icons.hourglass_top
                      : Icons.check_circle_outline,
              trailing: synthesisReadyCount > 0
                  ? BusyActionButton(
                      key: const Key('hud_synthesize_now_button'),
                      label: 'Synthesize Now',
                      busyLabel: 'Synthesizing…',
                      busy: synthesizing,
                      onPressed: () {
                        Navigator.pop(context);
                        onSynthesizeNow();
                      },
                    )
                  : null,
            ),
            const SizedBox(height: 18),

            // Memory Footprint telemetry footer
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Row(
                children: [
                  const Icon(Icons.memory, size: 16, color: AppColors.textSecondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      memoryLine ?? 'Reading device memory…',
                      key: const Key('hud_memory_telemetry'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildStageTile({
    required String stageNumber,
    required String stageName,
    required String? description,
    required Color statusColor,
    required IconData icon,
    Widget? runLine,
    Widget? trailing,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppColors.buttonRadius),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, color: statusColor, size: 16),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Stage $stageNumber: $stageName',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    if (description != null)
                      Text(
                        description,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary.withValues(alpha: 0.9),
                        ),
                      ),
                    ?runLine,
                  ],
                ),
              ),
            ],
          ),
          if (trailing != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: trailing,
            ),
          ],
        ],
      ),
    );
  }
}


/// The sheet as shown: every line from [pipelineStatusProvider], and the memory read again every
/// [pipelineHudRefreshInterval] while it is open. The timer lives exactly as long as the sheet.
class LivePipelineHud extends ConsumerStatefulWidget {
  final VoidCallback onSynthesizeNow;

  const LivePipelineHud({super.key, required this.onSynthesizeNow});

  @override
  ConsumerState<LivePipelineHud> createState() => _LivePipelineHudState();
}

class _LivePipelineHudState extends ConsumerState<LivePipelineHud> {
  Timer? _refresh;
  SystemTelemetry? _telemetry;
  bool _hasReading = false;

  @override
  void initState() {
    super.initState();
    _readMemory();
    _refresh = Timer.periodic(pipelineHudRefreshInterval, (_) => _readMemory());
  }

  Future<void> _readMemory() async {
    final reading = await ref.read(systemTelemetryServiceProvider).read();
    if (!mounted) return;
    setState(() {
      _telemetry = reading;
      _hasReading = true;
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(pipelineStatusProvider);
    final runWorks = ref.watch(synthesisProgressProvider.select((p) => p != null));
    return PipelineHudModal(
      captureTranscribingCount: status.transcribing,
      synthesisReadyCount: status.readyThoughts,
      rewritingCount: status.rewriting,
      synthesizing: status.synthesizing,
      onSynthesizeNow: widget.onSynthesizeNow,
      messages: NoticeSection(onTryRunAgain: widget.onSynthesizeNow),
      runLine: runWorks ? const SynthesisRunLine() : null,
      memoryLine: _hasReading
          ? describePipelineMemoryLine(status.residentModel, _telemetry)
          : '${describeResidentModel(status.residentModel)} • Reading device memory…',
    );
  }
}
