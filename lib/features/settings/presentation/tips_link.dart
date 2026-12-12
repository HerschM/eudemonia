import 'package:flutter/material.dart';
import 'package:eudaemonia/features/hints/presentation/tips_screen.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// Small link in Settings, under `Show introduction`, that opens the Tips: every one-time hint again,
/// to read. It does not bring a dismissed hint back (Round 8, decision 10).
class TipsLink extends StatelessWidget {
  const TipsLink({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: TextButton(
        key: const Key('settings_tips_link'),
        style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TipsScreen())),
        child: const Text('Tips', style: TextStyle(fontSize: 12.5)),
      ),
    );
  }
}
