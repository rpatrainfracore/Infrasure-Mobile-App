import 'dart:math' as math;

import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../core/styles.dart';
import '../theme/brand.dart';
import '../theme/tokens.dart';
import 'bits.dart';

/// The in-app splash. Its first frame is the native splash (same colour, same white logo in Android's 288dp icon
/// box), so the hand-over never flashes; then it turns into the brand's gradient with its logo, name and a progress
/// line. It stays while startup runs ([on]) and fades out after.
class SplashOverlay extends StatefulWidget {
  const SplashOverlay({super.key, required this.on});
  final bool on;
  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<SplashOverlay> {
  static const _native = AssetImage('assets/branding/splash_logo_white.png');
  bool _asked = false, _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    // The native splash stays until both logos can paint; precacheImage completes on errors too, so it always goes.
    Future.wait([precacheImage(_native, context), precacheImage(AssetImage(BrandScope.of(context).brand.logoAsset), context)]).then((_) {
      FlutterNativeSplash.remove();
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        ignoring: !widget.on,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 1, end: widget.on ? 1 : 0),
          // "Remove animations": the splash just goes, no fade.
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 450),
          curve: Curves.easeOut,
          // Faded out, the art leaves the tree, and its animations stop with it.
          builder: (context, t, child) => t <= 0.001 ? const SizedBox.shrink() : Opacity(opacity: t, child: child),
          // Above the Scaffold: give its text the theme's font and style, not the bare fallback.
          child: Material(type: MaterialType.transparency, child: _SplashArt(ready: _ready)),
        ),
      );
}

class _SplashArt extends StatefulWidget {
  const _SplashArt({required this.ready});
  final bool ready;
  @override
  State<_SplashArt> createState() => _SplashArtState();
}

class _SplashArtState extends State<_SplashArt> with TickerProviderStateMixin {
  static const _introMs = 900.0;
  late final _intro = AnimationController(vsync: this, duration: Duration(milliseconds: _introMs.round()));
  late final _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  late final Future<String> _version = PackageInfo.fromPlatform().then((p) => 'v${p.version}', onError: (_) => '');
  bool _calm = false; // the system's "remove animations" setting

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _calm = MediaQuery.disableAnimationsOf(context);
    _start();
  }

  @override
  void didUpdateWidget(_SplashArt old) {
    super.didUpdateWidget(old);
    _start();
  }

  void _start() {
    if (!widget.ready) return;
    if (_calm) {
      _intro.value = 1;
      _loop.stop();
    } else {
      if (_intro.isDismissed) _intro.forward();
      if (!_loop.isAnimating) _loop.repeat();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final b = BrandScope.of(context).brand;
    final society = b.name != infrasure.name; // a connected society's brand: its name, and "Powered by Infrasure"
    final white = c.shine;
    return LayoutBuilder(
      builder: (context, box) => AnimatedBuilder(
        animation: Listenable.merge([_intro, _loop]),
        builder: (context, _) {
          final ms = _intro.value * _introMs;
          double at(double from, double to, [Curve curve = Curves.easeOutCubic]) => curve.transform(((ms - from) / (to - from)).clamp(0.0, 1.0));
          // The native logo stays until the brand logo is half in: there is always a logo on screen.
          final bg = at(0, 380, Curves.easeInOut), native = 1 - at(160, 460, Curves.easeOut), logo = at(60, 660), name = at(300, 750), tag = at(380, 830), foot = at(450, 900);
          Widget rise(double t, Widget child) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 10 * (1 - t)), child: child));
          final mid = box.maxHeight / 2;
          return Stack(fit: StackFit.expand, children: [
            ColoredBox(color: c.splashBg),
            Opacity(
              opacity: bg,
              child: CustomPaint(painter: _Backdrop(c.splashTop, c.splashBottom, c.accentLight, white, _calm ? 0 : _loop.value)),
            ),
            Center(child: Opacity(opacity: native, child: const Image(image: _SplashOverlayState._native, width: 288, height: 288))),
            Center(
              child: Opacity(
                opacity: logo,
                child: Transform.scale(
                  scale: .92 + .08 * logo,
                  child: Container(
                    width: 220,
                    height: 220,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(gradient: RadialGradient(colors: [white.withValues(alpha: .22), white.withValues(alpha: 0)])),
                    child: BrandLogo(height: 104, width: 104, onDark: true),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 24,
              right: 24,
              top: mid + 78,
              child: Column(children: [
                rise(
                  name,
                  Text(
                    society ? noOrphan(b.name) : 'infrasure',
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: Txt.display(white).copyWith(fontSize: society ? 26 : 34, letterSpacing: society ? -.5 : -.8),
                  ),
                ),
                const SizedBox(height: 10),
                rise(
                  tag,
                  society
                      ? Text('Powered by Infrasure', textAlign: TextAlign.center, style: Txt.sub(white.withValues(alpha: .8), w: w600))
                      : Text(
                          'BUILDING AND GATE MANAGEMENT SOFTWARE',
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: Txt.eyebrow(white.withValues(alpha: .8)).copyWith(fontSize: 10.5),
                        ),
                ),
              ]),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.paddingOf(context).bottom + 28,
              child: Opacity(
                opacity: foot,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  _Progress(t: _calm ? null : _loop.value, color: white),
                  const SizedBox(height: 16),
                  FutureBuilder(
                    future: _version,
                    builder: (context, v) => Text(v.data ?? '', style: Txt.sub(white.withValues(alpha: .6))),
                  ),
                ]),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

/// The brand gradient with two soft glows drifting on a loop ([t] 0..1).
class _Backdrop extends CustomPainter {
  const _Backdrop(this.top, this.bottom, this.glow, this.white, this.t);
  final Color top, bottom, glow, white;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(r, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [top, bottom]).createShader(r));
    final a = t * 2 * math.pi;
    for (final (x, y, color, alpha) in [(.22 + .06 * math.sin(a), .28 + .05 * math.cos(a), glow, .32), (.82 + .05 * math.cos(a), .74 + .06 * math.sin(a), white, .1)]) {
      final o = Offset(size.width * x, size.height * y);
      final rad = size.shortestSide * .75;
      canvas.drawCircle(o, rad, Paint()..shader = RadialGradient(colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: o, radius: rad)));
    }
  }

  @override
  bool shouldRepaint(_Backdrop old) => old.t != t || old.top != top || old.bottom != bottom;
}

/// A thin rounded progress line: a short segment sweeping across ([t] 0..1), or a still one when [t] is null.
class _Progress extends StatelessWidget {
  const _Progress({required this.t, required this.color});
  final double? t;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const w = 132.0, seg = .38;
    final x = t == null ? (1 - seg) / 2 : (t! * (1 + seg) - seg);
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: SizedBox(
        width: w,
        height: 3,
        child: Stack(children: [
          Positioned.fill(child: ColoredBox(color: color.withValues(alpha: .2))),
          Positioned(left: x * w, width: seg * w, top: 0, bottom: 0, child: DecoratedBox(decoration: BoxDecoration(color: color.withValues(alpha: .85), borderRadius: BorderRadius.circular(2)))),
        ]),
      ),
    );
  }
}
