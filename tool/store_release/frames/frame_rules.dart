/// The rules a set of store pictures must keep, and the geometry they are
/// checked with. Pure: no drawing, no files. Every message says what is wrong
/// and in which frame, because a failed run stops on it.
library;

import 'dart:math' as math;
import 'dart:ui';

import 'store_frames.dart';

/// A run of the tool that stops on a rule or on a missing piece.
class StoreFrameError implements Exception {
  StoreFrameError(this.message);

  final String message;

  @override
  String toString() => message;
}

final RegExp _wordPattern = RegExp(r"[A-Za-z0-9#']+");

/// The words of the headline, in order.
List<String> headlineWords(StoreFrame frame) => [
  for (final line in frame.headlineLines)
    ..._wordPattern.allMatches(line).map((m) => m[0]!),
];

/// How often the key word is in the headline (a whole word, in any case).
int keyWordCount(StoreFrame frame) {
  final key = frame.keyWord.toLowerCase();
  return headlineWords(frame).where((w) => w.toLowerCase() == key).length;
}

/// The words of [bannedHeadlineWords] that the headline contains, each once.
List<String> bannedWordsIn(StoreFrame frame) {
  final text = frame.headlineLines.join(' ');
  return [
    for (final word in bannedHeadlineWords)
      if (RegExp(
        '(?<![A-Za-z0-9#])${RegExp.escape(word)}(?![A-Za-z0-9])',
        caseSensitive: false,
      ).hasMatch(text))
        word,
  ];
}

/// Everything wrong with the headline of one frame (empty when it is right).
List<String> checkHeadline(StoreFrame frame) {
  final problems = <String>[];
  if (frame.headlineLines.length != 2) {
    problems.add('${frame.file}: headline needs two lines');
  }
  final words = headlineWords(frame).length;
  if (words < 2 || words > 4) {
    problems.add(
      '${frame.file}: headline has $words word${words == 1 ? '' : 's'}, '
      'needs 2 to 4',
    );
  }
  final key = keyWordCount(frame);
  if (key != 1) {
    problems.add(
      '${frame.file}: key word "${frame.keyWord}" occurs $key times in the '
      'headline, needs exactly once',
    );
  }
  for (final word in bannedWordsIn(frame)) {
    problems.add('${frame.file}: the headline has the forbidden word "$word"');
  }
  return problems;
}

/// Everything wrong with the callouts of one frame: each is found by labels or
/// by a rectangle, exactly one of the two, and a rectangle is
/// `[x1, y1, x2, y2]` inside the 1080 x 1920 capture.
List<String> checkCallouts(StoreFrame frame) {
  final problems = <String>[];
  for (final callout in frame.callouts) {
    final rect = callout.rect;
    if (callout.labels.isNotEmpty == (rect != null)) {
      problems.add(
        '${frame.file}: a callout needs exactly one of labels and rect '
        '(labels: ${callout.labels.length}, rect: '
        '${rect == null ? 'none' : 'given'})',
      );
    }
    if (rect != null &&
        (rect.length != 4 ||
            rect[0] < 0 ||
            rect[1] < 0 ||
            rect[2] > FrameDesign.pictureWidth ||
            rect[3] > FrameDesign.pictureHeight ||
            rect[0] >= rect[2] ||
            rect[1] >= rect[3])) {
      problems.add(
        '${frame.file}: the callout rect $rect must be [x1, y1, x2, y2] '
        'with x1 < x2 and y1 < y2, inside the '
        '${FrameDesign.pictureWidth} x ${FrameDesign.pictureHeight} capture',
      );
    }
  }
  return problems;
}

/// Everything wrong with the set and its spare (empty when all is right): the
/// number of frames, file names, scenes, headlines and the phones' places.
List<String> checkFrameSet(List<StoreFrame> frames, StoreFrame spare) {
  final problems = <String>[];
  if (frames.length != FrameDesign.setSize) {
    problems.add(
      'the set needs ${FrameDesign.setSize} frames, it has ${frames.length}',
    );
  }
  final seen = <String>{};
  for (final frame in [...frames, spare]) {
    if (!seen.add(frame.file)) {
      problems.add('${frame.file}: file name used twice');
    }
    if (!knownScenes.contains(frame.scene)) {
      problems.add(
        '${frame.file}: unknown scene "${frame.scene}" '
        '(known: ${knownScenes.join(', ')})',
      );
    }
    problems.addAll(checkHeadline(frame));
    problems.addAll(checkCallouts(frame));
    final outside = checkPhoneInside(frame, const Size(1080, 1920));
    if (outside != null) problems.add('${frame.file}: $outside');
  }
  return problems;
}

/// Where a phone stands in its picture, with its tilt: maps a point of the
/// capture to a point of the picture. The capture is drawn inside the plain
/// outline (bezel round it), the whole turned about the outline's centre.
class PhoneLayout {
  PhoneLayout(this.placement, this.capture)
    : screen = Size(
        capture.width * placement.scale,
        capture.height * placement.scale,
      ) {
    const bezel = FrameDesign.bezel;
    outerRect = Rect.fromLTWH(
      placement.centerX - (screen.width + 2 * bezel) / 2,
      placement.top,
      screen.width + 2 * bezel,
      screen.height + 2 * bezel,
    );
  }

  final PhonePlacement placement;

  /// The capture's size in pixels.
  final Size capture;

  /// The capture's size as the phone shows it.
  final Size screen;

  /// The phone's outline before the tilt.
  late final Rect outerRect;

  double get tiltRadians => placement.tiltDegrees * math.pi / 180;

  /// The centre the phone is turned about.
  Offset get pivot => outerRect.center;

  Offset _turn(Offset point) {
    final d = point - pivot;
    final c = math.cos(tiltRadians);
    final s = math.sin(tiltRadians);
    return pivot + Offset(d.dx * c - d.dy * s, d.dx * s + d.dy * c);
  }

  /// The four corners of the outline after the tilt (rounding is inside them).
  List<Offset> get corners => [
    _turn(outerRect.topLeft),
    _turn(outerRect.topRight),
    _turn(outerRect.bottomRight),
    _turn(outerRect.bottomLeft),
  ];

  /// Where a point of the capture is in the picture.
  Offset capturePointToPicture(Offset point) {
    final origin =
        outerRect.topLeft + const Offset(FrameDesign.bezel, FrameDesign.bezel);
    return _turn(origin + point * placement.scale);
  }
}

/// A message when the phone, tilt included, is not inside the left and right
/// edges of its picture (it may run off the bottom); otherwise null.
String? checkPhoneInside(StoreFrame frame, Size capture) {
  final layout = PhoneLayout(frame.phone, capture);
  for (final corner in layout.corners) {
    if (corner.dx < 0 || corner.dx > FrameDesign.pictureWidth) {
      return 'the phone is outside the picture on the '
          '${corner.dx < 0 ? 'left' : 'right'} '
          '(corner at x = ${corner.dx.toStringAsFixed(1)}, the picture is '
          '${FrameDesign.pictureWidth} wide)';
    }
  }
  return null;
}

/// The enlarged element in the picture: its crop of the capture, at [scale],
/// over the place the crop has on the phone, moved by [shift].
Rect calloutRect(
  Rect crop,
  PhoneLayout layout, {
  double scale = 1,
  Offset shift = Offset.zero,
}) {
  final centre = layout.capturePointToPicture(crop.center) + shift;
  return Rect.fromCenter(
    center: centre,
    width: crop.width * scale,
    height: crop.height * scale,
  );
}

/// A message when the enlarged element is less than 24 px inside its picture
/// on any side; otherwise null.
String? checkCalloutInside(Rect rect, String name) {
  const inset = FrameDesign.calloutMinInset;
  final bounds = const Rect.fromLTWH(0, 0, 1080, 1920).deflate(inset);
  if (rect.left >= bounds.left &&
      rect.top >= bounds.top &&
      rect.right <= bounds.right &&
      rect.bottom <= bounds.bottom) {
    return null;
  }
  return '$name: the enlarged element (${_rectText(rect)}) is nearer than '
      '${inset.round()} px to the edge of the picture '
      '(it must lie inside ${_rectText(bounds)}); change its scale or shift';
}

String _rectText(Rect r) =>
    '${r.left.round()},${r.top.round()} to ${r.right.round()},${r.bottom.round()}';

/// Whether boxes of the given sizes together cover at most the share of the
/// picture that Google recommends for a tagline.
bool headlineAreaFits(List<Size> boxes) {
  var area = 0.0;
  for (final box in boxes) {
    area += box.width * box.height;
  }
  return area <=
      FrameDesign.headlineMaxShare *
          FrameDesign.pictureWidth *
          FrameDesign.pictureHeight;
}
