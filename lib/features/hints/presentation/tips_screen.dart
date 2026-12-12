import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/hints/presentation/hint_bubble.dart';
import 'package:eudaemonia/features/hints/presentation/hint_texts.dart';
import 'package:eudaemonia/features/settings/presentation/settings_card.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_settings.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// Tips: every one-time hint again, in the order they are offered, each under a short heading, in the
/// bubble it has on its screen but only to read: nothing here is dismissed, and what the user dismissed
/// stays dismissed (Round 8, decision 10). Reached from Settings, under `Show introduction`.
class TipsScreen extends ConsumerWidget {
  const TipsScreen({super.key});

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
          for (final hint in Hint.values) ...[
            SettingsSectionHeader(hintHeading(hint)),
            HintBubble(
              key: Key('tip_${hint.id}'),
              text: hintText(
                hint,
                noteThreshold: settings.noteThreshold,
                inactivityMinutes: settings.inactivityMinutes,
              ),
            ),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}
