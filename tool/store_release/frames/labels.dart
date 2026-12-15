/// The screen-reader labels recorded with a capture, and the rectangle of an
/// enlarged element found by them.
///
/// The capture tool writes `<scene>.labels.json` next to `<scene>.png`: a JSON
/// list of `{"label": String, "bounds": [x1, y1, x2, y2]}` in the capture's
/// pixels.
library;

import 'dart:convert';
import 'dart:ui';

import 'frame_rules.dart';
import 'store_frames.dart';

/// One label with its place on the capture.
class SceneLabel {
  const SceneLabel(this.label, this.bounds);

  final String label;
  final Rect bounds;
}

/// Reads the text of a `<scene>.labels.json`.
List<SceneLabel> parseLabels(String json) {
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException catch (e) {
    throw StoreFrameError('the labels are not JSON: ${e.message}');
  }
  if (decoded is! List) {
    throw StoreFrameError('the labels must be a JSON list of labels');
  }
  return [for (final item in decoded) _parseLabel(item)];
}

SceneLabel _parseLabel(Object? item) {
  if (item is Map && item['label'] is String && item['bounds'] is List) {
    final b = (item['bounds'] as List).whereType<num>().toList();
    if (b.length == 4 && (item['bounds'] as List).length == 4) {
      return SceneLabel(
        item['label'] as String,
        Rect.fromLTRB(
          b[0].toDouble(),
          b[1].toDouble(),
          b[2].toDouble(),
          b[3].toDouble(),
        ),
      );
    }
  }
  throw StoreFrameError(
    'a label needs "label" (text) and "bounds" (four numbers), '
    'got: ${jsonEncode(item)}',
  );
}

/// The same as `matches()` in `capture_store_screenshots.py`: [want] is the
/// whole label or its first line; with a trailing `*` the beginning of it; with
/// a leading `~` a part of it.
bool labelMatches(String label, String want) {
  if (want.startsWith('~')) return label.contains(want.substring(1));
  if (want.endsWith('*')) {
    return label.startsWith(want.substring(0, want.length - 1));
  }
  return label == want || label.split('\n').first == want;
}

/// The bounds of the first label that [pattern] matches. A pattern that
/// matches no label is an error.
Rect labelBounds(List<SceneLabel> labels, String pattern) {
  for (final label in labels) {
    if (labelMatches(label.label, pattern)) return label.bounds;
  }
  throw StoreFrameError(
    'no label matches "$pattern" (the capture has: '
    '${labels.map((l) => '"${l.label.split('\n').first}"').join(', ')})',
  );
}

/// The part of the capture an enlarged element shows: the union of the first
/// label each pattern matches, plus [margin] on every side, cut to the
/// capture. A pattern that matches no label is an error.
Rect calloutCrop(
  List<SceneLabel> labels,
  List<String> patterns, {
  required int margin,
  required Size capture,
}) {
  Rect? union;
  for (final pattern in patterns) {
    SceneLabel? hit;
    for (final label in labels) {
      if (labelMatches(label.label, pattern)) {
        hit = label;
        break;
      }
    }
    if (hit == null) {
      throw StoreFrameError(
        'no label matches "$pattern" (the capture has: '
        '${labels.map((l) => '"${l.label.split('\n').first}"').join(', ')})',
      );
    }
    union = union == null ? hit.bounds : union.expandToInclude(hit.bounds);
  }
  if (union == null) {
    throw StoreFrameError('a callout needs at least one label pattern');
  }
  final grown = union.inflate(margin.toDouble());
  final crop = grown.intersect(Offset.zero & capture);
  if (crop.width <= 0 || crop.height <= 0) {
    throw StoreFrameError(
      'the callout lies outside the capture (${union.left.round()},'
      '${union.top.round()} to ${union.right.round()},${union.bottom.round()})',
    );
  }
  return crop;
}

/// The part of the capture a callout shows: by its labels, or, for an element
/// that has none on the screen, its measured rectangle plus the margin cut to
/// the capture. [labels] may be null only for a callout with a rectangle.
Rect calloutCropOf(
  CalloutSpec spec, {
  required Size capture,
  List<SceneLabel>? labels,
}) {
  final rect = spec.rect;
  if (rect == null) {
    if (labels == null) {
      throw StoreFrameError(
        'the callout ${spec.labels} needs the labels of the capture',
      );
    }
    return calloutCrop(
      labels,
      spec.labels,
      margin: spec.margin,
      capture: capture,
    );
  }
  final crop = Rect.fromLTRB(
    rect[0].toDouble(),
    rect[1].toDouble(),
    rect[2].toDouble(),
    rect[3].toDouble(),
  ).inflate(spec.margin.toDouble()).intersect(Offset.zero & capture);
  if (crop.width <= 0 || crop.height <= 0) {
    throw StoreFrameError('the callout rect $rect lies outside the capture');
  }
  return crop;
}
