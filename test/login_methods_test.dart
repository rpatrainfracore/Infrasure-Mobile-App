import 'package:community_app/app/app.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/biometrics.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/settings.dart';
import 'package:community_app/tenant/store.dart';
import 'package:community_app/tenant/tenants.dart';
import 'package:community_app/widgets/controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'demo_societies.dart';
import 'nav.dart';
import 'tracking.dart';

/// A settings server that answers what the test says, or fails.
class _Server implements ClientSettingsRepository {
  _Server(this.answer);
  ClientSettings? answer;
  bool down = false;
  int calls = 0;

  @override
  Future<ClientSettings> fetch(String clientId) async {
    calls++;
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

final _green = demoClients[1];

AppState _state(_Server server, {ClientSettings? settings, MemoryStore? mem}) => AppState(
      tenants: MockTenantRepository(delay: Duration.zero, clients: demoClients),
      settingsRepo: server,
      auth: MockAuthRepository(delay: Duration.zero),
      bio: _NoBio(),
      clients: ClientStore(mem ?? MemoryStore()),
      client: _green,
      settings: settings,
    );

/// The sign-in screen of a society whose server says [on].
Future<AppState> _login(WidgetTester tester, List<AuthMethod> on) async {
  final s = _state(_Server(ClientSettings(authMethods: on)));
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

  // Every combination of the four methods.
  for (var mask = 0; mask < 16; mask++) {
    final on = [for (final m in AuthMethod.values) if (mask & (1 << m.index) != 0) m];
    testWidgets('sign-in screen with ${on.isEmpty ? 'nothing allowed' : on.map((m) => m.name).join(' + ')}', (tester) async {
      await _login(tester, on);
      // Nothing allowed counts as password only: nobody is locked out.
      final eff = on.isEmpty ? [AuthMethod.password] : on;
      final (pw, otp, google, microsoft) = (eff.contains(AuthMethod.password), eff.contains(AuthMethod.otp), eff.contains(AuthMethod.google), eff.contains(AuthMethod.microsoft));
      final sso = google || microsoft;
      final otpOnly = otp && !pw && !sso;

      expect(find.text('Sign in'), pw ? findsOneWidget : findsNothing, reason: 'password form');
      expect(find.textContaining('Forgot', findRichText: true), pw ? findsOneWidget : findsNothing);
      expect(find.text('Use OTP instead'), otp && pw ? findsOneWidget : findsNothing);
      expect(find.text('Sign in with OTP'), otp && !pw && sso ? findsOneWidget : findsNothing);
      // Just OTP: its form is the screen (no Back, a way to change society).
      expect(find.text('Send OTP'), otpOnly ? findsOneWidget : findsNothing);
      expect(find.byType(BackBtn), findsNothing);
      expect(find.text('Not your society? Change', findRichText: true), findsOneWidget);
      expect(find.textContaining('Google'), google ? findsOneWidget : findsNothing);
      expect(find.textContaining('Microsoft'), microsoft ? findsOneWidget : findsNothing);
      expect(find.text('or continue with'), sso && (pw || otp) ? findsOneWidget : findsNothing);
      // SSO alone: full-width buttons that say what they do.
      expect(find.text('Continue with Google'), google && !pw && !otp ? findsOneWidget : findsNothing);
      expect(find.text('Continue with Microsoft'), microsoft && !pw && !otp ? findsOneWidget : findsNothing);
      await _close(tester);
    });
  }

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
      expect([for (final m in AuthMethod.values) s.settings!.allows(m)], [false, true, true, false]);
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
      expect([for (final m in AuthMethod.values) s.settings!.allows(m)], [false, true, false, false]);
      s.dispose();
    });
  });
}
