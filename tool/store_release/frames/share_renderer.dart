/// Draws a share image: the background, the phone with the enlarged example
/// over its place, the brand row and the headline. One picture on its own, so
/// no thread.
///
/// As in the store frames the capture is only scaled (high filter quality) and
/// turned with the phone, and the enlarged example is a crop of the same
/// capture; the icon is scaled the same way.
library;

import 'dart:ui';

import 'package:flutter/painting.dart';

import 'frame_renderer.dart';
import 'frame_rules.dart';
import 'headline_painter.dart';
import 'share_images.dart';
import 'share_rules.dart';
import 'store_frames.dart';

/// What one share image is made of.
class ShareArt {
  const ShareArt({
    required this.image,
    required this.capture,
    required this.icon,
    required this.calloutCrops,
  });

  final ShareImage image;

  /// The raw capture of the base picture's scene.
  final Image capture;

  /// The store icon.
  final Image icon;

  /// The crop of the capture for each of the image's callouts, in order.
  final List<Rect> calloutCrops;
}

TextPainter _wordPainter(ShareImage image) {
  final size = image.wordFontSize;
  return TextPainter(
    text: TextSpan(
      text: ShareBrand.word,
      style: TextStyle(
        fontFamily: interFamily,
        fontSize: size,
        fontWeight: FontWeight.w600,
        fontVariations: const [
          FontVariation('wght', FrameDesign.headlineWeight),
          FontVariation('opsz', 32),
        ],
        letterSpacing: -0.02 * size,
        height: 1.0,
        color: Color(image.base.background.headline),
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
}

/// The width of the brand word at this image's size (the fonts are loaded).
double brandWordWidth(ShareImage image) => _wordPainter(image).width;

/// Draws [art] into a picture of the image's own size.
Future<Image> renderShareImage(ShareArt art) {
  final image = art.image;
  final background = image.base.background;
  final width = image.width;
  final height = image.height;
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder)
    ..clipRect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()));
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = Color(background.background),
  );
  final layout = PhoneLayout(
    image.phone,
    Size(art.capture.width.toDouble(), art.capture.height.toDouble()),
  );
  drawPhone(canvas, background, layout, art.capture);
  for (var c = 0; c < image.callouts.length; c++) {
    final spec = image.callouts[c];
    final crop = art.calloutCrops[c];
    drawCallout(
      canvas,
      background,
      art.capture,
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
  _drawBrandRow(canvas, background, art);
  HeadlineLayout.of(image.base, metrics: image.headline).paint(canvas);
  return recorder.endRecording().toImage(width, height);
}

void _drawBrandRow(Canvas canvas, FrameBackground background, ShareArt art) {
  final image = art.image;
  final rect = brandIconRect(image);
  final round = RRect.fromRectAndRadius(
    rect,
    Radius.circular(rect.width * ShareBrand.iconCornerShare),
  );
  // A soft shadow under the icon, as under the phone and the example.
  canvas.drawRRect(
    round.shift(Offset(0, rect.width * 0.07)),
    Paint()
      ..color = const Color(0xFF000000)
          .withValues(alpha: background.shadowOpacity)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, rect.width * 0.12),
  );
  canvas
    ..save()
    ..clipRRect(round, doAntiAlias: true);
  canvas.drawImageRect(
    art.icon,
    Rect.fromLTWH(0, 0, art.icon.width.toDouble(), art.icon.height.toDouble()),
    rect,
    Paint()
      ..filterQuality = FilterQuality.high
      ..isAntiAlias = true,
  );
  canvas.restore();
  final painter = _wordPainter(image);
  final word = brandWordPlace(image);
  final baseline = painter.computeDistanceToActualBaseline(
    TextBaseline.alphabetic,
  );
  painter.paint(canvas, Offset(word.left, word.baseline - baseline));
}
