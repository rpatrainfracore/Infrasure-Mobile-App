import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// A CSS border width as Chrome lays it out: floored to whole device pixels, at least one
/// (1px is 0.853 at the test phone's 2.34 ratio).
double borderPx(BuildContext context, [double px = 1]) {
  final dpr = MediaQuery.devicePixelRatioOf(context);
  return math.max(1.0, (px * dpr).floorToDouble()) / dpr;
}

/// A CSS colour stop. `null` colour means `transparent`.
typedef Stop = (Color?, double);

// CSS interpolates `transparent` in premultiplied space, so swap it for the
// neighbouring colour at alpha 0 to avoid grey fringes.
(List<Color>, List<double>) _resolve(List<Stop> stops) {
  final colors = <Color>[];
  for (var i = 0; i < stops.length; i++) {
    final c = stops[i].$1;
    if (c != null) {
      colors.add(c);
      continue;
    }
    final prev = i > 0 ? stops[i - 1].$1 : null;
    final next = i + 1 < stops.length ? stops[i + 1].$1 : null;
    colors.add((prev ?? next ?? const Color(0x00000000)).withValues(alpha: 0));
  }
  return (colors, [for (final s in stops) s.$2]);
}

/// `linear-gradient(<deg>deg, ...)` with the exact CSS gradient-line length.
class CssLinear extends Gradient {
  CssLinear(this.deg, this.stopList) : super(colors: _resolve(stopList).$1, stops: _resolve(stopList).$2);

  final double deg;
  final List<Stop> stopList;

  @override
  Shader createShader(Rect rect, {TextDirection? textDirection}) {
    final a = deg * math.pi / 180;
    final dir = Offset(math.sin(a), -math.cos(a));
    final half = (rect.width * math.sin(a).abs() + rect.height * math.cos(a).abs()) / 2;
    return ui.Gradient.linear(rect.center - dir * half, rect.center + dir * half, colors, stops);
  }

  @override
  Gradient scale(double factor) => CssLinear(deg, [for (final s in stopList) (s.$1?.withValues(alpha: s.$1!.a * factor), s.$2)]);

  @override
  Gradient withOpacity(double opacity) => CssLinear(deg, [for (final s in stopList) (s.$1?.withValues(alpha: opacity), s.$2)]);
}

/// `radial-gradient(<rx>% <ry>% at <x>% <y>%, ...)`, or
/// `radial-gradient(circle at <x>% <y>%, ...)` (farthest-corner) when [rx] is null.
class CssRadial extends Gradient {
  CssRadial(this.at, this.stopList, {this.rx, this.ry}) : super(colors: _resolve(stopList).$1, stops: _resolve(stopList).$2);

  final Offset at; // fractions of the box
  final double? rx, ry; // fractions of the box width / height
  final List<Stop> stopList;

  @override
  Shader createShader(Rect rect, {TextDirection? textDirection}) {
    final c = Offset(rect.left + at.dx * rect.width, rect.top + at.dy * rect.height);
    double sx, sy;
    if (rx == null) {
      final dx = math.max(c.dx - rect.left, rect.right - c.dx);
      final dy = math.max(c.dy - rect.top, rect.bottom - c.dy);
      sx = sy = math.sqrt(dx * dx + dy * dy);
    } else {
      sx = rx! * rect.width;
      sy = ry! * rect.height;
    }
    final m = Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(math.max(sx, .01), math.max(sy, .01), 1, 1);
    return ui.Gradient.radial(Offset.zero, 1, colors, stops, TileMode.clamp, m.storage);
  }

  @override
  Gradient scale(double factor) =>
      CssRadial(at, [for (final s in stopList) (s.$1?.withValues(alpha: s.$1!.a * factor), s.$2)], rx: rx, ry: ry);

  @override
  Gradient withOpacity(double opacity) => CssRadial(at, [for (final s in stopList) (s.$1?.withValues(alpha: opacity), s.$2)], rx: rx, ry: ry);
}

/// CSS `saturate(s)` as a colour matrix.
ColorFilter saturate(double s) => ColorFilter.matrix(<double>[
      0.213 + 0.787 * s, 0.715 - 0.715 * s, 0.072 - 0.072 * s, 0, 0, //
      0.213 - 0.213 * s, 0.715 + 0.285 * s, 0.072 - 0.072 * s, 0, 0, //
      0.213 - 0.213 * s, 0.715 - 0.715 * s, 0.072 + 0.928 * s, 0, 0, //
      0, 0, 0, 1, 0,
    ]);

/// `backdrop-filter: blur(b) saturate(s)` (blur first, then saturate).
ui.ImageFilter backdrop(double blur, [double sat = 1]) {
  final b = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.clamp);
  return sat == 1 ? b : ui.ImageFilter.compose(outer: saturate(sat), inner: b);
}

/// Box shadow helper in CSS argument order: x y blur spread color.
BoxShadow sh(double x, double y, double blur, double spread, Color c) =>
    BoxShadow(offset: Offset(x, y), blurRadius: blur, spreadRadius: spread, color: c);

/// Timing functions used in the stylesheet.
abstract final class Ease {
  static const css = Curves.ease; // cubic-bezier(.25,.1,.25,1)
  static const inOut = Curves.easeInOut;
  static const view = Cubic(.2, .9, .3, 1);
  static const spring = Cubic(.3, 1.5, .5, 1);
  static const toast = Cubic(.3, 1.4, .5, 1);
  static const tabGrow = Cubic(.3, 1.35, .5, 1);
  static const label = Cubic(.3, 1.2, .5, 1);
}
