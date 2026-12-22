import 'dart:convert';

import 'package:dio/dio.dart';

import '../core/network/erp_api_client.dart';
import 'client.dart';

/// A society's own settings from the central server: how residents may sign in, plus other parameters.
class ClientSettings {
  const ClientSettings({required this.authMethods, this.params = const {}});
  final List<AuthMethod> authMethods;

  /// Further settings as the server sends them, for features that read them later.
  final Map<String, Object?> params;

  /// What the app uses until it has heard from the server, and when it cannot be asked and nothing is saved.
  static const passwordOnly = ClientSettings(authMethods: [AuthMethod.password]);

  /// Username and password always work: no setting turns them off, so a resident is never locked out.
  bool allows(AuthMethod m) => m == AuthMethod.password || authMethods.contains(m);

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

/// Fetches a society's settings. Throws when it cannot (the app then keeps the settings it saved).
abstract class ClientSettingsRepository {
  Future<ClientSettings> fetch(ClientConfig c);
}

class MockClientSettingsRepository implements ClientSettingsRepository {
  MockClientSettingsRepository({this.delay = const Duration(milliseconds: 400)});
  final Duration delay;

  /// clientId -> its sign-in methods, for societies that have more than a password (tests add them).
  static final demo = <String, ClientSettings>{};

  /// Unknown societies get password sign-in only.
  @override
  Future<ClientSettings> fetch(ClientConfig c) async {
    await Future<void>.delayed(delay);
    return demo[c.clientId] ?? const ClientSettings(authMethods: [AuthMethod.password]);
  }
}

/// Why the login settings could not be used; says nothing of the request, so it is safe to log.
class SettingsException implements Exception {
  const SettingsException(this.reason);
  final String reason;
  @override
  String toString() => 'SettingsException($reason)';
}

/// The society's own server: `GET {client_url}/api/mobile-app/login-settings?clientId=<its client_id>` with its mobile
/// token as Bearer (without the clientId it answers 422 "Client ID is required"). The answer lists Allow_OTP_Login, Allow_GoogleSSO_Login and Allow_Microsoft365SSO_Login as Yes/No. Logs nothing: no
/// token, no headers, no URLs; its errors carry only a reason.
class HttpClientSettingsRepository implements ClientSettingsRepository {
  HttpClientSettingsRepository({HttpClientAdapter? adapter})
      : _dio = Dio(BaseOptions(
          connectTimeout: ErpApiClient.timeout,
          sendTimeout: ErpApiClient.timeout,
          receiveTimeout: ErpApiClient.timeout,
          responseType: ResponseType.json,
          followRedirects: false, // the token must not follow a redirect to another host
        )) {
    if (adapter != null) _dio.httpClientAdapter = adapter;
  }
  final Dio _dio;

  static const path = '/api/mobile-app/login-settings';

  @override
  Future<ClientSettings> fetch(ClientConfig c) async {
    final token = c.mobileToken;
    if (token == null || token.isEmpty) throw const SettingsException('no mobile token');
    if (!isAllowedBaseUrl(c.baseUrl)) throw const SettingsException('server not allowed');
    final Object? body;
    try {
      body = (await _dio.get<Object?>('${c.baseUrl}$path', queryParameters: {'clientId': c.clientId}, options: Options(headers: {'Authorization': 'Bearer $token'}))).data;
    } on DioException catch (e) {
      throw SettingsException(e.response?.statusCode == null ? 'no answer' : 'HTTP ${e.response!.statusCode}');
    }
    return parseLoginSettings(body, c.clientId);
  }
}

/// setting_key (lower case) -> the method it switches.
const _keys = {
  'allow_otp_login': AuthMethod.otp,
  'allow_googlesso_login': AuthMethod.google,
  'allow_microsoft365sso_login': AuthMethod.microsoft,
};

/// The sign-in methods in a login-settings answer for [clientId]. Throws [SettingsException] when the answer says no
/// (`status: false`), is for another client, or is not the expected shape. A method not listed is off; unknown keys are
/// ignored; Yes, Y, 1 and true (any case) are on, anything else off.
// TODO(backend): Google and Microsoft sign-in are not built yet; the Login buttons only say "Coming soon".
ClientSettings parseLoginSettings(Object? body, String clientId) {
  final Object? j;
  try {
    j = body is String ? jsonDecode(body) : body;
  } on FormatException {
    throw const SettingsException('unreadable answer');
  }
  if (j is! Map || j['status'] == false || j['data'] is! Map) throw const SettingsException('no settings');
  final d = j['data'] as Map;
  if ('${d['client_id']}'.trim() != clientId) throw const SettingsException('another client');
  final list = d['settings'];
  if (list is! List) throw const SettingsException('no settings');
  final on = <AuthMethod>{};
  for (final e in list) {
    if (e is! Map) continue;
    final m = _keys['${e['setting_key']}'.trim().toLowerCase()];
    if (m == null) continue;
    if (const {'yes', 'y', '1', 'true'}.contains('${e['setting_value']}'.trim().toLowerCase())) {
      on.add(m);
    } else {
      on.remove(m); // a later "No" for the same key wins
    }
  }
  return ClientSettings(authMethods: [AuthMethod.password, for (final m in AuthMethod.values) if (on.contains(m)) m]);
}
