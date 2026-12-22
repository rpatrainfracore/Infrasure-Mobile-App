import 'dart:convert';
import 'dart:typed_data';

import 'package:community_app/tenant/biometrics.dart';
import 'package:dio/dio.dart';

/// A phone without biometrics (the real service waits on a plugin a widget test does not have).
class NoBio implements BiometricService {
  @override
  Future<bool> available() async => false;
  @override
  Future<BioOutcome> authenticate(String reason) async => BioOutcome.unavailable;
  @override
  Future<BioOutcome> devicePin(String reason) async => BioOutcome.unavailable;
  @override
  Future<void> createKey(String id) async {}
  @override
  Future<bool> changed(String id) async => false;
  @override
  Future<void> deleteKey(String id) async {}
}

/// The network, scripted per request; remembers what was asked.
class FakeHttp implements HttpClientAdapter {
  FakeHttp(this.answer);
  final Future<ResponseBody> Function(RequestOptions o) answer;
  final seen = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) {
    seen.add(o);
    return answer(o);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonResponse(int code, Object body) => ResponseBody.fromString(jsonEncode(body), code, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
