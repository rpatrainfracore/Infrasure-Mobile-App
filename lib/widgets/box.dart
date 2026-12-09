import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../core/colors.dart';
import '../core/css.dart';

RRect _rr(Rect r, double radius) {
  if (r.width <= 0 || r.height <= 0) return RRect.zero;
  return RRect.fromRectAndRadius(r, Radius.circular(radius.clamp(0, r.shortestSide / 2)));
}

/// A CSS box: stacked backgrounds, border, outer + inset box-shadows and an
/// optional `backdrop-filter`. [radius] is clamped, so 999 gives a circle.
class CssBox extends StatelessWidget {
  const CssBox({
    super.key,
    this.radius = 0,
    this.color,
    this.layers = const [],
    this.border,
    this.shadows = const [],
    this.insets = const [],
    this.blur = 0,
    this.sat = 1,
    this.grouped = false,
    this.clip = false,
    this.padding,
    this.width,
    this.height,
    this.child,
  });

  final double radius;
  final Color? color;
  final List<Gradient> layers; // CSS order: the first one paints on top
  final Color? border; // 1px solid
  final List<BoxShadow> shadows, insets;
  final double blur, sat;
  final bool grouped; // share the backdrop with sibling glass in a BackdropGroup
  final bool clip; // overflow:hidden
  final EdgeInsetsGeometry? padding;
  final double? width, height;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    // The 1px border takes layout space, as in CSS (auto sizes grow by it, content sits inside it).
    final bw = border == null ? 0.0 : borderPx(context);
    final pad = border == null ? padding : EdgeInsets.all(bw).add(padding ?? EdgeInsets.zero);
    Widget w = CustomPaint(
      painter: _BoxPainter(radius, color, layers, border, bw, insets),
      child: pad == null ? child : Padding(padding: pad, child: child),
    );
    if (blur > 0) {
      final f = backdrop(blur, sat);
      w = grouped && BackdropGroup.of(context) != null
          ? BackdropFilter.grouped(filter: f, child: w)
          : BackdropFilter(filter: f, child: w);
    }
    if (blur > 0 || clip) w = ClipRRect(clipper: _Clip(radius), child: w);
    if (shadows.isNotEmpty) w = CustomPaint(painter: _ShadowPainter(radius, shadows), child: w);
    if (width != null || height != null) w = SizedBox(width: width, height: height, child: w);
    return w;
  }
}

class _Clip extends CustomClipper<RRect> {
  const _Clip(this.r);
  final double r;
  @override
  RRect getClip(Size size) => _rr(Offset.zero & size, r);
  @override
  bool shouldReclip(_Clip old) => old.r != r;
}

class _BoxPainter extends CustomPainter {
  const _BoxPainter(this.radius, this.color, this.layers, this.border, this.bw, this.insets);
  final double radius;
  final Color? color;
  final List<Gradient> layers;
  final Color? border;
  final double bw; // border width, 0 without border
  final List<BoxShadow> insets;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final outer = _rr(rect, radius);
    if (outer == RRect.zero) return;
    canvas.save();
    canvas.clipRRect(outer);
    if (color != null) canvas.drawRect(rect, Paint()..color = color!);
    for (final g in layers.reversed) {
      canvas.drawRect(rect, Paint()..shader = g.createShader(rect));
    }
    canvas.restore();

    if (insets.isNotEmpty) {
      final inner = _rr(rect.deflate(bw), radius - bw);
      canvas.save();
      canvas.clipRRect(inner);
      for (final s in insets.reversed) {
        final hole = _rr(inner.outerRect.deflate(s.spreadRadius).shift(s.offset), inner.tlRadiusX - s.spreadRadius);
        final path = Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(rect.inflate(s.blurRadius * 2 + s.offset.distance + 2))
          ..addRRect(hole);
        final p = Paint()..color = s.color;
        if (s.blurRadius > 0) p.maskFilter = MaskFilter.blur(BlurStyle.normal, s.blurRadius / 2);
        canvas.drawPath(path, p);
      }
      canvas.restore();
    }

    if (border != null) {
      canvas.drawRRect(
        _rr(rect.deflate(bw / 2), radius - bw / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = bw
          ..color = border!,
      );
    }
  }

  @override
  bool shouldRepaint(_BoxPainter old) => true;
}

/// Outer shadows are clipped to outside the border box, like CSS, so they
/// never show through translucent glass.
class _ShadowPainter extends CustomPainter {
  const _ShadowPainter(this.radius, this.shadows);
  final double radius;
  final List<BoxShadow> shadows;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final box = _rr(rect, radius);
    final r = math.min(radius, rect.shortestSide / 2);
    canvas.save();
    canvas.clipPath(Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect.inflate(200))
      ..addRRect(box));
    for (final s in shadows.reversed) {
      final shape = _rr(rect.inflate(s.spreadRadius).shift(s.offset), r > 0 ? r + s.spreadRadius : 0);
      if (shape == RRect.zero) continue;
      final p = Paint()..color = s.color;
      if (s.blurRadius > 0) p.maskFilter = MaskFilter.blur(BlurStyle.normal, s.blurRadius / 2);
      canvas.drawRRect(shape, p);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ShadowPainter old) => true;
}

/// `.glass,.card,.field,.seg` background.
List<Gradient> glassLayers(AppColors c) => [
      CssRadial(Offset.zero, [(c.hi, 0), (null, .52)], rx: 1.2, ry: 1),
      CssLinear(150, [(c.g1, 0), (c.g2, 1)]),
    ];

List<BoxShadow> glassInsets(AppColors c) => [sh(0, 1, 0, 0, c.hi), sh(0, -1, 0, 0, const Color(0x22FFFFFF))];
List<BoxShadow> glassShadows(AppColors c) => [sh(0, 14, 30, -16, c.sh)];

/// A `.card` (or any glass surface): liquid-glass blur, gradient, border, shadows.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    this.radius = 26,
    this.padding,
    this.border,
    this.layers,
    this.shadows,
    this.insets,
    this.width,
    this.height,
    this.child,
  });

  final double radius;
  final EdgeInsetsGeometry? padding;
  final Color? border;
  final List<Gradient>? layers;
  final List<BoxShadow>? shadows, insets;
  final double? width, height;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return CssBox(
      radius: radius,
      layers: layers ?? glassLayers(c),
      border: border ?? c.gb,
      shadows: shadows ?? glassShadows(c),
      insets: insets ?? glassInsets(c),
      blur: 26,
      sat: 1.8,
      grouped: true,
      padding: padding,
      width: width,
      height: height,
      child: child,
    );
  }
}
