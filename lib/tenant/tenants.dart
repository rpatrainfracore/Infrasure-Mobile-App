import 'dart:convert';
import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/network/erp_api_client.dart';
import '../core/network/erp_endpoints.dart';
import 'client.dart';

/// Why a society could not be connected; [message] is what the user sees.
enum TenantError {
  notFound('We couldn’t find a society with this number'),
  inactive('This society’s account is inactive. Contact your society office.'),
  unverified('This society isn’t verified yet.'),
  network('Check your internet and try again'),

  /// The ERP refused the app's own token: only a new build fixes that.
  update('App needs an update'),
  unsafe('We couldn’t connect to this society safely. Contact your society office.');

  const TenantError(this.message);
  final String message;
}

class TenantException implements Exception {
  const TenantException(this.error);
  final TenantError error;
  @override
  String toString() => 'TenantException(${error.name})';
}

/// Finds societies on the central Infrasure directory. Never takes a URL from the user.
abstract class TenantRepository {
  /// The society with this registration number, or null. Throws [TenantException] (network) on failure.
  Future<ClientConfig?> lookup(String regNo);

  /// Societies whose name or area matches [query].
  Future<List<ClientConfig>> search(String query);
}

/// Looks up [regNo] and checks the answer before the app uses it: found, active, verified, and served from an
/// allowed https host.
Future<ClientConfig> connectClient(TenantRepository repo, String regNo) async {
  if (regNoError(regNo) != null) throw const TenantException(TenantError.notFound);
  final c = await repo.lookup(regNo);
  if (c == null) throw const TenantException(TenantError.notFound);
  if (!c.isActive || c.status.toLowerCase() != 'active') throw const TenantException(TenantError.inactive);
  if (!c.isVerified) throw const TenantException(TenantError.unverified);
  if (!isAllowedBaseUrl(c.baseUrl)) throw const TenantException(TenantError.unsafe);
  return c;
}

/// Demo directory with a real network's delay.
class MockTenantRepository implements TenantRepository {
  MockTenantRepository({this.delay = const Duration(milliseconds: 800), List<ClientConfig>? clients}) : clients = clients ?? demoClients;
  final Duration delay;
  final List<ClientConfig> clients;

  static const demoClients = [
    ClientConfig(clientId: 'skyline', regNo: '48210', name: 'Skyline Heights', baseUrl: 'https://skyline.infracore-tech.com', area: 'Satellite, Ahmedabad', logoAsset: 'assets/branding/logo_twotone.png'),
    ClientConfig(
      clientId: 'greenmeadows',
      regNo: '51375',
      name: 'Green Meadows Society',
      baseUrl: 'https://greenmeadows.infracore-tech.com',
      area: 'Bopal, Ahmedabad',
      logoAsset: 'assets/branding/demo/green_meadows.png',
    ),
    ClientConfig(
      clientId: 'lakeview',
      regNo: '60482',
      name: 'Lakeview Residency',
      baseUrl: 'https://lakeview.infracore-tech.com',
      area: 'Vastrapur, Ahmedabad',
      logoAsset: 'assets/branding/demo/lakeview.png',
    ),
    ClientConfig(
      clientId: 'sunrise',
      regNo: '39127',
      name: 'Sunrise Apartments',
      baseUrl: 'https://sunrise.infracore-tech.com',
      area: 'Prahlad Nagar, Ahmedabad',
      primary: Color(0xFF6B3FA0),
      accent: Color(0xFFE0A100),
      isActive: false,
    ),
  ];

  @override
  Future<ClientConfig?> lookup(String regNo) async {
    await Future<void>.delayed(delay);
    for (final c in clients) {
      if (c.regNo == regNo) return c;
    }
    return null;
  }

  @override
  Future<List<ClientConfig>> search(String query) async {
    await Future<void>.delayed(delay);
    final q = query.trim().toLowerCase();
    return [
      for (final c in clients)
        if ('${c.name} ${c.area ?? ''}'.toLowerCase().contains(q)) c,
    ];
  }
}

/// The central ERP's directory: `GET /api/mobile-app/client?clientId=<registration number>`.
class HttpTenantRepository implements TenantRepository {
  HttpTenantRepository(this.erp);
  final ErpApiClient erp;

  @override
  Future<ClientConfig?> lookup(String regNo) async {
    final Object? body;
    try {
      body = (await erp.dio.get<Object?>(ErpEndpoints.client, queryParameters: {'clientId': regNo})).data;
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 404) return null;
      if (code == 401 || code == 403) {
        debugPrint('Central ERP refused the app token ($code): build with a valid ERP_API_TOKEN.'); // for developers only
        throw const TenantException(TenantError.update);
      }
      throw const TenantException(TenantError.network); // offline, timeout, server error
    }
    return parseClientResponse(body, regNo);
  }

  // shortcut: the ERP has no society search yet, so "Don't know your registration number?" finds none; call its
  // search endpoint here once there is one.
  @override
  Future<List<ClientConfig>> search(String query) async => const [];
}

/// The society in a `GET /client` answer, or null when the ERP says there is none (`status: false`, no data).
ClientConfig? parseClientResponse(Object? body, String regNo) {
  try {
    final j = body is String ? jsonDecode(body) : body;
    if (j is! Map || j['status'] == false || j['data'] is! Map) return null;
    return ClientConfig.fromErp((j['data'] as Map).cast<String, Object?>(), regNo: regNo);
  } on FormatException {
    return null; // a society without an id or name cannot be used
  }
}
