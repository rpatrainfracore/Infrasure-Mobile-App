import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/tokens.dart';
import '../core/css.dart';
import '../core/styles.dart';
import 'app_icon.dart';
import 'box.dart';
import 'pressable.dart';

/// `.btn`
class PrimaryBtn extends StatelessWidget {
  const PrimaryBtn(this.label, {super.key, this.onTap, this.disabled = false, this.height = 58});
  final String label;
  final VoidCallback? onTap;
  final bool disabled;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Pressable(
      onTap: onTap,
      haptic: Haptic.click,
      enabled: !disabled,
      ms: 200,
      child: AnimatedOpacity(
        opacity: disabled ? .55 : 1,
        duration: const Duration(milliseconds: 200),
        curve: Ease.css,
        child: CssBox(
          radius: height / 2,
          height: height,
          width: double.infinity,
          layers: [
            CssRadial(const Offset(.3, 0), [(c.btnShine, 0), (null, .6)], rx: .8, ry: .6),
            CssLinear(180, [(c.btnTop, 0), (c.btnBottom, 1)]),
          ],
          border: c.btnShine,
          shadows: disabled ? const [] : [sh(0, 16, 26, -12, c.btnBottom)],
          insets: disabled ? const [] : [sh(0, 1, 0, 0, c.btnInsetHi), sh(0, -6, 12, 0, c.btnInsetLo)],
          child: Center(child: Text(label, style: Txt.button(c.onPrimary))),
        ),
      ),
    );
  }
}

/// An on / off switch on glass (the row around it handles taps and says it is a toggle).
class GlassSwitch extends StatelessWidget {
  const GlassSwitch({super.key, required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final d = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200);
    return ExcludeSemantics(
      child: AnimatedContainer(
        duration: d,
        curve: Ease.css,
        width: 50,
        height: 30,
        padding: const EdgeInsets.all(3),
        alignment: on ? Alignment.centerRight : Alignment.centerLeft,
        // ON: a solid track in the control colour; OFF: a neutral grey one. The white thumb gets an outline when OFF,
        // so it still reads on the light grey.
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          color: on ? c.control : c.controlOff,
        ),
        child: AnimatedContainer(
          duration: d,
          curve: Ease.css,
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.shine,
            border: Border.all(color: on ? c.shine : c.muted.withValues(alpha: .6)),
            boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 4, offset: Offset(0, 1))],
          ),
        ),
      ),
    );
  }
}

/// `.link` — muted text with an optional bold accent part (`<b>`).
class LinkBtn extends StatelessWidget {
  const LinkBtn({super.key, this.plain = '', this.bold = '', this.onTap, this.top = 22, this.disabled = false, this.align = Alignment.center});
  final String plain, bold;
  final VoidCallback? onTap;
  final double top;
  final bool disabled;
  final Alignment align;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: Align(
        alignment: align,
        child: Semantics(
          button: true,
          enabled: !disabled,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: disabled || onTap == null
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    onTap!();
                  },
            child: Opacity(
              opacity: disabled ? .6 : 1,
              child: Text.rich(
                TextSpan(children: [
                  if (plain.isNotEmpty) TextSpan(text: plain),
                  if (bold.isNotEmpty) TextSpan(text: noOrphan(bold), style: TextStyle(color: c.accentInk, fontWeight: w700)),
                ]),
                textAlign: TextAlign.center,
                style: Txt.sub(c.sub, w: w600),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.back` (margin -6px 0 8px -6px; height 40).
class BackBtn extends StatelessWidget {
  const BackBtn({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Transform.translate(
        offset: const Offset(-6, -6),
        child: Semantics(
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: SizedBox(
              height: 40,
              child: Row(children: [
                const SizedBox(width: 6),
                AppIcon('l', color: c.ink),
                Text('Back', style: Txt.button(c.ink)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.card.sso-btn`
class SsoBtn extends StatelessWidget {
  const SsoBtn({super.key, required this.icon, required this.label, required this.onTap});
  final Widget icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Pressable(
      onTap: onTap,
      haptic: Haptic.click,
      ms: 200,
      child: Glass(
        radius: 27,
        height: 54,
        width: double.infinity,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          icon,
          const SizedBox(width: 12),
          Text(label, style: Txt.button(c.ink)),
        ]),
      ),
    );
  }
}

/// `.lbl` with optional `(optional)` suffix.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.optional = false});
  final String text;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text.rich(
        TextSpan(text: text, children: [
          if (optional) TextSpan(text: ' (optional)', style: TextStyle(fontWeight: w500, color: c.sub.withValues(alpha: .85))),
        ]),
        style: Txt.sub(c.sub, w: w600),
      ),
    );
  }
}

/// `.errmsg` (margin -8px 4px 16px), shown only when [show].
class ErrMsg extends StatelessWidget {
  const ErrMsg(this.text, {super.key, required this.show, this.top = -8});
  final String text;
  final bool show;
  final double top;

  @override
  Widget build(BuildContext context) {
    if (!show) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(bottom: 16 + top),
      child: Transform.translate(
        offset: Offset(0, top),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(text, style: Txt.sub(context.tokens.danger)),
        ),
      ),
    );
  }
}

/// `.field` glass shell with `:focus-within` and `.err` states (.2s transitions).
class FieldShell extends StatelessWidget {
  const FieldShell({super.key, required this.focused, required this.err, required this.child, this.height = 58, this.padding});
  final bool focused, err;
  final Widget child;
  final double? height;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final target = err ? c.danger : (focused ? c.focus : c.glassBorder);
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: target),
      duration: const Duration(milliseconds: 200),
      curve: Ease.css,
      builder: (context, border, _) => TweenAnimationBuilder<double>(
        tween: Tween(end: focused ? 1 : 0),
        duration: const Duration(milliseconds: 200),
        curve: Ease.css,
        builder: (context, t, _) => Glass(
          radius: 20,
          height: height,
          border: border,
          padding: padding ?? const EdgeInsets.symmetric(horizontal: 18),
          shadows: BoxShadow.lerpList(glassShadows(c), [sh(0, 0, 0, 4, c.focusRing)], t),
          insets: BoxShadow.lerpList(glassInsets(c), [sh(0, 1, 0, 0, c.glassHi)], t),
          child: DefaultTextStyle.merge(style: TextStyle(color: focused ? c.ink : c.muted), child: child),
        ),
      ),
    );
  }
}

/// `.field` with an `<input>` (or `<textarea>` when [textarea]).
class GlassField extends StatefulWidget {
  const GlassField({
    super.key,
    required this.controller,
    this.icon,
    this.hint,
    this.focusNode,
    this.err = false,
    this.obscure = false,
    this.keyboard,
    this.formatters,
    this.onSubmit,
    this.onChanged,
    this.autofill,
    this.mb = 18,
    this.padH = 18,
    this.textarea = false,
    this.trailing,
    this.action,
  });

  final TextEditingController controller;
  final String? icon, hint;
  final TextInputAction? action;
  final FocusNode? focusNode;
  final bool err, obscure, textarea;
  final TextInputType? keyboard;
  final List<TextInputFormatter>? formatters;
  final VoidCallback? onSubmit;
  final ValueChanged<String>? onChanged;
  final Iterable<String>? autofill;
  final double mb, padH;

  /// Shown at the field's end (e.g. the card network mark).
  final Widget? trailing;

  @override
  State<GlassField> createState() => _GlassFieldState();
}

class _GlassFieldState extends State<GlassField> {
  FocusNode? _own;
  bool _reveal = false; // an obscured field the user chose to show
  FocusNode get _node => widget.focusNode ?? (_own ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _node.addListener(_changed);
    widget.controller.addListener(_cleared);
  }

  @override
  void didUpdateWidget(GlassField old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      (old.focusNode ?? _own)?.removeListener(_changed);
      _node.addListener(_changed);
    }
    if (old.controller != widget.controller) {
      old.controller.removeListener(_cleared);
      widget.controller.addListener(_cleared);
    }
  }

  void _changed() => setState(() {});

  /// A cleared field (signed in, society changed) hides its password again.
  void _cleared() {
    if (_reveal && widget.controller.text.isEmpty) setState(() => _reveal = false);
  }

  @override
  void dispose() {
    _node.removeListener(_changed);
    widget.controller.removeListener(_cleared);
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final focused = _node.hasFocus;
    final fg = focused ? c.ink : c.muted;
    final ta = widget.textarea;
    final input = TextField(
      controller: widget.controller,
      focusNode: _node,
      obscureText: widget.obscure && !_reveal,
      keyboardType: ta ? TextInputType.multiline : widget.keyboard,
      inputFormatters: widget.formatters,
      textInputAction: widget.action ?? (ta ? TextInputAction.newline : (widget.onSubmit != null ? TextInputAction.go : TextInputAction.next)),
      onSubmitted: widget.onSubmit == null ? null : (_) => widget.onSubmit!(),
      onChanged: widget.onChanged,
      onTapOutside: (_) => _node.unfocus(),
      autofillHints: widget.autofill,
      expands: ta,
      maxLines: ta ? null : 1,
      textAlignVertical: ta ? TextAlignVertical.top : null,
      style: Txt.body(focused ? c.ink : c.sub),
      cursorColor: c.focus,
      decoration: InputDecoration.collapsed(
        hintText: widget.hint,
        hintStyle: Txt.body(c.placeholder),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: widget.mb),
      child: FieldShell(
        focused: focused,
        err: widget.err,
        height: ta ? null : 58,
        padding: ta ? const EdgeInsets.fromLTRB(18, 16, 18, 16) : EdgeInsets.symmetric(horizontal: widget.padH),
        child: Row(
          crossAxisAlignment: ta ? CrossAxisAlignment.start : CrossAxisAlignment.center,
          children: [
            if (widget.icon != null) ...[
              Padding(padding: EdgeInsets.only(top: ta ? 2 : 0), child: AppIcon(widget.icon!, color: fg)),
              const SizedBox(width: 12),
            ],
            // Chrome's UA padding, which the CSS keeps: input 1px 2px, textarea 2px (inside min-height 80).
            Expanded(child: ta ? SizedBox(height: 80, child: Padding(padding: const EdgeInsets.all(2), child: input)) : Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: input)),
            if (widget.trailing != null) ...[const SizedBox(width: 8), widget.trailing!],
            if (widget.obscure)
              // Show / hide: hidden by default; a 44dp target at the field's end.
              Semantics(
                button: true,
                label: _reveal ? 'Hide password' : 'Show password',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _reveal = !_reveal),
                  child: SizedBox(width: 44, height: 44, child: Center(child: AppIcon(_reveal ? 'eyeoff' : 'eye', color: fg))),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// `.field` with a `<select>` (no arrow, `appearance:none`). Opens a glass sheet.
class SelectField extends StatefulWidget {
  const SelectField({super.key, required this.controller, required this.options, required this.title, this.icon, this.err = false, this.padH = 18, this.onChanged});
  final TextEditingController controller; // holds the chosen option text, '' = none
  final List<String> options;
  final String title;
  final String? icon;
  final bool err;
  final double padH;
  final VoidCallback? onChanged;

  @override
  State<SelectField> createState() => _SelectFieldState();
}

class _SelectFieldState extends State<SelectField> {
  bool _open = false;

  Future<void> _pick() async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _open = true);
    final v = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.tokens.scrim,
      isScrollControlled: true,
      builder: (_) => _OptionSheet(title: widget.title, options: widget.options, selected: widget.controller.text),
    );
    if (!mounted) return;
    setState(() => _open = false);
    if (v != null && v != widget.controller.text) {
      widget.controller.text = v;
      widget.onChanged?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final v = widget.controller.text;
        final fg = _open ? c.ink : c.muted;
        return Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Semantics(
            button: true,
            label: widget.title,
            value: v.isEmpty ? 'Choose one' : v,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _pick,
              child: FieldShell(
                focused: _open,
                err: widget.err,
                padding: EdgeInsets.symmetric(horizontal: widget.padH),
                child: Row(children: [
                  if (widget.icon != null) ...[AppIcon(widget.icon!, color: fg), const SizedBox(width: 12)],
                  Expanded(
                    child: Text(
                      v.isEmpty ? 'Choose one' : v,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Txt.body(v.isEmpty ? c.placeholder : (_open ? c.ink : c.sub)),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _OptionSheet extends StatelessWidget {
  const _OptionSheet({required this.title, required this.options, required this.selected});
  final String title, selected;
  final List<String> options;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        child: CssBox(
          radius: 26,
          color: c.sheetBg,
          layers: glassLayers(c),
          border: c.glassBorder,
          insets: glassInsets(c),
          shadows: [sh(0, 18, 34, -12, c.glassShadow)],
          blur: 26,
          sat: 1.8,
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .7),
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 8, 22, 10),
                  child: Text(title, style: Txt.sub(c.sub, w: w600)),
                ),
                for (final o in options)
                  Pressable(
                    onTap: () => Navigator.pop(context, o),
                    child: SizedBox(
                      height: 52,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        child: Row(children: [
                          Expanded(child: Text(o, style: Txt.body(o == selected ? c.controlInk : c.ink, w: o == selected ? w700 : w500))),
                          if (o == selected) AppIcon('ok', size: 18, color: c.controlInk),
                        ]),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Two or more choices side by side on glass, the chosen one lit in the control colour (Pending | Paid).
class GlassSegmented extends StatelessWidget {
  const GlassSegmented({super.key, required this.labels, required this.index, required this.onChanged});
  final List<String> labels;
  final int index;
  final void Function(int i) onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final fast = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220);
    return Glass(
      radius: 999,
      height: 52,
      padding: const EdgeInsets.all(4),
      child: Stack(children: [
        AnimatedAlign(
          duration: fast,
          curve: Ease.css,
          alignment: Alignment(labels.length == 1 ? 0 : -1 + 2 * index / (labels.length - 1), 0),
          child: FractionallySizedBox(widthFactor: 1 / labels.length, heightFactor: 1, child: CssBox(radius: 999, color: c.control)),
        ),
        Row(children: [
          for (final (i, l) in labels.indexed)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == index,
                label: l,
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (i != index) {
                      HapticFeedback.selectionClick();
                      onChanged(i);
                    }
                  },
                  child: Center(child: AnimatedDefaultTextStyle(duration: fast, style: Txt.sub(i == index ? c.onControl : c.sub, w: w700), child: Text(l))),
                ),
              ),
            ),
        ]),
      ]),
    );
  }
}
