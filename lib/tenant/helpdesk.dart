import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/network/client_api_client.dart';
import 'auth.dart';
import 'client.dart';
import 'store.dart';

/// The channel every ticket from this app comes from; it is sent, never asked.
const sourceChannel = 'Mobile App';

/// The most photos one ticket carries.
const maxTicketPhotos = 3;

/// One choice in a list the society's server owns (a ticket type, a category, a priority).
class TicketOption {
  const TicketOption({required this.id, required this.label, this.parentId});
  final String id, label;

  /// A category's ticket type.
  final String? parentId;

  @override
  bool operator ==(Object other) => other is TicketOption && other.id == id && other.parentId == parentId;
  @override
  int get hashCode => Object.hash(id, parentId);
}

/// What a new ticket can be filled in with, as the server lists it: nothing here is made up by the app.
class HelpdeskMasters {
  const HelpdeskMasters({required this.types, required this.categories, required this.priorities, this.channels = const []});
  final List<TicketOption> types, categories, priorities, channels;

  List<TicketOption> categoriesOf(String typeId) => [for (final c in categories) if (c.parentId == typeId) c];

  /// The server's own id for [sourceChannel], when its list has one.
  String? get channelId => channels.where((o) => o.label.toLowerCase() == sourceChannel.toLowerCase()).firstOrNull?.id;
}

enum TicketStatus {
  pending('Pending'),
  open('Open'),
  inProgress('In progress'),
  resolved('Resolved'),
  closed('Closed');

  const TicketStatus(this.label);
  final String label;

  /// "In Progress", "in_progress" and "IN-PROGRESS" are one status; a word the app does not know is Open.
  static TicketStatus parse(String? raw) {
    final k = (raw ?? '').toLowerCase().replaceAll(RegExp('[^a-z]'), '');
    return values.where((s) => s.name.toLowerCase() == k).firstOrNull ?? TicketStatus.open;
  }
}

/// The list's filter chips: Open holds what the society is on (open, in progress), Pending what waits to be picked up,
/// Closed what is over (resolved, closed).
enum TicketFilter {
  all('All'),
  open('Open'),
  pending('Pending'),
  closed('Closed');

  const TicketFilter(this.label);
  final String label;

  bool allows(TicketStatus s) => switch (this) {
        all => true,
        open => s == TicketStatus.open || s == TicketStatus.inProgress,
        pending => s == TicketStatus.pending,
        closed => s == TicketStatus.resolved || s == TicketStatus.closed,
      };
}

class Ticket {
  const Ticket({required this.id, required this.reference, required this.subject, required this.type, required this.status, required this.priority, this.category = '', this.submittedAt, this.dueDate});

  /// [reference] is what the resident quotes (TKT-20261204-H2XYX7); [id] is the server's own key.
  final String id, reference, subject, type, category, priority;
  final TicketStatus status;
  final DateTime? submittedAt;

  /// A day, no time.
  final DateTime? dueDate;

  bool get over => status == TicketStatus.resolved || status == TicketStatus.closed;

  /// Past its due day and not over yet.
  bool overdue(DateTime now) => dueDate != null && !over && dueDate!.isBefore(DateTime(now.year, now.month, now.day));

  bool matches(String q) {
    final w = q.trim().toLowerCase();
    return w.isEmpty || [reference, subject, type, category].any((f) => f.toLowerCase().contains(w));
  }
}

/// One line of a ticket's timeline: a reply or a status change.
class TicketUpdate {
  const TicketUpdate({required this.author, required this.message, this.status, this.at});
  final String author, message;
  final TicketStatus? status;
  final DateTime? at;
}

class TicketDetail {
  const TicketDetail({required this.ticket, this.description = '', this.preferredDate, this.escalation = '', this.photos = const [], this.updates = const []});
  final Ticket ticket;
  final String description, escalation;
  final DateTime? preferredDate;

  /// Addresses of the photos on the server.
  final List<String> photos;
  final List<TicketUpdate> updates;
}

/// What the form sends. The channel is not here: the repository adds [sourceChannel] itself.
class NewTicket {
  const NewTicket({required this.type, required this.category, required this.priority, required this.subject, required this.description, this.photos = const [], this.preferredDate});
  final TicketOption type, category, priority;
  final String subject, description;

  /// Files on the phone, already shrunk.
  final List<String> photos;
  final DateTime? preferredDate;
}

abstract class HelpdeskRepository {
  /// False while the server's paths are not agreed (see [apiReady]): the screens say "almost ready", nothing is asked.
  bool get ready => true;

  /// Whether the server takes a reply on a ticket; the detail screen shows its reply box only if it does.
  bool get canReply;
  Future<HelpdeskMasters> masters(ClientConfig c, SessionContext x);
  Future<List<Ticket>> list(ClientConfig c, SessionContext x);
  Future<TicketDetail> detail(ClientConfig c, SessionContext x, String id);

  /// The ticket as the server registered it (its number is what the resident is told).
  Future<Ticket> create(ClientConfig c, SessionContext x, NewTicket t, {String? channelId});
  Future<TicketDetail> reply(ClientConfig c, SessionContext x, String id, String message);
}

/// The society's own server, as the signed-in resident ([ClientApiClient]: user token, building and financial year on
/// every call). The paths and the shape of the answers are not agreed yet, so each call fails until they are: the
/// screens say "Couldn't load options" and offer Retry rather than invent anything.
// TODO(backend): agree the paths, parameters and answers with the society ERP team, then fix them here only. Assumed:
// GET masters  {data: {types: [{id,label}], categories: [{id,label,type_id}], priorities: [...], channels: [...]}}
// GET list     {data: {tickets: [{id, reference, subject, type, category, status, priority, submitted_at, due_date}]}}
// GET detail   {data: {ticket: {...as above, description, preferred_date, escalation_level, photos: [url], updates: [{author, message, status, created_at}]}}}
// POST create  multipart: ticket_type_id, category_id, priority_id, subject, description, preferred_date, source_channel,
//              source_channel_id, photos[]; answers {data: {ticket: {...}}}. The level (L1) and the building are the server's.
// POST reply   {message} answers the detail.
class HttpHelpdeskRepository implements HelpdeskRepository {
  HttpHelpdeskRepository(this.store, {required this.refresh, this.adapter, this.replies = false});
  final ClientStore store;
  final HttpClientAdapter? adapter;
  final Future<Session> Function(ClientConfig c, Session s) refresh;

  /// Flip when the reply path below exists.
  final bool replies;
  final _apis = <String, ClientApiClient>{};

  static const mastersPath = '/api/TODO/helpdesk/masters', ticketsPath = '/api/TODO/helpdesk/tickets';
  static String detailPath(String id) => '$ticketsPath/${Uri.encodeComponent(id)}';
  static String replyPath(String id) => '${detailPath(id)}/replies';

  @override
  bool get canReply => replies;

  @override
  bool get ready => apiReady(ticketsPath) && apiReady(mastersPath);

  Dio _dio(ClientConfig c) => _apis.putIfAbsent('${c.clientId} ${c.baseUrl}', () => ClientApiClient(c, store, adapter: adapter, refresh: (s) => refresh(c, s))).dio;

  @override
  Future<HelpdeskMasters> masters(ClientConfig c, SessionContext x) async => parseMasters((await _dio(c).get<Object?>(mastersPath, queryParameters: {'clientId': c.clientId})).data);

  @override
  Future<List<Ticket>> list(ClientConfig c, SessionContext x) async => parseTickets((await _dio(c).get<Object?>(ticketsPath, queryParameters: {'clientId': c.clientId})).data);

  @override
  Future<TicketDetail> detail(ClientConfig c, SessionContext x, String id) async => parseTicketDetail((await _dio(c).get<Object?>(detailPath(id), queryParameters: {'clientId': c.clientId})).data);

  @override
  Future<Ticket> create(ClientConfig c, SessionContext x, NewTicket t, {String? channelId}) async {
    final form = FormData.fromMap({
      'clientId': c.clientId,
      'ticket_type_id': t.type.id,
      'category_id': t.category.id,
      'priority_id': t.priority.id,
      'subject': t.subject,
      'description': t.description,
      if (t.preferredDate != null) 'preferred_date': _isoDay(t.preferredDate!),
      'source_channel': sourceChannel,
      'source_channel_id': ?channelId,
    });
    for (final p in t.photos) {
      form.files.add(MapEntry('photos[]', await MultipartFile.fromFile(p, filename: p.split(RegExp(r'[\\/]')).last)));
    }
    final r = await _dio(c).post<Object?>(ticketsPath, data: form);
    return parseTicketDetail(r.data).ticket;
  }

  @override
  Future<TicketDetail> reply(ClientConfig c, SessionContext x, String id, String message) async =>
      parseTicketDetail((await _dio(c).post<Object?>(replyPath(id), data: {'clientId': c.clientId, 'message': message})).data);
}

DateTime? _day(DateTime? d) => d == null ? null : DateTime(d.year, d.month, d.day);

String _isoDay(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "24 Dec 2026".
String ticketDate(DateTime d) => '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

/// "04 Dec 2026, 08:49 AM".
String ticketDateTime(DateTime d) => '${ticketDate(d)}, ${(d.hour % 12 == 0 ? 12 : d.hour % 12).toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';

Map<Object?, Object?> _data(Object? body) {
  final j = body is String ? jsonDecode(body) : body;
  if (j is! Map || j['status'] == false || j['data'] is! Map) throw const FormatException('not the expected answer');
  return j['data'] as Map;
}

String? _str(Object? v) => v == null || '$v'.trim().isEmpty ? null : '$v'.trim();

List<Map<Object?, Object?>> _rows(Map<Object?, Object?> d, String key) {
  final r = d[key];
  if (r is! List) throw FormatException('no $key');
  return [for (final x in r) if (x is Map) x];
}

List<TicketOption> _options(Map<Object?, Object?> d, String key) => [
      for (final r in _rows(d, key))
        if (_str(r['id']) != null && _str(r['label']) != null) TicketOption(id: _str(r['id'])!, label: _str(r['label'])!, parentId: _str(r['type_id'])),
    ];

/// The lists a ticket is filled in from. Throws [FormatException] when the answer says no or is not this shape.
HelpdeskMasters parseMasters(Object? body) {
  final d = _data(body);
  return HelpdeskMasters(
    types: _options(d, 'types'),
    categories: _options(d, 'categories'),
    priorities: _options(d, 'priorities'),
    channels: d['channels'] is List ? _options(d, 'channels') : const [],
  );
}

Ticket _ticket(Map<Object?, Object?> r) {
  final id = _str(r['id']);
  if (id == null) throw const FormatException('a ticket without an id');
  return Ticket(
    id: id,
    reference: _str(r['reference']) ?? '',
    subject: _str(r['subject']) ?? '',
    type: _str(r['type']) ?? '',
    category: _str(r['category']) ?? '',
    status: TicketStatus.parse(_str(r['status'])),
    priority: _str(r['priority']) ?? '',
    submittedAt: DateTime.tryParse(_str(r['submitted_at']) ?? '')?.toLocal(),
    dueDate: _day(DateTime.tryParse(_str(r['due_date']) ?? '')),
  );
}

/// The resident's tickets, newest first when the server sends dates.
List<Ticket> parseTickets(Object? body) => [for (final r in _rows(_data(body), 'tickets')) _ticket(r)];

TicketDetail parseTicketDetail(Object? body) {
  final t = _data(body)['ticket'];
  if (t is! Map) throw const FormatException('no ticket');
  return TicketDetail(
    ticket: _ticket(t),
    description: _str(t['description']) ?? '',
    preferredDate: DateTime.tryParse(_str(t['preferred_date']) ?? ''),
    escalation: _str(t['escalation_level']) ?? '',
    photos: [for (final p in t['photos'] is List ? t['photos'] as List : const []) ?_str(p)],
    updates: [
      for (final u in t['updates'] is List ? t['updates'] as List : const [])
        if (u is Map && _str(u['message']) != null)
          TicketUpdate(author: _str(u['author']) ?? '', message: _str(u['message'])!, status: _str(u['status']) == null ? null : TicketStatus.parse(_str(u['status'])), at: DateTime.tryParse(_str(u['created_at']) ?? '')),
    ],
  );
}

/// The Helpdesk's state: the resident's tickets, the lists a ticket is filled in from, and the calls that change them.
/// It belongs to one society, building and year: a change of any of them (or signing out) drops what it holds.
class HelpdeskController extends ChangeNotifier {
  HelpdeskController(this.repo, this._client, this._context);
  final HelpdeskRepository repo;
  final ClientConfig? Function() _client;
  final SessionContext? Function() _context;

  /// Newest first (a ticket with no date last).
  List<Ticket>? tickets;
  bool loading = false;
  String? err;
  TicketFilter filter = TicketFilter.all;

  HelpdeskMasters? masters;
  bool mastersLoading = false;
  String? mastersErr;

  /// Bumped when what is held stops being the resident's: an answer that was asked for before it is thrown away.
  int _era = 0;
  bool _disposed = false;

  bool get canReply => repo.canReply;

  /// The server's helpdesk is not there yet: "almost ready", no calls. (A demo server's session has no server to ask.)
  bool get soon => !repo.ready && _context() != null;
  /// What the chip and the search box leave of the list.
  List<Ticket> shown([String query = '']) => [...?tickets?.where((t) => filter.allows(t.status) && t.matches(query))];

  void setFilter(TicketFilter f) {
    if (filter == f) return;
    filter = f;
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Drops everything held (signed out, another building or year).
  void reset() {
    _era++;
    tickets = null;
    err = null;
    loading = false;
    masters = null;
    mastersErr = null;
    mastersLoading = false;
    filter = TicketFilter.all;
    notifyListeners();
  }

  /// Loads the list (again, with [refresh]); a pull to refresh keeps the old list on screen until the new one is there.
  Future<void> load({bool refresh = false}) async {
    final c = _client(), x = _context();
    if (c == null || soon || loading || (tickets != null && !refresh)) return;
    if (x == null) {
      tickets = const []; // a demo server's session has no tickets
      notifyListeners();
      return;
    }
    final era = _era;
    loading = true;
    err = null;
    notifyListeners();
    try {
      final list = await repo.list(c, x);
      if (era != _era) return;
      tickets = [...list]..sort((a, b) => (b.submittedAt ?? DateTime(0)).compareTo(a.submittedAt ?? DateTime(0)));
    } catch (e) {
      debugPrint('Tickets not loaded: ${e.runtimeType}');
      if (era == _era) err = 'We couldn’t load your tickets';
    } finally {
      if (era == _era) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMasters({bool retry = false}) async {
    final c = _client(), x = _context();
    if (c == null || soon || mastersLoading || (masters != null && !retry)) return;
    final era = _era;
    mastersLoading = true;
    mastersErr = null;
    notifyListeners();
    try {
      if (x == null) throw StateError('no session context');
      final m = await repo.masters(c, x);
      if (era != _era) return;
      masters = m;
    } catch (e) {
      debugPrint('Ticket options not loaded: ${e.runtimeType}');
      if (era == _era) mastersErr = 'Couldn’t load options';
    } finally {
      if (era == _era) {
        mastersLoading = false;
        notifyListeners();
      }
    }
  }

  /// Registers [t]; the list then loads again. Throws when the server does not take it (the form keeps what was typed).
  Future<Ticket> create(NewTicket t) async {
    final c = _client(), x = _context();
    if (c == null || x == null) throw StateError('not signed in');
    final made = await repo.create(c, x, t, channelId: masters?.channelId);
    load(refresh: true).ignore();
    return made;
  }

  Future<TicketDetail> detail(String id) {
    final c = _client(), x = _context();
    if (c == null || x == null) return Future.error(StateError('not signed in'));
    return repo.detail(c, x, id);
  }

  Future<TicketDetail> reply(String id, String message) {
    final c = _client(), x = _context();
    if (c == null || x == null) return Future.error(StateError('not signed in'));
    return repo.reply(c, x, id, message);
  }
}
