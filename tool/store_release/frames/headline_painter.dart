/// The headline of a frame: fonts, layout of the two lines and drawing.
///
/// Plain words in Inter (semibold), the key word in Instrument Serif Italic,
/// both under the SIL Open Font License (`fonts/*/OFL.txt`).
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show FontLoader;

import 'frame_rules.dart';
import 'store_frames.dart';

/// Family names the fonts are registered under (not the app's own fonts).
const String interFamily = 'StoreInter';
const String serifFamily = 'StoreInstrumentSerif';

/// Registers both fonts from [fontsDir] (the `fonts` folder next to this
/// file). A file that is missing is an error: a headline in a fallback font
/// would be wrong without looking wrong.
Future<void> loadHeadlineFonts(String fontsDir) async {
  Future<void> load(String family, String path) async {
    final file = File(path);
    if (!file.existsSync()) {
      throw StoreFrameError('the font file $path is missing');
    }
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    await loader.load();
  }

  await load(interFamily, '$fontsDir/inter/Inter-Variable.ttf');
  await load(
    serifFamily,
    '$fontsDir/instrumentserif/InstrumentSerif-Italic.ttf',
  );
}

/// The two lines of a headline, laid out and ready to draw.
class HeadlineLayout {
  HeadlineLayout._(this._painters, this.offsets);

  /// Lays out the headline of [frame] at [metrics]: from the store pictures'
  /// left edge, on their baselines and at their sizes unless told otherwise.
  factory HeadlineLayout.of(
    StoreFrame frame, {
    HeadlineMetrics metrics = HeadlineMetrics.store,
  }) {
    final background = frame.background;
    final plain = TextStyle(
      fontFamily: interFamily,
      fontSize: metrics.fontSize,
      fontWeight: FontWeight.w600,
      fontVariations: const [
        FontVariation('wght', FrameDesign.headlineWeight),
        FontVariation('opsz', 32),
      ],
      letterSpacing: -0.6,
      height: 1.0,
      color: Color(background.headline),
    );
    final key = TextStyle(
      fontFamily: serifFamily,
      fontStyle: FontStyle.italic,
      fontSize: metrics.keyWordFontSize,
      height: 1.0,
      letterSpacing: -1.0,
      color: Color(background.keyWord),
    );
    final painters = <TextPainter>[];
    for (final line in frame.headlineLines) {
      final at = RegExp(
        '(?<![A-Za-z0-9#\'])${RegExp.escape(frame.keyWord)}(?![A-Za-z0-9\'])',
        caseSensitive: false,
      ).firstMatch(line);
      final spans = at == null
          ? [TextSpan(text: line, style: plain)]
          : [
              if (at.start > 0)
                TextSpan(text: line.substring(0, at.start), style: plain),
              TextSpan(text: line.substring(at.start, at.end), style: key),
              if (at.end < line.length)
                TextSpan(text: line.substring(at.end), style: plain),
            ];
      painters.add(
        TextPainter(
          text: TextSpan(children: spans),
          textDirection: TextDirection.ltr,
        )..layout(),
      );
    }
    // The baselines are the same in every picture, so that a line with the
    // larger key word moves neither itself nor the other line.
    final offsets = <Offset>[];
    var baseline = metrics.firstBaseline;
    for (final p in painters) {
      final own = p.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      offsets.add(Offset(metrics.left, baseline - own));
      baseline += metrics.lineGap;
    }
    return HeadlineLayout._(painters, offsets);
  }

  final List<TextPainter> _painters;

  /// Top left of each line.
  final List<Offset> offsets;

  /// The text box of each line.
  List<Size> get boxes => [for (final p in _painters) p.size];

  /// The lowest edge of any text box.
  double get bottom {
    var lowest = 0.0;
    for (var i = 0; i < _painters.length; i++) {
      lowest = lowest < offsets[i].dy + _painters[i].height
          ? offsets[i].dy + _painters[i].height
          : lowest;
    }
    return lowest;
  }

  /// Draws the lines, the picture's top left being at the canvas' origin.
  void paint(Canvas canvas) {
    for (var i = 0; i < _painters.length; i++) {
      _painters[i].paint(canvas, offsets[i]);
    }
  }
}
