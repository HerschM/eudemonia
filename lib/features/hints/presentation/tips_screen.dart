import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/hints/application/tips_tour.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/hints/presentation/hint_bubble.dart';
import 'package:eudaemonia/features/hints/presentation/hint_texts.dart';
import 'package:eudaemonia/features/settings/presentation/settings_card.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_settings.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// Tips: every one-time hint again, in the order they are offered, each under a short heading, in the
/// bubble it has on its screen: nothing here is dismissed, and what the user dismissed stays dismissed
/// (Round 8, decision 10). A tap on a bubble, or its `Show me`, starts the tour of the tips at that tip and
/// closes Tips and Settings, so the shell shows the tip in its place on its screen (TASK-157, user decision
/// 2026-12-13). Reached from Settings, under `Show introduction`.
class TipsScreen extends ConsumerWidget {
  const TipsScreen({super.key});

  /// The key of the `Show me` of [hint]'s bubble.
  static Key showMeKeyOf(Hint hint) => Key('tip_show_me_${hint.id}');

  /// Starts the tour at [hint] (which brings the tab of its screen to the front) and closes Tips and
  /// Settings: the shell is the first route of the app, under both.
  void _showInPlace(BuildContext context, WidgetRef ref, Hint hint) {
    ref.read(tipsTourProvider.notifier).start(hint);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(synthesisSettingsProvider);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          key: const Key('tips_back_button'),
          icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Tips',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 14),
            child: Text(
              tipsIntroLine,
              style: TextStyle(fontSize: 12.5, height: 1.45, color: AppColors.textSecondary),
            ),
          ),
          for (final hint in Hint.values) ...[
            SettingsSectionHeader(hintHeading(hint)),
            HintBubble(
              key: Key('tip_${hint.id}'),
              text: hintText(
                hint,
                noteThreshold: settings.noteThreshold,
                inactivityMinutes: settings.inactivityMinutes,
              ),
              // The bubble's one action: a tap on it and its `Show me` both start the tour (the bubble calls
              // this once for either; it dismisses nothing here).
              onDismiss: () => _showInPlace(context, ref, hint),
              buttons: [HintButton(key: showMeKeyOf(hint), label: showMeLabel)],
            ),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}
