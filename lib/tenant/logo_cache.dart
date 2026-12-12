import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'client.dart';

/// Societies' logos from the ERP, downloaded once to the app's documents folder as
/// `logos/<clientId>_<hash of logo_path>.png`: a new logo_path is a new file. Whatever goes wrong (no URL, offline,
/// not an image) gives null, and the society wears Infrasure's logo.
class LogoCache {
  LogoCache({Future<Directory> Function()? dir, Future<Uint8List> Function(String url)? download})
      : _dir = dir ?? getApplicationDocumentsDirectory,
        _download = download ?? _get;

  final Future<Directory> Function() _dir;
  final Future<Uint8List> Function(String url) _download;

  /// Bigger than this is not a logo.
  static const maxBytes = 5 * 1024 * 1024;

  /// No Authorization header: the ERP's logo URL carries its own token, so it is fetched only from an allowed host
  /// (see [fetch]) and never logged.
  static final _dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 15), receiveTimeout: const Duration(seconds: 15), responseType: ResponseType.bytes));
  static Future<Uint8List> _get(String url) async => Uint8List.fromList((await _dio.get<List<int>>(url)).data!);

  /// [c] with its logo on this phone (or none), downloading it if this version is not here yet.
  Future<ClientConfig> attach(ClientConfig c) async => c.withLogoFile(await fetch(c));

  Future<String?> fetch(ClientConfig c) async {
    final url = c.logoUrl;
    if (url == null || !isAllowedBaseUrl(url)) return null;
    try {
      final f = File('${(await _dir()).path}/logos/${_safe(c.clientId)}_${fnv1a(c.logoPath ?? url)}.png');
      if (await f.exists()) return f.path;
      final bytes = await _download(url);
      if (bytes.length > maxBytes || !await isImage(bytes)) {
        debugPrint('Society logo is not a usable image; using Infrasure’s');
        return null;
      }
      await clear(c.clientId); // older versions of this logo
      await f.parent.create(recursive: true);
      await f.writeAsBytes(bytes, flush: true);
      return f.path;
    } catch (e) {
      debugPrint('Society logo not downloaded (${e.runtimeType}); using Infrasure’s'); // no URL in logs
      return null;
    }
  }

  /// Deletes every logo kept for [clientId].
  Future<void> clear(String clientId) async {
    try {
      final d = Directory('${(await _dir()).path}/logos');
      if (!await d.exists()) return;
      await for (final f in d.list()) {
        if (f is File && f.uri.pathSegments.last.startsWith('${_safe(clientId)}_')) await f.delete();
      }
    } catch (e) {
      debugPrint('Old society logos not removed: $e');
    }
  }

  static String _safe(String id) => id.replaceAll(RegExp(r'[^A-Za-z0-9-]'), '_');

  /// True when [bytes] decode as an image.
  static Future<bool> isImage(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      (await codec.getNextFrame()).image.dispose();
      codec.dispose();
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// A stable 32-bit FNV-1a hash, as 8 hex digits (Dart's hashCode may differ between runs).
String fnv1a(String s) {
  var h = 0x811c9dc5;
  for (final b in s.codeUnits) {
    h = ((h ^ (b & 0xff)) * 0x01000193) & 0xffffffff;
    if (b > 0xff) h = ((h ^ (b >> 8)) * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16).padLeft(8, '0');
}
