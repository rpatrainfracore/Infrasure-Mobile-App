import 'dart:async';
import 'dart:convert';

import 'package:community_app/app/routes.dart';
import 'package:dio/dio.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/module_data.dart';
import 'package:community_app/tenant/my_bookings.dart';
import 'package:community_app/tenant/permissions.dart';
import 'package:community_app/tenant/store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';
import 'module_harness.dart';
import 'nav.dart';
import 'tracking.dart';

String _day(int fromToday) {
  final d = DateTime.now().add(Duration(days: fromToday));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// The answer's shape as the society's server sends it (summary and owner_units checked on the real server; the test
/// account has no booking, so the booking rows use the create call's own names), with made-up values.
Map<String, Object?> sample({List<Object?>? bookings}) => {
      'status': true,
      'message': 'Fetched',
      'data': {
        'context': {'building_id': '1003', 'building_name': 'Test Tower', 'financial_year_id': 12, 'financial_year_label': '2026-27'},
        'summary': {'total_bookings': 4, 'by_status': {'Confirmed': 2}, 'upcoming': 2},
        'bookings': bookings ??
            [
              {'Id': 11, 'AmenityName': 'Clubhouse', 'BookingDate': _day(9), 'StartTime': '18:00:00', 'EndTime': '20:30:00', 'Status': 'Confirmed', 'UnitName': '101', 'BlockName': 'A', 'Purpose': 'Birthday', 'TotalAmount': '1,500', 'BookedBy': 7},
              {'Id': 12, 'AmenityName': 'Gym', 'BookingDate': _day(2), 'StartTime': '06:00', 'EndTime': '07:00', 'Status': 'Pending'},
              {'Id': 13, 'AmenityName': 'Hall', 'BookingDate': _day(-8), 'StartTime': '2026-01-01T10:00:00', 'Status': 'Confirmed'},
              {'Id': 14, 'AmenityName': 'Terrace', 'BookingDate': _day(4), 'Status': 'Cancelled'},
            ],
        'amenities': [],
        'owner_units': [
          {'UnitID': 5, 'BlockID': 1, 'UnitName': '101', 'BlockName': 'A'}
        ],
      },
    };

/// The bookings' server, scripted: what it lists, what a cancel does.
class _Repo extends BookingsRepository {
  _Repo([this.rows]);
  List<Object?>? rows;
  final cancelled = <String>[];
  Object? cancelFails;
  Object? failWith;
  Completer<void>? cancelGate, fetchGate;
  int asked = 0;
  @override
  bool ready = true;

  @override
  Future<MyBookings> fetch(ClientConfig c, SessionContext x) async {
    asked++;
    await fetchGate?.future;
    if (failWith != null) throw failWith!;
    return parseMyBookings(sample(bookings: rows));
  }

  @override
  Future<void> cancel(ClientConfig c, SessionContext x, String id) async {
    cancelled.add(id);
    await cancelGate?.future;
    if (cancelFails != null) throw cancelFails!;
    // The server now lists it as cancelled.
    rows = [
      for (final r in (rows ?? (sample()['data'] as Map)['bookings'] as List).cast<Map>()) r['Id'].toString() == id ? {...r, 'Status': 'Cancelled'} : r,
    ];
  }
}

void main() {
  setUpAll(loadAppFont);
  final now = DateTime.now();

  group('parsing', () {
    test('each booking: amenity, day, time, status, unit, and only the details the server has', () {
      final m = parseMyBookings(sample());
      expect(m.bookings.map((b) => b.title), ['Clubhouse', 'Gym', 'Hall', 'Terrace']);
      final club = m.bookings.first;
      expect((club.id, club.status, club.unit, club.time), ('11', 'Confirmed', 'A-101', '6:00 PM – 8:30 PM'));
      expect(club.facts.map((f) => f.$1), ['Amenity', 'Date', 'Time', 'Status', 'Unit', 'Amount', 'Purpose']); // no booked-by id
      expect(club.facts.firstWhere((f) => f.$1 == 'Amount').$2, '₹1,500');
      expect(m.bookings[1].time, '6:00 AM – 7:00 AM');
      expect(m.bookings[2].time, '10:00 AM'); // a start only, from a full date-time
    });

    test('upcoming soonest first; past and cancelled latest first; cancelled by status, past by status or day gone', () {
      final m = parseMyBookings(sample());
      expect(m.of(BookingPhase.upcoming, now).map((b) => b.title), ['Gym', 'Clubhouse']);
      expect(m.of(BookingPhase.past, now).map((b) => b.title), ['Hall']);
      expect(m.of(BookingPhase.cancelled, now).map((b) => b.title), ['Terrace']);
      final odd = parseMyBookings(sample(bookings: [
        {'AmenityName': 'A', 'Status': 'Completed', 'BookingDate': _day(3)},
        {'AmenityName': 'B', 'Status': 'Rejected'},
        {'AmenityName': 'C'}, // no status, no date: still to come
      ]));
      expect([for (final b in odd.bookings) b.phase(now)], [BookingPhase.past, BookingPhase.cancelled, BookingPhase.upcoming]);
    });

    test('a row without an amenity is skipped; junk rows are ignored; none at all is empty; a bad answer throws', () {
      expect(parseMyBookings(sample(bookings: [{'Id': 1}, 'junk', null, {'AmenityName': ' '}])).isEmpty, isTrue);
      expect(parseMyBookings({'status': true, 'data': {}}).isEmpty, isTrue);
      for (final bad in [null, 'nope', {'status': false, 'data': {}}, {'status': true}]) {
        expect(() => parseMyBookings(bad), throwsA(anything), reason: '$bad');
      }
      expect(parseMyBookings(jsonEncode(sample())).bookings.length, 4);
    });
  });

  group('the server', () {
    Future<(HttpBookingsRepository, FakeHttp)> repo(Future<ResponseBody> Function(RequestOptions o) answer) async {
      final store = ClientStore(MemoryStore());
      await store.saveSession(c1004, testSession());
      final http = FakeHttp(answer);
      return (HttpBookingsRepository(ServerApi(store, refresh: (c, s) async => s, adapter: http)), http);
    }

    test('the list is GET /api/mobile-app/my-bookings as the resident, never with the app\'s token', () async {
      final (r, http) = await repo((o) async => jsonResponse(200, sample()));
      expect((await r.fetch(c1004, testContext())).bookings.length, 4);
      final o = http.seen.single;
      expect((o.method, o.path), ('GET', '/api/mobile-app/my-bookings'));
      expect(o.headers['Authorization'], 'Bearer $userToken');
      expect(o.queryParameters, {'building_id': '1003', 'financial_year_id': '12'});
      expect('${o.headers} ${o.uri}', isNot(contains(mobileToken)));
    });

    test('cancel is POST /mobileapp/oss/my-bookings/{id}/cancel as the resident; a no, an error or a bad id throws (a mock: never run on real data)', () async {
      final (r, http) = await repo((o) async => jsonResponse(200, {'status': true, 'message': 'Cancelled'}));
      await r.cancel(c1004, testContext(), '11');
      final o = http.seen.single;
      expect((o.method, o.path), ('POST', '/mobileapp/oss/my-bookings/11/cancel'));
      expect(o.headers['Authorization'], 'Bearer $userToken');
      expect('${o.headers} ${o.uri}', isNot(contains(mobileToken)));
      expect(bookingCancelPath('a b/1'), '/mobileapp/oss/my-bookings/a%20b%2F1/cancel');
      for (final bad in [jsonResponse(200, {'status': false, 'message': 'Too late'}), jsonResponse(500, {}), jsonResponse(403, {'status': 'error'})]) {
        final (b, _) = await repo((o) async => bad);
        await expectLater(b.cancel(c1004, testContext(), '11'), throwsA(anything));
      }
    });
  });

  group('the screen', () {
    testWidgets('Home\'s tile opens it: Upcoming first, Past and Cancelled under their filters, each with day, time and status', (tester) async {
      final s = makeState(bookings: _Repo(), on: {AppModule.myBookings, AppModule.myMaintenance});
      await pumpApp(tester, s);
      await tester.tap(t('My Bookings'));
      await settle(tester);
      expect(where(tester), Paths.module(AppModule.myBookings));
      expect(t('Coming soon'), findsNothing);
      expect(t('Gym'), findsOneWidget);
      expect(t('Clubhouse'), findsOneWidget);
      expect(has('6:00 PM – 8:30 PM'), findsOneWidget);
      expect(t('Confirmed'), findsOneWidget);
      expect(t('Pending'), findsOneWidget);
      expect(t('Hall'), findsNothing);
      await tester.tap(t('Past'));
      await settle(tester);
      expect(t('Hall'), findsOneWidget);
      expect(t('Gym'), findsNothing);
      await tester.tap(t('Cancelled'));
      await settle(tester);
      expect(t('Terrace'), findsOneWidget);
      expect(t('Hall'), findsNothing);
      await closeApp(tester);
    });

    testWidgets('a booking opens its details; an upcoming one has "Cancel booking", a past or cancelled one has not', (tester) async {
      await pumpApp(tester, makeState(bookings: _Repo()), path: Paths.module(AppModule.myBookings));
      await tester.tap(t('Clubhouse'));
      await settle(tester);
      for (final x in ['Date', 'Purpose', 'Birthday', '₹1,500', 'A-101']) {
        expect(has(x), findsWidgets, reason: x);
      }
      expect(t('Cancel booking'), findsOneWidget);
      await tester.tap(t('Close'));
      await settle(tester);
      await tester.tap(t('Past'));
      await settle(tester);
      await tester.tap(t('Hall'));
      await settle(tester);
      expect(t('Close'), findsOneWidget);
      expect(t('Cancel booking'), findsNothing);
      await back(tester);
      await closeApp(tester);
    });

    testWidgets('cancel: asks first, "Keep booking" cancels nothing; "Yes" cancels once however often it is tapped, says so, and the booking moves to Cancelled', (tester) async {
      final r = _Repo()..cancelGate = Completer<void>();
      final s = makeState(bookings: r);
      await pumpApp(tester, s, path: Paths.module(AppModule.myBookings));
      await tester.tap(t('Clubhouse'));
      await settle(tester);
      await tester.tap(t('Cancel booking'));
      await settle(tester);
      expect(has('Cancel this booking? This can’t be undone.'), findsOneWidget);
      await tester.tap(t('Keep booking'));
      await settle(tester);
      expect(r.cancelled, isEmpty);
      expect(t('Cancel booking'), findsOneWidget);
      await tester.tap(t('Cancel booking'));
      await settle(tester);
      await tester.tap(t('Yes, cancel booking'));
      await tester.pump();
      await tester.tap(t('Cancelling…'), warnIfMissed: false);
      await tester.pump();
      expect(r.cancelled, ['11']); // once, while the server is still working
      r.cancelGate!.complete();
      await settle(tester);
      expect(s.toastMsg, 'Booking cancelled');
      expect(t('Cancel booking'), findsNothing); // the sheet is gone
      expect(r.asked, 2); // the list was asked for again
      expect(t('Clubhouse'), findsNothing); // no longer under Upcoming
      await tester.tap(t('Cancelled'));
      await settle(tester);
      expect(t('Clubhouse'), findsOneWidget);
      expect(t('Terrace'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await closeApp(tester);
    });

    testWidgets('a cancel the server refuses: a toast, the booking stays, the sheet stays and can try again', (tester) async {
      final r = _Repo()..cancelFails = StateError('no');
      final s = makeState(bookings: r);
      await pumpApp(tester, s, path: Paths.module(AppModule.myBookings));
      await tester.tap(t('Gym'));
      await settle(tester);
      await tester.tap(t('Cancel booking'));
      await settle(tester);
      await tester.tap(t('Yes, cancel booking'));
      await settle(tester);
      expect(s.toastMsg, 'Couldn’t cancel the booking');
      expect(t('Yes, cancel booking'), findsOneWidget);
      r.cancelFails = null;
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(t('Yes, cancel booking'));
      await settle(tester);
      expect(r.cancelled, ['12', '12']);
      expect(s.toastMsg, 'Booking cancelled');
      await tester.pump(const Duration(seconds: 3));
      await closeApp(tester);
    });

    testWidgets('while it loads: skeleton; an error with nothing to show: a message and Retry, which loads', (tester) async {
      final r = _Repo()..fetchGate = Completer<void>();
      await pumpApp(tester, makeState(bookings: r), path: Paths.module(AppModule.myBookings));
      expect(t('Upcoming'), findsNothing);
      expect(t('No bookings yet'), findsNothing);
      r.fetchGate!.complete();
      await settle(tester);
      expect(t('Gym'), findsOneWidget);
      await closeApp(tester);

      final bad = _Repo()..failWith = StateError('down');
      await pumpApp(tester, makeState(bookings: bad), path: Paths.module(AppModule.myBookings));
      expect(t('We couldn’t load your bookings'), findsOneWidget);
      bad.failWith = null;
      await tester.tap(t('Retry'));
      await settle(tester);
      expect(t('Gym'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('no bookings: "No bookings yet"; a filter with none says so; the module off: no access and nothing asked; not ready: "almost ready"', (tester) async {
      await pumpApp(tester, makeState(bookings: _Repo([])), path: Paths.module(AppModule.myBookings));
      expect(t('No bookings yet'), findsOneWidget);
      await closeApp(tester);

      await pumpApp(tester, makeState(bookings: _Repo([{'AmenityName': 'Gym', 'Status': 'Confirmed', 'BookingDate': _day(1)}])), path: Paths.module(AppModule.myBookings));
      await tester.tap(t('Cancelled'));
      await settle(tester);
      expect(t('No cancelled bookings.'), findsOneWidget);
      await closeApp(tester);

      final r = _Repo();
      await pumpApp(tester, makeState(bookings: r, on: {AppModule.myMaintenance}), path: Paths.module(AppModule.myBookings));
      expect(t('You don’t have access to this module'), findsOneWidget);
      expect(r.asked, 0);
      await closeApp(tester);

      final soon = _Repo()..ready = false;
      await pumpApp(tester, makeState(bookings: soon), path: Paths.module(AppModule.myBookings));
      expect(t('My Bookings is almost ready'), findsOneWidget);
      expect(soon.asked, 0);
      await closeApp(tester);
    });
  });
}
