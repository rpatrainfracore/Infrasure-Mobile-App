import 'package:material_ui/material_ui.dart';

/// Every colour the app paints with, for one brand in one mode. Built by [BrandPalette];
/// screens read it with `context.tokens`. Getters below derive the fixed highlights and shades.
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.dark,
    required this.primary,
    required this.onPrimary,
    required this.primaryInk,
    required this.control,
    required this.onControl,
    required this.controlInk,
    required this.controlOff,
    required this.accent,
    required this.accentSoft,
    required this.accentInk,
    required this.accentLight,
    required this.base,
    required this.ink,
    required this.sub,
    required this.muted,
    required this.placeholder,
    required this.divider,
    required this.glassTop,
    required this.glassBottom,
    required this.glassBorder,
    required this.glassHi,
    required this.glassShadow,
    required this.blob1,
    required this.blob2,
    required this.blob3,
    required this.blob4,
    required this.btnTop,
    required this.btnBottom,
    required this.dueTop,
    required this.dueBottom,
    required this.splashTop,
    required this.splashBottom,
    required this.avatarTop,
    required this.avatarBottom,
    required this.avatarInk,
    required this.heroTop,
    required this.heroBottom,
    required this.heroInk,
    required this.ok,
    required this.okSoft,
    required this.danger,
    required this.segTop,
    required this.segBottom,
    required this.dropTop,
    required this.dropBottom,
    required this.dropBorder,
    required this.dropInsetHi,
    required this.dropInsetLo,
    required this.dropShadow,
    required this.orbShade,
    required this.shade,
  });

  final bool dark;

  /// Brand: buttons, selection; text on it; primary as readable text/icon colour.
  final Color primary, onPrimary, primaryInk;

  /// Selected / ON controls: radio fill, switch track, chosen card and chip edges. At least 3:1 on the page (WCAG
  /// 1.4.11) with [onControl] marks (a radio's check) at 3:1 on it; [controlInk] is text on a [controlTint] at 4.5:1.
  /// [controlOff] is an OFF switch's track.
  final Color control, onControl, controlInk, controlOff;

  /// Brand accent (badges, focus, loader), its soft fill, readable text, light highlight.
  final Color accent, accentSoft, accentInk, accentLight;

  /// Page background, body text, secondary text, icons/chevrons, input hints, divider lines.
  final Color base, ink, sub, muted, placeholder, divider;

  /// Glass: gradient fill, edge, top highlight, drop shadow.
  final Color glassTop, glassBottom, glassBorder, glassHi, glassShadow;

  /// Mesh background blobs.
  final Color blob1, blob2, blob3, blob4;

  /// Primary button gradient; maintenance due card gradient (white text on both).
  final Color btnTop, btnBottom, dueTop, dueBottom;

  /// The in-app splash: primary to deep accent (white text on it).
  final Color splashTop, splashBottom;

  /// Home avatar and the profile hero avatar: gradient and letter.
  final Color avatarTop, avatarBottom, avatarInk, heroTop, heroBottom, heroInk;

  final Color ok, okSoft, danger;

  /// Search segment's chosen pill; the tab bar's active drop.
  final Color segTop, segBottom, dropTop, dropBottom, dropBorder, dropInsetHi, dropInsetLo, dropShadow;

  /// Inner shade at the bottom of icon circles; plain black for shadows.
  final Color orbShade, shade;

  static Color _w(int a) => Color.fromARGB(a, 255, 255, 255);
  Color _k(int a) => shade.withAlpha(a);

  /// White, and white highlights by strength.
  Color get shine => _w(0xFF);
  Color get glassLo => _w(0x22);
  Color get btnShine => _w(0x55);
  Color get btnInsetHi => _w(0x80);
  Color get btnInsetLo => _k(0x2E);
  Color get focus => accent;
  Color get focusRing => accent.withValues(alpha: .2);
  Color get selectRing => control.withValues(alpha: .14);

  /// A chosen card's or chip's wash: [control] over the page, lightly.
  Color get controlTint => control.withValues(alpha: dark ? .16 : .09);
  Color get selection => primary.withValues(alpha: .33);
  Color get radioHi => Color.lerp(primary, shine, .35)!;
  Color get dueInk => shine;
  Color get dueGloss => _w(0x2E);
  Color get dueBorder => _w(0x66);
  Color get dueInsetHi => _w(0x99);
  Color get dueInsetLo => dueBottom.withValues(alpha: .35);
  Color get duePill => const Color(0xFF15171A);
  Color get duePillShine => _w(0x44);
  Color get duePillInset => _w(0x55);
  Color get duePillShadow => _k(0x88);
  Color get avatarBorder => _w(0x99);
  Color get avatarGlow => accent.withValues(alpha: .53);
  Color get avatarInset => accent.withValues(alpha: .19);
  Color get heroInsetLo => _k(0x1F);
  Color get heroInsetHi => _w(0xCC);
  Color get pillInset => _w(0xAA);
  Color get badgeRing => _w(0x99);
  Color get dotGlow => accent.withValues(alpha: .53);
  Color get segInset => _w(0xFF);
  Color segShadow(double t) => _k((0x33 * t).round());
  Color get tabInsetLo => _w(0x14);
  Color get tabShadow => _k(0x12);
  Color get scrim => _k(0x33);
  Color get loaderScrim => base.withValues(alpha: .28);
  Color get sheetBg => base.withValues(alpha: dark ? .72 : .6);
  Color get orbFill => mix(ink, dark ? .06 : .04);

  /// The native splash's page (colors.xml `base`, light and night), so the hand-over never flashes. Neutral on purpose:
  /// the system draws the launched icon, Infrasure's or a client's, on it.
  Color get splashBg => dark ? const Color(0xFF0D0F11) : const Color(0xFFF7F3EE);

  /// Tablet frame around the 390px phone.
  Color get frameBg => Color.lerp(const Color(0xFF8A8F93), base, .7)!;
  Color get bezel => const Color(0xFF111111);
  Color get frameShadow => _k(0x66);

  @override
  AppTokens copyWith() => this; // tokens come whole from BrandPalette

  @override
  AppTokens lerp(AppTokens? o, double t) {
    if (o == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppTokens(
      dark: t < .5 ? dark : o.dark,
      primary: l(primary, o.primary),
      onPrimary: l(onPrimary, o.onPrimary),
      primaryInk: l(primaryInk, o.primaryInk),
      control: l(control, o.control),
      onControl: l(onControl, o.onControl),
      controlInk: l(controlInk, o.controlInk),
      controlOff: l(controlOff, o.controlOff),
      accent: l(accent, o.accent),
      accentSoft: l(accentSoft, o.accentSoft),
      accentInk: l(accentInk, o.accentInk),
      accentLight: l(accentLight, o.accentLight),
      base: l(base, o.base),
      ink: l(ink, o.ink),
      sub: l(sub, o.sub),
      muted: l(muted, o.muted),
      placeholder: l(placeholder, o.placeholder),
      divider: l(divider, o.divider),
      glassTop: l(glassTop, o.glassTop),
      glassBottom: l(glassBottom, o.glassBottom),
      glassBorder: l(glassBorder, o.glassBorder),
      glassHi: l(glassHi, o.glassHi),
      glassShadow: l(glassShadow, o.glassShadow),
      blob1: l(blob1, o.blob1),
      blob2: l(blob2, o.blob2),
      blob3: l(blob3, o.blob3),
      blob4: l(blob4, o.blob4),
      btnTop: l(btnTop, o.btnTop),
      btnBottom: l(btnBottom, o.btnBottom),
      dueTop: l(dueTop, o.dueTop),
      dueBottom: l(dueBottom, o.dueBottom),
      splashTop: l(splashTop, o.splashTop),
      splashBottom: l(splashBottom, o.splashBottom),
      avatarTop: l(avatarTop, o.avatarTop),
      avatarBottom: l(avatarBottom, o.avatarBottom),
      avatarInk: l(avatarInk, o.avatarInk),
      heroTop: l(heroTop, o.heroTop),
      heroBottom: l(heroBottom, o.heroBottom),
      heroInk: l(heroInk, o.heroInk),
      ok: l(ok, o.ok),
      okSoft: l(okSoft, o.okSoft),
      danger: l(danger, o.danger),
      segTop: l(segTop, o.segTop),
      segBottom: l(segBottom, o.segBottom),
      dropTop: l(dropTop, o.dropTop),
      dropBottom: l(dropBottom, o.dropBottom),
      dropBorder: l(dropBorder, o.dropBorder),
      dropInsetHi: l(dropInsetHi, o.dropInsetHi),
      dropInsetLo: l(dropInsetLo, o.dropInsetLo),
      dropShadow: l(dropShadow, o.dropShadow),
      orbShade: l(orbShade, o.orbShade),
      shade: l(shade, o.shade),
    );
  }
}

extension TokensOf on BuildContext {
  /// The current brand's tokens for this mode (animated while the theme changes).
  AppTokens get tokens => Theme.of(this).extension<AppTokens>()!;
}

/// `color-mix(in srgb, c p%, transparent)`.
Color mix(Color c, double p) => c.withValues(alpha: c.a * p);
