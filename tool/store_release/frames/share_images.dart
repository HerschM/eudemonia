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
///
/// Besides the three, [shareOptions] are the 4:3 picture three more times with
/// another brand row (user request 2026-12-15: the square box round the logo
/// and the plain name "looking too plain"): the app's own mark alone, in ink,
/// and the name in another typeface, three to choose from; the headline is set
/// smaller so that the brand leads.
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

  /// A headline is never set smaller than this in a share image whose brand
  /// row has the store icon.
  static const double minHeadlineFontSize = 76;

  /// With the app's mark and a wordmark (the options) the headline may be set
  /// smaller, so that the brand clearly leads (user request 2026-12-15:
  /// "reduce the font size of Thoughts in. Notes out since it's matching up to
  /// Eudae"), but not below this.
  static const double minHeadlineFontSizeWithMark = 60;

  /// The height of a capital letter of Inter against its font size (1490 of
  /// 2048 units), for centring the word on the icon.
  static const double capHeightShare = 0.727;

  /// The app's own mark: the one glyph of its icon font, drawn alone in ink
  /// (no square, no disc) when a brand row says so.
  static const String markFontAsset = 'assets/fonts/AppLogoIcon.ttf';
  static const int markCodePoint = 0xE900;

  /// The ink of that glyph as shares of its font size, from the top left of
  /// its text box (height 1.0), measured on 2026-12-15 by drawing it at 600 px
  /// and reading the pixels (a test measures it again): 0.82 wide, 0.92 high.
  static const double markInkLeft = 0.09;
  static const double markInkTop = 0.04;
  static const double markInkRight = 0.91;
  static const double markInkBottom = 0.96;

  /// The mark's ink is this many times higher than wide.
  static const double markInkWidthShare = 0.82 / 0.92;

  /// The mark is 110 to 150 px high (the request: roughly 120 to 140).
  static const double minMarkHeight = 110;
  static const double maxMarkHeight = 150;
}

/// What the brand row's logo is.
enum ShareLogo {
  /// The store icon, scaled, with rounded corners and a shadow, then the word
  /// beside it (the three share images).
  storeIcon,

  /// The app's own mark alone in ink, then the word (the options).
  appMark,
}

/// The typeface of the app's name in the brand row, with the measures needed
/// to place it: all as shares of the font size, measured on 2026-12-15 by
/// drawing `E`, `x`, `d` and `Eudae` at 600 px and reading the pixels, with the
/// letter spacing of the wordmark (a test measures them again).
class ShareWordmark {
  const ShareWordmark({
    required this.family,
    required this.fontAsset,
    required this.weight,
    required this.capHeightShare,
    required this.xHeightShare,
    required this.ascenderShare,
    required this.inkLeftShare,
    required this.inkRightShare,
    this.opticalSize,
    this.letterSpacing = -0.02,
  });

  /// The name the font is registered under (not the app's own fonts).
  final String family;

  /// The font file, from the repository's root; its licence is beside it.
  final String fontAsset;

  /// The weight (the `wght` axis of a variable font).
  final int weight;

  /// The `opsz` axis, where the font has one and the picture wants a value.
  final double? opticalSize;

  /// Letter spacing as a share of the font size.
  final double letterSpacing;

  /// The height of `E`, of `x` and of `d` above the baseline.
  final double capHeightShare;
  final double xHeightShare;
  final double ascenderShare;

  /// Where the ink of `Eudae` begins and ends from the left of its text box.
  final double inkLeftShare;
  final double inkRightShare;

  /// The headlines' own font (Inter, semibold): the wordmark of the three
  /// share images, as they have always been.
  static const ShareWordmark inter = ShareWordmark(
    family: 'StoreInter',
    fontAsset: 'tool/store_release/frames/fonts/inter/Inter-Variable.ttf',
    weight: 600,
    opticalSize: 32,
    capHeightShare: ShareBrand.capHeightShare,
    xHeightShare: 0.516,
    ascenderShare: ShareBrand.capHeightShare,
    inkLeftShare: 0.05,
    inkRightShare: 2.733,
  );

  /// Option a: Instrument Serif Regular, upright.
  static const ShareWordmark instrumentSerif = ShareWordmark(
    family: 'StoreInstrumentSerifRegular',
    fontAsset: 'tool/store_release/frames/fonts/instrumentserif/InstrumentSerif-Regular.ttf',
    weight: 400,
    letterSpacing: -0.01,
    capHeightShare: 0.720,
    xHeightShare: 0.510,
    ascenderShare: 0.740,
    inkLeftShare: 0.013,
    inkRightShare: 2.048,
  );

  /// Option b: Fraunces SemiBold at its largest optical size (SOFT and WONK
  /// at their defaults).
  static const ShareWordmark fraunces = ShareWordmark(
    family: 'StoreFraunces',
    fontAsset: 'tool/store_release/frames/fonts/fraunces/Fraunces-Variable.ttf',
    weight: 600,
    opticalSize: 144,
    letterSpacing: -0.01,
    capHeightShare: 0.713,
    xHeightShare: 0.438,
    ascenderShare: 0.742,
    inkLeftShare: 0.03,
    inkRightShare: 2.45,
  );

  /// Option c: Manrope ExtraBold, a little tight.
  static const ShareWordmark manrope = ShareWordmark(
    family: 'StoreManrope',
    fontAsset: 'tool/store_release/frames/fonts/manrope/Manrope-Variable.ttf',
    weight: 800,
    letterSpacing: -0.02,
    capHeightShare: 0.720,
    xHeightShare: 0.540,
    ascenderShare: 0.720,
    inkLeftShare: 0.06,
    inkRightShare: 2.912,
  );
}

/// The three shapes: the file's ratio name and the picture's size in pixels.
/// A share image is called `share_<ratio>`, and an option `share_<ratio>_` and
/// its own name.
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
    this.logo = ShareLogo.storeIcon,
    this.wordmark = ShareWordmark.inter,
  });

  /// Name of the output, without `.png`: `share_` and one of [shareSizes].
  final String file;

  final int width;
  final int height;

  /// The store picture this is made from: its scene, background and headline.
  final StoreFrame base;

  /// The top of the brand row, the logo's height (the store icon's side, or
  /// the mark's ink), the space between the logo and the word, and the word's
  /// font size. The row begins at [ShareBrand.left].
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

  /// The logo, and the typeface of the word.
  final ShareLogo logo;
  final ShareWordmark wordmark;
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

/// One option: the 4:3 picture with the app's mark alone and the name in
/// [wordmark]. The headline is 64 px with a key word of 86, set under the
/// brand; the phone and the example are those of `share_4x3`. The brand row
/// (the mark 130 px high) and the headline stand as one block, centred
/// vertically in the picture: its top is the mark's, its bottom the baseline of
/// the second line (the capitals are 47 px high, the lines 95 px apart, 56 px
/// between the mark and the capitals of the first).
ShareImage _option(String file, ShareWordmark wordmark, double wordFontSize) =>
    ShareImage(
      file: file,
      width: 1440,
      height: 1080,
      base: storeFrames.first,
      logo: ShareLogo.appMark,
      wordmark: wordmark,
      brandTop: 376,
      iconSize: 130,
      brandGap: 30,
      wordFontSize: wordFontSize,
      headline: const HeadlineMetrics(
        left: ShareBrand.left,
        firstBaseline: 609,
        lineGap: 95,
        fontSize: 64,
        keyWordFontSize: 86,
      ),
      phone: const PhonePlacement(
        scale: 0.62,
        centerX: 1030,
        top: 48,
        tiltDegrees: 2.5,
      ),
      callouts: [exampleFor(scale: 0.65, shiftY: -8, keepClearBy: 24)],
    );

/// The three options for the app's name, to choose from (user request
/// 2026-12-15): Instrument Serif Regular, Fraunces SemiBold, Manrope
/// ExtraBold. Not part of [shareImages]: the three of those stay as they are.
final List<ShareImage> shareOptions = [
  _option(
    'share_4x3_option_a_instrument_serif',
    ShareWordmark.instrumentSerif,
    170,
  ),
  _option('share_4x3_option_b_fraunces', ShareWordmark.fraunces, 160),
  _option('share_4x3_option_c_manrope', ShareWordmark.manrope, 150),
];
