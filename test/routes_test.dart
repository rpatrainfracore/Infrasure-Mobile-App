import 'package:community_app/app/app.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/app/routes.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/biometrics.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/settings.dart';
import 'package:community_app/tenant/store.dart';
import 'package:community_app/tenant/tenants.dart';
import 'package:community_app/widgets/tab_bar.dart';
import 'dart:io';

import 'package:community_app/tenant/logo_cache.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'nav.dart';
import 'tracking.dart';

const _society = ClientConfig(clientId: '7007', regNo: '7007', name: 'Zephyr Court Residents', baseUrl: 'https://test.infrasure-tech.com', projectId: '3');

AppState _app({bool client = true, bool session = true, bool locked = false}) => AppState(
  tenants: MockTenantRepository(delay: Duration.zero, clients: const [_society]),
  settingsRepo: MockClientSettingsRepository(delay: Duration.zero),
  auth: MockAuthRepository(delay: Duration.zero),
  clients: ClientStore(MemoryStore()),
  logos: LogoCache(dir: () async => throw const FileSystemException('no files in this test'), download: (_) async => Uint8List(0)),
  bio: _NoBio(),
  client: client ? _society : null,
  session: client && session ? MockAuthRepository.sessionFor(_society, 'demo') : null,
  bioOn: locked,
);

Future<AppState> _open(WidgetTester tester, {AppState? state}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final s = state ?? _app();
  await tester.pumpWidget(CommunityApp(state: s));
  s.endSplash();
  await settle(tester);
  return s;
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  setUpAll(loadAppFont);

  final tabs = [Paths.home, Paths.community, Paths.profile, Paths.settings];
  final inner = [Paths.maintenance, Paths.notifications, Paths.search, Paths.post('p1'), Paths.password, Paths.linkedAccounts, Paths.financialYear];

  testWidgets('the tab bar is on the four tabs and on no other screen', (tester) async {
    await _open(tester);
    for (final p in tabs) {
      await goTo(tester, p);
      expect((where(tester), find.byType(GlassTabBar).evaluate().length), (p, 1), reason: p);
    }
    for (final p in inner) {
      await goTo(tester, p);
      expect(where(tester), p);
      expect(find.byType(GlassTabBar), findsNothing, reason: '$p shows the tab bar');
      expect(tester.takeException(), isNull, reason: p);
    }
    await _close(tester);
  });

  testWidgets('a screen opened from a tab leaves that tab as it was: highlighted, scrolled, and Back returns to it', (tester) async {
    final s = await _open(tester);
    for (final tab in [Paths.community, Paths.settings]) {
      await goTo(tester, tab);
      final key = tab == Paths.community ? 'community' : 'settings';
      s.scrolls[key]!.jumpTo(80);
      await pushTo(tester, Paths.maintenance);
      expect(find.byType(GlassTabBar), findsNothing);
      await tester.tap(find.byKey(const Key('back')));
      await settle(tester);
      expect((where(tester), s.scrolls[key]!.offset, find.byType(GlassTabBar).evaluate().length), (tab, 80.0, 1));
      expect(tester.widget<GlassTabBar>(find.byType(GlassTabBar)).active, key);
    }
    await _close(tester);
  });

  testWidgets('Android Back: a screen goes to the one below; a tab to Home; Home leaves the app', (tester) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      calls.add(c.method);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _open(tester);
    await goTo(tester, Paths.settings);
    await pushTo(tester, Paths.password);
    await back(tester);
    expect(where(tester), Paths.settings);
    await back(tester);
    expect(where(tester), Paths.home);
    expect(calls, isNot(contains('SystemNavigator.pop')));
    await back(tester);
    expect(calls, contains('SystemNavigator.pop'));
    await _close(tester);
  });

  testWidgets('a link straight to a screen has its tab under it: /community/post/:id, then Back is Community', (tester) async {
    await _open(tester);
    await goTo(tester, Paths.post('p1'));
    expect(find.text('Inter-block Cricket Final'), findsWidgets);
    expect(find.byType(GlassTabBar), findsNothing);
    await tester.tap(find.byKey(const Key('back')));
    await settle(tester);
    expect(where(tester), Paths.community);
    await goTo(tester, Paths.notifications);
    await back(tester);
    expect(where(tester), Paths.home);
    await _close(tester);
  });

  testWidgets('the bell opens Notifications from Home and from Community; Back returns to that tab', (tester) async {
    final h = tester.ensureSemantics();
    await _open(tester);
    for (final tab in [Paths.home, Paths.community]) {
      await goTo(tester, tab);
      await tester.tap(find.bySemanticsLabel(RegExp('^Notifications')));
      await settle(tester);
      expect(where(tester), Paths.notifications);
      expect(find.byType(GlassTabBar), findsNothing);
      await back(tester);
      expect((where(tester), tester.widget<GlassTabBar>(find.byType(GlassTabBar)).active), (tab, tab == Paths.home ? 'home' : 'community'));
    }
    await _close(tester);
    h.dispose();
  });

  group('who may be where', () {
    testWidgets('no society: Register (and its two screens); every other address goes there', (tester) async {
      await _open(tester, state: _app(client: false));
      expect(where(tester), Paths.register);
      for (final p in [Paths.home, Paths.maintenance, Paths.login, Paths.lock]) {
        await goTo(tester, p);
        expect(where(tester), Paths.register, reason: p);
      }
      await goTo(tester, Paths.findCommunity);
      expect(where(tester), Paths.findCommunity);
      await back(tester);
      expect(where(tester), Paths.register);
      await _close(tester);
    });

    testWidgets('a society and no session: Login (and OTP, reset); the app is out of reach', (tester) async {
      await _open(tester, state: _app(session: false));
      expect(where(tester), Paths.login);
      for (final p in [Paths.home, Paths.community, Paths.notifications, Paths.register]) {
        await goTo(tester, p);
        expect(where(tester), Paths.login, reason: p);
      }
      await goTo(tester, Paths.otp);
      expect(where(tester), Paths.otp);
      await back(tester);
      expect(where(tester), Paths.login);
      await _close(tester);
    });

    testWidgets('signed in: the sign-in screens go Home; signing in and signing out move the app by themselves', (tester) async {
      final s = await _open(tester);
      await goTo(tester, Paths.login);
      expect(where(tester), Paths.home);
      s.session = null; // signed out (the real thing is AppState.leave: it awaits files a test has none of)
      s.notifyListeners();
      await settle(tester);
      expect(where(tester), Paths.login);
      s.client = null;
      s.notifyListeners();
      await settle(tester);
      expect(where(tester), Paths.register);
      await _close(tester);
    });
  });

  group('lock', () {
    testWidgets('a phone locked at start opens on the lock screen, never on Home; unlocking goes Home', (tester) async {
      final s = _app(locked: true);
      expect(s.locked, isTrue);
      await tester.pumpWidget(CommunityApp(state: s));
      await settle(tester);
      expect(where(tester), Paths.lock);
      expect(find.byType(GlassTabBar), findsNothing);
      expect(find.text('Unlock to continue'), findsOneWidget);
      s.locked = false;
      s.notifyListeners();
      await settle(tester);
      expect(where(tester), Paths.home);
      await _close(tester);
    });

    testWidgets('locking again later goes over the open screen, and unlocking shows it as it was', (tester) async {
      final s = await _open(tester);
      await goTo(tester, Paths.settings);
      s.scrolls['settings']!.jumpTo(60);
      await pushTo(tester, Paths.password);
      s.locked = true;
      s.notifyListeners();
      await settle(tester);
      expect(where(tester), Paths.lock);
      s.locked = false;
      s.notifyListeners();
      await settle(tester);
      expect(where(tester), Paths.password);
      await back(tester);
      expect((where(tester), s.scrolls['settings']!.offset), (Paths.settings, 60.0));
      await _close(tester);
    });
  });
}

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
