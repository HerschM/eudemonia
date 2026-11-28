import 'package:flutter/material.dart';

/// One selectable colour option: one background, one card colour for every
/// note, one accent. State is shown only by small chips and dots, never by a
/// card colour (Round 6, decision 5).
class AppPalette {
  const AppPalette({
    required this.name,
    required this.description,
    required this.brightness,
    required this.bg,
    required this.card,
    required this.line,
    required this.text,
    required this.text2,
    required this.accent,
    required this.onAccent,
    required this.warn,
    required this.err,
  });

  final String name;
  final String description;
  final Brightness brightness;
  final Color bg;
  final Color card;
  final Color line;
  final Color text;
  final Color text2;
  final Color accent;

  /// Text and icons drawn on the accent colour.
  final Color onAccent;
  final Color warn;
  final Color err;
}

/// The 20 colour options of the Round 6 palette page. The app uses [active];
/// the others stay in the code so the choice can change in one line.
abstract final class AppPalettes {
  static const sage = AppPalette(
    name: '1 · Sage (dark)',
    description: 'soft grey-green accent',
    brightness: Brightness.dark,
    bg: Color(0xFF121413),
    card: Color(0xFF1B1F1D),
    line: Color(0xFF2A302C),
    text: Color(0xFFE8ECE9),
    text2: Color(0xFF9AA39E),
    accent: Color(0xFFA8C5B0),
    onAccent: Color(0xFF0F1A14),
    warn: Color(0xFFE5CC9A),
    err: Color(0xFFE5A3A0),
  );

  static const duskBlue = AppPalette(
    name: '2 · Dusk blue (dark)',
    description: 'soft blue-grey accent',
    brightness: Brightness.dark,
    bg: Color(0xFF101318),
    card: Color(0xFF191D24),
    line: Color(0xFF272D38),
    text: Color(0xFFE9ECF2),
    text2: Color(0xFF98A0AE),
    accent: Color(0xFFA9BFDD),
    onAccent: Color(0xFF0E1622),
    warn: Color(0xFFE6CFA0),
    err: Color(0xFFE6A6A6),
  );

  static const sand = AppPalette(
    name: '3 · Sand (dark, warm)',
    description: 'warm charcoal, sand accent',
    brightness: Brightness.dark,
    bg: Color(0xFF151311),
    card: Color(0xFF1E1B18),
    line: Color(0xFF2E2924),
    text: Color(0xFFEFEAE3),
    text2: Color(0xFFA69E93),
    accent: Color(0xFFE3C6A4),
    onAccent: Color(0xFF1F1509),
    warn: Color(0xFFE8D08F),
    err: Color(0xFFE3A199),
  );

  static const dustyRose = AppPalette(
    name: '4 · Dusty rose (dark)',
    description: 'muted rose accent',
    brightness: Brightness.dark,
    bg: Color(0xFF141214),
    card: Color(0xFF1D1A1E),
    line: Color(0xFF2D282E),
    text: Color(0xFFEEE9EE),
    text2: Color(0xFFA59CA6),
    accent: Color(0xFFD9B5C4),
    onAccent: Color(0xFF20101A),
    warn: Color(0xFFE6CF9E),
    err: Color(0xFFE69C9C),
  );

  static const paper = AppPalette(
    name: '5 · Paper (light)',
    description: 'cream paper, deep sage accent',
    brightness: Brightness.light,
    bg: Color(0xFFF6F3EC),
    card: Color(0xFFFFFFFF),
    line: Color(0xFFE4DFD3),
    text: Color(0xFF24272A),
    text2: Color(0xFF6C7178),
    accent: Color(0xFF6F9C86),
    onAccent: Color(0xFFFFFFFF),
    warn: Color(0xFFB98A2E),
    err: Color(0xFFB85C56),
  );

  static const mist = AppPalette(
    name: '6 · Mist (light)',
    description: 'cool grey, soft blue accent',
    brightness: Brightness.light,
    bg: Color(0xFFF2F4F7),
    card: Color(0xFFFFFFFF),
    line: Color(0xFFDDE2EA),
    text: Color(0xFF1F2430),
    text2: Color(0xFF667085),
    accent: Color(0xFF6C8FBF),
    onAccent: Color(0xFFFFFFFF),
    warn: Color(0xFFB58A32),
    err: Color(0xFFB95E5E),
  );

  static const clay = AppPalette(
    name: '7 · Clay (dark, warm)',
    description: 'warm charcoal, terracotta accent',
    brightness: Brightness.dark,
    bg: Color(0xFF151311),
    card: Color(0xFF1F1B18),
    line: Color(0xFF302923),
    text: Color(0xFFF0EAE2),
    text2: Color(0xFFA89E92),
    accent: Color(0xFFDDA78C),
    onAccent: Color(0xFF24120A),
    warn: Color(0xFFE6CE8E),
    err: Color(0xFFE59B94),
  );

  static const honey = AppPalette(
    name: '8 · Honey (dark, warm)',
    description: 'warm charcoal, soft amber accent',
    brightness: Brightness.dark,
    bg: Color(0xFF151310),
    card: Color(0xFF1F1C17),
    line: Color(0xFF302B22),
    text: Color(0xFFF0EBE0),
    text2: Color(0xFFA8A091),
    accent: Color(0xFFE5C98A),
    onAccent: Color(0xFF221906),
    warn: Color(0xFFE8B98A),
    err: Color(0xFFE39E96),
  );

  static const moss = AppPalette(
    name: '9 · Moss (dark, warm)',
    description: 'warm charcoal, olive-sage accent',
    brightness: Brightness.dark,
    bg: Color(0xFF141310),
    card: Color(0xFF1D1C18),
    line: Color(0xFF2D2B24),
    text: Color(0xFFECEADF),
    text2: Color(0xFFA3A092),
    accent: Color(0xFFBFC79A),
    onAccent: Color(0xFF171A08),
    warn: Color(0xFFE6CC92),
    err: Color(0xFFE2A096),
  );

  static const apricot = AppPalette(
    name: '10 · Apricot (dark, warm)',
    description: 'warm charcoal, peach accent',
    brightness: Brightness.dark,
    bg: Color(0xFF161311),
    card: Color(0xFF201C19),
    line: Color(0xFF312A25),
    text: Color(0xFFF1EAE4),
    text2: Color(0xFFAA9F95),
    accent: Color(0xFFEDBFA0),
    onAccent: Color(0xFF26140A),
    warn: Color(0xFFE8D090),
    err: Color(0xFFE69A98),
  );

  static const espresso = AppPalette(
    name: '11 · Espresso (dark, warmer)',
    description: 'brown-black background, cream accent',
    brightness: Brightness.dark,
    bg: Color(0xFF17120F),
    card: Color(0xFF221B16),
    line: Color(0xFF342A22),
    text: Color(0xFFF2EAE0),
    text2: Color(0xFFAD9F90),
    accent: Color(0xFFE8D5B5),
    onAccent: Color(0xFF231A0C),
    warn: Color(0xFFE6C583),
    err: Color(0xFFE49C90),
  );

  static const umberAndTeal = AppPalette(
    name: '12 · Umber and teal (dark, warm)',
    description: 'warm background, muted teal accent for contrast',
    brightness: Brightness.dark,
    bg: Color(0xFF161311),
    card: Color(0xFF201C19),
    line: Color(0xFF312B26),
    text: Color(0xFFEFEAE4),
    text2: Color(0xFFA79F96),
    accent: Color(0xFF9CC4BC),
    onAccent: Color(0xFF0B1C19),
    warn: Color(0xFFE6CD93),
    err: Color(0xFFE5A09A),
  );

  static const plum = AppPalette(
    name: '13 · Plum (dark, warm)',
    description: 'warm aubergine-charcoal, mauve accent',
    brightness: Brightness.dark,
    bg: Color(0xFF161214),
    card: Color(0xFF201A1D),
    line: Color(0xFF31282C),
    text: Color(0xFFF0E9EA),
    text2: Color(0xFFA99DA0),
    accent: Color(0xFFD7B3C9),
    onAccent: Color(0xFF21101B),
    warn: Color(0xFFE6CF9A),
    err: Color(0xFFE69C9C),
  );

  static const stone = AppPalette(
    name: '14 · Stone (dark, soft warm)',
    description: 'lighter warm grey, sand accent',
    brightness: Brightness.dark,
    bg: Color(0xFF1B1917),
    card: Color(0xFF25221F),
    line: Color(0xFF37322D),
    text: Color(0xFFEFEAE3),
    text2: Color(0xFFADA59A),
    accent: Color(0xFFDFC6A6),
    onAccent: Color(0xFF201609),
    warn: Color(0xFFE8D08F),
    err: Color(0xFFE3A199),
  );

  static const linen = AppPalette(
    name: '15 · Linen (light, warm)',
    description: 'linen background, terracotta accent',
    brightness: Brightness.light,
    bg: Color(0xFFF5EFE6),
    card: Color(0xFFFFFBF5),
    line: Color(0xFFE6DCCD),
    text: Color(0xFF2B2622),
    text2: Color(0xFF766C62),
    accent: Color(0xFFB8694A),
    onAccent: Color(0xFFFFFFFF),
    warn: Color(0xFFA97B1F),
    err: Color(0xFFB34F48),
  );

  static const oat = AppPalette(
    name: '16 · Oat (light, warm)',
    description: 'oat background, olive accent',
    brightness: Brightness.light,
    bg: Color(0xFFF3EEE2),
    card: Color(0xFFFDFAF2),
    line: Color(0xFFE2DAC7),
    text: Color(0xFF28271F),
    text2: Color(0xFF716E5E),
    accent: Color(0xFF7C8650),
    onAccent: Color(0xFFFFFFFF),
    warn: Color(0xFFA8791E),
    err: Color(0xFFB1564A),
  );

  static const almond = AppPalette(
    name: '17 · Almond (light, warm)',
    description: 'almond background, amber-brown accent',
    brightness: Brightness.light,
    bg: Color(0xFFF7F0E4),
    card: Color(0xFFFFFCF6),
    line: Color(0xFFE8DDCA),
    text: Color(0xFF2C2620),
    text2: Color(0xFF786D5F),
    accent: Color(0xFFA9762F),
    onAccent: Color(0xFFFFFFFF),
    warn: Color(0xFF9A6B12),
    err: Color(0xFFB4524A),
  );

  static const blush = AppPalette(
    name: '18 · Blush (light, warm)',
    description: 'rose-tinted cream, dusty rose accent',
    brightness: Brightness.light,
    bg: Color(0xFFF7EFEC),
    card: Color(0xFFFFFBF9),
    line: Color(0xFFE9DCD7),
    text: Color(0xFF2C2526),
    text2: Color(0xFF7A6B6C),
    accent: Color(0xFFB56A7C),
    onAccent: Color(0xFFFFFFFF),
    warn: Color(0xFFA77C24),
    err: Color(0xFFB24C4C),
  );

  static const parchmentAndTeal = AppPalette(
    name: '19 · Parchment and teal (light, warm)',
    description: 'parchment background, deep teal accent',
    brightness: Brightness.light,
    bg: Color(0xFFF4EEE3),
    card: Color(0xFFFEFBF4),
    line: Color(0xFFE4DBCA),
    text: Color(0xFF262722),
    text2: Color(0xFF6E6E62),
    accent: Color(0xFF3F7F78),
    onAccent: Color(0xFFFFFFFF),
    warn: Color(0xFFA77A20),
    err: Color(0xFFB3524B),
  );

  static const sandstone = AppPalette(
    name: '20 · Sandstone (light, deeper warm)',
    description: 'darker sand background, cocoa accent',
    brightness: Brightness.light,
    bg: Color(0xFFEDE4D6),
    card: Color(0xFFF8F2E8),
    line: Color(0xFFDACDB9),
    text: Color(0xFF2A241D),
    text2: Color(0xFF6F6455),
    accent: Color(0xFF7A5640),
    onAccent: Color(0xFFFFFFFF),
    warn: Color(0xFF946A14),
    err: Color(0xFFA94A40),
  );

  static const List<AppPalette> all = [
    sage,
    duskBlue,
    sand,
    dustyRose,
    paper,
    mist,
    clay,
    honey,
    moss,
    apricot,
    espresso,
    umberAndTeal,
    plum,
    stone,
    linen,
    oat,
    almond,
    blush,
    parchmentAndTeal,
    sandstone,
  ];

  /// The palette the whole app is drawn with (user decision 5, Round 6: Honey).
  static const AppPalette active = honey;
}
