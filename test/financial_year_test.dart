import 'package:community_app/app/app.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/app/routes.dart';
import 'package:community_app/core/network/client_api_client.dart';
import 'package:community_app/feed/feed.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/financial_years.dart';
import 'package:community_app/tenant/settings.dart';
import 'package:community_app/tenant/store.dart';
import 'package:community_app/tenant/tenants.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'nav.dart';
import 'tracking.dart';

const _user = 'user-token-secret';
const _c1004 = ClientConfig(clientId: '1004', regNo: '1004', name: 'Infracore Technologies (Dhruvi)', baseUrl: 'https://test.infrasure-tech.com', projectId: '3', mobileToken: 'mobile-token');
const _y26 = FinancialYear(id: '12', label: '2026-27'), _y25 = FinancialYear(id: '11', label: '2025-26'), _y24 = FinancialYear(id: '10', label: '2024-25');

SessionContext _context({String? fyId = '12', String? fyLabel = '2026-27'}) =>
    SessionContext(userId: '7', username: 'dhruvi', buildingId: '1003', buildingNumber: '5', buildingName: 'abc', ownerName: 'Dhruvi S. Shah', lotNumber: 'B-1204', financialYearId: fyId, financialYearLabel: fyLabel);

Session _session({SessionContext? context}) => Session(accessToken: _user, expiresAt: DateTime(2100), context: context ?? _context());

/// A list a test controls, for the day the server has one.
class _Years implements FinancialYearRepository {
  _Years(this.years);
  List<FinancialYear> years;
  bool down = false;
  int calls = 0;
  @override
  Future<List<FinancialYear>> fetch(ClientConfig c, SessionContext x) async {
    calls++;
    if (down) throw StateError('no list');
    return years;
  }
}

/// A feed that counts how often its first page is asked for.
class _CountingFeed extends MockFeedRepository {
  _CountingFeed() : super(delay: Duration.zero);
  int lists = 0;
  @override
  Future<FeedPage> list(ClientConfig c, {FeedFilter filter = FeedFilter.all, int page = 1, int pageSize = 8}) {
    lists++;
    return super.list(c, filter: filter, page: page, pageSize: pageSize);
  }
}

AppState _app({MemoryStore? mem, Session? session, FinancialYearRepository? years, FeedRepository? feed, AuthRepository? auth}) => AppState(
      tenants: MockTenantRepository(delay: Duration.zero, clients: const [_c1004]),
      settingsRepo: MockClientSettingsRepository(delay: Duration.zero),
      financialYearRepo: years,
      feedRepo: feed,
      auth: auth ?? HttpAuthRepository(adapter: FakeHttp((o) async => jsonResponse(200, {})), deviceName: () async => 'Pixel 7, Android 14'),
      bio: NoBio(),
      clients: ClientStore(mem ?? MemoryStore()),
      client: _c1004,
      session: session ?? _session(),
    );

/// A Text whose words are [s] (a sheet's title keeps its last words together with a no-break space).
Finder _words(String s) => find.byWidgetPredicate((w) => w is Text && (w.data ?? '').replaceAll(' ', ' ') == s);

Future<AppState> _open(WidgetTester tester, AppState s, {String path = Paths.home}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(CommunityApp(state: s));
  s.endSplash();
  await settle(tester);
  if (path != Paths.home) await goTo(tester, path);
  return s;
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 3));
}

void main() {
  setUpAll(loadAppFont);

  group('the list', () {
    test('until the server has one: only the year the resident signed in with, never an invented one', () async {
      const repo = LoginFinancialYears();
      expect(await repo.fetch(_c1004, _context()), [_y26]);
      expect((await repo.fetch(_c1004, _context(fyLabel: null))).single.label, '12'); // a label missing: the id stands in
      expect(await repo.fetch(_c1004, _context(fyId: null, fyLabel: null)), isEmpty);
    });

    test('the server\'s list, once there is one: asked as the resident with the client and the building; odd rows skipped', () async {
      final mem = MemoryStore();
      final store = ClientStore(mem);
      await store.saveSession(_c1004, _session());
      final http = FakeHttp((o) async => jsonResponse(200, {
            'status': true,
            'data': {
              'financial_years': [
                {'id': 12, 'label': '2026-27'},
                {'id': '11', 'label': '2025-26'},
                {'id': null, 'label': 'no id'},
                {'id': '9'},
                'junk',
              ],
            },
          }));
      final years = await HttpFinancialYearRepository(store, refresh: (c, s) async => s, adapter: http).fetch(_c1004, _context());
      expect([for (final y in years) (y.id, y.label)], [('12', '2026-27'), ('11', '2025-26')]);
      final o = http.seen.single;
      expect(o.headers['Authorization'], 'Bearer $_user');
      expect(o.uri.queryParameters, {'clientId': '1004', 'buildingId': '1003', 'building_id': '1003', 'financial_year_id': '12'});
      for (final bad in <Object?>[{'status': false}, {'status': true, 'data': null}, {'status': true, 'data': {'financial_years': 'x'}}, [1]]) {
        expect(() => parseFinancialYears(bad), throwsFormatException, reason: '$bad');
      }
    });

    test('the app always lists the year it is on, even when the server leaves it out; a failure says so and Retry loads', () async {
      final repo = _Years([_y25, _y24]);
      final s = _app(years: repo);
      await s.loadFinancialYears();
      expect([for (final y in s.financialYears!) y.label], ['2026-27', '2025-26', '2024-25']);
      await s.loadFinancialYears();
      expect(repo.calls, 1); // loaded: not asked again
      s.dispose();

      final down = _Years([_y26])..down = true;
      final f = _app(years: down);
      await f.loadFinancialYears();
      expect((f.financialYears, f.financialYearsErr), (null, 'We couldn’t load the financial years'));
      down.down = false;
      await f.loadFinancialYears(retry: true);
      expect((f.financialYears!.length, f.financialYearsErr), (1, null));
      f.dispose();
    });

    test('a demo server\'s session has no year of its own: an empty list', () async {
      final s = AppState(client: _c1004, session: Session(accessToken: 'demo', expiresAt: DateTime(2100)), bio: NoBio());
      await s.loadFinancialYears();
      expect(s.financialYears, isEmpty);
      s.dispose();
    });
  });

  group('switching', () {
    test('moves the context, saves it, announces it once and says so; the token and its expiry stay', () async {
      final mem = MemoryStore();
      final s = _app(mem: mem);
      final heard = <SessionContext>[];
      final sub = s.contextChanges.listen(heard.add);
      await s.switchFinancialYear(_y24);
      await Future<void>.delayed(Duration.zero);
      expect((s.me!.financialYearId, s.me!.financialYearLabel, s.financialYear), ('10', '2024-25', '2024-25'));
      expect((s.session!.accessToken, s.session!.expiresAt), (_user, DateTime(2100)));
      expect(s.me!.buildingId, '1003'); // nothing else moves
      expect([for (final x in heard) x.financialYearId], ['10']);
      expect(s.toastMsg, 'Showing data for 2024-25');
      // Saved: the next start is on the same year.
      final (_, saved, _) = await ClientStore(mem..values['client'] = _c1004.encode()).load();
      expect((saved!.context!.financialYearId, saved.context!.financialYearLabel), ('10', '2024-25'));

      s.toastMsg = '';
      await s.switchFinancialYear(_y24); // the year it is on: nothing happens
      await Future<void>.delayed(Duration.zero);
      expect((heard.length, s.toastMsg), (1, ''));
      await sub.cancel();
      s.dispose();
    });

    test('the data holders load again: the feed asks for its first page once more', () async {
      final feed = _CountingFeed();
      final s = _app(feed: feed);
      await s.feed.open(_c1004);
      final before = feed.lists;
      await s.switchFinancialYear(_y25);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(feed.lists, before + 1);
      s.dispose();
    });

    test('every call to the society\'s server carries the new year from then on', () async {
      final mem = MemoryStore();
      final s = _app(mem: mem);
      final http = FakeHttp((o) async => jsonResponse(200, {'ok': true}));
      final api = ClientApiClient(_c1004, ClientStore(mem), adapter: http, refresh: (x) async => x);
      await ClientStore(mem).saveSession(_c1004, s.session!);
      await api.dio.get<Object?>('/api/anything');
      await s.switchFinancialYear(_y24);
      await api.dio.get<Object?>('/api/anything');
      expect([for (final o in http.seen) o.uri.queryParameters['financial_year_id']], ['12', '10']);
      expect(http.seen.last.headers['Authorization'], 'Bearer $_user');
      s.dispose();
    });

    test('Sign out and Change society clear the year; the next sign-in brings its own', () async {
      final mem = MemoryStore();
      final http = FakeHttp((o) async => jsonResponse(200, {
            'status': true,
            'data': {
              'token': 'second-token',
              'expires_at': '2099-01-01T00:00:00Z',
              'client': {'client_id': '1004'},
              'user': {'id': 7, 'username': 'dhruvi'},
              'building': {'id': '1003', 'number': '5', 'name': 'abc'},
              'context': {'building_id': '1003', 'financial_year_id': 12, 'financial_year_label': '2026-27'},
            },
          }));
      final s = _app(mem: mem, years: _Years([_y26, _y25, _y24]), auth: HttpAuthRepository(adapter: http, deviceName: () async => 'Pixel 7, Android 14'));
      await ClientStore(mem).saveClient(_c1004);
      await s.loadFinancialYears();
      await s.switchFinancialYear(_y24);
      expect((s.financialYear, mem.values.containsKey('session.1004')), ('2024-25', true));
      expect(s.financialYears, isNotNull);

      await s.signOut();
      expect((s.me, s.session, s.financialYears, s.financialYearsErr), (null, null, null, null));
      expect(mem.values.containsKey('session.1004'), isFalse);

      final e = await s.signIn((c) => s.auth.login(c, 'dhruvi', 'x', buildingId: '1003'));
      expect((e, s.me!.financialYearId, s.financialYear), (null, '12', '2026-27')); // not the 2024-25 of before

      await s.switchFinancialYear(_y25);
      await s.leave();
      expect((s.me, s.financialYears, s.client), (null, null, null));
      s.dispose();
    });
  });

  group('screens', () {
    testWidgets('Settings: the screen lists only the year signed in with, ticked, with "Current" and nothing to switch to', (tester) async {
      await _open(tester, _app(), path: Paths.financialYear);
      expect(find.text('2026-27'), findsOneWidget);
      expect(find.text('Current'), findsOneWidget);
      expect((find.text('2025-26').evaluate().length, find.text('2024-25').evaluate().length), (0, 0), reason: 'no invented years');
      await _close(tester);
    });

    testWidgets('Settings: picking another year asks first; Cancel changes nothing; Switch moves everything that shows it', (tester) async {
      final s = await _open(tester, _app(years: _Years([_y26, _y25, _y24])), path: Paths.financialYear);
      expect((find.text('2026-27').evaluate().length, find.text('2025-26').evaluate().length, find.text('2024-25').evaluate().length), (1, 1, 1));
      expect(find.text('Current'), findsOneWidget);

      await tester.tap(find.text('2024-25'));
      await settle(tester);
      expect(_words('Switch to 2024-25?'), findsOneWidget);
      expect(_words('Dues and history will show this year’s data.'), findsOneWidget);
      await tester.tap(find.text('Cancel', findRichText: true));
      await settle(tester);
      expect((s.financialYear, _words('Switch to 2024-25?').evaluate().length), ('2026-27', 0));

      await tester.tap(find.text('2024-25'));
      await settle(tester);
      await tester.tap(find.text('Switch'));
      await settle(tester);
      expect((s.financialYear, s.toastMsg), ('2024-25', 'Showing data for 2024-25'));
      // The tick and "Current" follow; the old year can be picked again.
      expect(find.text('Current'), findsOneWidget);
      expect(tester.getCenter(find.text('Current')).dy, closeTo(tester.getCenter(find.text('2024-25')).dy, 4));

      await goTo(tester, Paths.settings);
      expect(find.text('2024-25'), findsOneWidget); // the row's subtitle
      await _close(tester);
    });

    testWidgets('Home: the chip says the building and the year; tapping it opens the same list; switching updates the chip', (tester) async {
      final s = await _open(tester, _app(years: _Years([_y26, _y25])));
      expect(find.text('abc · 2026-27'), findsOneWidget);
      expect(find.text('B-1204 · '), findsNothing); // the lot is on Profile now

      await tester.tap(find.text('abc · 2026-27'));
      await settle(tester);
      expect(_words('Choose the year to look at.'), findsOneWidget);
      expect((find.text('2025-26').evaluate().length, find.text('Current').evaluate().length), (1, 1));
      await tester.tap(find.text('2025-26'));
      await settle(tester);
      expect(_words('Switch to 2025-26?'), findsOneWidget);
      await tester.tap(find.text('Switch'));
      await settle(tester);
      expect((s.financialYear, find.text('abc · 2025-26').evaluate().length, find.text('abc · 2026-27').evaluate().length), ('2025-26', 1, 0));
      await _close(tester);
    });

    testWidgets('a sign-in with no year: the chip is just the building, Settings says "Not set" and the screen has nothing to pick', (tester) async {
      final s = await _open(tester, _app(session: _session(context: _context(fyId: null, fyLabel: null))));
      expect(find.text('abc'), findsWidgets);
      expect(find.textContaining('abc ·'), findsNothing);
      await goTo(tester, Paths.financialYear);
      expect(find.text('No financial year available'), findsOneWidget);
      expect(s.financialYear, 'Not set');
      await _close(tester);
    });
  });
}
