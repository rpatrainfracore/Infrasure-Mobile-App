import 'dart:ui';

import 'client.dart';

/// Why a society could not be connected; [message] is what the user sees.
enum TenantError {
  notFound('We couldn’t find a society with this number'),
  inactive('This society’s account is inactive. Contact your society office.'),
  network('Check your internet and try again'),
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

// TODO(backend): the real paths on centralBaseUrl are not known yet; these are placeholders.
const tenantLookupPath = '/api/TODO/tenants/{regNo}';
const tenantSearchPath = '/api/TODO/tenants?q={query}';

/// The one URL the app asks about a registration number; the society's own server comes from its answer.
const tenantLookupUrl = '$centralBaseUrl$tenantLookupPath';
const tenantSearchUrl = '$centralBaseUrl$tenantSearchPath';

/// Looks up [regNo] and checks the answer before the app uses it: found, active, and served from an allowed https host.
Future<ClientConfig> connectClient(TenantRepository repo, String regNo) async {
  if (regNoError(regNo) != null) throw const TenantException(TenantError.notFound);
  final c = await repo.lookup(regNo);
  if (c == null) throw const TenantException(TenantError.notFound);
  if (!isAllowedBaseUrl(c.baseUrl)) throw const TenantException(TenantError.unsafe);
  if (!c.isActive) throw const TenantException(TenantError.inactive);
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

/// The real directory, once the backend is live.
// TODO(backend): GET tenantLookupUrl (regNo already checked by regNoError, so only digits go in the URL):
//   200 -> ClientConfig.fromJson(body); 404 -> null; timeout / SocketException -> TenantException(TenantError.network).
//   GET tenantSearchUrl with Uri.encodeQueryComponent(query) -> list of ClientConfig.fromJson.
//   Pin erp.infracore-tech.com's certificate, and keep connectClient's allowed-host check on every answer.
class HttpTenantRepository implements TenantRepository {
  @override
  Future<ClientConfig?> lookup(String regNo) => throw UnimplementedError('GET ${tenantLookupUrl.replaceFirst('{regNo}', regNo)}');

  @override
  Future<List<ClientConfig>> search(String query) => throw UnimplementedError('GET $tenantSearchUrl');
}
