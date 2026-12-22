import 'dart:convert';

import 'client.dart';

/// A society's own settings from the central server: how residents may sign in, plus other parameters.
class ClientSettings {
  const ClientSettings({required this.authMethods, this.params = const {}});
  final List<AuthMethod> authMethods;

  /// Further settings as the server sends them, for features that read them later.
  final Map<String, Object?> params;

  /// What the app uses until it has heard from the server, and when it cannot be asked and nothing is saved.
  static const passwordOnly = ClientSettings(authMethods: [AuthMethod.password]);

  /// Nothing allowed at all counts as password only: a resident is never locked out of the screen.
  bool allows(AuthMethod m) => authMethods.isEmpty ? m == AuthMethod.password : authMethods.contains(m);

  String encode() => jsonEncode({'authMethods': [for (final m in authMethods) m.name], 'params': params});

  static ClientSettings? tryParse(String? s) {
    if (s == null) return null;
    try {
      final j = jsonDecode(s) as Map<String, Object?>;
      return ClientSettings(
        authMethods: [
          for (final n in (j['authMethods'] as List?) ?? const [])
            for (final m in AuthMethod.values)
              if (m.name == n) m,
        ],
        params: (j['params'] as Map?)?.cast<String, Object?>() ?? const {},
      );
    } catch (_) {
      return null;
    }
  }
}

/// Fetches a society's settings by its client ID.
abstract class ClientSettingsRepository {
  Future<ClientSettings> fetch(String clientId);
}

class MockClientSettingsRepository implements ClientSettingsRepository {
  MockClientSettingsRepository({this.delay = const Duration(milliseconds: 400)});
  final Duration delay;

  /// clientId -> its sign-in methods, for societies that have more than a password (tests add them).
  static final demo = <String, ClientSettings>{};

  /// Unknown societies get password sign-in only.
  @override
  Future<ClientSettings> fetch(String clientId) async {
    await Future<void>.delayed(delay);
    return demo[clientId] ?? const ClientSettings(authMethods: [AuthMethod.password]);
  }
}

// TODO(backend): the real path on centralBaseUrl is not known yet; this is a placeholder.
const clientSettingsPath = '/api/TODO/clients/{clientId}/settings';

/// The real settings API, once the backend is live.
// TODO(backend): GET centralBaseUrl + clientSettingsPath (clientId from a checked ClientConfig, never typed):
//   200 -> {authMethods: [...], ...params}; failures -> throw, and the app keeps the cached settings.
class HttpClientSettingsRepository implements ClientSettingsRepository {
  @override
  Future<ClientSettings> fetch(String clientId) => throw UnimplementedError('GET $centralBaseUrl${clientSettingsPath.replaceFirst('{clientId}', clientId)}');
}
