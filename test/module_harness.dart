import 'dart:async';

import 'package:community_app/app/app.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/app/routes.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/maintenance.dart';
import 'package:community_app/tenant/module_data.dart';
import 'package:community_app/tenant/my_approvals.dart';
import 'package:community_app/tenant/my_bookings.dart';
import 'package:community_app/tenant/my_committee.dart';
import 'package:community_app/tenant/my_tenants.dart';
import 'package:community_app/tenant/my_profile.dart';
import 'package:community_app/tenant/permissions.dart';
import 'package:community_app/tenant/settings.dart';
import 'package:community_app/tenant/store.dart';
import 'package:community_app/tenant/tenants.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'nav.dart';

// What the module screens' tests share: a signed-in resident of a real-shaped server, a fake repository per module, and
// the app opened on Home or on a module's path.
const userToken = 'user-token-secret', mobileToken = 'mobile-token-secret';
const c1004 = ClientConfig(clientId: '1004', regNo: '1004', name: 'Infracore Technologies (Dhruvi)', baseUrl: 'https://test.infrasure-tech.com', projectId: '3', mobileToken: mobileToken);

SessionContext testContext() => const SessionContext(userId: '7', username: 'dhruvi', buildingId: '1003', buildingName: 'Test Tower', ownerName: 'Dhruvi S. Shah', lotNumber: 'B-1204', financialYearId: '12', financialYearLabel: '2026-27');
Session testSession() => Session(accessToken: userToken, expiresAt: DateTime(2100), context: testContext());

/// A module's answers, scripted: what to give, whether to fail, and when to answer.
class FakeRepo<T> implements ModuleRepository<T> {
  FakeRepo(this.answer);
  T Function() answer;
  Object? failWith;
  int asked = 0;
  Completer<void>? gate;
  @override
  bool ready = true;
  @override
  Future<T> fetch(ClientConfig c, SessionContext x) async {
    asked++;
    await gate?.future;
    if (failWith != null) throw failWith!;
    return answer();
  }
}

/// The app, signed in to a real-shaped society. Each module's fake goes in its own named argument.
AppState makeState({
  Set<AppModule>? on,
  Future<bool> Function(Uri)? openLink,
  Future<void> Function(String)? share,
  ModuleRepository<Committee>? committee,
  ModuleRepository<MyTenants>? tenants,
  BookingsRepository? bookings,
  ApprovalsRepository? approvals,
  MaintenanceRepository? maintenance,
  ModuleRepository<MyProfile>? profile,
}) =>
    AppState(
      tenants: MockTenantRepository(delay: Duration.zero, clients: const [c1004]),
      settingsRepo: MockClientSettingsRepository(delay: Duration.zero),
      auth: HttpAuthRepository(adapter: FakeHttp((o) async => jsonResponse(404, {})), deviceName: () async => 'Pixel'),
      permissionRepo: FixedPermissions(on),
      committeeRepo: committee,
      tenantsRepo: tenants,
      bookingsRepo: bookings,
      approvalsRepo: approvals,
      maintenanceRepo: maintenance,
      profileRepo: profile,
      openLink: openLink,
      share: share,
      bio: NoBio(),
      clients: ClientStore(MemoryStore()),
      client: c1004,
      session: testSession(),
    );

/// Opens the app on Home, or pushes [path] over it.
Future<void> pumpApp(WidgetTester tester, AppState s, {String path = Paths.home}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(CommunityApp(state: s));
  s.endSplash();
  await settle(tester);
  if (path != Paths.home) await pushTo(tester, path);
}

Future<void> closeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
}

Finder t(String text) => find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().replaceAll('\u00A0', ' ') == text);
Finder has(String text) => find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().replaceAll('\u00A0', ' ').contains(text));
