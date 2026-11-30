import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:eudaemonia/features/theme/app_icons.dart';

/// "The AI is thinking" indicator: a small spark that turns one full circle per loop (with a slight
/// pulse), followed by [label] with a soft band of light sweeping across it. [ThinkingIndicator.iconOnly]
/// draws the turning spark alone. One animation controller, repainted in its own layer. Replaces
/// the round spinner. Still (no turn, no pulse, no sweep) when the system asks for no animation or
/// when [animate] is false. Pure presentational widget.
class ThinkingIndicator extends StatefulWidget {
  /// The text drawn beside the spark; null for the icon-only form.
  final String? label;

  /// What a screen reader says; the label itself when there is one.
  final String semanticLabel;
  final TextStyle? style;
  final Color? color;
  final double iconSize;

  /// False draws the indicator without motion, e.g. for work that is queued but not running.
  final bool animate;

  const ThinkingIndicator({
    super.key,
    required String this.label,
    this.style,
    this.color,
    this.iconSize = 13,
    this.animate = true,
  }) : semanticLabel = label;

  /// The spark alone, with no text and no gap; [semanticLabel] says what it stands for.
  const ThinkingIndicator.iconOnly({
    super.key,
    required this.semanticLabel,
    this.color,
    this.iconSize = 13,
    this.animate = true,
  })  : label = null,
        style = null;

  @override
  State<ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<ThinkingIndicator> with SingleTickerProviderStateMixin {
  static const _loop = Duration(milliseconds: 2000);

  late final AnimationController _controller = AnimationController(vsync: this, duration: _loop);
  bool _systemAllowsMotion = true;

  bool get _moving => widget.animate && _systemAllowsMotion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _systemAllowsMotion = !MediaQuery.disableAnimationsOf(context);
    _syncController();
  }

  @override
  void didUpdateWidget(covariant ThinkingIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncController();
  }

  void _syncController() {
    if (_moving) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? AppColors.accentAI;
    final style = (widget.style ?? const TextStyle(fontSize: 11, fontWeight: FontWeight.w700))
        .copyWith(color: AppColors.textPrimary);
    return RepaintBoundary(
      child: Semantics(
        label: widget.semanticLabel,
        excludeSemantics: true,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _moving ? _controller.value : 0.0;
            // One breath per loop (0.85 .. 1.1 of the icon size) while the spark makes one full turn.
            final breath = _moving ? math.sin(t * 2 * math.pi) : 0.0;
            final label = widget.label;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.rotate(
                  key: const Key('thinking_spark_rotation'),
                  angle: t * 2 * math.pi,
                  child: Transform.scale(
                    scale: 0.975 + breath * 0.125,
                    child: Icon(AppIcons.mark, key: const Key('thinking_spark'), size: widget.iconSize, color: color),
                  ),
                ),
                if (label != null) ...[
                  const SizedBox(width: 6),
                  _moving ? _sweptLabel(label, style, color, t) : Text(label, style: style.copyWith(color: color)),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  /// The label in [color], with a lighter band travelling from left to right.
  Widget _sweptLabel(String label, TextStyle style, Color color, double t) {
    final highlight = Color.lerp(color, AppColors.textPrimary, 0.75)!;
    return ShaderMask(
      key: const Key('thinking_sweep'),
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => LinearGradient(
        colors: [color, color, highlight, color, color],
        stops: const [0.0, 0.35, 0.5, 0.65, 1.0],
        // Sliding the gradient from one label width left to one right moves the band across, with a rest at both ends.
        transform: _SlideGradient(t),
      ).createShader(bounds),
      child: Text(label, style: style),
    );
  }
}

/// Slides a gradient from fully left of the shaded box (at 0) to fully right of it (at 1).
class _SlideGradient extends GradientTransform {
  final double progress;

  const _SlideGradient(this.progress);

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * (progress * 2 - 1), 0.0, 0.0);
}
