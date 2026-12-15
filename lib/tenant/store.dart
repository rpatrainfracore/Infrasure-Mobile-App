import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'auth.dart';
import 'client.dart';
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

  static const _clientKey = 'client';
  static String _sessionKey(ClientConfig c) => 'session.${c.clientId}';
  static String _settingsKey(ClientConfig c) => 'settings.${c.clientId}';

  /// The saved society, its last settings and, if still valid, its session. Unreadable storage counts as empty and is cleared.
  Future<(ClientConfig?, Session?, ClientSettings?)> load() async {
    try {
      final c = ClientConfig.tryParse(await _s.read(_clientKey));
      if (c == null) return (null, null, null);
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

  Future<void> saveClient(ClientConfig c) => _s.write(_clientKey, c.encode());
  Future<void> saveSession(ClientConfig c, Session s) => _s.write(_sessionKey(c), s.encode());
  Future<void> saveSettings(ClientConfig c, ClientSettings s) => _s.write(_settingsKey(c), s.encode());

  /// Forgets [c]'s tokens and the society itself.
  Future<void> forget(ClientConfig c) async {
    await _s.delete(_sessionKey(c));
    await _s.delete(_settingsKey(c));
    await _s.delete(_clientKey);
  }
}
