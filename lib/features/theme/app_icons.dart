import 'package:flutter/material.dart';

/// Icons whose meaning is shared by several screens.
abstract final class AppIcons {
  /// A written (typed) thought: the bubble that starts one and the marker on its card. A plain pen
  /// (Round 6, decision 8).
  static const IconData writtenNote = Icons.edit_outlined;

  /// The app's own mark (logo "G6": a hub, an open ring and six linked dots), the one glyph of the
  /// icon font `assets/fonts/AppLogoIcon.ttf`. It is the symbol of the pipeline: the indicator that
  /// turns while the model works, the pipeline chip and its sheet, and everything synthesized. The
  /// glyph is centred in its box, so it turns about its own centre (user decision 2026-11-30;
  /// replaces the stock Material hub icon).
  static const IconData mark = IconData(0xe900, fontFamily: 'AppLogoIcon');
}
