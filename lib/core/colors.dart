import 'package:flutter/widgets.dart';

/// CSS custom properties from `:root` (light) and the dark media query.
class AppColors {
  const AppColors({
    required this.dark,
    required this.base,
    required this.ink,
    required this.muted,
    required this.sub,
    required this.line,
    required this.g1,
    required this.g2,
    required this.gb,
    required this.hi,
    required this.sh,
    required this.primary,
    required this.accent,
    required this.accentSoft,
    required this.accentInk,
    required this.b1,
    required this.b2,
    required this.b3,
    required this.b4,
  });

  final bool dark;
  final Color base, ink, muted, line, g1, g2, gb, hi, sh;

  /// Secondary text. Darker than [muted] (icons, dividers) in light mode, for ~AA contrast on the glass.
  final Color sub;
  final Color primary, accent, accentSoft, accentInk;
  final Color b1, b2, b3, b4;

  static const ok = Color(0xFF3F9457);
  static const danger = Color(0xFFCF5A52);

  static const light = AppColors(
    dark: false,
    base: Color(0xFFF7F3EE),
    ink: Color(0xFF16181A),
    muted: Color(0xFF7F858A),
    sub: Color(0xFF5F656B),
    line: Color(0x80FFFFFF),
    g1: Color(0xB0FFFFFF),
    g2: Color(0x4DFFFFFF),
    gb: Color(0xC0FFFFFF),
    hi: Color(0xF2FFFFFF),
    sh: Color(0x305A3C1A),
    primary: Color(0xFF3B505A),
    accent: Color(0xFFD98A1C),
    accentSoft: Color(0xFFFFE7C2),
    accentInk: Color(0xFF9A5A05),
    b1: Color(0xFFFFD7A0),
    b2: Color(0xFFBFE8CB),
    b3: Color(0xFFF9BCB1),
    b4: Color(0xFFD9CDF6),
  );

  static const darkTheme = AppColors(
    dark: true,
    base: Color(0xFF0D0F11),
    ink: Color(0xFFF3F1EE),
    muted: Color(0xFF9A9FA4),
    sub: Color(0xFF9A9FA4),
    line: Color(0x1FFFFFFF),
    g1: Color(0x1FFFFFFF),
    g2: Color(0x08FFFFFF),
    gb: Color(0x2EFFFFFF),
    hi: Color(0x3DFFFFFF),
    sh: Color(0x66000000),
    primary: Color(0xFF7B98A5),
    accent: Color(0xFFEBA340),
    accentSoft: Color(0xFF4A3414),
    accentInk: Color(0xFFF2BD6A),
    b1: Color(0xFF6B4514),
    b2: Color(0xFF14503F),
    b3: Color(0xFF5A2430),
    b4: Color(0xFF2C2560),
  );

  /// Follows `prefers-color-scheme`, like the HTML.
  static AppColors of(BuildContext context) =>
      MediaQuery.platformBrightnessOf(context) == Brightness.dark ? darkTheme : light;

  /// Chrome's default `::placeholder` colour; measured on the phone's Chrome, the same in both schemes.
  Color get placeholder => const Color(0xFF757575);
}

/// `color-mix(in srgb, c p%, transparent)`.
Color mix(Color c, double p) => c.withValues(alpha: c.a * p);
