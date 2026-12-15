import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../screens/lock_screen.dart';
import '../tenant/launcher_icon.dart';
import '../theme/brand.dart';
import '../widgets/overlays.dart';
import '../widgets/splash.dart';
import 'app_state.dart';
import 'routes.dart';
import 'shell.dart';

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
  late final _gate = RouteGate(_state);
  late final _router = buildRouter(_state, _gate);

  /// The lock screen is a route. Opened with the app it is where the router starts; locking again later pushes it over
  /// whatever is open, and unlocking takes it away: the resident finds the screen as they left it.
  late var _lockUp = _state.locked;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _state.addListener(_offer);
    _state.addListener(_lock);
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

  /// The first sign-in asks once about biometric unlock. The router moves to Home a frame after signing in, and a sheet
  /// opened before that screen is up would go with the Login screen: wait for Home, then for a frame.
  void _offer() {
    if (!_state.bioOffer) return;
    if (_router.topPath != Paths.home) {
      _router.routerDelegate
        ..removeListener(_offer)
        ..addListener(_offer);
      return;
    }
    _router.routerDelegate.removeListener(_offer);
    _state.bioOffer = false;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        final ctx = _state.navigatorKey.currentState?.overlay?.context; // inside the navigator, so it finds it
        if (ctx != null) showBioOffer(ctx, _state);
      })
      ..scheduleFrame();
  }

  void _lock() {
    if (_state.locked == _lockUp) return;
    _lockUp = _state.locked;
    if (_lockUp) {
      _router.push(Paths.lock);
    } else {
      _router.canPop() ? _router.pop() : _router.go(Paths.home);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _state.removeListener(_offer);
    _state.removeListener(_lock);
    _brand.removeListener(_recents);
    _router.dispose();
    _gate.dispose();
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
        builder: (context, _) => MaterialApp.router(
          title: _brand.brand.name, // the society's name from the ERP (Recents), Infrasure's with none
          debugShowCheckedModeBanner: false,
          theme: theme(_brand.palette.light),
          darkTheme: theme(_brand.palette.dark),
          themeAnimationDuration: const Duration(milliseconds: 400),
          themeAnimationCurve: Curves.easeInOut,
          routerConfig: _router,
          // Above every route (sheets too): the toast and loader, then the Recents cover and the splash over everything.
          builder: (context, child) => AppScope(state: _state, child: _Cover(child: _Frame(router: _router, child: child!))),
        ),
      ),
    );
  }
}

/// `body` > `.phone` > `.app`: the routes with the toast and the loader over them; on a wide screen (`@media(min-width:600px)`)
/// all of it in a framed 390px phone on a tinted page.
class _Frame extends StatelessWidget {
  const _Frame({required this.router, required this.child});
  final GoRouter router;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.tokens;
    final mq = MediaQuery.of(context);
    final phone = DefaultTextStyle(
      style: Theme.of(context).textTheme.bodyMedium!,
      child: Stack(
        children: [
          Positioned.fill(child: child),
          // The toast sits above the tab bar when there is one in view.
          ListenableBuilder(
            listenable: router.routerDelegate,
            builder: (context, _) => ToastView(msg: s.toastMsg, on: s.toastOn, auth: !tabPaths.contains(router.topPath)),
          ),
          Positioned.fill(child: LoaderOverlay(on: s.busy)),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < 600) return phone;
        final h = math.min(844.0, box.maxHeight - 40);
        return ColoredBox(
          color: c.frameBg,
          child: Center(
            child: Container(
              width: 390,
              height: h,
              decoration: BoxDecoration(
                color: c.base,
                borderRadius: BorderRadius.circular(46),
                boxShadow: [
                  BoxShadow(color: c.bezel, spreadRadius: 10),
                  BoxShadow(color: c.frameShadow, offset: const Offset(0, 40), blurRadius: 80, spreadRadius: -20),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: MediaQuery(data: mq.copyWith(size: Size(390, h)), child: phone),
            ),
          ),
        );
      },
    );
  }
}

/// The app with the Recents cover and the splash over it.
class _Cover extends StatelessWidget {
  const _Cover({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Stack(fit: StackFit.expand, children: [
      child,
      // "Hide app in Recents" on, paused: the brand's colour hides dues and details in Recents' live card.
      s.away && s.hideRecents ? ColoredBox(color: BrandScope.of(context).palette.light.splashTop) : const SizedBox.shrink(),
      // Over the status and navigation bars too, like the native splash it follows.
      SplashOverlay(on: s.splash),
    ]);
  }
}
