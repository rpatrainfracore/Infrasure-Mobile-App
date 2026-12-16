import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/css.dart';

/// What a tap feels like: a card or row gives a light bump, a button a click.
enum Haptic { light, click }

/// Anything tappable: it sinks a little under the finger (`:active{transform:scale(..)}`) and the tap is felt.
/// Without an [onTap] it does neither.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.scale = .98,
    this.ms = 250,
    this.curve = Ease.spring,
    this.enabled = true,
    this.label,
    this.button = true,
    this.haptic = Haptic.light,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final int ms; // coming back up
  final Curve curve;
  final bool enabled;
  final String? label; // aria-label
  final bool button; // false for plain `.item` divs
  final Haptic haptic;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _down;
  bool _held = false;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 80), reverseDuration: Duration(milliseconds: widget.ms));
    _down = CurvedAnimation(parent: _c, curve: Curves.easeOut, reverseCurve: widget.curve.flipped);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _press() {
    _held = true;
    if (!MediaQuery.disableAnimationsOf(context)) _c.forward();
  }

  /// A quick tap (in a list, down and up arrive together) still sinks all the way before coming back.
  void _release() {
    _held = false;
    _c.forward().then((_) {
      if (mounted && !_held) _c.reverse();
    });
  }

  void _cancel() {
    _held = false;
    _c.reverse();
  }

  void _tap() {
    widget.haptic == Haptic.click ? HapticFeedback.selectionClick() : HapticFeedback.lightImpact();
    widget.onTap!();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.enabled && widget.onTap != null;
    return Semantics(
      button: widget.button,
      enabled: widget.enabled,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: on ? (_) => _press() : null,
        onTapUp: on && !MediaQuery.disableAnimationsOf(context) ? (_) => _release() : null,
        onTapCancel: on ? _cancel : null,
        onTap: on ? _tap : null,
        child: AnimatedBuilder(
          animation: _down,
          builder: (context, child) => Transform.scale(scale: 1 - (1 - widget.scale) * _down.value, child: child),
          child: widget.child,
        ),
      ),
    );
  }
}
