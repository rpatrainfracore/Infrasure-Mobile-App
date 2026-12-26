import 'dart:async';
import 'dart:convert';

import 'package:community_app/app/routes.dart';
import 'package:community_app/tenant/module_data.dart';
import 'package:community_app/tenant/my_committee.dart';
import 'package:community_app/tenant/permissions.dart';
import 'package:community_app/tenant/store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';
import 'module_harness.dart';
import 'nav.dart';
import 'tracking.dart';

/// The answer's shape as the society's server sends it (checked on the real server), with made-up values.
Map<String, Object?> sample({List<Object?>? members}) => {
      'status': true,
      'message': 'Fetched',
      'data': {
        'context': {'building_id': '1003', 'building_name': 'Test Tower', 'financial_year_id': 12, 'financial_year_label': '2026-27'},
        'summary': {'total_members': 3, 'by_status': {'Active': 2, 'Resigned': 1}},
        'members': members ??
            [
              {'Id': 3, 'BlockId': null, 'CommitteePositionId': 2, 'Name': 'Sam Secretary', 'Mobile': null, 'EmailId': 'sam@example.test', 'AppointmentDate': '2025-04-01', 'ResignationDate': null, 'Designation': 'Secretary', 'BlockName': null, 'UnitName': null, 'LotNumber': null, 'HierarchyLevel': 2, 'DisplayOrder': 2, 'MemberStatus': 'Active'},
              {'Id': 1, 'BlockId': 5, 'CommitteePositionId': 1, 'Name': 'Chandra Chair', 'Mobile': '+91 98765-43210', 'EmailId': null, 'AppointmentDate': '2025-04-01', 'ResignationDate': null, 'Designation': 'Chairman', 'BlockName': 'A', 'UnitName': '101', 'LotNumber': 'A-101', 'HierarchyLevel': 1, 'DisplayOrder': 1, 'MemberStatus': 'Active'},
              {'Id': 9, 'BlockId': null, 'CommitteePositionId': 3, 'Name': 'Mo Member', 'Mobile': 9123456789, 'EmailId': 'mo@example.test', 'AppointmentDate': '2024-01-01', 'ResignationDate': '2025-02-01', 'Designation': 'Committee Member', 'BlockName': 'B', 'UnitName': '202', 'LotNumber': null, 'HierarchyLevel': 3, 'DisplayOrder': 3, 'MemberStatus': 'Resigned'},
            ],
        'designations': [
          {'ID': 1, 'Designation': 'Chairman', 'HierarchyLevel': 1, 'DisplayOrder': 1},
        ],
        'blocks': [
          {'BlockID': 5, 'BlockName': 'A'},
        ],
      },
    };

void main() {
  setUpAll(loadAppFont);

  group('parsing', () {
    test('the server\'s answer: current members first by rank, then former ones; only what each has', () {
      final c = parseCommittee(sample());
      expect(c.members.map((m) => m.name), ['Chandra Chair', 'Sam Secretary', 'Mo Member']);
      expect(c.current.length, 2);
      expect(c.former.single.name, 'Mo Member');
      final chair = c.members.first;
      expect((chair.designation, chair.unit, chair.dial, chair.email), ('Chairman', 'A-101', '+919876543210', null));
      expect(chair.since, DateTime(2025, 4, 1));
      final sam = c.members[1];
      expect((sam.dial, sam.email, sam.unit), (null, 'sam@example.test', null));
      final mo = c.former.single;
      expect((mo.active, mo.unit, mo.dial, mo.left), (false, 'B-202', '9123456789', DateTime(2025, 2, 1))); // a number, not text; block and unit when no lot
    });

    test('a row without a name is skipped; no status means active unless it has a leaving date; junk rows are ignored', () {
      final c = parseCommittee(sample(members: [
        {'Id': 1, 'Designation': 'Chairman'},
        {'Name': 'No Status'},
        {'Name': 'Left Already', 'ResignationDate': '2024-05-05'},
        'junk',
        null,
        {'Name': '  ', 'Mobile': '99'},
      ]));
      expect(c.members.map((m) => (m.name, m.active)), [('No Status', true), ('Left Already', false)]);
    });

    test('a number that is no number is no number to call', () {
      expect(parseCommittee(sample(members: [{'Name': 'A', 'Mobile': 'n/a'}, {'Name': 'B', 'Mobile': ' '}])).members.map((m) => m.dial), [null, null]);
    });

    test('an answer with no members is empty; one that is no good throws', () {
      expect(parseCommittee({'status': true, 'data': {'members': []}}).isEmpty, isTrue);
      expect(parseCommittee({'status': true, 'data': {}}).isEmpty, isTrue);
      for (final bad in [null, 'nope', {'status': false, 'data': {}}, {'status': true}]) {
        expect(() => parseCommittee(bad), throwsA(anything), reason: '$bad');
      }
      expect(parseCommittee(jsonEncode(sample())).members.length, 3);
    });
  });

  test('the server: GET /api/mobile-app/my-committee as the resident, never with the app\'s token', () async {
    final store = ClientStore(MemoryStore());
    await store.saveSession(c1004, testSession());
    final http = FakeHttp((o) async => jsonResponse(200, sample()));
    final repo = HttpModuleRepository(ServerApi(store, refresh: (c, s) async => s, adapter: http), committeePath, parseCommittee);
    expect(repo.ready, isTrue);
    expect((await repo.fetch(c1004, testContext())).members.length, 3);
    final o = http.seen.single;
    expect((o.method, o.path), ('GET', '/api/mobile-app/my-committee'));
    expect(o.headers['Authorization'], 'Bearer $userToken');
    expect(o.queryParameters, {'building_id': '1003', 'financial_year_id': '12'});
    expect('${o.headers} ${o.uri}', isNot(contains(mobileToken)));
    final bad = HttpModuleRepository(ServerApi(store, refresh: (c, s) async => s, adapter: FakeHttp((o) async => jsonResponse(500, {}))), committeePath, parseCommittee);
    await expectLater(bad.fetch(c1004, testContext()), throwsA(anything));
  });

  group('the screen', () {
    testWidgets('Home\'s tile opens it: members by rank with their post, then former ones; call and e-mail where there is a number or an address', (tester) async {
      final calls = <Uri>[];
      final r = FakeRepo(() => parseCommittee(sample()));
      final s = makeState(committee: r, on: {AppModule.myCommittee, AppModule.myMaintenance}, openLink: (u) async {
        calls.add(u);
        return true;
      });
      await pumpApp(tester, s);
      await tester.tap(t('My Committee'));
      await settle(tester);
      expect(where(tester), Paths.module(AppModule.myCommittee));
      expect(t('Coming soon'), findsNothing);
      for (final x in ['Members', 'Chandra Chair', 'Chairman · A-101', 'Sam Secretary', 'Secretary', 'Former members', 'Mo Member', 'Committee Member · B-202', 'Resigned']) {
        expect(t(x), findsOneWidget, reason: x);
      }
      expect(t('Since 01 Apr 2025'), findsNWidgets(2)); // the two current members
      expect(t('Left 01 Feb 2025'), findsOneWidget);
      // Chandra has a number only, Sam an address only; the former member has neither button.
      expect(find.bySemanticsLabel('Call Chandra Chair'), findsOneWidget);
      expect(find.bySemanticsLabel('E-mail Chandra Chair'), findsNothing);
      expect(find.bySemanticsLabel('E-mail Sam Secretary'), findsOneWidget);
      expect(find.bySemanticsLabel('Call Sam Secretary'), findsNothing);
      expect(find.bySemanticsLabel('Call Mo Member'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Call Chandra Chair'));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('E-mail Sam Secretary'));
      await tester.pump();
      expect(calls.map((u) => '$u'), ['tel:+919876543210', 'mailto:sam@example.test']);
      await closeApp(tester);
    });

    testWidgets('no app to call with: a toast says so', (tester) async {
      final s = makeState(committee: FakeRepo(() => parseCommittee(sample())), openLink: (u) async => false);
      await pumpApp(tester, s, path: Paths.module(AppModule.myCommittee));
      await tester.tap(find.bySemanticsLabel('Call Chandra Chair'));
      await tester.pump();
      await tester.pump();
      expect(s.toastMsg, 'Couldn’t open the dialer');
      await tester.pump(const Duration(seconds: 3));
      await closeApp(tester);
    });

    testWidgets('while it loads: skeleton; an error with nothing to show: a message and Retry, which loads', (tester) async {
      final r = FakeRepo(() => parseCommittee(sample()))..gate = Completer<void>();
      final s = makeState(committee: r);
      await pumpApp(tester, s, path: Paths.module(AppModule.myCommittee));
      expect(t('Members'), findsNothing);
      expect(t('No committee yet'), findsNothing);
      r.gate!.complete();
      await settle(tester);
      expect(t('Chandra Chair'), findsOneWidget);
      await closeApp(tester);

      final bad = FakeRepo(() => parseCommittee(sample()))..failWith = StateError('down');
      await pumpApp(tester, makeState(committee: bad), path: Paths.module(AppModule.myCommittee));
      expect(t('We couldn’t load the committee'), findsOneWidget);
      bad.failWith = null;
      await tester.tap(t('Retry'));
      await settle(tester);
      expect(t('Chandra Chair'), findsOneWidget);
      expect(t('Retry'), findsNothing);
      await closeApp(tester);
    });

    testWidgets('no members: "No committee yet"; the module off: no access and nothing asked; not ready: "almost ready"', (tester) async {
      await pumpApp(tester, makeState(committee: FakeRepo(() => Committee.empty)), path: Paths.module(AppModule.myCommittee));
      expect(t('No committee yet'), findsOneWidget);
      await closeApp(tester);

      final r = FakeRepo(() => parseCommittee(sample()));
      await pumpApp(tester, makeState(committee: r, on: {AppModule.myMaintenance}), path: Paths.module(AppModule.myCommittee));
      expect(t('You don’t have access to this module'), findsOneWidget);
      expect(r.asked, 0);
      await closeApp(tester);

      final soon = FakeRepo(() => parseCommittee(sample()))..ready = false;
      await pumpApp(tester, makeState(committee: soon), path: Paths.module(AppModule.myCommittee));
      expect(t('My Committee is almost ready'), findsOneWidget);
      expect(soon.asked, 0);
      await closeApp(tester);
    });
  });
}
