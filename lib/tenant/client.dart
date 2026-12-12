import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import '../theme/brand.dart';

/// Registration numbers are digits only, this many long.
const regMinLen = 4, regMaxLen = 5;

/// Null when [v] is a well-formed registration number, else what to tell the user.
String? regNoError(String v) {
  if (v.isEmpty) return 'Enter your registration number';
  if (v.length < regMinLen || v.length > regMaxLen || !RegExp(r'^\d+$').hasMatch(v)) {
    return 'Registration number must be $regMinLen–$regMaxLen digits';
  }
  return null;
}

/// The central Infrasure server: society lookup and client settings.
const centralBaseUrl = 'https://erp.infracore-tech.com';

/// Hosts a society's server may be on: these domains and their subdomains, over https. Anything else is refused.
const allowedClientDomains = ['infracore-tech.com', 'infrasure-tech.com'];

/// True only for an https URL on an allowed domain, with no user info or odd port.
bool isAllowedBaseUrl(String url) {
  final u = Uri.tryParse(url);
  if (u == null || u.scheme != 'https' || u.userInfo.isNotEmpty || u.host.isEmpty || (u.hasPort && u.port != 443)) return false;
  return allowedClientDomains.any((d) => u.host == d || u.host.endsWith('.$d'));
}

enum AuthMethod { password, otp, google, microsoft }

// TODO(architecture, parked): one server for every society, or one per society? baseUrl is kept per client
// for now; if it becomes one central server, baseUrl can default to centralBaseUrl and nothing else changes.

/// One society (client) on Infrasure: where its server is and how it looks. How residents sign in comes from
/// its [ClientSettings].
class ClientConfig {
  const ClientConfig({
    required this.clientId,
    required this.regNo,
    required this.name,
    required this.baseUrl,
    this.area,
    this.projectName,
    this.logoAsset,
    this.logoUrl,
    this.logoPath,
    this.logoFile,
    this.primary,
    this.accent,
    this.isActive = true,
    this.status = 'Active',
    this.isVerified = true,
    this.amcStatus,
    this.amcDueDate,
  });

  /// From the central ERP's `GET /api/mobile-app/client` `data`. [regNo] is the number the resident typed. Any field
  /// may be missing or null; ids may come as strings or numbers. Its contact details and mobile_token are not kept.
  factory ClientConfig.fromErp(Map<String, Object?> d, {required String regNo}) {
    String? str(String k) => switch (d[k]) { null => null, final v => '$v'.trim().isEmpty ? null : '$v'.trim() };
    bool one(String k, String alt) => '${d[k] ?? d[alt]}' == '1' || (d[k] ?? d[alt]) == true;
    return ClientConfig(
      clientId: str('client_id') ?? (throw const FormatException('client_id missing')),
      regNo: regNo,
      name: str('client_name') ?? (throw const FormatException('client_name missing')),
      baseUrl: str('client_url') ?? '',
      projectName: str('project_name'),
      logoUrl: str('logo_url'),
      logoPath: str('logo_path'),
      isActive: one('isActive', 'is_active'),
      status: str('status') ?? '',
      isVerified: one('isVerified', 'is_verified'),
      amcStatus: str('amc_status'),
      amcDueDate: str('amc_due_date'),
    );
  }

  final String clientId, regNo, name, baseUrl;

  /// Where the society is, shown in search results; the ERP's project name.
  final String? area, projectName;

  /// A bundled logo (demo societies), or one the ERP serves at [logoUrl] (its file [logoPath] names the version),
  /// downloaded once to [logoFile] on this phone. [logoUrl] carries the ERP token, so it is never saved or logged:
  /// each check with the ERP brings a fresh one.
  final String? logoAsset, logoUrl, logoPath, logoFile;

  /// Brand colours that override what the logo gives.
  final Color? primary, accent;

  /// The ERP's account state: in use only when active, status "Active" and verified.
  final bool isActive, isVerified;
  final String status;
  final String? amcStatus, amcDueDate;

  /// Its logo (downloaded, bundled, or Infrasure's when it has none) and colours.
  BrandConfig get brand => BrandConfig(name: name, logoAsset: logoAsset ?? infrasure.logoAsset, logoFile: logoFile, primary: primary, accent: accent);

  /// The same society on the same server, even if the ERP has since changed its name or logo.
  @override
  bool operator ==(Object other) => other is ClientConfig && other.clientId == clientId && other.baseUrl == baseUrl;
  @override
  int get hashCode => Object.hash(clientId, baseUrl);

  ClientConfig withLogoFile(String? f) => ClientConfig(
        clientId: clientId,
        regNo: regNo,
        name: name,
        baseUrl: baseUrl,
        area: area,
        projectName: projectName,
        logoAsset: logoAsset,
        logoUrl: logoUrl,
        logoPath: logoPath,
        logoFile: f,
        primary: primary,
        accent: accent,
        isActive: isActive,
        status: status,
        isVerified: isVerified,
        amcStatus: amcStatus,
        amcDueDate: amcDueDate,
      );

  Map<String, Object?> toJson() => {
        'clientId': clientId,
        'regNo': regNo,
        'name': name,
        'baseUrl': baseUrl,
        'area': area,
        'projectName': projectName,
        'logoAsset': logoAsset,
        'logoPath': logoPath,
        'logoFile': logoFile,
        'primary': primary?.toARGB32(),
        'accent': accent?.toARGB32(),
        'isActive': isActive,
        'status': status,
        'isVerified': isVerified,
        'amcStatus': amcStatus,
        'amcDueDate': amcDueDate,
      };

  factory ClientConfig.fromJson(Map<String, Object?> j) {
    Color? color(Object? v) => v is int ? Color(v) : null;
    return ClientConfig(
      clientId: j['clientId']! as String,
      regNo: j['regNo']! as String,
      name: j['name']! as String,
      baseUrl: j['baseUrl']! as String,
      area: j['area'] as String?,
      projectName: j['projectName'] as String?,
      logoAsset: j['logoAsset'] as String?,
      logoPath: j['logoPath'] as String?,
      logoFile: j['logoFile'] as String?,
      primary: color(j['primary']),
      accent: color(j['accent']),
      isActive: j['isActive'] != false,
      status: j['status'] as String? ?? 'Active',
      isVerified: j['isVerified'] != false,
      amcStatus: j['amcStatus'] as String?,
      amcDueDate: j['amcDueDate'] as String?,
    );
  }

  /// A saved client, or null when [s] is missing, unreadable or no longer points at an allowed server.
  static ClientConfig? tryParse(String? s) {
    if (s == null) return null;
    try {
      final c = ClientConfig.fromJson(jsonDecode(s) as Map<String, Object?>);
      if (!isAllowedBaseUrl(c.baseUrl)) return null;
      // A downloaded logo that has gone wears Infrasure's until the next check fetches it again.
      final f = c.logoFile;
      return f != null && !File(f).existsSync() ? c.withLogoFile(null) : c;
    } catch (_) {
      return null;
    }
  }

  String encode() => jsonEncode(toJson());
}
