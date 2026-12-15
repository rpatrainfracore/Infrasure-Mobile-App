import 'dart:convert';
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

/// Hosts the app may call: these domains and their subdomains, over https. Nothing else is ever called.
const allowedClientDomains = ['infracore-tech.com'];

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
    this.logoAsset,
    this.logoUrl,
    this.primary,
    this.accent,
    this.isActive = true,
  });

  final String clientId, regNo, name, baseUrl;

  /// Where the society is, shown in search results.
  final String? area;

  /// A bundled logo; [logoUrl] is for logos served by the backend (not loaded yet, see [brand]).
  final String? logoAsset, logoUrl;

  /// Brand colours that override what the logo gives.
  final Color? primary, accent;
  final bool isActive;

  // shortcut: a logoUrl-only client wears Infrasure's logo; download and cache logoUrl when the real backend sends one.
  BrandConfig get brand => BrandConfig(name: name, logoAsset: logoAsset ?? infrasure.logoAsset, primary: primary, accent: accent);

  Map<String, Object?> toJson() => {
        'clientId': clientId,
        'regNo': regNo,
        'name': name,
        'baseUrl': baseUrl,
        'area': area,
        'logoAsset': logoAsset,
        'logoUrl': logoUrl,
        'primary': primary?.toARGB32(),
        'accent': accent?.toARGB32(),
        'isActive': isActive,
      };

  factory ClientConfig.fromJson(Map<String, Object?> j) {
    Color? color(Object? v) => v is int ? Color(v) : null;
    return ClientConfig(
      clientId: j['clientId']! as String,
      regNo: j['regNo']! as String,
      name: j['name']! as String,
      baseUrl: j['baseUrl']! as String,
      area: j['area'] as String?,
      logoAsset: j['logoAsset'] as String?,
      logoUrl: j['logoUrl'] as String?,
      primary: color(j['primary']),
      accent: color(j['accent']),
      isActive: j['isActive'] != false,
    );
  }

  /// A saved client, or null when [s] is missing, unreadable or no longer points at an allowed server.
  static ClientConfig? tryParse(String? s) {
    if (s == null) return null;
    try {
      final c = ClientConfig.fromJson(jsonDecode(s) as Map<String, Object?>);
      return isAllowedBaseUrl(c.baseUrl) ? c : null;
    } catch (_) {
      return null;
    }
  }

  String encode() => jsonEncode(toJson());
}
