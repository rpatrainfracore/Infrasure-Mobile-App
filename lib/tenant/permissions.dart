import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/network/client_api_client.dart';
import 'auth.dart';
import 'client.dart';
import 'store.dart';

/// The parts of the app a society can switch on for a resident, in the order Home lists them. [key] is the name the
/// society's server uses for it.
enum AppModule {
  myMaintenance('my_maintenance', 'My Maintenance', 'receipt', 'Bills & receipts'),
  myProfile('my_profile', 'My Profile', 'user', 'Your details'),
  myBuilding('my_building', 'My Building', 'bld', 'About your building'),
  myCommittee('my_committee', 'My Committee', 'users3', 'Committee members'),
  myTenants('my_tenants', 'My Tenants', 'key', 'Tenant details'),
  myBookings('my_bookings', 'My Bookings', 'calchk', 'Amenities & events'),
  myApprovals('my_approvals', 'My Approvals', 'chksq', 'Requests to approve');

  const AppModule(this.key, this.title, this.icon, this.sub);
  final String key, title, icon, sub;

  static AppModule? byKey(String? key) {
    for (final m in values) {
      if (m.key == key) return m;
    }
    return null;
  }
}

/// "Yes", "Y", "1" and "true" (any case) switch a module on; anything else, or nothing, leaves it off.
bool isOn(Object? v) => const {'yes', 'y', '1', 'true'}.contains('$v'.trim().toLowerCase());

/// The modules one resident may use.
class Permissions {
  const Permissions(this.on);
  final Set<AppModule> on;

  static const none = Permissions({});

  bool allows(AppModule m) => on.contains(m);

  /// From the server's answer. Throws [FormatException] when it says no or has no permissions; keys the app does not know
  /// are ignored and a missing key is off.
  factory Permissions.fromApi(Object? body) {
    final j = body is String ? jsonDecode(body) : body;
    if (j is! Map || j['status'] == false || j['data'] is! Map || (j['data'] as Map)['permissions'] is! Map) throw const FormatException('no permissions');
    final p = (j['data'] as Map)['permissions'] as Map;
    return Permissions({for (final m in AppModule.values) if (isOn(p[m.key])) m});
  }

  String encode() => jsonEncode([for (final m in on) m.key]);

  static Permissions? tryParse(String? s) {
    if (s == null) return null;
    try {
      final j = jsonDecode(s);
      if (j is! List) return null;
      return Permissions({for (final k in j) ?AppModule.byKey('$k')});
    } catch (_) {
      return null;
    }
  }
}

/// What went wrong, for the log: the HTTP status or the kind of failure. Never a header, a body or a URL.
String why(Object e) => e is DioException ? (e.response?.statusCode != null ? 'HTTP ${e.response!.statusCode}' : e.type.name) : (e is FormatException ? 'unexpected answer' : 'error');

/// The server no longer accepts the resident's token (401): the session is over.
class PermissionsExpired implements Exception {
  const PermissionsExpired();
}

abstract class PermissionRepository {
  /// What [x], the signed-in resident of [c], may use. Throws [PermissionsExpired] on a refused token, anything else
  /// when it cannot be had.
  Future<Permissions> fetch(ClientConfig c, SessionContext x);
}

/// Debug and profile builds only (`--dart-define=DEBUG_PERMS_FLIP=my_building`): that module alternates on and off with
/// every answer, to watch a live change on a phone whose server cannot switch it. A release build ignores it.
PermissionRepository debugFlip(PermissionRepository real) {
  const key = String.fromEnvironment('DEBUG_PERMS_FLIP');
  final m = kReleaseMode ? null : AppModule.byKey(key);
  return m == null ? real : _Flip(real, m);
}

class _Flip implements PermissionRepository {
  _Flip(this.real, this.module);
  final PermissionRepository real;
  final AppModule module;
  int _n = 0;

  @override
  Future<Permissions> fetch(ClientConfig c, SessionContext x) async {
    final p = await real.fetch(c, x);
    final even = _n++ % 2 == 0;
    return even ? p : Permissions({...p.on}..remove(module));
  }
}

/// The society's own server, as the signed-in resident: [ClientApiClient] sends their user token (never the app's
/// mobile token), with the building and year as query parameters.
// The brief said POST; the test server's route answers 405 with "Allow: GET, HEAD". So GET goes first and POST is the
// fallback (on a 405), and the one that worked is remembered for the run. Without a body (or extra parameters) first;
// on another 4xx (not 401) it is sent again with clientId and buildingId (a body for POST, query parameters for GET).
// What worked is logged (no tokens) as "Menu permissions: …".
// TODO(backend): confirm the method and whether clientId / buildingId are needed with the society ERP team.
class HttpPermissionRepository implements PermissionRepository {
  HttpPermissionRepository(this.store, {required this.refresh, this.adapter});
  final ClientStore store;
  final HttpClientAdapter? adapter;
  final Future<Session> Function(ClientConfig c, Session s) refresh;
  final _apis = <String, ClientApiClient>{};
  String _method = 'GET';
  bool _params = false;

  static const path = '/api/mobile-app/menu-permissions';

  @override
  Future<Permissions> fetch(ClientConfig c, SessionContext x) async {
    final dio = _apis.putIfAbsent('${c.clientId} ${c.baseUrl}', () => ClientApiClient(c, store, adapter: adapter, refresh: (s) => refresh(c, s))).dio;
    final extra = {'clientId': c.clientId, 'buildingId': x.buildingId};

    Future<Permissions> call(String method, bool params) async {
      try {
        final r = await dio.request<Object?>(
          path,
          // No cache on the way: a module switched off a minute ago must show now. Not reported on a 403 (it would ask again).
          options: Options(method: method, headers: {'Cache-Control': 'no-cache'}, extra: {ClientApiClient.keepForbidden: true}),
          data: method == 'POST' && params ? extra : null,
          queryParameters: method == 'GET' && params ? extra : null,
        );
        final p = Permissions.fromApi(r.data);
        debugPrint('Menu permissions: $method ${params ? 'with' : 'without'} clientId/buildingId → ok');
        _method = method;
        _params = params;
        return p;
      } on DioException catch (e) {
        debugPrint('Menu permissions: $method ${params ? 'with' : 'without'} clientId/buildingId → ${why(e)}');
        if (e.response?.statusCode == 401) throw const PermissionsExpired();
        rethrow;
      }
    }

    bool refused(DioException e, {bool not405 = false}) {
      final code = e.response?.statusCode;
      return code != null && code >= 400 && code < 500 && code != 401 && !(not405 && code == 405);
    }

    Future<Permissions> withMethod(String method) async {
      if (_params) return call(method, true);
      try {
        return await call(method, false);
      } on DioException catch (e) {
        if (!refused(e, not405: true) || e.response?.statusCode == 405) rethrow;
        return call(method, true);
      }
    }

    try {
      return await withMethod(_method);
    } on DioException catch (e) {
      if (e.response?.statusCode != 405) rethrow;
      return withMethod(_method == 'GET' ? 'POST' : 'GET');
    }
  }
}

/// The resident's modules. Without a context (a demo server's session) everything is on and nothing is fetched.
/// Otherwise: what the server last said, kept per user on the phone; with nothing known, no module that needs a
/// permission shows.
class PermissionController extends ChangeNotifier {
  PermissionController(this.repo, this.store, this._client, this._context, {required this.onExpired, this.pollEvery = const Duration(seconds: 60)});
  final PermissionRepository repo;
  final ClientStore store;
  final ClientConfig? Function() _client;
  final SessionContext? Function() _context;

  /// Called when the server refuses the resident's token.
  final void Function() onExpired;

  /// While the app is in front, the server is asked again this often (a module switched off or on shows without signing out).
  final Duration pollEvery;

  /// Null until the server (or the phone's saved copy) has said.
  Permissions? perms;
  bool loading = false;

  /// The last attempt failed.
  bool failed = false;

  int _era = 0;
  bool _disposed = false;
  Future<void>? _running;
  bool _again = false, _paused = false;
  Timer? _poll;
  Timer? _cooling;

  bool allows(AppModule m) => _context() == null || (perms?.allows(m) ?? false);

  /// Nothing is known yet and nothing has failed: the answer is on its way (screens show a skeleton, not a gap).
  bool get pending => _context() != null && perms == null && !failed;

  /// Nothing is known and the last try failed: Home says so, with a Retry.
  bool get unavailable => _context() != null && perms == null && failed;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    _cooling?.cancel();
    super.dispose();
  }

  /// The app went to the background: no more asking on a timer.
  void pause() {
    _paused = true;
    _poll?.cancel();
    _poll = null;
  }

  /// The app is in front again: asks at once, then every [pollEvery].
  void resume() {
    _paused = false;
    if (_context() == null) return;
    load().ignore();
  }

  void _watch() {
    if (_paused || _poll != null || _context() == null) return;
    _poll = Timer.periodic(pollEvery, (_) {
      if (_context() == null) return;
      load().ignore();
    });
  }

  /// A call was refused with a 403: what the resident may use has probably changed. Not more than every few seconds.
  void forbidden() {
    if (_context() == null || _cooling != null) return;
    _cooling = Timer(const Duration(seconds: 5), () => _cooling = null);
    load().ignore();
  }

  /// The copy saved for this resident, if nothing newer is known yet.
  Future<void> restore() async {
    final c = _client(), x = _context();
    if (c == null || x == null || perms != null) return;
    final era = _era;
    final saved = await store.permissions(c, x.userId);
    if (saved == null || era != _era || perms != null) return;
    perms = saved;
    notifyListeners();
  }

  /// Signed out or another society: nothing is kept.
  void reset() {
    _era++;
    _paused = false;
    perms = null;
    loading = false;
    failed = false;
    _poll?.cancel();
    _poll = null;
    _cooling?.cancel();
    _cooling = null;
    notifyListeners();
  }

  /// Asks the server, always (nothing is cached). A call while one runs gets one more after it: the running one may have
  /// been asked before the change.
  Future<void> load() {
    final r = _running;
    if (r != null) {
      _again = true;
      return r;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  Future<void> _loop() async {
    do {
      _again = false;
      await _load();
    } while (_again);
  }

  Future<void> _load() async {
    final c = _client(), x = _context();
    if (c == null || x == null) return;
    final era = _era;
    _watch(); // also after a failed try: the timer asks again
    loading = true;
    notifyListeners();
    try {
      final p = await repo.fetch(c, x);
      if (era != _era) return;
      perms = p;
      failed = false;
      store.savePermissions(c, x.userId, p).catchError((Object e) => debugPrint('Menu permissions not saved: ${e.runtimeType}')).ignore();
    } on PermissionsExpired {
      if (era == _era) onExpired();
    } catch (e) {
      debugPrint('Menu permissions not loaded: ${why(e)}');
      if (era == _era) failed = true;
    } finally {
      if (era == _era) {
        loading = false;
        notifyListeners();
      }
    }
  }
}
