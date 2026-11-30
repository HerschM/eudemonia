import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/capture/capture_controller.dart';
import 'package:eudaemonia/features/capture/presentation/written_note_sheet.dart';
import 'package:eudaemonia/features/home/presentation/glass_bubble.dart';
import 'package:eudaemonia/features/home/presentation/recording_timer_bubble.dart';
import 'package:eudaemonia/features/search/presentation/search_page.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:eudaemonia/features/theme/app_icons.dart';

/// Space the bottom row leaves below its bubbles, keeping them off the system gesture area.
const double shellActionBarBottomGap = 8.0;

/// Height of the bottom row: the bubbles and the gap below them.
const double shellActionBarHeight = glassBubbleHeight + shellActionBarBottomGap;

/// How far from the bottom of the shell body the row's top lies without a system inset: its height
/// and the floating-action-button margin the Scaffold keeps below it.
const double shellActionBarClearance = shellActionBarHeight + kFloatingActionButtonMargin;

/// What anything sitting at the foot of a shell page must leave free so the floating row of bubbles
/// does not cover it: [shellActionBarClearance] plus the bottom system inset the Scaffold also keeps.
/// A panel that uses this must not also pad that inset itself.
double shellActionBarClearanceOf(BuildContext context) =>
    shellActionBarClearance + MediaQuery.viewPaddingOf(context).bottom;

/// The bottom row of the navigation shell, shown on every tab: a round pen bubble (write a
/// thought), an obround search bubble taking the remaining width, and a round microphone bubble
/// wired to the one [captureControllerProvider]. While recording, the search bubble shows the
/// recording timer instead. It sits in the shell Scaffold's floating-action-button slot, so a
/// SnackBar (the `Captured a new note [#NN]` message included) is laid out above it, never over it.
class ShellActionBar extends ConsumerWidget {
  const ShellActionBar({super.key});

  Future<void> _onRecordTap(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final captured = await ref.read(captureControllerProvider.notifier).handleTrigger();
    final sequence = captured?.sequenceNumber;
    if (!context.mounted || sequence == null) return;
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: AppColors.surfaceElevated,
        duration: const Duration(seconds: 2),
        content: Text(
          'Captured a new note [#${sequence.toString().padLeft(2, '0')}]',
          style: const TextStyle(color: AppColors.textPrimary),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isRecording = ref.watch(captureControllerProvider);
    final controller = ref.read(captureControllerProvider.notifier);
    // A little extra room below keeps the bubbles clear of the system gesture area.
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, shellActionBarBottomGap),
      child: SizedBox(
        width: double.infinity,
        child: Row(
          children: [
            GlassBubble(
              key: const Key('write_note_button'),
              label: 'Write a thought',
              width: glassBubbleHeight,
              onTap: () => showWrittenNoteSheet(context),
              child: const Icon(AppIcons.writtenNote, color: AppColors.textPrimary, size: 26),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: isRecording
                  ? RecordingTimerBubble(startedAt: controller.startedAt, maxDuration: controller.maxDuration)
                  : GlassBubble(
                      key: const Key('shell_search_button'),
                      label: 'Search',
                      alignment: Alignment.centerLeft,
                      onTap: () => openSearchPage(context),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 18),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.search, color: AppColors.textSecondary, size: 22),
                            SizedBox(width: 8),
                            Text('Search', style: TextStyle(color: AppColors.textSecondary, fontSize: 15)),
                          ],
                        ),
                      ),
                    ),
            ),
            const SizedBox(width: 10),
            isRecording
                ? GlassBubble(
                    key: const Key('floating_capture_button_active'),
                    label: 'Stop recording',
                    width: glassBubbleHeight,
                    solidTint: AppColors.recordingBg,
                    borderColor: AppColors.accentError,
                    onTap: () => _onRecordTap(context, ref),
                    child: const Icon(Icons.stop_rounded, color: AppColors.accentError, size: 26),
                  )
                : GlassBubble(
                    key: const Key('floating_capture_button'),
                    label: 'Record a thought',
                    width: glassBubbleHeight,
                    borderColor: AppColors.accentCapture.withValues(alpha: 0.45),
                    onTap: () => _onRecordTap(context, ref),
                    child: const Icon(Icons.mic, color: AppColors.accentCapture, size: 24),
                  ),
          ],
        ),
      ),
    );
  }
}
