import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../core/colors.dart';
import '../core/css.dart';

/// `.app:before` / `.app:after`: blurred radial blobs, inset -25%, drifting
/// with `translate(4%,3%) scale(1.08) rotate(3deg)` (24s alternate / 31s
/// alternate-reverse at .8 opacity).
class MeshBackground extends StatefulWidget {
  const MeshBackground({super.key});
  @override
  State<MeshBackground> createState() => _MeshBackgroundState();
}

class _MeshBackgroundState extends State<MeshBackground> with TickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(seconds: 24))..repeat(reverse: true);
  late final _b = AnimationController(vsync: this, duration: const Duration(seconds: 31))..repeat(reverse: true);

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final before = [
      CssRadial(const Offset(.82, .14), [(c.b1, 0), (null, .7)], rx: .34, ry: .22),
      CssRadial(const Offset(.12, .50), [(c.b2, 0), (null, .7)], rx: .36, ry: .26),
      CssRadial(const Offset(.85, .88), [(c.b3, 0), (null, .7)], rx: .34, ry: .24),
    ];
    final after = [
      CssRadial(const Offset(.14, .08), [(c.b4, 0), (null, .7)], rx: .26, ry: .18),
      CssRadial(const Offset(.60, .60), [(c.b1, 0), (null, .72)], rx: .22, ry: .16),
    ];
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth, h = box.maxHeight;
      Widget layer(AnimationController ctl, List<Gradient> g, {bool reversed = false, double opacity = 1}) {
        Widget art = RepaintBoundary(child: CustomPaint(painter: _Blobs(g), size: Size(w * 1.5, h * 1.5)));
        art = ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 30, sigmaY: 30), child: art);
        if (opacity < 1) art = Opacity(opacity: opacity, child: art);
        return Positioned(
          left: -w * .25,
          top: -h * .25,
          width: w * 1.5,
          height: h * 1.5,
          child: AnimatedBuilder(
            animation: ctl,
            child: art,
            builder: (context, child) {
              final t = Ease.inOut.transform(reversed ? 1 - ctl.value : ctl.value);
              final m = Matrix4.identity()
                ..translateByDouble(.04 * w * 1.5 * t, .03 * h * 1.5 * t, 0, 1)
                ..scaleByDouble(1 + .08 * t, 1 + .08 * t, 1, 1)
                ..rotateZ(3 * math.pi / 180 * t);
              return Transform(alignment: Alignment.center, transform: m, child: child);
            },
          ),
        );
      }

      return ClipRect(
        child: Stack(children: [
          layer(_a, before),
          layer(_b, after, reversed: true, opacity: .8),
        ]),
      );
    });
  }
}

class _Blobs extends CustomPainter {
  const _Blobs(this.layers);
  final List<Gradient> layers;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    for (final g in layers.reversed) {
      canvas.drawRect(r, Paint()..shader = g.createShader(r));
    }
  }

  @override
  bool shouldRepaint(_Blobs old) => old.layers.first.colors.first != layers.first.colors.first;
}
