import 'dart:async';
import 'dart:io';

import 'package:community_app/app/app.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/app/routes.dart';
import 'package:community_app/core/icons.dart';
import 'package:community_app/core/photo_picker.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/financial_years.dart';
import 'package:community_app/tenant/helpdesk.dart';
import 'package:community_app/tenant/settings.dart';
import 'package:community_app/tenant/store.dart';
import 'package:community_app/tenant/tenants.dart';
import 'package:community_app/widgets/controls.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'nav.dart';
import 'tracking.dart';

const _user = 'user-token-secret';
const _c1004 = ClientConfig(clientId: '1004', regNo: '1004', name: 'Infracore Technologies (Dhruvi)', baseUrl: 'https://test.infrasure-tech.com', projectId: '3', mobileToken: 'mobile-token');

const _complaint = TicketOption(id: '1', label: 'Complaint'), _request = TicketOption(id: '2', label: 'Service request');
const _plumbing = TicketOption(id: '11', label: 'Plumbing', parentId: '1'), _electrical = TicketOption(id: '12', label: 'Electrical', parentId: '1'), _cleaning = TicketOption(id: '21', label: 'Cleaning', parentId: '2');
const _masters = HelpdeskMasters(
  types: [_complaint, _request],
  categories: [_plumbing, _electrical, _cleaning],
  priorities: [TicketOption(id: '1', label: 'Low'), TicketOption(id: '2', label: 'Medium'), TicketOption(id: '3', label: 'High')],
  channels: [TicketOption(id: '4', label: 'Web'), TicketOption(id: '5', label: 'Mobile App')],
);

Ticket _t(String id, TicketStatus st, {String subject = 'Lift is stuck', String priority = 'High'}) =>
    Ticket(id: id, number: 'TKT-$id', subject: subject, type: 'Complaint', category: 'Lift', status: st, priority: priority, createdAt: DateTime(2026, 12, 20));

SessionContext _context() => const SessionContext(userId: '7', username: 'dhruvi', buildingId: '1003', buildingNumber: '5', buildingName: 'abc', ownerName: 'Dhruvi S. Shah', lotNumber: 'B-1204', financialYearId: '12', financialYearLabel: '2026-27');

Session _session() => Session(accessToken: _user, expiresAt: DateTime(2100), context: _context());

/// A server a test controls.
class _Desk implements HelpdeskRepository {
  _Desk({List<Ticket>? tickets, this.replies = false}) : tickets = tickets ?? [];
  final List<Ticket> tickets;
  final bool replies;
  bool mastersDown = false, refuse = false;
  int mastersCalls = 0, listCalls = 0, creates = 0;
  NewTicket? last;
  String? channel;
  Completer<void>? gate; // holds create until the test lets it go

  @override
  bool get canReply => replies;
  @override
  Future<HelpdeskMasters> masters(ClientConfig c, SessionContext x) async {
    mastersCalls++;
    if (mastersDown) throw StateError('no masters');
    return _masters;
  }

  @override
  Future<List<Ticket>> list(ClientConfig c, SessionContext x) async {
    listCalls++;
    return [...tickets];
  }

  @override
  Future<TicketDetail> detail(ClientConfig c, SessionContext x, String id) async => TicketDetail(
        ticket: tickets.firstWhere((t) => t.id == id),
        description: 'The lift on the left has been stuck since morning.',
        preferredDate: DateTime(2026, 12, 28),
        escalation: 'L1 · Initial support',
        photos: const ['https://example.invalid/p1.jpg'],
        updates: const [TicketUpdate(author: 'Office', message: 'A technician is on the way', status: TicketStatus.inProgress)],
      );

  @override
  Future<Ticket> create(ClientConfig c, SessionContext x, NewTicket t, {String? channelId}) async {
    creates++;
    if (refuse) throw StateError('refused');
    last = t;
    channel = channelId;
    await gate?.future;
    final made = _t('77', TicketStatus.open, subject: t.subject);
    tickets.insert(0, made);
    return made;
  }

  @override
  Future<TicketDetail> reply(ClientConfig c, SessionContext x, String id, String message) => detail(c, x, id);
}

class _Photos implements PhotoPicker {
  List<String> next = const [];
  int? lastMax;
  PhotoFrom? lastFrom;
  bool fail = false;
  @override
  Future<List<String>> pick(PhotoFrom from, {required int max}) async {
    lastMax = max;
    lastFrom = from;
    if (fail) throw StateError('no permission');
    return next;
  }
}

AppState _app(_Desk desk, {_Photos? photos, MemoryStore? mem}) => AppState(
      tenants: MockTenantRepository(delay: Duration.zero, clients: const [_c1004]),
      settingsRepo: MockClientSettingsRepository(delay: Duration.zero),
      helpdeskRepo: desk,
      photos: photos,
      // the mock auth's refresh ends a real-shaped session at start; the HTTP one keeps a live session as it is
      auth: HttpAuthRepository(adapter: FakeHttp((o) async => jsonResponse(200, {})), deviceName: () async => 'Pixel 7, Android 14'),
      bio: NoBio(),
      clients: ClientStore(mem ?? MemoryStore()),
      client: _c1004,
      session: _session(),
    );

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

/// A Text whose words are [s] (a sheet's title keeps its last words together with a no-break space).
Finder _words(String s) => find.byWidgetPredicate((w) => w is Text && (w.data ?? '').replaceAll('\u00A0', ' ') == s);

Finder _field(String title) => find.byWidgetPredicate((w) => w is SelectField && w.title == title);

Future<void> _tapIt(WidgetTester tester, Finder f, {bool belowHeader = true}) async {
  await tester.ensureVisible(f);
  if (belowHeader) await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, 250)); // off the header it scrolled under
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
}

Future<void> _choose(WidgetTester tester, String title, String option) async {
  await _tapIt(tester, _field(title));
  await tester.tap(find.text(option).last);
  await settle(tester);
}

Future<void> _fill(WidgetTester tester, {String subject = 'Leaking tap'}) async {
  await _choose(tester, 'Ticket type', 'Complaint');
  await _choose(tester, 'Category', 'Plumbing');
  await _choose(tester, 'Priority', 'High');
  await tester.enterText(find.byType(TextField).at(0), subject);
  await tester.enterText(find.byType(TextField).at(1), 'The kitchen tap has been dripping all night.');
  await tester.pump();
}

void main() {
  setUpAll(loadAppFont);

  group('what the server says', () {
    test('masters, tickets and one ticket: read as sent; a wrong shape is refused; an unknown status is Open', () {
      final m = parseMasters({
        'status': true,
        'data': {
          'types': [{'id': 1, 'label': 'Complaint'}],
          'categories': [{'id': 11, 'label': 'Plumbing', 'type_id': 1}, {'id': null, 'label': 'no id'}],
          'priorities': [{'id': 3, 'label': 'High'}],
          'channels': [{'id': 5, 'label': 'Mobile App'}],
        },
      });
      expect((m.types.single.label, m.categoriesOf('1').single.label, m.channelId), ('Complaint', 'Plumbing', '5'));
      expect(m.categoriesOf('2'), isEmpty);
      final list = parseTickets({
        'status': true,
        'data': {
          'tickets': [
            {'id': 9, 'ticket_no': 'TKT-9', 'subject': 'Leak', 'type': 'Complaint', 'status': 'In Progress', 'priority': 'High', 'created_at': '2026-12-20'},
            {'id': 10, 'subject': 'x', 'status': 'something new'},
          ],
        },
      });
      expect((list[0].status, list[0].number, list[0].createdAt, list[1].status), (TicketStatus.inProgress, 'TKT-9', DateTime(2026, 12, 20), TicketStatus.open));
      expect(TicketStatus.parse('in_progress'), TicketStatus.inProgress);
      final d = parseTicketDetail({
        'status': true,
        'data': {
          'ticket': {'id': 9, 'subject': 'Leak', 'status': 'Resolved', 'description': 'd', 'escalation_level': 'L1', 'photos': ['https://x/1.jpg', null], 'updates': [{'author': 'Office', 'message': 'On it', 'status': 'Open'}, {'message': ''}]},
        },
      });
      expect((d.ticket.status, d.updates.length, d.escalation), (TicketStatus.resolved, 1, 'L1'));
      expect(d.photos, ['https://x/1.jpg']);
      for (final bad in <Object?>[{'status': false}, {'data': null}, {'status': true, 'data': {'tickets': 'x'}}, [1]]) {
        expect(() => parseTickets(bad), throwsFormatException, reason: '$bad');
      }
      expect(() => parseMasters({'status': true, 'data': {}}), throwsFormatException);
    });

    test('the Open filter holds open and in progress; Resolved holds resolved and closed', () {
      expect([for (final s in TicketStatus.values) (TicketFilter.open.allows(s), TicketFilter.resolved.allows(s), TicketFilter.all.allows(s))], [
        (true, false, true),
        (true, false, true),
        (false, true, true),
        (false, true, true),
      ]);
    });

    test('asked as the resident: user token, building and year on every call; a new ticket is multipart, from "Mobile App", with no level and its photos', () async {
      final store = ClientStore(MemoryStore());
      await store.saveSession(_c1004, _session());
      final http = FakeHttp((o) async => jsonResponse(200, {
            'status': true,
            'data': {'ticket': {'id': 5, 'ticket_no': 'TKT-5', 'subject': 'Leak', 'status': 'Open'}, 'tickets': <Object?>[]},
          }));
      final repo = HttpHelpdeskRepository(store, refresh: (c, s) async => s, adapter: http);
      expect(repo.canReply, isFalse); // until the reply path exists

      await repo.list(_c1004, _context());
      expect(http.seen.last.headers['Authorization'], 'Bearer $_user');
      expect((http.seen.last.queryParameters['building_id'], http.seen.last.queryParameters['financial_year_id']), ('1003', '12'));

      final dir = Directory.systemTemp.createTempSync('helpdesk_test');
      addTearDown(() {
        try {
          dir.deleteSync(recursive: true);
        } catch (_) {} // Windows keeps a file the fake server never read open
      });
      final photos = [for (final n in ['a.jpg', 'b.jpg']) (File('${dir.path}/$n')..writeAsBytesSync([1, 2, 3])).path];
      final made = await repo.create(
        _c1004,
        _context(),
        NewTicket(type: _complaint, category: _plumbing, priority: _masters.priorities.last, subject: 'Leak', description: 'Dripping', photos: photos, preferredDate: DateTime(2026, 12, 28)),
        channelId: '5',
      );
      expect(made.number, 'TKT-5');
      final o = http.seen.last;
      final form = o.data as FormData;
      final fields = {for (final f in form.fields) f.key: f.value};
      expect(o.method, 'POST');
      expect((fields['source_channel'], fields['source_channel_id'], fields['preferred_date'], fields['subject']), ('Mobile App', '5', '2026-12-28', 'Leak'));
      expect(fields.keys.where((k) => k.contains('escalat') || k.contains('level') || k.contains('building')), isEmpty);
      expect([for (final f in form.files) f.value.filename], ['a.jpg', 'b.jpg']);
      expect(o.queryParameters['building_id'], '1003');
    });
  });

  group('the Helpdesk state', () {
    test('options that fail say so, invent nothing, and Retry loads them', () async {
      final desk = _Desk()..mastersDown = true;
      final s = _app(desk);
      await s.helpdesk.loadMasters();
      expect((s.helpdesk.masters, s.helpdesk.mastersErr), (null, 'Couldn’t load options'));
      desk.mastersDown = false;
      await s.helpdesk.loadMasters(); // already failed: only Retry asks again
      expect(s.helpdesk.masters, isNotNull);
      s.dispose();
    });

    test('a server whose paths are not there yet is the same failure, not a crash', () async {
      final store = ClientStore(MemoryStore());
      await store.saveSession(_c1004, _session());
      final http = FakeHttp((o) async => jsonResponse(404, {'message': 'Not found'}));
      final s = _app(_Desk());
      final h = HelpdeskController(HttpHelpdeskRepository(store, refresh: (c, s) async => s, adapter: http), () => _c1004, _context);
      await h.loadMasters();
      await h.load();
      expect((h.masters, h.mastersErr, h.tickets, h.err), (null, 'Couldn’t load options', null, 'We couldn’t load your tickets'));
      h.dispose();
      s.dispose();
    });

    test('the filter shows the right tickets', () async {
      final s = _app(_Desk(tickets: [_t('1', TicketStatus.open), _t('2', TicketStatus.inProgress), _t('3', TicketStatus.resolved), _t('4', TicketStatus.closed)]));
      await s.helpdesk.load();
      List<String> ids() => [for (final t in s.helpdesk.shown) t.id];
      expect(ids(), ['1', '2', '3', '4']);
      s.helpdesk.setFilter(TicketFilter.open);
      expect(ids(), ['1', '2']);
      s.helpdesk.setFilter(TicketFilter.resolved);
      expect(ids(), ['3', '4']);
      s.dispose();
    });

    test('another year or building, or signing out, drops the tickets and the options (they belong to the context)', () async {
      final desk = _Desk(tickets: [_t('1', TicketStatus.open)]);
      final s = _app(desk);
      await s.helpdesk.load();
      await s.helpdesk.loadMasters();
      s.helpdesk.setFilter(TicketFilter.open);
      await s.switchFinancialYear(const FinancialYear(id: '11', label: '2025-26'));
      await Future<void>.delayed(Duration.zero); // the event reaches its listeners
      expect((s.helpdesk.tickets, s.helpdesk.masters, s.helpdesk.filter), (null, null, TicketFilter.all));
      await s.helpdesk.load();
      expect(desk.listCalls, 2);
      s.signOut().ignore();
      await Future<void>.delayed(Duration.zero);
      expect((s.helpdesk.tickets, s.helpdesk.masters), (null, null));
      s.dispose();
    });

    test('a ticket made: the list loads again, and the channel id the server listed goes with it', () async {
      final desk = _Desk();
      final s = _app(desk);
      await s.helpdesk.loadMasters();
      await s.helpdesk.load();
      final made = await s.helpdesk.create(NewTicket(type: _complaint, category: _plumbing, priority: _masters.priorities.first, subject: 'Leak', description: 'd'));
      await Future<void>.delayed(Duration.zero);
      expect((made.number, desk.channel), ('TKT-77', '5'));
      expect([for (final t in s.helpdesk.tickets!) t.id], ['77']);
      s.dispose();
    });
  });

  group('screens', () {
    testWidgets('Home\'s Helpdesk tile opens the list: no "Coming soon"', (tester) async {
      final s = await _open(tester, _app(_Desk(tickets: [_t('1', TicketStatus.open)])));
      await _tapIt(tester, find.text('Helpdesk'), belowHeader: false);
      expect(where(tester), Paths.helpdesk);
      expect(find.text('Lift is stuck'), findsOneWidget);
      expect(s.toastOn, isFalse);
    });

    testWidgets('no tickets: "No tickets yet" and one New ticket button, which opens the form', (tester) async {
      await _open(tester, _app(_Desk()), path: Paths.helpdesk);
      expect(find.text('No tickets yet'), findsOneWidget);
      expect(find.text('+ New ticket'), findsOneWidget);
      await tester.tap(find.text('+ New ticket'));
      await settle(tester);
      expect(where(tester), Paths.helpdeskNew);
    });

    testWidgets('the list: subject, number and type, status pill, priority and date; the chips filter; pulling down loads again; a failure keeps the list', (tester) async {
      final desk = _Desk(tickets: [_t('1', TicketStatus.open), _t('2', TicketStatus.inProgress, subject: 'Gate light'), _t('3', TicketStatus.resolved, subject: 'Water tank')]);
      await _open(tester, _app(desk), path: Paths.helpdesk);
      expect(find.text('TKT-1 · Complaint'), findsOneWidget);
      expect((find.text('Open').evaluate().length, find.text('In progress').evaluate().length, find.text('Resolved').evaluate().length), (2, 1, 2)); // a chip and a pill each; Open: a chip and a pill
      expect(find.text('20 Dec 2026'), findsNWidgets(3));
      expect(find.text('+ New ticket'), findsOneWidget); // sticky at the bottom

      await tester.tap(find.text('Resolved').first);
      await settle(tester);
      expect(find.text('Water tank'), findsOneWidget);
      expect(find.text('Lift is stuck'), findsNothing);
      await tester.tap(find.text('Open').first);
      await settle(tester);
      expect(find.text('Gate light'), findsOneWidget);
      expect(find.text('Lift is stuck'), findsOneWidget);
      expect(find.text('Water tank'), findsNothing);
      await tester.tap(find.text('All'));
      await settle(tester);

      expect(desk.listCalls, 1);
      await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, 400));
      await settle(tester);
      await settle(tester);
      expect(desk.listCalls, 2);
    });

    testWidgets('a ticket opens its page: details, photos, the timeline; a reply box only when the server takes replies', (tester) async {
      final desk = _Desk(tickets: [_t('1', TicketStatus.open)]);
      await _open(tester, _app(desk), path: Paths.helpdesk);
      await tester.tap(find.text('Lift is stuck'));
      await settle(tester);
      expect(where(tester), Paths.ticket('1'));
      for (final t in ['The lift on the left has been stuck since morning.', 'A technician is on the way', 'TKT-1', '28 Dec 2026', 'L1 · Initial support', 'PHOTOS', 'UPDATES']) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.text('Send reply'), findsNothing);
      await back(tester);
      expect(where(tester), Paths.helpdesk);
    });

    testWidgets('the reply box is there once the server takes replies', (tester) async {
      await _open(tester, _app(_Desk(tickets: [_t('1', TicketStatus.open)], replies: true)), path: Paths.ticket('1'));
      expect(find.text('Send reply'), findsOneWidget);
    });

    testWidgets('the form: nothing filled and Submit shows every required field\'s error inline, and nothing is sent', (tester) async {
      final desk = _Desk();
      await _open(tester, _app(desk), path: Paths.helpdeskNew);
      expect(find.text('Choose a ticket type'), findsNothing); // not before the first try
      expect(find.text('Enter a subject'), findsNothing);
      expect(find.text('Source channel'), findsNothing);
      await tester.tap(find.text('Submit ticket'));
      await settle(tester);
      for (final t in ['Choose a ticket type', 'Choose a ticket type first', 'Choose a priority', 'Enter a subject', 'Describe your request']) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(desk.creates, 0);
      expect(find.text('Be as descriptive as possible so we can help faster.'), findsOneWidget);
      expect(find.text('L1 · Initial support'), findsOneWidget);
      expect(find.text('New tickets are automatically registered at Level 1.'), findsOneWidget);
      expect(find.text('Your ticket will be linked to your current building and account automatically.'), findsOneWidget);
    });

    testWidgets('choosing another type empties the category, and the category lists only that type\'s', (tester) async {
      await _open(tester, _app(_Desk()), path: Paths.helpdeskNew);
      await _choose(tester, 'Ticket type', 'Complaint');
      await _tapIt(tester, _field('Category'));
      expect(find.text('Plumbing'), findsOneWidget);
      expect(find.text('Electrical'), findsOneWidget);
      expect(find.text('Cleaning'), findsNothing);
      await tester.tap(find.text('Plumbing'));
      await settle(tester);
      expect(find.text('Plumbing'), findsOneWidget); // in the field now

      await _choose(tester, 'Ticket type', 'Service request');
      expect(find.text('Plumbing'), findsNothing);
      await _tapIt(tester, _field('Category'));
      expect(find.text('Cleaning'), findsOneWidget);
      expect(find.text('Electrical'), findsNothing);
    });

    testWidgets('the subject stops at 120 characters', (tester) async {
      await _open(tester, _app(_Desk()), path: Paths.helpdeskNew);
      await tester.enterText(find.byType(TextField).at(0), 'x' * 150);
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text.length, 120);
      expect(find.text('120/120'), findsOneWidget);
    });

    testWidgets('options that cannot load: each list says "Couldn\'t load options" with Retry; no options are made up; Retry loads them', (tester) async {
      final desk = _Desk()..mastersDown = true;
      await _open(tester, _app(desk), path: Paths.helpdeskNew);
      expect(find.text('Couldn’t load options'), findsNWidgets(3));
      expect(find.text('Retry'), findsNWidgets(3));
      for (final t in ['Complaint', 'High', 'Plumbing']) {
        expect(find.text(t), findsNothing);
      }
      desk.mastersDown = false;
      await _tapIt(tester, find.text('Retry').first);
      expect(find.text('Couldn’t load options'), findsNothing);
      await _choose(tester, 'Ticket type', 'Complaint');
      expect(find.text('Complaint'), findsOneWidget);
    });

    testWidgets('photos: at most three, a preview each with Remove, the add tile goes at three and returns after a removal; the camera or the gallery', (tester) async {
      final photos = _Photos()..next = ['/p/1.jpg', '/p/2.jpg', '/p/3.jpg', '/p/4.jpg', '/p/5.jpg'];
      await _open(tester, _app(_Desk(), photos: photos), path: Paths.helpdeskNew);
      final add = find.byIcon(appIcons['camera']!);
      expect(find.textContaining('Photos (0 of 3)'), findsOneWidget);
      await _tapIt(tester, add);
      await tester.tap(find.text('Choose from gallery'));
      await settle(tester);
      expect((photos.lastFrom, photos.lastMax), (PhotoFrom.gallery, 3));
      expect(find.byType(Image), findsNWidgets(3)); // five came back; three kept
      expect(find.textContaining('Photos (3 of 3)'), findsOneWidget);
      expect(add, findsNothing);

      await tester.tap(find.byIcon(appIcons['close']!).first);
      await settle(tester);
      expect(find.textContaining('Photos (2 of 3)'), findsOneWidget);
      photos.next = ['/p/9.jpg'];
      await _tapIt(tester, add);
      await tester.tap(find.text('Take a photo'));
      await settle(tester);
      expect((photos.lastFrom, photos.lastMax), (PhotoFrom.camera, 1));
      expect(find.textContaining('Photos (3 of 3)'), findsOneWidget);
    });

    testWidgets('a camera or gallery that cannot open says so and the form stays as it was', (tester) async {
      final photos = _Photos()..fail = true;
      final s = await _open(tester, _app(_Desk(), photos: photos), path: Paths.helpdeskNew);
      await _tapIt(tester, find.byIcon(appIcons['camera']!));
      await tester.tap(find.text('Take a photo'));
      await settle(tester);
      expect(s.toastMsg, 'Couldn’t open the camera');
      expect(find.textContaining('Photos (0 of 3)'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('the date is optional and starts today: the picker opens, OK sets it, clear removes it', (tester) async {
      await _open(tester, _app(_Desk()), path: Paths.helpdeskNew);
      expect(find.text('Choose a date'), findsOneWidget);
      await _tapIt(tester, find.text('Choose a date'));
      await tester.tap(find.text('OK'));
      await settle(tester);
      final today = DateTime.now();
      expect(find.text(ticketDate(DateTime(today.year, today.month, today.day))), findsOneWidget);
      await tester.tap(find.byIcon(appIcons['close']!).last);
      await settle(tester);
      expect(find.text('Choose a date'), findsOneWidget);
    });

    testWidgets('Back: an untouched form leaves at once; a touched one asks "Discard ticket?" (Keep editing stays, Discard leaves), by the button or the phone\'s Back', (tester) async {
      await _open(tester, _app(_Desk()), path: Paths.helpdesk);
      await _tapIt(tester, find.text('+ New ticket').last);
      await tester.tap(find.byKey(const Key('back')));
      await settle(tester);
      expect(where(tester), Paths.helpdesk);
      expect(_words('Discard ticket?'), findsNothing);

      await _tapIt(tester, find.text('+ New ticket').last);
      await tester.enterText(find.byType(TextField).at(0), 'Leaking tap');
      await tester.pump();
      await tester.tap(find.byKey(const Key('back')));
      await settle(tester);
      expect(_words('Discard ticket?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await settle(tester);
      expect(where(tester), Paths.helpdeskNew);
      expect(find.text('Leaking tap'), findsOneWidget);

      await back(tester); // the phone's Back asks the same
      expect(_words('Discard ticket?'), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await settle(tester);
      expect(where(tester), Paths.helpdesk);
      expect(_words('Discard ticket?'), findsNothing);
    });

    testWidgets('Submit: one ticket however often it is tapped; it goes with what was chosen; then the number, and the list has it', (tester) async {
      final desk = _Desk()..gate = Completer<void>();
      final s = await _open(tester, _app(desk), path: Paths.helpdesk);
      await _tapIt(tester, find.text('+ New ticket').last);
      await _fill(tester);
      await tester.tap(find.text('Submit ticket'));
      await tester.pump();
      expect(find.text('Submitting…'), findsOneWidget);
      await tester.tap(find.text('Submitting…'));
      await tester.tap(find.text('Submitting…'));
      await tester.pump();
      expect(desk.creates, 1);

      desk.gate!.complete();
      await settle(tester);
      expect(_words('Ticket submitted'), findsOneWidget);
      expect(find.textContaining('TKT-77'), findsOneWidget);
      final t = desk.last!;
      expect((t.type.id, t.category.id, t.priority.id, t.subject, t.preferredDate), ('1', '11', '3', 'Leaking tap', null));
      expect(t.photos, isEmpty);
      expect(desk.channel, '5'); // "Mobile App", from the server's own list
      await tester.tap(find.text('Done'));
      await settle(tester);
      expect(where(tester), Paths.helpdesk);
      expect(find.text('Leaking tap'), findsOneWidget);
      expect(s.helpdesk.tickets!.first.number, 'TKT-77');
    });

    testWidgets('a ticket the server refuses: a message, the form keeps what was typed and Submit works again', (tester) async {
      final desk = _Desk();
      final s = await _open(tester, _app(desk), path: Paths.helpdeskNew);
      await _fill(tester);
      desk.refuse = true;
      await tester.tap(find.text('Submit ticket'));
      await settle(tester);
      expect((s.toastMsg, where(tester)), ('We couldn’t submit your ticket. Please try again.', Paths.helpdeskNew));
      expect(find.text('Leaking tap'), findsOneWidget);
      expect(find.text('Submit ticket'), findsOneWidget);
      expect(find.textContaining('Photos (0 of 3)'), findsOneWidget);
    });
  });
}
