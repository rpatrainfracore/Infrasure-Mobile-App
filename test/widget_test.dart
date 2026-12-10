import 'package:community_app/app/app.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/screens/register_community_screen.dart';
import 'package:community_app/widgets/app_icon.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/settings.dart';
import 'package:community_app/tenant/store.dart';
import 'package:community_app/tenant/tenants.dart';
import 'package:community_app/theme/brand.dart';
import 'package:community_app/theme/palette.dart';
import 'package:community_app/widgets/tab_bar.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

String? check(String id, String v) => allFields.firstWhere((f) => f.id == id).chk!(v);

void main() {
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

  testWidgets('logo colours: Infrasure gives navy and orange, demo logos their two colours; every palette reads', (tester) async {
    Future<List<int>> seeds(String asset) => tester
        .runAsync(() async {
          final codec = await ui.instantiateImageCodec(File(asset).readAsBytesSync());
          final img = (await codec.getNextFrame()).image;
          final px = await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
          return logoSeeds(px!.buffer.asUint8List());
        })
        .then((v) => v!);
    expect(await seeds(infrasure.logoAsset), [0xFF22344B, 0xFFD35400]);
    expect(await seeds('assets/branding/demo/green_meadows.png'), [0xFF1E5B3A, 0xFFE3A21A]);
    expect(await seeds('assets/branding/demo/lakeview.png'), [0xFF0B4F6C, 0xFFE85D4A]);

    for (final client in MockTenantRepository.demoClients) {
      final s = client.logoAsset == null ? const <int>[] : await seeds(client.logoAsset!);
      final p = BrandPalette(client.primary ?? Color(s[0]), client.accent ?? Color(s[1]));
      for (final c in [p.light, p.dark]) {
        final why = '${client.name} ${c.dark ? 'dark' : 'light'}';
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
        aa(c.muted, c.base, 'icons', 3);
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
    AppScope.of(tester.element(find.byType(Shell))).endSplash();
    await tester.pump(const Duration(milliseconds: 2500));
    expect(find.textContaining('Let’s find your'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Enter your registration number'), findsOneWidget);
  });

  testWidgets('tabs swipe, tap and keep their scroll; Back goes maintenance -> tab -> Home -> exit', (tester) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      calls.add(c.method);
      return null;
    });
    await tester.pumpWidget(const CommunityApp());
    final s = AppScope.of(tester.element(find.byType(Shell)))
      ..endSplash()
      ..show('home');
    Future<void> settle() async {
      await tester.pump(); // a new animation starts its clock on this frame
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await settle();
    }

    await settle();
    s.scrolls['home']!.jumpTo(120); // must survive the trip to Settings and back
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await settle();
    expect((s.current, s.pages.page), ('search', 1.0));

    await tester.tap(find.descendant(of: find.byType(GlassTabBar), matching: find.byType(AppIcon)).at(4));
    await settle();
    expect((s.current, s.pages.page), ('settings', 4.0));

    s.go('maintenance');
    await settle();
    await back();
    expect((s.current, s.pages.page), ('settings', 4.0));
    await back();
    expect((s.current, s.pages.page, s.scrolls['home']!.offset), ('home', 0.0, 120.0));
    expect(calls, isNot(contains('SystemNavigator.pop')));
    await back();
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
    expect((await r.fetch('lakeview')).authMethods, [AuthMethod.password, AuthMethod.google]);
    expect((await r.fetch('nobody')).authMethods, [AuthMethod.password]);
    final back = ClientSettings.tryParse((await r.fetch('greenmeadows')).encode())!;
    expect(back.authMethods, [AuthMethod.password, AuthMethod.otp]);
    expect(back.params['otpLength'], 6);
  });

  group('society lookup', () {
    const ok = ClientConfig(clientId: 'x', regNo: '1111', name: 'X', baseUrl: 'https://x.infracore-tech.com');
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
      final r = MockTenantRepository(delay: Duration.zero);
      expect((await connectClient(r, '51375')).name, 'Green Meadows Society');
      expect(await err(r, '99999'), TenantError.notFound);
      expect(await err(r, '39127'), TenantError.inactive);
    });

    test('a server off the allowed https domains is refused', () async {
      for (final url in ['http://x.infracore-tech.com', 'https://infracore-tech.com.evil.com', 'https://evilinfracore-tech.com', 'https://user@x.infracore-tech.com', 'https://x.infracore-tech.com:8443', 'x.infracore-tech.com', 'https://x.infrasure.in']) {
        final bad = ClientConfig(clientId: 'x', regNo: '1111', name: 'X', baseUrl: url);
        expect(await err(repo([bad]), '1111'), TenantError.unsafe, reason: url);
      }
      expect((await connectClient(repo([ok]), '1111')).name, 'X');
      expect(isAllowedBaseUrl('https://infracore-tech.com/v1'), isTrue);
      expect(isAllowedBaseUrl(centralBaseUrl), isTrue);
      expect(tenantLookupUrl, startsWith('$centralBaseUrl/'));
    });

    test('saved society that no longer passes the check is dropped', () {
      expect(ClientConfig.tryParse(ok.encode())!.clientId, 'x');
      expect(ClientConfig.tryParse(const ClientConfig(clientId: 'x', regNo: '1111', name: 'X', baseUrl: 'https://evil.com').encode()), isNull);
      expect(ClientConfig.tryParse('{not json'), isNull);
    });
  });

  group('client-wise sign in', () {
    final skyline = MockTenantRepository.demoClients[0], green = MockTenantRepository.demoClients[1];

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
        tenants: MockTenantRepository(delay: Duration.zero),
        settingsRepo: MockClientSettingsRepository(delay: Duration.zero),
        auth: MockAuthRepository(delay: Duration.zero),
        clients: ClientStore(mem),
      );
      expect(s.current, 'register');
      s.reg.text = '123';
      await s.connect();
      expect(s.regErr, 'Registration number must be 4–5 digits');
      s.reg.text = '99999';
      await s.connect();
      expect(s.regErr, 'We couldn’t find a society with this number');
      s.reg.text = '51375';
      await s.connect();
      expect((s.current, s.client?.name, s.brand.brand.name), ('login', 'Green Meadows Society', 'Green Meadows Society'));
      // Green Meadows' settings: password and OTP, no SSO.
      expect([for (final m in AuthMethod.values) s.settings!.allows(m)], [true, true, false, false]);
      expect(await s.signIn((c) => s.auth.login(c, 'demo', 'wrong')), AuthError.invalid);
      expect(await s.signIn((c) => s.auth.login(c, 'demo', 'green123')), isNull);
      expect(s.current, 'home');
      expect(mem.values.keys, containsAll(['client', 'session.greenmeadows', 'settings.greenmeadows']));

      // A restart with this storage opens Home; with only the society, Login.
      final (client, session, settings) = await ClientStore(mem).load();
      expect(settings!.allows(AuthMethod.google), isFalse);
      expect(AppState(client: client, session: session).current, 'home');
      expect(AppState(client: client).current, 'login');

      await s.leave();
      expect((s.current, s.client, s.session, s.brand.brand.name), ('register', null, null, 'Infrasure'));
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
    setUpAll(() async {
      // The real font: the test font's square glyphs would measure every text wrong.
      final font = FontLoader('Plus Jakarta Sans');
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
        font.addFont(Future.value(ByteData.sublistView(File('assets/fonts/PlusJakartaSans-$w.ttf').readAsBytesSync())));
      }
      await font.load();
    });

    testWidgets('every screen fits a 360dp phone at 1.3x text, light and dark', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final skyline = MockTenantRepository.demoClients[0];
      for (final dark in [false, true]) {
        tester.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
        final s = AppState(
          client: skyline,
          session: Session(accessToken: 'a', refreshToken: 'r', expiresAt: DateTime(2100)),
          settings: MockClientSettingsRepository.demo['skyline'], // every sign-in button, the most to fit
        );
        await tester.pumpWidget(CommunityApp(state: s));
        s.endSplash();
        for (final id in [...viewIds.where((v) => v != 'maintenance'), 'maintenance']) {
          id == 'maintenance' ? s.go(id) : s.show(id);
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(tester.takeException(), isNull, reason: '$id ${dark ? 'dark' : 'light'}');
        }
        await tester.pumpWidget(const SizedBox());
      }
    });
  });
}
