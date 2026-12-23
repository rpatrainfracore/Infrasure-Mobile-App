import 'dart:convert';

import 'package:dio/dio.dart';

import '../core/network/client_api_client.dart';
import 'auth.dart';
import 'client.dart';
import 'store.dart';

/// One financial year a resident can look at.
class FinancialYear {
  const FinancialYear({required this.id, required this.label});
  final String id, label;

  @override
  bool operator ==(Object other) => other is FinancialYear && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

/// The years the signed-in resident can switch between.
abstract class FinancialYearRepository {
  /// The years [x] (the signed-in resident of [c], in their building) can look at. Throws when it cannot. The app adds
  /// the year they are on if the list leaves it out.
  Future<List<FinancialYear>> fetch(ClientConfig c, SessionContext x);
}

/// Until the society's server lists its years: only the year the resident signed in with, never an invented one.
class LoginFinancialYears implements FinancialYearRepository {
  const LoginFinancialYears();

  @override
  Future<List<FinancialYear>> fetch(ClientConfig c, SessionContext x) async {
    final id = x.financialYearId;
    return [if (id != null) FinancialYear(id: id, label: x.financialYearLabel ?? id)];
  }
}

/// The society's own server, as the signed-in resident ([ClientApiClient]: user token, building and year on every call).
/// Not in use yet: main.dart runs on [LoginFinancialYears] until the list endpoint below exists.
// TODO(backend): confirm the path, the parameters and the answer's shape with the society ERP team, then use this in
// main.dart (`HttpFinancialYearRepository(clients, refresh: auth.refresh)`). Assumed: GET with clientId and buildingId,
// answering {status, data: {financial_years: [{id, label}]}}.
class HttpFinancialYearRepository implements FinancialYearRepository {
  HttpFinancialYearRepository(this.store, {required this.refresh, this.adapter});
  final ClientStore store;
  final HttpClientAdapter? adapter;
  final Future<Session> Function(ClientConfig c, Session s) refresh;
  final _apis = <String, ClientApiClient>{};

  static const path = '/api/TODO/financial-years';

  @override
  Future<List<FinancialYear>> fetch(ClientConfig c, SessionContext x) async {
    final api = _apis.putIfAbsent('${c.clientId} ${c.baseUrl}', () => ClientApiClient(c, store, adapter: adapter, refresh: (s) => refresh(c, s)));
    final r = await api.dio.get<Object?>(path, queryParameters: {'clientId': c.clientId, 'buildingId': x.buildingId});
    return parseFinancialYears(r.data);
  }
}

/// The years in a list answer. Throws [FormatException] when the answer says no or is not the expected shape; a row
/// without an id or a label is skipped.
List<FinancialYear> parseFinancialYears(Object? body) {
  final j = body is String ? jsonDecode(body) : body;
  if (j is! Map || j['status'] == false || j['data'] is! Map) throw const FormatException('no financial years');
  final rows = (j['data'] as Map)['financial_years'];
  if (rows is! List) throw const FormatException('no financial years');
  String? str(Object? v) => v == null || '$v'.trim().isEmpty ? null : '$v'.trim();
  return [
    for (final r in rows)
      if (r is Map && str(r['id']) != null && str(r['label']) != null) FinancialYear(id: str(r['id'])!, label: str(r['label'])!),
  ];
}
