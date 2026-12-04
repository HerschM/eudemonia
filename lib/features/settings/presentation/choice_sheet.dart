import 'package:flutter/material.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// One option of a [ChoiceSheet]: the [key] of its row, a [preview] drawn in front, its [title] and
/// one [line] about it, and an optional [trailing] widget (for example "Added").
class ChoiceSheetOption {
  final Key key;
  final Widget preview;
  final String title;
  final String line;
  final Widget? trailing;
  final VoidCallback onTap;

  const ChoiceSheetOption({
    required this.key,
    required this.preview,
    required this.title,
    required this.line,
    required this.onTap,
    this.trailing,
  });
}

/// The content of a bottom sheet that offers a short list of options and a [footer] line: the
/// widget chooser and the Quick Settings tile chooser share it so they look the same. Pure: it only
/// reports taps through each option's `onTap`.
class ChoiceSheet extends StatelessWidget {
  final String title;
  final List<ChoiceSheetOption> options;
  final String footer;

  const ChoiceSheet({super.key, required this.title, required this.options, required this.footer});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                title,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
              ),
            ),
            for (final option in options)
              ListTile(
                key: option.key,
                minTileHeight: 56,
                leading: option.preview,
                title: Text(option.title,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                subtitle: Text(option.line, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                trailing: option.trailing,
                onTap: option.onTap,
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Text(
                footer,
                style: const TextStyle(fontSize: 12, height: 1.4, color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small drawing of what an option adds: its symbols on a rounded chip. The hairline keeps the chip
/// visible on the sheet, which has the same fill.
class ChoicePreviewChip extends StatelessWidget {
  final List<IconData> icons;

  const ChoicePreviewChip({super.key, required this.icons});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(AppColors.buttonRadius),
        border: Border.all(color: AppColors.borderFocus),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < icons.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Icon(icons[i], color: AppColors.accentCapture, size: 22),
          ],
        ],
      ),
    );
  }
}
