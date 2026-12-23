import 'dart:convert';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'client.dart';
import 'store.dart';

/// Who is signed in and where, as the login answer says: the user, their owner record, the building and the financial
/// year. Kept with the user token, and the one place the rest of the app reads them from.
class SessionContext {
  const SessionContext({
    required this.userId,
    required this.username,
    required this.buildingId,
    this.fullName,
    this.email,
    this.mobile,
    this.roleId,
    this.ownerId,
    this.ownerName,
    this.lotNumber,
    this.residenceType,
    this.buildingNumber,
    this.buildingName,
    this.financialYearId,
    this.financialYearLabel,
  });

  final String userId, username, buildingId;
  final String? fullName, email, mobile, roleId, ownerId, ownerName, lotNumber, residenceType, buildingNumber, buildingName, financialYearId, financialYearLabel;

  /// Who the app greets: the owner's name, else the user's.
  String get name => ownerName ?? fullName ?? username;

  /// From the login answer's `data`. Throws [FormatException] without a user or a building. Ids and numbers may come as
  /// strings or numbers.
  factory SessionContext.fromApi(Map<Object?, Object?> d) {
    Map<Object?, Object?> sub(String k) => d[k] is Map ? d[k]! as Map<Object?, Object?> : const {};
    String? str(Object? v) => v == null || '$v'.trim().isEmpty ? null : '$v'.trim();
    final user = sub('user'), owner = sub('owner'), building = sub('building'), ctx = sub('context');
    return SessionContext(
      userId: str(user['id']) ?? (throw const FormatException('user missing')),
      username: str(user['username']) ?? (throw const FormatException('username missing')),
      buildingId: str(ctx['building_id']) ?? str(building['id']) ?? (throw const FormatException('building missing')),
      fullName: str(user['fullname']),
      email: str(user['email']),
      mobile: str(user['mobile']),
      roleId: str(user['role_id']),
      ownerId: str(owner['owner_id']),
      ownerName: str(owner['owner_name']),
      lotNumber: str(owner['lot_number']),
      residenceType: str(owner['residence_type']),
      buildingNumber: str(building['number']),
      buildingName: str(building['name']),
      financialYearId: str(ctx['financial_year_id']),
      financialYearLabel: str(ctx['financial_year_label']),
    );
  }

  Map<String, Object?> toJson() => {
        'userId': userId,
        'username': username,
        'buildingId': buildingId,
        'fullName': fullName,
        'email': email,
        'mobile': mobile,
        'roleId': roleId,
        'ownerId': ownerId,
        'ownerName': ownerName,
        'lotNumber': lotNumber,
        'residenceType': residenceType,
        'buildingNumber': buildingNumber,
        'buildingName': buildingName,
        'financialYearId': financialYearId,
        'financialYearLabel': financialYearLabel,
      };

  /// The same context on another financial year.
  SessionContext withFinancialYear(String id, String label) => SessionContext.fromJson({...toJson(), 'financialYearId': id, 'financialYearLabel': label});

  factory SessionContext.fromJson(Map<String, Object?> j) => SessionContext(
        userId: j['userId']! as String,
        username: j['username']! as String,
        buildingId: j['buildingId']! as String,
        fullName: j['fullName'] as String?,
        email: j['email'] as String?,
        mobile: j['mobile'] as String?,
        roleId: j['roleId'] as String?,
        ownerId: j['ownerId'] as String?,
        ownerName: j['ownerName'] as String?,
        lotNumber: j['lotNumber'] as String?,
        residenceType: j['residenceType'] as String?,
        buildingNumber: j['buildingNumber'] as String?,
        buildingName: j['buildingName'] as String?,
        financialYearId: j['financialYearId'] as String?,
        financialYearLabel: j['financialYearLabel'] as String?,
      );
}

/// A signed-in resident of a society: the user token, until [expiresAt], and their [context] (null for the demo
/// servers' sessions). There is no refresh token yet: the server has no refresh call, so [refreshToken] stays empty.
class Session {
  const Session({required this.accessToken, this.refreshToken = '', required this.expiresAt, this.context});
  final String accessToken, refreshToken;
  final DateTime expiresAt;
  final SessionContext? context;

  bool get valid => DateTime.now().isBefore(expiresAt);

  String encode() => jsonEncode({'access': accessToken, 'refresh': refreshToken, 'expires': expiresAt.toIso8601String(), 'ctx': context?.toJson()});

  static Session? tryParse(String? s) {
    if (s == null) return null;
    try {
      final j = jsonDecode(s) as Map<String, Object?>;
      final ctx = j['ctx'];
      return Session(
        accessToken: j['access']! as String,
        refreshToken: j['refresh'] as String? ?? '',
        expiresAt: DateTime.parse(j['expires']! as String),
        context: ctx is Map ? SessionContext.fromJson(ctx.cast<String, Object?>()) : null,
      );
    } catch (_) {
      return null;
    }
  }

  /// From the login answer's `data` (`token`, `expires_at`, and the context). Throws [FormatException] if the token, the
  /// expiry or the context is missing or unreadable.
  factory Session.fromLogin(Map<Object?, Object?> d) {
    final token = d['token'];
    if (token is! String || token.isEmpty) throw const FormatException('token missing');
    return Session(accessToken: token, expiresAt: DateTime.parse('${d['expires_at']}'), context: SessionContext.fromApi(d));
  }
}

/// Sign-in failures; [message] is what the user sees.
enum AuthError {
  invalid('Incorrect username or password'),
  invalidOtp('Incorrect username or OTP'),

  /// The server no longer accepts the saved session: signed out, deactivated or role changed.
  sessionEnded('Your session has ended. Sign in again.'),
  network('Check your internet and try again'),

  /// The server refused with its own words: [AppState.authMessage] has them.
  rejected('We couldn’t sign you in'),

  /// No way to sign in this way yet (its server calls do not exist).
  unavailable('This isn’t available yet');

  const AuthError(this.message);
  final String message;
}

class AuthException implements Exception {
  const AuthException(this.error, [this.detail]);
  final AuthError error;

  /// The server's own words, for [AuthError.rejected].
  final String? detail;
  @override
  String toString() => 'AuthException(${error.name})'; // never the detail: it may echo what was typed
}

/// Signs residents in to their own society's server ([ClientConfig.baseUrl]); usernames are unique only within a society.
abstract class AuthRepository {
  /// Whether this way of signing in works against the server yet; the others only say "Coming soon".
  bool supports(AuthMethod m);

  /// [buildingId]: the building the resident chose; the society's server needs it.
  Future<Session> login(ClientConfig c, String username, String password, {String? buildingId});
  Future<void> sendOtp(ClientConfig c, String username);
  Future<Session> verifyOtp(ClientConfig c, String username, String code);
  Future<void> resetPassword(ClientConfig c, String username, String code, String newPassword);
  Future<Session> sso(ClientConfig c, AuthMethod provider);

  /// A renewed session for [s] (a fresh lifetime each time), from its refresh token. Throws [AuthError.sessionEnded]
  /// when the server refuses it.
  Future<Session> refresh(ClientConfig c, Session s);
  Future<void> logout(ClientConfig c, Session s);
}

/// Demo servers: each society has its own users.
class MockAuthRepository implements AuthRepository {
  MockAuthRepository({this.delay = const Duration(milliseconds: 700)});
  final Duration delay;

  /// clientId -> username -> password for societies with their own demo users (tests add them); every other society
  /// has [anyOther].
  static final users = <String, Map<String, String>>{};

  /// Societies from the live ERP, until their own servers sign residents in (see [HttpAuthRepository]).
  static const anyOther = {'demo': 'demo123'};
  static Map<String, String> usersOf(ClientConfig c) => users[c.clientId] ?? anyOther;

  /// Server-side changes that end sessions: accounts switched off, and each account's role (default 'resident').
  /// Tests change these as an admin would.
  static final deactivated = <String>{}, _revoked = <String>{};
  static final roles = <String, String>{};

  /// Where the demo server keeps those records (signed-out tokens, switched-off accounts, roles), so they outlive an
  /// app restart as a real server's would. Null: memory only (tests that do not restart).
  static SecureStore? store;
  static const _storeKey = 'mockserver';

  /// Loads the server's records from [s] and keeps saving them there.
  static Future<void> restore(SecureStore s) async {
    store = s;
    _revoked.clear();
    deactivated.clear();
    roles.clear();
    try {
      final j = jsonDecode(await s.read(_storeKey) ?? '{}') as Map<String, Object?>;
      _revoked.addAll([...?(j['revoked'] as List?)?.cast<String>()]);
      deactivated.addAll([...?(j['deactivated'] as List?)?.cast<String>()]);
      roles.addAll({...?(j['roles'] as Map?)?.cast<String, String>()});
    } catch (e) {
      debugPrint('Demo server records unreadable, starting empty: $e');
    }
  }

  /// Saves the records; call after changing [deactivated] or [roles].
  static Future<void> save() async {
    try {
      await store?.write(_storeKey, jsonEncode({'revoked': [..._revoked], 'deactivated': [...deactivated], 'roles': roles}));
    } catch (e) {
      debugPrint('Demo server records not saved: $e');
    }
  }

  /// The last server URL called, so tests can see each society goes to its own server.
  String? lastUrl;

  Future<void> _call(ClientConfig c, String path) async {
    if (!isAllowedBaseUrl(c.baseUrl)) throw const AuthException(AuthError.network);
    lastUrl = '${c.baseUrl}$path';
    await Future<void>.delayed(delay);
  }

  /// What the demo server issues to [who]: the refresh token names the account and its role at sign-in.
  static Session sessionFor(ClientConfig c, String who) {
    final t = '${DateTime.now().microsecondsSinceEpoch}${_issued++}'; // unique even within one clock tick
    return Session(accessToken: 'demo-access-${c.clientId}-$who-$t', refreshToken: 'demo-refresh-${c.clientId}-$who-${roles[who] ?? 'resident'}-$t', expiresAt: DateTime.now().add(const Duration(days: 30)));
  }

  static var _issued = 0;

  Session _session(ClientConfig c, String who) => sessionFor(c, who);

  bool _known(ClientConfig c, String u) => usersOf(c).containsKey(u) && !deactivated.contains(u);

  @override
  bool supports(AuthMethod m) => true;

  @override
  Future<Session> login(ClientConfig c, String username, String password, {String? buildingId}) async {
    await _call(c, '/auth/login');
    if (!_known(c, username) || usersOf(c)[username] != password) throw const AuthException(AuthError.invalid);
    return _session(c, username);
  }

  /// Always "sent", so the screen never tells who has an account.
  @override
  Future<void> sendOtp(ClientConfig c, String username) => _call(c, '/auth/otp');

  /// Any 6-digit code works for a real user (demo).
  @override
  Future<Session> verifyOtp(ClientConfig c, String username, String code) async {
    await _call(c, '/auth/otp/verify');
    if (!_known(c, username) || !RegExp(r'^\d{6}$').hasMatch(code)) throw const AuthException(AuthError.invalidOtp);
    return _session(c, username);
  }

  @override
  Future<void> resetPassword(ClientConfig c, String username, String code, String newPassword) async {
    await _call(c, '/auth/password/reset');
    if (!_known(c, username) || !RegExp(r'^\d{6}$').hasMatch(code)) throw const AuthException(AuthError.invalidOtp);
  }

  @override
  Future<Session> sso(ClientConfig c, AuthMethod provider) async {
    await _call(c, '/auth/sso/${provider.name}');
    return _session(c, provider.name);
  }

  @override
  Future<Session> refresh(ClientConfig c, Session s) async {
    await _call(c, '/auth/refresh');
    final p = s.refreshToken.split('-'); // demo, refresh, client, who, role, time
    final ok = p.length == 6 && p[2] == c.clientId && !_revoked.contains(s.refreshToken) && !deactivated.contains(p[3]) && p[4] == (roles[p[3]] ?? 'resident');
    if (!ok) throw const AuthException(AuthError.sessionEnded);
    return _session(c, p[3]);
  }

  @override
  Future<void> logout(ClientConfig c, Session s) async {
    _revoked.add(s.refreshToken);
    await save();
    await _call(c, '/auth/logout');
  }
}

/// Signs in against the society's own server with the society's mobile token: `POST {client_url}/api/mobile-app/login`.
/// Logs nothing: no token, no headers, no URLs, nothing typed. Only the password sign-in exists; OTP, password reset and
/// Google / Microsoft say "Coming soon" until their server calls do.
class HttpAuthRepository implements AuthRepository {
  HttpAuthRepository({HttpClientAdapter? adapter, Future<String> Function()? deviceName})
      : _deviceName = deviceName ?? _phone,
        _dio = Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 15),
          sendTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 15),
          responseType: ResponseType.json,
          followRedirects: false, // the token must not follow a redirect to another host
        )) {
    if (adapter != null) _dio.httpClientAdapter = adapter;
  }
  final Dio _dio;
  final Future<String> Function() _deviceName;

  static const loginPath = '/api/mobile-app/login';

  /// "Model, Android 14": what the society's server lists as this sign-in's device.
  static Future<String> _phone() async {
    try {
      final i = await DeviceInfoPlugin().androidInfo;
      return '${i.model}, Android ${i.version.release}';
    } catch (_) {
      return 'Android phone';
    }
  }

  @override
  bool supports(AuthMethod m) => m == AuthMethod.password;

  @override
  Future<Session> login(ClientConfig c, String username, String password, {String? buildingId}) async {
    final token = c.mobileToken;
    if (token == null || token.isEmpty || buildingId == null || !isAllowedBaseUrl(c.baseUrl)) throw const AuthException(AuthError.unavailable);
    final Object? body;
    try {
      body = (await _dio.post<Object?>(
        '${c.baseUrl}$loginPath',
        data: {'clientId': c.clientId, 'buildingId': buildingId, 'username': username, 'password': password, 'deviceName': await _deviceName()},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      ))
          .data;
    } on DioException catch (e) {
      throw _refusal(e.response?.statusCode, e.response?.data);
    }
    return parseLogin(body, c.clientId);
  }

  /// The failure for an error answer: 401 is wrong credentials; another 4xx with the server's words shows them (a 422's
  /// field errors included); anything else, or no answer, is the network.
  static AuthException _refusal(int? code, Object? body) {
    if (code == 401 || code == 403) return const AuthException(AuthError.invalid);
    if (code != null && code >= 400 && code < 500) {
      final words = _words(body);
      if (words != null) return AuthException(AuthError.rejected, words);
    }
    return const AuthException(AuthError.network);
  }

  /// The server's message and, for a 422, the first complaint of each field.
  static String? _words(Object? body) {
    try {
      final j = body is String ? jsonDecode(body) : body;
      if (j is! Map) return null;
      final errors = j['errors'];
      final fields = errors is Map
          ? [for (final v in errors.values) if (v is List && v.isNotEmpty) '${v.first}' else if (v is String) v]
          : const <String>[];
      if (fields.isNotEmpty) return fields.join('\n');
      final m = j['message'];
      return m is String && m.trim().isNotEmpty ? m.trim() : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> sendOtp(ClientConfig c, String username) async => throw const AuthException(AuthError.unavailable);

  @override
  Future<Session> verifyOtp(ClientConfig c, String username, String code) async => throw const AuthException(AuthError.unavailable);

  @override
  Future<void> resetPassword(ClientConfig c, String username, String code, String newPassword) async => throw const AuthException(AuthError.unavailable);

  @override
  Future<Session> sso(ClientConfig c, AuthMethod provider) async => throw const AuthException(AuthError.unavailable);

  /// The session stands until the token expires: the server has no refresh call, so nothing is asked of it.
  // TODO(backend): when a refresh (or "who am I") call exists, ask it here and return the renewed session.
  @override
  Future<Session> refresh(ClientConfig c, Session s) async {
    if (!s.valid) throw const AuthException(AuthError.sessionEnded);
    return s;
  }

  /// Ends the session on this phone only: the server has no logout call, so the token stays valid there until it expires.
  // TODO(backend): call the server's logout when it exists.
  @override
  Future<void> logout(ClientConfig c, Session s) async {}
}

/// The session in a login answer for [clientId]. Throws [AuthException]: `status: false` is the server's own words; an
/// answer for another client or of an unexpected shape is the network.
Session parseLogin(Object? body, String clientId) {
  try {
    final j = body is String ? jsonDecode(body) : body;
    if (j is! Map) throw const FormatException('not an object');
    if (j['status'] == false) {
      final m = j['message'];
      throw AuthException(AuthError.rejected, m is String && m.trim().isNotEmpty ? m.trim() : null);
    }
    final d = j['data'];
    if (d is! Map) throw const FormatException('no data');
    final client = d['client'];
    if (client is Map && '${client['client_id']}'.trim() != clientId) throw const FormatException('another client');
    final s = Session.fromLogin(d);
    if (s.context!.financialYearLabel == null) {
      // Only the names of what the server sent, never a value: to see what shape it really answers in.
      final ctx = d['context'];
      debugPrint('Login answer has no financial year label. data keys: ${[...d.keys]}, context keys: ${ctx is Map ? [...ctx.keys] : 'none'}');
    }
    return s;
  } on FormatException {
    throw const AuthException(AuthError.network);
  }
}
