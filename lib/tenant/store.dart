import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'auth.dart';
import 'client.dart';
import 'permissions.dart';
import 'settings.dart';

/// Key-value secrets: the device keystore in the app, memory in tests.
abstract class SecureStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class DeviceStore implements SecureStore {
  const DeviceStore();
  static const _s = FlutterSecureStorage();
  @override
  Future<String?> read(String key) => _s.read(key: key);
  @override
  Future<void> write(String key, String value) => _s.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _s.delete(key: key);
}

class MemoryStore implements SecureStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// The connected society and its session, kept in [SecureStore]. Tokens are filed under their society.
class ClientStore {
  ClientStore(this._s);
  final SecureStore _s;

  /// Told when any call to the society's server is refused with a 403 (what the resident may use may have changed).
  void Function()? onForbidden;

  static const _clientKey = 'client';
  static String _sessionKey(ClientConfig c) => 'session.${c.clientId}';
  static String _settingsKey(ClientConfig c) => 'settings.${c.clientId}';
  static String _bioKey(ClientConfig c) => 'bio.${c.clientId}';
  static String _userKey(ClientConfig c) => 'user.${c.clientId}';
  static String _hideKey(ClientConfig c) => 'hide.${c.clientId}';
  static String _searchKey(ClientConfig c) => 'search.${c.clientId}';
  static String _tokenKey(ClientConfig c) => 'token.${c.clientId}';
  static String _buildingKey(ClientConfig c) => 'building.${c.clientId}';
  static String _permissionsKey(ClientConfig c) => 'permissions.${c.clientId}';
  static String _upiRefKey(ClientConfig c) => 'upiref.${c.clientId}';

  /// The saved society, its last settings and, if still valid, its session. Unreadable storage counts as empty and is cleared.
  Future<(ClientConfig?, Session?, ClientSettings?)> load() async {
    try {
      var c = ClientConfig.tryParse(await _s.read(_clientKey));
      if (c == null) return (null, null, null);
      c = c.withMobileToken(await _s.read(_tokenKey(c)));
      final s = Session.tryParse(await _s.read(_sessionKey(c)));
      return (c, s != null && s.valid ? s : null, ClientSettings.tryParse(await _s.read(_settingsKey(c))));
    } catch (e) {
      debugPrint('Secure storage unreadable, starting signed out: $e');
      try {
        await _s.delete(_clientKey);
      } catch (_) {}
      return (null, null, null);
    }
  }

  /// Keeps [c] and, apart from it, its mobile token (the ERP sent none: the old one goes).
  Future<void> saveClient(ClientConfig c) async {
    final t = c.mobileToken;
    await (t == null ? _s.delete(_tokenKey(c)) : _s.write(_tokenKey(c), t));
    await _s.write(_clientKey, c.encode());
  }

  Future<void> saveSession(ClientConfig c, Session s) => _s.write(_sessionKey(c), s.encode());

  /// [c]'s saved session, valid or not.
  Future<Session?> session(ClientConfig c) async => Session.tryParse(await _s.read(_sessionKey(c)));
  Future<void> saveSettings(ClientConfig c, ClientSettings s) => _s.write(_settingsKey(c), s.encode());

  /// The settings last saved for [c], or null.
  Future<ClientSettings?> savedSettings(ClientConfig c) async {
    try {
      return ClientSettings.tryParse(await _s.read(_settingsKey(c)));
    } catch (_) {
      return null;
    }
  }

  /// The id of the building [c]'s resident last chose on the sign-in screen, or null.
  Future<String?> building(ClientConfig c) async {
    try {
      return await _s.read(_buildingKey(c));
    } catch (_) {
      return null;
    }
  }

  Future<void> saveBuilding(ClientConfig c, String id) => _s.write(_buildingKey(c), id);

  /// Biometric unlock for [c]: 'on', 'off' (turned off or declined), or null (never asked).
  Future<String?> bio(ClientConfig c) => _s.read(_bioKey(c));
  Future<void> saveBio(ClientConfig c, bool on) => _s.write(_bioKey(c), on ? 'on' : 'off');

  /// "Hide app in Recents" for [c]: on only when saved 'on' (off by default).
  Future<bool> hideRecents(ClientConfig c) async => await _s.read(_hideKey(c)) == 'on';
  Future<void> saveHideRecents(ClientConfig c, bool on) => _s.write(_hideKey(c), on ? 'on' : 'off');

  /// Every `tr` sent to a UPI app, by bill id, oldest first: {tr, at, amount, app, result}. Kept for checking the payments
  /// with the backend later; stays after sign-out (it belongs to the bill). shortcut: never trimmed, a few hundred bytes a
  /// payment; cut it once the verify API has confirmed old ones.
  Future<Map<String, List<Map<String, Object?>>>> upiAttempts(ClientConfig c) async {
    try {
      final m = jsonDecode(await _s.read(_upiRefKey(c)) ?? '{}') as Map;
      return {
        for (final e in m.entries)
          if (e.value is List) '${e.key}': [for (final a in e.value as List) if (a is Map) a.cast<String, Object?>()],
      };
    } catch (_) {
      return {};
    }
  }

  /// Adds the attempt [a] (its `tr` is its key) to [billId]'s, or updates the one with the same `tr`.
  Future<void> saveUpiAttempt(ClientConfig c, String billId, Map<String, Object?> a) async {
    final all = await upiAttempts(c);
    final list = all[billId] ?? [];
    final i = list.indexWhere((x) => x['tr'] == a['tr']);
    if (i < 0) {
      list.add(a);
    } else {
      list[i] = {...list[i], ...a};
    }
    await _s.write(_upiRefKey(c), jsonEncode({...all, billId: list}));
  }

  /// The username last signed in with, to fill in when the password is needed again.
  Future<String?> user(ClientConfig c) => _s.read(_userKey(c));
  Future<void> saveUser(ClientConfig c, String name) => _s.write(_userKey(c), name);

  /// The Home search's recent queries, newest first.
  Future<List<String>> recentSearches(ClientConfig c) async {
    try {
      return (jsonDecode(await _s.read(_searchKey(c)) ?? '[]') as List).whereType<String>().toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveRecentSearches(ClientConfig c, List<String> q) => _s.write(_searchKey(c), jsonEncode(q));

  /// The modules the server last allowed [userId] in [c] (a copy for when it cannot be asked), or null.
  Future<Permissions?> permissions(ClientConfig c, String userId) async {
    try {
      final j = jsonDecode(await _s.read(_permissionsKey(c)) ?? 'null');
      return j is Map && j['user'] == userId ? Permissions.tryParse(j['on'] as String?) : null; // someone else's copy is not used
    } catch (_) {
      return null;
    }
  }

  Future<void> savePermissions(ClientConfig c, String userId, Permissions p) => _s.write(_permissionsKey(c), jsonEncode({'user': userId, 'on': p.encode()}));

  /// Ends the session (tokens) but keeps the society. The searches go too: the next sign-in may be someone else.
  Future<void> dropSession(ClientConfig c) async {
    await _s.delete(_searchKey(c));
    await _s.delete(_sessionKey(c));
  }

  /// Ends [c]'s resident on this phone: the session (user token and context), searches, biometric setting and username.
  /// The society, its mobile token, settings and chosen building stay: the next sign-in is to the same society.
  Future<void> signOut(ClientConfig c) async {
    for (final k in [_sessionKey(c), _searchKey(c), _bioKey(c), _userKey(c), _permissionsKey(c)]) {
      await _s.delete(k);
    }
  }

  /// Forgets [c]'s tokens (session and mobile), chosen building, biometric setting, username and the society itself.
  Future<void> forget(ClientConfig c) async {
    await _s.delete(_sessionKey(c));
    await _s.delete(_settingsKey(c));
    await _s.delete(_bioKey(c));
    await _s.delete(_userKey(c));
    await _s.delete(_hideKey(c));
    await _s.delete(_searchKey(c));
    await _s.delete(_tokenKey(c));
    await _s.delete(_buildingKey(c));
    await _s.delete(_permissionsKey(c));
    await _s.delete(_upiRefKey(c));
    await _s.delete(_clientKey);
  }
}
