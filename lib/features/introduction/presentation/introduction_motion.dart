import 'package:flutter/widgets.dart';

/// How long the eyebrow, title and body of a step take to come in; a drawing may take longer
/// (`introductionDrawingDuration`).
const introductionStepEntrance = Duration(milliseconds: 1200);

/// Progress of one part of an entrance: 0 until [begin], then eased up to 1 at [end]. [value] and the
/// bounds are fractions of the whole entrance.
double introductionSlice(double value, double begin, double end, [Curve curve = Curves.easeOutCubic]) {
  if (end <= begin) return value >= end ? 1.0 : 0.0;
  return curve.transform(((value - begin) / (end - begin)).clamp(0.0, 1.0));
}

/// Fades its child in while it rises by [dy] pixels, during the slice [begin]..[end] of [entrance].
class IntroductionFadeUp extends StatelessWidget {
  final Animation<double> entrance;
  final double begin;
  final double end;
  final double dy;
  final Widget child;

  const IntroductionFadeUp({
    super.key,
    required this.entrance,
    required this.begin,
    required this.end,
    this.dy = 16,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: entrance,
      child: child,
      builder: (context, child) {
        final t = introductionSlice(entrance.value, begin, end);
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, (1 - t) * dy), child: child),
        );
      },
    );
  }
}

/// Plays a one-shot entrance the first time [active] is true and then stays at its end. With the
/// system's "remove animations" setting it shows the end state at once. It never repeats, so a test
/// that settles always terminates.
class IntroductionEntrance extends StatefulWidget {
  final bool active;
  final Duration duration;
  final Widget Function(BuildContext context, Animation<double> entrance) builder;

  const IntroductionEntrance({super.key, required this.active, required this.duration, required this.builder});

  @override
  State<IntroductionEntrance> createState() => _IntroductionEntranceState();
}

class _IntroductionEntranceState extends State<IntroductionEntrance> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: widget.duration);
  bool _played = false;
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      _played = true;
      _controller.value = 1;
    } else if (widget.active && !_played) {
      _play();
    }
  }

  @override
  void didUpdateWidget(IntroductionEntrance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_played) _play();
  }

  void _play() {
    _played = true;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controller);
}
