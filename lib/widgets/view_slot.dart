import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../core/css.dart';

/// `.view` / `.view.active`: opacity .3s ease, transform .35s
/// cubic-bezier(.2,.9,.3,1) from translateY(10px) scale(.99), blur(6px) .3s.
/// Hidden views stay mounted (like DOM sections) so their state persists.
class ViewSlot extends StatefulWidget {
  const ViewSlot({super.key, required this.active, required this.child});
  final bool active;
  final Widget child;
  @override
  State<ViewSlot> createState() => _ViewSlotState();
}

class _ViewSlotState extends State<ViewSlot> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 350), value: widget.active ? 1 : 0);
  // Reverse curves are flipped so leaving runs the same timing as CSS.
  late final _fade = CurvedAnimation(
    parent: _c,
    curve: const Interval(0, 300 / 350, curve: Ease.css),
    reverseCurve: const Interval(50 / 350, 1, curve: FlippedCurve(Ease.css)),
  );
  late final _move = CurvedAnimation(parent: _c, curve: Ease.view, reverseCurve: const FlippedCurve(Ease.view));

  @override
  void didUpdateWidget(ViewSlot old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) widget.active ? _c.forward() : _c.reverse();
  }

  @override
  void dispose() {
    _fade.dispose();
    _move.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: RepaintBoundary(child: widget.child),
      builder: (context, child) {
        final hidden = _c.isDismissed;
        final o = _fade.value.clamp(0.0, 1.0);
        final m = _move.value;
        final blur = (1 - o) * 6;
        return Offstage(
          offstage: hidden,
          child: TickerMode(
            enabled: !hidden,
            child: IgnorePointer(
              ignoring: !widget.active,
              child: Transform.translate(
                offset: Offset(0, 10 * (1 - m)),
                child: Transform.scale(
                  scale: .99 + .01 * m,
                  child: Opacity(
                    opacity: o,
                    child: ImageFiltered(
                      enabled: blur > .05,
                      imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
