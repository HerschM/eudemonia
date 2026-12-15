/// The rules the share images keep, and the geometry they are checked with.
/// Pure: no drawing, no files. Every message says what is wrong and in which
/// image, because a failed run stops on it. The rules of the headline, the
/// phone and the enlarged element are those of the store frames
/// (`frame_rules.dart`); the share images add the brand row and their shapes.
library;

import 'dart:ui';

import 'frame_rules.dart';
import 'share_images.dart';
import 'store_frames.dart';

/// The ratio a share image's file name carries: `share_4x3` and
/// `share_4x3_final` are `4x3`. Null when the name is not
/// `share_` and something.
String? shareRatioOf(String file) =>
    file.startsWith('share_') ? file.substring(6).split('_').first : null;

/// The width of the logo in the picture: the store icon is square, the mark's
/// ink is a little narrower than high.
double brandLogoWidth(ShareImage image) => image.logo == ShareLogo.appMark
    ? image.iconSize * ShareBrand.markInkWidthShare
    : image.iconSize;

/// The baseline of the brand word and its left edge. With the store icon the
/// word's text box follows the icon with [ShareImage.brandGap] between them;
/// with the mark it is the ink of the word's first letter that follows the
/// mark's ink with that gap. Either way the capitals of the word are centred
/// on the logo's height.
({double left, double baseline}) brandWordPlace(ShareImage image) {
  final cap = image.wordFontSize * image.wordmark.capHeightShare;
  final after = ShareBrand.left + brandLogoWidth(image) + image.brandGap;
  // The ink of a thickened letter reaches half the stroke beyond its outline.
  final inkLeft = image.wordmark.inkLeftShare - image.wordmark.strokeShare / 2;
  return (
    left: image.logo == ShareLogo.appMark
        ? after - image.wordFontSize * inkLeft
        : after,
    baseline: image.brandTop + image.iconSize / 2 + cap / 2,
  );
}

/// The logo in the picture: the icon's square, or the mark's ink.
Rect brandIconRect(ShareImage image) => Rect.fromLTWH(
  ShareBrand.left,
  image.brandTop,
  brandLogoWidth(image),
  image.iconSize,
);

/// The brand row as the eye sees it: the logo and the word. With the store icon
/// the word is its capital letters, [wordWidth] px wide from its text box; with
/// the mark it is the ink of `Eudae`, from the top of its tallest letter to the
/// baseline ([wordWidth] is not used).
Rect brandRowRect(ShareImage image, double wordWidth) {
  final word = brandWordPlace(image);
  if (image.logo == ShareLogo.appMark) {
    final mark = image.wordmark;
    final size = image.wordFontSize;
    final half = mark.strokeShare / 2;
    return brandIconRect(image).expandToInclude(
      Rect.fromLTRB(
        word.left + (mark.inkLeftShare - half) * size,
        word.baseline - (mark.ascenderShare + half) * size,
        word.left + (mark.inkRightShare + half) * size,
        word.baseline + half * size,
      ),
    );
  }
  final cap = image.wordFontSize * image.wordmark.capHeightShare;
  return brandIconRect(image).expandToInclude(
    Rect.fromLTWH(word.left, word.baseline - cap, wordWidth, cap),
  );
}

/// Everything wrong with the share images themselves (empty when all is
/// right): shapes, file names, the picture they are made from, the brand row,
/// the headline's size, the phone and the enlarged example.
List<String> checkShareImages(
  List<ShareImage> images,
  List<StoreFrame> frames,
) {
  final problems = <String>[];
  final seen = <String>{};
  for (final image in images) {
    final name = image.file;
    if (!seen.add(name)) problems.add('$name: file name used twice');
    final ratio = shareRatioOf(name);
    final size = ratio == null ? null : shareSizes[ratio];
    if (size == null) {
      problems.add(
        '$name: a share image is called share_ and one of '
        '${shareSizes.keys.join(', ')}',
      );
    } else if (image.width != size.width || image.height != size.height) {
      problems.add(
        '$name: it is ${image.width} x ${image.height}, the ratio $ratio '
        'is ${size.width} x ${size.height}',
      );
    }
    if (!frames.any((f) => f.file == image.base.file)) {
      problems.add(
        '$name: it is made from "${image.base.file}", which is not one of '
        'the store pictures',
      );
    }
    problems.addAll(checkHeadline(image.base));
    if (image.logo == ShareLogo.appMark) {
      if (image.iconSize < ShareBrand.minMarkHeight ||
          image.iconSize > ShareBrand.maxMarkHeight) {
        problems.add(
          '$name: the mark is ${image.iconSize.round()} px high, it must be '
          '${ShareBrand.minMarkHeight.round()} to '
          '${ShareBrand.maxMarkHeight.round()}',
        );
      }
    } else if (image.iconSize < ShareBrand.minIconSize ||
        image.iconSize > ShareBrand.maxIconSize) {
      problems.add(
        '$name: the icon is ${image.iconSize.round()} px, it must be '
        '${ShareBrand.minIconSize.round()} to '
        '${ShareBrand.maxIconSize.round()}',
      );
    }
    if (image.wordmark.strokeShare < 0 || image.wordmark.strokeShare > 0.06) {
      problems.add(
        '$name: the wordmark stroke ${image.wordmark.strokeShare} of the font '
        'size must be 0 to 0.06, or the letters fill in',
      );
    }
    if (image.wordmark.weight < 100 || image.wordmark.weight > 900) {
      problems.add(
        '$name: the wordmark weight ${image.wordmark.weight} is not '
        '100 to 900',
      );
    }
    if (image.brandGap <= 0) {
      problems.add('$name: the icon needs a space before the word');
    }
    final metrics = image.headline;
    if (image.wordFontSize <= metrics.keyWordFontSize ||
        image.wordFontSize <= metrics.fontSize) {
      problems.add(
        '$name: the brand word (${image.wordFontSize.round()} px) must be '
        'larger than the headline (${metrics.fontSize.round()} and '
        '${metrics.keyWordFontSize.round()} px): the brand row is the largest '
        'line',
      );
    }
    if (image.iconSize <= metrics.fontSize) {
      problems.add('$name: the icon must be larger than the headline');
    }
    final minHeadline = image.logo == ShareLogo.appMark
        ? ShareBrand.minHeadlineFontSizeWithMark
        : ShareBrand.minHeadlineFontSize;
    if (metrics.fontSize < minHeadline) {
      problems.add(
        '$name: the headline is ${metrics.fontSize.round()} px, not below '
        '${minHeadline.round()}',
      );
    }
    if (metrics.keyWordFontSize < metrics.fontSize) {
      problems.add('$name: the key word must not be smaller than the rest');
    }
    if (metrics.left != ShareBrand.left) {
      problems.add(
        '$name: the headline starts at x = ${metrics.left.round()}, with the '
        'brand row at x = ${ShareBrand.left.round()}',
      );
    }
    final outside = checkPhonePlacementInside(
      image.phone,
      Size(image.width.toDouble(), image.height.toDouble()),
    );
    if (outside != null) problems.add('$name: $outside');
    if (image.callouts.isEmpty) {
      problems.add('$name: it needs the enlarged example');
    }
    problems.addAll(
      checkCallouts(
        StoreFrame(
          file: name,
          scene: image.base.scene,
          background: image.base.background,
          headlineLines: image.base.headlineLines,
          keyWord: image.base.keyWord,
          phone: image.phone,
          callouts: image.callouts,
        ),
      ),
    );
    // The example keeps clear of the words of the screen next to it, as in the
    // store picture.
    final wanted = image.base.callouts;
    for (final callout in image.callouts) {
      if (callout.keepClearBy < FrameDesign.calloutKeepClearBy) {
        problems.add(
          '$name: the example keeps ${callout.keepClearBy.round()} px clear '
          'of the words of the screen, not less than '
          '${FrameDesign.calloutKeepClearBy.round()}',
        );
      }
      for (final pattern in wanted.expand((c) => c.keepClearOf)) {
        if (!callout.keepClearOf.contains(pattern)) {
          problems.add('$name: the example must keep clear of "$pattern"');
        }
      }
      if (callout.keepClearOfRects.length <
          wanted.expand((c) => c.keepClearOfRects).length) {
        problems.add('$name: the example must keep clear of the word Skip');
      }
    }
  }
  return problems;
}

/// A message when the phone, tilt included, is not inside the left and right
/// edges of a picture [picture] wide (it may run off the bottom); otherwise
/// null.
String? checkPhonePlacementInside(PhonePlacement placement, Size picture) {
  final layout = PhoneLayout(placement, const Size(1080, 1920));
  for (final corner in layout.corners) {
    if (corner.dx < 0 || corner.dx > picture.width) {
      return 'the phone is outside the picture on the '
          '${corner.dx < 0 ? 'left' : 'right'} '
          '(corner at x = ${corner.dx.toStringAsFixed(1)}, the picture is '
          '${picture.width.round()} wide)';
    }
  }
  return null;
}

/// Pixels between the text (brand row and headline) and the phone.
const double shareTextPhoneClearance = 12;

/// Pixels between the pieces of text, and between the text and the enlarged
/// example or the picture's edge.
const double shareClearance = 24;

/// Everything wrong with where the pieces of a share image stand (empty when
/// all is right), given the real boxes of the text and the crop of each
/// callout in capture pixels:
/// - the brand row and the headline are 24 px inside the picture, and the
///   headline is 24 px below the brand row;
/// - the phone does not come within 12 px of the text;
/// - each enlarged example is 24 px inside the picture, 24 px clear of the
///   text, and as far clear of the words of the screen it names as it says
///   ([places]: the bounds of each label pattern in capture pixels).
List<String> checkShareGeometry(
  ShareImage image, {
  required Rect brandRow,
  required List<Rect> headlineBoxes,
  required List<Rect> calloutCrops,
  required Map<String, Rect> places,
}) {
  final problems = <String>[];
  final name = image.file;
  final picture = Size(image.width.toDouble(), image.height.toDouble());
  final inside = (Offset.zero & picture).deflate(shareClearance);
  final text = [brandRow, ...headlineBoxes];
  for (final box in text) {
    if (box.left < inside.left ||
        box.top < inside.top ||
        box.right > inside.right ||
        box.bottom > inside.bottom) {
      problems.add(
        '$name: text (${_rectText(box)}) is nearer than '
        '${shareClearance.round()} px to the edge of the picture',
      );
    }
  }
  for (final box in headlineBoxes) {
    if (box.top < brandRow.bottom + shareClearance) {
      problems.add(
        '$name: the headline (from y = ${box.top.round()}) is nearer than '
        '${shareClearance.round()} px to the brand row (down to y = '
        '${brandRow.bottom.round()})',
      );
    }
  }
  final layout = PhoneLayout(image.phone, const Size(1080, 1920));
  for (final box in text) {
    final distance = convexDistance(layout.corners, [
      box.topLeft,
      box.topRight,
      box.bottomRight,
      box.bottomLeft,
    ]);
    if (distance < shareTextPhoneClearance) {
      problems.add(
        '$name: the phone comes within ${distance.toStringAsFixed(1)} px of '
        'text (${_rectText(box)}); it must stay '
        '${shareTextPhoneClearance.round()} px clear',
      );
    }
  }
  for (var c = 0; c < image.callouts.length; c++) {
    final spec = image.callouts[c];
    final callout = 'the example ${c + 1}';
    final target = calloutRect(
      calloutCrops[c],
      layout,
      scale: spec.scale,
      shift: Offset(spec.shiftX, spec.shiftY),
    );
    final outside = checkCalloutInside(
      target,
      '$name $callout',
      picture: picture,
    );
    if (outside != null) problems.add(outside);
    for (final box in text) {
      final distance = convexDistance(
        [
          target.topLeft,
          target.topRight,
          target.bottomRight,
          target.bottomLeft,
        ],
        [box.topLeft, box.topRight, box.bottomRight, box.bottomLeft],
      );
      if (distance < shareClearance) {
        problems.add(
          '$name: $callout (${_rectText(target)}) comes within '
          '${distance.toStringAsFixed(1)} px of text (${_rectText(box)}); '
          'it must stay ${shareClearance.round()} px clear',
        );
      }
    }
    final words = <String, Rect>{
      for (final rect in spec.keepClearOfRects)
        'the measured rect $rect': Rect.fromLTRB(
          rect[0].toDouble(),
          rect[1].toDouble(),
          rect[2].toDouble(),
          rect[3].toDouble(),
        ),
      for (final pattern in spec.keepClearOf)
        if (places[pattern] != null) pattern: places[pattern]!,
    };
    final clear = checkCalloutKeepsClear(
      target,
      layout,
      words,
      spec.keepClearBy,
      '$name $callout',
    );
    if (clear != null) problems.add(clear);
  }
  return problems;
}

String _rectText(Rect r) =>
    '${r.left.round()},${r.top.round()} to ${r.right.round()},${r.bottom.round()}';
