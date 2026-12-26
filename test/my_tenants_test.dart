import 'dart:async';
import 'dart:convert';

import 'package:community_app/app/routes.dart';
import 'package:community_app/tenant/module_data.dart';
import 'package:community_app/tenant/my_tenants.dart';
import 'package:community_app/tenant/permissions.dart';
import 'package:community_app/tenant/store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';
import 'module_harness.dart';
import 'nav.dart';
import 'tracking.dart';

/// The answer's shape as the society's server sends it (property and summary checked on the real server; the test account
/// has no tenant, so the tenant rows use the usual spellings), with made-up values.
Map<String, Object?> sample({List<Object?>? tenants}) => {
      'status': true,
      'message': 'Fetched',
      'data': {
        'context': {'building_id': '1003', 'building_name': 'Test Tower', 'financial_year_id': 12, 'financial_year_label': '2026-27'},
        'property': {'LotNumber': 'A-101', 'OwnerName': 'Pat Resident', 'ResidenceType': 'Flat', 'BlockName': 'A', 'FloorName': '1st', 'UnitName': '101'},
        'summary': {'total_tenants': 2, 'by_status': {'Active': 1, 'Expired': 1}},
        'tenants': tenants ??
            [
              {'Id': 4, 'TenantName': 'Tia Tenant', 'LotNumber': 'A-101', 'LeaseStartDate': '2025-04-01', 'LeaseEndDate': '2026-03-31', 'Status': 'Active', 'MonthlyRent': '25,000', 'TenantMobNo1': 9123456789, 'IDNumber': 'XXXX1234', 'PhotoPath': '/files/tia.jpg', 'Remarks': 'Has a car', 'IsPoliceVerified': true},
              {'Id': 2, 'TenantName': 'Old Tenant', 'BlockName': 'A', 'UnitName': '101', 'LeaseStartDate': '2023-04-01', 'LeaseEndDate': '2024-03-31', 'Status': 'Expired'},
            ],
      },
    };

void main() {
  setUpAll(loadAppFont);

  group('parsing', () {
    test('the property and each tenant: name, unit, lease, status, and only the details the server has', () {
      final m = parseMyTenants(sample());
      expect(m.property, [('Lot', 'A-101'), ('Block', 'A'), ('Floor', '1st'), ('Unit', '101'), ('Type', 'Flat')]);
      expect(m.tenants.map((t) => t.name), ['Tia Tenant', 'Old Tenant']);
      final tia = m.tenants.first;
      expect((tia.unit, tia.status, tia.start, tia.end, tia.lease), ('A-101', 'Active', '01 Apr 2025', '31 Mar 2026', '01 Apr 2025 – 31 Mar 2026'));
      expect(tia.facts, [
        ('Status', 'Active'),
        ('Unit', 'A-101'),
        ('Lease starts', '01 Apr 2025'),
        ('Lease ends', '31 Mar 2026'),
        ('Rent', '₹25,000'),
        ('Mobile', '9123456789'),
        ('Remarks', 'Has a car'),
        ('Is police verified', 'Yes'),
      ]); // no id, no ID document, no file path
      expect(m.tenants.last.unit, 'A-101'); // block and unit when there is no lot
    });

    test('a row without a name is skipped; one with no dates or status has none; junk rows are ignored', () {
      final m = parseMyTenants(sample(tenants: [
        {'Id': 1},
        {'Name': 'Plain Name'},
        {'TenantName': 'Only Start', 'StartDate': '2026-01-05'},
        'junk',
        null,
        {'TenantName': ' '},
      ]));
      expect(m.tenants.map((t) => (t.name, t.status, t.lease)), [('Plain Name', null, null), ('Only Start', null, 'From 05 Jan 2026')]);
      expect(m.tenants.first.facts, isEmpty);
    });

    test('no tenants and no property is empty; an answer that is no good throws', () {
      expect(parseMyTenants({'status': true, 'data': {'tenants': []}}).isEmpty, isTrue);
      expect(parseMyTenants(sample(tenants: [])).isEmpty, isFalse); // the property is still there
      for (final bad in [null, 'nope', {'status': false, 'data': {}}, {'status': true}]) {
        expect(() => parseMyTenants(bad), throwsA(anything), reason: '$bad');
      }
      expect(parseMyTenants(jsonEncode(sample())).tenants.length, 2);
    });
  });

  test('the server: GET /api/mobile-app/my-tenants as the resident, never with the app\'s token', () async {
    final store = ClientStore(MemoryStore());
    await store.saveSession(c1004, testSession());
    final http = FakeHttp((o) async => jsonResponse(200, sample()));
    final repo = HttpModuleRepository(ServerApi(store, refresh: (c, s) async => s, adapter: http), tenantsPath, parseMyTenants);
    expect((await repo.fetch(c1004, testContext())).tenants.length, 2);
    final o = http.seen.single;
    expect((o.method, o.path), ('GET', '/api/mobile-app/my-tenants'));
    expect(o.headers['Authorization'], 'Bearer $userToken');
    expect(o.queryParameters, {'building_id': '1003', 'financial_year_id': '12'});
    expect('${o.headers} ${o.uri}', isNot(contains(mobileToken)));
  });

  group('the screen', () {
    testWidgets('Home\'s tile opens it: the property, each tenant with unit, lease and status; a tap shows their details', (tester) async {
      final s = makeState(tenants: FakeRepo(() => parseMyTenants(sample())), on: {AppModule.myTenants, AppModule.myMaintenance});
      await pumpApp(tester, s);
      await tester.tap(t('My Tenants'));
      await settle(tester);
      expect(where(tester), Paths.module(AppModule.myTenants));
      expect(t('Coming soon'), findsNothing);
      for (final x in ['Your property', 'Flat', 'Tenants', 'Tia Tenant', 'Active', 'Old Tenant', 'Expired']) {
        expect(has(x), findsWidgets, reason: x);
      }
      expect(has('A-101 · 01 Apr 2025 – 31 Mar 2026'), findsOneWidget);
      await tester.tap(t('Tia Tenant'));
      await settle(tester);
      for (final x in ['Lease ends', '31 Mar 2026', '₹25,000', 'Has a car', 'Yes']) {
        expect(has(x), findsWidgets, reason: x);
      }
      expect(has('XXXX1234'), findsNothing);
      expect(has('tia.jpg'), findsNothing);
      await tester.tap(t('Close'));
      await settle(tester);
      expect(t('Close'), findsNothing);
      await closeApp(tester);
    });

    testWidgets('a unit with no tenant listed: the property and a line saying so', (tester) async {
      await pumpApp(tester, makeState(tenants: FakeRepo(() => parseMyTenants(sample(tenants: [])))), path: Paths.module(AppModule.myTenants));
      expect(t('Your property'), findsOneWidget);
      expect(t('No tenant is listed for your unit.'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('while it loads: skeleton; an error with nothing to show: a message and Retry, which loads', (tester) async {
      final r = FakeRepo(() => parseMyTenants(sample()))..gate = Completer<void>();
      await pumpApp(tester, makeState(tenants: r), path: Paths.module(AppModule.myTenants));
      expect(t('Tenants'), findsNothing);
      expect(t('No tenants yet'), findsNothing);
      r.gate!.complete();
      await settle(tester);
      expect(t('Tia Tenant'), findsOneWidget);
      await closeApp(tester);

      final bad = FakeRepo(() => parseMyTenants(sample()))..failWith = StateError('down');
      await pumpApp(tester, makeState(tenants: bad), path: Paths.module(AppModule.myTenants));
      expect(t('We couldn’t load your tenants'), findsOneWidget);
      bad.failWith = null;
      await tester.tap(t('Retry'));
      await settle(tester);
      expect(t('Tia Tenant'), findsOneWidget);
      expect(t('Retry'), findsNothing);
      await closeApp(tester);
    });

    testWidgets('nothing at all: "No tenants yet"; the module off: no access and nothing asked; not ready: "almost ready"', (tester) async {
      await pumpApp(tester, makeState(tenants: FakeRepo(() => MyTenants.empty)), path: Paths.module(AppModule.myTenants));
      expect(t('No tenants yet'), findsOneWidget);
      await closeApp(tester);

      final r = FakeRepo(() => parseMyTenants(sample()));
      await pumpApp(tester, makeState(tenants: r, on: {AppModule.myMaintenance}), path: Paths.module(AppModule.myTenants));
      expect(t('You don’t have access to this module'), findsOneWidget);
      expect(r.asked, 0);
      await closeApp(tester);

      final soon = FakeRepo(() => parseMyTenants(sample()))..ready = false;
      await pumpApp(tester, makeState(tenants: soon), path: Paths.module(AppModule.myTenants));
      expect(t('My Tenants is almost ready'), findsOneWidget);
      expect(soon.asked, 0);
      await closeApp(tester);
    });
  });
}
