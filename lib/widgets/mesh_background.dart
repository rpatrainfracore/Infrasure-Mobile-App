import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../theme/brand.dart';
import '../theme/tokens.dart';
import '../core/css.dart';
import 'box.dart';

/// `.app:before` / `.app:after`: blurred radial blobs, inset -25%, drifting
/// with `translate(4%,3%) scale(1.08) rotate(3deg)` (24s alternate / 31s
/// alternate-reverse at .8 opacity).
///
/// Each blurred layer is drawn once into an image, so the drift only moves two images.
class MeshBackground extends StatefulWidget {
  const MeshBackground({super.key, required this.pause, required this.frost});

  /// True while the tabs slide: the drift holds still, then carries on the way it was going.
  final ValueListenable<bool> pause;

  /// Set to the still glass backdrop while paused, null otherwise.
  final ValueNotifier<Frost?> frost;

  @override
  State<MeshBackground> createState() => _MeshBackgroundState();
}

class _MeshBackgroundState extends State<MeshBackground> with TickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(seconds: 24))..repeat(reverse: true);
  late final _b = AnimationController(vsync: this, duration: const Duration(seconds: 31))..repeat(reverse: true);
  ui.Image? _before, _after;
  (Size, AppTokens)? _baked;

  /// A new brand or mode fades the old blobs out over the new ones.
  late final _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 400), value: 1)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && _oldBefore != null) setState(_dropOld);
    });
  ui.Image? _oldBefore, _oldAfter;

  void _dropOld() {
    _oldBefore?.dispose();
    _oldAfter?.dispose();
    _oldBefore = _oldAfter = null;
  }

  @override
  void initState() {
    super.initState();
    widget.pause.addListener(_hold);
  }

  @override
  void didUpdateWidget(MeshBackground old) {
    super.didUpdateWidget(old);
    if (old.pause != widget.pause) {
      old.pause.removeListener(_hold);
      widget.pause.addListener(_hold);
    }
  }

  void _hold() {
    final old = widget.frost.value;
    widget.frost.value = widget.pause.value && _baked != null ? _frost() : null;
    old?.image.dispose(); // frames already drawn keep their own reference
    for (final c in [_a, _b]) {
      if (widget.pause.value) {
        c.stop(); // keeps its status, so we know which way it was going
      } else if (!c.isAnimating) {
        // repeat() always sets off forwards: finish a backward leg first.
        c.status == AnimationStatus.reverse ? c.reverse().then((_) => c.repeat(reverse: true)) : c.repeat(reverse: true);
      }
    }
  }

  /// The glass backdrop (`blur(26px) saturate(1.8)`) of the background as it stands now.
  Frost _frost() {
    final box = context.findRenderObject()! as RenderBox;
    final (art, c) = _baked!;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)..saveLayer(Offset.zero & box.size, Paint()..imageFilter = backdrop(26, 1.8));
    canvas.drawColor(c.base, BlendMode.src); // the Scaffold colour under the blobs
    for (final (ctl, img, rev) in [(_a, _before!, false), (_b, _after!, true)]) {
      final m = _drift(ctl, art, rev);
      canvas
        ..save()
        ..translate(-box.size.width * .25 + art.width / 2, -box.size.height * .25 + art.height / 2)
        ..transform(m.storage)
        ..translate(-art.width / 2, -art.height / 2)
        ..drawImageRect(img, Offset.zero & Size(img.width.toDouble(), img.height.toDouble()), Offset.zero & art, Paint()..filterQuality = FilterQuality.low)
        ..restore();
    }
    canvas.restore();
    final pic = rec.endRecording();
    final img = pic.toImageSync(box.size.width.ceil(), box.size.height.ceil());
    pic.dispose();
    return Frost(img, box.localToGlobal(Offset.zero), 26, 1.8);
  }

  /// `translate(4%,3%) scale(1.08) rotate(3deg)` at the controller's eased progress, about the centre.
  static Matrix4 _drift(AnimationController ctl, Size art, bool reversed) {
    final t = Ease.inOut.transform(reversed ? 1 - ctl.value : ctl.value);
    return Matrix4.identity()
      ..translateByDouble(.04 * art.width * t, .03 * art.height * t, 0, 1)
      ..scaleByDouble(1 + .08 * t, 1 + .08 * t, 1, 1)
      ..rotateZ(3 * math.pi / 180 * t);
  }

  @override
  void dispose() {
    widget.pause.removeListener(_hold);
    widget.frost.value?.image.dispose();
    _dropOld();
    _fade.dispose();
    _before?.dispose();
    _after?.dispose();
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  /// One blurred layer (`filter: blur(60px)`, sigma 30) at logical resolution: it is smooth, so scaling it up shows nothing.
  static ui.Image _bake(List<Gradient> layers, Size size, double opacity) {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)
      ..saveLayer(null, Paint()
        ..color = Color.fromRGBO(0, 0, 0, opacity)
        ..imageFilter = ui.ImageFilter.blur(sigmaX: 30, sigmaY: 30));
    final r = Offset.zero & size;
    for (final g in layers.reversed) {
      canvas.drawRect(r, Paint()..shader = g.createShader(r));
    }
    canvas.restore();
    final pic = rec.endRecording();
    final img = pic.toImageSync(size.width.ceil(), size.height.ceil());
    pic.dispose();
    return img;
  }

  @override
  Widget build(BuildContext context) {
    // The brand's settled tokens, not the theme's in-between ones: the blobs bake once per brand and mode.
    final c = BrandScope.of(context).tokens(MediaQuery.platformBrightnessOf(context));
    return RepaintBoundary(
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight, art = Size(w * 1.5, h * 1.5);
        if (_baked != (art, c)) {
          final restyle = _baked != null && _baked!.$1 == art;
          _dropOld();
          if (restyle) {
            _oldBefore = _before;
            _oldAfter = _after;
          } else {
            _before?.dispose();
            _after?.dispose();
          }
          _before = _bake([
            CssRadial(const Offset(.82, .14), [(c.blob1, 0), (null, .7)], rx: .34, ry: .22),
            CssRadial(const Offset(.12, .50), [(c.blob2, 0), (null, .7)], rx: .36, ry: .26),
            CssRadial(const Offset(.85, .88), [(c.blob3, 0), (null, .7)], rx: .34, ry: .24),
          ], art, 1);
          _after = _bake([
            CssRadial(const Offset(.14, .08), [(c.blob4, 0), (null, .7)], rx: .26, ry: .18),
            CssRadial(const Offset(.60, .60), [(c.blob1, 0), (null, .72)], rx: .22, ry: .16),
          ], art, .8);
          _baked = (art, c);
          if (restyle) _fade.forward(from: 0);
        }
        Widget layer(AnimationController ctl, ui.Image img, {bool reversed = false}) => Positioned(
              left: -w * .25,
              top: -h * .25,
              width: art.width,
              height: art.height,
              child: AnimatedBuilder(
                animation: ctl,
                child: RawImage(image: img, width: art.width, height: art.height, fit: BoxFit.fill, filterQuality: FilterQuality.low),
                builder: (context, child) => Transform(alignment: Alignment.center, transform: _drift(ctl, art, reversed), child: child),
              ),
            );

        return ClipRect(
          child: Stack(children: [
            Positioned.fill(child: FadeTransition(opacity: _fade, child: Stack(children: [layer(_a, _before!), layer(_b, _after!, reversed: true)]))),
            if (_oldBefore != null)
              Positioned.fill(
                child: FadeTransition(
                  opacity: ReverseAnimation(_fade),
                  child: Stack(children: [layer(_a, _oldBefore!), layer(_b, _oldAfter!, reversed: true)]),
                ),
              ),
          ]),
        );
      }),
    );
  }
}
