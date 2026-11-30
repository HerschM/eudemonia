import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:eudaemonia/features/theme/app_palettes.dart';
import 'package:eudaemonia/features/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('20 options with unique names; Honey is active', () {
    expect(AppPalettes.all, hasLength(20));
    expect(AppPalettes.all.map((p) => p.name).toSet(), hasLength(20));
    expect(AppPalettes.active, same(AppPalettes.honey));
    expect(AppPalettes.honey.name, '8 · Honey (dark, warm)');
    expect(AppPalettes.all[7], same(AppPalettes.honey));
  });

  test('options 5, 6 and 15-20 are light, the rest dark', () {
    const light = {5, 6, 15, 16, 17, 18, 19, 20};
    for (var i = 0; i < AppPalettes.all.length; i++) {
      expect(
        AppPalettes.all[i].brightness,
        light.contains(i + 1) ? Brightness.light : Brightness.dark,
        reason: AppPalettes.all[i].name,
      );
    }
  });

  test("Honey's nine values", () {
    const h = AppPalettes.honey;
    expect(h.bg, const Color(0xFF151310));
    expect(h.card, const Color(0xFF1F1C17));
    expect(h.line, const Color(0xFF302B22));
    expect(h.text, const Color(0xFFF0EBE0));
    expect(h.text2, const Color(0xFFA8A091));
    expect(h.accent, const Color(0xFFE5C98A));
    expect(h.onAccent, const Color(0xFF221906));
    expect(h.warn, const Color(0xFFE8B98A));
    expect(h.err, const Color(0xFFE39E96));
  });

  test('AppColors equals the active palette (they cannot drift)', () {
    const p = AppPalettes.active;
    expect(AppColors.background, p.bg);
    expect(AppColors.surface, p.card);
    expect(AppColors.captureCardBg, p.card);
    expect(AppColors.borderSubtle, p.line);
    expect(AppColors.accentCapture, p.accent);
    expect(AppColors.accentAction, p.accent);
    expect(AppColors.accentAI, p.accent);
    expect(AppColors.accentWarning, p.warn);
    expect(AppColors.accentError, p.err);
    expect(AppColors.onAccent, p.onAccent);
    expect(AppColors.numberBadgeBg, p.line);
    expect(AppColors.numberBadgeText, p.text2);
    expect(AppColors.unreadDot, p.accent);
    expect(AppColors.textPrimary, p.text);
    expect(AppColors.textSecondary, p.text2);
    for (final bg in [
      AppColors.stateEnqueuedBg,
      AppColors.stateProcessedBg,
      AppColors.stateSynthesizedBg,
      AppColors.stateFailedBg,
      AppColors.stateSynthesisBg,
    ]) {
      expect(bg, p.card);
    }
    for (final border in [
      AppColors.stateEnqueuedBorder,
      AppColors.stateProcessedBorder,
      AppColors.stateSynthesizedBorder,
      AppColors.stateFailedBorder,
    ]) {
      expect(border, p.line);
    }
  });

  test('both themes are built from the active palette', () {
    for (final t in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      const p = AppPalettes.active;
      expect(t.brightness, p.brightness);
      expect(t.scaffoldBackgroundColor, p.bg);
      expect(t.colorScheme.primary, p.accent);
      expect(t.colorScheme.onPrimary, p.onAccent);
      expect(t.colorScheme.surface, p.card);
      expect(t.colorScheme.onSurface, p.text);
      expect(t.colorScheme.error, p.err);
      expect(t.colorScheme.outline, p.line);
      expect(t.cardTheme.color, p.card);
      expect(t.dialogTheme.backgroundColor, p.card);
      expect(t.bottomSheetTheme.backgroundColor, p.card);
      expect(t.snackBarTheme.backgroundColor, p.card);
      expect(t.textSelectionTheme.cursorColor, p.accent);
    }
  });
}
