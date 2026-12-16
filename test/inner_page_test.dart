import 'package:community_app/app/app.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/app/routes.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/settings.dart';
import 'package:community_app/tenant/tenants.dart';
import 'package:community_app/widgets/box.dart';
import 'package:community_app/widgets/controls.dart';
import 'package:community_app/widgets/mesh_background.dart';
import 'package:community_app/widgets/pressable.dart';
import 'package:community_app/widgets/tab_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'nav.dart';
import 'tracking.dart';

const _society = ClientConfig(clientId: '7007', regNo: '7007', name: 'Zephyr Court Residents', baseUrl: 'https://test.infrasure-tech.com', projectId: '3');

/// A 360x800 phone with a 30dp status bar, on [path].
Future<AppState> _open(WidgetTester tester, String path) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = tester.view.viewPadding = const FakeViewPadding(top: 90);
  addTearDown(tester.view.reset);
  final s = AppState(
    tenants: MockTenantRepository(delay: Duration.zero, clients: const [_society]),
    settingsRepo: MockClientSettingsRepository(delay: Duration.zero),
    auth: MockAuthRepository(delay: Duration.zero),
    client: _society,
    session: MockAuthRepository.sessionFor(_society, 'demo'),
  );
  await tester.pumpWidget(CommunityApp(state: s));
  s.endSplash();
  await settle(tester);
  await goTo(tester, path);
  return s;
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  setUpAll(loadAppFont);

  testWidgets('inner screens: a round Back 8 under the status bar; the large title folds into a small one on scroll', (tester) async {
    final h = tester.ensureSemantics();
    await _open(tester, Paths.maintenance);
    final glass = tester.getRect(find.descendant(of: find.byKey(const Key('back')), matching: find.byType(Glass)));
    expect(glass, const Rect.fromLTWH(20, 38, 40, 40));
    expect(find.bySemanticsLabel('Back'), findsOneWidget);
    expect(find.text('Back'), findsNothing);
    // The large title is first in the tree, the small one in the header second.
    double opacity(int i) => tester.widget<Opacity>(find.ancestor(of: find.text('Maintenance').at(i), matching: find.byType(Opacity)).first).opacity;
    expect((opacity(0), opacity(1)), (1, 0));
    expect(find.byType(BackdropFilter).evaluate().where((e) => e.size!.width == 360 && e.size!.height == 86), isEmpty); // no band at rest
    await tester.drag(find.text('Bills'), const Offset(0, -200));
    await settle(tester);
    expect((opacity(0), opacity(1)), (0, 1));
    expect(find.byType(BackdropFilter).evaluate().where((e) => e.size!.width == 360 && e.size!.height == 86), hasLength(1)); // the header's blur
    expect(tester.getRect(find.descendant(of: find.byKey(const Key('back')), matching: find.byType(Glass))), glass);
    h.dispose();
    await _close(tester);
  });

  testWidgets('Maintenance: the total on top, Pay stays at the bottom while scrolling, "All paid" once nothing is due', (tester) async {
    final s = await _open(tester, Paths.maintenance);
    expect(find.text('TOTAL DUE'), findsOneWidget);
    expect(find.text('Due on 5 Aug'), findsOneWidget);
    final pay = find.widgetWithText(PrimaryBtn, 'Pay ₹4,250 securely');
    final at = tester.getRect(pay);
    expect((at.bottom, at.height), (788, 58));
    await tester.drag(find.text('Bills'), const Offset(0, -600));
    await settle(tester);
    expect(tester.getRect(pay), at);
    // Scrolled to the end, the last method is above the button, not under it.
    expect(tester.getRect(find.text('UPI')).bottom, lessThan(at.top));
    s.paid = true;
    s.setMethod('card');
    await settle(tester);
    expect(tester.widget<PrimaryBtn>(find.byType(PrimaryBtn)).disabled, isTrue);
    expect(find.text('All paid'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _close(tester);
  });

  testWidgets('edge to edge: the background reaches the bottom; what floats or scrolls there keeps above the navigation bar and the keyboard', (tester) async {
    await _open(tester, Paths.home);
    tester.view.padding = tester.view.viewPadding = const FakeViewPadding(top: 90, bottom: 72); // a 24dp gesture bar
    await settle(tester);
    expect(tester.getRect(find.byType(MeshBackground)), const Rect.fromLTWH(0, 0, 360, 800));
    expect(tester.getRect(find.byType(GlassTabBar)).bottom, 800 - 24 - 14);
    expect(find.byKey(const Key('nav-fade')), findsNothing);
    tester.view.padding = tester.view.viewPadding = const FakeViewPadding(top: 90, bottom: 144); // three buttons, 48dp
    await settle(tester);
    expect(tester.getRect(find.byKey(const Key('nav-fade'))), const Rect.fromLTWH(0, 800 - 60, 360, 60));
    tester.view.padding = tester.view.viewPadding = const FakeViewPadding(top: 90, bottom: 72);
    await settle(tester);
    await goTo(tester, Paths.maintenance);
    expect(tester.getRect(find.byType(MeshBackground)).bottom, 800);
    expect(tester.getRect(find.byType(PrimaryBtn)).bottom, 800 - 24 - 12);
    // The keyboard (300dp): the content ends at its top, with no gap for the bar it covers.
    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    tester.view.padding = const FakeViewPadding(top: 90);
    await settle(tester);
    expect(tester.getRect(find.byType(PrimaryBtn)).bottom, 800 - 300 - 12);
    expect(tester.takeException(), isNull);
    await _close(tester);
  });

  testWidgets('tab screens run under the status bar; a blur shows there only once scrolled', (tester) async {
    await _open(tester, Paths.home);
    Iterable<Element> blur() => find.byType(BackdropFilter).evaluate().where((e) => e.size!.width == 360 && e.size!.height == 38);
    for (final path in [Paths.home, Paths.community, Paths.profile, Paths.settings]) {
      await goTo(tester, path);
      final page = find.byType(Scrollable).hitTestable(at: Alignment.center).first;
      expect(tester.getRect(page).top, 0, reason: path);
      expect(blur(), isEmpty, reason: path);
      await tester.drag(page, const Offset(0, -200));
      await settle(tester);
      expect(blur(), isNotEmpty, reason: path);
      // While the page scrolls or the tabs slide the blur is off (the tint stays, and the cards show the frost); it is
      // back once all is still.
      bool live() => blur().every((e) => (e.widget as BackdropFilter).enabled);
      bool glassLive() => find.descendant(of: find.byType(PageView), matching: find.byType(BackdropFilter)).evaluate().any((e) => (e.widget as BackdropFilter).enabled);
      expect(live(), isTrue, reason: path);
      for (final way in const [Offset(40, 0), Offset(0, 40)]) {
        final finger = await tester.startGesture(const Offset(180, 400));
        await finger.moveBy(way);
        await finger.moveBy(way);
        await tester.pump();
        expect(glassLive(), isFalse, reason: '$path $way');
        await finger.moveBy(-way * 2);
        await finger.up();
        await settle(tester);
        if (blur().isEmpty) await tester.drag(page, const Offset(0, -200));
        await settle(tester);
        expect(live(), isTrue, reason: '$path $way');
        expect(glassLive(), isTrue, reason: '$path $way');
      }
      await tester.drag(page, const Offset(0, 600));
      await settle(tester);
      expect(blur(), isEmpty, reason: path);
    }
    expect(tester.takeException(), isNull);
    await _close(tester);
  });

  testWidgets('a tap is felt: a click on buttons, a light bump on cards, nothing where there is nothing to tap', (tester) async {
    final felt = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Column(children: [
        Pressable(onTap: () {}, child: const Text('card')),
        Pressable(onTap: () {}, haptic: Haptic.click, child: const Text('button')),
        const Pressable(child: Text('still')),
      ]),
    ));
    for (final t in ['card', 'button', 'still']) {
      await tester.tap(find.text(t));
      await tester.pumpAndSettle();
    }
    expect(felt, ['HapticFeedbackType.lightImpact', 'HapticFeedbackType.selectionClick']);
  });
}
