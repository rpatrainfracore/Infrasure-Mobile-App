import 'package:community_app/app/app.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/app/routes.dart';
import 'package:community_app/feed/feed.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/settings.dart';
import 'package:community_app/tenant/store.dart';
import 'package:community_app/tenant/tenants.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'nav.dart';
import 'tracking.dart';

const _c1004 = ClientConfig(clientId: '1004', regNo: '1004', name: 'Infracore Technologies (Dhruvi)', baseUrl: 'https://test.infrasure-tech.com', projectId: '3', mobileToken: 'mobile-token-secret');

void main() {
  setUpAll(loadAppFont);

  testWidgets('Community on a server whose feed paths are not agreed: "almost ready", not "Couldn’t load updates"', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = ClientStore(MemoryStore());
    final feed = HttpFeedRepository(store, refresh: (c, s) async => s);
    expect(feed.ready, isFalse);
    final s = AppState(
      tenants: MockTenantRepository(delay: Duration.zero, clients: const [_c1004]),
      settingsRepo: MockClientSettingsRepository(delay: Duration.zero),
      feedRepo: feed,
      auth: HttpAuthRepository(adapter: FakeHttp((o) async => jsonResponse(404, {})), deviceName: () async => 'Pixel'),
      bio: NoBio(),
      clients: store,
      client: _c1004,
      session: Session(accessToken: 'user-token-secret', expiresAt: DateTime(2100), context: const SessionContext(userId: '7', username: 'dhruvi', buildingId: '1003', buildingName: 'abc', ownerName: 'D', lotNumber: 'B-1', financialYearId: '12', financialYearLabel: '2026-27')),
    );
    await tester.pumpWidget(CommunityApp(state: s));
    s.endSplash();
    await settle(tester);
    await goTo(tester, Paths.community);
    await settle(tester);
    expect(find.text('Community is almost ready'), findsOneWidget);
    expect(find.textContaining('Couldn’t load updates'), findsNothing);
    expect(s.feed.error, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}
