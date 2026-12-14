import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/tokens.dart';
import '../screens/find_community_screen.dart';
import '../screens/home_screen.dart';
import '../screens/lock_screen.dart';
import '../screens/login_screen.dart';
import '../screens/maintenance_screen.dart';
import '../screens/notifications_screen.dart';
import '../screens/otp_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/register_community_screen.dart';
import '../screens/register_screen.dart';
import '../screens/community_screen.dart';
import '../screens/search_screen.dart';
import '../screens/settings_screen.dart';
import '../tenant/launcher_icon.dart';
import '../theme/brand.dart';
import '../widgets/box.dart';
import '../widgets/mesh_background.dart';
import '../widgets/overlays.dart';
import '../widgets/splash.dart';
import '../widgets/tab_bar.dart';
import '../widgets/view_slot.dart';
import 'app_state.dart';

/// The splash shows while startup runs: at least long enough for its animation, never longer than this.
const minSplash = Duration(milliseconds: 900), maxSplash = Duration(seconds: 3);

class CommunityApp extends StatefulWidget {
  const CommunityApp({super.key, this.state});

  /// The app's state as main loaded it (saved society, session, brand); tests get a fresh one.
  final AppState? state;
  @override
  State<CommunityApp> createState() => _CommunityAppState();
}

class _CommunityAppState extends State<CommunityApp> with WidgetsBindingObserver {
  late final _state = widget.state ?? AppState();
  late final _brand = _state.brand;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _state.addListener(_offer);
    _brand.addListener(_recents);
    _recents();
    onAway(_state.setAway);
    final work = _state.startup(); // starts now, behind the native splash
    // Count the splash time from the first painted frame: a cold start can take seconds to draw it.
    WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) async {
      await Future.any([Future.wait([work, Future<void>.delayed(minSplash)]), Future<void>.delayed(maxSplash)]);
      if (mounted) _state.endSplash();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) => _state.lifecycle(st);

  /// With "Hide app in Recents" on, Recents shows a card in the brand's colour (the same as the cover), never the app.
  Color? _recentsSent;
  void _recents() {
    final c = _brand.palette.light.splashTop;
    if (c == _recentsSent) return;
    _recentsSent = c;
    setRecentsColor(c);
  }

  /// The first sign-in asks once about biometric unlock.
  void _offer() {
    final ctx = _state.navigatorKey.currentContext;
    if (!_state.bioOffer) return;
    _state.bioOffer = false;
    if (ctx != null) showBioOffer(ctx, _state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _state.removeListener(_offer);
    _brand.removeListener(_recents);
    _state.dispose(); // and its brand controller
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ThemeData theme(AppTokens c) => ThemeData(
      brightness: c.dark ? Brightness.dark : Brightness.light,
      useMaterial3: true,
      fontFamily: 'Plus Jakarta Sans',
      // 2018 styles carry no line height, so unset heights stay CSS `line-height: normal`
      // (the 2021 set would add 1.43 to every text).
      typography: Typography.material2018(),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      scaffoldBackgroundColor: c.base,
      textSelectionTheme: TextSelectionThemeData(selectionColor: c.selection, selectionHandleColor: c.primary),
      extensions: [c],
    );
    // A new brand rebuilds the themes; MaterialApp's AnimatedTheme blends the tokens across.
    return BrandScope(
      controller: _brand,
      child: ListenableBuilder(
        listenable: _brand,
        builder: (context, _) => MaterialApp(
          title: _brand.brand.name, // the society's name from the ERP (Recents), Infrasure's with none
          debugShowCheckedModeBanner: false,
          theme: theme(_brand.palette.light),
          darkTheme: theme(_brand.palette.dark),
          themeAnimationDuration: const Duration(milliseconds: 400),
          themeAnimationCurve: Curves.easeInOut,
          navigatorKey: _state.navigatorKey,
          // Above every route (sheets too): the lock screen, then the splash over everything.
          builder: (context, child) => AppScope(state: _state, child: _Cover(child: child!)),
          home: const Shell(),
        ),
      ),
    );
  }
}

Widget _screen(String id) => switch (id) {
  'login' => const LoginScreen(),
  'otplogin' => const OtpScreen(reset: false),
  'reset' => const OtpScreen(reset: true),
  'register' => const RegisterScreen(),
  'noreg' => const FindCommunityScreen(),
  'regcom' => const RegisterCommunityScreen(),
  'home' => const HomeScreen(),
  'community' => const CommunityScreen(),
  'search' => const SearchScreen(),
  'notifications' => const NotificationsScreen(),
  'profile' => const ProfileScreen(),
  'settings' => const SettingsScreen(),
  _ => const MaintenanceScreen(),
};

/// Where Android's back gesture goes: the screen's own Back button, if any.
void _back(AppState s) {
  if (s.locked) {
    if (s.backLeavesLock) SystemNavigator.pop(); // the lock has no back: leave the app
    return;
  }
  if (s.busy) return;
  switch (s.current) {
    case 'otplogin' || 'reset':
      s.go('login');
    case 'noreg' || 'regcom':
      s.go('register');
    case 'maintenance':
      s.show(s.origin);
    case 'search' when s.searchPost != null:
      s.openSearchPost(null);
    case 'community' when s.postSearch:
      s.setPostSearch(false);
    case 'search' || 'notifications':
      s.show(s.backTo);
    case 'community' || 'profile' || 'settings':
      s.show('home');
    default:
      SystemNavigator.pop();
  }
}

/// `body` > `.phone` > `.app`.
class Shell extends StatelessWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.tokens;
    final mq = MediaQuery.of(context);
    final kb = math.max(0.0, mq.viewInsets.bottom - mq.viewPadding.bottom);

    final phone = Stack(
      children: [
        Positioned.fill(child: MeshBackground(pause: s.moving, frost: s.frost)),
        Positioned.fill(
          bottom: kb,
          child: Stack(
            children: [
              // The tabs share one slot (in Home's place) and page sideways inside it.
              for (final id in viewIds)
                if (id == 'home')
                  Positioned.fill(
                    child: ViewSlot(
                      active: tabIds.contains(s.current),
                      child: _Tabs(typing: kb > 0),
                    ),
                  )
                else if (!tabIds.contains(id))
                  Positioned.fill(
                    child: ViewSlot(
                      active: s.current == id,
                      child: _Group(child: _screen(id)),
                    ),
                  ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 14,
                child: _AwayWhileTyping(
                  typing: kb > 0,
                  child: ListenableBuilder(
                    listenable: s.tabBar,
                    builder: (context, _) => GlassTabBar(active: s.activeTab, swipe: s.swipeTab, pages: s.pages, visible: !s.onAuth && !overlayIds.contains(s.current), squish: s.squish, onTap: s.tab),
                  ),
                ),
              ),
            ],
          ),
        ),
        ToastView(msg: s.toastMsg, on: s.toastOn, auth: s.onAuth),
        Positioned.fill(child: LoaderOverlay(on: s.busy)),
      ],
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (c.dark || s.splash ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _back(s);
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Scaffold(
              resizeToAvoidBottomInset: false,
              backgroundColor: c.base,
              body: SafeArea(
                maintainBottomViewPadding: true,
                child: LayoutBuilder(
                  builder: (context, box) {
                    if (box.maxWidth < 600) return phone;
                    // @media(min-width:600px): framed 390px phone on a tinted page.
                    return ColoredBox(
                      color: c.frameBg,
                      child: Center(
                        child: Container(
                          width: 390,
                          height: math.min(844, box.maxHeight - 40),
                          decoration: BoxDecoration(
                            color: c.base,
                            borderRadius: BorderRadius.circular(46),
                            boxShadow: [
                              BoxShadow(color: c.bezel, spreadRadius: 10),
                              BoxShadow(color: c.frameShadow, offset: const Offset(0, 40), blurRadius: 80, spreadRadius: -20),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: MediaQuery(
                            data: mq.copyWith(size: Size(390, math.min(844, box.maxHeight - 40))),
                            child: phone,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The app with the lock screen, the Recents cover and the splash over it. Locked, the app below can't be focused or read out.
class _Cover extends StatelessWidget {
  const _Cover({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Stack(fit: StackFit.expand, children: [
      ExcludeSemantics(excluding: s.locked, child: ExcludeFocus(excluding: s.locked, child: child)),
      s.locked ? LockScreen(state: s) : const SizedBox.shrink(), // same slot either way: the splash keeps its state
      // "Hide app in Recents" on, paused: the brand's colour hides dues and details in Recents' live card.
      s.away && s.hideRecents ?ColoredBox(color: BrandScope.of(context).palette.light.splashTop) : const SizedBox.shrink(),
      // Over the status and navigation bars too, like the native splash it follows.
      SplashOverlay(on: s.splash),
    ]);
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

/// The tabs in a [PageView]: swiping settles on a tab, and [AppState.show] moves the page.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.typing});
  final bool typing;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.depth != 0) return false; // a page's own vertical scroll, not the pager
        final p = s.pages.page;
        final onTabs = p != null && tabIds.contains(s.current);
        if (n is ScrollStartNotification) {
          s.moving.value = true;
          if (n.dragDetails != null && onTabs) s.swipeTab.value = s.current;
        } else if (n is ScrollUpdateNotification) {
          if (s.swipeTab.value != null && onTabs) s.swipeTab.value = tabIds[p.round().clamp(0, tabIds.length - 1)]; // iOS overscroll goes past the ends
        } else if (n is ScrollEndNotification) {
          if (onTabs && tabIds[p.round()] != s.current) s.show(tabIds[p.round()]);
          s.swipeTab.value = null;
          s.moving.value = false;
        }
        return false;
      },
      child: ValueListenableBuilder(
        valueListenable: s.frost,
        builder: (context, frost, pager) => FrostScope(frost: frost, ticks: s.pages, child: pager!),
        child: PageView(
          controller: s.pages,
          // The keyboard is up: a sideways drag must not change the tab while typing.
          physics: typing ? const NeverScrollableScrollPhysics() : null,
          allowImplicitScrolling: true,
          children: [for (final id in tabIds) _Group(child: _screen(id))],
        ),
      ),
    );
  }
}

/// One shared backdrop per view so its non-overlapping glass blurs in one pass.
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
    return BackdropGroup(backdropKey: _key, child: widget.child);
  }
}
