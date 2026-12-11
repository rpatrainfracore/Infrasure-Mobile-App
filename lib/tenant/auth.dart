import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'client.dart';
import 'store.dart';

/// Tokens from a society's server. The session lasts while the refresh token does.
class Session {
  const Session({required this.accessToken, required this.refreshToken, required this.expiresAt});
  final String accessToken, refreshToken;
  final DateTime expiresAt;

  bool get valid => DateTime.now().isBefore(expiresAt);

  String encode() => jsonEncode({'access': accessToken, 'refresh': refreshToken, 'expires': expiresAt.toIso8601String()});

  static Session? tryParse(String? s) {
    if (s == null) return null;
    try {
      final j = jsonDecode(s) as Map<String, Object?>;
      return Session(accessToken: j['access']! as String, refreshToken: j['refresh']! as String, expiresAt: DateTime.parse(j['expires']! as String));
    } catch (_) {
      return null;
    }
  }
}

/// Sign-in failures; [message] is what the user sees.
enum AuthError {
  invalid('Incorrect username or password'),
  invalidOtp('Incorrect username or OTP'),

  /// The server no longer accepts the saved session: signed out, deactivated or role changed.
  sessionEnded('Your session has ended. Sign in again.'),
  network('Check your internet and try again');

  const AuthError(this.message);
  final String message;
}

class AuthException implements Exception {
  const AuthException(this.error);
  final AuthError error;
  @override
  String toString() => 'AuthException(${error.name})';
}

/// Signs residents in to their own society's server ([ClientConfig.baseUrl]); usernames are unique only within a society.
abstract class AuthRepository {
  Future<Session> login(ClientConfig c, String username, String password);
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

  /// clientId -> username -> password.
  static const users = {
    'skyline': {'demo': 'demo123', 'aditi': 'aditi123'},
    'greenmeadows': {'demo': 'green123'},
    'lakeview': {'demo': 'lake123'},
  };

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

  bool _known(ClientConfig c, String u) => (users[c.clientId]?.containsKey(u) ?? false) && !deactivated.contains(u);

  @override
  Future<Session> login(ClientConfig c, String username, String password) async {
    await _call(c, '/auth/login');
    if (!_known(c, username) || users[c.clientId]?[username] != password) throw const AuthException(AuthError.invalid);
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
