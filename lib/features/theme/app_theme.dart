import 'package:flutter/material.dart';

import 'app_palettes.dart';

/// The Material theme, built from the active palette so that system-drawn
/// surfaces (dialogs, sheets, snack bars, text fields) match the app.
class AppTheme {
  static ThemeData _build(AppPalette p) {
    final scheme = ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: p.brightness,
    ).copyWith(
      primary: p.accent,
      onPrimary: p.onAccent,
      secondary: p.accent,
      onSecondary: p.onAccent,
      surface: p.card,
      onSurface: p.text,
      onSurfaceVariant: p.text2,
      error: p.err,
      outline: p.line,
      outlineVariant: p.line,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      colorScheme: scheme,
      fontFamily: 'Inter',
      scaffoldBackgroundColor: p.bg,
      canvasColor: p.bg,
      dividerColor: p.line,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: p.text),
        titleTextStyle: TextStyle(
          color: p.text,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          fontFamily: 'Inter',
        ),
      ),
      cardTheme: CardThemeData(
        color: p.card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: p.line, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: p.text,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          fontFamily: 'Inter',
        ),
        contentTextStyle: TextStyle(
          color: p.text2,
          fontSize: 14,
          fontFamily: 'Inter',
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: p.card,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.card,
        contentTextStyle: TextStyle(color: p.text, fontFamily: 'Inter'),
        actionTextColor: p.accent,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.accent,
        selectionColor: p.accent.withValues(alpha: 0.35),
        selectionHandleColor: p.accent,
      ),
      // A switch that is off must still be easy to see on the dark card (seen on the phone).
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? p.onAccent : p.text2,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? p.accent : p.line,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? Colors.transparent : p.text2.withValues(alpha: 0.6),
        ),
      ),
      // No fill and no borders here: every text field draws its own box, and a themed border
      // would be drawn a second time around fields that already have one (seen on the phone
      // around the in-place editor).
      inputDecorationTheme: InputDecorationTheme(hintStyle: TextStyle(color: p.text2)),
    );
  }

  /// Both getters return the active palette's theme, so the app looks the same
  /// whatever the phone's light/dark setting is.
  static ThemeData get lightTheme => _build(AppPalettes.active);

  static ThemeData get darkTheme => _build(AppPalettes.active);
}
