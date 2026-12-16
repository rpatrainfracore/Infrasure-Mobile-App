import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/css.dart';
import '../widgets/app_page.dart';
import '../widgets/box.dart';
import '../widgets/tab_bar.dart';
import 'app_state.dart';

/// The four tabs' paths, in tab order.
const tabPaths = ['/', '/community', '/profile', '/settings'];

/// Which tab is showing (0 to 3): Community loads its posts when it becomes the one.
class TabIndex extends InheritedNotifier<ValueNotifier<int>> {
  const TabIndex({super.key, required ValueNotifier<int> index, required super.child}) : super(notifier: index);
  static int of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<TabIndex>()?.notifier?.value ?? 0;
}

/// The tab bar and the tabs: each tab is a branch of the router with its own stack of screens, and they page
/// sideways in a [PageView]. Swiping settles on a tab and tells the router; a tap on the tab bar (or the router
/// moving to another branch, as Back does) slides the page there. Screens opened from a tab are pushed on the root
/// navigator, over all of this, so they have no tab bar.
class TabShell extends StatefulWidget {
  const TabShell({super.key, required this.shell, required this.children});
  final StatefulNavigationShell shell;
  final List<Widget> children;

  @override
  State<TabShell> createState() => _TabShellState();
}

class _TabShellState extends State<TabShell> {
  late final pages = PageController(initialPage: widget.shell.currentIndex);
  late final index = ValueNotifier(widget.shell.currentIndex);

  /// True while the pager is between tabs or a tab's page scrolls. Neither of these rebuilds anything: only the glass,
  /// the background and the tab bar listen, so a swipe or a scroll costs the screens nothing.
  final moving = ValueNotifier(false);
  bool _paging = false, _scrolling = false;

  /// What moves the glass over the still background: the pager, and each tab's own scroll.
  late final _ticks = Listenable.merge([pages, ...AppScope.of(context).scrolls.values]);

  /// During a finger swipe, the tab the page is mostly over (the tab bar shows it right away); else null.
  final swipeTab = ValueNotifier<String?>(null);

  /// The background's still glass backdrop while [moving]: the glass in the tabs shows it instead of blurring live.
  final frost = ValueNotifier<Frost?>(null);

  /// Bumped to replay the tab bar's drop squish.
  final squish = ValueNotifier(0);

  @override
  void didUpdateWidget(TabShell old) {
    super.didUpdateWidget(old);
    final i = widget.shell.currentIndex;
    if (index.value == i) return;
    index.value = i;
    squish.value++;
    final p = pages.hasClients ? pages.page : null;
    if (p != null && (p - i).abs() > .001) pages.animateToPage(i, duration: const Duration(milliseconds: 300), curve: Ease.css);
  }

  @override
  void dispose() {
    pages.dispose();
    index.dispose();
    moving.dispose();
    swipeTab.dispose();
    frost.dispose();
    squish.dispose();
    super.dispose();
  }

  /// A tab's own tap: another tab slides to it; the one showing goes back to its first screen and the top.
  void _tap(String id) {
    final i = tabItems.indexWhere((t) => t.$1 == id);
    if (i == widget.shell.currentIndex) {
      final sc = AppScope.of(context).scrolls[id]!;
      if (sc.hasClients) sc.animateTo(0, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
      squish.value++;
    }
    widget.shell.goBranch(i, initialLocation: i == widget.shell.currentIndex);
  }

  void _hold() => moving.value = _paging || _scrolling;

  void _pageScrolled(ScrollNotification n) {
    if (n is ScrollStartNotification) {
      _scrolling = true;
      _hold();
    } else if (n is ScrollEndNotification) {
      _scrolling = false;
      // After the frame: an end can come during layout, and a touch on a flinging list ends it only to drag it again.
      WidgetsBinding.instance
        ..addPostFrameCallback((_) {
          if (mounted) _hold();
        })
        ..scheduleFrame();
    }
  }

  bool _scrolled(ScrollNotification n) {
    if (n.depth == 1 && n.metrics.axis == Axis.vertical) _pageScrolled(n);
    if (n.depth != 0) return false; // from here on, the pager
    final p = pages.page;
    final cur = widget.shell.currentIndex;
    if (n is ScrollStartNotification) {
      _paging = true;
      _hold();
      if (n.dragDetails != null && p != null) swipeTab.value = tabItems[cur].$1;
    } else if (n is ScrollUpdateNotification) {
      if (swipeTab.value != null && p != null) swipeTab.value = tabItems[p.round().clamp(0, tabItems.length - 1)].$1; // iOS overscroll goes past the ends
    } else if (n is ScrollEndNotification) {
      if (p != null && p.round() != cur) widget.shell.goBranch(p.round());
      swipeTab.value = null;
      _paging = false;
      _hold();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final typing = math.max(0.0, mq.viewInsets.bottom - mq.viewPadding.bottom) > 0;
    return _Back(
      tab: index,
      goHome: () => widget.shell.goBranch(0),
      child: TabIndex(
        index: index,
        child: AppPage(
          underStatusBar: true,
          pause: moving,
          frost: frost,
          child: Stack(children: [
            Positioned.fill(
              child: NotificationListener<ScrollNotification>(
                onNotification: _scrolled,
                child: ValueListenableBuilder(
                  valueListenable: frost,
                  builder: (context, frost, pager) => FrostScope(frost: frost, ticks: _ticks, child: pager!),
                  child: PageView(
                    controller: pages,
                    // The keyboard is up: a sideways drag must not change the tab while typing.
                    physics: typing ? const NeverScrollableScrollPhysics() : null,
                    allowImplicitScrolling: true,
                    children: [for (final c in widget.children) _Group(child: c)],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 14 + mq.padding.bottom,
              child: _AwayWhileTyping(
                typing: typing,
                child: ListenableBuilder(
                  listenable: Listenable.merge([index, squish]),
                  builder: (context, _) => GlassTabBar(active: tabItems[index.value].$1, swipe: swipeTab, pages: pages, squish: squish.value, onTap: _tap),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Android's Back on the tabs: Community's open search closes first, another tab goes to Home, Home leaves the app.
/// (Screens pushed over the tabs take Back before this sees it.)
class _Back extends StatelessWidget {
  const _Back({required this.tab, required this.goHome, required this.child});
  final ValueNotifier<int> tab;
  final VoidCallback goHome;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return ListenableBuilder(
      listenable: tab,
      builder: (context, child) {
        final searching = tab.value == 1 && s.postSearch;
        return PopScope(
          canPop: tab.value == 0 && !s.busy,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop || s.busy) return;
            searching ? s.setPostSearch(false) : goHome();
          },
          child: child!,
        );
      },
      child: child,
    );
  }
}

/// The tab bar leaves at once while the keyboard is up (it would cover what is being typed for), and slides back up
/// when the keyboard has gone. It slides instead of fading: an opacity layer would switch its glass blur off.
class _AwayWhileTyping extends StatelessWidget {
  const _AwayWhileTyping({required this.typing, required this.child});
  final bool typing;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSlide(
        offset: Offset(0, typing ? 2 : 0), // two bar heights: past the bottom edge
        duration: typing || MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        // Not drawn at all while typing, not just moved down: the app's layout can lag the system keyboard by a frame,
        // and the moved bar showed in that gap. Offstage also takes it out of touches and the screen reader.
        child: Offstage(offstage: typing, child: child),
      );
}

/// One shared backdrop per tab so its non-overlapping glass blurs in one pass.
/// Kept alive, so a tab keeps its scroll and state when swiped away.
class _Group extends StatefulWidget {
  const _Group({required this.child});
  final Widget child;
  @override
  State<_Group> createState() => _GroupState();
}

class _GroupState extends State<_Group> with AutomaticKeepAliveClientMixin {
  final _key = BackdropKey();
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return BackdropGroup(backdropKey: _key, child: StatusFade(child: widget.child));
  }
}
