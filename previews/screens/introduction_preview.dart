import 'package:flutter/material.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_view.dart';

import '../preview_theme.dart';

/// The first-run introduction. It renders the production [IntroductionView]; the toggle only chooses
/// between the first-run and the replay wording, and finishing restarts the introduction.
class IntroductionPreview extends StatefulWidget {
  const IntroductionPreview({super.key});

  @override
  State<IntroductionPreview> createState() => _IntroductionPreviewState();
}

class _IntroductionPreviewState extends State<IntroductionPreview> {
  bool _firstRun = true;
  int _run = 0;

  void _restart({bool? firstRun}) => setState(() {
    if (firstRun != null) _firstRun = firstRun;
    _run++;
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        IntroductionView(key: ValueKey('$_run-$_firstRun'), firstRun: _firstRun, onFinished: _restart),
        Positioned(
          left: 12,
          top: 0,
          child: SafeArea(
            child: Material(
              type: MaterialType.transparency,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: const Key('introduction_preview_back'),
                    tooltip: 'Back to the gallery',
                    icon: const Icon(Icons.close, color: PreviewTheme.textSecondary),
                    onPressed: () => Navigator.maybePop(context),
                  ),
                  const SizedBox(width: 4),
                  ChoiceChip(
                    key: const Key('introduction_preview_first_run'),
                    label: const Text('First run'),
                    selected: _firstRun,
                    onSelected: (_) => _restart(firstRun: true),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    key: const Key('introduction_preview_replay'),
                    label: const Text('Replay'),
                    selected: !_firstRun,
                    onSelected: (_) => _restart(firstRun: false),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
