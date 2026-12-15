import 'package:dio/dio.dart';

import '../../tenant/auth.dart';
import '../../tenant/client.dart';
import '../../tenant/store.dart';

/// Calls one society's own ERP ([ClientConfig.baseUrl]) as the signed-in resident: their access token from secure
/// storage on every call, and on a 401 one refresh and one retry. Never carries the central ERP's token.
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

  Future<void> _sign(RequestOptions o, RequestInterceptorHandler h) async {
    if (o.extra[noAuth] != true) {
      final s = await store.session(client);
      if (s != null) o.headers['Authorization'] = 'Bearer ${s.accessToken}';
    }
    h.next(o);
  }

  Future<void> _renew(DioException e, ErrorInterceptorHandler h) async {
    final o = e.requestOptions;
    if (e.response?.statusCode != 401 || o.extra[noAuth] == true || o.extra[_retried] == true) return h.next(e);
    try {
      final s = await store.session(client);
      if (s == null) return h.next(e);
      final fresh = await refresh(s);
      await store.saveSession(client, fresh);
      o.extra[_retried] = true;
      o.headers['Authorization'] = 'Bearer ${fresh.accessToken}';
      h.resolve(await dio.fetch<Object?>(o));
    } catch (_) {
      h.next(e); // refused: the caller sees the 401 and asks the resident to sign in again
    }
  }
}
