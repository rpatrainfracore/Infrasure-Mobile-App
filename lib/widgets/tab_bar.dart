import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import '../core/css.dart';
import '../core/styles.dart';
import 'app_icon.dart';
import 'box.dart';

const tabItems = [
  ('home', 'home', 'Home'),
  ('community', 'community', 'Community'),
  ('notifications', 'bell', 'Alerts'),
  ('profile', 'user', 'Profile'),
  ('settings', 'set', 'Settings'),
];

/// One CSS transition: re-targets from its current value, like the browser.
class _Tr {
  _Tr(this.ms, this.curve, double v)
      : from = v,
        to = v;
  final double ms;
  final Curve curve;
  double from, to, start = -1e9;

  double at(double now) => from + (to - from) * curve.transform(((now - start) / ms).clamp(0.0, 1.0));
  bool busy(double now) => now - start < ms;
  void go(double target, double now, {bool snap = false}) {
    if (snap) {
      from = to = target;
      start = -1e9;
    } else if (target != to) {
      from = at(now);
      to = target;
      start = now;
    }
  }
}

class _TabAnim {
  _TabAnim(double v)
      : grow = _Tr(300, Ease.tabGrow, v), // flex-grow 1 -> 2.3
        label = _Tr(280, Ease.label, v), // max-width 0 -> 70px
        fade = _Tr(250, Ease.css, v),
        slide = _Tr(280, Ease.css, v),
        color = _Tr(250, Ease.css, v);
  final _Tr grow, label, fade, slide, color;
  List<_Tr> get all => [grow, label, fade, slide, color];
}

/// `.tabbar` with the liquid `.drop` that follows the active tab and squishes.
class GlassTabBar extends StatefulWidget {
  const GlassTabBar({super.key, required this.active, required this.swipe, required this.pages, required this.visible, required this.squish, required this.badge, required this.onTap});
  final String active;
  final ValueListenable<String?> swipe; // during a finger swipe, the tab to show as active already
  final PageController pages; // the tabs' pager: the drop follows its offset live
  final bool visible; // false = display:none (auth screens)
  final int squish; // bump to replay the squish keyframes
  final bool badge;
  final ValueChanged<String> onTap;

  @override
  State<GlassTabBar> createState() => _GlassTabBarState();
}

class _GlassTabBarState extends State<GlassTabBar> with SingleTickerProviderStateMixin {
  late String _shown = _target;
  late final List<_TabAnim> _tabs = [for (final t in tabItems) _TabAnim(t.$1 == _shown ? 1 : 0)];
  late final Ticker _ticker = createTicker(_tick);
  double _now = 0, _squishAt = -1e9;
  String? _pressed;

  void _tick(Duration d) {
    setState(() => _now = d.inMicroseconds / 1000);
    final busy = _now - _squishAt < 600 || _tabs.any((t) => t.all.any((x) => x.busy(_now)));
    if (!busy) _ticker.stop();
  }

  String get _target => widget.swipe.value ?? widget.active;

  @override
  void initState() {
    super.initState();
    widget.swipe.addListener(_swiped);
    _ticker.start();
  }

  void _show(bool snap) {
    _shown = _target;
    for (var i = 0; i < tabItems.length; i++) {
      final on = tabItems[i].$1 == _shown ? 1.0 : 0.0;
      for (final x in _tabs[i].all) {
        x.go(on, _now, snap: snap);
      }
    }
  }

  void _swiped() {
    if (!widget.visible || _target == _shown) return;
    setState(() => _show(false));
    _wake();
  }

  @override
  void didUpdateWidget(GlassTabBar old) {
    super.didUpdateWidget(old);
    if (old.swipe != widget.swipe) {
      old.swipe.removeListener(_swiped);
      widget.swipe.addListener(_swiped);
    }
    // Transitions never run while (or right after being) display:none.
    final snap = !widget.visible || !old.visible;
    if (_target != _shown || snap) _show(snap);
    if (widget.visible && old.squish != widget.squish) _squishAt = _now;
    _wake();
  }

  void _wake() {
    if (!_ticker.isActive) {
      // Ticker time restarts at 0, so rebase every running clock.
      final shift = _now;
      _now = 0;
      _squishAt -= shift;
      for (final t in _tabs) {
        for (final x in t.all) {
          x.start -= shift;
        }
      }
      _ticker.start();
    }
  }

  @override
  void dispose() {
    widget.swipe.removeListener(_swiped);
    _ticker.dispose();
    super.dispose();
  }

  /// @keyframes squish, each segment eased by cubic-bezier(.3,1.4,.5,1).
  (double, double) _squish() {
    final p = (_now - _squishAt) / 600;
    if (p >= 1 || p < 0) return (1, 1);
    const k = [(0.0, 1.0, 1.0), (.3, 1.1, .9), (.65, .97, 1.05), (1.0, 1.0, 1.0)];
    for (var i = 0; i < 3; i++) {
      final (a, ax, ay) = k[i];
      final (b, bx, by) = k[i + 1];
      if (p <= b) {
        final e = Ease.toast.transform((p - a) / (b - a));
        return (ax + (bx - ax) * e, ay + (by - ay) * e);
      }
    }
    return (1, 1);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) return const SizedBox.shrink();
    final c = context.tokens;
    return CssBox(
      radius: 38,
      height: 70,
      layers: [CssLinear(160, [(c.glassTop, 0), (c.glassBottom, 1)])],
      border: c.glassBorder,
      blur: 30,
      sat: 2,
      insets: [sh(0, 1, 0, 0, c.glassHi), sh(0, -8, 16, 0, c.tabInsetLo)],
      shadows: [sh(0, 22, 40, -14, c.glassShadow), sh(0, 2, 6, 0, c.tabShadow)],
      child: ListenableBuilder(listenable: widget.pages, builder: (context, _) => LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth - 14; // padding 7px
        final grows = [for (final t in _tabs) 1 + 1.3 * t.grow.at(_now)];
        final sum = grows.fold<double>(0, (a, b) => a + b);
        final kids = <Widget>[];
        final rects = <Rect>[];
        var x = 7.0;
        for (var i = 0; i < tabItems.length; i++) {
          final tw = w * grows[i] / sum;
          rects.add(Rect.fromLTWH(x, 7, tw, box.maxHeight - 14));
          kids.add(Positioned(left: x, top: 7, width: tw, bottom: 7, child: _tab(i, c)));
          x += tw;
        }
        // The drop sits on the active tab, or between the two tabs a swipe (or a tap's slide) is crossing.
        final ai = tabItems.indexWhere((t) => t.$1 == widget.active);
        final p = ((widget.pages.hasClients ? widget.pages.page : null) ?? ai.toDouble()).clamp(0.0, tabItems.length - 1.0);
        final drop = ai < 0 ? null : Rect.lerp(rects[p.floor()], rects[p.ceil()], p - p.floor());
        final (sx, sy) = _squish();
        return Stack(children: [
          if (drop != null)
            Positioned.fromRect(
              rect: drop,
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.diagonal3Values(sx, sy, 1),
                child: CssBox(
                  radius: 32,
                  cache: false, // its width changes every frame while it moves
                  // Neutral frosted glass: white in light mode, faint light-on-dark in dark mode.
                  layers: [
                    CssRadial(const Offset(.24, .18), [(c.glassHi, 0), (c.glassHi, .09), (null, .46)], rx: .6, ry: .55),
                    CssLinear(170, [(c.dropTop, 0), (c.dropBottom, 1)]),
                  ],
                  border: c.dropBorder,
                  insets: [sh(0, 2, 3, 0, c.dropInsetHi), sh(0, -7, 12, 0, c.dropInsetLo)],
                  shadows: [sh(0, 8, 18, -8, c.dropShadow)],
                ),
              ),
            ),
          ...kids,
        ]);
      })),
    );
  }

  Widget _tab(int i, AppTokens c) {
    final (id, icon, label) = tabItems[i];
    final a = _tabs[i];
    final col = Color.lerp(c.muted, c.primaryInk, a.color.at(_now).clamp(0.0, 1.0))!;
    Widget ic = AnimatedScale(
      scale: _pressed == id ? .88 : 1,
      duration: const Duration(milliseconds: 200),
      curve: Ease.css,
      child: AppIcon(icon, color: col),
    );
    if (id == 'notifications') {
      ic = Stack(clipBehavior: Clip.none, children: [
        ic,
        if (widget.badge)
          Positioned(
            top: -2,
            right: -3,
            child: CssBox(
              radius: 999,
              width: 9,
              height: 9,
              layers: [CssRadial(const Offset(.3, .3), [(c.accentLight, 0), (c.accent, 1)])],
              shadows: [sh(0, 0, 0, 2, c.badgeRing)],
            ),
          ),
      ]);
    }
    return Semantics(
      button: true,
      selected: id == _shown,
      label: label,
      excludeSemantics: true,
      child: Listener(
        onPointerDown: (_) => setState(() => _pressed = id),
        onPointerUp: (_) => setState(() => _pressed = null),
        onPointerCancel: (_) => setState(() => _pressed = null),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onTap(id),
          child: Center(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              ic,
              const SizedBox(width: 7),
              // The room left after the icon: a long label ("Community") or big system text shrinks to fit.
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: math.max(0, MediaQuery.textScalerOf(context).scale(84) * a.label.at(_now))),
                  child: Opacity(
                    opacity: a.fade.at(_now).clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: Offset(-6 * (1 - a.slide.at(_now)), 0),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(label, maxLines: 1, softWrap: false, style: Txt.sub(col, w: w700)),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
