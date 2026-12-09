import 'package:flutter/widgets.dart';

import '../core/css.dart';

/// A `<button>` with the stylesheet's `:active{transform:scale(..)}` effect.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.scale = .97,
    this.ms = 250,
    this.curve = Ease.spring,
    this.enabled = true,
    this.label,
    this.button = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final int ms;
  final Curve curve;
  final bool enabled;
  final String? label; // aria-label
  final bool button; // false for plain `.item` divs (they still get :active)

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.enabled;
    return Semantics(
      button: widget.button,
      enabled: on,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: on ? (_) => _set(true) : null,
        onTapUp: on ? (_) => _set(false) : null,
        onTapCancel: on ? () => _set(false) : null,
        onTap: on ? widget.onTap : null,
        child: AnimatedScale(
          scale: _down ? widget.scale : 1,
          duration: Duration(milliseconds: widget.ms),
          curve: widget.curve,
          child: widget.child,
        ),
      ),
    );
  }
}
