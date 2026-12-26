import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/network/client_api_client.dart';
import 'auth.dart';
import 'client.dart';
import 'helpdesk.dart' show ticketDate;
import 'permissions.dart' show why;
import 'store.dart';

/// A field of a society server's answer, looked up by its name in lower case without underscores: the server names its
/// fields in mixed styles (BuildingName, committeeMeetingAddress, building_id). Every field may be missing, null, text or
/// a number, and every reader here copes with each.
class Fields {
  Fields(Map<Object?, Object?> m)
      : _raw = m,
        _m = {for (final e in m.entries) _n('${e.key}'): e.value};
  final Map<Object?, Object?> _raw;
  final Map<String, Object?> _m;
  static String _n(String k) => k.toLowerCase().replaceAll('_', '');

  /// The first of [keys] that is present.
  Object? operator [](String k) => _m[_n(k)];

  /// The first field of these names that holds text.
  String? any(List<String> keys) {
    for (final k in keys) {
      final v = str(k);
      if (v != null) return v;
    }
    return null;
  }

  String? str(String k) {
    final v = this[k];
    if (v == null || v is Map || v is List) return null;
    final s = '$v'.trim();
    return s.isEmpty || s == 'null' ? null : s;
  }

  int? integer(String k) {
    final v = this[k];
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim()) ?? double.tryParse(v.trim())?.toInt();
    return null;
  }

  /// An amount: 1250, "1250.50" or "1,250.50" (a rupee sign or "Rs" in front is ignored).
  double? number(String k) {
    final v = this[k];
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.replaceAll(RegExp(r'[^0-9.\-]'), ''));
    return null;
  }

  bool flag(String k) {
    final v = this[k];
    if (v is bool) return v;
    return const {'1', 'true', 'yes', 'y'}.contains('$v'.trim().toLowerCase());
  }

  /// A date (and time) as DateTime, or null when it is none.
  DateTime? when(String k) {
    final s = str(k);
    if (s == null || s.startsWith('0000')) return null;
    return DateTime.tryParse(s);
  }

  /// A date as "24 Dec 2026"; text that is not a date as it is.
  String? date(String k) {
    final s = str(k);
    if (s == null) return null;
    final d = when(k);
    return d == null ? s : ticketDate(d);
  }

  /// The plain fields not named in [used], as facts (labelled from the server's own name, a date as "24 Dec 2026", a
  /// yes/no as Yes/No). Ids, links, tokens, files, photos and ID documents are never listed.
  List<Fact> others(Iterable<String> used) {
    final skip = used.map(_n).toSet();
    final out = <Fact>[];
    for (final e in _raw.entries) {
      final k = _n('${e.key}'), v = e.value;
      if (skip.contains(k) || _hidden(k) || v == null || v is Map || v is List) continue;
      final t = v is bool ? (v ? 'Yes' : 'No') : '$v'.trim();
      if (t.isEmpty || t == 'null' || t.startsWith('0000')) continue;
      if (k.endsWith('by') && RegExp(r'^\d+$').hasMatch(t)) continue; // "booked by": 7 is a user id, no name
      final d = RegExp(r'^\d{4}-\d\d-\d\d').hasMatch(t) ? DateTime.tryParse(t) : null;
      out.add((humanise('${e.key}'), d == null ? t : ticketDate(d)));
    }
    return out;
  }

  static bool _hidden(String k) =>
      k.endsWith('id') || k.startsWith('id') || const ['url', 'token', 'path', 'password', 'aadhaar', 'aadhar', 'photo', 'image', 'document', 'file', 'gst', 'created', 'updated', 'modified', 'deleted'].any(k.contains) || const {'pan', 'panno', 'pannumber'}.contains(k);

  Fields? map(String k) {
    final v = this[k];
    return v is Map ? Fields(v) : null;
  }

  List<Fields> rows(String k) {
    final v = this[k];
    return v is List ? [for (final x in v) if (x is Map) Fields(x)] : const [];
  }
}

/// "receiptNumber" and "paid_by" read "Receipt number" and "Paid by".
String humanise(String key) {
  final words = key.replaceAllMapped(RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m[1]} ${m[2]}').replaceAll('_', ' ').trim().toLowerCase();
  return words.isEmpty ? key : words[0].toUpperCase() + words.substring(1);
}

/// One line of a module's details: a label and its value, already as text (a date reads "24 Dec 2026").
typedef Fact = (String label, String value);

/// A titled group of [Fact]s (only the facts the server has are in it, and only groups with any are kept).
class FactGroup {
  const FactGroup(this.title, this.facts);
  final String title;
  final List<Fact> facts;
}

FactGroup? factGroup(String title, List<(String, String?)> rows) {
  final facts = <Fact>[for (final (l, v) in rows) if (v != null) (l, v)];
  return facts.isEmpty ? null : FactGroup(title, facts);
}

/// The `data` of a server answer. Throws [FormatException] when the answer says no, is not JSON or has no `data`.
Object? answerData(Object? body) {
  final j = body is String ? jsonDecode(body) : body;
  if (j is! Map) throw const FormatException('not the expected answer');
  final st = j['status'];
  if (st == false || '$st'.toLowerCase() == 'false' || st == 0) throw const FormatException('the server said no');
  if (j['data'] == null) throw const FormatException('no data');
  return j['data'];
}

/// Throws [FormatException] when a server answer says no. An answer with no `data` is fine (an action's answer).
void answerOk(Object? body) {
  final j = body is String && body.isNotEmpty ? jsonDecode(body) : body;
  if (j is Map) {
    final st = j['status'];
    if (st == false || '$st'.toLowerCase() == 'false' || st == 0) throw const FormatException('the server said no');
  }
}

/// [answerData] as fields; throws unless it is an object.
Fields answerFields(Object? body) {
  final d = answerData(body);
  if (d is! Map) throw const FormatException('data is not an object');
  return Fields(d);
}

/// The society's own server as the signed-in resident ([ClientApiClient]: their user token, never the app's mobile token;
/// the building and the financial year as query parameters). One client per society.
class ServerApi {
  ServerApi(this.store, {required this.refresh, this.adapter});
  final ClientStore store;
  final HttpClientAdapter? adapter;
  final Future<Session> Function(ClientConfig c, Session s) refresh;
  final _apis = <String, ClientApiClient>{};

  Dio dio(ClientConfig c) => _apis.putIfAbsent('${c.clientId} ${c.baseUrl}', () => ClientApiClient(c, store, adapter: adapter, refresh: (s) => refresh(c, s))).dio;
}

/// One module's data from the society's server: asked for with the resident's building and year.
abstract class ModuleRepository<T> {
  /// False while the server's path is not agreed (see [apiReady]): the screen says "almost ready", nothing is asked.
  bool get ready => true;

  Future<T> fetch(ClientConfig c, SessionContext x);
}

/// A module that is one GET: [path] answered by [parse] (which throws [FormatException] for an answer that is no good).
class HttpModuleRepository<T> extends ModuleRepository<T> {
  HttpModuleRepository(this.api, this.path, this.parse);
  final ServerApi api;
  final String path;
  final T Function(Object? body) parse;

  @override
  bool get ready => apiReady(path);

  @override
  Future<T> fetch(ClientConfig c, SessionContext x) async => parse((await api.dio(c).get<Object?>(path)).data);
}

/// What one module holds: its [data], asked for when its screen opens, and dropped with a change of society, building,
/// year or sign-in (it belongs to them). Subclasses add their own actions.
class LoadController<T> extends ChangeNotifier {
  LoadController(this._client, this._context, {required this.what, required this.fetch, this.ready = _always, required this.demo});
  static bool _always() => true;
  final ClientConfig? Function() _client;
  final SessionContext? Function() _context;

  /// "your building": the error says "We couldn’t load your building".
  final String what;
  final Future<T> Function(ClientConfig c, SessionContext x) fetch;

  /// False while the server's path is not agreed (see [apiReady]): the screen says "almost ready", nothing is asked.
  final bool Function() ready;

  /// What a demo server's session shows (it has no building or year to ask with): nothing, or the demo's own.
  final T Function() demo;

  /// Null until the first answer.
  T? data;
  bool loading = false, _opened = false;
  String? err;

  int _era = 0;
  bool _disposed = false;

  @protected
  SessionContext? get context => _context();

  @protected
  ClientConfig? get client => _client();

  /// The era a load started in: an answer from an earlier one is thrown away.
  @protected
  int get era => _era;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  bool get soon => !ready() && _context() != null;

  /// Signed out or another society, building or year: nothing is kept.
  void reset() {
    _era++;
    data = null;
    err = null;
    loading = false;
    notifyListeners();
  }

  /// The context changed: what was held is dropped, and loaded again if the screen had been opened.
  void reload() {
    reset();
    if (_opened) load().ignore();
  }

  Future<void> load({bool refresh = false}) async {
    _opened = true;
    final c = _client(), x = _context();
    if (c == null || soon || loading || (data != null && !refresh)) return;
    if (x == null) {
      data = demo();
      notifyListeners();
      return;
    }
    final era = _era;
    loading = true;
    err = null;
    notifyListeners();
    try {
      final d = await fetch(c, x);
      if (era == _era) data = d;
    } catch (e) {
      debugPrint('$what not loaded: ${why(e)}');
      if (era == _era) err = 'We couldn’t load $what';
    } finally {
      if (era == _era) {
        loading = false;
        notifyListeners();
      }
    }
  }
}
