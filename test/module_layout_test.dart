import 'package:community_app/app/routes.dart';
import 'package:community_app/tenant/my_approvals.dart';
import 'package:community_app/tenant/my_bookings.dart';
import 'package:community_app/tenant/my_committee.dart';
import 'package:community_app/tenant/my_tenants.dart';
import 'package:community_app/tenant/permissions.dart';
import 'dart:ui' show Brightness;
import 'package:flutter_test/flutter_test.dart';

import 'module_harness.dart';
import 'nav.dart';
import 'tracking.dart';

const _long = 'A very long name that keeps going on and on beyond any sensible width for a phone';

/// The module screens and their sheets on a 360dp phone with 1.3x text, in light and dark, with long text: nothing overflows
/// or throws.
void main() {
  setUpAll(loadAppFont);

  for (final dark in [false, true]) {
    for (final path in [AppModule.myCommittee, AppModule.myTenants, AppModule.myBookings, AppModule.myApprovals]) {
      testWidgets('${path.title}, ${dark ? 'dark' : 'light'}, 1.3x text, long text: no overflow, the sheet opens', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        tester.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final tomorrow = DateTime.now().add(const Duration(days: 1)).toIso8601String().substring(0, 10);
        final s = makeState(
          committee: FakeRepo(() => parseCommittee({'status': true, 'data': {'members': [{'Name': _long, 'Designation': _long, 'Mobile': '9876543210', 'EmailId': 'a@example.test', 'LotNumber': 'A-101'}]}})),
          tenants: FakeRepo(() => parseMyTenants({'status': true, 'data': {'property': {'LotNumber': _long}, 'tenants': [{'TenantName': _long, 'Status': 'Active until further notice', 'LeaseStartDate': '2025-04-01', 'LeaseEndDate': '2026-03-31', 'Remarks': _long}]}})),
          bookings: _Bookings(parseMyBookings({'status': true, 'data': {'bookings': [{'Id': 1, 'AmenityName': _long, 'BookingDate': tomorrow, 'StartTime': '18:00', 'EndTime': '20:00', 'Status': 'Confirmed by the committee', 'Purpose': _long}]}})),
          approvals: _Approvals(parseMyApprovals({'status': true, 'data': {'approvals': [{'Id': 1, 'Title': _long, 'ApprovalCategory': _long, 'Status': 'Pending committee review', 'Description': _long}]}})),
        );
        await pumpApp(tester, s, path: Paths.module(path));
        expect(tester.takeException(), isNull);
        final first = switch (path) { AppModule.myBookings || AppModule.myApprovals || AppModule.myTenants => find.textContaining('A very long name').first, _ => null };
        if (first != null) {
          await tester.tap(first);
          await settle(tester);
          expect(tester.takeException(), isNull);
          if (path == AppModule.myBookings) {
            await tester.tap(t('Cancel booking'));
            await settle(tester);
            expect(tester.takeException(), isNull);
          }
          await back(tester);
        }
        await closeApp(tester);
      });
    }
  }
}

class _Bookings extends BookingsRepository {
  _Bookings(this.d);
  final MyBookings d;
  @override
  Future<MyBookings> fetch(c, x) async => d;
  @override
  Future<void> cancel(c, x, String id) async {}
}

class _Approvals extends ApprovalsRepository {
  _Approvals(this.d);
  final MyApprovals d;
  @override
  Future<MyApprovals> fetch(c, x) async => d;
  @override
  Future<void> act(c, x, String id, ApprovalAction action, {String? reason}) async {}
}
