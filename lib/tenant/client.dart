import 'dart:convert';
import 'dart:io';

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
    this.projectId,
    this.logoUrl,
    this.logoPath,
    this.logoFile,
    this.isActive = true,
    this.status = 'Active',
    this.isVerified = true,
    this.amcStatus,
    this.amcDueDate,
    this.mobileToken,
    this.upiId,
    this.payeeName,
    this.upiMcc,
  });

  /// From the central ERP's `GET /api/mobile-app/client` `data`. [regNo] is the number the resident typed. Any field
  /// may be missing or null; ids may come as strings or numbers. Its contact details are not kept; its mobile_token is
  /// ([mobileToken]).
  factory ClientConfig.fromErp(Map<String, Object?> d, {required String regNo}) {
    String? str(String k) => switch (d[k]) { null => null, final v => '$v'.trim().isEmpty ? null : '$v'.trim() };
    bool one(String k, String alt) => '${d[k] ?? d[alt]}' == '1' || (d[k] ?? d[alt]) == true;
    return ClientConfig(
      clientId: str('client_id') ?? (throw const FormatException('client_id missing')),
      regNo: regNo,
      name: str('client_name') ?? (throw const FormatException('client_name missing')),
      baseUrl: str('client_url') ?? '',
      projectName: str('project_name'),
      projectId: str('project_id'),
      logoUrl: str('logo_url'),
      logoPath: str('logo_path'),
      isActive: one('isActive', 'is_active'),
      status: str('status') ?? '',
      isVerified: one('isVerified', 'is_verified'),
      amcStatus: str('amc_status'),
      amcDueDate: str('amc_due_date'),
      mobileToken: str('mobile_token'),
      upiId: str('upi_id') ?? str('vpa') ?? str('upi'),
      payeeName: str('payee_name') ?? str('upi_name'),
      upiMcc: str('upi_mcc'),
    );
  }

  final String clientId, regNo, name, baseUrl;

  /// Where the society is, shown in search results; the ERP's project name.
  final String? area, projectName;

  /// The ERP project this client belongs to (3 = Infrasure); the app serves only [Env.projectId]'s clients.
  final String? projectId;

  /// The logo the ERP serves at [logoUrl] (its file [logoPath] names the version), downloaded once to [logoFile] on
  /// this phone. The only logo a society has: none of its own is bundled. [logoUrl] carries the ERP token, so it is
  /// never saved or logged: each check with the ERP brings a fresh one.
  final String? logoUrl, logoPath, logoFile;

  /// The ERP's account state: in use only when active, status "Active" and verified.
  final bool isActive, isVerified;
  final String status;
  final String? amcStatus, amcDueDate;

  /// The society's own token for its login-settings call (sent as Bearer), from the ERP. Never part of [toJson]: the
  /// [ClientStore] keeps it apart in secure storage, and nothing prints or logs it. Null when the ERP sent none.
  final String? mobileToken;

  /// Where the society takes UPI payments: its UPI ID (the ERP's `upi_id`) and the name a UPI app shows for it. As the
  /// ERP sent them: [PaymentConfig] checks the ID before UPI is offered, and the name falls back to [name].
  final String? upiId, payeeName;

  /// The society's merchant category code (the ERP's `upi_mcc`), sent as `mc` when it has one: a registered merchant's ID.
  final String? upiMcc;

  /// Its look: its downloaded ERP logo and the colours read from it; Infrasure's while it has none.
  BrandConfig get brand => BrandConfig(name: name, logoAsset: infrasure.logoAsset, logoFile: logoFile);

  /// The same society on the same server, even if the ERP has since changed its name or logo.
  @override
  bool operator ==(Object other) => other is ClientConfig && other.clientId == clientId && other.baseUrl == baseUrl;
  @override
  int get hashCode => Object.hash(clientId, baseUrl);

  static const _same = Object();

  ClientConfig _with({Object? logoFile = _same, Object? mobileToken = _same}) => ClientConfig(
        upiId: upiId,
        payeeName: payeeName,
        upiMcc: upiMcc,
        clientId: clientId,
        regNo: regNo,
        name: name,
        baseUrl: baseUrl,
        area: area,
        projectName: projectName,
        projectId: projectId,
        logoUrl: logoUrl,
        logoPath: logoPath,
        logoFile: identical(logoFile, _same) ? this.logoFile : logoFile as String?,
        isActive: isActive,
        status: status,
        isVerified: isVerified,
        amcStatus: amcStatus,
        amcDueDate: amcDueDate,
        mobileToken: identical(mobileToken, _same) ? this.mobileToken : mobileToken as String?,
      );

  ClientConfig withLogoFile(String? f) => _with(logoFile: f);
  ClientConfig withMobileToken(String? t) => _with(mobileToken: t);

  Map<String, Object?> toJson() => {
        'clientId': clientId,
        'regNo': regNo,
        'name': name,
        'baseUrl': baseUrl,
        'area': area,
        'projectName': projectName,
        'projectId': projectId,
        'logoPath': logoPath,
        'logoFile': logoFile,
        'isActive': isActive,
        'status': status,
        'isVerified': isVerified,
        'amcStatus': amcStatus,
        'amcDueDate': amcDueDate,
        'upiId': upiId,
        'payeeName': payeeName,
        'upiMcc': upiMcc,
      };

  factory ClientConfig.fromJson(Map<String, Object?> j) {
    return ClientConfig(
      clientId: j['clientId']! as String,
      regNo: j['regNo']! as String,
      name: j['name']! as String,
      baseUrl: j['baseUrl']! as String,
      area: j['area'] as String?,
      projectName: j['projectName'] as String?,
      projectId: j['projectId'] as String?,
      logoPath: j['logoPath'] as String?,
      logoFile: j['logoFile'] as String?,
      isActive: j['isActive'] != false,
      status: j['status'] as String? ?? 'Active',
      isVerified: j['isVerified'] != false,
      amcStatus: j['amcStatus'] as String?,
      amcDueDate: j['amcDueDate'] as String?,
      upiId: j['upiId'] as String?,
      payeeName: j['payeeName'] as String?,
      upiMcc: j['upiMcc'] as String?,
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
