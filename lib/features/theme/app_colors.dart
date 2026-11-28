import 'package:flutter/material.dart';

/// Design tokens. The values are the active palette, 8 · Honey (user decision 5,
/// Round 6): one background, one card colour for every note (no state colours),
/// one accent. State is shown only by small chips and dots. A test keeps these
/// equal to `AppPalettes.active`.
class AppColors {
  // Color Palette Tokens
  static const Color background = Color(0xFF151310);
  static const Color surface = Color(0xFF1F1C17);
  static const Color surfaceElevated = Color(0xFF28241D);
  static const Color borderSubtle = Color(0xFF302B22);
  static const Color borderFocus = Color(0xFF4A4336);

  // One accent for capture, actions and AI.
  static const Color accentCapture = Color(0xFFE5C98A);
  static const Color accentAction = Color(0xFFE5C98A);
  static const Color accentAI = Color(0xFFE5C98A);
  static const Color accentWarning = Color(0xFFE8B98A);
  static const Color accentError = Color(0xFFE39E96);

  /// Text and icons drawn on an accent-coloured background.
  static const Color onAccent = Color(0xFF221906);

  /// Fill of the recording bubble: the error colour at about 14% over the card.
  static const Color recordingBg = Color(0xFF3A2E29);

  /// Dim layer behind a panel.
  static const Color scrim = Color(0x99000000);

  // State is no longer shown by card colour: every state shares the card
  // colour and the line colour.
  static const Color captureCardBg = Color(0xFF1F1C17);
  static const Color stateEnqueuedBg = Color(0xFF1F1C17);
  static const Color stateProcessedBg = Color(0xFF1F1C17);
  static const Color stateSynthesizedBg = Color(0xFF1F1C17);
  static const Color stateFailedBg = Color(0xFF1F1C17);
  static const Color stateSynthesisBg = Color(0xFF1F1C17);

  static const Color stateEnqueuedBorder = Color(0xFF302B22);
  static const Color stateProcessedBorder = Color(0xFF302B22);
  static const Color stateSynthesizedBorder = Color(0xFF302B22);
  static const Color stateFailedBorder = Color(0xFF302B22);

  static const Color numberBadgeBg = Color(0xFF302B22);
  static const Color numberBadgeText = Color(0xFFA8A091);
  static const Color unreadDot = Color(0xFFE5C98A);

  static const Color textPrimary = Color(0xFFF0EBE0);
  static const Color textSecondary = Color(0xFFA8A091);
  static const Color textTertiary = Color(0xFF7D7667);

  // Spacing & Corner Radii
  static const double cardRadius = 18.0;
  static const double buttonRadius = 12.0;
  static const double pillRadius = 20.0;
  static const double badgeRadius = 8.0;
  static const double modalRadius = 28.0;

  static BoxDecoration cardDecoration({Color? bgColor, Color? borderColor}) {
    return BoxDecoration(
      color: bgColor ?? surface,
      borderRadius: BorderRadius.circular(cardRadius),
      border: Border.all(
        color: borderColor ?? borderSubtle,
        width: 1.0,
      ),
    );
  }
}

