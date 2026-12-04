import 'package:flutter/material.dart';
import 'package:eudaemonia/features/capture/native_capture_channel.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:eudaemonia/features/theme/app_icons.dart';

/// One home-screen widget the chooser offers: its symbols, name and one line about it.
class WidgetChoice {
  final CaptureWidgetKind kind;
  final String title;
  final String description;
  final List<IconData> icons;

  const WidgetChoice({required this.kind, required this.title, required this.description, required this.icons});
}

/// The three widgets Settings offers (user report 2026-12-04: the variations were not visible in the app).
const widgetChoices = <WidgetChoice>[
  WidgetChoice(
    kind: CaptureWidgetKind.record,
    title: 'Record',
    description: 'The microphone alone. One cell.',
    icons: [Icons.mic_rounded],
  ),
  WidgetChoice(
    kind: CaptureWidgetKind.write,
    title: 'Write',
    description: 'The pen alone. One cell.',
    icons: [AppIcons.writtenNote],
  ),
  WidgetChoice(
    kind: CaptureWidgetKind.both,
    title: 'Record & write',
    description: 'Both side by side. Two cells.',
    icons: [Icons.mic_rounded, AppIcons.writtenNote],
  ),
];

/// Content of the sheet that lets the user pick which widget to put on the home screen
/// (`add_widget_sheet`; options `add_widget_record`, `add_widget_write`, `add_widget_both`).
/// Pure: it only reports the choice through [onChosen].
class WidgetChooserSheet extends StatelessWidget {
  final List<WidgetChoice> options;
  final ValueChanged<CaptureWidgetKind> onChosen;

  const WidgetChooserSheet({super.key, this.options = widgetChoices, required this.onChosen});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Choose a widget',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
              ),
            ),
            for (final option in options)
              ListTile(
                key: Key('add_widget_${option.kind.name}'),
                minTileHeight: 56,
                leading: _WidgetPreview(icons: option.icons),
                title: Text(option.title,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                subtitle: Text(option.description,
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                onTap: () => onChosen(option.kind),
              ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Text(
                'Any of them can be widened on the home screen.',
                style: TextStyle(fontSize: 12, height: 1.4, color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small drawing of the widget: its symbols on a rounded chip. The hairline keeps the chip
/// visible on the sheet, which has the same fill.
class _WidgetPreview extends StatelessWidget {
  final List<IconData> icons;

  const _WidgetPreview({required this.icons});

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
