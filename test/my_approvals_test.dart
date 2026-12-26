import 'dart:async';
import 'dart:convert';

import 'package:community_app/app/routes.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/module_data.dart';
import 'package:community_app/tenant/my_approvals.dart';
import 'package:community_app/tenant/permissions.dart';
import 'package:community_app/tenant/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'module_harness.dart';
import 'nav.dart';
import 'tracking.dart';

/// The answer's shape as the society's server sends it (summary and owner_units checked on the real server; the test
/// account has no approval, so the rows use the create call's own names), with made-up values.
Map<String, Object?> sample({List<Object?>? approvals}) => {
      'status': true,
      'message': 'Fetched',
      'data': {
        'context': {'building_id': '1003', 'building_name': 'Test Tower', 'financial_year_id': 12, 'financial_year_label': '2026-27'},
        'summary': {'total_approvals': 3, 'by_status': {'Pending': 2, 'Approved': 1}, 'by_category': {'Renovation': 2}},
        'approvals': approvals ??
            [
              {'Id': 21, 'Title': 'Fit an AC outdoor unit', 'ApprovalCategory': 'Renovation', 'Status': 'Pending', 'CreatedDate': '2026-12-01', 'UnitName': '101', 'BlockName': 'A', 'Description': 'On the east wall', 'CreatedBy': 7, 'ApprovalToken': 'secret-abc'},
              {'Id': 22, 'Title': 'Move-in of a tenant', 'Status': 'Awaiting committee'},
              {'Id': 23, 'Title': 'Paint the door', 'ApprovalCategory': 'Renovation', 'Status': 'Approved', 'CreatedDate': '2026-11-02'},
            ],
        'owner_units': [
          {'UnitID': 5, 'BlockID': 1, 'UnitName': '101', 'BlockName': 'A'}
        ],
      },
    };

/// The approvals' server, scripted: what it lists, what an answer does.
class _Repo extends ApprovalsRepository {
  _Repo([this.rows]);
  List<Object?>? rows;
  final answers = <(String, ApprovalAction, String?)>[];
  Object? actFails, failWith;
  Completer<void>? actGate, fetchGate;
  int asked = 0;
  @override
  bool ready = true;
  @override
  bool canAct = true;

  @override
  Future<MyApprovals> fetch(ClientConfig c, SessionContext x) async {
    asked++;
    await fetchGate?.future;
    if (failWith != null) throw failWith!;
    return parseMyApprovals(sample(approvals: rows));
  }

  @override
  Future<void> act(ClientConfig c, SessionContext x, String id, ApprovalAction action, {String? reason}) async {
    answers.add((id, action, reason));
    await actGate?.future;
    if (actFails != null) throw actFails!;
    rows = [
      for (final r in (rows ?? (sample()['data'] as Map)['approvals'] as List).cast<Map>()) r['Id'].toString() == id ? {...r, 'Status': action.status} : r,
    ];
  }
}

void main() {
  setUpAll(loadAppFont);

  group('parsing', () {
    test('each request: title, category, status, day, unit, and only the details the server has (no ids, tokens or who made it)', () {
      final m = parseMyApprovals(sample());
      expect(m.approvals.map((a) => a.title), ['Fit an AC outdoor unit', 'Move-in of a tenant', 'Paint the door']);
      final a = m.approvals.first;
      expect((a.id, a.category, a.status, a.requested, a.unit), ('21', 'Renovation', 'Pending', '01 Dec 2026', 'A-101'));
      expect(a.facts.map((f) => f.$1), ['Request', 'Category', 'Status', 'Requested', 'Unit', 'Details']);
    });

    test('pending: no status or one that waits; everything answered is history; order is the server\'s', () {
      final m = parseMyApprovals(sample());
      expect(m.pending.map((a) => a.id), ['21', '22']);
      expect(m.history.map((a) => a.id), ['23']);
      final odd = parseMyApprovals(sample(approvals: [
        {'Title': 'A'},
        {'Title': 'B', 'Status': 'Rejected'},
        {'Title': 'C', 'Status': 'Cancelled'},
        {'ApprovalCategory': 'Only a category'},
      ]));
      expect([for (final a in odd.approvals) a.pending], [true, false, false, true]);
      expect(odd.approvals.last.title, 'Only a category');
      expect(odd.approvals.last.category, isNull);
    });

    test('a row with no title and no category is skipped; junk rows are ignored; none is empty; a bad answer throws', () {
      expect(parseMyApprovals(sample(approvals: [{'Id': 1}, 'junk', null, {'Title': ' '}])).isEmpty, isTrue);
      expect(parseMyApprovals({'status': true, 'data': {}}).isEmpty, isTrue);
      for (final bad in [null, 'nope', {'status': false, 'data': {}}, {'status': true}]) {
        expect(() => parseMyApprovals(bad), throwsA(anything), reason: '$bad');
      }
      expect(parseMyApprovals(jsonEncode(sample())).approvals.length, 3);
    });
  });

  test('the server: the list is GET /api/mobile-app/my-approvals as the resident; the answer call is never sent (its body is not known)', () async {
    final store = ClientStore(MemoryStore());
    await store.saveSession(c1004, testSession());
    final http = FakeHttp((o) async => jsonResponse(200, sample()));
    final r = HttpApprovalsRepository(ServerApi(store, refresh: (c, s) async => s, adapter: http));
    expect((await r.fetch(c1004, testContext())).approvals.length, 3);
    final o = http.seen.single;
    expect((o.method, o.path), ('GET', '/api/mobile-app/my-approvals'));
    expect(o.headers['Authorization'], 'Bearer $userToken');
    expect(o.queryParameters, {'building_id': '1003', 'financial_year_id': '12'});
    expect('${o.headers} ${o.uri}', isNot(contains(mobileToken)));
    expect(r.canAct, isFalse);
    await expectLater(r.act(c1004, testContext(), '21', ApprovalAction.approve), throwsA(isA<UnsupportedError>()));
    expect(http.seen.length, 1); // nothing was sent
  });

  group('the screen', () {
    testWidgets('Home\'s tile opens it: Pending first with its count, History under its filter, each with category, day and status', (tester) async {
      final s = makeState(approvals: _Repo(), on: {AppModule.myApprovals, AppModule.myMaintenance});
      await pumpApp(tester, s);
      await tester.tap(t('My Approvals'));
      await settle(tester);
      expect(where(tester), Paths.module(AppModule.myApprovals));
      expect(t('Coming soon'), findsNothing);
      expect(t('Pending (2)'), findsOneWidget);
      expect(t('History (1)'), findsOneWidget);
      expect(t('Fit an AC outdoor unit'), findsOneWidget);
      expect(has('Renovation · 01 Dec 2026'), findsOneWidget);
      expect(t('Awaiting committee'), findsOneWidget);
      expect(t('Paint the door'), findsNothing);
      await tester.tap(t('History (1)'));
      await settle(tester);
      expect(t('Paint the door'), findsOneWidget);
      expect(t('Approved'), findsOneWidget);
      expect(t('Fit an AC outdoor unit'), findsNothing);
      await closeApp(tester);
    });

    testWidgets('a pending request opens its details with Approve and Reject; an answered one has neither', (tester) async {
      await pumpApp(tester, makeState(approvals: _Repo()), path: Paths.module(AppModule.myApprovals));
      await tester.tap(t('Fit an AC outdoor unit'));
      await settle(tester);
      for (final x in ['Category', 'Renovation', 'Details', 'On the east wall', 'A-101']) {
        expect(has(x), findsWidgets, reason: x);
      }
      expect(has('secret-abc'), findsNothing);
      expect(t('Approve'), findsOneWidget);
      expect(t('Reject'), findsOneWidget);
      await tester.tap(t('Close'));
      await settle(tester);
      await tester.tap(t('History (1)'));
      await settle(tester);
      await tester.tap(t('Paint the door'));
      await settle(tester);
      expect(t('Close'), findsOneWidget);
      expect(t('Approve'), findsNothing);
      await back(tester);
      await closeApp(tester);
    });

    testWidgets('approve: asks first, "Go back" sends nothing; "Yes" sends once however often it is tapped, says so, and the request moves to History', (tester) async {
      final r = _Repo()..actGate = Completer<void>();
      final s = makeState(approvals: r);
      await pumpApp(tester, s, path: Paths.module(AppModule.myApprovals));
      await tester.tap(t('Fit an AC outdoor unit'));
      await settle(tester);
      await tester.tap(t('Approve'));
      await settle(tester);
      expect(has('Approve this request? This can’t be undone.'), findsOneWidget);
      expect(find.byType(TextField), findsNothing); // a reason is for a rejection
      await tester.tap(t('Go back'));
      await settle(tester);
      expect(r.answers, isEmpty);
      await tester.tap(t('Approve'));
      await settle(tester);
      await tester.tap(t('Yes, approve'));
      await tester.pump();
      await tester.tap(t('Sending…'), warnIfMissed: false);
      await tester.pump();
      expect(r.answers, [('21', ApprovalAction.approve, null)]);
      r.actGate!.complete();
      await settle(tester);
      expect(s.toastMsg, 'Request approved');
      expect(t('Yes, approve'), findsNothing); // the sheet is gone
      expect(r.asked, 2);
      expect(t('Pending (1)'), findsOneWidget);
      expect(t('History (2)'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await closeApp(tester);
    });

    testWidgets('reject: asks with an optional reason, which goes with the answer; a refusal: a toast, the sheet stays and can try again', (tester) async {
      final r = _Repo()..actFails = StateError('no');
      final s = makeState(approvals: r);
      await pumpApp(tester, s, path: Paths.module(AppModule.myApprovals));
      await tester.tap(t('Move-in of a tenant'));
      await settle(tester);
      await tester.tap(t('Reject'));
      await settle(tester);
      expect(has('Reject this request? This can’t be undone.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '  Not now  ');
      await tester.tap(t('Yes, reject'));
      await settle(tester);
      expect(s.toastMsg, 'Couldn’t send your answer');
      expect(t('Yes, reject'), findsOneWidget);
      r.actFails = null;
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(t('Yes, reject'));
      await settle(tester);
      expect(r.answers, [('22', ApprovalAction.reject, 'Not now'), ('22', ApprovalAction.reject, 'Not now')]);
      expect(s.toastMsg, 'Request rejected');
      await tester.pump(const Duration(seconds: 3));
      await closeApp(tester);
    });

    testWidgets('while the app cannot send an answer (the real server\'s body is not known): the buttons are off, a note says so, nothing is sent', (tester) async {
      final r = _Repo()..canAct = false;
      await pumpApp(tester, makeState(approvals: r), path: Paths.module(AppModule.myApprovals));
      await tester.tap(t('Fit an AC outdoor unit'));
      await settle(tester);
      expect(t('Approving and rejecting from the app isn’t available yet.'), findsOneWidget);
      await tester.tap(t('Approve'), warnIfMissed: false);
      await tester.tap(t('Reject'), warnIfMissed: false);
      await settle(tester);
      expect(has('This can’t be undone.'), findsNothing);
      expect(r.answers, isEmpty);
      await tester.tap(t('Close'));
      await settle(tester);
      await closeApp(tester);
    });

    testWidgets('while it loads: skeleton; an error with nothing to show: a message and Retry, which loads', (tester) async {
      final r = _Repo()..fetchGate = Completer<void>();
      await pumpApp(tester, makeState(approvals: r), path: Paths.module(AppModule.myApprovals));
      expect(t('No approvals yet'), findsNothing);
      r.fetchGate!.complete();
      await settle(tester);
      expect(t('Fit an AC outdoor unit'), findsOneWidget);
      await closeApp(tester);

      final bad = _Repo()..failWith = StateError('down');
      await pumpApp(tester, makeState(approvals: bad), path: Paths.module(AppModule.myApprovals));
      expect(t('We couldn’t load your approvals'), findsOneWidget);
      bad.failWith = null;
      await tester.tap(t('Retry'));
      await settle(tester);
      expect(t('Fit an AC outdoor unit'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('no requests: "No approvals yet"; nothing pending says so; the module off: no access and nothing asked; not ready: "almost ready"', (tester) async {
      await pumpApp(tester, makeState(approvals: _Repo([])), path: Paths.module(AppModule.myApprovals));
      expect(t('No approvals yet'), findsOneWidget);
      await closeApp(tester);

      await pumpApp(tester, makeState(approvals: _Repo([{'Title': 'Done', 'Status': 'Approved'}])), path: Paths.module(AppModule.myApprovals));
      expect(t('Nothing is waiting for you.'), findsOneWidget);
      await closeApp(tester);

      final r = _Repo();
      await pumpApp(tester, makeState(approvals: r, on: {AppModule.myMaintenance}), path: Paths.module(AppModule.myApprovals));
      expect(t('You don’t have access to this module'), findsOneWidget);
      expect(r.asked, 0);
      await closeApp(tester);

      final soon = _Repo()..ready = false;
      await pumpApp(tester, makeState(approvals: soon), path: Paths.module(AppModule.myApprovals));
      expect(t('My Approvals is almost ready'), findsOneWidget);
      expect(soon.asked, 0);
      await closeApp(tester);
    });
  });
}
