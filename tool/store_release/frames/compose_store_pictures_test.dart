// ignore_for_file: avoid_print
//
// A tool, not a test of the app: turns the raw captures of the capture tool
// into the framed Google Play pictures (`STORE_PICTURE_PRINCIPLES.md`).
//
//   STORE_RAW=<folder with <scene>.png and <scene>.labels.json> \
//   STORE_OUT=<folder for the pictures> \
//   [STORE_OVERVIEW=<png: the eight side by side at 270 px wide>] \
//   [STORE_PREVIEW=<folder: carousel.png and first_view.png, a sharp look at
//                   the eight as the store lists them; never uploaded>] \
//   [STORE_SHARE=<folder: share_9x16.png, share_1x1.png and share_4x3.png,
//                 picture 1 with the brand row on top, to send in a message,
//                 and the final 4:3 one, share_4x3_final.png, with the app's
//                 mark and the name in thickened Marcellus; never uploaded>] \
//   [STORE_DRAFT=1] \
//   ~/flutter/bin/flutter test tool/store_release/frames/compose_store_pictures_test.dart
//
// Without STORE_RAW it is skipped. STORE_DRAFT=1 skips a frame whose capture
// is missing, and the enlarged elements of a frame whose labels are missing,
// with a warning; without it both stop the run. The rules of the set
// (`frame_rules.dart`) always stop it.
//
// The alternatives to some of the eight (`alternativeFrames`) are written to
// `<STORE_OUT>/alternatives/`, each drawn in its own place of the strip, so
// that its thread meets the neighbours. The eight and the spare are drawn as
// they always were.
//
// The share images (`share_images.dart`) are not part of the store set: they
// go only to STORE_SHARE, and their rules (`share_rules.dart`) stop the run
// like the others. A missing store icon always stops it.

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

import 'frame_renderer.dart';
import 'frame_rules.dart';
import 'headline_painter.dart';
import 'labels.dart';
import 'png_rgb.dart';
import 'share_composer.dart';
import 'share_images.dart';
import 'share_rules.dart';
import 'store_frames.dart';

/// The most Google Play takes for one picture.
const int _maxFileBytes = 8 * 1024 * 1024;

/// An enlarged element keeps at least this far below the headline's boxes.
const double _headlineClearance = 24;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final raw = Platform.environment['STORE_RAW'];
  test(
    'composes the store pictures from the raw captures',
    () async {
      final out = Platform.environment['STORE_OUT'];
      if (out == null || out.isEmpty) {
        fail('Set STORE_OUT to the folder the pictures are written to.');
      }
      await _compose(
        rawDir: raw!,
        outDir: out,
        overviewPath: Platform.environment['STORE_OVERVIEW'],
        previewDir: Platform.environment['STORE_PREVIEW'],
        shareDir: Platform.environment['STORE_SHARE'],
        draft: Platform.environment['STORE_DRAFT'] == '1',
      );
    },
    skip: raw == null || raw.isEmpty
        ? 'Skipped: set STORE_RAW (the folder of raw captures) and STORE_OUT '
              '(where the pictures go); see the top of this file.'
        : false,
    timeout: const Timeout(Duration(minutes: 10)),
  );
}

Future<ui.Image> _decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  return frame.image;
}

/// One frame read, checked and ready to draw.
class _Prepared {
  _Prepared(this.art, this.skipped);

  final SlotArt art;

  /// True when the capture is missing (draft run): nothing is written for it.
  final bool skipped;
}

Future<void> _compose({
  required String rawDir,
  required String outDir,
  required String? overviewPath,
  required String? previewDir,
  required String? shareDir,
  required bool draft,
}) async {
  final started = Stopwatch()..start();
  final setProblems = [
    ...checkFrameSet(storeFrames, spareFrame),
    ...checkAlternatives(alternativeFrames, storeFrames),
  ];
  if (setProblems.isNotEmpty) {
    fail('The set breaks its rules:\n  ${setProblems.join('\n  ')}');
  }
  if (!Directory(rawDir).existsSync()) {
    fail('STORE_RAW "$rawDir" is not a folder.');
  }
  await loadHeadlineFonts('tool/store_release/frames/fonts');

  final warnings = <String>[];
  final errors = <String>[];

  Future<_Prepared> prepare(StoreFrame frame) async {
    final scene = File('$rawDir/${frame.scene}.png');
    final headline = HeadlineLayout.of(frame);
    // The headline's rules need no capture: the phone's size is the capture's.
    final nominal = PhoneLayout(
      frame.phone,
      ui.Size(
        FrameDesign.pictureWidth.toDouble(),
        FrameDesign.pictureHeight.toDouble(),
      ),
    );
    if (!headlineAreaFits(headline.boxes)) {
      errors.add(
        '${frame.file}: the headline covers more than '
        '${(FrameDesign.headlineMaxShare * 100).round()} % of the picture',
      );
    }
    final phoneTop = nominal.corners.map((c) => c.dy).reduce(math.min);
    if (headline.bottom > phoneTop) {
      errors.add(
        '${frame.file}: the headline (down to y = '
        '${headline.bottom.round()}) reaches the phone (from y = '
        '${phoneTop.round()})',
      );
    }

    if (!scene.existsSync()) {
      final message = '${frame.file}: the capture ${scene.path} is missing';
      if (draft) {
        warnings.add('$message; frame skipped');
        return _Prepared(SlotArt(frame: frame), true);
      }
      errors.add(message);
      return _Prepared(SlotArt(frame: frame), true);
    }
    final capture = await _decode(scene.readAsBytesSync());
    if (capture.width != FrameDesign.pictureWidth ||
        capture.height != FrameDesign.pictureHeight) {
      errors.add(
        '${frame.file}: the capture is ${capture.width} x ${capture.height}, '
        'it must be ${FrameDesign.pictureWidth} x '
        '${FrameDesign.pictureHeight}',
      );
      return _Prepared(SlotArt(frame: frame), true);
    }
    final size = ui.Size(capture.width.toDouble(), capture.height.toDouble());

    // One crop for each callout, in order; null where it cannot be drawn.
    final crops = List<ui.Rect?>.filled(frame.callouts.length, null);
    List<SceneLabel>? labels;
    final labelsFile = File('$rawDir/${frame.scene}.labels.json');
    if (labelsFile.existsSync()) {
      try {
        labels = parseLabels(labelsFile.readAsStringSync());
      } on StoreFrameError catch (e) {
        errors.add('${frame.file}: ${labelsFile.path}: ${e.message}');
      }
    }
    final layout = PhoneLayout(frame.phone, size);
    for (var c = 0; c < frame.callouts.length; c++) {
      final spec = frame.callouts[c];
      final name = '${frame.file} callout ${c + 1}';
      if (spec.rect == null && labels == null) {
        if (!labelsFile.existsSync()) {
          final message =
              '$name: ${labelsFile.path} is missing, the enlarged element '
              'cannot be found';
          if (draft) {
            warnings.add('$message; drawn without it');
          } else {
            errors.add(message);
          }
        }
        continue;
      }
      try {
        final crop = calloutCropOf(spec, capture: size, labels: labels);
        crops[c] = crop;
        final target = calloutRect(
          crop,
          layout,
          scale: spec.scale,
          shift: ui.Offset(spec.shiftX, spec.shiftY),
        );
        final problem = checkCalloutInside(target, name);
        if (problem != null) errors.add(problem);
        // The words of the screen the copy must leave room round.
        final places = <String, ui.Rect>{
          for (final rect in spec.keepClearOfRects)
            'the measured rect $rect': ui.Rect.fromLTRB(
              rect[0].toDouble(),
              rect[1].toDouble(),
              rect[2].toDouble(),
              rect[3].toDouble(),
            ),
        };
        if (spec.keepClearOf.isNotEmpty) {
          if (labels == null) {
            final message =
                '$name: ${labelsFile.path} is missing, the words it must keep '
                'clear of cannot be found';
            if (draft) {
              warnings.add('$message; not checked');
            } else {
              errors.add(message);
            }
          } else {
            for (final pattern in spec.keepClearOf) {
              places[pattern] = labelBounds(labels, pattern);
            }
          }
        }
        if (places.isNotEmpty) {
          final clear = checkCalloutKeepsClear(
            target,
            layout,
            places,
            spec.keepClearBy,
            name,
          );
          if (clear != null) errors.add(clear);
        }
        if (target.top < headline.bottom + _headlineClearance) {
          errors.add(
            '$name: the enlarged element (from y = ${target.top.round()}) '
            'comes nearer than ${_headlineClearance.round()} px to the '
            'headline (down to y = ${headline.bottom.round()}); move the '
            'phone or shift the element',
          );
        }
      } on StoreFrameError catch (e) {
        errors.add('$name: ${e.message}');
      }
    }
    return _Prepared(
      SlotArt(frame: frame, capture: capture, calloutCrops: crops),
      false,
    );
  }

  final prepared = [for (final f in storeFrames) await prepare(f)];
  final spare = await prepare(spareFrame);
  final alternatives = [
    for (final a in alternativeFrames) await prepare(a.frame),
  ];
  if (errors.isNotEmpty) {
    fail('The pictures cannot be made:\n  ${errors.join('\n  ')}');
  }

  Directory(outDir).createSync(recursive: true);
  final written = <String>[];

  Future<Uint8List> rgbaOf(ui.Image image) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return data!.buffer.asUint8List();
  }

  void write(String file, Uint8List png) {
    final path = '$outDir/$file.png';
    File(path).parent.createSync(recursive: true);
    File(path).writeAsBytesSync(png);
    written.add(path);
  }

  const w = FrameDesign.pictureWidth;
  const h = FrameDesign.pictureHeight;
  final strip = await renderStrip([for (final p in prepared) p.art]);
  final stripRgba = await rgbaOf(strip);
  for (var i = 0; i < prepared.length; i++) {
    if (prepared[i].skipped) continue;
    write(
      prepared[i].art.frame.file,
      encodePngRgb(
        w,
        h,
        cropRgbaToRgb(
          stripRgba,
          stripWidth: w * prepared.length,
          x: i * w,
          width: w,
          height: h,
        ),
      ),
    );
  }
  // An alternative: the strip drawn again with it in the place of the picture
  // it replaces (so that its thread meets the neighbours), and only that slot
  // cut out.
  for (var a = 0; a < alternativeFrames.length; a++) {
    if (alternatives[a].skipped) continue;
    final slot = storeFrames.indexWhere(
      (f) => f.file == alternativeFrames[a].alternativeTo,
    );
    final again = await renderStrip([
      for (var i = 0; i < prepared.length; i++)
        i == slot ? alternatives[a].art : prepared[i].art,
    ]);
    write(
      '$alternativesFolder/${alternativeFrames[a].frame.file}',
      encodePngRgb(
        w,
        h,
        cropRgbaToRgb(
          await rgbaOf(again),
          stripWidth: w * prepared.length,
          x: slot * w,
          width: w,
          height: h,
        ),
      ),
    );
  }
  if (!spare.skipped) {
    final alone = await renderStrip([
      spare.art,
    ], threadFirstSlot: spareThreadSlot);
    write(
      spare.art.frame.file,
      encodePngRgb(
        w,
        h,
        cropRgbaToRgb(
          await rgbaOf(alone),
          stripWidth: w,
          x: 0,
          width: w,
          height: h,
        ),
      ),
    );
  }

  if (overviewPath != null && overviewPath.isNotEmpty) {
    const factor = w ~/ FrameDesign.overviewWidth;
    final small = downscaleRgba(stripRgba, w * prepared.length, h, factor);
    final ow = FrameDesign.overviewWidth * prepared.length;
    final oh = h ~/ factor;
    File(overviewPath).parent.createSync(recursive: true);
    File(overviewPath).writeAsBytesSync(
      encodePngRgb(
        ow,
        oh,
        cropRgbaToRgb(small, stripWidth: ow, x: 0, width: ow, height: oh),
      ),
    );
    written.add(overviewPath);
  }

  // The preview is drawn from the files just written, the ones to upload.
  if (previewDir != null && previewDir.isNotEmpty) {
    final pictures = <ui.Image>[
      for (final p in prepared)
        if (!p.skipped)
          await _decode(
            File('$outDir/${p.art.frame.file}.png').readAsBytesSync(),
          ),
    ];
    for (final sheet in _previewSheets) {
      final image = await _drawPreview(sheet, pictures);
      final path = '$previewDir/${sheet.name}.png';
      File(path).parent.createSync(recursive: true);
      File(path).writeAsBytesSync(
        encodePngRgb(
          image.width,
          image.height,
          cropRgbaToRgb(
            await rgbaOf(image),
            stripWidth: image.width,
            x: 0,
            width: image.width,
            height: image.height,
          ),
        ),
      );
      print('preview  $path  ${image.width}x${image.height}');
    }
  }

  // The share images, to their own folder: not part of the store set.
  final shareSizesOnDisk = <String, ({int width, int height})>{};
  if (shareDir != null && shareDir.isNotEmpty) {
    try {
      for (final path in await composeShareImages(
        rawDir: rawDir,
        outDir: shareDir,
        draft: draft,
        warnings: warnings,
      )) {
        written.add(path);
        final file = path.split('/').last.replaceAll('.png', '');
        shareSizesOnDisk[path] = shareSizes[shareRatioOf(file)]!;
      }
    } on StoreFrameError catch (e) {
      fail(e.message);
    }
  }

  // The format check, on what is on disk: every picture is 1080 x 1920 (a
  // share image has its own size), 8-bit RGB without alpha, and small enough
  // for Google Play.
  final formatErrors = <String>[];
  for (final path in written) {
    final bytes = File(path).readAsBytesSync();
    final header = readPngHeader(bytes);
    final isOverview = path == overviewPath;
    final share = shareSizesOnDisk[path];
    final expectW =
        share?.width ??
        (isOverview ? FrameDesign.overviewWidth * prepared.length : w);
    final expectH =
        share?.height ??
        (isOverview ? h ~/ (w ~/ FrameDesign.overviewWidth) : h);
    final fine =
        header.width == expectW &&
        header.height == expectH &&
        header.bitDepth == 8 &&
        header.colorType == 2 &&
        bytes.length <= _maxFileBytes;
    print(
      '${fine ? 'ok ' : 'BAD'}  $path  ${header.width}x${header.height}  '
      '${header.bitDepth}-bit colour type ${header.colorType}  '
      '${(bytes.length / 1024).round()} KB',
    );
    if (!fine) formatErrors.add(path);
  }
  for (final warning in warnings) {
    print('WARNING  $warning');
  }
  print(
    'Done in ${(started.elapsedMilliseconds / 1000).toStringAsFixed(1)} s.',
  );
  expect(formatErrors, isEmpty, reason: 'pictures in a wrong format');
}

/// One sheet of the preview: a sharp look at the set as Google Play lists it,
/// for the eye only (never uploaded). The layout approximates the store's
/// (pictures with rounded corners and gaps on its white page); its exact
/// measures were not taken from Google.
class _PreviewSheet {
  const _PreviewSheet(
    this.name, {
    required this.pictureWidth,
    required this.gap,
    required this.margin,
    required this.radius,
    this.sheetWidth,
  });

  final String name;
  final double pictureWidth;
  final double gap;
  final double margin;
  final double radius;

  /// The sheet's width; null is as wide as all the pictures. A phone's store
  /// page is cut at the phone's width.
  final double? sheetWidth;
}

const List<_PreviewSheet> _previewSheets = [
  // The eight side by side at half their size: sharp at any zoom a screen
  // gives it (the 270-px overview is for the store-size check, not for this).
  _PreviewSheet('carousel', pictureWidth: 540, gap: 24, margin: 48, radius: 28),
  // The first pictures as a phone's store page shows them, at the width of the
  // emulator's screen (1080 px): two whole and the third cut by the edge.
  _PreviewSheet(
    'first_view',
    pictureWidth: 400,
    gap: 24,
    margin: 48,
    radius: 24,
    sheetWidth: 1080,
  ),
];

/// Draws [pictures] (the written 1080 x 1920 files) onto one [sheet], each
/// scaled down with high filter quality and rounded, with a faint outline so
/// that a light picture keeps its edge on the white page.
Future<ui.Image> _drawPreview(_PreviewSheet sheet, List<ui.Image> pictures) {
  final pw = sheet.pictureWidth;
  final ph = pw * FrameDesign.pictureHeight / FrameDesign.pictureWidth;
  final width =
      (sheet.sheetWidth ??
              sheet.margin * 2 +
                  pictures.length * pw +
                  (pictures.length - 1) * sheet.gap)
          .round();
  final height = (sheet.margin * 2 + ph).round();
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
    ..drawRect(
      ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
  for (var i = 0; i < pictures.length; i++) {
    final left = sheet.margin + i * (pw + sheet.gap);
    if (left >= width) break;
    final place = ui.Rect.fromLTWH(left, sheet.margin, pw, ph);
    final round = ui.RRect.fromRectAndRadius(
      place,
      ui.Radius.circular(sheet.radius),
    );
    final image = pictures[i];
    canvas
      ..save()
      ..clipRRect(round, doAntiAlias: true)
      ..drawImageRect(
        image,
        ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        place,
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      )
      ..restore()
      ..drawRRect(
        round,
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const ui.Color(0x1F000000),
      );
  }
  return recorder.endRecording().toImage(width, height);
}
