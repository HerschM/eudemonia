import 'package:flutter/material.dart';
import 'package:eudaemonia/features/capture/native_capture_channel.dart';
import 'package:eudaemonia/features/settings/presentation/choice_sheet.dart';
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
    return ChoiceSheet(
      title: 'Choose a widget',
      options: [
        for (final option in options)
          ChoiceSheetOption(
            key: Key('add_widget_${option.kind.name}'),
            preview: ChoicePreviewChip(icons: option.icons),
            title: option.title,
            line: option.description,
            onTap: () => onChosen(option.kind),
          ),
      ],
      footer: 'Any of them can be widened on the home screen.',
    );
  }
}
