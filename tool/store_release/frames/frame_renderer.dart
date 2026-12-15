/// Draws the pictures of a set as one strip, so that the thread runs from one
/// picture into the next.
///
/// The capture is drawn scaled (high filter quality) and, with the phone,
/// turned; its pixels are never changed otherwise, and nothing is drawn over
/// the screen except an enlarged element, which is a crop of the same capture.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'frame_rules.dart';
import 'headline_painter.dart';
import 'store_frames.dart';

/// What one picture of the strip is made of.
class SlotArt {
  const SlotArt({
    required this.frame,
    this.capture,
    this.calloutCrops = const [],
  });

  final StoreFrame frame;

  /// The raw capture; null when it is missing (draft run): the picture then has
  /// no phone.
  final Image? capture;

  /// The crop of the capture for each callout, in the order of
  /// `frame.callouts`; null (or no entry) means that callout is not drawn.
  final List<Rect?> calloutCrops;
}

Color _color(int argb, [double opacity = 1]) =>
    Color(argb).withValues(alpha: opacity);

/// Draws [slots] side by side. Slot `i` has the thread of picture
/// `threadFirstSlot + i` of a set.
Future<Image> renderStrip(List<SlotArt> slots, {int threadFirstSlot = 0}) {
  const w = FrameDesign.pictureWidth;
  const h = FrameDesign.pictureHeight;
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);
  for (var i = 0; i < slots.length; i++) {
    final slot = slots[i];
    final background = slot.frame.background;
    canvas
      ..save()
      ..translate(i * w.toDouble(), 0)
      ..clipRect(const Rect.fromLTWH(0, 0, 1080, 1920));
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 1080, 1920),
      Paint()..color = Color(background.background),
    );
    _drawThread(canvas, background, threadFirstSlot + i);
    final capture = slot.capture;
    if (capture != null) {
      final layout = PhoneLayout(
        slot.frame.phone,
        Size(capture.width.toDouble(), capture.height.toDouble()),
      );
      drawPhone(canvas, background, layout, capture);
      for (var c = 0; c < slot.calloutCrops.length; c++) {
        final crop = slot.calloutCrops[c];
        if (crop == null) continue;
        final spec = slot.frame.callouts[c];
        drawCallout(
          canvas,
          background,
          capture,
          crop,
          calloutRect(
            crop,
            layout,
            scale: spec.scale,
            shift: Offset(spec.shiftX, spec.shiftY),
          ),
          spec.cornerRadius ?? FrameDesign.calloutCornerRadius,
        );
      }
    }
    HeadlineLayout.of(slot.frame).paint(canvas);
    canvas.restore();
  }
  return recorder.endRecording().toImage(w * slots.length, h);
}

/// The thread's height at a place of the strip.
double threadY(double x) =>
    ThreadWave.centreY +
    ThreadWave.amplitude *
        math.sin(2 * math.pi * x / ThreadWave.period + ThreadWave.phase);

/// The thread in one picture, the picture being at place [threadSlot] of a set:
/// a line through it, and a small node at each side, clear of the edges to the
/// pictures next to it. The thread begins at the first picture's left node and
/// ends at the last picture's right node.
void _drawThread(Canvas canvas, FrameBackground background, int threadSlot) {
  const w = FrameDesign.pictureWidth;
  final colour = _color(background.thread, background.threadOpacity);
  final left = threadSlot * w.toDouble(); // the wave's x at this picture's left
  final start = math.max(left, FrameDesign.nodeInset);
  final end = math.min(
    left + w,
    FrameDesign.setSize * w - FrameDesign.nodeInset,
  );
  final path = Path()..moveTo(start - left, threadY(start));
  for (var x = start + 3; x < end; x += 3) {
    path.lineTo(x - left, threadY(x));
  }
  path.lineTo(end - left, threadY(end));
  canvas.drawPath(
    path,
    Paint()
      ..color = colour
      ..style = PaintingStyle.stroke
      ..strokeWidth = FrameDesign.threadWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true,
  );
  final node = Paint()
    ..color = colour
    ..isAntiAlias = true;
  for (final x in [FrameDesign.nodeInset, w - FrameDesign.nodeInset]) {
    canvas.drawCircle(
      Offset(x, threadY(left + x)),
      FrameDesign.nodeRadius,
      node,
    );
  }
}

/// The phone: a soft shadow, its plain outline and the capture inside it, the
/// whole turned by the layout's tilt. Also used by the share images.
void drawPhone(
  Canvas canvas,
  FrameBackground background,
  PhoneLayout layout,
  Image capture,
) {
  const bezel = FrameDesign.bezel;
  final pivot = layout.pivot;
  final outer = RRect.fromRectAndRadius(
    layout.outerRect,
    const Radius.circular(FrameDesign.phoneCornerRadius),
  );
  final inner = RRect.fromRectAndRadius(
    layout.outerRect.deflate(bezel),
    const Radius.circular(FrameDesign.phoneCornerRadius - bezel),
  );
  canvas
    ..save()
    ..translate(pivot.dx, pivot.dy)
    ..rotate(layout.tiltRadians)
    ..translate(-pivot.dx, -pivot.dy);
  // A soft shadow under the phone.
  canvas.drawRRect(
    outer.shift(const Offset(0, 30)),
    Paint()
      ..color = const Color(0xFF000000)
          .withValues(alpha: background.shadowOpacity)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 38),
  );
  if (background.rim) {
    canvas.drawRRect(
      outer.inflate(1.5),
      Paint()
        ..color = _color(FrameColors.cream, 0.30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..isAntiAlias = true,
    );
  }
  canvas.drawRRect(
    outer,
    Paint()
      ..color = Color(FrameColors.phoneBezel)
      ..isAntiAlias = true,
  );
  canvas
    ..save()
    ..clipRRect(inner, doAntiAlias: true);
  canvas.drawImageRect(
    capture,
    Rect.fromLTWH(0, 0, capture.width.toDouble(), capture.height.toDouble()),
    layout.outerRect.deflate(bezel),
    Paint()
      ..filterQuality = FilterQuality.high
      ..isAntiAlias = true,
  );
  canvas
    ..restore()
    ..restore();
}

/// An enlarged element: [crop] of [capture] drawn straight at [target] with
/// rounded corners, a shadow and a hairline outside it. Also used by the share
/// images.
void drawCallout(
  Canvas canvas,
  FrameBackground background,
  Image capture,
  Rect crop,
  Rect target,
  double cornerRadius,
) {
  // On whole pixels, so that a copy at the capture's own size is not blurred.
  final rect = Rect.fromLTWH(
    target.left.roundToDouble(),
    target.top.roundToDouble(),
    target.width.roundToDouble(),
    target.height.roundToDouble(),
  );
  final round = RRect.fromRectAndRadius(rect, Radius.circular(cornerRadius));
  canvas.drawRRect(
    round.shift(const Offset(0, 18)),
    Paint()
      ..color = const Color(0xFF000000)
          .withValues(alpha: background.shadowOpacity)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26),
  );
  canvas
    ..save()
    ..clipRRect(round, doAntiAlias: true);
  canvas.drawImageRect(
    capture,
    crop,
    rect,
    Paint()
      ..filterQuality = rect.width == crop.width && rect.height == crop.height
          ? FilterQuality.none
          : FilterQuality.high
      ..isAntiAlias = true,
  );
  canvas.restore();
  // The hairline lies outside the copy, so that none of its pixels is hidden.
  canvas.drawRRect(
    round.inflate(FrameDesign.calloutBorderWidth / 2),
    Paint()
      ..color = Color(background.border)
      ..style = PaintingStyle.stroke
      ..strokeWidth = FrameDesign.calloutBorderWidth
      ..isAntiAlias = true,
  );
}

/// [rgba] ([width] x [height], opaque) made [factor] times smaller by the mean
/// of each [factor] x [factor] block: the picture as the store's list shows it.
Uint8List downscaleRgba(Uint8List rgba, int width, int height, int factor) {
  if (width % factor != 0 || height % factor != 0) {
    throw ArgumentError('$width x $height does not divide by $factor');
  }
  final ow = width ~/ factor;
  final oh = height ~/ factor;
  final out = Uint8List(ow * oh * 4);
  final area = factor * factor;
  for (var y = 0; y < oh; y++) {
    for (var x = 0; x < ow; x++) {
      var r = 0, g = 0, b = 0, a = 0;
      for (var dy = 0; dy < factor; dy++) {
        var at = ((y * factor + dy) * width + x * factor) * 4;
        for (var dx = 0; dx < factor; dx++) {
          r += rgba[at];
          g += rgba[at + 1];
          b += rgba[at + 2];
          a += rgba[at + 3];
          at += 4;
        }
      }
      final to = (y * ow + x) * 4;
      out[to] = (r + area ~/ 2) ~/ area;
      out[to + 1] = (g + area ~/ 2) ~/ area;
      out[to + 2] = (b + area ~/ 2) ~/ area;
      out[to + 3] = (a + area ~/ 2) ~/ area;
    }
  }
  return out;
}
