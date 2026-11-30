import 'package:flutter/material.dart';
import 'package:eudaemonia/features/home/presentation/pipeline_status_chip.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// The one row under the status bar, laid out evenly: the pipeline status chip on the left, the
/// Capture | Synthesis tab pill taking the remaining width, and the Settings gear on the right.
/// Chip and gear are the same 44 dp circle, 12 dp from their screen edges, with the same gap to
/// the 44 dp tab pill, all on one centre line; each has a 48 dp touch box. There is no app title:
/// the space goes to the notes.
class ShellTopBar extends StatelessWidget {
  final TabController controller;
  final String captureLabel;
  final String synthesisLabel;
  final VoidCallback onOpenSettings;

  /// Screen edge to a touch box: the 12 dp to the visible circle less the 2 dp the box reaches out.
  static const double _edgeInset = 12.0 - (shellTopTapSize - shellTopCircleSize) / 2;

  /// Touch box to the tab pill: 8 dp between the visible circle and the pill, less that same 2 dp.
  static const double _tapBoxToPill = 8.0 - (shellTopTapSize - shellTopCircleSize) / 2;

  const ShellTopBar({
    super.key,
    required this.controller,
    required this.captureLabel,
    required this.synthesisLabel,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        // 12 dp from the edge to each visible circle: its touch box reaches 2 dp further out.
        padding: const EdgeInsets.fromLTRB(_edgeInset, 4.0, _edgeInset, 4.0),
        child: Row(
          children: [
            const PipelineStatusChip(),
            const SizedBox(width: _tapBoxToPill),
            Expanded(
              child: Container(
                height: shellTopCircleSize,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppColors.pillRadius),
                  border: Border.all(color: AppColors.borderSubtle, width: 1.0),
                ),
                child: TabBar(
                  controller: controller,
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  // No rectangular ink frame around the rounded pill; the pill itself slides with the
                  // swipe (it follows the controller's animation), so the tap needs no splash.
                  splashFactory: NoSplash.splashFactory,
                  overlayColor: const WidgetStatePropertyAll(Colors.transparent),
                  indicatorAnimation: TabIndicatorAnimation.linear,
                  indicator: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(AppColors.pillRadius),
                    border: Border.all(color: AppColors.borderFocus, width: 1.0),
                  ),
                  labelColor: AppColors.textPrimary,
                  unselectedLabelColor: AppColors.textSecondary,
                  labelStyle: const TextStyle(fontSize: 12.0, fontWeight: FontWeight.w600),
                  unselectedLabelStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500),
                  labelPadding: EdgeInsets.zero,
                  tabs: [
                    _tab(captureLabel),
                    _tab(synthesisLabel),
                  ],
                ),
              ),
            ),
            const SizedBox(width: _tapBoxToPill),
            IconButton(
              key: const Key('settings_gear_button'),
              tooltip: 'Settings',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: shellTopTapSize, height: shellTopTapSize),
              icon: Container(
                key: const Key('settings_gear_circle'),
                width: shellTopCircleSize,
                height: shellTopCircleSize,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.surface,
                  border: Border.all(color: AppColors.borderSubtle, width: 1.0),
                ),
                child: const Icon(Icons.settings_outlined, color: AppColors.textSecondary, size: 22.0),
              ),
              onPressed: onOpenSettings,
            ),
          ],
        ),
      ),
    );
  }

  /// A tab whose label shrinks rather than wraps or clips when the count grows to two digits.
  Tab _tab(String label) => Tab(child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)));
}
