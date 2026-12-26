import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/css.dart';
import '../screens/approvals_screen.dart';
import '../screens/bookings_screen.dart';
import '../screens/committee_screen.dart';
import '../screens/tenants_screen.dart';
import '../screens/community_screen.dart';
import '../screens/financial_year.dart';
import '../screens/find_community_screen.dart';
import '../screens/helpdesk_screen.dart';
import '../screens/home_screen.dart';
import '../screens/lock_screen.dart';
import '../screens/login_screen.dart';
import '../screens/maintenance_screen.dart';
import '../screens/my_building_screen.dart';
import '../screens/modules.dart';
import '../screens/new_ticket_screen.dart';
import '../screens/notifications_screen.dart';
import '../screens/otp_screen.dart';
import '../screens/post_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/register_community_screen.dart';
import '../screens/register_screen.dart';
import '../screens/search_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/ticket_screen.dart';
import '../tenant/permissions.dart';
import '../widgets/app_page.dart';
import 'app_state.dart';
import 'shell.dart';

/// Every address in the app. Screens opened from a tab are children of it, so a link straight to one has the tab
/// under it. Links to them work the same from a push notification.
abstract final class Paths {
  static const home = '/', community = '/community', profile = '/profile', settings = '/settings';
  static const helpdesk = '/helpdesk', helpdeskNew = '/helpdesk/new';
  static String ticket(String id) => '/helpdesk/ticket/${Uri.encodeComponent(id)}';
  static const maintenance = '/maintenance', notifications = '/notifications', search = '/search';
  static String module(AppModule m) => '/module/${m.key}';
  static String post(String id) => '/community/post/${Uri.encodeComponent(id)}';
  static const password = '/settings/password', linkedAccounts = '/settings/linked-accounts', financialYear = '/settings/financial-year';

  // Not signed in: the sign-in group, and the lock screen over a kept session.
  static const register = '/register', findCommunity = '/register/find', registerCommunity = '/register/new';
  static const login = '/login', otp = '/login/otp', reset = '/login/reset';
  static const lock = '/lock';
}

extension TopPath on GoRouter {
  /// The address of the screen on top, a pushed one included.
  String get topPath => routerDelegate.currentConfiguration.last.matchedLocation;
}

/// Fires only when the society or the session appears or goes: those move the app between the sign-in group and
/// the tabs. (The app's state changes all the time; the router must not look again at each one.)
class RouteGate extends ChangeNotifier {
  RouteGate(this._s) {
    _s.addListener(_check);
  }
  final AppState _s;
  late var _last = _key;
  String get _key => '${_s.client != null}/${_s.session != null}';

  void _check() {
    if (_key == _last) return;
    _last = _key;
    notifyListeners();
  }

  @override
  void dispose() {
    _s.removeListener(_check);
    super.dispose();
  }
}

/// The routes and who may be where: no society, then Register; no session, then Login; signed in, never on those.
/// A phone that was locked when the app opened starts on the lock screen; locking again later is pushed over
/// whatever is open (see the app), so nothing the resident was doing is lost.
GoRouter buildRouter(AppState s, RouteGate gate) {
  return GoRouter(
    navigatorKey: s.navigatorKey,
    initialLocation: s.locked ? Paths.lock : Paths.home,
    refreshListenable: gate,
    redirect: (context, st) {
      final at = st.uri.path;
      if (s.client == null) return at.startsWith(Paths.register) ? null : Paths.register;
      if (s.session == null) return at.startsWith(Paths.login) ? null : Paths.login;
      if (at.startsWith(Paths.register) || at.startsWith(Paths.login)) return Paths.home;
      return null;
    },
    onException: (context, st, router) => router.go(Paths.home),
    routes: [
      StatefulShellRoute(
        pageBuilder: (context, st, shell) => _fade(st, shell),
        navigatorContainerBuilder: (context, shell, children) => TabShell(shell: shell, children: children),
        branches: [
          StatefulShellBranch(preload: true, routes: [
            GoRoute(path: Paths.home, builder: (_, _) => const HomeScreen(), routes: [
              GoRoute(path: 'maintenance', parentNavigatorKey: s.navigatorKey, pageBuilder: (_, st) => _slide(st, const ModuleGate(module: AppModule.myMaintenance, child: MaintenanceScreen()))),
              GoRoute(path: 'module/:key', parentNavigatorKey: s.navigatorKey, pageBuilder: (_, st) {
                final m = AppModule.byKey(st.pathParameters['key']);
                return _slide(st, m == null ? const ComingSoon(title: 'Not found', sub: '') : ModuleGate(module: m, child: _moduleScreen(m)));
              }),
              GoRoute(path: 'helpdesk', parentNavigatorKey: s.navigatorKey, pageBuilder: (_, st) => _slide(st, const HelpdeskScreen()), routes: [
                GoRoute(path: 'new', parentNavigatorKey: s.navigatorKey, pageBuilder: (_, st) => _slide(st, const NewTicketScreen())),
                GoRoute(path: 'ticket/:id', parentNavigatorKey: s.navigatorKey, pageBuilder: (_, st) => _slide(st, TicketScreen(id: st.pathParameters['id']!))),
              ]),
              GoRoute(path: 'notifications', parentNavigatorKey: s.navigatorKey, pageBuilder: (_, st) => _slide(st, const NotificationsScreen())),
              GoRoute(path: 'search', parentNavigatorKey: s.navigatorKey, pageBuilder: (_, st) => _slide(st, const SearchScreen())),
            ]),
          ]),
          StatefulShellBranch(preload: true, routes: [
            GoRoute(path: Paths.community, builder: (_, _) => const CommunityScreen(), routes: [
              GoRoute(path: 'post/:id', parentNavigatorKey: s.navigatorKey, pageBuilder: (_, st) => _slide(st, PostScreen(id: st.pathParameters['id']!))),
            ]),
          ]),
          StatefulShellBranch(preload: true, routes: [GoRoute(path: Paths.profile, builder: (_, _) => const ModuleGate(module: AppModule.myProfile, tab: true, child: ProfileScreen()))]),
          StatefulShellBranch(preload: true, routes: [
            GoRoute(path: Paths.settings, builder: (_, _) => const SettingsScreen(), routes: [
              GoRoute(path: 'password', parentNavigatorKey: s.navigatorKey, pageBuilder: (_, st) => _slide(st, const ComingSoon(title: 'Change password', sub: 'Keep your account safe'))),
              GoRoute(path: 'linked-accounts', parentNavigatorKey: s.navigatorKey, pageBuilder: (_, st) => _slide(st, const ComingSoon(title: 'Linked accounts', sub: 'Switch between flats'))),
              GoRoute(path: 'financial-year', parentNavigatorKey: s.navigatorKey, pageBuilder: (_, st) => _slide(st, const FinancialYearScreen())),
            ]),
          ]),
        ],
      ),
      GoRoute(path: Paths.register, pageBuilder: (_, st) => _fade(st, const RegisterScreen()), routes: [
        GoRoute(path: 'find', pageBuilder: (_, st) => _slide(st, const FindCommunityScreen())),
        GoRoute(path: 'new', pageBuilder: (_, st) => _slide(st, const RegisterCommunityScreen())),
      ]),
      GoRoute(path: Paths.login, pageBuilder: (_, st) => _fade(st, const LoginScreen()), routes: [
        GoRoute(path: 'otp', pageBuilder: (_, st) => _slide(st, const OtpScreen(reset: false))),
        GoRoute(path: 'reset', pageBuilder: (_, st) => _slide(st, const OtpScreen(reset: true))),
      ]),
      GoRoute(
        path: Paths.lock,
        pageBuilder: (context, st) => _fade(st, const LockScreen(), back: () {
          if (s.backLeavesLock) SystemNavigator.pop(); // the lock has no back: leave the app
        }),
      ),
    ],
  );
}

/// The screen of a module that has one; "Coming soon" for the rest.
Widget _moduleScreen(AppModule m) => switch (m) {
      AppModule.myBuilding => const MyBuildingScreen(),
      AppModule.myCommittee => const CommitteeScreen(),
      AppModule.myTenants => const TenantsScreen(),
      AppModule.myBookings => const BookingsScreen(),
      AppModule.myApprovals => const ApprovalsScreen(),
      _ => ModuleSoonScreen(m),
    };

/// A screen that replaces the one before it (the tabs, the sign-in screens): they cross-fade.
Page<void> _fade(GoRouterState st, Widget child, {VoidCallback? back}) => CustomTransitionPage<void>(
      key: st.pageKey,
      transitionDuration: const Duration(milliseconds: 300),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      transitionsBuilder: (context, animation, _, child) => FadeTransition(opacity: CurvedAnimation(parent: animation, curve: Ease.css), child: child),
      child: _Guard(onBack: back, canPop: back == null, child: child),
    );

/// A screen opened from another: slides in over it, and Back (button, edge swipe or the phone's) slides it out.
Page<void> _slide(GoRouterState st, Widget child) => MaterialPage<void>(key: st.pageKey, child: _Guard(child: child));

/// Back does nothing while the loader is up (a lookup or sign-in is running).
class _Guard extends StatelessWidget {
  const _Guard({required this.child, this.onBack, this.canPop = true});
  final Widget child;
  final VoidCallback? onBack;
  final bool canPop;

  @override
  Widget build(BuildContext context) {
    final busy = AppScope.of(context).busy;
    return PopScope(
      canPop: canPop && !busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy) onBack?.call();
      },
      child: child,
    );
  }
}
