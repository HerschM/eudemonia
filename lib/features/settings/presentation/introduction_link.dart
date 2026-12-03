import 'package:flutter/material.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_view.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// Small link in Settings that plays the introduction again. It does not change whether the
/// first-run introduction has been seen.
class IntroductionLink extends StatelessWidget {
  const IntroductionLink({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: TextButton(
        key: const Key('settings_introduction_link'),
        style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (routeContext) =>
                IntroductionView(firstRun: false, onFinished: () => Navigator.of(routeContext).pop()),
          ),
        ),
        child: const Text('Show introduction', style: TextStyle(fontSize: 12.5)),
      ),
    );
  }
}
