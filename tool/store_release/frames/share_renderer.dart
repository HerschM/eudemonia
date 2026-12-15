/// Draws a share image: the background, the phone with the enlarged example
/// over its place, the brand row and the headline. One picture on its own, so
/// no thread.
///
/// As in the store frames the capture is only scaled (high filter quality) and
/// turned with the phone, and the enlarged example is a crop of the same
/// capture; the icon is scaled the same way.
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show FontLoader;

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

  /// The store icon (null where no image draws it).
  final Image? icon;

  /// The crop of the capture for each of the image's callouts, in order.
  final List<Rect> calloutCrops;
}

/// The family the mark's font is registered under (not the app's own).
const String shareMarkFamily = 'StoreAppLogo';

/// Registers the font of the final image's wordmark and the app's mark from
/// [fontsDir] (the `fonts` folder next to this file) and the repository's
/// `assets/fonts`. A file that is missing is an error: a name in a fallback
/// font would be wrong without looking wrong.
Future<void> loadShareFonts(String fontsDir) async {
  Future<void> load(String family, String path) async {
    final file = File(path);
    if (!file.existsSync()) {
      throw StoreFrameError('the font file $path is missing');
    }
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    await loader.load();
  }

  await load(ShareWordmark.marcellus.family, ShareWordmark.marcellus.fontAsset);
  await load(shareMarkFamily, ShareBrand.markFontAsset);
}

/// The word as a filled text, or with [outline] as the stroke round its
/// letters that thickens a font of a single weight (same colour, round
/// joins). Both lay out the same.
TextPainter _wordPainter(ShareImage image, {bool outline = false}) {
  final size = image.wordFontSize;
  final wordmark = image.wordmark;
  // The store icon's row sets the name in the headline's colour; the mark's
  // row in ink (the same colour on gold).
  final colour = image.logo == ShareLogo.appMark
      ? FrameColors.ink
      : image.base.background.headline;
  return TextPainter(
    text: TextSpan(
      text: ShareBrand.word,
      style: TextStyle(
        fontFamily: wordmark.family,
        fontSize: size,
        fontWeight: FontWeight.values[(wordmark.weight ~/ 100) - 1],
        fontVariations: [
          FontVariation('wght', wordmark.weight.toDouble()),
          if (wordmark.opticalSize != null)
            FontVariation('opsz', wordmark.opticalSize!),
        ],
        letterSpacing: wordmark.letterSpacing * size,
        height: 1.0,
        color: outline ? null : Color(colour),
        foreground: outline
            ? (Paint()
                ..color = Color(colour)
                ..style = PaintingStyle.stroke
                ..strokeWidth = wordmark.strokeShare * size
                ..strokeJoin = StrokeJoin.round
                ..strokeCap = StrokeCap.round
                ..isAntiAlias = true)
            : null,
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
  if (image.logo == ShareLogo.appMark) {
    _drawMark(canvas, image);
  } else {
    _drawStoreIcon(canvas, background, art);
  }
  final painter = _wordPainter(image);
  final word = brandWordPlace(image);
  final baseline = painter.computeDistanceToActualBaseline(
    TextBaseline.alphabetic,
  );
  final at = Offset(word.left, word.baseline - baseline);
  painter.paint(canvas, at);
  if (image.wordmark.strokeShare > 0) {
    _wordPainter(image, outline: true).paint(canvas, at);
  }
}

/// The app's own mark alone, in ink: its glyph, positioned so that its ink
/// (not its text box) is where the brand row puts the logo.
void _drawMark(Canvas canvas, ShareImage image) {
  final ink = brandIconRect(image);
  final fontSize =
      image.iconSize / (ShareBrand.markInkBottom - ShareBrand.markInkTop);
  final painter = TextPainter(
    text: TextSpan(
      text: String.fromCharCode(ShareBrand.markCodePoint),
      style: TextStyle(
        fontFamily: shareMarkFamily,
        fontSize: fontSize,
        height: 1.0,
        color: const Color(FrameColors.ink),
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  painter.paint(
    canvas,
    Offset(
      ink.left - ShareBrand.markInkLeft * fontSize,
      ink.top - ShareBrand.markInkTop * fontSize,
    ),
  );
}

/// The store icon: scaled, with rounded corners and a soft shadow under it, as
/// under the phone and the example.
void _drawStoreIcon(Canvas canvas, FrameBackground background, ShareArt art) {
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
    art.icon!,
    Rect.fromLTWH(
      0,
      0,
      art.icon!.width.toDouble(),
      art.icon!.height.toDouble(),
    ),
    rect,
    Paint()
      ..filterQuality = FilterQuality.high
      ..isAntiAlias = true,
  );
  canvas.restore();
}
