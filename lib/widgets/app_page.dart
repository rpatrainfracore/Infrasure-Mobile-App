import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/styles.dart';
import '../theme/tokens.dart';
import 'bits.dart';
import 'box.dart';
import 'mesh_background.dart';
import 'refresh_wrapper.dart';

/// The system bars: both see-through, with no scrim of Android's own, and icons that read on the page.
SystemUiOverlayStyle systemBars({required bool lightIcons}) {
  final icons = lightIcons ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icons,
    statusBarBrightness: lightIcons ? Brightness.dark : Brightness.light, // iOS names the bar, not the icons
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: icons,
    systemNavigationBarContrastEnforced: false,
  );
}

/// A full screen of the app: the drifting background edge to edge, the system bars' look, and the keyboard. Every
/// route sits on one (the tab shell, the sign-in screens, pushed screens). The child keeps below the status bar (unless
/// [underStatusBar]) and above the keyboard; it reaches the bottom edge, so whatever scrolls or floats there adds the
/// bottom padding itself (`MediaQuery.paddingOf`, which is 0 while the keyboard is up).
class AppPage extends StatefulWidget {
  const AppPage({super.key, required this.child, this.pause, this.frost, this.underStatusBar = false});
  final Widget child;

  /// The child reaches the top edge and keeps clear of the status bar itself (a header the page scrolls under).
  final bool underStatusBar;

  /// Only the tab shell: while its tabs slide or scroll the background holds still and hands the glass a still copy.
  final ValueListenable<bool>? pause;
  final ValueNotifier<Frost?>? frost;

  @override
  State<AppPage> createState() => _AppPageState();
}

class _AppPageState extends State<AppPage> {
  static final _never = ValueNotifier(false);
  static final _noFrost = ValueNotifier<Frost?>(null);

  /// One backdrop for all the glass on the page, so its blurs run in one pass.
  final _key = BackdropKey();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.tokens;
    final bar = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemBars(lightIcons: c.dark || s.splash),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: c.base,
        body: Stack(children: [
          Positioned.fill(child: MeshBackground(pause: widget.pause ?? _never, frost: widget.frost ?? _noFrost)),
          Positioned.fill(
            child: SafeArea(
              top: !widget.underStatusBar,
              bottom: false,
              child: Padding(
                padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
                child: BackdropGroup(backdropKey: _key, child: widget.child),
              ),
            ),
          ),
          // Android's three buttons (48 high; a gesture bar is about 24) are drawn over the page itself: what scrolls
          // under them fades out, so they stay readable.
          if (bar > 40)
            Positioned(
              key: const Key('nav-fade'),
              left: 0,
              right: 0,
              bottom: 0,
              height: bar + 12,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [c.base.withValues(alpha: .94), c.base.withValues(alpha: .84), c.base.withValues(alpha: 0)],
                      stops: const [0, .65, 1],
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Back to the screen below; a screen opened straight from a link has none, so Back goes Home.
void goBack(BuildContext context) => context.canPop() ? context.pop() : context.go('/');

/// A screen pushed over the tabs (no tab bar). A round Back button stays at the top; with [sub] the page opens with a
/// large title, which folds into a small one beside the button as it scrolls away. Back returns to where it was opened
/// from, with that screen as it was.
class InnerPage extends StatefulWidget {
  const InnerPage({super.key, required this.title, this.sub, required this.children, this.footer, this.onRefresh, this.refreshable = true, this.onBack, this.eyebrow});
  final String title;

  /// The line under the large title. Without it there is no large title; the small one shows once scrolled.
  final String? sub;
  final List<Widget> children;

  /// Stays at the bottom while the page scrolls under it (58 high: a [PrimaryBtn]).
  final Widget? footer;

  /// A small accent line above the large title.
  final String? eyebrow;

  /// Pulling the page down asks for this (the page's own data; it throws when it cannot be had), with the modules and the
  /// society's settings. [refreshable] false: a form, nothing to pull.
  final Future<void> Function()? onRefresh;
  final bool refreshable;

  /// What the Back button does instead of going back (a form asking whether to discard what was typed).
  final VoidCallback? onBack;

  @override
  State<InnerPage> createState() => _InnerPageState();
}

class _InnerPageState extends State<InnerPage> {
  final _scroll = ScrollController();
  final _under = ValueNotifier(false); // the page runs on below the footer

  /// The header's height under the status bar, and the footer's.
  static const _bar = 56.0, _foot = 80.0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() => _measure(_scroll.position));
  }

  @override
  void dispose() {
    _scroll.dispose();
    _under.dispose();
    super.dispose();
  }

  void _measure(ScrollMetrics m) => _under.value = m.extentAfter > 0;

  /// 0 to 1 as the page scrolls from [from] to [from] + [over].
  double _at(double from, double over) => _scroll.hasClients ? ((_scroll.offset - from) / over).clamp(0.0, 1.0) : 0.0;

  @override
  Widget build(BuildContext context) => AppPage(
        underStatusBar: true,
        child: Builder(builder: (context) {
          final c = context.tokens;
          final EdgeInsets(:top, :bottom) = MediaQuery.paddingOf(context);
          final sub = widget.sub, footer = widget.footer;
          return Stack(children: [
            Positioned.fill(
              child: NotificationListener<ScrollMetricsNotification>(
                onNotification: (n) {
                  if (n.depth == 0) _measure(n.metrics);
                  return false;
                },
                child: _Refresh(
                  onRefresh: widget.onRefresh,
                  on: widget.refreshable,
                  edge: top + (_bar - 40) / 2, // centred in the Back button's row, beside it
                  child: SingleChildScrollView(
                  controller: _scroll,
                  padding: EdgeInsets.fromLTRB(20, top + _bar + 6, 20, bottom + (footer == null ? 32 : _foot + 16)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (sub != null)
                      ListenableBuilder(
                        listenable: _scroll,
                        child: PageHead(widget.title, sub, eyebrow: widget.eyebrow),
                        builder: (context, child) {
                          final t = _at(0, 44);
                          return Opacity(opacity: 1 - t, child: Transform.scale(scale: 1 - .08 * t, alignment: Alignment.bottomLeft, child: child));
                        },
                      ),
                    ...widget.children,
                  ]),
                ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: top + _bar,
              child: ListenableBuilder(
                listenable: _scroll,
                builder: (context, _) => _Strip(
                  t: _at(0, 16),
                  edge: AxisDirection.down,
                  child: Padding(
                    padding: EdgeInsets.only(top: top),
                    child: Stack(alignment: Alignment.center, children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 68),
                        // It fades in as the large one scrolls up under the header.
                        child: Opacity(
                          opacity: sub == null ? _at(8, 24) : _at(24, 24),
                          child: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: Txt.title(c.ink)),
                        ),
                      ),
                      // 16 in: the 40 glass sits at 20, on the page's edge, 8 under the status bar.
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 16),
                          child: GlassIconButton('l', key: const Key('back'), label: 'Back', size: 40, onTap: widget.onBack ?? () => goBack(context)),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
            if (footer != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: _foot + bottom, // the blur runs on behind the navigation bar
                child: ValueListenableBuilder(
                  valueListenable: _under,
                  child: Padding(padding: EdgeInsets.fromLTRB(20, 10, 20, 12 + bottom), child: footer),
                  builder: (context, under, child) => _Strip(t: under ? 1 : 0, edge: AxisDirection.up, child: child!),
                ),
              ),
          ]);
        }),
      );
}

/// Pull to refresh under the header (the spinner shows below it).
class _Refresh extends StatelessWidget {
  const _Refresh({required this.onRefresh, required this.on, required this.edge, required this.child});
  final Future<void> Function()? onRefresh;
  final bool on;
  final double edge;
  final Widget child;

  @override
  Widget build(BuildContext context) => on ? RefreshWrapper(onRefresh: onRefresh, edge: edge, child: child) : child;
}

/// Where the page scrolls under the header or the footer: nothing at [t] 0; then a light blur of what is below, tinted
/// with the page's own colour, and a hairline on the [edge] the content comes from.
class _Strip extends StatelessWidget {
  const _Strip({required this.t, required this.edge, required this.child});
  final double t;
  final AxisDirection edge;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final line = BorderSide(color: c.divider.withValues(alpha: c.divider.a * t), width: .5);
    return Stack(fit: StackFit.passthrough, children: [
      if (t > 0)
        Positioned.fill(
          child: ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14, tileMode: TileMode.mirror),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.base.withValues(alpha: .66 * t),
                  border: Border(top: edge == AxisDirection.up ? line : BorderSide.none, bottom: edge == AxisDirection.down ? line : BorderSide.none),
                ),
              ),
            ),
          ),
        ),
      child,
    ]);
  }
}

/// A tab's page runs up under the status bar: once it is scrolled, what passes there fades out, and blurs once the
/// page is still. A live blur costs about 3 ms a frame on the test phone, which a scroll or a swipe cannot spare: the
/// shell hands out a frost while either goes on.
class StatusFade extends StatefulWidget {
  const StatusFade({super.key, required this.child});
  final Widget child; // one vertical scroll view

  @override
  State<StatusFade> createState() => _StatusFadeState();
}

class _StatusFadeState extends State<StatusFade> {
  static const _tail = 24.0; // the soft end, below the status bar
  final _t = ValueNotifier(0.0);

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  bool _measure(ScrollMetrics m, int depth) {
    if (depth == 0 && m.axis == Axis.vertical) _t.value = (m.pixels / 16).clamp(0.0, 1.0);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final top = MediaQuery.paddingOf(context).top;
    final moving = FrostScope.maybeOf(context)?.frost != null;
    Color tint(double a) => c.base.withValues(alpha: a);
    return Stack(children: [
      Positioned.fill(
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (n) => _measure(n.metrics, n.depth),
          child: NotificationListener<ScrollNotification>(onNotification: (n) => _measure(n.metrics, n.depth), child: widget.child),
        ),
      ),
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        height: top + _tail,
        child: IgnorePointer(
          child: ValueListenableBuilder(
            valueListenable: _t,
            builder: (context, t, _) => t == 0
                ? const SizedBox()
                : Stack(children: [
                    // Two light blurs, the stronger one higher up: the blur grows towards the top with no line where it starts.
                    for (final (height, sigma) in [(top + 8, 3.0), (top * .6, 7.0)])
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: height,
                        child: ClipRect(
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.mirror),
                            enabled: !moving,
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [tint(.94 * t), tint(.8 * t), tint(.4 * t), tint(0)],
                            stops: const [0, .5, .75, 1],
                          ),
                        ),
                      ),
                    ),
                  ]),
          ),
        ),
      ),
    ]);
  }
}

/// What a screen shows until it is built: its name and "Coming soon".
class ComingSoon extends StatelessWidget {
  const ComingSoon({super.key, required this.title, required this.sub});
  final String title, sub;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return InnerPage(title: title, sub: sub, children: [
      Glass(
        padding: const EdgeInsets.all(20),
        child: Text('Coming soon — we’re working on it', style: Txt.body(c.sub, w: w600)),
      ),
    ]);
  }
}
