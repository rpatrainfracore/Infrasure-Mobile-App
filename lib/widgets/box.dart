import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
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
    this.cache = true,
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
  final bool cache; // keep blurred shadows as images; false when the size animates (the tab drop)
  final EdgeInsetsGeometry? padding;
  final double? width, height;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    // The 1px border takes layout space, as in CSS (auto sizes grow by it, content sits inside it).
    final bw = border == null ? 0.0 : borderPx(context);
    final pad = border == null ? padding : EdgeInsets.all(bw).add(padding ?? EdgeInsets.zero);
    Widget w = CustomPaint(
      painter: _BoxPainter(radius, color, layers, border, bw, insets, cache ? MediaQuery.devicePixelRatioOf(context) : 0),
      child: pad == null ? child : Padding(padding: pad, child: child),
    );
    if (blur > 0) {
      // While the tabs slide or scroll the live blur pauses; glass made like the frost shows the frost instead.
      final scope = FrostScope.maybeOf(context);
      final frost = scope?.frost;
      if (scope != null) {
        // Other blurred boxes (the near-opaque due card) just show the still, already soft background.
        final fill = _FrostFill(frost: frost?.blur == blur && frost?.sat == sat ? frost : null, ticks: scope.ticks);
        w = Stack(fit: StackFit.passthrough, children: [Positioned.fill(child: fill), w]);
      }
      final f = backdrop(blur, sat);
      w = grouped && BackdropGroup.of(context) != null
          ? BackdropFilter.grouped(filter: f, enabled: frost == null, child: w)
          : BackdropFilter(filter: f, enabled: frost == null, child: w);
    }
    if (blur > 0 || clip) w = ClipRRect(clipper: _Clip(radius), child: w);
    if (shadows.isNotEmpty) w = CustomPaint(painter: _ShadowPainter(radius, shadows, cache), child: w);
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
  const _BoxPainter(this.radius, this.color, this.layers, this.border, this.bw, this.insets, this.dpr);
  final double radius;
  final Color? color;
  final List<Gradient> layers;
  final Color? border;
  final double bw; // border width, 0 without border
  final List<BoxShadow> insets;
  final double dpr; // 0: draw blurred insets live instead of from the cache

  /// Blurred inset shadows drawn once at device resolution: live, each one is an offscreen pass every frame.
  static final _insetImages = <(Size, double, double, double, BoxShadow), ui.Image>{};

  void _inset(Canvas canvas, Rect rect, RRect inner, BoxShadow s) {
    final hole = _rr(inner.outerRect.deflate(s.spreadRadius).shift(s.offset), inner.tlRadiusX - s.spreadRadius);
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect.inflate(s.blurRadius * 2 + s.offset.distance + 2))
      ..addRRect(hole);
    final p = Paint()..color = s.color;
    if (s.blurRadius > 0) p.maskFilter = MaskFilter.blur(BlurStyle.normal, s.blurRadius / 2);
    canvas.save();
    canvas.clipRRect(inner);
    canvas.drawPath(path, p);
    canvas.restore();
  }

  ui.Image _insetImage(Rect rect, RRect inner, BoxShadow s) {
    final key = (rect.size, radius, bw, dpr, s); // values, not toString: release builds shorten that
    var img = _insetImages[key];
    if (img == null) {
      if (_insetImages.length >= 64) {
        for (final i in _insetImages.values) {
          i.dispose();
        }
        _insetImages.clear();
      }
      final rec = ui.PictureRecorder();
      _inset(Canvas(rec)..scale(dpr), rect, inner, s);
      final pic = rec.endRecording();
      _insetImages[key] = img = pic.toImageSync((rect.width * dpr).ceil(), (rect.height * dpr).ceil());
      pic.dispose();
    }
    return img;
  }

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
      for (final s in insets.reversed) {
        if (s.blurRadius > 0 && dpr > 0) {
          final img = _insetImage(rect, inner, s);
          canvas.drawImageRect(img, Offset.zero & Size(img.width.toDouble(), img.height.toDouble()),
              Rect.fromLTWH(0, 0, img.width / dpr, img.height / dpr), Paint()..filterQuality = FilterQuality.low);
        } else {
          _inset(canvas, rect, inner, s);
        }
      }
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
  const _ShadowPainter(this.radius, this.shadows, this.cache);
  final double radius;
  final List<BoxShadow> shadows;
  final bool cache;

  /// Each soft shadow drawn once, at logical resolution (it is blurred, so scaling it up shows nothing): live, it is a
  /// path clip and a blur on every frame of a scroll.
  static final _images = <(Size, double, BoxShadow), ui.Image>{};

  void _draw(Canvas canvas, Size size, BoxShadow s) {
    final rect = Offset.zero & size;
    final r = math.min(radius, rect.shortestSide / 2);
    final shape = _rr(rect.inflate(s.spreadRadius).shift(s.offset), r > 0 ? r + s.spreadRadius : 0);
    if (shape == RRect.zero) return;
    final p = Paint()..color = s.color;
    if (s.blurRadius > 0) p.maskFilter = MaskFilter.blur(BlurStyle.normal, s.blurRadius / 2);
    canvas.save();
    canvas.clipPath(Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect.inflate(200))
      ..addRRect(_rr(rect, radius)));
    canvas.drawRRect(shape, p);
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in shadows.reversed) {
      if (!cache || s.blurRadius == 0 || size.isEmpty) {
        _draw(canvas, size, s);
        continue;
      }
      final m = (s.blurRadius + s.offset.distance + math.max(0.0, s.spreadRadius) + 2).ceilToDouble(); // its reach
      final key = (size, radius, s);
      var img = _images[key];
      if (img == null) {
        if (_images.length >= 64) {
          for (final i in _images.values) {
            i.dispose();
          }
          _images.clear();
        }
        final rec = ui.PictureRecorder();
        _draw(Canvas(rec)..translate(m, m), size, s);
        final pic = rec.endRecording();
        _images[key] = img = pic.toImageSync((size.width + 2 * m).ceil(), (size.height + 2 * m).ceil());
        pic.dispose();
      }
      canvas.drawImage(img, Offset(-m, -m), Paint()..filterQuality = FilterQuality.low);
    }
  }

  @override
  bool shouldRepaint(_ShadowPainter old) => true;
}

/// `.glass,.card,.field,.seg` background.
List<Gradient> glassLayers(AppTokens c) => [
      CssRadial(Offset.zero, [(c.glassHi, 0), (null, .52)], rx: 1.2, ry: 1),
      CssLinear(150, [(c.glassTop, 0), (c.glassBottom, 1)]),
    ];

List<BoxShadow> glassInsets(AppTokens c) => [sh(0, 1, 0, 0, c.glassHi), sh(0, -1, 0, 0, c.glassLo)];
List<BoxShadow> glassShadows(AppTokens c) => [sh(0, 14, 30, -16, c.glassShadow)];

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
    final c = context.tokens;
    return CssBox(
      radius: radius,
      layers: layers ?? glassLayers(c),
      border: border ?? c.glassBorder,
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

/// A still copy of the background as the glass blur shows it (blurred, saturated), made when the
/// tabs start to slide: the background holds still meanwhile, so it matches the live blur.
class Frost {
  const Frost(this.image, this.origin, this.blur, this.sat);
  final ui.Image image; // at logical pixels
  final Offset origin; // where the image's top left is on screen
  final double blur, sat; // the backdrop it stands in for
}

/// Gives the boxes inside the tabs the [frost] while they slide; [ticks] fires as the page moves.
class FrostScope extends InheritedWidget {
  const FrostScope({super.key, required this.frost, required this.ticks, required super.child});
  final Frost? frost;
  final Listenable ticks;

  static FrostScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<FrostScope>();

  @override
  bool updateShouldNotify(FrostScope old) => old.frost != frost || old.ticks != ticks;
}

/// The part of the frost behind a box. Its own layer, so following the page as it slides
/// repaints only this, not the box's content.
class _FrostFill extends LeafRenderObjectWidget {
  const _FrostFill({required this.frost, required this.ticks});
  final Frost? frost;
  final Listenable ticks;

  @override
  _RenderFrost createRenderObject(BuildContext context) => _RenderFrost(frost, ticks);

  @override
  void updateRenderObject(BuildContext context, _RenderFrost r) => r.set(frost, ticks);
}

class _RenderFrost extends RenderBox {
  _RenderFrost(this._frost, this._ticks);
  Frost? _frost;
  Listenable _ticks;

  @override
  bool get isRepaintBoundary => true;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  void set(Frost? frost, Listenable ticks) {
    if (frost == _frost && ticks == _ticks) return;
    if (attached && _frost != null) _ticks.removeListener(markNeedsPaint);
    _frost = frost;
    _ticks = ticks;
    if (attached && _frost != null) _ticks.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    if (_frost != null) _ticks.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    if (_frost != null) _ticks.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final f = _frost;
    if (f == null) return;
    final at = localToGlobal(Offset.zero) - f.origin;
    if (!at.isFinite) return; // a kept-alive tab gone past the pager's edge has a zero transform: nothing on screen
    context.canvas.drawImageRect(f.image, at & size, offset & size, Paint()..filterQuality = FilterQuality.low);
  }
}
