import 'package:dio/dio.dart';

import '../../tenant/auth.dart';
import '../../tenant/client.dart';
import '../../tenant/store.dart';

/// False for a path still marked TODO: the server's real endpoint is not agreed yet, so nothing is asked of it and the
/// screen says "almost ready" rather than an error.
bool apiReady(String path) => !path.contains('TODO');

/// Calls one society's own ERP ([ClientConfig.baseUrl]) as the signed-in resident: their user token from secure
/// storage, and the building and financial year they signed in to, on every call (all added here, once); on a 401 one
/// refresh and one retry if the refresh brings a different token. Never carries the central ERP's token.
class ClientApiClient {
  ClientApiClient(this.client, this.store, {required this.refresh, HttpClientAdapter? adapter})
      : assert(isAllowedBaseUrl(client.baseUrl), 'not an allowed society server'),
        dio = Dio(BaseOptions(
          baseUrl: client.baseUrl,
          connectTimeout: const Duration(seconds: 15),
          sendTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 15),
          followRedirects: false, // tokens stay on the society's host
        )) {
    if (adapter != null) dio.httpClientAdapter = adapter;
    dio.interceptors.add(QueuedInterceptorsWrapper(onRequest: _sign, onError: _renew));
  }

  final ClientConfig client;
  final ClientStore store;
  final Dio dio;

  /// Renews a session with the society's server (the auth repository's refresh call, sent [noAuth]).
  final Future<Session> Function(Session s) refresh;

  /// Put in [Options.extra] for calls that carry no resident token: sign-in, OTP, reset and refresh itself.
  static const noAuth = 'noAuth';
  static const _retried = 'retried';

  /// Put in [Options.extra] by the call that asks what the resident may use: its own 403 is no sign that it changed.
  static const keepForbidden = 'keepForbidden';

  // TODO(backend): how the building and the financial year travel is assumed (query parameters of these names): confirm
  // per endpoint with the society ERP team (query, header or body, and the exact names), and change it here only.
  static const buildingParam = 'building_id', financialYearParam = 'financial_year_id';

  Future<void> _sign(RequestOptions o, RequestInterceptorHandler h) async {
    if (o.extra[noAuth] != true) {
      final s = await store.session(client);
      if (s != null) {
        o.headers['Authorization'] = 'Bearer ${s.accessToken}';
        final x = s.context;
        if (x != null) {
          o.queryParameters.putIfAbsent(buildingParam, () => x.buildingId);
          final fy = x.financialYearId;
          if (fy != null) o.queryParameters.putIfAbsent(financialYearParam, () => fy);
        }
      }
    }
    h.next(o);
  }

  Future<void> _renew(DioException e, ErrorInterceptorHandler h) async {
    final o = e.requestOptions;
    if (e.response?.statusCode == 403 && o.extra[keepForbidden] != true) store.onForbidden?.call();
    if (e.response?.statusCode != 401 || o.extra[noAuth] == true) return h.next(e);
    if (o.extra[_retried] == true) return _ended(e, h);
    try {
      final s = await store.session(client);
      if (s == null) return h.next(e);
      final fresh = await refresh(s);
      if (fresh.accessToken == s.accessToken) return _ended(e, h); // nothing renewed (no refresh call yet): the same token would only fail again
      await store.saveSession(client, fresh);
      o.extra[_retried] = true;
      o.headers['Authorization'] = 'Bearer ${fresh.accessToken}';
      h.resolve(await dio.fetch<Object?>(o));
    } catch (_) {
      _ended(e, h); // refused: the caller sees the 401, and the permissions check (which sends the resident to sign in) runs now
    }
  }

  void _ended(DioException e, ErrorInterceptorHandler h) {
    if (e.requestOptions.extra[keepForbidden] != true) store.onForbidden?.call();
    h.next(e);
  }
}
