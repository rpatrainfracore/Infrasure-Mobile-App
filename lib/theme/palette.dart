import 'package:flutter/painting.dart';

import 'tokens.dart';

/// WCAG relative luminance.
double luminance(Color c) => c.computeLuminance();

/// WCAG contrast ratio, 1 to 21.
double contrast(Color a, Color b) {
  final x = luminance(a), y = luminance(b);
  return (x > y ? x + .05 : y + .05) / (x > y ? y + .05 : x + .05);
}

Color _hsl(Color c, {double? s, double? l}) {
  final h = HSLColor.fromColor(c);
  return h.withSaturation((s ?? h.saturation).clamp(0, 1)).withLightness((l ?? h.lightness).clamp(0, 1)).toColor();
}

Color _lighter(Color c, double by) => _hsl(c, l: HSLColor.fromColor(c).lightness + by);

/// [c] made darker (on a light [bg]) or lighter (on a dark one), in small lightness steps, until it reads at [ratio].
Color readable(Color c, Color bg, double ratio) {
  final up = luminance(bg) < .18;
  var h = HSLColor.fromColor(c);
  while (contrast(h.toColor(), bg) < ratio && h.lightness > 0 && h.lightness < 1) {
    h = h.withLightness((h.lightness + (up ? .01 : -.01)).clamp(0, 1));
  }
  return h.toColor();
}

const _white = Color(0xFFFFFFFF), _black = Color(0xFF000000);
Color _tint(Color c, double t) => Color.lerp(_white, c, t)!;

/// Light and dark tokens grown from a brand's two seed colours (from its logo).
class BrandPalette {
  BrandPalette(this.primary, this.accent);
  final Color primary, accent;

  late final AppTokens light = _make(false);
  late final AppTokens dark = _make(true);

  /// Dark-mode logo filter: the primary colour turns white, the accent stays.
  /// A colour's place between accent (0) and primary (1) along their difference sets how far it moves towards white.
  List<double> get logoOnDark {
    final p = primary, a = accent;
    final d = [p.r - a.r, p.g - a.g, p.b - a.b];
    final n = d[0] * d[0] + d[1] * d[1] + d[2] * d[2];
    if (n == 0) return const [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0];
    // t(c) = d·(c - a) / n, with c in 0..255 as the matrix sees it.
    final k = [for (final x in d) x / n];
    final k0 = -(d[0] * a.r + d[1] * a.g + d[2] * a.b) / n;
    final av = [a.r, a.g, a.b];
    return [
      for (var i = 0; i < 3; i++) ...[(1 - av[i]) * k[0], (1 - av[i]) * k[1], (1 - av[i]) * k[2], 0, 255 * (av[i] + (1 - av[i]) * k0)],
      0, 0, 0, 1, 0,
    ];
  }

  AppTokens _make(bool dark) {
    final p = primary, a = accent;
    final hueP = HSLColor.fromColor(p);
    Color neutral(double s, double l) => hueP.withSaturation(s).withLightness(l).toColor();

    final base = dark ? neutral(.16, .05) : Color.lerp(_tint(a, .045), p, .03)!;
    final ink = dark ? Color.lerp(_white, a, .04)! : neutral(.22, .1);
    // Secondary text clears AA with room to spare over the tinted mesh; muted (icons, chevrons) sits a step lighter.
    final sub = readable(neutral(.08, dark ? .4 : .6), base, dark ? 7 : 5.3);
    final muted = readable(neutral(.06, dark ? .4 : .62), base, dark ? 6 : 3.4);
    final placeholder = readable(neutral(.04, dark ? .35 : .6), dark ? base : _white, 4.6);

    // Selected / ON controls: the brand primary, or the accent when the primary is nearly grey, at 3:1 on the page
    // (WCAG 1.4.11) and on an OFF switch's grey, with white marks at 3:1 on it. All fit at once: those greys are
    // light in light mode and dark in dark mode, and white keeps 3:1 on anything 3:1 from them.
    final ps = HSLColor.fromColor(p).saturation, as = HSLColor.fromColor(a).saturation;
    final seed = ps < .2 && as > ps ? a : p;
    final controlOff = dark ? const Color(0xFF3A3A40) : const Color(0xFFD9D9DE);
    final segTop = dark ? const Color(0x30FFFFFF) : const Color(0xD9FFFFFF); // the chosen segment, which it edges
    var control = readable(readable(readable(dark ? _lighter(seed, .06) : seed, base, 3), controlOff, 3), Color.alphaBlend(segTop, base), 3);
    if (contrast(_white, control) < 3) control = readable(control, _white, 3);
    final controlInk = readable(control, Color.alphaBlend(control.withValues(alpha: dark ? .16 : .09), base), 4.5);

    // Buttons: the brand primary (the control colour's seed), deepened if white text would not read on it.
    final btnBottom = readable(dark ? _lighter(seed, .08) : seed, _white, 4.5);
    final btnTop = readable(_lighter(btnBottom, .14), _white, 4.5);
    // The due card's orange: as close to the accent as white text allows (AA), then a deeper end.
    final dueTop = readable(a, _white, 4.6);
    final dueBottom = _lighter(dueTop, -.07);

    final accentSoft = dark ? _hsl(a, s: .6, l: .17) : _tint(a, .16);
    final accentInk = readable(readable(a, accentSoft, 4.6), base, 4.6);
    final avatarBottom = _tint(a, .32);
    final heroBottom = _tint(a, .55);
    final okSoft = dark ? const Color(0xFF1D3A28) : const Color(0xFFDFF3E5);

    return AppTokens(
      dark: dark,
      primary: dark ? readable(p, base, 3) : p,
      onPrimary: _white,
      primaryInk: readable(p, base, dark ? 6 : 7),
      control: control,
      onControl: _white,
      controlInk: controlInk,
      controlOff: controlOff,
      // Badges and focus rings are UI parts: 3:1 at least (a light gold deepens; Infrasure's orange already clears it).
      accent: readable(a, base, dark ? 4.5 : 3),
      accentSoft: accentSoft,
      accentInk: accentInk,
      accentLight: _tint(a, .45),
      base: base,
      ink: ink,
      sub: sub,
      muted: muted,
      placeholder: placeholder,
      divider: dark ? const Color(0x1FFFFFFF) : ink.withValues(alpha: .1),
      glassTop: dark ? const Color(0x1FFFFFFF) : const Color(0xB0FFFFFF),
      glassBottom: dark ? const Color(0x08FFFFFF) : const Color(0x4DFFFFFF),
      // Light mode: a firmer ink-tinted edge; the white highlight stays as the inset.
      glassBorder: dark ? const Color(0x2EFFFFFF) : ink.withValues(alpha: .11),
      glassHi: dark ? const Color(0x3DFFFFFF) : const Color(0xF2FFFFFF),
      glassShadow: dark ? const Color(0x66000000) : _hsl(a, s: .55, l: .23).withValues(alpha: .19),
      blob1: dark ? _hsl(a, s: .7, l: .2) : _tint(a, .26),
      blob2: dark ? _hsl(p, s: .45, l: .2) : _tint(p, .13),
      blob3: dark ? _hsl(Color.lerp(a, p, .5)!, s: .35, l: .16) : _tint(Color.lerp(a, p, .4)!, .1),
      blob4: dark ? _hsl(p, s: .5, l: .26) : _tint(p, .2),
      btnTop: btnTop,
      btnBottom: btnBottom,
      dueTop: dueTop,
      dueBottom: dueBottom,
      // Deeper in dark mode, so the splash does not glare.
      splashTop: readable(dark ? _hsl(p, l: HSLColor.fromColor(p).lightness * .7) : p, _white, 7),
      splashBottom: readable(dark ? _lighter(dueBottom, -.08) : dueBottom, _white, 4.6),
      avatarTop: _tint(a, .1),
      avatarBottom: avatarBottom,
      avatarInk: readable(a, avatarBottom, 4.5),
      heroTop: _tint(a, .22),
      heroBottom: heroBottom,
      heroInk: readable(a, heroBottom, 4.5),
      ok: readable(const Color(0xFF3F9457), okSoft, 4.6),
      okSoft: okSoft,
      danger: readable(const Color(0xFFCF5A52), base, 4.6),
      segTop: segTop,
      segBottom: dark ? const Color(0x14FFFFFF) : const Color(0x80FFFFFF),
      dropTop: dark ? const Color(0x2EFFFFFF) : const Color(0xF2FFFFFF),
      dropBottom: dark ? const Color(0x12FFFFFF) : const Color(0xBFFFFFFF),
      dropBorder: dark ? const Color(0x3DFFFFFF) : const Color(0xE6FFFFFF),
      dropInsetHi: dark ? const Color(0x33FFFFFF) : const Color(0xE6FFFFFF),
      dropInsetLo: dark ? const Color(0x33000000) : const Color(0x0D000000),
      dropShadow: dark ? const Color(0x80000000) : const Color(0x2E000000),
      orbShade: dark ? const Color(0x33000000) : const Color(0x10000000),
      shade: _black,
    );
  }
}
