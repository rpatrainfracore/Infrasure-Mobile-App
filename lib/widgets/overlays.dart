import 'dart:math' as math;

import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../core/css.dart';
import '../core/styles.dart';
import 'bits.dart';
import 'box.dart';

/// `.toast` / `.toast.show`: glass pill, .35s cubic-bezier(.3,1.4,.5,1),
/// bottom 104px (40px on auth screens).
class ToastView extends StatelessWidget {
  const ToastView({super.key, required this.msg, required this.on, required this.auth});
  final String msg;
  final bool on, auth;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    const d = Duration(milliseconds: 350);
    return AnimatedPositioned(
      duration: d,
      curve: Ease.toast,
      left: 0,
      right: 0,
      bottom: auth ? 40 : 104,
      child: IgnorePointer(
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: on ? 1 : 0),
            duration: d,
            curve: Ease.toast,
            builder: (context, t, child) => Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, 14 * (1 - t)),
                child: Transform.scale(scale: .9 + .1 * t, child: child),
              ),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .9),
              child: Semantics(
                liveRegion: true,
                child: CssBox(
                  radius: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
                  layers: [
                    CssLinear(150, [(c.glassTop, 0), (c.glassBottom, 1)]),
                  ],
                  border: c.glassBorder,
                  insets: [sh(0, 1, 0, 0, c.glassHi)],
                  shadows: [sh(0, 18, 34, -12, c.glassShadow)],
                  blur: 26,
                  sat: 1.8,
                  child: Text(
                    msg,
                    maxLines: 2, // large system text: wrap rather than cut
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: Txt.sub(c.ink, w: w600),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Spinning accent ring (loader + splash).
class Ring extends StatefulWidget {
  const Ring({super.key, this.size = 40, this.stroke = 3.5, this.color});
  final double size, stroke;
  final Color? color; // one colour for the whole ring (white on the splash), else the accent sweep
  @override
  State<Ring> createState() => _RingState();
}

class _RingState extends State<Ring> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Semantics(
      label: 'Loading',
      child: RotationTransition(
        turns: _c,
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _RingPainter(widget.color ?? c.accent, widget.color ?? c.accentLight, widget.color ?? c.muted, widget.stroke),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.accent, this.mid, this.track, this.stroke);
  final Color accent, mid, track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(stroke / 2);
    canvas.drawArc(
      r,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track.withValues(alpha: .18),
    );
    canvas.drawArc(
      r,
      0,
      math.pi * 1.5,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(colors: [accent.withValues(alpha: 0), mid, accent], stops: const [0, .55, .75]).createShader(r),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.accent != accent || old.track != track;
}

/// The brand's logo inside the spinning ring (all [white] on the splash).
class BrandLoader extends StatelessWidget {
  const BrandLoader({super.key, required this.size, this.stroke = 3, this.white = false});
  final double size, stroke;
  final bool white;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: Stack(alignment: Alignment.center, children: [
          Ring(size: size, stroke: stroke, color: white ? context.tokens.shine : null),
          BrandLogo(height: size * .46, white: white),
        ]),
      );
}

/// Small glass loading card over a tap-blocking scrim.
class LoaderOverlay extends StatelessWidget {
  const LoaderOverlay({super.key, required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return IgnorePointer(
      ignoring: !on,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: on ? 1 : 0),
        duration: const Duration(milliseconds: 350),
        curve: Ease.toast,
        builder: (context, t, child) => t <= 0.001
            ? const SizedBox.expand()
            : Opacity(
                opacity: t.clamp(0.0, 1.0),
                child: ColoredBox(
                  color: c.loaderScrim,
                  child: Center(
                    child: Transform.scale(scale: .9 + .1 * t, child: child),
                  ),
                ),
              ),
        child: CssBox(
          radius: 30,
          width: 96,
          height: 96,
          layers: glassLayers(c),
          border: c.glassBorder,
          insets: glassInsets(c),
          shadows: [sh(0, 18, 34, -12, c.glassShadow)],
          blur: 26,
          sat: 1.8,
          child: const Center(child: BrandLoader(size: 52)),
        ),
      ),
    );
  }
}

/// Full-screen brand splash (splash_full.png, cover) with a white ring under the tagline.
/// It takes over from the native splash once the image is decoded, then fades out.
class SplashOverlay extends StatefulWidget {
  const SplashOverlay({super.key, required this.on});
  final bool on;
  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<SplashOverlay> {
  static const _img = AssetImage('assets/branding/splash_full.png');
  bool _asked = false, _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    // precacheImage completes on errors too, so the native splash is always removed.
    precacheImage(_img, context).then((_) {
      FlutterNativeSplash.remove();
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !widget.on,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 1, end: widget.on ? 1 : 0),
        duration: const Duration(milliseconds: 450),
        curve: Ease.css,
        builder: (context, t, child) => t <= 0.001 ? const SizedBox.shrink() : Opacity(opacity: t, child: child),
        child: ColoredBox(
          color: context.tokens.splashBg,
          child: AnimatedOpacity(
            opacity: _ready ? 1 : 0,
            duration: const Duration(milliseconds: 300),
            child: LayoutBuilder(
              builder: (context, box) {
                // splash_full.png is 1080x1920, centred by BoxFit.cover; the tagline's last row is y=1357.
                final k = math.max(box.maxWidth / 1080, box.maxHeight / 1920);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    const Image(image: _img, fit: BoxFit.cover),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: box.maxHeight / 2 + (1357 - 960) * k + 18,
                      child: const Center(child: BrandLoader(size: 40, stroke: 2.5, white: true)),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
