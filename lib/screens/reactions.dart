import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/css.dart';
import '../core/styles.dart';
import '../feed/feed.dart';
import '../feed/feed_controller.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/bits.dart';
import '../widgets/controls.dart';
import '../widgets/sheet.dart';

// Reactions on posts and comments: the button and the bar that pops over it, the summary, and who reacted.

/// A chosen reaction's colour: Like wears the brand's, the rest their own fixed meanings; each reads on its card.
Color reactionInk(Reaction r, AppTokens c) => switch (r) {
      Reaction.like => c.controlInk,
      Reaction.love => c.dark ? const Color(0xFFFF7A9C) : const Color(0xFFC0264B),
      Reaction.angry => c.dark ? const Color(0xFFFF8A4C) : const Color(0xFFB4400A),
      _ => c.dark ? const Color(0xFFFFC857) : const Color(0xFF8A5400),
    };

/// An emoji at a fixed size: it is a picture, so the text size setting does not grow it out of its place.
Widget _emoji(Reaction r, double size) => Text(r.emoji, textScaler: TextScaler.noScaling, style: TextStyle(fontSize: size, height: 1.15));

/// Tap: Like, or take back whatever was given. Hold: the six reactions pop up above; slide onto one and let go (or let
/// go first and tap one). A tap elsewhere or Back closes them.
class ReactTarget extends StatefulWidget {
  const ReactTarget({super.key, required this.mine, required this.onPick, required this.child});
  final Reaction? mine;
  final ValueChanged<Reaction?> onPick;
  final Widget child;

  @override
  State<ReactTarget> createState() => _ReactTargetState();
}

class _ReactTargetState extends State<ReactTarget> {
  final _portal = OverlayPortalController();
  final _bar = GlobalKey();
  final _hover = ValueNotifier<Reaction?>(null);
  static const _pad = 6.0, _height = 54.0;

  @override
  void dispose() {
    _hover.dispose();
    super.dispose();
  }

  void _tap() {
    HapticFeedback.selectionClick();
    widget.onPick(widget.mine == null ? Reaction.like : null);
  }

  void _open() {
    HapticFeedback.mediumImpact();
    _hover.value = null;
    _portal.show();
  }

  void _close() {
    if (!mounted || !_portal.isShowing) return;
    _portal.hide();
    _hover.value = null;
  }

  void _pick(Reaction r) {
    _close();
    HapticFeedback.selectionClick();
    if (r != widget.mine) widget.onPick(r);
  }

  /// The reaction under the finger; a little above the bar still counts, the button below it does not.
  void _drag(Offset global) {
    final box = _bar.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final p = box.globalToLocal(global);
    final over = p.dy >= -56 && p.dy <= box.size.height + 4 && p.dx >= 0 && p.dx <= box.size.width;
    final r = over ? Reaction.values[((p.dx - _pad) / ((box.size.width - 2 * _pad) / Reaction.values.length)).floor().clamp(0, Reaction.values.length - 1)] : null;
    if (r != null && r != _hover.value) HapticFeedback.selectionClick();
    _hover.value = r;
  }

  @override
  Widget build(BuildContext context) => OverlayPortal.overlayChildLayoutBuilder(
        controller: _portal,
        overlayLocation: OverlayChildLocation.rootOverlay,
        overlayChildBuilder: _overlay,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _tap,
          onLongPressStart: (_) => _open(),
          onLongPressMoveUpdate: (d) => _drag(d.globalPosition),
          onLongPressEnd: (_) {
            final r = _hover.value;
            if (r != null) _pick(r);
          },
          child: widget.child,
        ),
      );

  Widget _overlay(BuildContext context, OverlayChildLayoutInfo info) {
    final c = context.tokens;
    final at = MatrixUtils.transformPoint(info.childPaintTransform, Offset.zero);
    final item = math.min(46.0, (info.overlaySize.width - 16 - 2 * _pad) / Reaction.values.length);
    final width = item * Reaction.values.length + 2 * _pad;
    final left = (at.dx - 8).clamp(8.0, math.max(8.0, info.overlaySize.width - width - 8)).toDouble();
    final above = at.dy - _height - 8;
    final top = above >= MediaQuery.paddingOf(context).top + 36 ? above : at.dy + info.childSize.height + 8;
    final still = MediaQuery.disableAnimationsOf(context);
    return BackButtonListener(
      onBackButtonPressed: () async {
        _close();
        return true;
      },
      child: Stack(children: [
        Positioned.fill(child: Listener(behavior: HitTestBehavior.opaque, onPointerDown: (_) => _close())),
        Positioned(
          left: left,
          top: top,
          width: width,
          height: _height,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: still ? 1 : 0, end: 1),
            duration: const Duration(milliseconds: 420),
            builder: (context, t, _) => Material(
              key: _bar,
              type: MaterialType.transparency,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(
                  child: Opacity(
                    opacity: (t * 3).clamp(0, 1),
                    child: Transform.scale(
                      scale: .6 + .4 * Curves.easeOutBack.transform(math.min(1, t * 1.6)),
                      alignment: Alignment.bottomLeft,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: c.dark ? const Color(0xF22A2A32) : const Color(0xFAFFFFFF),
                          borderRadius: BorderRadius.circular(_height / 2),
                          border: Border.all(color: c.glassBorder),
                          boxShadow: [sh(0, 10, 24, -8, c.glassShadow)],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: _pad),
                  child: ValueListenableBuilder(
                    valueListenable: _hover,
                    builder: (context, hover, _) => Row(children: [
                      for (final (i, r) in Reaction.values.indexed)
                        _BarItem(
                          r,
                          width: item,
                          hover: hover == r,
                          selected: widget.mine == r,
                          // Each bounces in a beat after the one before it.
                          enter: Curves.elasticOut.transform(((t - i * .06) / .6).clamp(0, 1)),
                          onTap: () => _pick(r),
                        ),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem(this.r, {required this.width, required this.hover, required this.selected, required this.enter, required this.onTap});
  final Reaction r;
  final double width, enter;
  final bool hover, selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Semantics(
      button: true,
      selected: selected,
      label: r.label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: width,
          child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
            if (selected) DecoratedBox(decoration: BoxDecoration(color: c.controlTint, shape: BoxShape.circle), child: SizedBox(width: width - 4, height: width - 4)),
            if (hover)
              Positioned(
                top: -42,
                left: -20,
                right: -20,
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: const Color(0xE6000000), borderRadius: BorderRadius.circular(12)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      child: Text(r.label, textScaler: TextScaler.noScaling, style: ts(12, w: w700, c: const Color(0xFFFFFFFF), ls: 0)),
                    ),
                  ),
                ),
              ),
            AnimatedSlide(
              offset: Offset(0, hover ? -.35 : 0),
              duration: const Duration(milliseconds: 140),
              child: AnimatedScale(
                scale: hover ? 1.55 : 1,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutBack,
                child: Transform.scale(scale: enter, child: _emoji(r, math.min(28, width - 12))),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A post's button: "Like", or the chosen reaction's emoji, name and colour.
class PostReactButton extends StatefulWidget {
  const PostReactButton(this.mine, {super.key, required this.onPick, this.fg});
  final Reaction? mine;
  final ValueChanged<Reaction?> onPick;

  /// On a gradient card: its text colour (white).
  final Color? fg;

  @override
  State<PostReactButton> createState() => _PostReactButtonState();
}

class _PostReactButtonState extends State<PostReactButton> with SingleTickerProviderStateMixin {
  late final _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  @override
  void didUpdateWidget(PostReactButton old) {
    super.didUpdateWidget(old);
    if (widget.mine != null && widget.mine != old.mine && !MediaQuery.disableAnimationsOf(context)) _pop.forward(from: 0);
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final mine = widget.mine, fg = widget.fg;
    final col = mine == null ? fg ?? c.sub : fg ?? reactionInk(mine, c);
    final wash = mine == null ? const Color(0x00000000) : (fg != null ? fg.withValues(alpha: .22) : reactionInk(mine, c).withValues(alpha: .12));
    return ReactTarget(
      mine: mine,
      onPick: widget.onPick,
      child: Semantics(
        button: true,
        toggled: mine != null,
        label: 'Reaction: ${mine?.label ?? 'Like'}',
        hint: 'Hold for more reactions',
        excludeSemantics: true,
        child: SizedBox(
          height: 44,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Ease.css,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: wash, borderRadius: BorderRadius.circular(22)),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                // A small pop when a reaction is given: up to 1.4x and back.
                AnimatedBuilder(
                  animation: _pop,
                  builder: (context, child) => Transform.scale(scale: 1 + .4 * math.sin(math.pi * _pop.value), child: child),
                  child: mine == null ? AppIcon('like', size: 20, color: col) : _emoji(mine, 19),
                ),
                const SizedBox(width: 7),
                Text(mine?.label ?? 'Like', style: Txt.sub(col, w: w700)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Up to three emojis, overlapping.
class ReactionStack extends StatelessWidget {
  const ReactionStack(this.reactions, {super.key, this.size = 22});
  final Reactions reactions;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final top = reactions.top.take(3).toList();
    final step = size * .72;
    return SizedBox(
      width: top.isEmpty ? 0 : size + step * (top.length - 1),
      height: size,
      child: Stack(children: [
        // Drawn from the last, so the most given one lies on top.
        for (var i = top.length - 1; i >= 0; i--)
          Positioned(
            left: step * i,
            child: Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.dark ? const Color(0xFF34343C) : const Color(0xFFFFFFFF), shape: BoxShape.circle, border: Border.all(color: c.glassBorder)),
              child: _emoji(top[i], size * .58),
            ),
          ),
      ]),
    );
  }
}

/// The stack and "You and 41 others"; a tap shows who.
class ReactionSummary extends StatelessWidget {
  const ReactionSummary(this.reactions, {super.key, required this.ink, required this.onTap});
  final Reactions reactions;
  final Color ink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Reactions: ${reactions.summary}',
        hint: 'Shows who reacted',
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 34),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              ReactionStack(reactions),
              const SizedBox(width: 8),
              Flexible(child: Text(reactions.summary, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.sub(ink, w: w600))),
            ]),
          ),
        ),
      );
}

/// Who reacted: tabs "All" and one per reaction given. Opens over the comments sheet too.
Future<void> showReactors(BuildContext context, FeedController feed, String postId, {String? commentId}) =>
    showGlassSheet(context, (_) => _ReactorsSheet(feed: feed, postId: postId, commentId: commentId), over: commentId != null);

class _ReactorsSheet extends StatefulWidget {
  const _ReactorsSheet({required this.feed, required this.postId, this.commentId});
  final FeedController feed;
  final String postId;
  final String? commentId;

  @override
  State<_ReactorsSheet> createState() => _ReactorsSheetState();
}

class _ReactorsSheetState extends State<_ReactorsSheet> {
  List<Reactor>? _list;
  bool _failed = false;
  Reaction? _tab; // null: All

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _failed = false;
      _list = null;
    });
    try {
      final l = await widget.feed.reactors(widget.postId, commentId: widget.commentId);
      if (mounted) setState(() => _list = l);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final list = _list;
    int of(Reaction r) => list!.where((p) => p.reaction == r).length;
    final given = list == null ? const <Reaction>[] : ([for (final r in Reaction.values) if (of(r) > 0) r]..sort((a, b) => of(b).compareTo(of(a))));
    Widget tab(Reaction? r) {
      final on = _tab == r;
      final n = r == null ? list!.length : of(r);
      return Semantics(
        button: true,
        selected: on,
        label: '${r?.label ?? 'All'}, $n',
        excludeSemantics: true,
        onTap: () => setState(() => _tab = r),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _tab = r),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: on ? c.controlTint : const Color(0x00000000), borderRadius: BorderRadius.circular(20)),
            child: Text('${r?.emoji ?? 'All'} $n', style: Txt.sub(on ? c.controlInk : c.sub, w: w700)),
          ),
        ),
      );
    }

    return GlassSheet(
      step: 'reactors',
      children: [
        SheetHead('Reactions', list == null ? 'Loading…' : (list.length == 1 ? '1 person' : '${list.length} people')),
        if (_failed) ...[
          Text('Couldn’t load who reacted.', style: Txt.body(c.sub)),
          LinkBtn(bold: 'Retry', onTap: _load, top: 8, align: Alignment.centerLeft),
        ] else if (list == null)
          const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Center(child: SheetSpinner()))
        else ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [tab(null), for (final r in given) tab(r)]),
          ),
          const SizedBox(height: 10),
          // shortcut: every name in one list; page it once a server can have hundreds of reactions on a post.
          for (final p in list.where((p) => _tab == null || p.reaction == _tab))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: [
                Orb(size: 36, child: Text(p.name.substring(0, 1).toUpperCase(), style: ts(14, w: w700, c: c.ink, ls: 0))),
                const SizedBox(width: 12),
                Expanded(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.body(c.ink, w: p.mine ? w700 : w500))),
                const SizedBox(width: 8),
                Semantics(label: p.reaction.label, excludeSemantics: true, child: _emoji(p.reaction, 20)),
              ]),
            ),
        ],
      ],
    );
  }
}

class SheetSpinner extends StatelessWidget {
  const SheetSpinner({super.key});
  @override
  Widget build(BuildContext context) => SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: context.tokens.primaryInk));
}
