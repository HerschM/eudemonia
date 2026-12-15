/// The share images as data: one picture of the app to send in a message so
/// that people can get the feel of it (user request 2026-12-15, for a
/// WhatsApp message asking people to try the app). They are not part of the
/// store set and are never uploaded to Google Play: `storeFrames` does not
/// know them, and the output goes to its own folder.
///
/// Each is picture 1 of the store set (`01_thoughts_to_notes`: the
/// introduction's synthesis step, its words and its background) with a brand
/// row on top, the store icon and the word `Eudae`, as the first and largest
/// line. The measures of the headline, the phone and the enlarged example
/// differ from the store frames because the pictures have other shapes. There
/// is no thread: each is one picture on its own. Nothing here draws or reads a
/// file.
library;

import 'store_frames.dart';

/// The brand row: the store icon and the app's name.
class ShareBrand {
  const ShareBrand._();

  /// The icon of the store listing, drawn scaled with rounded corners.
  static const String iconAsset =
      'business/launch/logo_final/google_play/play_store_icon_512.png';

  /// The app's name, in the plain font of the headlines (Inter, semibold), in
  /// the headline's colour.
  static const String word = 'Eudae';

  /// The icon's corners: this share of its size.
  static const double iconCornerShare = 0.22;

  /// The icon is 130 to 150 px high, in every share image.
  static const double minIconSize = 130;
  static const double maxIconSize = 150;

  /// Where the row and the headline start, from the left edge (the store
  /// pictures' headline).
  static const double left = FrameDesign.headlineLeft;

  /// A headline is never set smaller than this in a share image.
  static const double minHeadlineFontSize = 76;

  /// The height of a capital letter of Inter against its font size (1490 of
  /// 2048 units), for centring the word on the icon.
  static const double capHeightShare = 0.727;
}

/// The three shapes: the file's ratio name and the picture's size in pixels.
/// A share image is called `share_<ratio>`.
const Map<String, ({int width, int height})> shareSizes = {
  '9x16': (width: 1080, height: 1920),
  '1x1': (width: 1080, height: 1080),
  '4x3': (width: 1440, height: 1080),
};

/// One share image.
class ShareImage {
  const ShareImage({
    required this.file,
    required this.width,
    required this.height,
    required this.base,
    required this.brandTop,
    required this.iconSize,
    required this.brandGap,
    required this.wordFontSize,
    required this.headline,
    required this.phone,
    required this.callouts,
  });

  /// Name of the output, without `.png`: `share_` and one of [shareSizes].
  final String file;

  final int width;
  final int height;

  /// The store picture this is made from: its scene, background and headline.
  final StoreFrame base;

  /// The top of the brand row, the icon's size, the space between the icon and
  /// the word, and the word's font size. The row begins at [ShareBrand.left].
  final double brandTop;
  final double iconSize;
  final double brandGap;
  final double wordFontSize;

  /// Where the headline stands and how large it is here.
  final HeadlineMetrics headline;

  /// The phone, in this picture's pixels.
  final PhonePlacement phone;

  /// The enlarged example over its place on the phone, at this phone's size.
  final List<CalloutSpec> callouts;
}

/// The enlarged example of picture 1 for a phone of another size: the same
/// element, found the same way, keeping clear of the same words of the screen,
/// at [scale] of the capture's pixels and moved by [shiftY]. The numbers come
/// from the geometry of that phone (the room between `Skip` and `SYNTHESIS`
/// shrinks with it), each image says how.
CalloutSpec exampleFor({
  required double scale,
  double shiftX = 0,
  required double shiftY,
  double keepClearBy = 30,
}) {
  final example = storeFrames.first.callouts.single;
  return CalloutSpec(
    labels: example.labels,
    margin: example.margin,
    scale: scale,
    shiftX: shiftX,
    shiftY: shiftY,
    cornerRadius: example.cornerRadius,
    keepClearOf: example.keepClearOf,
    keepClearOfRects: example.keepClearOfRects,
    keepClearBy: keepClearBy,
  );
}

/// The three share images. The first is the store picture's own shape, for
/// comparing with the other two.
final List<ShareImage> shareImages = [
  // 9:16, 1080 x 1920: the store picture moved down by the brand row.
  ShareImage(
    file: 'share_9x16',
    width: 1080,
    height: 1920,
    base: storeFrames.first,
    brandTop: 100,
    iconSize: 140,
    brandGap: 32,
    wordFontSize: 140,
    headline: const HeadlineMetrics(
      left: ShareBrand.left,
      firstBaseline: 392,
      lineGap: FrameDesign.headlineLineGap,
      fontSize: FrameDesign.headlineFontSize,
      keyWordFontSize: FrameDesign.keyWordFontSize,
    ),
    phone: const PhonePlacement(
      scale: 0.78,
      centerX: 540,
      top: 630,
      tiltDegrees: 2.5,
    ),
    callouts: storeFrames.first.callouts,
  ),
  // 1:1, 1080 x 1080.
  ShareImage(
    file: 'share_1x1',
    width: 1080,
    height: 1080,
    base: storeFrames.first,
    brandTop: 40,
    iconSize: 130,
    brandGap: 28,
    wordFontSize: 130,
    headline: const HeadlineMetrics(
      left: ShareBrand.left,
      firstBaseline: 268,
      lineGap: 112,
      fontSize: 76,
      keyWordFontSize: 102,
    ),
    phone: const PhonePlacement(
      scale: 0.66,
      centerX: 540,
      top: 436,
      tiltDegrees: 2.5,
    ),
    callouts: [exampleFor(scale: 0.69, shiftY: -8, keepClearBy: 25)],
  ),
  // 4:3, 1440 x 1080: the brand row and the headline on the left, the phone
  // on the right.
  ShareImage(
    file: 'share_4x3',
    width: 1440,
    height: 1080,
    base: storeFrames.first,
    brandTop: 310,
    iconSize: 140,
    brandGap: 32,
    wordFontSize: 140,
    headline: const HeadlineMetrics(
      left: ShareBrand.left,
      firstBaseline: 600,
      lineGap: FrameDesign.headlineLineGap,
      fontSize: FrameDesign.headlineFontSize,
      keyWordFontSize: FrameDesign.keyWordFontSize,
    ),
    phone: const PhonePlacement(
      scale: 0.62,
      centerX: 1030,
      top: 48,
      tiltDegrees: 2.5,
    ),
    callouts: [exampleFor(scale: 0.65, shiftY: -8, keepClearBy: 24)],
  ),
];
