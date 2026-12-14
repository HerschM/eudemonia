import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:eudaemonia/features/introduction/domain/introduction_content.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_backdrop.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_illustrations.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_motion.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:eudaemonia/features/theme/app_icons.dart';

/// The introduction: a splash with the app's name and logo, then a short tour in five steps. Pure
/// presentation: [onFinished] is called when the person finishes, skips, or goes back from the splash.
/// [firstRun] only changes the last button ("Set up Eudae" and a note about Android's permission
/// dialogs, against "Done" when it is replayed from Settings).
///
/// It takes no text: the question about what the person does is not asked here (Round 8, decision 9).
class IntroductionView extends StatefulWidget {
  final bool firstRun;
  final VoidCallback onFinished;

  const IntroductionView({super.key, required this.firstRun, required this.onFinished});

  @override
  State<IntroductionView> createState() => _IntroductionViewState();
}

class _IntroductionViewState extends State<IntroductionView> {
  static const _stepCount = 5;
  static const _pageCount = _stepCount + 1;
  static const _sidePadding = 28.0;

  final PageController _controller = PageController();
  int _current = 0;

  bool get _onLast => _current == _pageCount - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _goTo(int page, {Duration duration = const Duration(milliseconds: 380)}) {
    if (!_controller.hasClients) return;
    _controller.animateToPage(page, duration: duration, curve: Curves.easeOutCubic);
  }

  void _onBack(bool didPop, Object? result) {
    if (didPop) return;
    if (_current > 0) {
      _goTo(_current - 1);
    } else {
      widget.onFinished();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _onBack,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: IntroductionBackdrop(controller: _controller, pageCount: _pageCount),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  _topRow(),
                  Expanded(
                    child: PageView(
                      controller: _controller,
                      onPageChanged: (page) => setState(() => _current = page),
                      children: [
                        _SplashPage(active: _current == 0, onBegin: () => _goTo(1)),
                        for (var i = 0; i < _stepCount; i++)
                          _StepPage(
                            step: IntroductionContent.steps[i],
                            index: i + 1,
                            active: _current == i + 1,
                            controller: _controller,
                          ),
                      ],
                    ),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    alignment: Alignment.topCenter,
                    child: _current == 0 ? const SizedBox(width: double.infinity) : _bottomBar(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _topRow() {
    return SizedBox(
      height: 48,
      child: Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: AnimatedOpacity(
            opacity: _onLast ? 0 : 1,
            duration: const Duration(milliseconds: 200),
            child: IgnorePointer(
              ignoring: _onLast,
              child: ExcludeSemantics(
                excluding: _onLast,
                child: TextButton(
                  key: const Key('introduction_skip'),
                  style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
                  onPressed: widget.onFinished,
                  child: const Text(IntroductionContent.skipLabel, style: TextStyle(fontSize: 14)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(_sidePadding, 8, _sidePadding, 24),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: _onLast
            ? Column(
                key: const ValueKey('finish'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  _PillButton(
                    key: const Key('introduction_finish'),
                    label: widget.firstRun
                        ? IntroductionContent.finishFirstRunLabel
                        : IntroductionContent.finishReplayLabel,
                    onPressed: widget.onFinished,
                  ),
                  if (widget.firstRun) ...[
                    const SizedBox(height: 12),
                    const Text(
                      IntroductionContent.androidNote,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: AppColors.textTertiary),
                    ),
                  ],
                ],
              )
            : Row(
                key: const ValueKey('next'),
                children: [
                  _StepIndicator(controller: _controller, stepCount: _stepCount, current: _current),
                  const Spacer(),
                  IconButton.filled(
                    key: const Key('introduction_next'),
                    tooltip: IntroductionContent.nextTooltip,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.accentCapture,
                      foregroundColor: AppColors.onAccent,
                      fixedSize: const Size(56, 56),
                    ),
                    icon: const Icon(Icons.arrow_forward_rounded),
                    onPressed: () => _goTo(_current + 1),
                  ),
                ],
              ),
      ),
    );
  }
}

/// The page position, falling back to [fallback] before the pages have been measured.
double _pageOf(PageController controller, int fallback) {
  if (!controller.hasClients || !controller.position.haveDimensions) return fallback.toDouble();
  return controller.page ?? fallback.toDouble();
}

/// The full-width accent pill used by "Begin" and the last step's button.
class _PillButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  const _PillButton({super.key, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.accentCapture,
          foregroundColor: AppColors.onAccent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(27)),
        ),
        onPressed: onPressed,
        child: Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

/// Dots for the five steps; the current one is a wide pill. Widths and colours follow the page value.
class _StepIndicator extends StatelessWidget {
  final PageController controller;
  final int stepCount;
  final int current;

  const _StepIndicator({required this.controller, required this.stepCount, required this.current});

  @override
  Widget build(BuildContext context) {
    final step = current.clamp(1, stepCount);
    return Semantics(
      label: 'Step $step of $stepCount',
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          key: const Key('introduction_indicator'),
          animation: controller,
          builder: (context, _) {
            final page = _pageOf(controller, current);
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < stepCount; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Builder(
                    builder: (context) {
                      final t = (1 - (page - (i + 1)).abs()).clamp(0.0, 1.0);
                      return Container(
                        width: 6 + 16 * t,
                        height: 6,
                        decoration: BoxDecoration(
                          color: Color.lerp(AppColors.borderFocus, AppColors.accentCapture, t),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      );
                    },
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Lets a page scroll vertically when its content does not fit (small screens, large text).
class _ScrollingPage extends StatelessWidget {
  final Widget Function(double availableHeight) builder;

  const _ScrollingPage({required this.builder});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: builder(constraints.maxHeight),
        ),
      ),
    );
  }
}

/// The first page: the mark, the name, a line about the app and the Begin button.
class _SplashPage extends StatelessWidget {
  final bool active;
  final VoidCallback onBegin;

  const _SplashPage({required this.active, required this.onBegin});

  @override
  Widget build(BuildContext context) {
    return IntroductionEntrance(
      active: active,
      duration: const Duration(milliseconds: 1400),
      builder: (context, entrance) => _ScrollingPage(
        builder: (_) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: _IntroductionViewState._sidePadding),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ExcludeSemantics(child: _mark(entrance)),
              const SizedBox(height: 36),
              IntroductionFadeUp(
                entrance: entrance,
                begin: 0.4,
                end: 0.7,
                dy: 12,
                child: const Text(
                  IntroductionContent.splashName,
                  style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 2,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              IntroductionFadeUp(
                entrance: entrance,
                begin: 0.55,
                end: 0.85,
                dy: 12,
                child: const Text(
                  IntroductionContent.splashTagline,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, color: AppColors.textSecondary),
                ),
              ),
              const SizedBox(height: 48),
              IntroductionFadeUp(
                entrance: entrance,
                begin: 0.7,
                end: 1.0,
                dy: 0,
                child: _PillButton(
                  key: const Key('introduction_begin'),
                  label: IntroductionContent.beginLabel,
                  onPressed: onBegin,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mark(Animation<double> entrance) {
    return AnimatedBuilder(
      animation: entrance,
      builder: (context, _) {
        final glow = introductionSlice(entrance.value, 0.0, 0.6);
        final mark = introductionSlice(entrance.value, 0.1, 0.65);
        return SizedBox(
          width: 168,
          height: 168,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Opacity(
                opacity: glow,
                child: Transform.scale(
                  scale: 0.6 + 0.9 * glow,
                  child: Container(
                    width: 168,
                    height: 168,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          AppColors.accentCapture.withValues(alpha: 0.3),
                          AppColors.accentCapture.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Container(
                width: 168,
                height: 168,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                alignment: Alignment.center,
                child: Opacity(
                  opacity: mark,
                  child: Transform.rotate(
                    angle: -(1 - mark) * math.pi / 2,
                    child: Transform.scale(
                      scale: 0.82 + 0.18 * mark,
                      child: const Icon(AppIcons.mark, size: 96, color: AppColors.accentCapture),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// One step: the drawing above, the text below. The drawing moves at a different speed from the text
/// while swiping.
class _StepPage extends StatelessWidget {
  final IntroductionStep step;
  final int index;
  final bool active;
  final PageController controller;

  const _StepPage({
    required this.step,
    required this.index,
    required this.active,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: IntroductionEntrance(
        active: active,
        duration: introductionStepEntrance,
        builder: (context, entrance) => _ScrollingPage(
          builder: (height) {
            final upper = introductionDrawingMaxHeight(step.kind, height);
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: _IntroductionViewState._sidePadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // The drawing, centred in its room. Where it fills the room (the Synthesis example on a
                  // short screen) it still keeps `introductionDrawingGap` above and below it, and the text
                  // starts that much lower (the user, 2026-12-14: on a short screen the word under the
                  // example stood right against the note). A taller screen is laid out as before.
                  ConstrainedBox(
                    constraints: BoxConstraints(minHeight: math.max(0.45 * height, upper)),
                    child: IntrinsicHeight(
                      child: Column(
                        children: [
                          const Expanded(child: SizedBox(height: introductionDrawingGap)),
                          _illustration(context, upper),
                          const Expanded(child: SizedBox(height: introductionDrawingGap)),
                        ],
                      ),
                    ),
                  ),
                  if (step.eyebrow case final eyebrow?) ...[
                    IntroductionFadeUp(
                      entrance: entrance,
                      begin: 0.0,
                      end: 0.2,
                      child: Text(
                        eyebrow.toUpperCase(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.6,
                          color: AppColors.accentCapture,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  IntroductionFadeUp(
                    entrance: entrance,
                    begin: 0.1,
                    end: 0.32,
                    child: Text(
                      step.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  IntroductionFadeUp(
                    entrance: entrance,
                    begin: 0.2,
                    end: 0.45,
                    child: Text(
                      step.body,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16, height: 1.45, color: AppColors.textSecondary),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _illustration(BuildContext context, double maxHeight) {
    final width = MediaQuery.sizeOf(context).width;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final offset = index - _pageOf(controller, index);
        // The drawing lags behind its page and fades out before it could reach the next one.
        final opacity = (1 - 2 * offset.abs()).clamp(0.0, 1.0);
        return Opacity(
          opacity: opacity,
          child: Transform.translate(offset: Offset(-0.35 * offset * width, 0), child: child),
        );
      },
      // As tall as the drawing is, and no taller than [maxHeight]: a larger drawing is scaled down.
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          // Its own entrance, started with the page: a drawing may take longer than the step's text.
          child: IntroductionEntrance(
            active: active,
            duration: introductionDrawingDuration(step.kind),
            builder: (context, entrance) => IntroductionIllustration(kind: step.kind, entrance: entrance),
          ),
        ),
      ),
    );
  }
}
