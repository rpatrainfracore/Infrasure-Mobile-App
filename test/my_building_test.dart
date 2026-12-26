import 'dart:async';
import 'dart:convert';

import 'package:community_app/app/app.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/app/routes.dart';
import 'package:community_app/screens/feed_cards.dart' show SkeletonCard;
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/my_building.dart';
import 'package:community_app/tenant/permissions.dart';
import 'package:community_app/tenant/settings.dart';
import 'package:community_app/tenant/store.dart';
import 'package:community_app/tenant/tenants.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'nav.dart';
import 'tracking.dart';

const _user = 'user-token-secret', _mobile = 'mobile-token-secret';
const _c1004 = ClientConfig(clientId: '1004', regNo: '1004', name: 'Infracore Technologies (Dhruvi)', baseUrl: 'https://test.infrasure-tech.com', projectId: '3', mobileToken: _mobile);

SessionContext _context() => const SessionContext(userId: '7', username: 'dhruvi', buildingId: '1003', buildingName: 'Test Tower', ownerName: 'Dhruvi S. Shah', lotNumber: 'B-1204', financialYearId: '12', financialYearLabel: '2026-27');
Session _session() => Session(accessToken: _user, expiresAt: DateTime(2100), context: _context());

/// The answer's shape as the society's server sends it (checked on the real server), with made-up values. Most of the
/// building's fields are null there, as in a society that has not filled them in.
Map<String, Object?> sample({Map<String, Object?> building = const {}, Object? summary = 'default', List<Object?>? blocks}) => {
      'status': true,
      'message': 'Fetched',
      'data': {
        'context': {'building_id': '1003', 'building_name': 'Test Tower', 'financial_year_id': 12, 'financial_year_label': '2026-27'},
        'building': {
          'Id': '1003',
          'Client_Id': 1004,
          'BuildingNumber': '3',
          'BuildingName': 'Test Tower',
          'AccountManager': null,
          'Location1': null,
          'Location2': null,
          'Location3': null,
          'LocationPostCode': null,
          'State': 'Test State',
          'CtsNumber': null,
          'PlanNumber': null,
          'LotsTotal': 12,
          'LotsActive': 10,
          'LastAGM': null,
          'NextAGM': null,
          'ActiveFlag': '1',
          'bankAccountNumber': '000111222',
          'bankBsbNumber': '123456',
          'TaxFileNumber': '999',
          'nextCommitteeMeetingTime': null,
          'committeeMeetingAddress': null,
          ...building,
        },
        'summary': ?(summary == 'default' ? {'blocks': 1, 'floors': 2, 'units': 3, 'my_units': 1} : summary),
        'blocks': blocks ??
            [
              {
                'BlockID': 5,
                'BuildingID': '1003',
                'BlockName': 'A',
                'ShortDescription': 'A wing',
                'CreateDate': '2020-01-01',
                'floor_count': 2,
                'unit_count': 3,
                'my_unit_count': 1,
                'floors': [
                  {
                    'id': 1,
                    'name': '1',
                    'units': [
                      {'id': 11, 'name': '101', 'mine': false},
                      {'id': 12, 'name': '102', 'mine': true},
                    ],
                  },
                  {
                    'id': 2,
                    'name': 'Ground Floor',
                    'units': [
                      {'id': 13, 'name': 'G1', 'mine': false},
                    ],
                  },
                ],
              },
            ],
      },
    };

class _Repo implements MyBuildingRepository {
  _Repo([Object? Function()? answer]) : answer = answer ?? (() => sample());
  Object? Function() answer;
  Object? failWith;
  int asked = 0;
  Completer<void>? gate;
  @override
  bool ready = true;
  @override
  Future<MyBuilding> fetch(ClientConfig c, SessionContext x) async {
    asked++;
    await gate?.future;
    if (failWith != null) throw failWith!;
    return parseMyBuilding(answer());
  }
}

Future<AppState> _home(WidgetTester tester, MyBuildingRepository repo, {Set<AppModule>? on, String path = Paths.home}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final s = AppState(
    tenants: MockTenantRepository(delay: Duration.zero, clients: const [_c1004]),
    settingsRepo: MockClientSettingsRepository(delay: Duration.zero),
    auth: HttpAuthRepository(adapter: FakeHttp((o) async => jsonResponse(404, {})), deviceName: () async => 'Pixel'),
    permissionRepo: FixedPermissions(on),
    myBuildingRepo: repo,
    bio: NoBio(),
    clients: ClientStore(MemoryStore()),
    client: _c1004,
    session: _session(),
  );
  await tester.pumpWidget(CommunityApp(state: s));
  s.endSplash();
  await settle(tester);
  if (path != Paths.home) await pushTo(tester, path);
  return s;
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
}

Finder _t(String text) => find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().replaceAll('\u00A0', ' ') == text);
Finder _has(String text) => find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().replaceAll('\u00A0', ' ').contains(text));

void main() {
  setUpAll(loadAppFont);

  group('parsing', () {
    test('the server\'s answer: the card, the counts, the blocks with floors and units, and only the facts it has', () {
      final b = parseMyBuilding(sample(building: {
        'Location1': 'Plot 4',
        'Location2': 'Main Road',
        'LocationPostCode': '400001',
        'PlanNumber': 'P-77',
        'LastAGM': '2026-03-01 00:00:00',
        'NextAGM': '2027-03-01',
        'AccountManager': 'A. Manager',
      }));
      expect((b.name, b.number, b.state), ('Test Tower', '3', 'Test State'));
      expect(b.address, 'Plot 4, Main Road · Test State · 400001');
      expect((b.lotsTotal, b.lotsActive), (12, 10));
      expect((b.blockCount, b.floorCount, b.unitCount, b.myUnitCount), (1, 2, 3, 1));
      expect(b.blocks.single.name, 'A');
      expect(b.blocks.single.description, 'A wing');
      expect(b.blocks.single.floors.map((f) => f.units.length), [2, 1]);
      expect(b.mine, [('A', '1', '102')]);
      expect([for (final g in b.groups) g.title], ['Meetings', 'Management', 'Plan']); // no Audit: nothing in it
      expect(b.groups.first.facts, [('Last AGM', '01 Mar 2026'), ('Next AGM', '01 Mar 2027')]);
      // Bank and tax numbers are not shown anywhere.
      final all = [for (final g in b.groups) ...g.facts.map((f) => f.$2)].join(' ');
      expect(all, isNot(contains('000111222')));
      expect(all, isNot(contains('999')));
      expect(b.isEmpty, isFalse);
    });

    test('numbers and text both work: "12" or 12, "1", true and "yes" for a flag, a number for a name', () {
      final b = parseMyBuilding(sample(
        building: {'LotsTotal': '12', 'LotsActive': 10.0, 'BuildingNumber': 3, 'BuildingName': 42},
        summary: {'blocks': '1', 'floors': 2.0, 'units': '3', 'my_units': '1'},
        blocks: [
          {
            'BlockID': '5',
            'BlockName': 7,
            'floor_count': '1',
            'floors': [
              {
                'id': '1',
                'name': 9,
                'units': [
                  {'id': 1, 'name': 101, 'mine': 1},
                  {'id': 2, 'name': '102', 'mine': 'true'},
                  {'id': 3, 'name': '103', 'mine': 'Yes'},
                  {'id': 4, 'name': '104', 'mine': 0},
                  {'id': 5, 'name': '105'},
                ],
              },
            ],
          },
        ],
      ));
      expect((b.lotsTotal, b.lotsActive, b.number, b.name), (12, 10, '3', '42'));
      expect((b.blockCount, b.floorCount, b.unitCount, b.myUnitCount), (1, 2, 3, 1));
      expect(b.blocks.single.name, '7');
      expect(b.blocks.single.floors.single.name, '9');
      expect(b.blocks.single.floors.single.units.map((u) => (u.name, u.mine)), [('101', true), ('102', true), ('103', true), ('104', false), ('105', false)]);
      expect(b.blocks.single.unitCount, 5); // none said: counted
      expect(b.blocks.single.myUnitCount, 3);
    });

    test('nothing but nulls: no groups, the name falls back to the context\'s, an empty block list is fine', () {
      final b = parseMyBuilding({
        'status': true,
        'data': {
          'context': {'building_name': 'Test Tower'},
          'building': {for (final k in ['BuildingName', 'BuildingNumber', 'State', 'LotsTotal', 'Auditor', 'LastAGM']) k: null},
          'summary': null,
          'blocks': null,
        },
      });
      expect(b.name, 'Test Tower');
      expect((b.number, b.address, b.lotsTotal, b.blockCount, b.unitCount), (null, null, null, null, null));
      expect(b.groups, isEmpty);
      expect(b.blocks, isEmpty);
      expect(b.mine, isEmpty);
    });

    test('missing sections, empty strings, other casing and a block with no floors', () {
      final b = parseMyBuilding({
        'status': true,
        'data': {
          'building': {'buildingname': '  Tower  ', 'LOTS_TOTAL': '7', 'location1': '', 'Auditor': ' ', 'nextcommitteemeetingtime': '6 PM', 'COMMITTEEMEETINGADDRESS': 'Hall'},
          'blocks': [
            {'BlockName': 'B'},
            'junk',
            null,
          ],
        },
      });
      expect((b.name, b.lotsTotal, b.address), ('Tower', 7, null));
      expect(b.groups.single.facts, [('Committee meeting time', '6 PM'), ('Committee meeting venue', 'Hall')]);
      expect(b.blocks.single.floors, isEmpty);
      expect((b.blockCount, b.unitCount, b.myUnitCount), (1, 0, 0)); // counted from the blocks (no summary)
    });

    test('lots the society never filled in come as 0: not shown (the server also lists its units)', () {
      final b = parseMyBuilding(sample(building: {'LotsTotal': 0, 'LotsActive': '0'}));
      expect((b.lotsTotal, b.lotsActive, b.unitCount), (null, null, 3));
    });

    test('a date that is not a date stays as written; the facts of one group keep the server\'s order', () {
      final b = parseMyBuilding(sample(building: {'NextAGM': 'first Sunday of March', 'AGMAddress': 'Club house'}));
      expect(b.groups.first.facts, [('Next AGM', 'first Sunday of March'), ('AGM venue', 'Club house')]);
    });

    test('a refusal, no data, not JSON, null: an error, not a crash', () {
      for (final bad in [null, 'nope', '[]', {'status': false, 'data': {}}, {'status': true}, {'status': true, 'data': 'x'}, 5]) {
        expect(() => parseMyBuilding(bad), throwsFormatException, reason: '$bad');
      }
    });

    test('the answer may come as a JSON string', () {
      expect(parseMyBuilding(jsonEncode(sample())).name, 'Test Tower');
    });

    test('nothing to show is "empty"', () {
      final b = parseMyBuilding({'status': true, 'data': {'building': {}, 'blocks': []}});
      expect(b.isEmpty, isTrue);
      expect(MyBuilding.empty.isEmpty, isTrue);
    });
  });

  group('the server', () {
    test('GET /api/mobile-app/my-building as the resident: the user token, the building and the year; never the app\'s token', () async {
      final store = ClientStore(MemoryStore());
      await store.saveSession(_c1004, _session());
      final http = FakeHttp((o) async => jsonResponse(200, sample()));
      final repo = HttpMyBuildingRepository(store, refresh: (c, s) async => s, adapter: http);
      expect(repo.ready, isTrue);
      final b = await repo.fetch(_c1004, _context());
      expect(b.name, 'Test Tower');
      final o = http.seen.single;
      expect((o.method, o.path), ('GET', '/api/mobile-app/my-building'));
      expect(o.headers['Authorization'], 'Bearer $_user');
      expect(o.queryParameters, {'building_id': '1003', 'financial_year_id': '12'});
      expect('${o.headers} ${o.uri}', isNot(contains(_mobile)));
    });

    test('an error status or a bad body fails the call (the screen says so and offers Retry)', () async {
      final store = ClientStore(MemoryStore());
      await store.saveSession(_c1004, _session());
      for (final answer in [() => jsonResponse(500, {}), () => jsonResponse(403, {'status': false}), () => jsonResponse(200, {'status': false}), () => jsonResponse(200, {'status': true, 'data': 3})]) {
        final repo = HttpMyBuildingRepository(store, refresh: (c, s) async => s, adapter: FakeHttp((o) async => answer()));
        await expectLater(repo.fetch(_c1004, _context()), throwsA(anything));
      }
    });
  });

  group('the controller', () {
    MyBuildingController make(_Repo r, {SessionContext? Function()? ctx}) => MyBuildingController(r, () => _c1004, ctx ?? _context);

    test('loads once; a second load with data held asks nothing; refresh asks again', () async {
      final r = _Repo();
      final c = make(r);
      await c.load();
      await c.load();
      expect((r.asked, c.building?.name, c.err), (1, 'Test Tower', null));
      await c.load(refresh: true);
      expect(r.asked, 2);
      c.dispose();
    });

    test('a failure with nothing held says so; Retry loads; a failure while data is held keeps it', () async {
      final r = _Repo()..failWith = StateError('down');
      final c = make(r);
      await c.load();
      expect((c.building, c.err), (null, 'We couldn’t load your building'));
      r.failWith = null;
      await c.load(refresh: true);
      expect((c.building?.name, c.err), ('Test Tower', null));
      r.failWith = StateError('down');
      await c.load(refresh: true);
      expect((c.building?.name, c.err), ('Test Tower', 'We couldn’t load your building'));
      c.dispose();
    });

    test('an answer that was asked for before a reset (sign-out, another year) is thrown away', () async {
      final r = _Repo()..gate = Completer<void>();
      final c = make(r);
      final first = c.load();
      c.reset();
      r.gate!.complete();
      await first;
      expect((c.building, c.loading), (null, false));
      c.dispose();
    });

    test('reload after a change of year asks again only if the screen had been opened', () async {
      final r = _Repo();
      final c = make(r);
      c.reload();
      await Future<void>.delayed(Duration.zero);
      expect(r.asked, 0);
      await c.load();
      c.reload();
      await Future<void>.delayed(Duration.zero);
      expect(r.asked, 2);
      c.dispose();
    });

    test('a demo server\'s session has no building to ask: empty, no call; a server not ready: "soon", no call', () async {
      final r = _Repo();
      final demo = make(r, ctx: () => null);
      await demo.load();
      expect((demo.building?.isEmpty, r.asked), (true, 0));
      final soon = make(_Repo()..ready = false);
      await soon.load();
      expect((soon.soon, soon.building, soon.err), (true, null, null));
      demo.dispose();
      soon.dispose();
    });
  });

  group('the screen', () {
    testWidgets('Home\'s tile opens the building: the card, the resident\'s unit, the blocks with their floors and units', (tester) async {
      final r = _Repo(() => sample(building: {'Location1': 'Plot 4', 'NextAGM': '2027-03-01', 'FinanceManager': 'F. Manager'}));
      await _home(tester, r, on: {AppModule.myBuilding, AppModule.myMaintenance});
      await tester.tap(_t('My Building'));
      await settle(tester);
      expect(where(tester), Paths.module(AppModule.myBuilding));
      expect(_t('Coming soon'), findsNothing);
      expect(_t('BUILDING NO. 3'), findsOneWidget);
      expect(_t('Test Tower'), findsOneWidget);
      expect(_has('Plot 4'), findsOneWidget);
      for (final s in ['Total lots', 'Active lots', 'Floors', 'Units']) {
        expect(_t(s), findsOneWidget, reason: s);
      }
      expect(_t('Blocks'), findsNWidgets(2)); // the stat, and the section's heading
      expect(_t('12'), findsOneWidget); // total lots
      expect(_t('Your units'), findsNWidgets(2)); // the stat, and the section's heading
      expect(_t('102'), findsNWidgets(2)); // her unit: in that section, and in its block
      await tester.dragUntilVisible(_t('Blocks').last, find.byType(SingleChildScrollView).first, const Offset(0, -300));
      expect(_t('A wing'), findsOneWidget);
      expect(_t('2 floors · 3 units · 1 yours'), findsOneWidget);
      expect(_t('Floor 1'), findsOneWidget);
      expect(_t('Ground Floor'), findsOneWidget);
      expect(_t('101'), findsWidgets);
      expect(r.asked, 1);
      await _close(tester);
    });

    testWidgets('only what the server has: no Meetings, Management, Audit or Plan section when they are empty; no blocks, no Blocks heading', (tester) async {
      await _home(tester, _Repo(() => sample(blocks: [], summary: null)), path: Paths.module(AppModule.myBuilding));
      expect(_t('Test Tower'), findsOneWidget);
      for (final s in ['Meetings', 'Management', 'Audit', 'Plan', 'Blocks', 'Your units']) {
        expect(_t(s), findsNothing, reason: s);
      }
      expect(_t('Total lots'), findsOneWidget);
      expect(_t('Floors'), findsNothing);
      await _close(tester);
    });

    testWidgets('the sections the server fills in show, with their values', (tester) async {
      final r = _Repo(() => sample(building: {'LastAGM': '2026-03-01', 'Auditor': 'Auditor & Co', 'AccountManager': 'A. Manager', 'PlanNumber': 'P-77'}));
      await _home(tester, r, path: Paths.module(AppModule.myBuilding));
      await tester.dragUntilVisible(_t('Plan'), find.byType(SingleChildScrollView).first, const Offset(0, -300));
      for (final s in ['Meetings', 'Last AGM', '01 Mar 2026', 'Management', 'Account manager', 'A. Manager', 'Audit', 'Auditor & Co', 'Plan', 'P-77']) {
        expect(_t(s), findsOneWidget, reason: s);
      }
      await _close(tester);
    });

    testWidgets('while it loads: skeleton cards, no "No building" and no error', (tester) async {
      final r = _Repo()..gate = Completer<void>();
      await _home(tester, r, path: Paths.module(AppModule.myBuilding));
      expect(find.byType(SkeletonCard), findsWidgets);
      expect(_t('No building details yet'), findsNothing);
      expect(_has('couldn’t load'), findsNothing);
      expect(_t('Test Tower'), findsNothing);
      r.gate!.complete();
      await settle(tester);
      expect(_t('Test Tower'), findsOneWidget);
      await _close(tester);
    });

    testWidgets('an error with nothing to show: a message and Retry, which loads', (tester) async {
      final r = _Repo()..failWith = StateError('down');
      await _home(tester, r, path: Paths.module(AppModule.myBuilding));
      expect(_t('We couldn’t load your building'), findsOneWidget);
      expect(_t('Retry'), findsOneWidget);
      r.failWith = null;
      await tester.tap(_t('Retry'));
      await settle(tester);
      expect(_t('Test Tower'), findsOneWidget);
      expect(_t('Retry'), findsNothing);
      await _close(tester);
    });

    testWidgets('nothing to show: "No building details yet"', (tester) async {
      await _home(tester, _Repo(() => {'status': true, 'data': {'building': {}, 'blocks': []}}), path: Paths.module(AppModule.myBuilding));
      expect(_t('No building details yet'), findsOneWidget);
      await _close(tester);
    });

    testWidgets('a pull loads it again; a failed pull says so and keeps what is shown', (tester) async {
      final r = _Repo();
      final s = await _home(tester, r, path: Paths.module(AppModule.myBuilding));
      final page = find.byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical).hitTestable().first;
      final n = r.asked;
      r.answer = () => sample(building: {'BuildingName': 'Renamed Tower'});
      await tester.fling(page, const Offset(0, 500), 1000);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(r.asked, n + 1);
      expect(_t('Renamed Tower'), findsOneWidget);
      r.failWith = StateError('down');
      await tester.fling(page, const Offset(0, 500), 1000);
      for (var i = 0; i < 40 && !s.toastOn; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(s.toastMsg, 'Couldn’t refresh · Try again');
      expect(_t('Renamed Tower'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await _close(tester);
    });

    testWidgets('the module off: "You don\'t have access" and nothing asked', (tester) async {
      final r = _Repo();
      await _home(tester, r, on: {AppModule.myMaintenance}, path: Paths.module(AppModule.myBuilding));
      expect(_t('You don’t have access to this module'), findsOneWidget);
      expect(_t('Test Tower'), findsNothing);
      expect(r.asked, 0);
      await _close(tester);
    });

    testWidgets('a server that is not ready: "almost ready" instead of an error', (tester) async {
      final r = _Repo()..ready = false;
      await _home(tester, r, path: Paths.module(AppModule.myBuilding));
      expect(_t('My Building is almost ready'), findsOneWidget);
      expect(_has('couldn’t load'), findsNothing);
      expect(r.asked, 0);
      await _close(tester);
    });

    testWidgets('a module with no screen of its own still says Coming soon', (tester) async {
      await _home(tester, _Repo(), path: Paths.module(AppModule.myProfile));
      expect(_t('Coming soon'), findsOneWidget);
      await _close(tester);
    });
  });
}
