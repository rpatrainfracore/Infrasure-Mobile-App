import 'package:dio/dio.dart';

import '../config/env.dart';

/// The one client for the central ERP (society lookup). Sends the app's ERP token, and is never pointed anywhere
/// else. Logs nothing: no headers, no URLs.
class ErpApiClient {
  ErpApiClient({String baseUrl = Env.erpBaseUrl, String token = Env.erpApiToken, HttpClientAdapter? adapter})
      : dio = Dio(BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: timeout,
          sendTimeout: timeout,
          receiveTimeout: timeout,
          responseType: ResponseType.json,
          followRedirects: false, // the token must not follow a redirect to another host
        )) {
    if (adapter != null) dio.httpClientAdapter = adapter;
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      o.headers['Authorization'] = 'Bearer $token';
      h.next(o);
    }));
  }

  static const timeout = Duration(seconds: 15);
  final Dio dio;
}
