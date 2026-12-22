import 'dart:convert';

import 'package:community_app/app/app.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/biometrics.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/settings.dart';
import 'package:community_app/tenant/store.dart';
import 'package:community_app/tenant/tenants.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'demo_societies.dart';
import 'nav.dart';
import 'tracking.dart';

/// A settings server that answers what the test says, or fails; remembers the token each call came with.
class _Server implements ClientSettingsRepository {
  _Server(this.answer);
  ClientSettings? answer;
  bool down = false;
  int calls = 0;
  final tokens = <String?>[];

  @override
  Future<ClientSettings> fetch(ClientConfig c) async {
    calls++;
    tokens.add(c.mobileToken);
    if (down) throw StateError('settings server down');
    return answer!;
  }
}

/// A phone without biometrics (the real service waits on a plugin a widget test does not have).
class _NoBio implements BiometricService {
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

class _Auth extends MockAuthRepository {
  _Auth() : super(delay: Duration.zero);
  int ssoCalls = 0;
  @override
  Future<Session> sso(ClientConfig c, AuthMethod provider) {
    ssoCalls++;
    return super.sso(c, provider);
  }
}

/// The network, scripted per request.
class _FakeHttp implements HttpClientAdapter {
  _FakeHttp(this.answer);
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

ResponseBody _json(int code, Object body) => ResponseBody.fromString(jsonEncode(body), code, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });

const _token = 'tok-1004-secret';
const _c1004 = ClientConfig(clientId: '1004', regNo: '1004', name: 'Infracore Technologies (Dhruvi)', baseUrl: 'https://test.infrasure-tech.com', projectId: '3', mobileToken: _token);

Map<String, Object?> _row(String key, Object? value) => {'setting_key': key, 'setting_value': value};

/// The API's answer: its sample by default.
Map<String, Object?> _sample({Object? clientId = '1004', Object? status = true, Object? settings}) => {
      'status': status,
      'message': 'Login settings fetched successfully',
      'data': {
        'client_id': clientId,
        'client_name': 'Infracore Technologies (Dhruvi)',
        'settings': settings ?? [_row('Allow_OTP_Login', 'Yes'), _row('Allow_GoogleSSO_Login', 'No'), _row('Allow_Microsoft365SSO_Login', 'Yes')],
      },
    };

(HttpClientSettingsRepository, _FakeHttp) _repo(Future<ResponseBody> Function(RequestOptions o) answer) {
  final http = _FakeHttp(answer);
  return (HttpClientSettingsRepository(adapter: http), http);
}

/// What the settings API says for [body], as the methods allowed.
Future<List<AuthMethod>> _allowed(Object body, {ClientConfig c = _c1004}) async {
  final (r, _) = _repo((o) async => _json(200, body));
  return (await r.fetch(c)).authMethods;
}

Future<Object?> _fails(Future<Object?> f) async {
  try {
    await f;
    return null;
  } on SettingsException catch (e) {
    return e;
  }
}

final _green = demoClients[1];

AppState _state(ClientSettingsRepository server, {ClientSettings? settings, MemoryStore? mem, AuthRepository? auth, ClientConfig? client, List<ClientConfig>? societies}) => AppState(
      tenants: MockTenantRepository(delay: Duration.zero, clients: societies ?? demoClients),
      settingsRepo: server,
      auth: auth ?? MockAuthRepository(delay: Duration.zero),
      bio: _NoBio(),
      clients: ClientStore(mem ?? MemoryStore()),
      client: client ?? _green,
      settings: settings,
    );

/// The sign-in screen of a society whose server says [on].
Future<AppState> _login(WidgetTester tester, List<AuthMethod> on, {AuthRepository? auth}) async {
  final s = _state(_Server(ClientSettings(authMethods: on)), auth: auth);
  await tester.pumpWidget(CommunityApp(state: s));
  s.endSplash();
  await settle(tester); // start asks the server; the screen follows what it says
  expect(where(tester), '/login');
  return s;
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  setUpAll(loadAppFont);

  group('the login-settings API', () {
    test('its sample: OTP and Microsoft on, Google off; password always; the call carries the mobile token', () async {
      final (r, http) = _repo((o) async => _json(200, _sample()));
      expect((await r.fetch(_c1004)).authMethods, [AuthMethod.password, AuthMethod.otp, AuthMethod.microsoft]);
      final o = http.seen.single;
      expect((o.uri.toString(), o.method, o.headers['Authorization']), ('https://test.infrasure-tech.com/api/mobile-app/login-settings?clientId=1004', 'GET', 'Bearer $_token'));
    });

    test('Yes, yes, YES, Y, 1 and true are on; No, N, 0, false, empty, null and anything else are off', () async {
      for (final on in ['Yes', 'yes', 'YES', ' Yes ', 'Y', 'y', '1', 1, 'true', 'TRUE', true]) {
        expect(await _allowed(_sample(settings: [_row('Allow_OTP_Login', on)])), [AuthMethod.password, AuthMethod.otp], reason: '$on');
      }
      for (final off in ['No', 'no', 'N', '0', 0, 'false', false, '', null, 'maybe', 'Enabled', 'On']) {
        expect(await _allowed(_sample(settings: [_row('Allow_OTP_Login', off)])), [AuthMethod.password], reason: '$off');
      }
    });

    test('each key switches its own method, in a fixed order', () async {
      expect(await _allowed(_sample(settings: [_row('Allow_Microsoft365SSO_Login', 'Yes'), _row('Allow_GoogleSSO_Login', 'Yes'), _row('Allow_OTP_Login', 'Yes')])), AuthMethod.values);
      expect(await _allowed(_sample(settings: [_row('Allow_GoogleSSO_Login', 'Yes')])), [AuthMethod.password, AuthMethod.google]);
    });

    test('a key that is missing is off; unknown keys and odd rows are ignored; no rows at all is password only', () async {
      expect(await _allowed(_sample(settings: [_row('Allow_OTP_Login', 'Yes')])), [AuthMethod.password, AuthMethod.otp]);
      expect(await _allowed(_sample(settings: [_row('Allow_Fingerprint_Login', 'Yes'), 'junk', null, {'setting_key': 'Allow_OTP_Login'}])), [AuthMethod.password]);
      expect(await _allowed(_sample(settings: [])), [AuthMethod.password]);
    });

    test('the password is on even though no setting names it, and "Allow_Password_Login: No" cannot turn it off', () async {
      expect(await _allowed(_sample(settings: [_row('Allow_Password_Login', 'No'), _row('Allow_OTP_Login', 'No')])), [AuthMethod.password]);
      expect(const ClientSettings(authMethods: []).allows(AuthMethod.password), isTrue);
    });

    test('an answer for another client is not used', () async {
      final (r, _) = _repo((o) async => _json(200, _sample(clientId: '1005')));
      expect(await _fails(r.fetch(_c1004)), isA<SettingsException>());
      expect(await _allowed(_sample(clientId: 1004)), [AuthMethod.password, AuthMethod.otp, AuthMethod.microsoft], reason: 'a number reads the same');
      for (final other in [null, '', ' 10 04']) {
        final (r, _) = _repo((o) async => _json(200, _sample(clientId: other)));
        expect(await _fails(r.fetch(_c1004)), isA<SettingsException>(), reason: '$other');
      }
    });

    test('status false, 401, 403, 404, 500, no network, a timeout and unreadable answers all throw', () async {
      final cases = <Future<ResponseBody> Function(RequestOptions)>[
        (o) async => _json(200, _sample(status: false)),
        (o) async => _json(401, {'message': 'Unauthenticated'}),
        (o) async => _json(403, {}),
        (o) async => _json(404, {}),
        (o) async => _json(500, {}),
        (o) async => throw DioException(requestOptions: o, type: DioExceptionType.connectionError),
        (o) async => throw DioException(requestOptions: o, type: DioExceptionType.connectionTimeout),
        (o) async => ResponseBody.fromString('<html>oops</html>', 200, headers: {Headers.contentTypeHeader: [Headers.textPlainContentType]}),
        (o) async => _json(200, {'status': true, 'data': null}),
        (o) async => _json(200, {'status': true, 'data': {'client_id': '1004', 'settings': 'Yes'}}),
        (o) async => _json(200, [1, 2]),
      ];
      for (var i = 0; i < cases.length; i++) {
        final (r, _) = _repo(cases[i]);
        expect(await _fails(r.fetch(_c1004)), isA<SettingsException>(), reason: 'case $i');
      }
    });

    test('with no mobile token nothing is sent; nor to a server off the allowed domains', () async {
      for (final c in [_c1004.withMobileToken(null), _c1004.withMobileToken(''), ClientConfig(clientId: '1004', regNo: '1004', name: 'x', baseUrl: 'https://evil.example.com', mobileToken: _token)]) {
        final (r, http) = _repo((o) async => _json(200, _sample()));
        expect(await _fails(r.fetch(c)), isA<SettingsException>());
        expect(http.seen, isEmpty);
      }
    });

    test('an error says why, never the token or the address', () async {
      final (r, _) = _repo((o) async => _json(401, {'message': 'Unauthenticated'}));
      final e = await _fails(r.fetch(_c1004));
      expect('$e', 'SettingsException(HTTP 401)');
    });
  });

  group('the mobile token', () {
    test('comes from the ERP answer, and is not in the saved society', () {
      final c = ClientConfig.fromErp({'client_id': 1004, 'client_name': 'D', 'mobile_token': _token, 'token_type': 'Bearer'}, regNo: '1004');
      expect(c.mobileToken, _token);
      expect(c.encode(), isNot(contains(_token)));
      expect(ClientConfig.fromErp({'client_id': 1004, 'client_name': 'D', 'mobile_token': ''}, regNo: '1004').mobileToken, isNull);
      expect(ClientConfig.fromErp({'client_id': 1004, 'client_name': 'D'}, regNo: '1004').mobileToken, isNull);
      expect(c.withLogoFile('x.png').mobileToken, _token, reason: 'a downloaded logo keeps it');
    });

    test('is kept apart in secure storage under its client, comes back on load, and goes with the society', () async {
      final mem = MemoryStore();
      final store = ClientStore(mem);
      await store.saveClient(_c1004);
      expect(mem.values['token.1004'], _token);
      expect(mem.values['client'], isNot(contains(_token)));
      expect((await store.load()).$1!.mobileToken, _token);

      await store.saveClient(_c1004.withMobileToken(null)); // the ERP sends none now
      expect(mem.values.containsKey('token.1004'), isFalse);
      expect((await store.load()).$1!.mobileToken, isNull);

      await store.saveClient(_c1004);
      await store.forget(_c1004);
      expect(mem.values, isEmpty);
    });

    test('Change society and Sign out delete it', () async {
      final mem = MemoryStore();
      final s = _state(_Server(null), mem: mem, client: _c1004, societies: [_c1004]);
      await s.clients.saveClient(_c1004);
      expect(mem.values.keys, contains('token.1004'));
      await s.leave();
      expect(mem.values.keys.where((k) => k.contains('token')), isEmpty);
      s.dispose();
    });

    test('first connect: saved, and the settings call uses it', () async {
      final mem = MemoryStore();
      final server = _Server(const ClientSettings(authMethods: [AuthMethod.password, AuthMethod.otp]));
      final s = _state(server, mem: mem, societies: [_c1004]);
      await s.leave();
      s.reg.text = '1004';
      await s.connect();
      expect(server.tokens, [_token]);
      expect(mem.values['token.1004'], _token);
      expect([for (final m in AuthMethod.values) s.settings!.allows(m)], [true, true, false, false]);
      s.dispose();
    });

    test('a new token from the ERP check is saved, and the settings are asked again with it', () async {
      final mem = MemoryStore();
      final server = _Server(const ClientSettings(authMethods: [AuthMethod.password]));
      final s = _state(server, mem: mem, client: _c1004.withMobileToken('old'), societies: [_c1004.withMobileToken('new')]);
      await s.startup();
      await s.recheckClient();
      await s.refreshSettings();
      expect(server.tokens.last, 'new');
      expect(mem.values['token.1004'], 'new');
      s.dispose();
    });

    test('the very first check after an update (no token saved yet) brings the token and the settings follow', () async {
      final server = _Server(const ClientSettings(authMethods: [AuthMethod.password, AuthMethod.otp]));
      final s = _state(server, client: _c1004.withMobileToken(null), societies: [_c1004]);
      await s.startup();
      await s.recheckClient();
      await s.refreshSettings();
      expect(server.tokens, [null, _token]);
      expect(s.settings!.allows(AuthMethod.otp), isTrue);
      s.dispose();
    });

    test('no token (the ERP gives none): the settings server is not asked, and the saved settings stay', () async {
      const saved = ClientSettings(authMethods: [AuthMethod.password, AuthMethod.microsoft]);
      final http = _FakeHttp((o) async => _json(200, _sample()));
      final mem = MemoryStore();
      final s = _state(HttpClientSettingsRepository(adapter: http), mem: mem, client: _c1004.withMobileToken(null), settings: saved, societies: [_c1004.withMobileToken(null)]);
      await s.startup();
      expect(http.seen, isEmpty);
      expect(mem.values.containsKey('token.1004'), isFalse);
      expect([for (final m in AuthMethod.values) s.settings!.allows(m)], [true, false, false, true]);
      s.dispose();
    });

    test('a refused token (401) keeps the saved settings, and nothing logged holds the token or the address', () async {
      final logs = <String>[];
      final old = debugPrint;
      debugPrint = (m, {wrapWidth}) => logs.add(m ?? '');
      addTearDown(() => debugPrint = old);
      final http = _FakeHttp((o) async => _json(401, {'message': 'Unauthenticated'}));
      final s = _state(HttpClientSettingsRepository(adapter: http), client: _c1004, settings: const ClientSettings(authMethods: [AuthMethod.password, AuthMethod.otp]), societies: [_c1004]);
      await s.startup();
      s.lifecycle(AppLifecycleState.paused);
      s.lifecycle(AppLifecycleState.resumed);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(http.seen, hasLength(2)); // start and resume
      expect([for (final m in AuthMethod.values) s.settings!.allows(m)], [true, true, false, false]);
      final all = logs.join('\n');
      expect(all, contains('401'));
      expect(all, allOf(isNot(contains(_token)), isNot(contains('login-settings')), isNot(contains('test.infrasure-tech.com')), isNot(contains('Bearer'))));
      s.dispose();
    });
  });

  // Password stays; OTP, Google and Microsoft follow the settings: every combination.
  for (var mask = 0; mask < 8; mask++) {
    final on = [for (final m in [AuthMethod.otp, AuthMethod.google, AuthMethod.microsoft]) if (mask & (1 << (m.index - 1)) != 0) m];
    testWidgets('sign-in screen with ${on.isEmpty ? 'password only' : 'password + ${on.map((m) => m.name).join(' + ')}'}', (tester) async {
      await _login(tester, on);
      final (otp, google, microsoft) = (on.contains(AuthMethod.otp), on.contains(AuthMethod.google), on.contains(AuthMethod.microsoft));
      expect(find.text('Username or email'), findsOneWidget, reason: 'username and password are always there');
      expect(find.text('Password'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.textContaining('Forgot', findRichText: true), findsOneWidget);
      expect(find.text('Use OTP instead'), otp ? findsOneWidget : findsNothing);
      expect(find.text('Google'), google ? findsOneWidget : findsNothing);
      expect(find.text('Microsoft'), microsoft ? findsOneWidget : findsNothing);
      expect(find.text('or continue with'), google || microsoft ? findsOneWidget : findsNothing);
      expect(find.text('Not your society? Change', findRichText: true), findsOneWidget);
      await _close(tester);
    });
  }

  testWidgets('Google and Microsoft say "Coming soon": no crash, no sign-in attempted, still on the sign-in screen', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final auth = _Auth();
    final s = await _login(tester, AuthMethod.values, auth: auth);
    for (final name in ['Google', 'Microsoft']) {
      s.toastMsg = '';
      await tester.tap(find.text(name));
      await settle(tester);
      expect(s.toastMsg, contains('Coming soon'), reason: name);
      expect(where(tester), '/login');
    }
    expect(auth.ssoCalls, 0);
    expect(tester.takeException(), isNull);
    await _close(tester);
  });

  testWidgets('a method switched off after the screen is up goes away at the next resume', (tester) async {
    final server = _Server(const ClientSettings(authMethods: AuthMethod.values));
    final s = _state(server);
    await tester.pumpWidget(CommunityApp(state: s));
    s.endSplash();
    await settle(tester);
    expect(find.text('Google'), findsOneWidget);
    expect(server.calls, 1); // at start

    server.answer = const ClientSettings(authMethods: [AuthMethod.password, AuthMethod.otp]);
    s.lifecycle(AppLifecycleState.resumed); // never left: nothing to refresh
    await settle(tester);
    expect(server.calls, 1);

    s.lifecycle(AppLifecycleState.paused);
    s.lifecycle(AppLifecycleState.resumed);
    await settle(tester);
    expect(server.calls, 2);
    expect((find.text('Google').evaluate().length, find.text('Use OTP instead').evaluate().length), (0, 1));
    expect((await s.clients.savedSettings(_green))!.allows(AuthMethod.google), isFalse); // and kept for the next start
    await _close(tester);
  });

  group('when the settings server cannot answer', () {
    test('at start: the saved settings stay', () async {
      const saved = ClientSettings(authMethods: [AuthMethod.otp, AuthMethod.google]);
      final server = _Server(saved)..down = true;
      final s = _state(server, settings: saved);
      await s.startup();
      expect(server.calls, 1);
      expect([for (final m in AuthMethod.values) s.settings!.allows(m)], [true, true, true, false]);
      s.dispose();
    });

    test('at start with nothing saved: password only, and nothing is saved', () async {
      final mem = MemoryStore();
      final s = _state(_Server(null)..down = true, mem: mem);
      await s.startup();
      expect(s.settings, isNull); // the screen takes password only for null
      expect(ClientSettings.passwordOnly.allows(AuthMethod.otp), isFalse);
      expect(mem.values.keys.where((k) => k.startsWith('settings.')), isEmpty);
      s.dispose();
    });

    test('on first connect: the society still connects, with the settings saved for it or else password only', () async {
      final mem = MemoryStore();
      final s = _state(_Server(null)..down = true, mem: mem);
      await s.leave();
      s.reg.text = _green.regNo;
      await s.connect();
      expect((at(s), s.regErr), ('login', null));
      expect([for (final m in AuthMethod.values) s.settings!.allows(m)], [true, false, false, false]);
      expect(mem.values.keys.where((k) => k.startsWith('settings.')), isEmpty, reason: 'a fallback is not what the server said');

      // Saved from an earlier time: those are used.
      await s.leave();
      await ClientStore(mem).saveSettings(_green, const ClientSettings(authMethods: [AuthMethod.password, AuthMethod.microsoft]));
      s.reg.text = _green.regNo;
      await s.connect();
      expect([for (final m in AuthMethod.values) s.settings!.allows(m)], [true, false, false, true]);
      s.dispose();
    });

    test('and when it answers again, the screen follows it', () async {
      final server = _Server(null)..down = true;
      final s = _state(server);
      await s.startup();
      server.down = false;
      server.answer = const ClientSettings(authMethods: [AuthMethod.otp]);
      await s.refreshSettings();
      expect([for (final m in AuthMethod.values) s.settings!.allows(m)], [true, true, false, false]);
      s.dispose();
    });
  });
}
