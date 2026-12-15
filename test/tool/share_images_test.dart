import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/store_release/frames/frame_rules.dart';
import '../../tool/store_release/frames/headline_painter.dart';
import '../../tool/store_release/frames/labels.dart';
import '../../tool/store_release/frames/png_rgb.dart';
import '../../tool/store_release/frames/share_composer.dart';
import '../../tool/store_release/frames/share_images.dart';
import '../../tool/store_release/frames/share_renderer.dart';
import '../../tool/store_release/frames/share_rules.dart';
import '../../tool/store_release/frames/store_frames.dart';

/// The labels of the capture `synthesis_step` the share images are made from,
/// as the capture tool recorded them (release 1.0.0+5): the whole example
/// drawing, the word under it and the heading under that.
final List<SceneLabel> _labels = [
  const SceneLabel(
    'Example. Three thoughts: Mom\'s birthday is on the fourteenth.',
    Rect.fromLTRB(180, 252, 900, 899),
  ),
  const SceneLabel('SYNTHESIS', Rect.fromLTRB(437, 962, 643, 1006)),
  const SceneLabel(
    'From scattered to sorted',
    Rect.fromLTRB(125, 1027, 955, 1111),
  ),
];

/// A share image for the negative tests: the 1:1 one, with a field changed.
ShareImage image({
  String? file,
  int? width,
  int? height,
  StoreFrame? base,
  double? brandTop,
  double? iconSize,
  double? brandGap,
  double? wordFontSize,
  HeadlineMetrics? headline,
  PhonePlacement? phone,
  List<CalloutSpec>? callouts,
}) {
  final good = shareImages[1];
  return ShareImage(
    file: file ?? good.file,
    width: width ?? good.width,
    height: height ?? good.height,
    base: base ?? good.base,
    brandTop: brandTop ?? good.brandTop,
    iconSize: iconSize ?? good.iconSize,
    brandGap: brandGap ?? good.brandGap,
    wordFontSize: wordFontSize ?? good.wordFontSize,
    headline: headline ?? good.headline,
    phone: phone ?? good.phone,
    callouts: callouts ?? good.callouts,
  );
}

HeadlineMetrics metrics({
  double left = 80,
  double fontSize = 76,
  double keyWordFontSize = 102,
}) => HeadlineMetrics(
  left: left,
  firstBaseline: 268,
  lineGap: 112,
  fontSize: fontSize,
  keyWordFontSize: keyWordFontSize,
);

String problems(List<ShareImage> images) =>
    checkShareImages(images, storeFrames).join('\n');

void main() {
  setUpAll(() async {
    await loadHeadlineFonts('tool/store_release/frames/fonts');
  });

  group('the share images', () {
    test('are three, in the shapes of a story, a square and a landscape '
        'message, each called share_ and its ratio', () {
      expect(shareImages.map((i) => i.file), [
        'share_9x16',
        'share_1x1',
        'share_4x3',
      ]);
      expect(shareImages.map((i) => (i.width, i.height)), [
        (1080, 1920),
        (1080, 1080),
        (1440, 1080),
      ]);
      expect(shareSizes, {
        '9x16': (width: 1080, height: 1920),
        '1x1': (width: 1080, height: 1080),
        '4x3': (width: 1440, height: 1080),
      });
      // The ratios the user asked for: 1:1 or 4:3, and the store's 9:16.
      expect(1080 / 1920, closeTo(9 / 16, 1e-9));
      expect(1440 / 1080, closeTo(4 / 3, 1e-9));
    });

    test('are made from picture 1 and are not part of the store set', () {
      for (final share in shareImages) {
        expect(share.base.file, '01_thoughts_to_notes', reason: share.file);
        expect(share.base.scene, 'synthesis_step');
        expect(share.base.background, FrameBackground.gold);
        expect(share.base.headlineLines, ['Thoughts in.', 'Notes out.']);
      }
      expect(storeFrames, hasLength(8));
      expect(
        storeFrames.map((f) => f.file).where((f) => f.startsWith('share_')),
        isEmpty,
      );
      expect(checkFrameSet(storeFrames, spareFrame), isEmpty);
    });

    test('keep every rule', () {
      expect(checkShareImages(shareImages, storeFrames), isEmpty);
    });

    test('begin with the brand row: the store icon of 130 to 150 px and the '
        'word Eudae, the largest line, at the headline\'s left edge', () {
      expect(ShareBrand.word, 'Eudae');
      expect(ShareBrand.left, 80);
      for (final share in shareImages) {
        expect(share.iconSize, inInclusiveRange(130, 150), reason: share.file);
        expect(share.headline.left, ShareBrand.left, reason: share.file);
        expect(
          share.wordFontSize,
          greaterThan(share.headline.keyWordFontSize),
          reason: share.file,
        );
        expect(share.iconSize, greaterThan(share.headline.fontSize));
      }
    });

    test('keep the headline of the store picture where they can, and never '
        'set it below 76 px', () {
      final store = shareImages[0].headline;
      expect(store.fontSize, FrameDesign.headlineFontSize);
      expect(store.keyWordFontSize, FrameDesign.keyWordFontSize);
      expect(store.lineGap, FrameDesign.headlineLineGap);
      for (final share in shareImages) {
        expect(
          share.headline.fontSize,
          greaterThanOrEqualTo(ShareBrand.minHeadlineFontSize),
          reason: share.file,
        );
      }
      expect(ShareBrand.minHeadlineFontSize, 76);
    });

    test('show the phone as the store picture does: the same tilt, the '
        'landscape one smaller', () {
      expect(shareImages[0].phone.scale, 0.78);
      expect(
        shareImages[0].phone.tiltDegrees,
        storeFrames.first.phone.tiltDegrees,
      );
      // The square has no room for more once the brand row and the headline
      // stand above the phone (`share_images.dart`).
      expect(shareImages[1].phone.scale, inInclusiveRange(0.6, 0.78));
      expect(shareImages[2].phone.scale, inInclusiveRange(0.6, 0.65));
    });

    test('draw the example of picture 1, keeping clear of SYNTHESIS, the '
        'heading and Skip, not less than 24 px', () {
      for (final share in shareImages) {
        final example = share.callouts.single;
        expect(example.labels, storeFrames.first.callouts.single.labels);
        expect(example.keepClearOf, ['SYNTHESIS', 'From scattered to sorted']);
        expect(example.keepClearOfRects, [
          [928, 110, 1001, 149],
        ]);
        expect(
          example.keepClearBy,
          greaterThanOrEqualTo(FrameDesign.calloutKeepClearBy),
          reason: share.file,
        );
      }
      // The two that keep the phone of the store picture use its example.
      expect(
        shareImages[0].callouts.single.scale,
        storeFrames.first.callouts.single.scale,
      );
      expect(shareImages[0].callouts.single.keepClearBy, 30);
    });

    test('exampleFor is the example of picture 1 at another size', () {
      final spec = exampleFor(
        scale: 0.5,
        shiftX: 3,
        shiftY: -4,
        keepClearBy: 26,
      );
      final store = storeFrames.first.callouts.single;
      expect(spec.labels, store.labels);
      expect(spec.margin, store.margin);
      expect(spec.keepClearOf, store.keepClearOf);
      expect(spec.keepClearOfRects, store.keepClearOfRects);
      expect(
        [spec.scale, spec.shiftX, spec.shiftY, spec.keepClearBy],
        [0.5, 3, -4, 26],
      );
      expect(exampleFor(scale: 0.5, shiftY: 0).keepClearBy, 30);
    });

    test('cannot be made without the store icon, not even as a draft', () {
      for (final draft in [false, true]) {
        expect(
          () => composeShareImages(
            rawDir: 'no/such/raw',
            outDir: 'no/such/out',
            draft: draft,
            warnings: [],
            iconPath: 'no/such/icon.png',
          ),
          throwsA(
            isA<StoreFrameError>().having(
              (e) => e.message,
              'message',
              allOf(contains('store icon'), contains('no/such/icon.png')),
            ),
          ),
          reason: 'draft: $draft',
        );
      }
    });

    test('use the store icon, a square picture that is there', () {
      expect(
        ShareBrand.iconAsset,
        'business/launch/logo_final/google_play/play_store_icon_512.png',
      );
      final file = File(ShareBrand.iconAsset);
      expect(file.existsSync(), isTrue, reason: 'the icon file is missing');
      final header = readPngHeader(file.readAsBytesSync());
      expect(header.width, header.height);
      expect(ShareBrand.iconCornerShare, closeTo(0.22, 1e-9));
    });
  });

  group('the share images\' rules catch', () {
    test('a valid image is accepted (the helper is sound)', () {
      expect(checkShareImages([image()], storeFrames), isEmpty);
    });

    test('a file name that is not share_ and a ratio, or used twice', () {
      expect(problems([image(file: 'share_2x3')]), contains('share_'));
      expect(problems([image(file: '1x1')]), contains('share_'));
      expect(problems([image(), image()]), contains('used twice'));
    });

    test('a size that is not that of its ratio', () {
      expect(
        problems([image(width: 1080, height: 1081)]),
        contains('1080 x 1081, the ratio 1x1 is 1080 x 1080'),
      );
      expect(
        problems([image(file: 'share_4x3')]),
        contains('the ratio 4x3 is 1440 x 1080'),
      );
    });

    test('a picture that is not one of the store pictures', () {
      const stranger = StoreFrame(
        file: '09_other',
        scene: 'note',
        background: FrameBackground.gold,
        headlineLines: ['Thoughts in.', 'Notes out.'],
        keyWord: 'Notes',
        phone: PhonePlacement(
          scale: 0.78,
          centerX: 540,
          top: 470,
          tiltDegrees: 0,
        ),
      );
      expect(
        problems([image(base: stranger)]),
        contains('not one of the store pictures'),
      );
    });

    test('a headline that breaks the headline rules', () {
      const oneWord = StoreFrame(
        file: '01_thoughts_to_notes',
        scene: 'synthesis_step',
        background: FrameBackground.gold,
        headlineLines: ['Notes.', ''],
        keyWord: 'Notes',
        phone: PhonePlacement(
          scale: 0.78,
          centerX: 540,
          top: 470,
          tiltDegrees: 0,
        ),
      );
      expect(problems([image(base: oneWord)]), contains('has 1 word'));
    });

    test('an icon smaller than 130 or larger than 150 px, or without a '
        'space before the word', () {
      expect(problems([image(iconSize: 129)]), contains('130 to 150'));
      expect(problems([image(iconSize: 151)]), contains('130 to 150'));
      expect(checkShareImages([image(iconSize: 130)], storeFrames), isEmpty);
      expect(checkShareImages([image(iconSize: 150)], storeFrames), isEmpty);
      expect(problems([image(brandGap: 0)]), contains('space before the word'));
    });

    test('a brand row that is not the largest line', () {
      // The key word is 102 px: the word must be larger.
      expect(
        problems([image(wordFontSize: 102)]),
        contains('the brand row is the largest line'),
      );
      expect(
        problems([image(wordFontSize: 90)]),
        contains('the brand row is the largest line'),
      );
      expect(
        problems([
          image(headline: metrics(fontSize: 130, keyWordFontSize: 130)),
        ]),
        contains('the brand row is the largest line'),
      );
    });

    test('a headline below 76 px, or a key word smaller than the rest', () {
      expect(
        problems([
          image(headline: metrics(fontSize: 75, keyWordFontSize: 102)),
        ]),
        contains('not below 76'),
      );
      expect(
        checkShareImages([
          image(headline: metrics(fontSize: 76, keyWordFontSize: 76)),
        ], storeFrames),
        isEmpty,
      );
      expect(
        problems([image(headline: metrics(fontSize: 90, keyWordFontSize: 80))]),
        contains('key word'),
      );
    });

    test('a brand row and a headline that do not start at the same left '
        'edge', () {
      expect(
        problems([image(headline: metrics(left: 60))]),
        contains('starts at x = 60'),
      );
    });

    test('a phone that leans out through the side of its picture', () {
      expect(
        problems([
          image(
            phone: const PhonePlacement(
              scale: 0.95,
              centerX: 540,
              top: 470,
              tiltDegrees: 3,
            ),
          ),
        ]),
        contains('outside the picture'),
      );
      // The landscape picture is wider: the same phone further right is fine.
      expect(
        checkPhonePlacementInside(
          const PhonePlacement(
            scale: 0.62,
            centerX: 1030,
            top: 48,
            tiltDegrees: 2.5,
          ),
          const Size(1440, 1080),
        ),
        isNull,
      );
      expect(
        checkPhonePlacementInside(
          const PhonePlacement(
            scale: 0.62,
            centerX: 1030,
            top: 48,
            tiltDegrees: 2.5,
          ),
          const Size(1080, 1080),
        ),
        contains('right'),
      );
    });

    test('no enlarged example, or an example that may hide a word of the '
        'screen', () {
      expect(
        problems([image(callouts: const [])]),
        contains('the enlarged example'),
      );
      expect(
        problems([
          image(
            callouts: [
              const CalloutSpec(labels: ['Example. Three thoughts*']),
            ],
          ),
        ]),
        allOf(
          contains('"SYNTHESIS"'),
          contains('"From scattered to sorted"'),
          contains('Skip'),
        ),
      );
      expect(
        problems([
          image(
            callouts: [exampleFor(scale: 0.66, shiftY: 0, keepClearBy: 23)],
          ),
        ]),
        contains('not less than 24'),
      );
      expect(
        problems([
          image(
            callouts: [
              const CalloutSpec(labels: ['A'], rect: [0, 0, 10, 10]),
            ],
          ),
        ]),
        contains('exactly one of labels and rect'),
      );
    });
  });

  group('the brand row', () {
    test(
      'is the icon, then the word with its capitals centred on the icon',
      () {
        final share = image(
          brandTop: 100,
          iconSize: 140,
          brandGap: 32,
          wordFontSize: 140,
        );
        expect(brandIconRect(share), const Rect.fromLTWH(80, 100, 140, 140));
        final word = brandWordPlace(share);
        expect(word.left, 80 + 140 + 32);
        // The capitals are 0.727 of 140 px high and centred on y = 170.
        final cap = 140 * ShareBrand.capHeightShare;
        expect(word.baseline - cap / 2, closeTo(170, 1e-9));
        final row = brandRowRect(share, 400);
        expect(row.left, 80);
        expect(row.right, closeTo(80 + 140 + 32 + 400, 1e-9));
        // The icon sets the height of the row (the capitals are lower).
        expect(row.top, 100);
        expect(row.bottom, 240);
      },
    );

    test('has a real word of a width that fits beside its icon', () {
      for (final share in shareImages) {
        final width = brandWordWidth(share);
        expect(width, greaterThan(200), reason: share.file);
        final row = brandRowRect(share, width);
        expect(row.height, share.iconSize);
        expect(row.left, 80);
      }
    });
  });

  group('where the pieces stand', () {
    // The pieces of the square image, with boxes of the size the text has.
    final share = shareImages[1];
    final crop = calloutCrop(
      _labels,
      const ['Example. Three thoughts*'],
      margin: 12,
      capture: const Size(1080, 1920),
    );
    Map<String, Rect> places() => {
      'SYNTHESIS': _labels[1].bounds,
      'From scattered to sorted': _labels[2].bounds,
    };
    List<String> geometry(
      ShareImage image, {
      Rect? brandRow,
      List<Rect>? headlineBoxes,
    }) => checkShareGeometry(
      image,
      brandRow: brandRow ?? brandRowRect(image, brandWordWidth(image)),
      headlineBoxes:
          headlineBoxes ??
          (() {
            final headline = HeadlineLayout.of(
              image.base,
              metrics: image.headline,
            );
            return [
              for (var i = 0; i < headline.offsets.length; i++)
                headline.offsets[i] & headline.boxes[i],
            ];
          })(),
      calloutCrops: [crop],
      places: places(),
    );

    test('are right in all three images, with the real fonts', () {
      for (final image in shareImages) {
        expect(geometry(image), isEmpty, reason: image.file);
      }
    });

    test('the headline stands 24 px below the brand row, and the whole text '
        '24 px inside the picture', () {
      final row = brandRowRect(share, 500);
      final low = Rect.fromLTWH(80, row.bottom + 24, 300, 100);
      final near = Rect.fromLTWH(80, row.bottom + 23, 300, 100);
      final outsideLeft = Rect.fromLTWH(20, row.bottom + 24, 300, 100);
      String all(List<String> p) => p.join('\n');
      expect(
        all(geometry(share, brandRow: row, headlineBoxes: [low])),
        isNot(contains('brand row')),
      );
      expect(
        all(geometry(share, brandRow: row, headlineBoxes: [near])),
        contains('brand row'),
      );
      expect(
        all(geometry(share, brandRow: row, headlineBoxes: [outsideLeft])),
        contains('edge of the picture'),
      );
      expect(
        all(
          geometry(
            share,
            brandRow: const Rect.fromLTWH(10, 40, 300, 130),
            headlineBoxes: [low],
          ),
        ),
        contains('edge of the picture'),
      );
    });

    test('the phone stays 12 px clear of the text', () {
      final layout = PhoneLayout(share.phone, const Size(1080, 1920));
      final top = layout.corners
          .map((c) => c.dy)
          .reduce((a, b) => a < b ? a : b);
      final row = brandRowRect(share, 400);
      final headline = Rect.fromLTRB(80, row.bottom + 24, 400, top - 14);
      final touching = Rect.fromLTRB(80, row.bottom + 24, 400, top + 5);
      expect(
        geometry(
          share,
          headlineBoxes: [headline],
        ).where((p) => p.contains('the phone comes within')),
        isEmpty,
      );
      expect(
        geometry(share, headlineBoxes: [touching]).join('\n'),
        contains('the phone comes within'),
      );
    });

    test('an example that comes within 24 px of the text, or of the edge, '
        'is caught', () {
      final spec = share.callouts.single;
      final target = calloutRect(
        crop,
        PhoneLayout(share.phone, const Size(1080, 1920)),
        scale: spec.scale,
        shift: Offset(spec.shiftX, spec.shiftY),
      );
      final inTheWay = Rect.fromLTRB(
        target.left,
        target.top - 20,
        target.left + 200,
        target.top - 5,
      );
      expect(
        geometry(share, headlineBoxes: [inTheWay]).join('\n'),
        contains('the example 1'),
      );
      // Moved down it leaves the picture.
      final low = image(
        callouts: [exampleFor(scale: 0.69, shiftY: 60, keepClearBy: 25)],
      );
      expect(geometry(low).join('\n'), contains('edge of the picture'));
    });

    test('an example that hides or crowds SYNTHESIS or Skip is caught', () {
      final tooBig = image(
        callouts: [exampleFor(scale: 0.8, shiftY: 0, keepClearBy: 25)],
      );
      final message = geometry(tooBig).join('\n');
      expect(message, contains('comes within'));
      expect(
        message,
        anyOf(
          contains('"SYNTHESIS"'),
          contains('Skip'),
          contains('measured rect'),
        ),
      );
    });
  });
}
