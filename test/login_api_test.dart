import 'package:community_app/app/app.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/app/routes.dart';
import 'package:community_app/core/network/client_api_client.dart';
import 'package:community_app/widgets/controls.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/buildings.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/settings.dart';
import 'package:community_app/tenant/store.dart';
import 'package:community_app/tenant/tenants.dart';
import 'package:dio/dio.dart';
import 'package:community_app/tenant/module_data.dart';
import 'package:community_app/tenant/my_profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'module_harness.dart' show FakeRepo;
import 'nav.dart';
import 'tracking.dart';

const _mobile = 'mobile-token-secret', _user = 'user-token-secret', _password = 'p@ss-secret';
const _c1004 = ClientConfig(clientId: '1004', regNo: '1004', name: 'Infracore Technologies (Dhruvi)', baseUrl: 'https://test.infrasure-tech.com', projectId: '3', mobileToken: _mobile);

// ---- the servers' answers, shaped like the real ones

Map<String, Object?> _row(Object? id, Object? flag, {Object? number = '2', Object? name = 'Digambar Society'}) => {
      'Id': id,
      'Client_Id': 1004,
      'BuildingNumber': number,
      'BuildingName': name,
      'buildingTypeCode': null,
      'Location1': null,
      'State': 'Gujarat',
      'LotsTotal': 0,
      'LotsActive': 0,
      'ActiveFlag': flag,
    };

Map<String, Object?> _buildings(List<Object?> rows, {Object? clientId = 1004, Object? status = true}) => {
      'status': status,
      'message': 'Buildings fetched successfully',
      'data': {'client_id': clientId, 'client_name': 'Infracore Technologies (Dhruvi)', 'total': rows.length, 'buildings': rows},
    };

final _sevenBuildings = [
  _row('1003', '1', number: '5', name: 'abc'),
  _row('1002', '1', number: '6', name: 'abc'),
  _row('1000', '1', number: '9', name: 'digambar 3'),
  _row(2, '1', number: 2, name: 'Digambar Society'),
  _row('B0002', '1', number: '4', name: 'GreenVelly'),
  _row('9', '0', number: '1', name: 'Closed one'),
  _row('10', null, number: '1', name: 'No flag'),
];

Map<String, Object?> _loginData({Map<String, Object?> more = const {}}) => {
      'token': _user,
      'token_type': 'Bearer',
      'expires_at': '2099-01-01T00:00:00.000000Z',
      'client': {'client_id': '1004', 'client_name': 'Infracore Technologies (Dhruvi)'},
      'user': {'id': 7, 'username': 'dhruvi', 'fullname': 'Dhruvi Shah', 'email': 'dhruvi@example.com', 'mobile': 9876543210, 'role_id': 3},
      'owner': {'owner_id': 'OWN-1', 'owner_name': 'Dhruvi S. Shah', 'lot_number': 'B-1204', 'residence_type': 'Owner'},
      'building': {'id': '1003', 'number': '5', 'name': 'abc'},
      'context': {'building_id': '1003', 'financial_year_id': 12, 'financial_year_label': '2026-27'},
      ...more,
    };

Map<String, Object?> _login({Object? status = true, Map<String, Object?> more = const {}}) => {'status': status, 'message': 'Login successful', 'data': _loginData(more: more)};

// ---- repositories on a fake network

(HttpBuildingRepository, FakeHttp) _buildingRepo(Future<ResponseBody> Function(RequestOptions o) answer) {
  final http = FakeHttp(answer);
  return (HttpBuildingRepository(adapter: http), http);
}

(HttpAuthRepository, FakeHttp) _authRepo(Future<ResponseBody> Function(RequestOptions o) answer) {
  final http = FakeHttp(answer);
  return (HttpAuthRepository(adapter: http, deviceName: () async => 'Pixel 7, Android 14'), http);
}

Future<Object?> _buildingsFail(Future<Object?> f) async {
  try {
    await f;
    return null;
  } on BuildingsException catch (e) {
    return e;
  }
}

/// How [_authRepo]'s login ends: the exception it throws.
Future<AuthException> _loginFails(Future<ResponseBody> Function(RequestOptions o) answer, {ClientConfig c = _c1004, String? buildingId = '1003'}) async {
  final (r, _) = _authRepo(answer);
  try {
    await r.login(c, 'dhruvi', _password, buildingId: buildingId);
  } on AuthException catch (e) {
    return e;
  }
  throw StateError('the login did not fail');
}

// ---- a whole app on one fake server

/// The society's server: buildings, login and (as the demo's) nothing else.
FakeHttp _server({List<Object?>? buildings, Future<ResponseBody> Function(RequestOptions o)? login}) => FakeHttp((o) async {
      if (o.uri.path.endsWith('/buildings')) return jsonResponse(200, _buildings(buildings ?? _sevenBuildings));
      if (o.uri.path.endsWith('/login')) return login != null ? login(o) : jsonResponse(200, _login());
      return jsonResponse(404, {});
    });

AppState _app(FakeHttp http, {MemoryStore? mem, ClientConfig client = _c1004, Session? session, BuildingRepository? buildings, ClientSettingsRepository? settings, ModuleRepository<MyProfile>? profile}) => AppState(
      tenants: MockTenantRepository(delay: Duration.zero, clients: [client]),
      settingsRepo: settings ?? MockClientSettingsRepository(delay: Duration.zero),
      buildingRepo: buildings ?? HttpBuildingRepository(adapter: http),
      auth: HttpAuthRepository(adapter: http, deviceName: () async => 'Pixel 7, Android 14'),
      bio: NoBio(),
      clients: ClientStore(mem ?? MemoryStore()),
      permissionRepo: FixedPermissions(),
      profileRepo: profile,
      client: client,
      session: session,
    );

/// The sign-in screen on a 360x800 phone.
Future<AppState> _loginScreen(WidgetTester tester, AppState s) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(CommunityApp(state: s));
  s.endSplash();
  await settle(tester);
  expect(where(tester), Paths.login);
  return s;
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 6));
}

Future<void> _type(WidgetTester tester, {String user = 'dhruvi', String password = _password}) async {
  await tester.enterText(find.byType(TextField).at(0), user);
  await tester.enterText(find.byType(TextField).at(1), password);
}

/// A society that allows every sign-in method.
class _AllMethods implements ClientSettingsRepository {
  @override
  Future<ClientSettings> fetch(ClientConfig c) async => const ClientSettings(authMethods: AuthMethod.values);
}

/// A buildings source that fails until told otherwise.
class _Flaky implements BuildingRepository {
  bool down = true;
  List<Building> list = const [Building(id: '1', name: 'Only one', number: '1')];
  int calls = 0;
  @override
  Future<List<Building>> fetch(ClientConfig c) async {
    calls++;
    if (down) throw const BuildingsException('no answer');
    return list;
  }
}

void main() {
  setUpAll(loadAppFont);

  group('buildings API', () {
    test('the real shape: ids as strings or numbers, only ActiveFlag 1, by name, a twin name gets its number', () async {
      final (r, http) = _buildingRepo((o) async => jsonResponse(200, _buildings(_sevenBuildings)));
      final list = await r.fetch(_c1004);
      expect([for (final b in list) b.id], ['1003', '1002', '1000', '2', 'B0002']);
      expect([for (final b in list) buildingLabel(b, list)], ['abc · Building 5', 'abc · Building 6', 'digambar 3', 'Digambar Society', 'GreenVelly']);
      final o = http.seen.single;
      expect((o.uri.toString(), o.method, o.headers['Authorization']), ('https://test.infrasure-tech.com/api/mobile-app/buildings?clientId=1004', 'GET', 'Bearer $_mobile'));
    });

    test('a twin name in another case still gets its number; a number or id stands in when one is missing', () {
      final list = parseBuildings(_buildings([_row('1', '1', number: '5', name: 'ABC'), _row('2', '1', number: null, name: 'abc')]), '1004');
      expect([for (final b in list) buildingLabel(b, list)], ['abc · Building 2', 'ABC · Building 5']);
    });

    test('nulls and odd rows: a name falls back to its number; no id, nothing to call it, or not a row is skipped', () {
      final list = parseBuildings(
        _buildings([
          _row('1', 1, number: 7, name: null), // ActiveFlag as a number
          _row('2', true, number: '3', name: '  '), // as a boolean, a blank name
          _row(null, '1'),
          _row('4', '1', number: null, name: null),
          'junk',
          null,
          {'Id': '5', 'ActiveFlag': '1'},
          _row('6', ' 1 ', number: '1', name: 'Padded'),
        ]),
        '1004',
      );
      expect([for (final b in list) b.name], ['Building 3', 'Building 7', 'Padded']);
    });

    test('an answer for another client, status false, or the wrong shape throws', () async {
      for (final body in <Object?>[
        _buildings(_sevenBuildings, clientId: 1005),
        _buildings(_sevenBuildings, clientId: null),
        _buildings(_sevenBuildings, status: false),
        {'status': true, 'data': null},
        {'status': true, 'data': {'client_id': 1004, 'buildings': 'all'}},
        [1, 2],
        '<html>oops</html>',
      ]) {
        expect(() => parseBuildings(body, '1004'), throwsA(isA<BuildingsException>()), reason: '$body');
      }
      expect(parseBuildings(_buildings([]), '1004'), isEmpty); // no buildings is an answer, not a failure
      expect(parseBuildings(_buildings(_sevenBuildings, clientId: '1004'), '1004'), hasLength(5), reason: 'a string id reads the same');
    });

    test('401, 422, 500, no network and a timeout throw; with no mobile token or an off-domain server nothing is sent', () async {
      for (final answer in <Future<ResponseBody> Function(RequestOptions)>[
        (o) async => jsonResponse(401, {'message': 'Unauthenticated'}),
        (o) async => jsonResponse(422, {'status': false, 'message': 'Client ID is required', 'data': null}),
        (o) async => jsonResponse(500, {}),
        (o) async => throw DioException(requestOptions: o, type: DioExceptionType.connectionError),
        (o) async => throw DioException(requestOptions: o, type: DioExceptionType.connectionTimeout),
      ]) {
        final (r, _) = _buildingRepo(answer);
        expect(await _buildingsFail(r.fetch(_c1004)), isA<BuildingsException>());
      }
      for (final c in [_c1004.withMobileToken(null), _c1004.withMobileToken(''), const ClientConfig(clientId: '1004', regNo: '1004', name: 'x', baseUrl: 'https://evil.example.com', mobileToken: _mobile)]) {
        final (r, http) = _buildingRepo((o) async => jsonResponse(200, _buildings(_sevenBuildings)));
        expect(await _buildingsFail(r.fetch(c)), isA<BuildingsException>());
        expect(http.seen, isEmpty);
      }
    });
  });

  group('login API', () {
    test('the request: the society\'s mobile token as Bearer, and the JSON body with the building and the phone', () async {
      final (r, http) = _authRepo((o) async => jsonResponse(200, _login()));
      await r.login(_c1004, 'dhruvi', _password, buildingId: '1003');
      final o = http.seen.single;
      expect((o.uri.toString(), o.method, o.headers['Authorization']), ('https://test.infrasure-tech.com/api/mobile-app/login', 'POST', 'Bearer $_mobile'));
      expect(o.data, {'clientId': '1004', 'buildingId': '1003', 'username': 'dhruvi', 'password': _password, 'deviceName': 'Pixel 7, Android 14'});
    });

    test('the answer: the user token until expires_at, and who, where and which financial year', () async {
      final (r, _) = _authRepo((o) async => jsonResponse(200, _login()));
      final s = await r.login(_c1004, 'dhruvi', _password, buildingId: '1003');
      expect((s.accessToken, s.refreshToken, s.expiresAt.toUtc(), s.valid), (_user, '', DateTime.utc(2099), true));
      final x = s.context!;
      expect(
        (x.userId, x.username, x.fullName, x.email, x.mobile, x.roleId, x.ownerId, x.ownerName, x.lotNumber, x.residenceType),
        ('7', 'dhruvi', 'Dhruvi Shah', 'dhruvi@example.com', '9876543210', '3', 'OWN-1', 'Dhruvi S. Shah', 'B-1204', 'Owner'),
      );
      expect((x.buildingId, x.buildingNumber, x.buildingName, x.financialYearId, x.financialYearLabel), ('1003', '5', 'abc', '12', '2026-27'));
      expect(x.name, 'Dhruvi S. Shah');
      // Kept as one piece in secure storage, and read back whole.
      final back = Session.tryParse(s.encode())!;
      expect((back.accessToken, back.context!.financialYearLabel, back.context!.lotNumber), (_user, '2026-27', 'B-1204'));
    });

    test('missing pieces: no owner, no email, no financial year still sign in; no token, expiry, user or building does not', () async {
      final (r, _) = _authRepo((o) async => jsonResponse(200, _login(more: {'owner': null, 'user': {'id': '7', 'username': 'd', 'email': null}, 'context': {'building_id': 1003}})));
      final x = (await r.login(_c1004, 'd', 'p', buildingId: '1003')).context!;
      expect((x.name, x.email, x.lotNumber, x.financialYearLabel, x.buildingId), ('d', null, null, null, '1003'));
      for (final more in <Map<String, Object?>>[
        {'token': null},
        {'token': ''},
        {'expires_at': null},
        {'expires_at': 'soon'},
        {'user': null},
        {'building': null, 'context': null},
      ]) {
        final e = await _loginFails((o) async => jsonResponse(200, _login(more: more)));
        expect(e.error, AuthError.network, reason: '$more');
      }
    });

    test('401 is "Incorrect username or password"; status false and a 422 say what the server said; the network is the network', () async {
      expect((await _loginFails((o) async => jsonResponse(401, {'status': false, 'message': 'Unauthenticated'}))).error.message, 'Incorrect username or password');
      expect((await _loginFails((o) async => jsonResponse(403, {}))).error, AuthError.invalid);

      final said = await _loginFails((o) async => jsonResponse(200, {'status': false, 'message': 'Your account is locked', 'data': null}));
      expect((said.error, said.detail), (AuthError.rejected, 'Your account is locked'));
      final other = await _loginFails((o) async => jsonResponse(400, {'status': false, 'message': 'Building is not part of this client'}));
      expect((other.error, other.detail), (AuthError.rejected, 'Building is not part of this client'));
      final fields = await _loginFails((o) async => jsonResponse(422, {
            'message': 'The given data was invalid.',
            'errors': {'username': ['The username field is required.', 'Too short'], 'password': ['The password field is required.']},
          }));
      expect((fields.error, fields.detail), (AuthError.rejected, 'The username field is required.\nThe password field is required.'));

      for (final answer in <Future<ResponseBody> Function(RequestOptions)>[
        (o) async => jsonResponse(500, {'message': 'Server Error'}),
        (o) async => jsonResponse(422, 'nothing to say'),
        (o) async => throw DioException(requestOptions: o, type: DioExceptionType.connectionError),
        (o) async => throw DioException(requestOptions: o, type: DioExceptionType.connectionTimeout),
        (o) async => jsonResponse(200, {'status': true, 'data': 'x'}),
        (o) async => jsonResponse(200, _login(more: {'client': {'client_id': '1005', 'client_name': 'Other'}})), // another client's answer
      ]) {
        expect((await _loginFails(answer)).error.message, 'Check your internet and try again');
      }
    });

    test('with no mobile token, no building or an off-domain server nothing is sent', () async {
      for (final (c, b) in [(_c1004.withMobileToken(null), '1003'), (_c1004, null), (const ClientConfig(clientId: '1004', regNo: '1004', name: 'x', baseUrl: 'https://evil.example.com', mobileToken: _mobile), '1003')]) {
        final (r, http) = _authRepo((o) async => jsonResponse(200, _login()));
        await expectLater(r.login(c, 'u', 'p', buildingId: b), throwsA(isA<AuthException>().having((e) => e.error, 'error', AuthError.unavailable)));
        expect(http.seen, isEmpty);
      }
    });

    test('only the password way works for now: OTP, reset and SSO say "not available" without any call', () async {
      final (r, http) = _authRepo((o) async => jsonResponse(200, {}));
      expect([for (final m in AuthMethod.values) r.supports(m)], [true, false, false, false]);
      for (final f in [() => r.sendOtp(_c1004, 'u'), () => r.verifyOtp(_c1004, 'u', '123456'), () => r.resetPassword(_c1004, 'u', '123456', 'x'), () => r.sso(_c1004, AuthMethod.google)]) {
        await expectLater(f(), throwsA(isA<AuthException>().having((e) => e.error, 'error', AuthError.unavailable)));
      }
      expect(http.seen, isEmpty);
    });

    test('no refresh call exists: the session stands until it expires, then it asks for the password', () async {
      final (r, http) = _authRepo((o) async => jsonResponse(200, {}));
      final live = Session(accessToken: _user, expiresAt: DateTime.now().add(const Duration(hours: 1)));
      expect(await r.refresh(_c1004, live), same(live));
      await expectLater(r.refresh(_c1004, Session(accessToken: _user, expiresAt: DateTime.now().subtract(const Duration(seconds: 1)))), throwsA(isA<AuthException>().having((e) => e.error, 'error', AuthError.sessionEnded)));
      expect(http.seen, isEmpty);
    });

    test('an error carries only a reason: never the password, the username or a token', () async {
      final e = await _loginFails((o) async => jsonResponse(422, {'message': 'Invalid dhruvi $_password $_user'}));
      expect('$e', 'AuthException(rejected)');
      expect(const BuildingsException('HTTP 401').toString(), 'BuildingsException(HTTP 401)');
    });
  });

  group('the user token on later calls', () {
    final session = Session.fromLogin(_loginData());

    test('one place adds the Bearer user token, the building and the financial year', () async {
      final store = ClientStore(MemoryStore());
      await store.saveSession(_c1004, session);
      final http = FakeHttp((o) async => jsonResponse(200, {'ok': true}));
      final api = ClientApiClient(_c1004, store, adapter: http, refresh: (s) async => s);
      await api.dio.get<Object?>('/api/anything', queryParameters: {'page': 2});
      final o = http.seen.single;
      expect(o.headers['Authorization'], 'Bearer $_user');
      expect(o.uri.queryParameters, {'page': '2', 'building_id': '1003', 'financial_year_id': '12'});
    });

    test('a demo session has no context to add; and a 401 is not retried with the same token', () async {
      final store = ClientStore(MemoryStore());
      await store.saveSession(_c1004, Session(accessToken: 'demo', expiresAt: DateTime(2100)));
      final http = FakeHttp((o) async => jsonResponse(401, {'message': 'Unauthenticated'}));
      var refreshed = 0, told = 0;
      store.onForbidden = () => told++;
      final api = ClientApiClient(_c1004, store, adapter: http, refresh: (s) async {
        refreshed++;
        return s; // no refresh call yet: the same token comes back
      });
      await expectLater(api.dio.get<Object?>('/api/anything'), throwsA(isA<DioException>().having((e) => e.response?.statusCode, 'status', 401)));
      expect((refreshed, http.seen.length, http.seen.single.uri.query), (1, 1, ''));
      expect(told, 1, reason: 'the session is checked at once, so a refused token sends the resident to sign in');
    });
  });

  group('state', () {
    test('one building is chosen for the resident; several are not; the last choice is remembered per society', () async {
      final mem = MemoryStore();
      final one = _app(_server(buildings: [_row('1', '1', number: '1', name: 'Only')]), mem: mem);
      await one.loadBuildings();
      expect((one.buildings!.length, one.building?.name, one.buildingsErr), (1, 'Only', null));

      final s = _app(_server(), mem: mem);
      await s.loadBuildings();
      expect((s.buildings!.length, s.building), (5, null));
      s.selectBuilding(s.buildings![1]);
      await Future<void>.delayed(Duration.zero);
      expect(mem.values['building.1004'], '1002');

      final again = _app(_server(), mem: mem); // next start
      await again.loadBuildings();
      expect(again.building?.id, '1002');

      // The saved one is gone from the list: none is chosen.
      mem.values['building.1004'] = 'gone';
      final gone = _app(_server(), mem: mem);
      await gone.loadBuildings();
      expect(gone.building, isNull);
      for (final x in [one, s, again, gone]) {
        x.dispose();
      }
    });

    test('a failure keeps the list empty with a message, and Retry loads it', () async {
      final flaky = _Flaky();
      final s = _app(_server(), buildings: flaky);
      await s.loadBuildings();
      expect((s.buildings, s.buildingsErr), (null, 'Check your internet and try again'));
      await s.loadBuildings(); // loaded nothing yet: asks again by itself
      expect(flaky.calls, 2);
      flaky.down = false;
      await s.loadBuildings(retry: true);
      expect((s.buildings!.length, s.buildingsErr, s.building?.name), (1, null, 'Only one'));
      await s.loadBuildings(); // loaded: no second call
      expect(flaky.calls, 3);
      s.dispose();
    });

    test('Change society forgets the buildings and the choice', () async {
      final mem = MemoryStore();
      final s = _app(_server(), mem: mem);
      await s.loadBuildings();
      s.selectBuilding(s.buildings!.first);
      await Future<void>.delayed(Duration.zero);
      expect(mem.values.keys, contains('building.1004'));
      await s.leave();
      expect((s.buildings, s.building), (null, null));
      expect(mem.values.keys.where((k) => k.startsWith('building.')), isEmpty);
      s.dispose();
    });

    test('sign-in saves the session with its context; a second tap while it runs sends one request; sign out clears it', () async {
      final mem = MemoryStore();
      await ClientStore(mem).saveClient(_c1004);
      final http = _server();
      final s = _app(http, mem: mem);
      await s.loadBuildings();
      Future<AuthError?> go() => s.signIn((c) => s.auth.login(c, 'dhruvi', _password, buildingId: '1003'), username: 'dhruvi');
      final both = await Future.wait([go(), go()]);
      expect(both, [isNull, isNull]);
      expect(http.seen.where((o) => o.uri.path.endsWith('/login')), hasLength(1));
      expect((s.me!.name, s.me!.financialYearLabel, at(s)), ('Dhruvi S. Shah', '2026-27', 'home'));
      expect(Session.tryParse(mem.values['session.1004'])!.accessToken, _user);
      expect(mem.values['user.1004'], 'dhruvi');

      await s.signOut();
      expect((s.session, s.me, at(s), s.client?.clientId), (null, null, 'login', '1004'));
      expect(mem.values.keys.where((k) => k.startsWith('session.') || k.startsWith('user.') || k.startsWith('bio.')), isEmpty);
      expect(mem.values.keys, containsAll(['client', 'token.1004'])); // the society stays for the next sign-in
      expect(s.loginId.text, '');
      s.dispose();
    });

    test('the server\'s words reach the screen; a wrong password is the plain message', () async {
      final s = _app(_server(login: (o) async => jsonResponse(200, {'status': false, 'message': 'Account is locked', 'data': null})));
      final e = await s.signIn((c) => s.auth.login(c, 'dhruvi', _password, buildingId: '1003'));
      expect((e, s.authMessage(e!), s.session), (AuthError.rejected, 'Account is locked', null));
      final w = _app(_server(login: (o) async => jsonResponse(401, {'message': 'Unauthenticated'})));
      final e2 = await w.signIn((c) => w.auth.login(c, 'dhruvi', 'wrong', buildingId: '1003'));
      expect(w.authMessage(e2!), 'Incorrect username or password');
      s.dispose();
      w.dispose();
    });

    test('a session that expired while the app was away asks for the password at resume, biometrics or not', () async {
      final http = _server();
      final s = _app(http, session: Session(accessToken: _user, expiresAt: DateTime.now().add(const Duration(milliseconds: 40)), context: Session.fromLogin(_loginData()).context));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      s.lifecycle(AppLifecycleState.paused);
      s.lifecycle(AppLifecycleState.resumed);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect((s.session, s.loginErr), (null, AuthError.sessionEnded.message));
      s.dispose();
    });

    test('a saved session that has expired is not loaded: the app starts on Login', () async {
      final mem = MemoryStore();
      final store = ClientStore(mem);
      await store.saveClient(_c1004);
      await store.saveSession(_c1004, Session(accessToken: _user, expiresAt: DateTime.now().subtract(const Duration(seconds: 1))));
      final (c, s, _) = await store.load();
      expect((c?.clientId, c?.mobileToken, s), ('1004', _mobile, null));
    });

    test('nothing logged holds a token, the password or the address', () async {
      final logs = <String>[];
      final old = debugPrint;
      debugPrint = (m, {wrapWidth}) => logs.add(m ?? '');
      addTearDown(() => debugPrint = old);
      final http = FakeHttp((o) async => jsonResponse(401, {'message': 'Unauthenticated'}));
      final s = _app(http);
      await s.loadBuildings();
      await s.signIn((c) => s.auth.login(c, 'dhruvi', _password, buildingId: '1003'), username: 'dhruvi');
      final all = logs.join('\n');
      expect(all, contains('401'));
      expect(all, allOf(isNot(contains(_mobile)), isNot(contains(_user)), isNot(contains(_password)), isNot(contains('test.infrasure-tech.com')), isNot(contains('Bearer'))));
      s.dispose();
    });
  });

  testWidgets('Settings: a real sign-in without a financial year says "Not set", not the demo\'s', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final data = _loginData(more: {'context': {'building_id': '1003'}});
    final s = _app(_server(), session: Session.fromLogin(data));
    await tester.pumpWidget(CommunityApp(state: s));
    s.endSplash();
    await settle(tester);
    await goTo(tester, Paths.settings);
    // The sub line keeps its last words together with a no-break space.
    final notSet = find.byWidgetPredicate((w) => w is Text && (w.data ?? '').replaceAll('\u00A0', ' ') == 'Not set');
    expect((notSet.evaluate().length, find.text('2025–26').evaluate().length), (1, 0));
    await _close(tester);
  });

  group('sign-in screen', () {
    testWidgets('Building sits above the username; several buildings: none chosen, Sign in asks for one', (tester) async {
      final s = await _loginScreen(tester, _app(_server()));
      expect(tester.getTopLeft(find.text('Building')).dy, lessThan(tester.getTopLeft(find.text('Username or email')).dy));
      expect(find.text('Select your building'), findsOneWidget);
      await _type(tester);
      await tester.tap(find.text('Sign in'));
      await settle(tester);
      expect((s.loginErr, s.session, find.text('Select your building').evaluate().length), (AppState.pickBuilding, null, 2)); // the field and the message
      await _close(tester);
    });

    testWidgets('the sheet lists the buildings by name, with the number for a twin; choosing one fills the field and clears the message', (tester) async {
      final mem = MemoryStore();
      final s = await _loginScreen(tester, _app(_server(), mem: mem));
      await tester.tap(find.text('Sign in'));
      await settle(tester);
      expect(s.loginErr, AppState.pickBuilding);
      await tester.tap(find.text('Select your building').first);
      await settle(tester);
      for (final label in ['abc · Building 5', 'abc · Building 6', 'digambar 3', 'Digambar Society', 'GreenVelly']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Closed one'), findsNothing);
      expect(find.text('Search buildings'), findsNothing, reason: '5 buildings: no search');
      await tester.tap(find.text('abc · Building 6'));
      await settle(tester);
      expect((s.building?.id, s.loginErr, find.text('abc · Building 6').evaluate().length), ('1002', null, 1));
      expect(mem.values['building.1004'], '1002');
      await _close(tester);
    });

    testWidgets('more than 8 buildings: the sheet has a search box that narrows the list', (tester) async {
      final nine = [for (var i = 1; i <= 9; i++) _row('$i', '1', number: '$i', name: 'Tower ${String.fromCharCode(64 + i)}')];
      await _loginScreen(tester, _app(_server(buildings: nine)));
      await tester.tap(find.text('Select your building'));
      await settle(tester);
      expect(find.text('Tower A'), findsOneWidget);
      expect(find.text('Search buildings'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'tower c');
      await settle(tester);
      expect((find.text('Tower C').evaluate().length, find.text('Tower A').evaluate().length), (1, 0));
      await tester.enterText(find.byType(TextField).last, 'nothing');
      await settle(tester);
      expect(find.textContaining('No building matches'), findsOneWidget);
      await back(tester); // a sheet left open would keep the next test's sheet from opening
      await _close(tester);
    });

    testWidgets('exactly 8 buildings: no search box', (tester) async {
      final eight = [for (var i = 1; i <= 8; i++) _row('$i', '1', number: '$i', name: 'Tower ${String.fromCharCode(64 + i)}')];
      await _loginScreen(tester, _app(_server(buildings: eight)));
      await tester.tap(find.text('Select your building'));
      await settle(tester);
      expect(find.text('Search buildings'), findsNothing);
      await back(tester);
      await _close(tester);
    });

    testWidgets('one building is chosen already', (tester) async {
      final s = await _loginScreen(tester, _app(_server(buildings: [_row('1', '1', number: '1', name: 'Only tower')])));
      expect((s.building?.name, find.text('Only tower').evaluate().length, find.text('Select your building').evaluate().length), ('Only tower', 1, 0));
      await _close(tester);
    });

    testWidgets('loading, a failure with Retry, and an empty list each show in the field', (tester) async {
      final flaky = _Flaky();
      await _loginScreen(tester, _app(_server(), buildings: MockBuildingRepository(delay: const Duration(seconds: 3))));
      expect(find.text('Loading buildings…'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('Loading buildings…'), findsNothing);
      await _close(tester);

      final f = await _loginScreen(tester, _app(_server(), buildings: flaky));
      expect((find.text('Check your internet and try again').evaluate().length, find.text('Retry').evaluate().length), (1, 1));
      flaky.down = false;
      await tester.tap(find.text('Retry'));
      await settle(tester);
      expect((f.building?.name, find.text('Retry').evaluate().length), ('Only one', 0));
      await _close(tester);

      flaky.list = const [];
      await _loginScreen(tester, _app(_server(), buildings: flaky));
      expect((find.text('No buildings found for this society').evaluate().length, find.text('Retry').evaluate().length), (1, 1));
      await _close(tester);
    });

    testWidgets('OTP, Forgot password and Google / Microsoft say "Coming soon" with the real server', (tester) async {
      final s = _app(_server(buildings: [_row('1', '1', number: '1', name: 'Only')]), settings: _AllMethods());
      await _loginScreen(tester, s);
      for (final label in ['Use OTP instead', 'Google', 'Microsoft']) {
        s.toastMsg = '';
        await tester.tap(find.text(label));
        await settle(tester);
        expect(s.toastMsg, contains('Coming soon'), reason: label);
        expect(where(tester), Paths.login);
      }
      s.toastMsg = '';
      await tester.tap(find.textContaining('Forgot', findRichText: true));
      await settle(tester);
      expect(s.toastMsg, contains('Coming soon'));
      expect(where(tester), Paths.login);
      await _close(tester);
    });

    testWidgets('signing in lands on Home with the real name, lot and building; Profile and Settings show the real data; Sign out returns to Login', (tester) async {
      final mem = MemoryStore();
      // The Profile tab asks the society's server for its own answer (not the sign-in's).
      final profile = FakeRepo(() => parseMyProfile({
        'status': true,
        'data': {
          'account': {'name': 'Dhruvi Shah', 'username': 'dhruvi', 'email': 'dhruvi@example.com', 'mobile': 9876543210},
          'owner': {'OwnerName': 'Dhruvi Shah', 'ResidenceType': 'Owner', 'LotNumber': 'B-1204', 'BuildingName': 'abc'},
        },
      }));
      final s = await _loginScreen(tester, _app(_server(), mem: mem, profile: profile));
      await tester.tap(find.text('Select your building'));
      await settle(tester);
      await tester.tap(find.text('abc · Building 5'));
      await settle(tester);
      await _type(tester);
      await tester.tap(find.text('Sign in'));
      await settle(tester);
      await settle(tester);
      expect((at(s), where(tester)), ('home', Paths.home));
      expect(find.text('Dhruvi Shah'), findsOneWidget); // the greeting is the account's name, once the profile has it
      expect(find.text('Dhruvi S. Shah'), findsNothing);
      expect(find.text('abc · 2026-27'), findsOneWidget); // the building and the year
      expect(find.text('Aditi'), findsNothing);

      await goTo(tester, Paths.profile);
      await settle(tester);
      for (final t in ['Dhruvi Shah', 'Owner · B-1204', 'abc', 'dhruvi', 'dhruvi@example.com', '9876543210']) {
        expect(find.text(t), findsWidgets, reason: t);
      }
      expect(find.text('Aditi Rao'), findsNothing);

      await goTo(tester, Paths.settings);
      expect(find.text('2026-27'), findsOneWidget);

      await tester.ensureVisible(find.text('Sign out'));
      await tester.tap(find.text('Sign out'));
      await settle(tester);
      expect(find.textContaining('Sign out of'), findsOneWidget); // asked first
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect((where(tester), s.session == null), (Paths.settings, false)); // Cancel changes nothing
      await tester.tap(find.text('Sign out'));
      await settle(tester);
      await tester.tap(find.widgetWithText(PrimaryBtn, 'Sign out'));
      await settle(tester);
      await settle(tester);
      expect((where(tester), s.session), (Paths.login, null));
      expect(mem.values.keys.where((k) => k.startsWith('session.')), isEmpty);
      await _close(tester);
    });
  });
}
