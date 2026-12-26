import 'package:community_app/app/routes.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/demo_resident.dart';
import 'package:community_app/tenant/my_approvals.dart';
import 'package:community_app/tenant/my_bookings.dart';
import 'package:community_app/tenant/my_profile.dart';
import 'package:community_app/tenant/permissions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'module_harness.dart';
import 'nav.dart';
import 'tracking.dart';

String _day(int fromToday) {
  final d = DateTime.now().add(Duration(days: fromToday));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

class _Approvals extends ApprovalsRepository {
  _Approvals(this.rows);
  final List<Object?> rows;
  int asked = 0;
  @override
  Future<MyApprovals> fetch(ClientConfig c, SessionContext x) async {
    asked++;
    return parseMyApprovals({'status': true, 'data': {'approvals': rows}});
  }

  @override
  Future<void> act(ClientConfig c, SessionContext x, String id, ApprovalAction action, {String? reason}) async {}
}

class _Bookings extends BookingsRepository {
  _Bookings(this.rows);
  final List<Object?> rows;
  int asked = 0;
  @override
  Future<MyBookings> fetch(ClientConfig c, SessionContext x) async {
    asked++;
    return parseMyBookings({'status': true, 'data': {'bookings': rows}});
  }

  @override
  Future<void> cancel(ClientConfig c, SessionContext x, String id) async {}
}

_Approvals _two() => _Approvals([
      {'Id': 1, 'Title': 'A', 'Status': 'Pending'},
      {'Id': 2, 'Title': 'B'},
      {'Id': 3, 'Title': 'C', 'Status': 'Approved'},
    ]);
_Bookings _next() => _Bookings([
      {'Id': 1, 'AmenityName': 'Gym', 'BookingDate': _day(3), 'StartTime': '06:00', 'Status': 'Confirmed'},
      {'Id': 2, 'AmenityName': 'Hall', 'BookingDate': _day(1), 'StartTime': '18:00', 'Status': 'Confirmed'},
      {'Id': 3, 'AmenityName': 'Old', 'BookingDate': _day(-4), 'Status': 'Confirmed'},
    ]);

void main() {
  setUpAll(loadAppFont);

  testWidgets('a real session\'s bell is made of its modules: the bill due, the requests waiting, the next booking; a tap reads one, "Mark all" the rest', (tester) async {
    final s = makeState(maintenance: const DemoMaintenanceRepository(), approvals: _two(), bookings: _next());
    await pumpApp(tester, s);
    await settle(tester);
    expect([for (final n in s.notices) n.title], ['Maintenance due', 'Approvals waiting', 'Upcoming booking']);
    expect([for (final n in s.notices) n.body].skip(1), ['2 requests need your answer', 'Hall · ${_ticket(1)} · 6:00 PM']);
    expect(s.notices.first.body, contains('₹4,250'));
    expect(s.unreadCount, 3);
    await pushTo(tester, Paths.notifications);
    expect(find.text('NOW'), findsNothing);
    expect(has('Now'), findsNWidgets(3));
    expect(t('You’re all caught up'), findsNothing);
    await tester.tap(t('Approvals waiting'));
    await tester.pump();
    expect(s.unreadCount, 2);
    await tester.tap(find.textContaining('Mark all'));
    await tester.pump();
    expect(s.unreadCount, 0);
    await closeApp(tester);
  });

  testWidgets('a module that is off gives no notification and is never asked; nothing at all: "You\'re all caught up"', (tester) async {
    final a = _two(), b = _next();
    final s = makeState(on: {AppModule.myProfile}, approvals: a, bookings: b);
    await pumpApp(tester, s);
    await settle(tester);
    expect((a.asked, b.asked), (0, 0));
    expect(s.notices, isEmpty);
    await pushTo(tester, Paths.notifications);
    expect(t('You’re all caught up'), findsOneWidget);
    await closeApp(tester);

    final s2 = makeState(on: {AppModule.myApprovals}, approvals: _Approvals([]));
    await pumpApp(tester, s2);
    await settle(tester);
    expect(s2.unreadCount, 0);
    await closeApp(tester);
  });

  testWidgets('Search finds the household from the profile; nothing is made up', (tester) async {
    final s = makeState(profile: FakeRepo(() => const MyProfile(name: 'Pat', household: [('Pat Partner', 'Spouse')])));
    await pumpApp(tester, s, path: Paths.search);
    await tester.enterText(find.byType(EditableText), 'partner');
    await settle(tester);
    expect(t('PEOPLE'), findsOneWidget);
    expect(t('Pat Partner'), findsOneWidget);
    expect(t('Household · Spouse'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'rohan');
    await settle(tester);
    expect(t('Pat Partner'), findsNothing);
    await closeApp(tester);
  });
}

String _ticket(int fromToday) {
  final d = DateTime.now().add(Duration(days: fromToday));
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day.toString().padLeft(2, '0')} ${m[d.month - 1]} ${d.year}';
}
