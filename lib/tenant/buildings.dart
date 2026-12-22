import 'dart:convert';

import 'package:dio/dio.dart';

import '../core/network/erp_api_client.dart';
import 'client.dart';

/// One building of a society, as residents pick it on the sign-in screen.
class Building {
  const Building({required this.id, required this.name, this.number});
  final String id, name;
  final String? number;

  @override
  bool operator ==(Object other) => other is Building && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

/// Why the buildings could not be used; says nothing of the request, so it is safe to log.
class BuildingsException implements Exception {
  const BuildingsException(this.reason);
  final String reason;
  @override
  String toString() => 'BuildingsException($reason)';
}

/// The buildings a resident of [c] can pick from.
abstract class BuildingRepository {
  /// Throws [BuildingsException] when it cannot.
  Future<List<Building>> fetch(ClientConfig c);
}

/// One building, so the sign-in screen works in tests without a server (the app uses [HttpBuildingRepository]).
class MockBuildingRepository implements BuildingRepository {
  MockBuildingRepository({this.delay = Duration.zero, this.buildings = const [Building(id: 'B1', name: 'Main building', number: '1')]});
  final Duration delay;
  final List<Building> buildings;

  @override
  Future<List<Building>> fetch(ClientConfig c) async {
    await Future<void>.delayed(delay);
    return buildings;
  }
}

/// The society's own server: `GET {client_url}/api/mobile-app/buildings?clientId=<its client_id>` with its mobile token as
/// Bearer. Logs nothing: no token, no headers, no URLs; its errors carry only a reason.
class HttpBuildingRepository implements BuildingRepository {
  HttpBuildingRepository({HttpClientAdapter? adapter})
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

  static const path = '/api/mobile-app/buildings';

  @override
  Future<List<Building>> fetch(ClientConfig c) async {
    final token = c.mobileToken;
    if (token == null || token.isEmpty) throw const BuildingsException('no mobile token');
    if (!isAllowedBaseUrl(c.baseUrl)) throw const BuildingsException('server not allowed');
    final Object? body;
    try {
      body = (await _dio.get<Object?>('${c.baseUrl}$path', queryParameters: {'clientId': c.clientId}, options: Options(headers: {'Authorization': 'Bearer $token'}))).data;
    } on DioException catch (e) {
      throw BuildingsException(e.response?.statusCode == null ? 'no answer' : 'HTTP ${e.response!.statusCode}');
    }
    return parseBuildings(body, c.clientId);
  }
}

/// The active buildings in a buildings answer for [clientId], by name. Throws [BuildingsException] when the answer says
/// no (`status: false`), is for another client, or is not the expected shape. Ids and numbers may be strings or
/// numbers; only ActiveFlag 1 is kept; a row without an id, or with neither name nor number, is skipped.
List<Building> parseBuildings(Object? body, String clientId) {
  final Object? j;
  try {
    j = body is String ? jsonDecode(body) : body;
  } on FormatException {
    throw const BuildingsException('unreadable answer');
  }
  if (j is! Map || j['status'] == false || j['data'] is! Map) throw const BuildingsException('no buildings');
  final d = j['data'] as Map;
  if ('${d['client_id']}'.trim() != clientId) throw const BuildingsException('another client');
  final rows = d['buildings'];
  if (rows is! List) throw const BuildingsException('no buildings');
  String? str(Object? v) => v == null || '$v'.trim().isEmpty ? null : '$v'.trim();
  final out = <Building>[];
  for (final r in rows) {
    if (r is! Map || !const {'1', 'true'}.contains('${r['ActiveFlag']}'.trim().toLowerCase())) continue;
    final id = str(r['Id']), number = str(r['BuildingNumber']), name = str(r['BuildingName']) ?? (number == null ? null : 'Building $number');
    if (id != null && name != null) out.add(Building(id: id, name: name, number: number));
  }
  out.sort((a, b) {
    final n = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return n != 0 ? n : (a.number ?? '').compareTo(b.number ?? '');
  });
  return out;
}

/// What the sign-in field shows for [b]: its name, with its number added when another building has the same name
/// ("abc · Building 5", "abc · Building 6").
String buildingLabel(Building b, List<Building> all) {
  final twin = all.any((o) => o.id != b.id && o.name.toLowerCase() == b.name.toLowerCase());
  return twin ? '${b.name} · Building ${b.number ?? b.id}' : b.name;
}
