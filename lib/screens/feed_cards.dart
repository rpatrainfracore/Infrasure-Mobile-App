import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../feed/feed.dart';
import '../feed/feed_controller.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/sheet.dart';

// The Community feed's cards. The society on every card is the connected one (ClientScope name, BrandLogo, the brand's
// colours through context.tokens); a post never carries a society of its own.

/// A post card of any type, with its reactions.
class FeedCard extends StatelessWidget {
  const FeedCard(this.post, {super.key});
  final FeedPost post;

  @override
  Widget build(BuildContext context) => switch (post.type) {
        PostType.event => _EventCard(post),
        PostType.notice => _NoticeCard(post),
        PostType.thought => _ThoughtCard(post),
        PostType.quick => _QuickCard(post),
      };
}

/// Society logo and name, "type · time ago" and the Important / Urgent flag.
class _Header extends StatelessWidget {
  const _Header(this.post, {this.onGradient = false});
  final FeedPost post;
  final bool onGradient;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final name = c.shine.withValues(alpha: 1);
    final sub = onGradient ? c.shine.withValues(alpha: .8) : c.sub;
    return Row(children: [
      onGradient
          ? CssBox(radius: 999, width: 40, height: 40, color: c.shine.withValues(alpha: .22), border: c.shine.withValues(alpha: .4), child: const Center(child: BrandLogo(height: 24, width: 24, onDark: true)))
          : const Orb(size: 40, child: BrandLogo(height: 24, width: 24)),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(ClientScope.nameOf(context), maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.body(onGradient ? name : c.ink, w: w700)),
          Text('${post.type.label} · ${relativeTime(post.createdAt, DateTime.now())}', maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.sub(sub)),
        ]),
      ),
      if (post.badge != null) ...[const SizedBox(width: 8), _BadgePill(post.badge!)],
    ]);
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill(this.badge);
  final PostBadge badge;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final urgent = badge == PostBadge.urgent;
    // Amber and red are fixed meanings (not the brand's); each ink reads at 4.5:1 on its own wash.
    final ink = urgent ? c.danger : (c.dark ? const Color(0xFFFFC857) : const Color(0xFF8A5400));
    final wash = urgent ? c.danger.withValues(alpha: .14) : const Color(0xFFF59E0B).withValues(alpha: c.dark ? .2 : .18);
    return Semantics(
      label: urgent ? 'Urgent' : 'Important',
      excludeSemantics: true,
      child: CssBox(
        radius: 20,
        color: wash,
        border: ink.withValues(alpha: .35),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(urgent ? 'Urgent' : 'Important', style: Txt.eyebrow(ink).copyWith(fontSize: 11, letterSpacing: .4)),
      ),
    );
  }
}

class _GlassCard extends StatelessWidget {
  const _GlassCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Glass(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

class _EventCard extends StatelessWidget {
  const _EventCard(this.post);
  final FeedPost post;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final at = post.startsAt;
    return _GlassCard(children: [
      _Header(post),
      const SizedBox(height: 14),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (at != null) ...[_DateTile(at), const SizedBox(width: 14)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(post.title, style: Txt.title(c.ink)),
            if (at != null) _Meta('clock', eventWhen(at)),
            if (post.venue != null) _Meta('pin', post.venue!),
          ]),
        ),
      ]),
      if (post.body.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: ReadMoreText(post.body)),
      _Pics(post),
      ReactionBar(post),
    ]);
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.text);
  final String icon, text;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: AppIcon(icon, size: 16, color: c.primaryInk)),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: Txt.sub(c.sub, w: w600))),
      ]),
    );
  }
}

/// "25 / Dec" in the brand's chosen-control wash.
class _DateTile extends StatelessWidget {
  const _DateTile(this.at);
  final DateTime at;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Semantics(
      label: '${at.day} ${monthShort(at)}',
      excludeSemantics: true,
      child: CssBox(
        radius: 16,
        width: 56,
        color: c.controlTint,
        border: c.control.withValues(alpha: .5),
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${at.day}', style: ts(22, w: w800, c: c.controlInk, h: 1.1)),
          Text(monthShort(at), style: Txt.sub(c.controlInk, w: w700)),
        ]),
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard(this.post);
  final FeedPost post;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return _GlassCard(children: [
      _Header(post),
      const SizedBox(height: 14),
      Text(post.title, style: Txt.title(c.ink)),
      if (post.body.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: ReadMoreText(post.body)),
      _Pics(post),
      ReactionBar(post),
    ]);
  }
}

/// A big quote card in the brand's own gradient.
class _ThoughtCard extends StatelessWidget {
  const _ThoughtCard(this.post);
  final FeedPost post;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return CssBox(
      radius: 28,
      layers: [
        CssRadial(const Offset(.9, .05), [(c.shine.withValues(alpha: .28), 0), (null, .55)], rx: .8, ry: .7),
        CssLinear(155, [(c.splashTop, 0), (c.splashBottom, 1)]),
      ],
      border: c.shine.withValues(alpha: .4),
      shadows: [sh(0, 18, 30, -14, c.splashBottom)],
      insets: [sh(0, 1, 0, 0, c.shine.withValues(alpha: .5))],
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Header(post, onGradient: true),
        const SizedBox(height: 18),
        Center(child: AppIcon('quote', size: 34, color: c.shine.withValues(alpha: .55))),
        const SizedBox(height: 8),
        // The quote role's letter-spacing is px (Txt). Passing -.2 to ts(), which is in em, once made it -4.2px and glued the words.
        Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: Text(post.body, textAlign: TextAlign.center, style: Txt.quote(c.shine)))),
        const SizedBox(height: 14),
        ReactionBar(post, fg: c.shine),
      ]),
    );
  }
}

/// The small one: a megaphone, one or two lines, reactions.
class _QuickCard extends StatelessWidget {
  const _QuickCard(this.post);
  final FeedPost post;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Glass(
      radius: 22,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Orb(size: 36, child: AppIcon('megaphone', size: 18, color: c.ink)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(post.body, maxLines: 3, overflow: TextOverflow.ellipsis, style: Txt.body(c.ink, w: w600)),
              const SizedBox(height: 2),
              Text('${ClientScope.nameOf(context)} · Quick Notice · ${relativeTime(post.createdAt, DateTime.now())}', maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.sub(c.sub)),
            ]),
          ),
        ]),
        ReactionBar(post, dense: true),
      ]),
    );
  }
}

/// Text that stops at four lines with "Read more" (and "Show less" after).
class ReadMoreText extends StatefulWidget {
  const ReadMoreText(this.text, {super.key, this.maxLines = 4});
  final String text;
  final int maxLines;

  @override
  State<ReadMoreText> createState() => _ReadMoreTextState();
}

class _ReadMoreTextState extends State<ReadMoreText> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final style = Txt.body(c.sub);
    return LayoutBuilder(builder: (context, box) {
      final p = TextPainter(text: TextSpan(text: widget.text, style: style), maxLines: widget.maxLines, textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context))
        ..layout(maxWidth: box.maxWidth);
      final long = p.didExceedMaxLines;
      p.dispose();
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Ellipsis only with a line limit: with maxLines null it cuts the text to one line.
        Text(widget.text, maxLines: _open || !long ? null : widget.maxLines, overflow: _open || !long ? null : TextOverflow.ellipsis, style: style),
        if (long)
          Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 2),
                child: Text(_open ? 'Show less' : 'Read more', style: Txt.sub(c.primaryInk, w: w700)),
              ),
            ),
          ),
      ]);
    });
  }
}

// --- images ---

/// A post's pictures: one full width; two or more in two columns, four at most, the last saying "+N" for the rest.
class _Pics extends StatelessWidget {
  const _Pics(this.post);
  final FeedPost post;

  @override
  Widget build(BuildContext context) {
    final urls = post.images;
    if (urls.isEmpty) return const SizedBox.shrink();
    const gap = 4.0;
    final shown = urls.take(4).toList();
    final more = urls.length - shown.length;
    Widget tile(int i, double w, double h) => SizedBox(
          width: w,
          height: h,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => showImageViewer(context, urls, i),
            child: Semantics(
              button: true,
              label: 'Photo ${i + 1} of ${urls.length}',
              excludeSemantics: true,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(fit: StackFit.expand, children: [
                  FeedImage(urls[i]),
                  if (more > 0 && i == shown.length - 1)
                    ColoredBox(color: const Color(0x99000000), child: Center(child: Text('+$more', style: ts(26, w: w800, c: const Color(0xFFFFFFFF), ls: 0)))),
                ]),
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: LayoutBuilder(builder: (context, box) {
        final full = box.maxWidth, half = (full - gap) / 2;
        if (shown.length == 1) return tile(0, full, full * .62);
        return Column(children: [
          Row(children: [tile(0, half, half * .8), const SizedBox(width: gap), tile(1, half, half * .8)]),
          if (shown.length == 3) ...[const SizedBox(height: gap), tile(2, full, full * .5)],
          if (shown.length == 4) ...[
            const SizedBox(height: gap),
            Row(children: [tile(2, half, half * .8), const SizedBox(width: gap), tile(3, half, half * .8)]),
          ],
        ]);
      }),
    );
  }
}

/// One picture: from the network, or (demo posts) drawn by the app. A failed one shows a clear placeholder, never a
/// broken-image glyph.
class FeedImage extends StatelessWidget {
  const FeedImage(this.url, {super.key, this.fit = BoxFit.cover, this.onDark = false});
  final String url;
  final BoxFit fit;

  /// In the full-screen viewer, on black.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    if (url == 'mock://broken') return ImageUnavailable(onDark: onDark);
    if (url.startsWith('mock://tile/')) return _MockTile(int.tryParse(url.substring(12)) ?? 0);
    // TODO(backend): the society ERP may need the resident's token on image requests; add the header here if so.
    return Image.network(
      url,
      fit: fit,
      errorBuilder: (_, _, _) => ImageUnavailable(onDark: onDark),
      loadingBuilder: (context, child, p) => p == null ? child : _ImageLoading(onDark: onDark),
    );
  }
}

class ImageUnavailable extends StatelessWidget {
  const ImageUnavailable({super.key, this.onDark = false});
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final ink = onDark ? const Color(0xFFB8BDC2) : c.sub;
    return Semantics(
      label: 'Image unavailable',
      excludeSemantics: true,
      child: LayoutBuilder(builder: (context, box) {
        final room = box.maxHeight >= 90 && box.maxWidth >= 110;
        return ColoredBox(
          color: onDark ? const Color(0xFF1B1E21) : c.orbFill,
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AppIcon('imgx', size: room ? 30 : 24, color: ink),
              if (room) ...[const SizedBox(height: 6), Text('Image unavailable', style: Txt.sub(ink, w: w600))],
            ]),
          ),
        );
      }),
    );
  }
}

class _ImageLoading extends StatelessWidget {
  const _ImageLoading({this.onDark = false});
  final bool onDark;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: onDark ? const Color(0xFF1B1E21) : context.tokens.orbFill,
        child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: onDark ? const Color(0xFFB8BDC2) : context.tokens.primaryInk))),
      );
}

/// Demo photo: the brand's colours in soft shapes (no network, no file).
class _MockTile extends StatelessWidget {
  const _MockTile(this.n);
  final int n;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final a = [c.splashTop, c.splashBottom, c.accent, c.primary][n % 4], b = [c.splashBottom, c.accent, c.primary, c.splashTop][n % 4];
    return CustomPaint(painter: _TilePainter(a, b, n, c.shine));
  }
}

class _TilePainter extends CustomPainter {
  const _TilePainter(this.a, this.b, this.n, this.shine);
  final Color a, b, shine;
  final int n;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(r, Paint()..shader = LinearGradient(begin: Alignment(-1 + n % 3 * .4, -1), end: Alignment(1, 1 - n % 2 * .6), colors: [a, b]).createShader(r));
    final rnd = math.Random(n * 7919 + 13);
    for (var i = 0; i < 4; i++) {
      final o = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      canvas.drawCircle(o, size.shortestSide * (.12 + rnd.nextDouble() * .3), Paint()..color = shine.withValues(alpha: .08 + rnd.nextDouble() * .1));
    }
  }

  @override
  bool shouldRepaint(_TilePainter old) => old.a != a || old.b != b || old.n != n;
}

/// Full-screen pictures: swipe between them, pinch or double-tap to zoom, X (or Back) to close.
Future<void> showImageViewer(BuildContext context, List<String> urls, int index) => Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 200),
      reverseTransitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (_, _, _) => ImageViewer(urls: urls, index: index),
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    ));

class ImageViewer extends StatefulWidget {
  const ImageViewer({super.key, required this.urls, this.index = 0});
  final List<String> urls;
  final int index;

  @override
  State<ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<ImageViewer> {
  late final _pages = PageController(initialPage: widget.index);
  late int _at = widget.index;
  bool _zoomed = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const white = Color(0xFFFFFFFF);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      // Material, not just a colour: text with none above it gets a yellow double underline.
      child: Material(
        color: const Color(0xFF000000),
        child: Stack(children: [
          PageView.builder(
            controller: _pages,
            itemCount: widget.urls.length,
            physics: _zoomed ? const NeverScrollableScrollPhysics() : null, // a zoomed picture pans instead of paging
            onPageChanged: (i) => setState(() => _at = i),
            itemBuilder: (context, i) => _ZoomPage(widget.urls[i], onZoom: (z) {
              if (z != _zoomed && i == _at) setState(() => _zoomed = z);
            }),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: Row(children: [
                Semantics(
                  button: true,
                  label: 'Close',
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(context).maybePop(),
                    child: const SizedBox(width: 48, height: 48, child: Center(child: AppIcon('close', size: 26, color: white))),
                  ),
                ),
                const Spacer(),
                if (widget.urls.length > 1) Padding(padding: const EdgeInsets.only(right: 12), child: Text('${_at + 1} / ${widget.urls.length}', style: Txt.body(white, w: w700))),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _ZoomPage extends StatefulWidget {
  const _ZoomPage(this.url, {required this.onZoom});
  final String url;
  final ValueChanged<bool> onZoom;

  @override
  State<_ZoomPage> createState() => _ZoomPageState();
}

class _ZoomPageState extends State<_ZoomPage> {
  final _t = TransformationController();
  bool _z = false;

  bool get _zoomed => _t.value.getMaxScaleOnAxis() > 1.02;

  @override
  void initState() {
    super.initState();
    _t.addListener(() {
      widget.onZoom(_zoomed);
      if (_zoomed != _z) setState(() => _z = _zoomed);
    });
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  void _toggle(Size size) {
    _t.value = _zoomed ? Matrix4.identity() : (Matrix4.identity()..translateByDouble(-size.width * .75, -size.height * .75, 0, 1)..scaleByDouble(2.5, 2.5, 1, 1));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTap: () => _toggle(box.biggest),
          // Not zoomed, a one-finger drag is the pager's (to the next picture). panEnabled alone does not do that: the
          // viewer's recognizer still wins a fast flick, so its pan slop is put out of reach. A pinch is not affected.
          child: MediaQuery(
            data: _z ? MediaQuery.of(context) : MediaQuery.of(context).copyWith(gestureSettings: const DeviceGestureSettings(touchSlop: 100000)),
            child: InteractiveViewer(
              transformationController: _t,
              panEnabled: _z,
              minScale: 1,
              maxScale: 4,
              child: SizedBox(width: box.maxWidth, height: box.maxHeight, child: FeedImage(widget.url, fit: BoxFit.contain, onDark: true)),
            ),
          ),
        ),
      );
}

// --- reactions and comments ---

/// Like and Love toggles with counts, and "Comments (N)" which opens the comments sheet.
class ReactionBar extends StatelessWidget {
  const ReactionBar(this.post, {super.key, this.fg, this.dense = false});
  final FeedPost post;

  /// On a gradient card: its text colour (white).
  final Color? fg;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.tokens;
    final ink = fg ?? c.sub;
    return Padding(
      padding: EdgeInsets.only(top: dense ? 8 : 10),
      child: Row(children: [
        _ReactBtn(
          icon: 'like',
          iconOn: 'likeon',
          label: 'Like',
          count: post.likes,
          on: post.liked,
          ink: ink,
          onInk: fg ?? c.controlInk,
          wash: fg != null ? fg!.withValues(alpha: .22) : c.controlTint,
          onTap: () => _react(context, s, Reaction.like),
        ),
        const SizedBox(width: 4),
        _ReactBtn(
          icon: 'love',
          iconOn: 'loveon',
          label: 'Love',
          count: post.loves,
          on: post.loved,
          ink: ink,
          onInk: fg ?? c.accentInk,
          wash: fg != null ? fg!.withValues(alpha: .22) : c.accentSoft,
          onTap: () => _react(context, s, Reaction.love),
        ),
        // Takes what the two reactions leave; on a narrow card or big text it shrinks rather than overflows.
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: Semantics(
              button: true,
              label: 'Comments, ${post.commentCount}',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showComments(context, s, post.id),
                child: SizedBox(
                  height: 44,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      AppIcon('comment', size: 20, color: ink),
                      const SizedBox(width: 6),
                      Text('Comments (${post.commentCount})', style: Txt.sub(ink, w: w600)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Future<void> _react(BuildContext context, AppState s, Reaction r) async {
    HapticFeedback.selectionClick();
    if (!await s.feed.toggle(post.id, r)) s.toast('Couldn’t save your reaction. Try again.');
  }
}

class _ReactBtn extends StatefulWidget {
  const _ReactBtn({required this.icon, required this.iconOn, required this.label, required this.count, required this.on, required this.ink, required this.onInk, required this.wash, required this.onTap});
  final String icon, iconOn, label;
  final int count;
  final bool on;
  final Color ink, onInk, wash;
  final VoidCallback onTap;

  @override
  State<_ReactBtn> createState() => _ReactBtnState();
}

class _ReactBtnState extends State<_ReactBtn> with SingleTickerProviderStateMixin {
  late final _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  @override
  void didUpdateWidget(_ReactBtn old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on && !MediaQuery.disableAnimationsOf(context)) _pop.forward(from: 0);
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final col = widget.on ? widget.onInk : widget.ink;
    return Semantics(
      button: true,
      toggled: widget.on,
      label: '${widget.label}, ${widget.count}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: SizedBox(
          height: 44,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Ease.css,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: widget.on ? widget.wash : const Color(0x00000000), borderRadius: BorderRadius.circular(22)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              // A small pop when it turns on: up to 1.4x and back.
              AnimatedBuilder(
                animation: _pop,
                builder: (context, child) => Transform.scale(scale: 1 + .4 * math.sin(math.pi * _pop.value), child: child),
                child: AppIcon(widget.on ? widget.iconOn : widget.icon, size: 20, color: col),
              ),
              const SizedBox(width: 6),
              Text('${widget.count}', style: Txt.sub(col, w: w700).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The comments of a post and a field to write one. The sheet is its own route, outside AppScope, so it gets the app.
Future<void> showComments(BuildContext context, AppState s, String postId) => showGlassSheet(context, (_) => _CommentsSheet(feed: s.feed, postId: postId));

class _CommentsSheet extends StatefulWidget {
  const _CommentsSheet({required this.feed, required this.postId});
  final FeedController feed;
  final String postId;

  @override
  State<_CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<_CommentsSheet> {
  List<FeedComment>? _list;
  bool _failed = false, _sending = false, _sendFailed = false;
  final _text = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _failed = false;
      _list = null;
    });
    try {
      final l = await widget.feed.comments(widget.postId);
      if (mounted) setState(() => _list = l);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty || _sending || _list == null) return;
    setState(() {
      _sending = true;
      _sendFailed = false;
    });
    final n = await widget.feed.addComment(widget.postId, t);
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (n == null) {
        _sendFailed = true; // the text stays, to send again
      } else {
        _list = [...?_list, n];
        _text.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final list = _list;
    return GlassSheet(
      step: 'comments',
      children: [
        SheetHead('Comments', list == null ? 'Loading…' : (list.isEmpty ? 'Be the first to comment' : '${list.length} on this post')),
        if (_failed)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Couldn’t load the comments.', style: Txt.body(c.sub)),
              LinkBtn(bold: 'Retry', onTap: _load, top: 8, align: Alignment.centerLeft),
            ]),
          )
        else if (list == null)
          const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Center(child: _Spinner()))
        else
          for (final m in list) _CommentRow(m),
        if (_sendFailed) ErrMsg('Couldn’t send your comment. Try again.', show: true, top: 0),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: GlassField(
            controller: _text,
            hint: 'Write a comment',
            mb: 0,
            keyboard: TextInputType.multiline,
            onSubmit: _send,
            trailing: Semantics(
              button: true,
              label: 'Send comment',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _send,
                child: SizedBox(width: 40, height: 44, child: Center(child: _sending ? const _Spinner() : AppIcon('send', color: c.primaryInk))),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();
  @override
  Widget build(BuildContext context) => SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: context.tokens.primaryInk));
}

class _CommentRow extends StatelessWidget {
  const _CommentRow(this.m);
  final FeedComment m;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Orb(size: 36, child: Text((m.author.isEmpty ? '?' : m.author.substring(0, 1)).toUpperCase(), style: ts(14, w: w700, c: c.ink, ls: 0))),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: m.author, style: Txt.sub(c.ink, w: w700)),
              TextSpan(text: '  ${relativeTime(m.at, DateTime.now())}', style: Txt.sub(c.sub)),
            ])),
            const SizedBox(height: 2),
            Text(m.text, style: Txt.body(c.ink)),
          ]),
        ),
      ]),
    );
  }
}

// --- loading ---

/// The card shape while the first page loads: blocks that breathe.
class SkeletonCard extends StatefulWidget {
  const SkeletonCard({super.key});
  @override
  State<SkeletonCard> createState() => _SkeletonCardState();
}

class _SkeletonCardState extends State<SkeletonCard> with SingleTickerProviderStateMixin {
  late final _t = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!MediaQuery.disableAnimationsOf(context)) _t.repeat(reverse: true);
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    Widget bar(double w, double h, {double r = 8}) => Container(width: w, height: h, decoration: BoxDecoration(color: c.ink.withValues(alpha: .09), borderRadius: BorderRadius.circular(r)));
    return Semantics(
      label: 'Loading updates',
      excludeSemantics: true,
      child: Glass(
        padding: const EdgeInsets.all(16),
        child: AnimatedBuilder(
          animation: _t,
          builder: (context, child) => Opacity(opacity: 1 - .5 * Curves.easeInOut.transform(_t.value), child: child),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              bar(40, 40, r: 20),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [bar(120, 14), const SizedBox(height: 8), bar(80, 11)]),
            ]),
            const SizedBox(height: 18),
            bar(200, 16),
            const SizedBox(height: 12),
            bar(double.infinity, 12),
            const SizedBox(height: 8),
            bar(double.infinity, 12),
            const SizedBox(height: 8),
            bar(160, 12),
            const SizedBox(height: 18),
            Row(children: [bar(56, 22, r: 11), const SizedBox(width: 12), bar(56, 22, r: 11), const Spacer(), bar(90, 14)]),
            const SizedBox(height: 6),
          ]),
        ),
      ),
    );
  }
}
