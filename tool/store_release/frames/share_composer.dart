/// Reads the raw captures and the store icon, checks every share image against
/// its rules and writes the pictures (24-bit PNG, no alpha). It stops with one
/// message listing every problem; a missing icon always stops it.
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'frame_rules.dart';
import 'headline_painter.dart';
import 'labels.dart';
import 'png_rgb.dart';
import 'share_images.dart';
import 'share_renderer.dart';
import 'share_rules.dart';
import 'store_frames.dart';

Future<ui.Image> _decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  return frame.image;
}

/// Writes the share images and the options to [outDir] and returns the files
/// written. The headline fonts must be loaded; the fonts of the options are
/// loaded here. With [draft], an image whose capture or
/// labels are missing is skipped with a warning added to [warnings]; without
/// it that stops the run. The icon at [iconPath] must be there, draft or not.
/// Throws [StoreFrameError] on any problem.
Future<List<String>> composeShareImages({
  required String rawDir,
  required String outDir,
  required bool draft,
  required List<String> warnings,
  String iconPath = ShareBrand.iconAsset,
}) async {
  final all = [...shareImages, ...shareOptions];
  final setProblems = checkShareImages(all, storeFrames);
  if (setProblems.isNotEmpty) {
    throw StoreFrameError(
      'The share images break their rules:\n  ${setProblems.join('\n  ')}',
    );
  }
  // The icon is the point of the brand row of the share images: no draft
  // without it. (The options draw the app's mark and need no icon.)
  ui.Image? icon;
  if (all.any((i) => i.logo == ShareLogo.storeIcon)) {
    final iconFile = File(iconPath);
    if (!iconFile.existsSync()) {
      throw StoreFrameError(
        'the store icon $iconPath is missing, the share images cannot be made',
      );
    }
    icon = await _decode(iconFile.readAsBytesSync());
    if (icon.width != icon.height) {
      throw StoreFrameError(
        'the store icon is ${icon.width} x ${icon.height}, it must be square',
      );
    }
  }
  await loadShareFonts('tool/store_release/frames/fonts');

  final errors = <String>[];
  final arts = <ShareArt>[];
  for (final image in all) {
    final scene = File('$rawDir/${image.base.scene}.png');
    final labelsFile = File('$rawDir/${image.base.scene}.labels.json');
    if (!scene.existsSync() || !labelsFile.existsSync()) {
      final missing = scene.existsSync() ? labelsFile.path : scene.path;
      final message = '${image.file}: $missing is missing';
      if (draft) {
        warnings.add('$message; image skipped');
      } else {
        errors.add(message);
      }
      continue;
    }
    final capture = await _decode(scene.readAsBytesSync());
    if (capture.width != FrameDesign.pictureWidth ||
        capture.height != FrameDesign.pictureHeight) {
      errors.add(
        '${image.file}: the capture is ${capture.width} x ${capture.height}, '
        'it must be ${FrameDesign.pictureWidth} x '
        '${FrameDesign.pictureHeight}',
      );
      continue;
    }
    final size = ui.Size(capture.width.toDouble(), capture.height.toDouble());
    final List<SceneLabel> labels;
    try {
      labels = parseLabels(labelsFile.readAsStringSync());
    } on StoreFrameError catch (e) {
      errors.add('${image.file}: ${labelsFile.path}: ${e.message}');
      continue;
    }
    try {
      final crops = [
        for (final spec in image.callouts)
          calloutCropOf(spec, capture: size, labels: labels),
      ];
      final headline = HeadlineLayout.of(image.base, metrics: image.headline);
      final problems = checkShareGeometry(
        image,
        brandRow: brandRowRect(image, brandWordWidth(image)),
        headlineBoxes: [
          for (var i = 0; i < headline.offsets.length; i++)
            headline.offsets[i] & headline.boxes[i],
        ],
        calloutCrops: crops,
        places: {
          for (final spec in image.callouts)
            for (final pattern in spec.keepClearOf)
              pattern: labelBounds(labels, pattern),
        },
      );
      errors.addAll(problems);
      arts.add(
        ShareArt(
          image: image,
          capture: capture,
          icon: icon,
          calloutCrops: crops,
        ),
      );
    } on StoreFrameError catch (e) {
      errors.add('${image.file}: ${e.message}');
    }
  }
  if (errors.isNotEmpty) {
    throw StoreFrameError(
      'The share images cannot be made:\n  ${errors.join('\n  ')}',
    );
  }

  Directory(outDir).createSync(recursive: true);
  final written = <String>[];
  for (final art in arts) {
    final picture = await renderShareImage(art);
    final data = await picture.toByteData(format: ui.ImageByteFormat.rawRgba);
    final rgba = data!.buffer.asUint8List();
    final path = '$outDir/${art.image.file}.png';
    File(path).writeAsBytesSync(
      encodePngRgb(
        picture.width,
        picture.height,
        cropRgbaToRgb(
          rgba,
          stripWidth: picture.width,
          x: 0,
          width: picture.width,
          height: picture.height,
        ),
      ),
    );
    written.add(path);
  }
  return written;
}
