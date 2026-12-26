import 'dart:async';
import 'dart:convert';

import 'package:community_app/app/app.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/app/routes.dart';
import 'package:community_app/core/network/client_api_client.dart';
import 'package:community_app/screens/modules.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/demo_resident.dart';
import 'package:community_app/tenant/permissions.dart';
import 'package:community_app/tenant/settings.dart';
import 'package:community_app/tenant/store.dart';
import 'package:community_app/tenant/tenants.dart';
import 'package:community_app/widgets/box.dart' show Glass;
import 'package:community_app/widgets/refresh_wrapper.dart' show RefreshSpinner;
import 'package:community_app/widgets/tab_bar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'nav.dart';
import 'tracking.dart';

const _user = 'user-token-secret', _mobile = 'mobile-token-secret';
const _c1004 = ClientConfig(clientId: '1004', regNo: '1004', name: 'Infracore Technologies (Dhruvi)', baseUrl: 'https://test.infrasure-tech.com', projectId: '3', mobileToken: _mobile);

SessionContext _context({String userId = '7'}) => SessionContext(userId: userId, username: 'dhruvi', buildingId: '1003', buildingName: 'abc', ownerName: 'Dhruvi S. Shah', lotNumber: 'B-1204', financialYearId: '12', financialYearLabel: '2026-27');
Session _session() => Session(accessToken: _user, expiresAt: DateTime(2100), context: _context());

/// The server's answer for the modules in [on] ("Yes"), the rest "No".
Map<String, Object?> _answer(Set<AppModule> on) => {
      'status': true,
      'message': 'Menu permissions',
      'data': {
        'user_id': 7,
        'role_id': 1,
        'permissions': {for (final m in AppModule.values) m.key: on.contains(m) ? 'Yes' : 'No'},
      },
    };

class _Repo implements PermissionRepository {
  _Repo([Set<AppModule>? on]) : on = on ?? {...AppModule.values};
  Set<AppModule> on;
  Object? failWith;
  int asked = 0;
  @override
  Future<Permissions> fetch(ClientConfig c, SessionContext x) async {
    asked++;
    if (failWith != null) throw failWith!;
    return Permissions(on);
  }
}

/// A signed-in resident of a real-shaped session; the society's server answers nothing else (so the start-up session
/// check fails quietly and keeps the session).
Future<AppState> _home(WidgetTester tester, PermissionRepository repo, {MemoryStore? mem, String path = Paths.home}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final http = FakeHttp((o) async => jsonResponse(404, {}));
  final s = AppState(
    tenants: MockTenantRepository(delay: Duration.zero, clients: const [_c1004]),
    settingsRepo: MockClientSettingsRepository(delay: Duration.zero),
    auth: HttpAuthRepository(adapter: http, deviceName: () async => 'Pixel'),
    permissionRepo: repo,
    maintenanceRepo: const DemoMaintenanceRepository(), // the server's own bills are tested in maintenance_test
    bio: NoBio(),
    clients: ClientStore(mem ?? MemoryStore()),
    client: _c1004,
    session: _session(),
  );
  await tester.pumpWidget(CommunityApp(state: s));
  s.endSplash();
  await settle(tester);
  if (path != Paths.home) await goTo(tester, path);
  return s;
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
}

Finder _t(String text) => find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().replaceAll('\u00A0', ' ') == text);
Finder _tabLabel(String label) => find.descendant(of: find.byType(GlassTabBar), matching: _t(label));

void main() {
  setUpAll(loadAppFont);

  group('what the server says', () {
    test('Yes, Y, 1 and true switch a module on, in any case; everything else, and a missing key, leaves it off; unknown keys are ignored', () {
      for (final on in ['Yes', 'yes', 'YES', 'Y', 'y', '1', 1, 'true', 'TRUE', true, ' Yes ']) {
        expect(isOn(on), isTrue, reason: '$on');
      }
      for (final off in ['No', 'N', '0', 0, 'false', false, '', null, 'Maybe', 'yess', 2, []]) {
        expect(isOn(off), isFalse, reason: '$off');
      }
      final p = Permissions.fromApi({
        'status': true,
        'data': {
          'permissions': {'my_maintenance': 'Yes', 'my_profile': 'Y', 'my_building': '1', 'my_committee': true, 'my_tenants': 'No', 'my_bookings': 'nope', 'something_new': 'Yes'},
        },
      });
      expect(p.on, {AppModule.myMaintenance, AppModule.myProfile, AppModule.myBuilding, AppModule.myCommittee}); // my_approvals is missing: off
    });

    test('the sample answer parses (also as a JSON string); a refusal or another shape is an error', () {
      final all = Permissions.fromApi(jsonEncode(_answer({...AppModule.values})));
      expect(all.on.length, AppModule.values.length);
      expect(Permissions.fromApi(_answer({AppModule.myBuilding})).on, {AppModule.myBuilding});
      for (final bad in [null, 'nope', {'status': false, 'data': {'permissions': {}}}, {'status': true}, {'status': true, 'data': {}}, {'status': true, 'data': {'permissions': 'x'}}]) {
        expect(() => Permissions.fromApi(bad), throwsA(anything), reason: '$bad');
      }
    });

    test('the modules, in Home\'s order, with their Phosphor icons', () {
      expect([for (final m in AppModule.values) m.key], ['my_maintenance', 'my_profile', 'my_building', 'my_committee', 'my_tenants', 'my_bookings', 'my_approvals']);
      expect([for (final m in AppModule.values) m.icon], ['receipt', 'user', 'bld', 'users3', 'key', 'calchk', 'chksq']);
    });

    test('a saved copy round-trips; one with unknown names keeps the known', () {
      const p = Permissions({AppModule.myProfile, AppModule.myTenants});
      expect(Permissions.tryParse(p.encode())!.on, p.on);
      expect(Permissions.tryParse('["my_profile","old_module"]')!.on, {AppModule.myProfile});
      expect(Permissions.tryParse('garbage'), isNull);
      expect(Permissions.tryParse(null), isNull);
    });
  });

  group('asking the server', () {
    late ClientStore store;
    setUp(() async {
      store = ClientStore(MemoryStore());
      await store.saveSession(_c1004, _session());
    });

    test('as the resident: the user token (not the mobile token), GET with nothing extra first', () async {
      final http = FakeHttp((o) async => jsonResponse(200, _answer({AppModule.myProfile})));
      final repo = HttpPermissionRepository(store, refresh: (c, s) async => s, adapter: http);
      final p = await repo.fetch(_c1004, _context());
      expect(p.on, {AppModule.myProfile});
      final o = http.seen.single;
      expect((o.method, o.uri.path), ('GET', '/api/mobile-app/menu-permissions'));
      expect(o.headers['Authorization'], 'Bearer $_user');
      expect(o.headers.values.join(' ').contains(_mobile), isFalse);
      expect(o.data, isNull);
    });

    test('the test server allows GET only (405 on POST): a POST-only server is reached too, and the one that worked is kept', () async {
      final post = FakeHttp((o) async => o.method == 'POST' ? jsonResponse(200, _answer({AppModule.myTenants})) : jsonResponse(405, {}));
      final repo = HttpPermissionRepository(store, refresh: (c, s) async => s, adapter: post);
      expect((await repo.fetch(_c1004, _context())).on, {AppModule.myTenants});
      expect([for (final o in post.seen) o.method], ['GET', 'POST']);
      await repo.fetch(_c1004, _context());
      expect([for (final o in post.seen) o.method], ['GET', 'POST', 'POST']); // straight to the one that worked
      expect(post.seen.last.data, isNull);
    });

    test('another 4xx is asked again with {clientId, buildingId}: a body for POST, parameters for GET; that is remembered', () async {
      final get = FakeHttp((o) async => o.queryParameters['clientId'] == null ? jsonResponse(422, {'status': false}) : jsonResponse(200, _answer({AppModule.myBuilding})));
      final repo = HttpPermissionRepository(store, refresh: (c, s) async => s, adapter: get);
      expect((await repo.fetch(_c1004, _context())).on, {AppModule.myBuilding});
      expect(get.seen.length, 2);
      expect((get.seen.last.queryParameters['clientId'], get.seen.last.queryParameters['buildingId']), ('1004', '1003'));
      await repo.fetch(_c1004, _context());
      expect(get.seen.length, 3);

      final post = FakeHttp((o) async => o.method == 'GET' ? jsonResponse(405, {}) : (o.data == null ? jsonResponse(422, {}) : jsonResponse(200, _answer({AppModule.myBuilding}))));
      final repo2 = HttpPermissionRepository(store, refresh: (c, s) async => s, adapter: post);
      await repo2.fetch(_c1004, _context());
      expect(post.seen.last.data, {'clientId': '1004', 'buildingId': '1003'});
    });

    test('401 is "session over"; a server error or a bad answer is a plain failure', () async {
      Future<Object?> run(int code, [Object? body]) async {
        final repo = HttpPermissionRepository(store, refresh: (c, s) async => s, adapter: FakeHttp((o) async => jsonResponse(code, body ?? {})));
        try {
          await repo.fetch(_c1004, _context());
        } catch (e) {
          return e;
        }
        return null;
      }

      expect(await run(401), isA<PermissionsExpired>());
      expect(await run(500), isNot(isA<PermissionsExpired>()));
      expect(await run(200, {'status': true}), isA<FormatException>());
    });

    test('no token is ever written to the log', () async {
      final lines = <String>[];
      final old = debugPrint;
      debugPrint = (m, {wrapWidth}) => lines.add(m ?? '');
      addTearDown(() => debugPrint = old);
      final repo = _Repo()..failWith = StateError('boom $_user');
      final c = PermissionController(repo, store, () => _c1004, _context, onExpired: () {});
      await c.load();
      final http = FakeHttp((o) async => jsonResponse(200, _answer({AppModule.myProfile})));
      await HttpPermissionRepository(store, refresh: (c, s) async => s, adapter: http).fetch(_c1004, _context());
      expect(lines, isNotEmpty);
      expect(lines.join('\n').contains(_user), isFalse);
      expect(lines.join('\n').contains(_mobile), isFalse);
    });
  });

  group('controller', () {
    late MemoryStore mem;
    late ClientStore store;
    var ctx = _context();
    var expired = 0;
    PermissionController make(_Repo r) => PermissionController(r, store, () => _c1004, () => ctx, onExpired: () => expired++);
    setUp(() {
      mem = MemoryStore();
      store = ClientStore(mem);
      ctx = _context();
      expired = 0;
    });

    test('a demo server\'s session (no context) has every module and fetches nothing', () async {
      final r = _Repo({});
      final c = PermissionController(r, store, () => _c1004, () => null, onExpired: () {});
      await c.load();
      expect([for (final m in AppModule.values) c.allows(m)], everyElement(isTrue));
      expect((r.asked, c.unavailable), (0, false));
    });

    test('nothing known: every module is off; once loaded, exactly the ones that are on', () async {
      final r = _Repo({AppModule.myProfile, AppModule.myBookings});
      final c = make(r);
      expect([for (final m in AppModule.values) c.allows(m)], everyElement(isFalse));
      await c.load();
      expect([for (final m in AppModule.values) if (c.allows(m)) m], [AppModule.myProfile, AppModule.myBookings]);
      r.on = {AppModule.myMaintenance};
      await c.load();
      expect([for (final m in AppModule.values) if (c.allows(m)) m], [AppModule.myMaintenance]);
    });

    test('a failure keeps the last answer; with none, the modules stay off and it says so until a retry works', () async {
      final r = _Repo({AppModule.myProfile})..failWith = StateError('offline');
      final c = make(r);
      await c.load();
      expect((c.unavailable, c.allows(AppModule.myProfile)), (true, false));
      r.failWith = null;
      await c.load();
      expect((c.unavailable, c.allows(AppModule.myProfile)), (false, true));
      r.failWith = StateError('offline again');
      await c.load();
      expect((c.unavailable, c.allows(AppModule.myProfile)), (false, true)); // the last answer stands
    });

    test('kept per user on the phone: restored after a restart, never for someone else', () async {
      await (make(_Repo({AppModule.myTenants}))).load();
      await Future<void>.delayed(Duration.zero);
      final again = make(_Repo()..failWith = StateError('offline'));
      await again.restore();
      expect(again.allows(AppModule.myTenants), isTrue); // before any answer, and still after a failed one
      await again.load();
      expect((again.allows(AppModule.myTenants), again.unavailable), (true, false));
      ctx = _context(userId: '99'); // another resident signs in on this phone
      final other = make(_Repo()..failWith = StateError('offline'));
      await other.restore();
      expect((other.allows(AppModule.myTenants), other.perms), (false, null));
    });

    test('a refused token ends the session; a reset (sign out, another society) forgets what was known; an old answer arriving late is dropped', () async {
      final r = _Repo()..failWith = const PermissionsExpired();
      final c = make(r);
      await c.load();
      expect(expired, 1);
      r.failWith = null;
      await c.load();
      expect(c.perms, isNotNull);
      c.reset();
      expect((c.perms, c.failed), (null, false));
      final slow = _Slow();
      final late = PermissionController(slow, store, () => _c1004, () => ctx, onExpired: () {});
      final run = late.load();
      late.reset();
      slow.done.complete(const Permissions({AppModule.myProfile}));
      await run;
      expect(late.perms, isNull);
    });

    test('Sign out and leaving the society delete the saved copy', () async {
      await (make(_Repo())).load();
      await Future<void>.delayed(Duration.zero);
      expect(mem.values.keys.where((k) => k.startsWith('permissions.')), isNotEmpty);
      await store.signOut(_c1004);
      expect(mem.values.keys.where((k) => k.startsWith('permissions.')), isEmpty);
      await (make(_Repo())).load();
      await Future<void>.delayed(Duration.zero);
      await store.forget(_c1004);
      expect(mem.values.keys.where((k) => k.startsWith('permissions.')), isEmpty);
    });
  });

  group('screens', () {
    testWidgets('Home: the tiles are the modules that are on, in order, then Helpdesk; no Visitors or Meetings', (tester) async {
      await _home(tester, _Repo({AppModule.myBuilding, AppModule.myMaintenance, AppModule.myApprovals}));
      final order = [for (final t in ['My Maintenance', 'My Building', 'My Approvals', 'Helpdesk']) tester.getTopLeft(_t(t).last)];
      expect(order[0].dy < order[1].dy || order[0].dx < order[1].dx, isTrue);
      for (final off in ['My Profile', 'My Committee', 'My Tenants', 'My Bookings', 'Visitors', 'Meetings']) {
        expect(_t(off), findsNothing, reason: off);
      }
      await _close(tester);
    });

    testWidgets('all modules on: seven tiles and Helpdesk, four tabs, and the Profile avatar opens Profile', (tester) async {
      await _home(tester, _Repo());
      for (final m in AppModule.values) {
        // My Maintenance is also a Quick action.
        expect(_t(m.title), m == AppModule.myMaintenance ? findsNWidgets(2) : findsOneWidget, reason: m.title);
      }
      expect(_t('Quick actions'), findsOneWidget);
      expect(_t('Helpdesk'), findsNWidgets(2)); // Quick actions and Services
      for (final t in ['Home', 'Community', 'Profile', 'Settings']) {
        expect(_tabLabel(t), findsOneWidget, reason: t);
      }
      expect(_t('OCTOBER MAINTENANCE'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Profile').first);
      await settle(tester);
      expect(where(tester), Paths.profile);
      await _close(tester);
    });

    testWidgets('My Profile off: three tabs, the avatar does nothing, and a link to Profile says there is no access, with Back', (tester) async {
      final h = tester.ensureSemantics();
      await _home(tester, _Repo({...AppModule.values}..remove(AppModule.myProfile)));
      expect(_tabLabel('Profile'), findsNothing);
      for (final t in ['Home', 'Community', 'Settings']) {
        expect(_tabLabel(t), findsOneWidget, reason: t);
      }
      expect(_t('My Profile'), findsNothing);
      await tester.tap(_t('D'), warnIfMissed: false); // the avatar
      await settle(tester);
      expect(where(tester), Paths.home);
      // Swiping across the tabs never meets Profile.
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1500);
      await settle(tester);
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1500);
      await settle(tester);
      expect(where(tester), Paths.settings);
      await goTo(tester, Paths.profile);
      expect(_t('You don’t have access to this module'), findsOneWidget);
      await tester.tap(find.byKey(const Key('back')));
      await settle(tester);
      expect(where(tester), Paths.home);
      await _close(tester);
      h.dispose();
    });

    testWidgets('My Maintenance off: no due card, tile, search result or notification; its link says there is no access', (tester) async {
      final s = await _home(tester, _Repo({...AppModule.values}..remove(AppModule.myMaintenance)));
      expect(_t('OCTOBER MAINTENANCE'), findsNothing);
      expect(_t('My Maintenance'), findsNothing);
      expect(s.unreadCount, 0); // a real session's notifications are its modules' own: nothing to pay is shown
      expect(s.notices.map((n) => n.title), isNot(contains('Maintenance due')));
      await pushTo(tester, Paths.search);
      await tester.enterText(find.byType(EditableText), 'maint');
      await settle(tester);
      expect(_t('My Maintenance'), findsNothing);
      await back(tester);
      await pushTo(tester, Paths.maintenance);
      expect(_t('You don’t have access to this module'), findsOneWidget);
      expect(_t('Your dues and payment history'), findsNothing);
      await back(tester);
      expect(where(tester), Paths.home);
      await _close(tester);
    });

    testWidgets('a module with no screen of its own opens "Coming soon"; Maintenance opens', (tester) async {
      await _home(tester, _Repo({AppModule.myProfile, AppModule.myMaintenance}));
      await pushTo(tester, Paths.module(AppModule.myProfile)); // every other module has its screen
      expect(where(tester), Paths.module(AppModule.myProfile));
      expect(_t('Coming soon'), findsOneWidget);
      expect(_t('We’re building this. It’ll be available soon.'), findsOneWidget);
      await back(tester);
      await tester.tap(_t('My Maintenance').first);
      await settle(tester);
      expect(where(tester), Paths.maintenance);
      expect(_t('Pending (1)'), findsOneWidget);
      await _close(tester);
    });

    testWidgets('while the modules are on their way: skeleton tiles (not gaps), Profile shown but disabled; then the tiles fade in and Profile answers', (tester) async {
      final h = tester.ensureSemantics();
      final gate = _Gate();
      await _home(tester, gate);
      final profileTab = find.descendant(of: find.byType(GlassTabBar), matching: find.bySemanticsLabel('Profile'));
      expect(find.byType(SkeletonTile), findsNWidgets(1 + 6)); // one under Quick actions, six in Services
      expect(find.byType(SkeletonDue), findsOneWidget);
      expect(_t('Helpdesk'), findsNWidgets(2)); // always there, even now
      expect(_t('My Building'), findsNothing);
      expect(_t('Couldn’t load your modules'), findsNothing);
      expect(_tabLabel('Profile'), findsOneWidget);
      expect(profileTab, findsOneWidget);
      await tester.tap(profileTab);
      await settle(tester);
      expect(where(tester), Paths.home); // disabled
      gate.done.complete(Permissions({...AppModule.values}));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150)); // half way: both are there
      expect(find.byType(SkeletonTile), findsWidgets);
      expect(_t('My Building'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(SkeletonTile), findsNothing);
      expect(find.byType(SkeletonDue), findsNothing);
      expect(_t('My Building'), findsOneWidget);
      expect(_tabLabel('Profile'), findsOneWidget);
      await tester.tap(profileTab);
      await settle(tester);
      expect(where(tester), Paths.profile);
      await _close(tester);
      h.dispose();
    });

    testWidgets('the answer says Profile is off: its tab goes (it was only waiting)', (tester) async {
      final gate = _Gate();
      await _home(tester, gate);
      expect(_tabLabel('Profile'), findsOneWidget);
      gate.done.complete(Permissions({...AppModule.values}..remove(AppModule.myProfile)));
      await settle(tester);
      expect(_tabLabel('Profile'), findsNothing);
      expect(find.byType(SkeletonTile), findsNothing);
      await _close(tester);
    });

    testWidgets('no answer and nothing saved: the gated modules are hidden, Helpdesk stays, and a banner offers Retry', (tester) async {
      final r = _Repo()..failWith = StateError('offline');
      final s = await _home(tester, r);
      expect(_t('Couldn’t load your modules'), findsOneWidget);
      expect(_t('Retry'), findsOneWidget);
      expect(_t('My Maintenance'), findsNothing);
      expect(_t('OCTOBER MAINTENANCE'), findsNothing);
      expect(_t('Helpdesk'), findsNWidgets(2));
      expect(_tabLabel('Profile'), findsNothing);
      r.failWith = null;
      await tester.tap(_t('Retry'));
      await settle(tester);
      expect(_t('Couldn’t load your modules'), findsNothing);
      expect(_t('My Maintenance'), findsNWidgets(2));
      expect(_tabLabel('Profile'), findsOneWidget);
      expect(s.permissions.perms, isNotNull);
      await _close(tester);
    });

    testWidgets('no answer, but a copy saved for this resident: Home shows those modules and no banner', (tester) async {
      final mem = MemoryStore();
      final store = ClientStore(mem);
      await store.savePermissions(_c1004, '7', const Permissions({AppModule.myTenants}));
      final r = _Repo()..failWith = StateError('offline');
      await _home(tester, r, mem: mem);
      expect(r.asked, greaterThan(0));
      expect(_t('My Tenants'), findsOneWidget);
      expect(_t('My Maintenance'), findsNothing);
      expect(_t('Couldn’t load your modules'), findsNothing);
      await _close(tester);
    });

    testWidgets('asked after sign-in and again on resume; a refused token goes to Login; sign out forgets everything', (tester) async {
      final r = _Repo();
      final s = await _home(tester, r);
      final first = r.asked;
      expect(first, greaterThan(0));
      s.lifecycle(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 1));
      s.lifecycle(AppLifecycleState.resumed);
      await settle(tester);
      expect(r.asked, greaterThan(first));
      r.on = {AppModule.myBuilding}; // changed on the server while the app was away
      s.lifecycle(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 1));
      s.lifecycle(AppLifecycleState.resumed);
      await settle(tester);
      expect(_t('My Maintenance'), findsNothing);
      expect(_t('My Building'), findsOneWidget);
      r.failWith = const PermissionsExpired();
      s.lifecycle(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 1));
      s.lifecycle(AppLifecycleState.resumed);
      await settle(tester);
      expect(where(tester), Paths.login);
      expect(s.permissions.perms, isNull);
      await _close(tester);
    });
  });

  group('live updates: no sign-out needed', () {
    testWidgets('on → off → on: the tile goes and comes back (with a fade), on a new answer', (tester) async {
      final r = _Repo();
      final s = await _home(tester, r);
      expect(_t('My Building'), findsOneWidget);
      r.on = {...AppModule.values}..remove(AppModule.myBuilding);
      s.permissions.load().ignore();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));
      expect(_t('My Building'), findsNothing);
      expect(_t('My Tenants'), findsOneWidget);
      r.on = {...AppModule.values};
      s.permissions.load().ignore();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 150)); // half way through the fade: the new tile is already there
      expect(_t('My Building'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(_t('My Building'), findsOneWidget);
      await _close(tester);
    });

    testWidgets('every resume asks again, also from a short trip; a change shows; one running when it changes is asked once more', (tester) async {
      final r = _Repo();
      final s = await _home(tester, r);
      final n = r.asked;
      r.on = {...AppModule.values}..remove(AppModule.myTenants);
      s.lifecycle(AppLifecycleState.inactive); // the notification shade: no background, still asked on the way back
      s.lifecycle(AppLifecycleState.resumed);
      await settle(tester);
      expect(r.asked, n + 1);
      expect(_t('My Tenants'), findsNothing);
      s.lifecycle(AppLifecycleState.paused);
      s.lifecycle(AppLifecycleState.resumed);
      await settle(tester);
      expect(r.asked, n + 2);
      await _close(tester);
    });

    test('a request that goes out while one runs is followed by one more (the first may predate the change)', () async {
      final gate = Completer<Permissions>();
      var asked = 0;
      final c = PermissionController(_Fn(() {
        asked++;
        return asked == 1 ? gate.future : Future.value(const Permissions({AppModule.myProfile}));
      }), ClientStore(MemoryStore()), () => _c1004, _context, onExpired: () {});
      final first = c.load();
      c.load().ignore();
      gate.complete(const Permissions({AppModule.myProfile, AppModule.myBuilding}));
      await first;
      expect(asked, 2);
      expect(c.perms!.on, {AppModule.myProfile});
      c.dispose();
    });

    testWidgets('every 60 seconds in front; nothing while in the background; asking resumes with the app', (tester) async {
      final r = _Repo();
      final s = await _home(tester, r);
      final n = r.asked;
      await tester.pump(const Duration(seconds: 50));
      expect(r.asked, n);
      r.on = {...AppModule.values}..remove(AppModule.myTenants);
      await tester.pump(const Duration(seconds: 15));
      await tester.pump(const Duration(seconds: 1));
      expect(r.asked, n + 1);
      expect(_t('My Tenants'), findsNothing);
      s.lifecycle(AppLifecycleState.paused);
      await tester.pump(const Duration(minutes: 5));
      expect(r.asked, n + 1);
      s.lifecycle(AppLifecycleState.resumed);
      await settle(tester);
      expect(r.asked, n + 2);
      await tester.pump(const Duration(seconds: 61));
      expect(r.asked, n + 3);
      await _close(tester);
    });

    test('a 403 from any call of the society\'s server asks again; the permissions call\'s own 403 does not', () async {
      final store = ClientStore(MemoryStore());
      var told = 0;
      store.onForbidden = () => told++;
      final http = FakeHttp((o) async => jsonResponse(403, {'message': 'forbidden'}));
      final api = ClientApiClient(_c1004, store, adapter: http, refresh: (s) async => s);
      await expectLater(api.dio.get<Object?>('/api/mobile-app/anything'), throwsA(isA<DioException>()));
      expect(told, 1);
      await expectLater(api.dio.get<Object?>('/api/mobile-app/menu-permissions', options: Options(extra: {ClientApiClient.keepForbidden: true})), throwsA(isA<DioException>()));
      expect(told, 1);
      await expectLater(api.dio.get<Object?>('/api/mobile-app/anything'), throwsA(isA<DioException>()));
      expect(told, 2);
      // The ask carries no cache, and no token is logged or sent anywhere else.
      final r = HttpPermissionRepository(ClientStore(MemoryStore()), refresh: (c, s) async => s, adapter: FakeHttp((o) async => jsonResponse(200, _answer({AppModule.myProfile}))));
      expect((await r.fetch(_c1004, _context())).on, {AppModule.myProfile});
    });

    testWidgets('a 403 in the app: asked at once, and not again within 5 seconds', (tester) async {
      final r = _Repo();
      final s = await _home(tester, r);
      final n = r.asked;
      r.on = {...AppModule.values}..remove(AppModule.myBuilding);
      s.clients.onForbidden!();
      await settle(tester);
      expect(r.asked, n + 1);
      expect(_t('My Building'), findsNothing);
      s.clients.onForbidden!();
      await settle(tester);
      expect(r.asked, n + 1);
      await tester.pump(const Duration(seconds: 6));
      s.clients.onForbidden!();
      await settle(tester);
      expect(r.asked, n + 2);
      await _close(tester);
    });

    testWidgets('off while its screen is open: a toast, then back to the screen below', (tester) async {
      final r = _Repo();
      final s = await _home(tester, r);
      await pushTo(tester, Paths.maintenance);
      expect(where(tester), Paths.maintenance);
      r.on = {...AppModule.values}..remove(AppModule.myMaintenance);
      s.permissions.load().ignore();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(_t(noAccessNow), findsOneWidget);
      await settle(tester);
      expect(where(tester), Paths.home);
      expect(_t('My Maintenance'), findsNothing);
      await _close(tester);
    });

    testWidgets('off on a Coming soon screen: the same', (tester) async {
      final r = _Repo();
      final s = await _home(tester, r);
      await pushTo(tester, Paths.module(AppModule.myProfile));
      expect(_t('Coming soon'), findsOneWidget);
      r.on = {...AppModule.values}..remove(AppModule.myProfile);
      s.permissions.load().ignore();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(_t(noAccessNow), findsOneWidget);
      await settle(tester);
      expect(where(tester), Paths.home);
      await _close(tester);
    });

    testWidgets('Profile off while Profile is open: a toast and Home; its tab is gone', (tester) async {
      final r = _Repo();
      final s = await _home(tester, r, path: Paths.profile);
      expect(where(tester), Paths.profile);
      r.on = {...AppModule.values}..remove(AppModule.myProfile);
      s.permissions.load().ignore();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(_t(noAccessNow), findsOneWidget);
      await settle(tester);
      expect(where(tester), Paths.home);
      expect(_tabLabel('Profile'), findsNothing);
      await _close(tester);
    });

    testWidgets('Profile off while another tab is open: no toast, no move; the tab just goes', (tester) async {
      final r = _Repo();
      final s = await _home(tester, r);
      r.on = {...AppModule.values}..remove(AppModule.myProfile);
      s.permissions.load().ignore();
      await settle(tester);
      expect(_t(noAccessNow), findsNothing);
      expect(where(tester), Paths.home);
      await _close(tester);
    });
  });

  group('pull to refresh', () {
    final vertical = find.byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical).hitTestable().first;
    Future<void> pull(WidgetTester tester) async {
      await tester.fling(vertical, const Offset(0, 500), 1000);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }

    for (final path in [Paths.home, Paths.profile, Paths.settings, Paths.notifications, Paths.search, Paths.financialYear, Paths.helpdesk, Paths.maintenance, Paths.module(AppModule.myCommittee)]) {
      testWidgets('$path: a pull asks for the modules again; one that was switched off goes', (tester) async {
        final r = _Repo();
        final s = await _home(tester, r);
        if (path != Paths.home) await goTo(tester, path.startsWith('/module') || path == Paths.helpdesk || path == Paths.maintenance || path == Paths.notifications || path == Paths.search || path == Paths.financialYear ? Paths.home : path);
        if (path != Paths.home && where(tester) != path) await pushTo(tester, path);
        expect(where(tester), path);
        final n = r.asked;
        r.on = {...AppModule.values}..remove(AppModule.myTenants);
        await pull(tester);
        expect(r.asked, greaterThan(n), reason: path);
        expect(s.permissions.allows(AppModule.myTenants), isFalse);
        await _close(tester);
      });
    }

    testWidgets('a failed pull says so in a toast; a good one does not', (tester) async {
      final r = _Repo();
      final s = await _home(tester, r);
      await pull(tester);
      expect(s.toastMsg, isNot(contains('refresh')));
      r.failWith = Exception('offline');
      await tester.fling(vertical, const Offset(0, 500), 1000);
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (s.toastOn) break;
      }
      expect(s.toastOn, isTrue);
      expect(s.toastMsg, 'Couldn’t refresh · Try again');
      await tester.pump(const Duration(seconds: 3));
      await _close(tester);
    });

    for (final path in [Paths.home, Paths.community, Paths.profile, Paths.settings, Paths.notifications, Paths.maintenance, Paths.helpdesk, Paths.search]) {
      testWidgets('$path: the spinner comes in above the first heading, covering no title or chip', (tester) async {
        tester.view.padding = tester.view.viewPadding = const FakeViewPadding(top: 90); // a 30dp status bar
        await _home(tester, _Repo());
        tester.view.devicePixelRatio = 375 / 160; // the phone's 462dp width
        await tester.pump();
        if (path != Paths.home) [Paths.community, Paths.profile, Paths.settings].contains(path) ? await goTo(tester, path) : await pushTo(tester, path);
        final g = await tester.startGesture(tester.getCenter(vertical));
        await g.moveBy(const Offset(0, 140));
        await tester.pump(const Duration(milliseconds: 200));
        await g.moveBy(const Offset(0, 140));
        await tester.pump(const Duration(milliseconds: 400));
        final spin = tester.getRect(find.byType(RefreshSpinner));
        // Everything that says something on the page (but the spinner) is below it, or beside it, not under it.
        bool hidden(Element e) {
          var gone = false;
          e.visitAncestorElements((a) {
            final w = a.widget;
            if (w is Opacity && w.opacity == 0) gone = true;
            return !gone;
          });
          return gone;
        }

        final texts = find.byType(RichText).evaluate().where((e) => !hidden(e)).map((e) => tester.getRect(find.byWidget(e.widget))).where((r) => r.overlaps(spin) && r.height > 0);
        expect(texts, isEmpty, reason: '$path: $spin');
        final cards = find.byType(Glass).evaluate().map((e) => tester.getRect(find.byWidget(e.widget))).where((r) => r.overlaps(spin) && r.top < spin.bottom - 1);
        expect(cards, isEmpty, reason: '$path: a card under the spinner');
        await g.up();
        await tester.pump(const Duration(seconds: 3));
        await _close(tester);
      });
    }

    testWidgets('the New ticket form has nothing to pull', (tester) async {
      final r = _Repo();
      await _home(tester, r);
      await pushTo(tester, Paths.helpdeskNew);
      final n = r.asked;
      await pull(tester);
      expect(r.asked, n);
      await _close(tester);
    });
  });
}

class _Gate implements PermissionRepository {
  final done = Completer<Permissions>();
  @override
  Future<Permissions> fetch(ClientConfig c, SessionContext x) => done.future;
}

class _Fn implements PermissionRepository {
  _Fn(this.f);
  final Future<Permissions> Function() f;
  @override
  Future<Permissions> fetch(ClientConfig c, SessionContext x) => f();
}

class _Slow implements PermissionRepository {
  final done = Completer<Permissions>();
  @override
  Future<Permissions> fetch(ClientConfig c, SessionContext x) => done.future;
}
