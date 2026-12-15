// The final share image (user decision 2026-12-15): of the three options for
// the name (Instrument Serif, Fraunces, Manrope) the user took none ("not
// looking good") and chose from a sheet of 24 fonts: "let's go with 11
// Marcellus but make the letters thicker to suite with the logo. generate the
// final image". These tests pin that one picture; `shareOptions` holds it
// alone.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:eudaemonia/features/theme/app_icons.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/store_release/frames/headline_painter.dart';
import '../../tool/store_release/frames/labels.dart';
import '../../tool/store_release/frames/share_images.dart';
import '../../tool/store_release/frames/share_renderer.dart';
import '../../tool/store_release/frames/share_rules.dart';
import '../../tool/store_release/frames/store_frames.dart';

/// The labels of the capture `synthesis_step` as the capture tool recorded
/// them (release 1.0.0+5), the ones the example is found and kept clear by.
final List<SceneLabel> _labels = [
  const SceneLabel(
    'Example. Three thoughts: Mom\'s birthday is on the fourteenth.',
    ui.Rect.fromLTRB(180, 252, 900, 899),
  ),
  const SceneLabel('SYNTHESIS', ui.Rect.fromLTRB(437, 962, 643, 1006)),
  const SceneLabel(
    'From scattered to sorted',
    ui.Rect.fromLTRB(125, 1027, 955, 1111),
  ),
];

/// Where the ink of [text] drawn in [style] lies, as shares of the font size,
/// from the top left of its text box, and the baseline's share: found by
/// drawing it large and reading the pixels (the stroke of a thickened
/// wordmark is part of the ink when [style] has one).
Future<
  ({double left, double top, double right, double bottom, double baseline})
>
_ink(String text, TextStyle style) async {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout();
  const pad = 200;
  final w = (painter.width + 2 * pad).ceil();
  final h = (painter.height + 2 * pad).ceil();
  final recorder = ui.PictureRecorder();
  painter.paint(ui.Canvas(recorder), const Offset(200, 200));
  final image = await recorder.endRecording().toImage(w, h);
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  var minX = w, minY = h, maxX = 0, maxY = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (data.getUint8((y * w + x) * 4 + 3) > 128) {
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
  }
  final size = style.fontSize!;
  return (
    left: (minX - pad) / size,
    top: (minY - pad) / size,
    right: (maxX + 1 - pad) / size,
    bottom: (maxY + 1 - pad) / size,
    baseline:
        painter.computeDistanceToActualBaseline(TextBaseline.alphabetic) / size,
  );
}

TextStyle _style(ShareWordmark wordmark, double size) => TextStyle(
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
  color: const Color(0xFF000000),
);

String problems(List<ShareImage> images) =>
    checkShareImages(images, storeFrames).join('\n');

/// An option for the negative tests, with a field changed.
ShareImage option({
  String? file,
  double? iconSize,
  HeadlineMetrics? headline,
  ShareWordmark? wordmark,
  double? wordFontSize,
}) {
  final good = shareOptions.first;
  return ShareImage(
    file: file ?? good.file,
    width: good.width,
    height: good.height,
    base: good.base,
    brandTop: good.brandTop,
    iconSize: iconSize ?? good.iconSize,
    brandGap: good.brandGap,
    wordFontSize: wordFontSize ?? good.wordFontSize,
    headline: headline ?? good.headline,
    phone: good.phone,
    callouts: good.callouts,
    logo: good.logo,
    wordmark: wordmark ?? good.wordmark,
  );
}

HeadlineMetrics headlineOf(double fontSize, double keyWordFontSize) =>
    HeadlineMetrics(
      left: 80,
      firstBaseline: 609,
      lineGap: 95,
      fontSize: fontSize,
      keyWordFontSize: keyWordFontSize,
    );

void main() {
  setUpAll(() async {
    await loadHeadlineFonts('tool/store_release/frames/fonts');
    await loadShareFonts('tool/store_release/frames/fonts');
  });

  group('the final share image', () {
    test('is one 4:3 picture called share_4x3_final, next to the three share '
        'images, not among them (the options of the name were not taken)', () {
      expect(shareOptions.map((o) => o.file), ['share_4x3_final']);
      for (final o in shareOptions) {
        expect((o.width, o.height), (1440, 1080), reason: o.file);
        expect(shareRatioOf(o.file), '4x3');
      }
      expect(shareImages.map((i) => i.file), [
        'share_9x16',
        'share_1x1',
        'share_4x3',
      ]);
      final files = [...shareImages, ...shareOptions].map((i) => i.file);
      expect(files.toSet(), hasLength(4));
    });

    test('sets the name in Marcellus, the user\'s choice, thickened by a '
        'stroke round its letters ("make the letters thicker to suite with '
        'the logo")', () {
      final marcellus = shareOptions.single.wordmark;
      expect(marcellus, same(ShareWordmark.marcellus));
      expect(marcellus.fontAsset, endsWith('marcellus/Marcellus-Regular.ttf'));
      expect(marcellus.family, 'StoreMarcellus');
      expect(marcellus.weight, 400, reason: 'Marcellus has one weight');
      // 4 % of the font size: the hairlines match the mark's lines; at 5 %
      // the letters begin to blob, at 3 % they stay thin.
      expect(marcellus.strokeShare, inInclusiveRange(0.03, 0.05));
      expect(marcellus.strokeShare, 0.04);
      // The three share images have no stroke.
      for (final i in shareImages) {
        expect(i.wordmark.strokeShare, 0, reason: i.file);
      }
      expect(ShareWordmark.inter.strokeShare, 0);
      expect({marcellus.family, ShareWordmark.inter.family}, hasLength(2));
    });

    test('has its font in the repository, TrueType, with its licence beside '
        'it, and the fonts of the refused options are gone', () {
      final o = shareOptions.single;
      final file = File(o.wordmark.fontAsset);
      expect(file.existsSync(), isTrue, reason: o.wordmark.fontAsset);
      // 0x00010000: the TrueType scaler type.
      expect(file.readAsBytesSync().sublist(0, 4), [0, 1, 0, 0]);
      final licence = File('${file.parent.path}/OFL.txt');
      expect(licence.existsSync(), isTrue, reason: file.parent.path);
      expect(licence.readAsStringSync(), contains('SIL Open Font License'));
      expect(
        File(ShareBrand.markFontAsset).existsSync(),
        isTrue,
        reason: 'the app\'s own icon font',
      );
      for (final gone in [
        'tool/store_release/frames/fonts/fraunces',
        'tool/store_release/frames/fonts/manrope',
        'tool/store_release/frames/fonts/instrumentserif/'
            'InstrumentSerif-Regular.ttf',
      ]) {
        expect(
          FileSystemEntity.typeSync(gone),
          FileSystemEntityType.notFound,
          reason: '$gone was only for the refused options',
        );
      }
      // The headline's fonts stay.
      for (final kept in [
        'tool/store_release/frames/fonts/instrumentserif/'
            'InstrumentSerif-Italic.ttf',
        'tool/store_release/frames/fonts/inter/Inter-Variable.ttf',
      ]) {
        expect(File(kept).existsSync(), isTrue, reason: kept);
      }
    });

    test('draw the app\'s own mark alone, in the app\'s glyph, no square: '
        'the glyph U+E900 of its icon font, 110 to 150 px high', () {
      expect(ShareBrand.markCodePoint, AppIcons.mark.codePoint);
      expect(AppIcons.mark.fontFamily, 'AppLogoIcon');
      expect(ShareBrand.markFontAsset, 'assets/fonts/AppLogoIcon.ttf');
      for (final o in shareOptions) {
        expect(o.logo, ShareLogo.appMark, reason: o.file);
        expect(o.iconSize, inInclusiveRange(110, 150), reason: o.file);
      }
    });

    test('set the headline smaller than the brand: 64 px with a key word of '
        '86, in the fonts it has had', () {
      for (final o in shareOptions) {
        expect(o.headline.fontSize, 64, reason: o.file);
        expect(o.headline.keyWordFontSize, 86, reason: o.file);
        expect(o.headline.left, ShareBrand.left);
        expect(o.wordFontSize, greaterThan(o.headline.keyWordFontSize));
        expect(o.iconSize, greaterThan(o.headline.keyWordFontSize));
        expect(o.base.file, '01_thoughts_to_notes');
      }
      // The headline's fonts are the store pictures' (HeadlineLayout).
      expect(interFamily, ShareWordmark.inter.family);
    });

    test('keep the phone and the example of the 4:3 picture', () {
      final four = shareImages[2];
      for (final o in shareOptions) {
        expect(o.phone.scale, four.phone.scale, reason: o.file);
        expect(o.phone.centerX, four.phone.centerX);
        expect(o.phone.top, four.phone.top);
        expect(o.phone.tiltDegrees, four.phone.tiltDegrees);
        final example = o.callouts.single;
        final was = four.callouts.single;
        expect(
          [example.scale, example.shiftX, example.shiftY, example.keepClearBy],
          [was.scale, was.shiftX, was.shiftY, was.keepClearBy],
        );
        expect(example.keepClearOf, was.keepClearOf);
        expect(example.keepClearOfRects, was.keepClearOfRects);
      }
    });

    test('keep every rule, with the three share images', () {
      expect(
        checkShareImages([...shareImages, ...shareOptions], storeFrames),
        isEmpty,
      );
      expect(checkShareImages(shareOptions, storeFrames), isEmpty);
    });

    test('stand as one block, brand row and headline, centred vertically '
        'in the picture', () {
      for (final o in shareOptions) {
        final headline = HeadlineLayout.of(o.base, metrics: o.headline);
        // From the top of the mark to the baseline of the second line.
        final top = brandIconRect(o).top;
        final bottom = o.headline.firstBaseline + o.headline.lineGap;
        expect((top + bottom) / 2, closeTo(540, 2), reason: o.file);
        expect(headline.offsets, hasLength(2));
      }
    });

    test('are right as laid out with the real fonts: inside the picture, '
        'clear of each other, of the phone and of the words of the screen', () {
      final crop = calloutCrop(
        _labels,
        const ['Example. Three thoughts*'],
        margin: 12,
        capture: const ui.Size(1080, 1920),
      );
      for (final o in shareOptions) {
        final headline = HeadlineLayout.of(o.base, metrics: o.headline);
        final found = checkShareGeometry(
          o,
          brandRow: brandRowRect(o, brandWordWidth(o)),
          headlineBoxes: [
            for (var i = 0; i < headline.offsets.length; i++)
              headline.offsets[i] & headline.boxes[i],
          ],
          calloutCrops: [crop],
          places: {
            'SYNTHESIS': _labels[1].bounds,
            'From scattered to sorted': _labels[2].bounds,
          },
        );
        expect(found, isEmpty, reason: o.file);
      }
    });
  });

  group('the three share images are as they were', () {
    // The numbers of `shareImages` before the options: a change of them is a
    // change of the pictures the user already has.
    test('9:16', () {
      final i = shareImages[0];
      expect(i.logo, ShareLogo.storeIcon);
      expect(i.wordmark.family, 'StoreInter');
      expect(
        [i.brandTop, i.iconSize, i.brandGap, i.wordFontSize],
        [100, 140, 32, 140],
      );
      expect(
        [
          i.headline.firstBaseline,
          i.headline.lineGap,
          i.headline.fontSize,
          i.headline.keyWordFontSize,
        ],
        [392, 136, 92, 124],
      );
      expect(
        [i.phone.scale, i.phone.centerX, i.phone.top, i.phone.tiltDegrees],
        [0.78, 540, 630, 2.5],
      );
    });

    test('1:1', () {
      final i = shareImages[1];
      expect(i.logo, ShareLogo.storeIcon);
      expect(i.wordmark.family, 'StoreInter');
      expect(
        [i.brandTop, i.iconSize, i.brandGap, i.wordFontSize],
        [40, 130, 28, 130],
      );
      expect(
        [
          i.headline.firstBaseline,
          i.headline.lineGap,
          i.headline.fontSize,
          i.headline.keyWordFontSize,
        ],
        [268, 112, 76, 102],
      );
      expect(
        [i.phone.scale, i.phone.centerX, i.phone.top, i.phone.tiltDegrees],
        [0.66, 540, 436, 2.5],
      );
      final e = i.callouts.single;
      expect([e.scale, e.shiftX, e.shiftY, e.keepClearBy], [0.69, 0, -8, 25]);
    });

    test('4:3', () {
      final i = shareImages[2];
      expect(i.logo, ShareLogo.storeIcon);
      expect(i.wordmark.family, 'StoreInter');
      expect(
        [i.brandTop, i.iconSize, i.brandGap, i.wordFontSize],
        [310, 140, 32, 140],
      );
      expect(
        [
          i.headline.firstBaseline,
          i.headline.lineGap,
          i.headline.fontSize,
          i.headline.keyWordFontSize,
        ],
        [600, 136, 92, 124],
      );
      expect(
        [i.phone.scale, i.phone.centerX, i.phone.top, i.phone.tiltDegrees],
        [0.62, 1030, 48, 2.5],
      );
      final e = i.callouts.single;
      expect([e.scale, e.shiftX, e.shiftY, e.keepClearBy], [0.65, 0, -8, 24]);
    });

    test('their wordmark is the headline\'s Inter, semibold, as before', () {
      expect(ShareWordmark.inter.family, interFamily);
      expect(ShareWordmark.inter.weight, 600);
      expect(ShareWordmark.inter.opticalSize, 32);
      expect(ShareWordmark.inter.letterSpacing, -0.02);
      expect(ShareWordmark.inter.capHeightShare, ShareBrand.capHeightShare);
      expect(FrameDesign.headlineWeight, 600);
    });
  });

  group('the brand row with the mark', () {
    test('puts the mark\'s ink at the left edge, then the ink of the name '
        'after the gap, the name\'s capitals centred on the mark', () {
      final o = shareOptions[0];
      final ink = brandIconRect(o);
      expect(ink.left, 80);
      expect(ink.top, o.brandTop);
      expect(ink.height, 130);
      expect(ink.width, closeTo(130 * 0.82 / 0.92, 1e-9));
      final word = brandWordPlace(o);
      // The ink of the first letter, its stroke included, begins one gap after
      // the mark's ink.
      expect(
        word.left +
            o.wordFontSize *
                (o.wordmark.inkLeftShare - o.wordmark.strokeShare / 2),
        closeTo(ink.right + o.brandGap, 1e-9),
      );
      final cap = o.wordFontSize * o.wordmark.capHeightShare;
      expect(word.baseline - cap / 2, closeTo(ink.center.dy, 1e-9));
      final row = brandRowRect(o, 0);
      expect(row.left, 80);
      // The stroke adds half its width on every side of the letters' ink.
      final half = o.wordmark.strokeShare / 2;
      expect(
        row.right,
        closeTo(
          word.left + o.wordFontSize * (o.wordmark.inkRightShare + half),
          1e-9,
        ),
      );
      // The tallest letter of the name or the mark sets the row's top.
      expect(
        row.top,
        closeTo(
          [
            ink.top,
            word.baseline - o.wordFontSize * (o.wordmark.ascenderShare + half),
          ].reduce((a, b) => a < b ? a : b),
          1e-9,
        ),
      );
    });

    test('is the store icon\'s as before for the share images', () {
      final i = shareImages[0];
      expect(brandIconRect(i), const ui.Rect.fromLTWH(80, 100, 140, 140));
      expect(brandWordPlace(i).left, 80 + 140 + 32);
    });

    test('has the ratio of a share image\'s name', () {
      expect(shareRatioOf('share_4x3'), '4x3');
      expect(shareRatioOf('share_4x3_final'), '4x3');
      expect(shareRatioOf('share_4x3_option_a_instrument_serif'), '4x3');
      expect(shareRatioOf('share_1x1'), '1x1');
      expect(shareRatioOf('01_thoughts_to_notes'), isNull);
    });
  });

  group('the measures of the mark and of the names are true', () {
    // They were measured by drawing at 600 px; drawn again at 400 px they are
    // the same within a pixel or two (0.006 of the size).
    const tolerance = 0.006;

    test('the mark\'s ink in its text box', () async {
      final ink = await _ink(
        String.fromCharCode(ShareBrand.markCodePoint),
        const TextStyle(
          fontFamily: shareMarkFamily,
          fontSize: 400,
          height: 1.0,
          color: Color(0xFF000000),
        ),
      );
      expect(ink.left, closeTo(ShareBrand.markInkLeft, tolerance));
      expect(ink.top, closeTo(ShareBrand.markInkTop, tolerance));
      expect(ink.right, closeTo(ShareBrand.markInkRight, tolerance));
      expect(ink.bottom, closeTo(ShareBrand.markInkBottom, tolerance));
      expect(
        (ink.right - ink.left) / (ink.bottom - ink.top),
        closeTo(ShareBrand.markInkWidthShare, tolerance),
      );
    });

    for (final wordmark in [ShareWordmark.inter, ShareWordmark.marcellus]) {
      test('${wordmark.family}: capital, x-height, ascender and the ink of '
          'Eudae', () async {
        final style = _style(wordmark, 400);
        final cap = await _ink('E', style);
        final x = await _ink('x', style);
        final d = await _ink('d', style);
        final word = await _ink(ShareBrand.word, style);
        expect(
          cap.baseline - cap.top,
          closeTo(wordmark.capHeightShare, tolerance),
        );
        expect(x.baseline - x.top, closeTo(wordmark.xHeightShare, tolerance));
        expect(d.baseline - d.top, closeTo(wordmark.ascenderShare, tolerance));
        expect(word.left, closeTo(wordmark.inkLeftShare, tolerance));
        expect(word.right, closeTo(wordmark.inkRightShare, tolerance));
      });
    }
  });

  test('the stroke thickens Marcellus by half its width on every side, and '
      'the counters of a and e stay open', () async {
    final w = ShareWordmark.marcellus;
    final plain = _style(w, 400);
    final outline = TextStyle(
      fontFamily: w.family,
      fontSize: 400,
      height: 1.0,
      letterSpacing: w.letterSpacing * 400,
      foreground: Paint()
        ..color = const Color(0xFF000000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w.strokeShare * 400
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    final thin = await _ink(ShareBrand.word, plain);
    final thick = await _ink(ShareBrand.word, outline);
    final half = w.strokeShare / 2;
    expect(thick.left, closeTo(thin.left - half, 0.006));
    expect(thick.right, closeTo(thin.right + half, 0.006));
    expect(thick.top, closeTo(thin.top - half, 0.006));
    expect(thick.bottom, closeTo(thin.bottom + half, 0.006));
    // The "e" is wider than 0.3 of the size, so a stroke of 4 % does not fill
    // in its counter, and none above 6 % is allowed (a rule).
    final e = await _ink('e', plain);
    expect(e.right - e.left, greaterThan(0.3));
    expect(w.strokeShare, lessThan(0.06));
  });

  group('the rules catch, for the mark and the names', () {
    test('a valid option is accepted (the helper is sound)', () {
      expect(checkShareImages([option()], storeFrames), isEmpty);
    });

    test('a mark smaller than 110 or larger than 150 px', () {
      expect(problems([option(iconSize: 109)]), contains('110 to 150'));
      expect(problems([option(iconSize: 151)]), contains('110 to 150'));
      expect(checkShareImages([option(iconSize: 110)], storeFrames), isEmpty);
      expect(checkShareImages([option(iconSize: 150)], storeFrames), isEmpty);
    });

    test(
      'a headline below 60 px next to the mark (the store icon keeps 76)',
      () {
        expect(
          problems([option(headline: headlineOf(59, 86))]),
          contains('not below 60'),
        );
        expect(
          checkShareImages([option(headline: headlineOf(60, 86))], storeFrames),
          isEmpty,
        );
      },
    );

    test('a name that is not the largest line', () {
      expect(
        problems([option(wordFontSize: 86)]),
        contains('the brand row is the largest line'),
      );
    });

    test('a file name of an option with a ratio that does not exist, or a '
        'size that is not its ratio', () {
      expect(
        problems([option(file: 'share_2x3_option_a')]),
        contains('share_'),
      );
      expect(
        problems([option(file: 'share_1x1_option_a')]),
        contains('the ratio 1x1 is 1080 x 1080'),
      );
    });

    test('a stroke below 0 or above 6 % of the font size', () {
      ShareWordmark stroked(double share) => ShareWordmark(
        family: 'X',
        fontAsset: 'x.ttf',
        weight: 400,
        strokeShare: share,
        capHeightShare: 0.7,
        xHeightShare: 0.5,
        ascenderShare: 0.7,
        inkLeftShare: 0.05,
        inkRightShare: 2.5,
      );
      expect(problems([option(wordmark: stroked(0.061))]), contains('fill in'));
      expect(problems([option(wordmark: stroked(-0.01))]), contains('fill in'));
      expect(
        checkShareImages([option(wordmark: stroked(0.06))], storeFrames),
        isEmpty,
      );
      expect(
        checkShareImages([option(wordmark: stroked(0))], storeFrames),
        isEmpty,
      );
    });

    test('a wordmark weight outside 100 to 900', () {
      const heavy = ShareWordmark(
        family: 'X',
        fontAsset: 'x.ttf',
        weight: 1000,
        capHeightShare: 0.7,
        xHeightShare: 0.5,
        ascenderShare: 0.7,
        inkLeftShare: 0.05,
        inkRightShare: 2.5,
      );
      expect(problems([option(wordmark: heavy)]), contains('weight'));
    });
  });

  test(
    'the font is a real font: the name drawn in it is wider than 200 px',
    () {
      for (final o in shareOptions) {
        expect(brandWordWidth(o), greaterThan(200), reason: o.file);
      }
    },
  );
}
