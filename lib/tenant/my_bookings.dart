import 'package:flutter/foundation.dart';

import 'auth.dart' show SessionContext;
import 'client.dart';
import 'maintenance.dart' show rupees;
import 'module_data.dart';
import 'permissions.dart' show why;

enum BookingPhase { upcoming, past, cancelled }

/// One booking of an amenity (the clubhouse, the hall), as the society's server lists it.
class Booking {
  const Booking({required this.id, required this.title, this.date, this.dateText, this.time, this.status, this.unit, this.facts = const []});
  final String id, title;

  /// The day, when the server's date reads as one; [dateText] is what to show ("30 Dec 2026", or the server's own words).
  final DateTime? date;
  final String? dateText, time, status, unit;

  /// The details sheet: what the server says about it, one line each.
  final List<Fact> facts;

  /// Cancelled and rejected ones; finished ones and those whose day has gone; everything else is still to come.
  BookingPhase phase(DateTime now) {
    final s = (status ?? '').toLowerCase();
    if (RegExp(r'cancel|reject|declin|denied|withdrawn').hasMatch(s)) return BookingPhase.cancelled;
    if (RegExp(r'complet|attended|closed|expired|past').hasMatch(s)) return BookingPhase.past;
    final d = date;
    return d != null && DateTime(d.year, d.month, d.day).isBefore(DateTime(now.year, now.month, now.day)) ? BookingPhase.past : BookingPhase.upcoming;
  }

  /// "30 Dec 2026 · 6:00 PM – 8:00 PM".
  String? get when => [?dateText, ?time].isEmpty ? null : [?dateText, ?time].join(' · ');

  Booking asCancelled() => Booking(id: id, title: title, date: date, dateText: dateText, time: time, status: 'Cancelled', unit: unit, facts: [for (final (l, v) in facts) (l, l == 'Status' ? 'Cancelled' : v)]);
}

class MyBookings {
  const MyBookings([this.bookings = const []]);
  static const empty = MyBookings();
  final List<Booking> bookings;

  bool get isEmpty => bookings.isEmpty;

  /// The bookings of one phase: the coming ones soonest first, the others latest first.
  List<Booking> of(BookingPhase p, DateTime now) {
    final l = [for (final b in bookings) if (b.phase(now) == p) b];
    final far = DateTime(9999);
    l.sort((a, b) => p == BookingPhase.upcoming ? (a.date ?? far).compareTo(b.date ?? far) : (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));
    return l;
  }
}

// The names the booking rows are read by. The test account has no booking, so these are the server's usual spellings (the
// create call's own: BookingDate, StartTime, EndTime), not yet seen on a real row.
const _title = ['AmenityName', 'Amenity', 'AmenityTitle', 'Name', 'Title'];
const _status = ['Status', 'BookingStatus'];
const _purpose = ['Purpose', 'Remarks', 'Notes', 'Description'];
const _amount = ['Amount', 'TotalAmount', 'Charges', 'BookingAmount'];
const _unit = ['LotNumber', 'UnitName', 'BlockName'];

/// "18:00:00" and "2026-12-30T18:00:00" read "6:00 PM"; anything else as the server wrote it.
String? _clock(String? v) {
  if (v == null) return null;
  final m = RegExp(r'(?:^|T|\s)(\d{1,2}):(\d{2})(?::\d{2})?(?:\.\d+)?$').firstMatch(v);
  if (m == null) return v;
  final h = int.parse(m[1]!);
  return '${h % 12 == 0 ? 12 : h % 12}:${m[2]} ${h < 12 ? 'AM' : 'PM'}';
}

/// The bookings in a my-bookings answer. Null-safe: a booking needs an amenity name, everything else may be missing.
/// Throws [FormatException] when the answer says no or is not this shape.
MyBookings parseMyBookings(Object? body) {
  final d = answerFields(body);
  final out = <Booking>[];
  for (final r in d.rows('bookings')) {
    final title = r.any(_title);
    if (title == null) continue;
    final start = _clock(r.str('StartTime')), end = _clock(r.str('EndTime'));
    final time = start != null && end != null ? '$start – $end' : start ?? end;
    final unit = r.str('LotNumber') ?? [r.str('BlockName'), r.str('UnitName')].whereType<String>().join('-');
    final status = r.any(_status), day = r.date('BookingDate'), amount = r.number('Amount') ?? r.number('TotalAmount');
    out.add(Booking(
      id: r.any(['Id', 'BookingId']) ?? '$title ${day ?? ''} ${start ?? ''}',
      title: title,
      date: r.when('BookingDate'),
      dateText: day,
      time: time,
      status: status,
      unit: unit.isEmpty ? null : unit,
      facts: [
        for (final (l, v) in <(String, String?)>[
          ('Amenity', title),
          ('Date', day),
          ('Time', time),
          ('Status', status),
          ('Unit', unit.isEmpty ? null : unit),
          ('Amount', amount == null || amount <= 0 ? null : rupees(amount)),
          ('Purpose', r.any(_purpose)),
        ])
          if (v != null) (l, v),
        ...r.others([..._title, ..._status, ..._purpose, ..._amount, ..._unit, 'BookingDate', 'StartTime', 'EndTime']),
      ],
    ));
  }
  return MyBookings(out);
}

const bookingsPath = '/api/mobile-app/my-bookings';

// shortcut: the list is the GET /api/mobile-app/my-bookings; the POST /mobileapp/oss/my-bookings of the brief is a create
// call (it answered 422 asking for UnitID, AmenityID, BookingDate, StartTime, EndTime). Cancel is the brief's own path with
// no body: never run against real data, only against mocks, so check it with the backend before it is relied on.
String bookingCancelPath(String id) => '/mobileapp/oss/my-bookings/${Uri.encodeComponent(id)}/cancel';

abstract class BookingsRepository extends ModuleRepository<MyBookings> {
  /// Cancels one booking. Throws when the server refuses or cannot be reached.
  Future<void> cancel(ClientConfig c, SessionContext x, String id);
}

class HttpBookingsRepository extends BookingsRepository {
  HttpBookingsRepository(this.api);
  final ServerApi api;

  @override
  Future<MyBookings> fetch(ClientConfig c, SessionContext x) async => parseMyBookings((await api.dio(c).get<Object?>(bookingsPath)).data);

  @override
  Future<void> cancel(ClientConfig c, SessionContext x, String id) async => answerOk((await api.dio(c).post<Object?>(bookingCancelPath(id))).data);
}

/// The bookings, and cancelling one: once at a time per booking, then the list is asked for again.
class BookingsController extends LoadController<MyBookings> {
  BookingsController(BookingsRepository repo, super.client, super.context)
      : _repo = repo,
        super(what: 'your bookings', fetch: repo.fetch, ready: () => repo.ready, demo: () => MyBookings.empty);
  final BookingsRepository _repo;
  final _cancelling = <String>{};

  bool cancelling(String id) => _cancelling.contains(id);

  /// True once the server cancelled it (the list shows it so at once, and is then loaded again); false when it refused,
  /// could not be reached, or this booking is already being cancelled.
  Future<bool> cancel(Booking b) async {
    final c = client, x = context;
    if (c == null || x == null || !_cancelling.add(b.id)) return false;
    notifyListeners();
    final era = this.era;
    try {
      await _repo.cancel(c, x, b.id);
      if (era != this.era) return true;
      final d = data;
      if (d != null) data = MyBookings([for (final o in d.bookings) o.id == b.id ? o.asCancelled() : o]);
    } catch (e) {
      debugPrint('Booking not cancelled: ${why(e)}');
      return false;
    } finally {
      _cancelling.remove(b.id);
      notifyListeners();
    }
    await load(refresh: true);
    return true;
  }
}
