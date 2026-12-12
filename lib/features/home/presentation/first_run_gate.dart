import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/home/application/first_run_step.dart';
import 'package:eudaemonia/features/home/presentation/main_navigation_shell.dart';
import 'package:eudaemonia/features/introduction/application/introduction_settings.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_view.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// The app's first screen: the introduction on a fresh install, otherwise the navigation shell. The
/// shell is not built while the introduction shows, because building it starts the capture service,
/// whose Android permission dialogs must come after the introduction.
class FirstRunGate extends ConsumerWidget {
  const FirstRunGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final step = ref.watch(firstRunStepProvider);
    final Widget page = switch (step) {
      FirstRunStep.undecided => const Scaffold(backgroundColor: AppColors.background),
      FirstRunStep.introduction => IntroductionView(
        firstRun: true,
        onFinished: () => ref.read(introductionSettingsProvider.notifier).markSeen(),
      ),
      FirstRunStep.app => const MainNavigationShell(),
    };
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      child: KeyedSubtree(key: ValueKey(step), child: page),
    );
  }
}
