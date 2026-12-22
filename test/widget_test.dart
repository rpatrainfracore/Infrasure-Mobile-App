import 'package:community_app/app/app.dart';
import 'package:community_app/core/styles.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/app/routes.dart';
import 'package:community_app/screens/register_community_screen.dart';
import 'package:community_app/widgets/app_icon.dart';
import 'package:community_app/payments/card.dart';
import 'package:community_app/payments/gateway.dart';
import 'package:community_app/payments/upi.dart';
import 'package:community_app/screens/pay_sheets.dart';
import 'package:community_app/core/network/client_api_client.dart';
import 'package:community_app/core/network/erp_api_client.dart';
import 'package:community_app/tenant/logo_cache.dart';
import 'package:community_app/widgets/bits.dart';
import 'package:community_app/widgets/controls.dart';
import 'package:community_app/screens/upi_sheet.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/biometrics.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/settings.dart';
import 'package:community_app/tenant/store.dart';
import 'package:community_app/tenant/tenants.dart';
import 'package:community_app/theme/brand.dart';
import 'package:community_app/theme/palette.dart';
import 'package:community_app/widgets/tab_bar.dart';

import 'demo_societies.dart';
import 'nav.dart';
import 'tracking.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

String? check(String id, String v) => allFields.firstWhere((f) => f.id == id).chk!(v);

void main() {
  setUpAll(() async {
    installDemoServers();
    // The real font: the test font's square glyphs would measure every text wrong.
    final font = FontLoader('Plus Jakarta Sans');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      font.addFont(Future.value(ByteData.sublistView(File('assets/fonts/PlusJakartaSans-$w.ttf').readAsBytesSync())));
    }
    await font.load();
  });

  test('mask() matches the HTML', () {
    expect(maskContact('abhi@mail.com'), 'ab***@mail.com');
    expect(maskContact('a@x.io'), 'a***@x.io');
    expect(maskContact('username'), 'your registered contact');
  });

  test('register community validators', () {
    expect(check('kMob', '+91 98200-11234'), isNull);
    expect(check('kMob', '12345'), isNotNull);
    expect(check('kAlt', ''), isNull);
    expect(check('aPin', '380015'), isNull);
    expect(check('aPin', '38001'), isNotNull);
    expect(check('kMail', 'a@b.co'), isNull);
    expect(check('kMail', 'a@b.c'), isNotNull);
    expect(check('cUnits', '0'), isNotNull);
    expect(check('cUnits', '120'), isNull);
  });

  test('dark logo filter: navy turns white, orange stays', () {
    final m = BrandPalette(defaultPrimary, defaultAccent).logoOnDark;
    List<int> apply(List<int> c) => [for (var r = 0; r < 3; r++) (m[r * 5] * c[0] + m[r * 5 + 1] * c[1] + m[r * 5 + 2] * c[2] + m[r * 5 + 4]).round().clamp(0, 255)];
    expect(apply([0x22, 0x34, 0x4B]), [255, 255, 255]);
    expect(apply([0xD3, 0x54, 0x00]), [0xD3, 0x54, 0x00]);
  });

  testWidgets('logo colours: Infrasure gives navy and orange, a tile logo its own colour; every palette reads', (tester) async {
    Future<List<int>> seeds(String asset) => tester
        .runAsync(() async {
          final codec = await ui.instantiateImageCodec(File(asset).readAsBytesSync());
          final img = (await codec.getNextFrame()).image;
          final px = await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
          return logoSeeds(px!.buffer.asUint8List());
        })
        .then((v) => v!);
    expect(await seeds(infrasure.logoAsset), [0xFF22344B, 0xFFD35400]);

    // Marks on a clear background get the dark-mode filter; a logo with its own background (an app-icon tile) does not.
    Future<bool> solid(String asset) => tester
        .runAsync(() async {
          final img = (await (await ui.instantiateImageCodec(File(asset).readAsBytesSync())).getNextFrame()).image;
          return solidLogo((await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!.buffer.asUint8List());
        })
        .then((v) => v!);
    expect(await solid(infrasure.logoAsset), isFalse);
    final tile = Uint8List(64 * 64 * 4);
    for (var i = 0; i < tile.length; i += 4) {
      tile.setAll(i, [0x65, 0x33, 0x4E, 0xFF]); // Dhruvi's maroon, opaque
    }
    expect(solidLogo(tile), isTrue);
    for (var i = 3; i < tile.length * 3 ~/ 10; i += 4) {
      tile[i] = 0; // 30% see-through: a mark, not a tile
    }
    expect(solidLogo(tile), isFalse);
    // Before its pixels are read, a downloaded logo is shown as it is on dark; a bundled one gets the filter.
    expect(BrandController().isSolid(const BrandConfig(name: 'D', logoAsset: 'assets/branding/logo_twotone.png', logoFile: '/logos/1004_x.png')), isTrue);
    expect(BrandController().isSolid(infrasure), isFalse);
    // A tile logo (an app-icon square with a white mark, like 1004's): its colour is the tile's, not the greys of
    // the mark's soft edges.
    const w = 64;
    final icon = Uint8List(w * w * 4);
    for (var y = 0; y < w; y++) {
      final d = (y - 32).abs(); // a white bar across the tile, with a 3px soft edge of blends
      final t = d < 8 ? 1.0 : (d < 11 ? (11 - d) / 4 : 0.0);
      int mix(int c) => (c + (255 - c) * t).round();
      for (var x = 0; x < w; x++) {
        icon.setAll((y * w + x) * 4, [mix(0x1F), mix(0x6B), mix(0x2E), 0xFF]);
      }
    }
    expect(logoSeeds(icon, width: w), [0xFF1F6B2E]);
    expect(solidLogo(icon), isTrue);

    final palettes = <String, BrandPalette>{
      // Infrasure, and logos like the ones societies have served: green and gold, teal and coral, a maroon tile.
      'Infrasure': BrandPalette(defaultPrimary, defaultAccent),
      'green & gold': BrandPalette(const Color(0xFF1E5B3A), const Color(0xFFE3A21A)),
      'teal & coral': BrandPalette(const Color(0xFF0B4F6C), const Color(0xFFE85D4A)),
      'maroon tile': BrandPalette(const Color(0xFF66334E), accentFor(const Color(0xFF66334E))),
      'green tile': BrandPalette(const Color(0xFF1F6B2E), accentFor(const Color(0xFF1F6B2E))),
      // Hard cases: a near-white primary (what Dhruvi's logo gave before), a grey one, a pale accent.
      'near-white primary': BrandPalette(const Color(0xFFEEE9EC), const Color(0xFF66334E)),
      'grey primary': BrandPalette(const Color(0xFF777777), const Color(0xFFF2D35E)),
    };
    for (final MapEntry(key: name, value: p) in palettes.entries) {
      for (final c in [p.light, p.dark]) {
        final why = '$name ${c.dark ? 'dark' : 'light'}';
        void aa(Color fg, Color bg, String what, [double min = 4.5]) => expect(contrast(fg, bg), greaterThanOrEqualTo(min), reason: '$why: $what');
        aa(c.ink, c.base, 'body text');
        aa(c.sub, c.base, 'secondary text');
        aa(c.primaryInk, c.base, 'eyebrows, active tab');
        aa(c.accentInk, c.base, 'links');
        aa(c.accentInk, c.accentSoft, 'due pill');
        aa(c.ok, c.okSoft, 'paid pill');
        aa(c.danger, c.base, 'errors');
        aa(c.placeholder, c.dark ? c.base : c.shine, 'hints');
        aa(c.onPrimary, c.btnTop, 'button top');
        aa(c.onPrimary, c.btnBottom, 'button bottom');
        aa(c.dueInk, c.dueTop, 'due card');
        aa(c.avatarInk, c.avatarBottom, 'avatar');
        aa(c.heroInk, c.heroBottom, 'profile avatar');
        aa(c.accent, c.base, 'badge, focus', 3);
        aa(c.muted, c.base, 'icons, an empty radio', 3);
        // Selected / ON controls (WCAG 1.4.11: 3:1 for their parts, 4.5:1 for their text).
        final tint = Color.alphaBlend(c.controlTint, c.base);
        aa(c.control, c.base, 'chosen radio, ON switch, chosen card / chip edge', 3);
        aa(c.control, c.controlOff, 'ON against OFF switch track', 3);
        aa(c.onControl, c.control, 'radio check, switch thumb', 3);
        aa(c.controlInk, tint, 'chosen chip / option text');
        aa(c.accentInk, Color.alphaBlend(c.accentSoft, c.base), 'a Love reaction that is on');
        aa(c.controlInk, c.base, 'chosen option text on the sheet');
        expect(HSLColor.fromColor(c.control).saturation, greaterThan(.15), reason: '$why: the control colour is the brand\'s, not grey');
      }
    }
  });

  test('OTP resend timer counts down from 30', () {
    final f = OtpFlow()..startTimer();
    expect(f.left, 30);
    f.dispose();
  });

  testWidgets('app starts on the registration screen after the splash', (tester) async {
    await tester.pumpWidget(const CommunityApp());
    // The splash timer waits for the first rasterized frame, which a test never reports; end it directly.
    AppScope.of(tester.element(find.byType(Navigator).first)).endSplash();
    await tester.pump(const Duration(milliseconds: 2500));
    expect(find.textContaining('Let’s find your'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Enter your registration number'), findsOneWidget);
  });

  testWidgets('tabs swipe, tap and keep their scroll; a screen over them goes back to the tab, Back goes tab -> Home -> exit', (tester) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      calls.add(c.method);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(const CommunityApp());
    final s = AppScope.of(tester.element(find.byType(Navigator).first))
      ..endSplash()
      ..client = demoClients[0]
      ..session = Session(accessToken: 'a', refreshToken: 'r', expiresAt: DateTime(2100))
      ..notifyListeners();
    await settle(tester);
    expect(where(tester), Paths.home);
    PageController pager() => tester.widget<PageView>(find.byType(PageView)).controller!;
    s.scrolls['home']!.jumpTo(120); // must survive the trip to Settings and back
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await settle(tester);
    expect((where(tester), pager().page), (Paths.community, 1.0));

    await tester.tap(find.descendant(of: find.byType(GlassTabBar), matching: find.byType(AppIcon)).at(3));
    await settle(tester);
    expect((where(tester), pager().page), (Paths.settings, 3.0));

    await pushTo(tester, Paths.maintenance);
    await back(tester);
    expect((where(tester), pager().page), (Paths.settings, 3.0));
    await back(tester);
    expect((where(tester), pager().page, s.scrolls['home']!.offset), (Paths.home, 0.0, 120.0));
    expect(calls, isNot(contains('SystemNavigator.pop')));
    await back(tester);
    expect(calls, contains('SystemNavigator.pop'));
  });

  group('registration number', () {
    test('digits only, $regMinLen to $regMaxLen long', () {
      expect(regNoError(''), 'Enter your registration number');
      expect(regNoError('123'), 'Registration number must be 4–5 digits');
      expect(regNoError('123456'), 'Registration number must be 4–5 digits');
      expect(regNoError('48a10'), isNotNull);
      expect(regNoError('4821'), isNull);
      expect(regNoError('48210'), isNull);
    });
  });

  test('client settings: sign-in methods per society, password only for an unknown one', () async {
    final r = MockClientSettingsRepository(delay: Duration.zero);
    ClientConfig society(String id) => ClientConfig(clientId: id, regNo: '1234', name: id, baseUrl: 'https://$id.infrasure-tech.com');
    expect((await r.fetch(society('lakeview'))).authMethods, [AuthMethod.password, AuthMethod.google]);
    expect((await r.fetch(society('nobody'))).authMethods, [AuthMethod.password]);
    final back = ClientSettings.tryParse((await r.fetch(society('greenmeadows'))).encode())!;
    expect(back.authMethods, [AuthMethod.password, AuthMethod.otp]);
    expect(back.params['otpLength'], 6);
  });

  group('society lookup', () {
    const ok = ClientConfig(clientId: 'x', regNo: '1111', name: 'X', baseUrl: 'https://x.infracore-tech.com', projectId: '3');
    TenantRepository repo(List<ClientConfig> cs) => MockTenantRepository(delay: Duration.zero, clients: cs);
    Future<TenantError?> err(TenantRepository r, String n) async {
      try {
        await connectClient(r, n);
        return null;
      } on TenantException catch (e) {
        return e.error;
      }
    }

    test('found, not found, inactive', () async {
      final r = MockTenantRepository(delay: Duration.zero, clients: demoClients);
      expect((await connectClient(r, '51375')).name, 'Green Meadows Society');
      expect(await err(r, '99999'), TenantError.notFound);
      expect(await err(r, '39127'), TenantError.inactive);
    });

    test('a server off the allowed https domains is refused', () async {
      for (final url in ['http://x.infracore-tech.com', 'https://infracore-tech.com.evil.com', 'https://evilinfracore-tech.com', 'https://user@x.infracore-tech.com', 'https://x.infracore-tech.com:8443', 'x.infracore-tech.com', 'https://x.infrasure.in']) {
        final bad = ClientConfig(clientId: 'x', regNo: '1111', name: 'X', baseUrl: url, projectId: '3');
        expect(await err(repo([bad]), '1111'), TenantError.unsafe, reason: url);
      }
      expect((await connectClient(repo([ok]), '1111')).name, 'X');
      expect(isAllowedBaseUrl('https://infracore-tech.com/v1'), isTrue);
      expect(isAllowedBaseUrl(centralBaseUrl), isTrue);
      for (final url in ['https://test.infrasure-tech.com', 'https://infrasure-tech.com', 'https://a.b.infracore-tech.com/x']) {
        expect(isAllowedBaseUrl(url), isTrue, reason: url);
      }
      for (final url in ['http://test.infrasure-tech.com', 'https://infrasure-tech.com.evil.com', 'https://evilinfrasure-tech.com', 'https://infrasure-tech.co']) {
        expect(isAllowedBaseUrl(url), isFalse, reason: url);
      }
    });

    test('saved society that no longer passes the check is dropped', () {
      expect(ClientConfig.tryParse(ok.encode())!.clientId, 'x');
      expect(ClientConfig.tryParse(const ClientConfig(clientId: 'x', regNo: '1111', name: 'X', baseUrl: 'https://evil.com').encode()), isNull);
      expect(ClientConfig.tryParse('{not json'), isNull);
    });
  });

  group('central ERP', () {
    // The ERP's real GET /api/mobile-app/client answer for 1004 (tokens replaced).
    Map<String, Object?> sample({Map<String, Object?> data = const {}}) => {
          'status': true,
          'message': 'Client fetched successfully',
          'data': {
            'id': 10,
            'client_id': '1004',
            'project_id': '3',
            'project_name': 'Infrasure',
            'client_name': 'Infracore Technologies (Dhruvi)',
            'logo_url': 'https://erp.infracore-tech.com/api/mobile-app/client/logo?clientId=1004&token=erp-token',
            'logo_path': 'storage/logoupload/W9FUU8qJVTkDok4oS23VMnUvKCXhAlzrKPO0T2Kt.png',
            'client_url': 'https://test.infrasure-tech.com',
            'billing_cycle': 'yearly',
            'purchase_date': '2026-10-12',
            'amc_due_date': '2027-10-12',
            'amc_status': 'Current',
            'isActive': 1,
            'status': 'Active',
            'isVerified': 1,
            'verification_status': 'Verified',
            'contact_person': 'Vedant Shukla',
            'contact_email': null,
            'contact_phone': null,
            'mobile_token_generated': true,
            'mobile_token': 'client-mobile-token',
            'token_type': 'Bearer',
            ...data,
          },
        };
    ClientConfig fromSample(Map<String, Object?> data) => ClientConfig.fromErp((sample(data: data)['data']! as Map).cast(), regNo: '1004');
    (HttpTenantRepository, _FakeHttp) erp(Future<ResponseBody> Function(RequestOptions o) answer) {
      final http = _FakeHttp(answer);
      return (HttpTenantRepository(ErpApiClient(baseUrl: 'https://erp.infracore-tech.com', token: 'erp-token', adapter: http)), http);
    }

    Future<TenantError?> err(TenantRepository r, String n) async {
      try {
        await connectClient(r, n);
        return null;
      } on TenantException catch (e) {
        return e.error;
      }
    }

    test('GET /client maps to the society, with the ERP token on the call', () async {
      final (r, http) = erp((o) async => _json(200, sample()));
      final c = await connectClient(r, '1004');
      expect(
        (c.clientId, c.regNo, c.name, c.baseUrl, c.projectName, c.logoUrl, c.logoPath, c.isActive, c.status, c.isVerified, c.amcStatus, c.amcDueDate),
        (
          '1004',
          '1004',
          'Infracore Technologies (Dhruvi)',
          'https://test.infrasure-tech.com',
          'Infrasure',
          'https://erp.infracore-tech.com/api/mobile-app/client/logo?clientId=1004&token=erp-token',
          'storage/logoupload/W9FUU8qJVTkDok4oS23VMnUvKCXhAlzrKPO0T2Kt.png',
          true,
          'Active',
          true,
          'Current',
          '2027-10-12',
        ),
      );
      final o = http.seen.single;
      expect((o.uri.toString(), o.method, o.headers['Authorization']), ('https://erp.infracore-tech.com/api/mobile-app/client?clientId=1004', 'GET', 'Bearer erp-token'));
      // The saved society holds no token: not the ERP's (inside logo_url), not the society's mobile_token.
      expect(c.encode(), allOf(isNot(contains('erp-token')), isNot(contains('client-mobile-token'))));
      expect(ClientConfig.tryParse(c.encode())!.amcDueDate, '2027-10-12');
      expect(ClientConfig.tryParse(c.encode())!.logoUrl, isNull);
    });

    test('only this app\'s ERP project (3 = Infrasure) is served: any other or no project is "not found", checked before anything else', () async {
      expect(fromSample({}).projectId, '3');
      expect(ClientConfig.tryParse(fromSample({}).encode())!.projectId, '3');
      expect(fromSample({'project_id': 3}).projectId, '3'); // a number from the ERP reads the same
      Future<TenantError?> withProject(Object? id, {Map<String, Object?> more = const {}}) async {
        final (r, _) = erp((o) async => _json(200, sample(data: {'project_id': id, ...more})));
        return err(r, '1004');
      }

      expect(await withProject('3'), isNull);
      expect(await withProject(3), isNull);
      for (final other in ['1', '0', '', null, '33', ' 3x']) {
        expect(await withProject(other), TenantError.notFound, reason: '$other');
      }
      // Trackify's client on an allowed domain is still not ours; and an inactive one of another project does not say so.
      expect(await withProject('1', more: {'client_url': 'https://x.infracore-tech.com'}), TenantError.notFound);
      expect(await withProject('1', more: {'isActive': 0, 'status': 'Inactive'}), TenantError.notFound);
      expect(await withProject('3', more: {'isActive': 0, 'status': 'Inactive'}), TenantError.inactive);
      // Another project can be set for a build (PROJECT_ID).
      final (r, _) = erp((o) async => _json(200, sample(data: {'project_id': '1'})));
      expect((await connectClient(r, '1004', projectId: '1')).projectId, '1');
    });

    test('null, missing and number fields never crash; the old snake_case flags still read', () {
      final c = ClientConfig.fromErp({'client_id': 1004, 'client_name': 'D', 'client_url': null, 'isActive': '1', 'is_verified': 1, 'contact_email': null, 'mobile_token': ''}, regNo: '1004');
      expect((c.clientId, c.baseUrl, c.projectName, c.logoUrl, c.isActive, c.isVerified, c.status, c.amcDueDate), ('1004', '', null, null, true, true, '', null));
      expect(parseClientResponse(null, '1004'), isNull);
      expect(parseClientResponse({'status': true, 'data': null}, '1004'), isNull);
      expect(parseClientResponse({'status': true, 'data': {'client_name': 'no id'}}, '1004'), isNull);
      expect(parseClientResponse('\n${jsonEncode(sample())}', '1004')!.name, 'Infracore Technologies (Dhruvi)'); // the ERP's body starts with a newline
    });

    test('not found, inactive, unverified, offline, app token refused, server off the allowed domains', () async {
      final cases = <(Future<ResponseBody> Function(RequestOptions), TenantError)>[
        ((o) async => _json(200, {'status': false, 'message': 'Client not found', 'data': null}), TenantError.notFound),
        ((o) async => _json(404, {'status': false, 'message': 'Client not found', 'data': null}), TenantError.notFound),
        ((o) async => _json(200, sample(data: {'isActive': 0})), TenantError.inactive),
        ((o) async => _json(200, sample(data: {'status': 'Inactive'})), TenantError.inactive),
        ((o) async => _json(200, sample(data: {'isVerified': 0})), TenantError.unverified),
        ((o) async => _json(401, {'message': 'Unauthenticated'}), TenantError.update),
        ((o) async => _json(500, {}), TenantError.network),
        ((o) async => throw DioException(requestOptions: o, type: DioExceptionType.connectionTimeout), TenantError.network),
        ((o) async => throw DioException(requestOptions: o, type: DioExceptionType.connectionError), TenantError.network),
        ((o) async => _json(200, sample(data: {'client_url': 'https://evil.example.com'})), TenantError.unsafe),
        ((o) async => _json(200, sample(data: {'client_url': 'http://dhruvi.infrasure-tech.com'})), TenantError.unsafe),
      ];
      for (final (answer, want) in cases) {
        expect(await err(erp(answer).$1, '1004'), want, reason: want.name);
      }
      expect(TenantError.update.message, 'App needs an update');
      expect(TenantError.unverified.message, 'This society isn’t verified yet.');
    });

    testWidgets('logo: downloaded once per logo_path, Infrasure\'s on any failure, cleared on leaving', (tester) async {
      await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('logos');
        addTearDown(() => dir.delete(recursive: true));
        final png = File('assets/branding/app_icon.png').readAsBytesSync();
        var downloads = 0;
        Object answer = png;
        final cache = LogoCache(dir: () async => dir, download: (url) async {
          downloads++;
          if (answer is Exception) throw answer;
          return answer as Uint8List;
        });
        final c = await (erp((o) async => _json(200, sample())).$1).lookup('1004');

        final first = (await cache.attach(c!)).logoFile!;
        expect(first.replaceAll(r'\', '/'), endsWith('logos/1004_${fnv1a('storage/logoupload/W9FUU8qJVTkDok4oS23VMnUvKCXhAlzrKPO0T2Kt.png')}.png'));
        expect((await cache.attach(c)).logoFile, first);
        expect(downloads, 1);
        expect(c.withLogoFile(first).brand.logo, isA<FileImage>());

        // A new logo_path: downloaded again, the old file goes.
        final next = fromSample({'logo_path': 'storage/logoupload/v2.png'});
        final second = (await cache.attach(next)).logoFile!;
        expect((downloads, second != first, File(first).existsSync(), File(second).existsSync()), (2, true, false, true));

        // No URL, a failed download, not an image: no logo file, so Infrasure's logo.
        expect((await cache.attach(fromSample({'logo_url': ''}))).logoFile, isNull);
        expect((await cache.attach(fromSample({'logo_url': null}))).logoFile, isNull);
        expect((await cache.attach(fromSample({'logo_url': 'https://evil.example.com/logo.png?token=erp-token'}))).logoFile, isNull); // the token goes nowhere else
        expect(downloads, 2);
        final other = fromSample({'logo_path': 'storage/logoupload/v3.png'});
        answer = Exception('offline');
        expect((await cache.attach(other)).logoFile, isNull);
        answer = Uint8List.fromList(utf8.encode('<html>not found</html>'));
        expect((await cache.attach(other)).logoFile, isNull);
        expect(other.brand.logoKey, infrasure.logoAsset);

        await cache.clear('1004');
        expect(File(second).existsSync(), isFalse);
      });
    });

    test('a society\'s own server gets the resident\'s token, never the ERP\'s; a 401 refreshes once and retries', () async {
      final mem = MemoryStore(), store = ClientStore(mem);
      final c = ClientConfig(clientId: '1004', regNo: '1004', name: 'D', baseUrl: 'https://test.infrasure-tech.com', projectId: '3');
      await store.saveSession(c, Session(accessToken: 'old', refreshToken: 'r1', expiresAt: DateTime.now().add(const Duration(days: 1))));
      final sent = <String?>[];
      final http = _FakeHttp((o) async {
        sent.add(o.headers['Authorization'] as String?);
        return _json(o.headers['Authorization'] == 'Bearer new' ? 200 : 401, {'ok': true});
      });
      var refreshed = 0;
      final api = ClientApiClient(c, store, adapter: http, refresh: (s) async {
        refreshed++;
        return Session(accessToken: 'new', refreshToken: 'r2', expiresAt: DateTime.now().add(const Duration(days: 30)));
      });
      expect((await api.dio.get<Object?>('/dues')).statusCode, 200);
      expect(sent, ['Bearer old', 'Bearer new']);
      expect((refreshed, (await store.session(c))!.refreshToken), (1, 'r2'));
      expect(http.seen.every((o) => o.uri.host == 'test.infrasure-tech.com' && o.headers['Authorization'] != 'Bearer erp-token'), isTrue);
    });
  });

  group('client-wise sign in', () {
    final skyline = demoClients[0], green = demoClients[1];

    test('usernames belong to their own society and calls go to its server', () async {
      final a = MockAuthRepository(delay: Duration.zero);
      expect((await a.login(skyline, 'demo', 'demo123')).accessToken, contains('skyline'));
      expect(a.lastUrl, 'https://skyline.infracore-tech.com/auth/login');
      await expectLater(a.login(green, 'demo', 'demo123'), throwsA(isA<AuthException>().having((e) => e.error.message, 'message', 'Incorrect username or password')));
      expect((await a.login(green, 'demo', 'green123')).accessToken, contains('greenmeadows'));
      expect(a.lastUrl, 'https://greenmeadows.infracore-tech.com/auth/login');
    });

    test('connect, sign in, then change society forgets the tokens and goes back to Infrasure', () async {
      final mem = MemoryStore();
      final s = AppState(
        tenants: MockTenantRepository(delay: Duration.zero, clients: demoClients),
        settingsRepo: MockClientSettingsRepository(delay: Duration.zero),
        auth: MockAuthRepository(delay: Duration.zero),
        clients: ClientStore(mem),
      );
      expect(at(s), 'register');
      s.reg.text = '123';
      await s.connect();
      expect(s.regErr, 'Registration number must be 4–5 digits');
      s.reg.text = '99999';
      await s.connect();
      expect(s.regErr, 'We couldn’t find a society with this number');
      s.reg.text = '51375';
      await s.connect();
      expect((at(s), s.client?.name, s.brand.brand.name), ('login', 'Green Meadows Society', 'Green Meadows Society'));
      // Green Meadows' settings: password and OTP, no SSO.
      expect([for (final m in AuthMethod.values) s.settings!.allows(m)], [true, true, false, false]);
      expect(await s.signIn((c) => s.auth.login(c, 'demo', 'wrong')), AuthError.invalid);
      expect(await s.signIn((c) => s.auth.login(c, 'demo', 'green123')), isNull);
      expect(at(s), 'home');
      expect(mem.values.keys, containsAll(['client', 'session.greenmeadows', 'settings.greenmeadows']));

      // A restart with this storage opens Home; with only the society, Login.
      final (client, session, settings) = await ClientStore(mem).load();
      expect(settings!.allows(AuthMethod.google), isFalse);
      expect(at(AppState(client: client, session: session)), 'home');
      expect(at(AppState(client: client)), 'login');

      await s.leave();
      expect((at(s), s.client, s.session, s.brand.brand.name), ('register', null, null, 'Infrasure'));
      expect(mem.values, isEmpty);
      s.dispose();
    });

    test('an expired session is not restored', () async {
      final mem = MemoryStore();
      final store = ClientStore(mem);
      await store.saveClient(green);
      await store.saveSession(green, Session(accessToken: 'a', refreshToken: 'r', expiresAt: DateTime.now().subtract(const Duration(minutes: 1))));
      final (c, s, _) = await store.load();
      expect((c?.clientId, s), ('greenmeadows', null));
    });
  });

  group('layout', () {
    testWidgets('every screen fits a 360dp phone at 1.3x text, light and dark', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final skyline = demoClients[0];
      for (final dark in [false, true]) {
        tester.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
        final signedIn = Session(accessToken: 'a', refreshToken: 'r', expiresAt: DateTime(2100));
        // Each group of screens needs its own state: the router keeps the others out of reach.
        final groups = <(AppState, List<String>)>[
          (AppState(), [Paths.register, Paths.findCommunity, Paths.registerCommunity]),
          (AppState(client: skyline, settings: MockClientSettingsRepository.demo['skyline']), [Paths.login, Paths.otp, Paths.reset]), // every sign-in button, the most to fit
          (
            AppState(client: skyline, session: signedIn),
            [Paths.home, Paths.community, Paths.profile, Paths.settings, Paths.search, Paths.notifications, Paths.maintenance, Paths.password, Paths.post('p1')],
          ),
        ];
        for (final (s, paths) in groups) {
          await tester.pumpWidget(CommunityApp(state: s));
          s.endSplash();
          for (final id in paths) {
            await goTo(tester, id);
            expect(where(tester), id);
            expect(tester.takeException(), isNull, reason: '$id ${dark ? 'dark' : 'light'}');
            expect(squeezedTexts(tester), isEmpty, reason: '$id ${dark ? 'dark' : 'light'}: words would run together'); // display, titles, amounts, tab labels...
          }
          await tester.pumpWidget(const SizedBox());
        }
      }
    });
  });

  group('UPI', () {
    test('UPI ID validation, with a hint for a bare phone number', () {
      for (final ok in ['society@okaxis', 'name.surname-1_2@ybl', '9876543210@ybl', 'ab@paytm']) {
        expect(vpaError(ok), isNull, reason: ok);
      }
      expect(vpaError(''), 'Enter the UPI ID to pay to');
      expect(vpaError('9876543210'), 'Enter the UPI ID linked to this number, e.g. 9876543210@ybl');
      for (final bad in ['a@ybl', 'abc@1bl', 'abc@yb', 'abc', 'ab c@ybl', 'abc@@ybl', 'abc@ybl.com']) {
        expect(vpaError(bad), isNotNull, reason: bad);
      }
    });

    test('payment link: every value encoded, two decimals, INR, a fresh ref each time', () {
      final a = newTxnRef(), b = newTxnRef();
      expect(a == b, isFalse);
      expect(RegExp(r'^[A-Z0-9]{10,35}$').hasMatch(a), isTrue, reason: a);
      final uri = upiUri(pa: ' society@okaxis ', pn: 'Green & Co', amount: 4250, tn: 'Maintenance – October', tr: a);
      expect(uri, startsWith('upi://pay?pa=society%40okaxis&pn=Green%20%26%20Co&am=4250.00&cu=INR&tn=Maintenance%20%E2%80%93%20October&tr=$a'));
      final q = Uri.parse(uri).queryParameters;
      expect((q['pa'], q['pn'], q['am'], q['cu'], q['tn']), ('society@okaxis', 'Green & Co', '4250.00', 'INR', 'Maintenance – October'));
    });

    test('responses: any key case, success / pending / failure, cancel and junk', () {
      final ok = parseUpiResponse('txnId=AXI123&responseCode=00&Status=SUCCESS&txnRef=INF1&ApprovalRefNo=998877');
      expect((ok.status, ok.txnId, ok.responseCode, ok.approvalRef, ok.txnRef), (UpiStatus.success, 'AXI123', '00', '998877', 'INF1'));
      expect(parseUpiResponse('TXNID=X&STATUS=success&approvalRefNo=1').approvalRef, '1');
      expect(parseUpiResponse('status=Success').status, UpiStatus.success);
      expect(parseUpiResponse('Status=SUBMITTED').status, UpiStatus.pending);
      expect(parseUpiResponse('Status=PENDING').status, UpiStatus.pending);
      expect(parseUpiResponse('Status=FAILURE&responseCode=ZD').status, UpiStatus.failed);
      for (final none in [null, '', 'garbage', 'Status=', 'Status=%E0%A4%A&txnId=%']) {
        expect(parseUpiResponse(none).status, UpiStatus.failed, reason: '$none');
      }
    });

    test('a result marks October paid or pending; a failure changes nothing', () {
      final s = AppState();
      s.upiResult('PhonePe', 'INF1', parseUpiResponse('Status=FAILURE'));
      expect((s.paid, s.payPending, s.payRef), (false, false, null));
      s.upiResult('PhonePe', 'INF2', parseUpiResponse('Status=SUBMITTED'));
      expect((s.paid, s.payPending, s.payRef), (false, true, 'INF2'));
      s.upiResult('Google Pay', 'INF3', parseUpiResponse('Status=SUCCESS&ApprovalRefNo=55'));
      expect((s.paid, s.payPending, s.payRef, s.payVia, s.payBankRef), (true, false, 'INF3', 'Google Pay', '55'));
      s.dispose();
    });

    testWidgets('sheet: checks the UPI ID, lists apps, a cancel shows "not completed", a retry that succeeds pays', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400); // a phone, so the whole sheet is on screen
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final fake = _FakeUpi(['', 'Status=SUCCESS&txnId=T1&ApprovalRefNo=777']);
      final s = AppState();
      final pal = BrandPalette(defaultPrimary, defaultAccent);
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(fontFamily: 'Plus Jakarta Sans', extensions: [pal.light]),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showModalBottomSheet<void>(context: ctx, isScrollControlled: true, builder: (_) => UpiSheet(state: s, channel: fake)),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '9876543210');
      await tester.tap(find.text('Choose UPI app'));
      await tester.pump();
      expect(find.text('Enter the UPI ID linked to this number, e.g. 9876543210@ybl'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '9876543210@ybl');
      await tester.pumpAndSettle(); // the error line leaves and the sheet resizes
      await tester.tap(find.text('Choose UPI app'));
      await tester.pumpAndSettle();
      expect(find.text('PhonePe'), findsOneWidget);
      await tester.tap(find.text('PhonePe'));
      await tester.tap(find.text('PhonePe'), warnIfMissed: false); // a double tap starts one payment
      await tester.pumpAndSettle();
      expect(fake.uris.length, 1);
      expect(Uri.parse(fake.uris.single).queryParameters['pa'], '9876543210@ybl');
      expect(find.textContaining('Payment not'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(fake.uris.length, 2);
      expect(fake.uris[0].split('tr=').last == fake.uris[1].split('tr=').last, isFalse); // a new ref per attempt
      expect((s.paid, s.payVia, s.payBankRef), (true, 'PhonePe', '777'));
      expect(find.byType(UpiSheet), findsNothing);
      await tester.pump(const Duration(seconds: 2)); // the toast timer
      s.dispose();
    });
  });

  group('cards', () {
    test('Luhn, network, grouping', () {
      expect(luhnValid('4111 1111 1111 1111'), isTrue);
      expect(luhnValid('4000000000000002'), isTrue);
      expect(luhnValid('4111111111111112'), isFalse);
      expect(luhnValid(''), isFalse);
      expect([for (final n in ['4111111111111111', '5555555555554444', '2223000048410010', '378282246310005', '6521500000000000', '5085000000000000', '9000'])
        cardBrand(n)], [CardBrand.visa, CardBrand.mastercard, CardBrand.mastercard, CardBrand.amex, CardBrand.rupay, CardBrand.rupay, CardBrand.unknown]);
      expect(formatCardNumber('4111111111111111'), '4111 1111 1111 1111');
      expect(formatCardNumber('378282246310005'), '3782 822463 10005');
      expect(cardNumberError('378282246310005'), isNull);
      expect(cardNumberError('411111111111111'), 'Check the card number'); // 15 digits is not a Visa length
      expect(cardNumberError(''), 'Enter your card number');
    });

    test('expiry: this month is fine, last month and nonsense are not; CVV length by network', () {
      final now = DateTime(2026, 12, 10);
      expect(expiryError('12/26', now), isNull);
      expect(expiryError('01/27', now), isNull);
      expect(expiryError('11/26', now), 'This card has expired');
      expect(expiryError('13/27', now), 'Enter a real month (01–12)');
      expect(expiryError('1/27', now), 'Enter expiry as MM/YY');
      expect(expiryError('12/50', now), 'Check the expiry year');
      expect(cvvError('123', CardBrand.visa), isNull);
      expect(cvvError('123', CardBrand.amex), 'Enter the 4-digit CVV');
      expect(cvvError('12a', CardBrand.visa), isNotNull);
    });

    test('input formatters group as you type and keep the cursor', () {
      TextEditingValue type(TextInputFormatter f, String old, String now) =>
          f.formatEditUpdate(TextEditingValue(text: old, selection: TextSelection.collapsed(offset: old.length)), TextEditingValue(text: now, selection: TextSelection.collapsed(offset: now.length)));
      expect(type(CardNumberFormatter(), '4111 1111', '4111 11111').text, '4111 1111 1');
      expect(type(CardNumberFormatter(), '', '41111111111111111111111').text, '4111 1111 1111 1111 111'); // 19 at most
      expect(type(ExpiryFormatter(), '12', '122').text, '12/2');
      expect(type(ExpiryFormatter(), '12/', '12').text, '12'); // deleting the slash is allowed
    });
  });

  group('gateway (test mode)', () {
    PaymentRequest card(String n) => PaymentRequest(amount: 4250, note: 'x', card: CardDetails(number: n, name: 'A', expiry: '12/30', cvv: '123'));
    final g = MockPaymentGateway(delay: Duration.zero);
    test('test card succeeds after an OTP; the decline card, other cards and a cancel fail', () async {
      final ok = await g.pay(card('4111 1111 1111 1111'), _Bank(otp: '123456'));
      expect((ok.status, ok.via, ok.ref!.startsWith('pay_test_')), (PayStatus.success, 'Visa •• 1111', true));
      expect((await g.pay(card('4000000000000002'), _Bank(otp: '123456'))).reason, 'Your bank declined this card.');
      expect((await g.pay(card('5555555555554444'), _Bank(otp: '123456'))).reason, 'Test mode takes test cards only.');
      expect((await g.pay(card('4111111111111111'), _Bank())).reason, 'You cancelled the payment.');
      expect(card('4111111111111111').toString().contains('4111111111111111'), isFalse); // never printed
    });
    test('net banking follows the bank page', () async {
      PaymentRequest bank() => const PaymentRequest(amount: 4250, note: 'x', bank: Bank('HDFC', 'HDFC Bank'));
      expect((await g.pay(bank(), _Bank(page: true))).status, PayStatus.success);
      expect((await g.pay(bank(), _Bank(page: false))).reason, 'HDFC Bank could not complete the payment.');
      expect((await g.pay(bank(), _Bank())).reason, 'You cancelled the payment.');
    });
  });

  group('biometric unlock', () {
    final green = demoClients[1];
    Session demo() => MockAuthRepository.sessionFor(green, 'demo');
    tearDown(() {
      MockAuthRepository.deactivated.clear();
      MockAuthRepository.roles.clear();
      MockAuthRepository.store = null;
    });
    AppState app(MemoryStore mem, _FakeBio bio, {ClientConfig? client, Session? session, bool bioOn = false, Duration? lockAfter}) => AppState(
          tenants: MockTenantRepository(delay: Duration.zero, clients: demoClients),
          settingsRepo: MockClientSettingsRepository(delay: Duration.zero),
          auth: MockAuthRepository(delay: Duration.zero),
          clients: ClientStore(mem),
          bio: bio,
          lockAfter: lockAfter,
          client: client,
          session: session,
          bioOn: bioOn,
        );

    test('offered once after the first sign-in; on only after a check; a restart opens locked', () async {
      final mem = MemoryStore(), bio = _FakeBio();
      final s = app(mem, bio);
      s.reg.text = '51375';
      await s.connect();
      expect(await s.signIn((c) => s.auth.login(c, 'demo', 'green123'), username: 'demo'), isNull);
      await pumpEventQueue();
      expect((s.bioOffer, mem.values['user.greenmeadows']), (true, 'demo'));
      s.bioOffer = false;

      bio.next.add(BioOutcome.cancelled);
      expect(await s.enableBio(), isFalse);
      expect((s.bioOn, mem.values['bio.greenmeadows'], bio.keys.length), (false, null, 0));
      expect(await s.enableBio(), isTrue);
      expect((s.bioOn, mem.values['bio.greenmeadows'], bio.keys.join()), (true, 'on', 'greenmeadows'));

      // Asked before: a later sign-in does not ask again.
      final again = app(mem, bio, client: s.client);
      await again.signIn((c) => again.auth.login(c, 'demo', 'green123'));
      await pumpEventQueue();
      expect(again.bioOffer, isFalse);

      // A restart opens locked; a good fingerprint signs straight in, with the session renewed by the server.
      Future<AppState> restart() async {
        final (c, session, _) = await ClientStore(mem).load();
        return app(mem, bio, client: c, session: session, bioOn: await ClientStore(mem).bio(c!) == 'on');
      }

      final r = await restart();
      final before = r.session!.refreshToken;
      expect((r.locked, at(r)), (true, 'home'));
      await r.unlock();
      await pumpEventQueue(); // renewed in the background
      expect((r.locked, at(r), r.session!.refreshToken != before, mem.values['session.greenmeadows'] == r.session!.encode()), (false, 'home', true, true));
      expect(mem.values.values.any((v) => v.contains('green123')), isFalse); // the password is never kept

      // Sign out: tokens, the biometric setting and the society go; the old session no longer works on the server.
      final old = r.session!;
      await r.setHideRecentsOn(true);
      expect((r.hideRecents, mem.values['hide.greenmeadows']), (true, 'on'));
      await r.leave();
      expect((mem.values.length, bio.keys.length, r.bioOn, r.hideRecents, r.locked, at(r)), (0, 0, false, false, false, 'register')); // the Recents choice goes with the society
      await expectLater(MockAuthRepository(delay: Duration.zero).refresh(green, old), throwsA(isA<AuthException>()));
      for (final x in [s, again, r]) {
        x.dispose();
      }
    });

    test('a check not passed keeps the session behind the lock screen: try again or the phone PIN, never the password', () async {
      for (final (o, msg) in [(BioOutcome.cancelled, 'Not unlocked'), (BioOutcome.lockedOut, 'Too many tries'), (BioOutcome.lockedOutLong, 'locked'), (BioOutcome.unavailable, 'isn’t available')]) {
        final mem = MemoryStore(), bio = _FakeBio()..next.add(o);
        final session = demo();
        await ClientStore(mem).saveSession(green, session);
        final s = app(mem, bio, client: green, session: session, bioOn: true);
        await s.unlock();
        expect((s.locked, at(s), s.session, s.bioOn, mem.values.containsKey('session.greenmeadows')), (true, 'home', session, true, true));
        expect(s.lockMsg, contains(msg));
        // The phone's PIN screen: a cancel there too keeps the lock screen; a confirmed PIN opens Home.
        bio.next.add(BioOutcome.cancelled);
        await s.unlock(pin: true);
        expect((s.locked, bio.pins), (true, 1));
        await s.unlock(pin: true);
        await pumpEventQueue();
        expect((s.locked, at(s), s.lockMsg, bio.pins, bio.asked), (false, 'home', null, 2, 1));
        s.dispose();
      }
      // "Try again" with the fingerprint works the same.
      final bio = _FakeBio()..next.add(BioOutcome.cancelled);
      final s = app(MemoryStore(), bio, client: green, session: demo(), bioOn: true);
      await s.unlock();
      await s.unlock();
      expect((s.locked, at(s), bio.asked), (false, 'home', 2));
      s.dispose();
    });

    test('deactivated or role changed on the server: the fingerprint no longer signs in', () async {
      for (final change in [() => MockAuthRepository.deactivated.add('demo'), () => MockAuthRepository.roles['demo'] = 'committee']) {
        final mem = MemoryStore(), bio = _FakeBio();
        final s = app(mem, bio, client: green, session: demo(), bioOn: true);
        change();
        await s.unlock();
        await pumpEventQueue(); // the server's answer comes in the background
        expect((s.locked, at(s), s.session, bio.asked), (false, 'login', null, 1));
        expect(s.loginErr, contains('session has ended'));
        expect(await s.signIn((c) => s.auth.login(c, 'demo', 'green123')), MockAuthRepository.deactivated.isEmpty ? isNull : AuthError.invalid);
        MockAuthRepository.deactivated.clear();
        MockAuthRepository.roles.clear();
        s.dispose();
      }
    });

    test('an open session (no biometrics) is checked at start too; offline it carries on', () async {
      final s = app(MemoryStore(), _FakeBio(), client: green, session: demo());
      MockAuthRepository.deactivated.add('demo');
      await s.startup();
      await pumpEventQueue();
      expect((at(s), s.session), ('login', null));
      s.dispose();
      final off = AppState(auth: _OfflineAuth(), bio: _FakeBio(), client: green, session: demo(), clients: ClientStore(MemoryStore()), settingsRepo: MockClientSettingsRepository(delay: Duration.zero));
      expect(await off.checkSession(), isTrue);
      expect(at(off), 'home');
      off.dispose();
    });

    test('offline, a timeout or a server error: the fingerprint opens Home with the saved session, checked again later', () async {
      for (final error in [const AuthException(AuthError.network), TimeoutException('refresh'), StateError('500')]) {
        final mem = MemoryStore(), auth = _OfflineAuth(error);
        final session = demo();
        await ClientStore(mem).saveSession(green, session);
        final s = AppState(auth: auth, bio: _FakeBio(), client: green, session: session, bioOn: true, clients: ClientStore(mem), settingsRepo: MockClientSettingsRepository(delay: Duration.zero));
        await s.unlock();
        await pumpEventQueue();
        expect((s.locked, at(s), s.session, mem.values['session.greenmeadows'], auth.tries), (false, 'home', session, session.encode(), 1));
        s.dispose();
      }
    });

    testWidgets('back online, the background retry renews the session', (tester) async {
      final auth = _OfflineAuth();
      final s = AppState(auth: auth, bio: _FakeBio(), client: green, session: demo(), clients: ClientStore(MemoryStore()), settingsRepo: MockClientSettingsRepository(delay: Duration.zero));
      final before = s.session;
      await s.checkSession();
      auth.error = null;
      await tester.pump(AppState.retryAfter);
      await tester.pump();
      expect((auth.tries, s.session != before, at(s)), (2, true, 'home'));
      s.dispose();
    });

    test('the demo server keeps its records over an app restart: a live session renews, a signed-out or deactivated one does not', () async {
      final disk = MemoryStore();
      await MockAuthRepository.restore(disk);
      final server = MockAuthRepository(delay: Duration.zero);
      final live = await server.login(green, 'demo', 'green123'), out = await server.login(green, 'demo', 'green123');
      await server.logout(green, out);
      Future<void> restart() async {
        await MockAuthRepository.restore(MemoryStore()); // the app's memory is gone
        await MockAuthRepository.restore(disk);
      }

      await restart();
      final renewed = await MockAuthRepository(delay: Duration.zero).refresh(green, live);
      await expectLater(MockAuthRepository(delay: Duration.zero).refresh(green, out), throwsA(isA<AuthException>()));
      MockAuthRepository.deactivated.add('demo');
      await MockAuthRepository.save();
      await restart();
      await expectLater(MockAuthRepository(delay: Duration.zero).refresh(green, renewed), throwsA(isA<AuthException>()));
    });

    test('no offer on a phone without biometrics', () async {
      final s = app(MemoryStore(), _FakeBio(has: false), client: green);
      await s.signIn((c) => s.auth.login(c, 'demo', 'green123'));
      await pumpEventQueue();
      expect((s.bioOffer, s.bioAvailable), (false, false));
      s.dispose();
    });

    test('use password: session ends, username filled in, the setting stays', () async {
      final mem = MemoryStore(), bio = _FakeBio();
      final store = ClientStore(mem);
      final session = demo();
      await store.saveClient(green);
      await store.saveSession(green, session);
      await store.saveUser(green, 'demo');
      await store.saveBio(green, true);
      final s = app(mem, bio, client: green, session: session, bioOn: true);
      expect(s.locked, isTrue);
      await s.usePassword();
      expect((s.locked, at(s), s.session, s.loginId.text, s.bioOn), (false, 'login', null, 'demo', true));
      expect((mem.values.containsKey('session.greenmeadows'), mem.values['bio.greenmeadows']), (false, 'on'));
      s.dispose();
    });

    test('a new fingerprint / face on the phone turns it off and asks for the password', () async {
      final mem = MemoryStore(), bio = _FakeBio()..keys.add('greenmeadows');
      final s = app(mem, bio, client: green, session: demo(), bioOn: true);
      bio.isChanged = true;
      await s.unlock();
      expect((s.locked, at(s), s.bioOn, mem.values['bio.greenmeadows'], bio.keys.length, bio.asked), (false, 'login', false, 'off', 0, 0));
      expect(s.loginErr, contains('changed'));
      s.dispose();
    });

    test('Back while the fingerprint prompt is up, or just closed, keeps the lock screen; later it leaves the app', () async {
      final gate = Completer<BioOutcome>();
      final s = app(MemoryStore(), _GatedBio(gate.future), client: green, session: demo(), bioOn: true);
      expect(s.backLeavesLock, isTrue);
      final checking = s.unlock();
      await pumpEventQueue();
      expect(s.backLeavesLock, isFalse); // the prompt is up
      gate.complete(BioOutcome.cancelled); // Back closed it
      await checking;
      expect((s.locked, s.lockMsg != null, s.backLeavesLock), (true, true, false)); // the same Back must not leave
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      expect(s.backLeavesLock, isTrue);
      s.dispose();
    });

    test('locks again only after long enough in the background', () {
      final session = demo();
      final slow = app(MemoryStore(), _FakeBio(), client: green, session: session, bioOn: true, lockAfter: const Duration(hours: 1))..locked = false;
      final now = app(MemoryStore(), _FakeBio(), client: green, session: session, bioOn: true, lockAfter: Duration.zero)..locked = false;
      final off = app(MemoryStore(), _FakeBio(), client: green, session: session, lockAfter: Duration.zero);
      for (final x in [slow, now, off]) {
        for (final st in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
          x.lifecycle(st);
        }
      }
      expect([slow.locked, now.locked, off.locked], [false, true, false]);
      // Only a trip through the background counts (a prompt or the shade over the app is just "inactive").
      now.locked = false;
      now.lifecycle(AppLifecycleState.inactive);
      now.lifecycle(AppLifecycleState.resumed);
      expect(now.locked, isFalse);
      for (final x in [slow, now, off]) {
        x.dispose();
      }
    });

    testWidgets('lock screen: prompts after the splash, signs in, then Settings switches it off and on', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      for (final dark in [false, true]) {
        tester.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
        final bio = _FakeBio()..next.add(BioOutcome.cancelled);
        final s = app(MemoryStore(), bio, client: green, session: demo(), bioOn: true);
        await tester.pumpWidget(CommunityApp(state: s));
        expect(bio.asked, 0); // not under the splash
        s.endSplash();
        await _frames(tester);
        await _frames(tester);
        expect(bio.asked, 1);
        expect(tester.takeException(), isNull, reason: 'lock ${dark ? 'dark' : 'light'}');
        // Cancelled: still locked, with Try again and the phone PIN; the password only on its own link.
        expect((s.locked, at(s), where(tester)), (true, 'home', Paths.lock));
        expect(find.text('Try again'), findsOneWidget);
        expect(find.textContaining(RegExp(r'^Use phone.PIN$')), findsOneWidget);
        await tester.tap(find.text('Try again'));
        await _frames(tester);
        expect(bio.asked, 2);
        expect((s.locked, where(tester)), (false, Paths.home));
        expect(find.text('Unlock Infrasure'), findsNothing);

        await goTo(tester, Paths.settings);
        await _frames(tester);
        await tester.tap(find.text('Biometric login'));
        await _frames(tester);
        expect((s.bioOn, bio.keys.length), (false, 0));
        await tester.tap(find.text('Biometric login'));
        await _frames(tester);
        expect((s.bioOn, bio.keys.join(), bio.asked), (true, 'greenmeadows', 3));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 3));
      }
    });

    testWidgets('offer sheet after sign-in: Enable checks first; Not now saves no', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      for (final enable in [true, false]) {
        final mem = MemoryStore(), bio = _FakeBio();
        final s = app(mem, bio, client: green);
        await tester.pumpWidget(CommunityApp(state: s));
        s.endSplash();
        await _frames(tester);
        final signedIn = s.signIn((c) => s.auth.login(c, 'demo', 'green123'), username: 'demo'); // in the test's own clock
        await _frames(tester);
        expect(await signedIn, isNull);
        await _frames(tester); // the offer opens once the router has shown Home
        expect(find.textContaining('Enable fingerprint'), findsOneWidget);
        if (enable) {
          bio.next.add(BioOutcome.cancelled);
          await tester.tap(find.text('Enable'));
          await _frames(tester);
          expect(find.textContaining('Couldn’t confirm'), findsOneWidget);
          await tester.tap(find.text('Enable'));
        } else {
          await tester.tap(find.textContaining(RegExp(r'^Not.now$'))); // the link glues its last two words
        }
        await _frames(tester);
        expect(find.textContaining('Enable fingerprint'), findsNothing);
        expect((s.bioOn, mem.values['bio.greenmeadows']), (enable, enable ? 'on' : 'off'));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 3));
      }
    });

    testWidgets('"Hide app in Recents": off by default; the Settings switch saves it per society; the cover shows only when on; leaving resets it', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final mem = MemoryStore();
      final s = app(mem, _FakeBio(has: false), client: green, session: demo());
      expect((s.hideRecents, await ClientStore(mem).hideRecents(green)), (false, false));
      await tester.pumpWidget(CommunityApp(state: s));
      s.endSplash();
      await _frames(tester);
      final cover = find.byWidgetPredicate((w) => w is ColoredBox && w.color == s.brand.palette.light.splashTop);

      s.setAway(true); // Android only reports it when hiding is on, but the app must not cover itself either way
      await _frames(tester);
      expect(cover, findsNothing);
      s.setAway(false);

      await goTo(tester, Paths.settings);
      await _frames(tester);
      await tester.drag(find.text('Settings').first, const Offset(0, -600)); // the Security group is below the fold
      await _frames(tester);
      expect(find.textContaining('blank card'), findsOneWidget);
      await tester.tap(find.text('Hide app in Recents'));
      await _frames(tester);
      expect((s.hideRecents, mem.values['hide.greenmeadows']), (true, 'on'));
      s.setAway(true);
      await _frames(tester);
      expect(cover, findsOneWidget);
      s.setAway(false);
      await _frames(tester);

      // Another society starts off; the first one's choice is still saved.
      expect(await ClientStore(mem).hideRecents(green), isTrue);
      expect(await ClientStore(mem).hideRecents(demoClients.firstWhere((c) => c.clientId != green.clientId)), isFalse);

      await tester.tap(find.text('Hide app in Recents'));
      await _frames(tester);
      expect((s.hideRecents, mem.values['hide.greenmeadows']), (false, 'off'));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });
  });

  test('Recents: Android does nothing by default; hiding (secure window, no screenshot, cover receiver) is behind the switch', () {
    final a = File('android/app/src/main/kotlin/com/infrasure/community_app/MainActivity.kt').readAsStringSync();
    expect(a, contains('hideRecents(getSharedPreferences("launcher", MODE_PRIVATE).getBoolean("hide", false))')); // default off
    expect(RegExp(r'FLAG_SECURE|setRecentsScreenshotEnabled|registerReceiver').allMatches(a).length, 5); // all in hideRecents()
    expect(a, contains('if (on == hide) return'));
    expect(a, contains('if (!hide) return')); // away() does nothing unless hiding is on
  });

  test('home-screen icon: always Infrasure; old society entries kept with its icon and switched off at start', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final aliases = RegExp(r'<activity-alias[^>]*>').allMatches(manifest).map((m) => m[0]!).toList();
    expect(aliases.length, greaterThan(1)); // the old ones stay, so a phone that showed one never loses its icon
    for (final a in aliases) {
      expect(a, contains('android:icon="@mipmap/ic_launcher"'), reason: a);
      expect(a, contains('android:label="Infrasure"'), reason: a);
      expect(a, contains(a.contains('.LauncherInfrasure') ? 'android:enabled="true"' : 'android:enabled="false"'), reason: a);
    }
    expect(Directory('android/app/src/main/res').listSync(recursive: true).where((f) => RegExp(r'ic_launcher_(greenmeadows|lakeview|dhruvi|client1004)').hasMatch(f.path)), isEmpty);
    final activity = File('android/app/src/main/kotlin/com/infrasure/community_app/MainActivity.kt').readAsStringSync();
    expect(activity, contains('resetLauncher(inFront = true)')); // on every start
    expect(activity, isNot(contains('setLauncherIcon')));
  });

  test('native splash (Android 12+): no fixed icon, so the system draws the Infrasure launcher icon, on a neutral page', () {
    for (final f in ['values-v31', 'values-night-v31']) {
      final styles = File('android/app/src/main/res/$f/styles.xml').readAsStringSync();
      expect(styles, isNot(contains('windowSplashScreenAnimatedIcon')), reason: f);
      expect(styles, contains('<item name="android:windowSplashScreenBackground">@color/base</item>'), reason: f);
    }
  });

  testWidgets('a society\'s logo is only its ERP logo: refreshed on a new logo_path (and on resume), Infrasure\'s without one, all gone on leaving', (tester) async {
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('logos');
      addTearDown(() => dir.delete(recursive: true));
      final png = File('assets/branding/app_icon.png').readAsBytesSync();
      final erp = <ClientConfig>[];
      void serve(String? path) => erp
        ..clear()
        ..add(ClientConfig(clientId: '2001', regNo: '2001', name: 'Society 2001', baseUrl: 'https://test.infrasure-tech.com', projectId: '3', logoUrl: path == null ? null : 'https://erp.infracore-tech.com/api/mobile-app/client/logo?clientId=2001', logoPath: path));
      final mem = MemoryStore();
      final s = AppState(
        tenants: MockTenantRepository(delay: Duration.zero, clients: erp),
        settingsRepo: MockClientSettingsRepository(delay: Duration.zero),
        clients: ClientStore(mem),
        bio: _FakeBio(has: false),
        brand: BrandController(),
        logos: LogoCache(dir: () async => dir, download: (_) async => png),
      );
      List<String> files() => Directory('${dir.path}/logos').existsSync() ? Directory('${dir.path}/logos').listSync().map((f) => f.uri.pathSegments.last).toList() : const [];

      serve('storage/v1.png');
      s.reg.text = '2001';
      await s.connect();
      await Future<void>.delayed(Duration.zero);
      expect(s.client!.logoFile, endsWith('2001_${fnv1a('storage/v1.png')}.png'));
      expect(s.brand.brand.logoFile, s.client!.logoFile);

      // The ERP's logo changes: the next check downloads it, drops the old file, and the theme follows.
      serve('storage/v2.png');
      await s.recheckClient();
      expect(files(), ['2001_${fnv1a('storage/v2.png')}.png']);
      expect(s.brand.brand.logoKey, s.client!.logoFile);

      // Back from the background, the app checks again by itself.
      serve('storage/v3.png');
      s.lifecycle(AppLifecycleState.paused);
      s.lifecycle(AppLifecycleState.resumed);
      await s.recheckClient(); // the check the resume started
      expect(files(), ['2001_${fnv1a('storage/v3.png')}.png']);

      // No logo_url any more: Infrasure's logo.
      serve(null);
      await s.recheckClient();
      expect((s.client!.logoFile, s.brand.brand.logoKey), (null, infrasure.logoAsset));
      expect(files(), isEmpty); // the old file goes too

      // Leaving: the society, its logos, tokens and look all go; Infrasure again.
      serve('storage/v4.png');
      await s.recheckClient();
      await s.leave();
      expect((s.client, s.brand.brand.name), (null, infrasure.name));
      expect(files(), isEmpty);
      expect(mem.values.keys.where((k) => k.contains('2001')), isEmpty);
      expect(s.brand.brand.logoKey, infrasure.logoAsset);
      s.dispose();
    });
  });

  test('type: no text is tracked so tightly its words run together (ts() is in em, Txt in px)', () {
    // The rule is asserted where styles are made...
    expect(() => ts(21, ls: -.2), throwsAssertionError); // once -4.2px: "Acommunityislikeagarden"
    expect(() => ts(21, ls: minTracking), returnsNormally);
    expect(Txt.quote(const Color(0xFF000000)).letterSpacing! / 21, greaterThanOrEqualTo(minTracking));
    for (final t in [Txt.display, Txt.amount, Txt.title, Txt.body, Txt.sub, Txt.eyebrow, Txt.button, Txt.quote]) {
      final st = t(const Color(0xFF000000));
      expect((st.letterSpacing ?? 0) / st.fontSize!, greaterThanOrEqualTo(minTracking));
      expect(st.wordSpacing, isNull);
    }
    // ...and in the source: a literal em value below the floor, or px spacing that big on a text, is refused.
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final src = f.readAsStringSync();
      for (final m in RegExp(r'\bts\([^;]*?\bls:\s*(-?[\d.]+)').allMatches(src)) {
        expect(double.parse(m[1]!), greaterThanOrEqualTo(minTracking), reason: '${f.path}: ${m[0]}');
      }
      for (final m in RegExp(r'wordSpacing:\s*(-[\d.]+)').allMatches(src)) {
        fail('${f.path}: negative wordSpacing ${m[1]}');
      }
    }
  });

  test('no society is named in lib/: names come only from the ERP; resident demo data only in DemoResidentData', () {
    final files = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
    for (final f in files) {
      final src = f.readAsStringSync();
      for (final society in ['Skyline', 'Green Meadows', 'Lakeview', 'Sunrise', 'Dhruvi', 'Infracore Technologies', '48210', '51375', '60482', '39127']) {
        expect(src.contains(society), isFalse, reason: '${f.path} names "$society"');
      }
      if (f.path.replaceAll('\\', '/').endsWith('tenant/demo_resident.dart')) continue;
      for (final demo in ['Aditi', 'B-1204', 'Rohan', 'Amit Sharma', '4,250', '4250']) {
        expect(src.contains(demo), isFalse, reason: '${f.path} has resident demo data "$demo" outside DemoResidentData');
      }
    }
  });

  testWidgets('every screen wears the ERP society\'s name and logo; leaving turns it all back to Infrasure', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    const erp = ClientConfig(clientId: '7007', regNo: '7007', name: 'Zephyr Court Residents', baseUrl: 'https://test.infrasure-tech.com', projectId: '3');
    // Infrasure's logo colours already read, as on a phone: a test's clock never finishes reading an image.
    SharedPreferences.setMockInitialValues({'brand.seeds2.${infrasure.logoAsset}': '${defaultPrimary.toARGB32()},${defaultAccent.toARGB32()}', 'brand.solid2.${infrasure.logoAsset}': false});
    final brand = await BrandController.load();
    final s = AppState(
      tenants: MockTenantRepository(delay: Duration.zero, clients: const [erp]),
      settingsRepo: MockClientSettingsRepository(delay: Duration.zero),
      bio: _FakeBio(has: false),
      logos: LogoCache(dir: () async => throw const FileSystemException('no files in this test'), download: (_) async => Uint8List(0)),
      brand: brand..brand = erp.brand, // as main loads a saved society
      client: erp,
      auth: MockAuthRepository(delay: Duration.zero),
      session: MockAuthRepository.sessionFor(erp, 'demo'),
    );
    await tester.pumpWidget(CommunityApp(state: s));
    s.endSplash();
    await _frames(tester);
    String shown() => tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? t.textSpan?.toPlainText() ?? '').join('\n').replaceAll('\u00A0', ' ');

    for (final id in ['home', 'community', 'notifications', 'profile', 'settings', 'maintenance']) {
      await goTo(tester, id == 'home' ? Paths.home : '/$id');
      await _frames(tester);
      for (final other in ['Infrasure', 'Skyline', 'Green Meadows', 'Lakeview', 'Sunrise']) {
        expect(shown().contains(other), isFalse, reason: '$id shows "$other"');
      }
      if (id != 'maintenance') {
        expect(shown(), contains('Zephyr Court Residents'), reason: id);
      }
      if (['home', 'profile', 'settings'].contains(id)) expect(find.byType(BrandLogo), findsWidgets, reason: id);
    }
    expect(s.brand.brand.name, 'Zephyr Court Residents'); // the theme and logo follow this society

    s.recordPayment(via: 'UPI', ref: 'INF1');
    await _frames(tester);
    expect(find.text('Paid to Zephyr Court Residents'), findsOneWidget); // the receipt

    await s.leave();
    await _frames(tester);
    await tester.pump(const Duration(seconds: 2)); // the toast's timer
    expect((at(s), s.clientName, s.brand.brand.name), ('register', 'Infrasure', 'Infrasure'));
    expect(s.toastOn, isFalse); // the faded toast keeps its last text, unseen
    expect(shown().split('\n').where((l) => l.contains('Zephyr') && l != s.toastMsg), isEmpty);
  });

  Future<void> sheetHarness(WidgetTester tester, Widget sheet) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final pal = BrandPalette(defaultPrimary, defaultAccent);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Plus Jakarta Sans', extensions: [pal.light]),
      home: Scaffold(
        body: Builder(
          builder: (ctx) => TextButton(
            onPressed: () => showModalBottomSheet<void>(context: ctx, isScrollControlled: true, builder: (_) => sheet),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('password fields start hidden and the eye shows and hides them', (tester) async {
    final ctl = TextEditingController(text: 'secret');
    final pal = BrandPalette(defaultPrimary, defaultAccent);
    await tester.pumpWidget(MaterialApp(theme: ThemeData(extensions: [pal.light]), home: Scaffold(body: GlassField(controller: ctl, obscure: true))));
    bool hidden() => tester.widget<TextField>(find.byType(TextField)).obscureText;
    expect((hidden(), find.bySemanticsLabel('Show password').evaluate().length), (true, 1));
    await tester.tap(find.bySemanticsLabel('Show password'));
    await tester.pump();
    expect((hidden(), find.bySemanticsLabel('Hide password').evaluate().length), (false, 1));
    await tester.tap(find.bySemanticsLabel('Hide password'));
    await tester.pump();
    expect(hidden(), isTrue);
    await tester.tap(find.bySemanticsLabel('Show password'));
    await tester.pump();
    ctl.clear(); // signed in, or the society changed: hidden again
    await tester.pump();
    expect(hidden(), isTrue);
    ctl.dispose();
  });

  testWidgets('card sheet: a declined card can be retried with the test card and its OTP', (tester) async {
    final s = AppState(gateway: MockPaymentGateway(delay: const Duration(milliseconds: 50)));
    await sheetHarness(tester, CardSheet(state: s));
    expect(find.text('TEST MODE'), findsOneWidget);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '4000000000000002');
    await tester.enterText(fields.at(1), 'Aditi Rao');
    await tester.enterText(fields.at(2), '1230');
    await tester.enterText(fields.at(3), '123');
    await tester.pumpAndSettle();
    expect(find.text('VISA'), findsOneWidget);
    await tester.tap(find.text('Pay ₹4,250'));
    await tester.pumpAndSettle();
    expect(find.textContaining('declined this'), findsOneWidget);
    await tester.tap(find.textContaining('Use another'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '4111111111111111');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pay ₹4,250'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Verifying with'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '654321');
    await tester.tap(find.text('Verify and pay'));
    await tester.pumpAndSettle();
    expect((s.paid, s.payVia, s.payRef!.startsWith('pay_test_')), (true, 'Visa •• 1111', true));
    expect(find.byType(CardSheet), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    s.dispose();
  });

  testWidgets('net banking sheet: search, bank page failure, then success', (tester) async {
    final s = AppState(gateway: MockPaymentGateway(delay: const Duration(milliseconds: 50)));
    await sheetHarness(tester, BankSheet(state: s));
    expect(find.text('Kotak'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'idfc');
    await tester.pumpAndSettle();
    expect(find.text('IDFC FIRST Bank'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('HDFC'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Simulated bank page'), findsOneWidget);
    await tester.tap(find.text('Failure'));
    await tester.pumpAndSettle();
    expect(find.textContaining('could not complete'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Success'));
    await tester.pumpAndSettle();
    expect((s.paid, s.payVia), (true, 'HDFC Bank'));
    await tester.pump(const Duration(seconds: 2));
    s.dispose();
  });
}

/// A bank that answers the OTP page / bank page as told (null = closed).
class _Bank implements BankChallenge {
  _Bank({String? otp, this.page}) : _otp = otp; // ignore: prefer_initializing_formals
  @override
  Future<String?> otp(String via, double amount) async => _otp;
  @override
  Future<bool?> bankPage(Bank bank, double amount) async => page;
  final String? _otp;
  final bool? page;
}

/// Two UPI apps; each payment answers with the next canned response.
class _FakeUpi extends UpiChannel {
  _FakeUpi(this.responses);
  final List<String> responses;
  final uris = <String>[];
  @override
  Future<List<UpiApp>> apps() async => const [UpiApp('com.phonepe.app', 'PhonePe', null), UpiApp('com.google.android.apps.nbu.paisa.user', 'Google Pay', null)];
  @override
  Future<String?> pay(UpiApp app, String uri) async {
    uris.add(uri);
    final r = responses[uris.length - 1];
    await Future<void>.delayed(const Duration(milliseconds: 300)); // the UPI app is open meanwhile
    return r;
  }
}

/// The phone's fingerprint / face, scripted: answers from [next], else success.
class _FakeBio implements BiometricService {
  _FakeBio({this.has = true});
  final bool has;
  final next = <BioOutcome>[];
  final keys = <String>{};
  bool isChanged = false;
  int asked = 0;

  @override
  Future<bool> available() async => has;
  @override
  Future<BioOutcome> authenticate(String reason) async {
    asked++;
    return next.isEmpty ? BioOutcome.success : next.removeAt(0);
  }

  int pins = 0;
  @override
  Future<BioOutcome> devicePin(String reason) async {
    pins++;
    return next.isEmpty ? BioOutcome.success : next.removeAt(0);
  }

  @override
  Future<void> createKey(String id) async => keys.add(id);
  @override
  Future<bool> changed(String id) async => isChanged;
  @override
  Future<void> deleteKey(String id) async => keys.remove(id);
}

/// A phone whose fingerprint prompt answers when [answer] completes.
class _GatedBio extends _FakeBio {
  _GatedBio(this.answer);
  final Future<BioOutcome> answer;
  @override
  Future<BioOutcome> authenticate(String reason) {
    asked++;
    return answer;
  }
}

/// A server that cannot be reached (or fails with [error]); null [error]: back online.
class _OfflineAuth extends MockAuthRepository {
  _OfflineAuth([this.error = const AuthException(AuthError.network)]) : super(delay: Duration.zero);
  Object? error;
  int tries = 0;
  @override
  Future<Session> refresh(ClientConfig c, Session s) async {
    tries++;
    final e = error;
    if (e != null) throw e;
    return MockAuthRepository.sessionFor(c, 'demo');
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

/// A second of frames: a single long pump would only start the animations.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
