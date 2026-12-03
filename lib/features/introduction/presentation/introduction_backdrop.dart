import 'package:flutter/material.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// Two large soft glows behind every page. Their centres drift with the page value, so swiping gives
/// a slow parallax. It repaints only when the pages move and uses plain radial gradients, no blur.
class IntroductionBackdrop extends StatelessWidget {
  final PageController controller;
  final int pageCount;

  const IntroductionBackdrop({super.key, required this.controller, required this.pageCount});

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(size: Size.infinite, painter: _BackdropPainter(controller, pageCount)),
    );
  }
}

class _BackdropPainter extends CustomPainter {
  final PageController controller;
  final int pageCount;

  _BackdropPainter(this.controller, this.pageCount) : super(repaint: controller);

  double get _progress {
    if (!controller.hasClients || !controller.position.haveDimensions) return 0;
    return ((controller.page ?? 0) / (pageCount - 1)).clamp(0.0, 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = _progress;
    final radius = size.width * 0.6;
    _glow(
      canvas,
      Offset.lerp(Offset(size.width * -0.05, size.height * 0.12), Offset(size.width * 0.95, size.height * 0.32), t)!,
      radius,
      0.16,
    );
    _glow(
      canvas,
      Offset.lerp(Offset(size.width * 1.05, size.height * 0.92), Offset(size.width * 0.05, size.height * 0.68), t)!,
      radius,
      0.11,
    );
  }

  void _glow(Canvas canvas, Offset centre, double radius, double alpha) {
    final rect = Rect.fromCircle(center: centre, radius: radius);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.accentCapture.withValues(alpha: alpha),
          AppColors.accentCapture.withValues(alpha: 0),
        ],
      ).createShader(rect);
    canvas.drawCircle(centre, radius, paint);
  }

  @override
  bool shouldRepaint(_BackdropPainter oldDelegate) =>
      oldDelegate.controller != controller || oldDelegate.pageCount != pageCount;
}
