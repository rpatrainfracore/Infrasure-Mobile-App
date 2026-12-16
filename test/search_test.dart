import 'package:community_app/app/app.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/app/routes.dart';
import 'package:community_app/feed/feed.dart';
import 'package:community_app/feed/feed_controller.dart';
import 'package:community_app/screens/feed_cards.dart';
import 'package:community_app/screens/notifications_screen.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/biometrics.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/settings.dart';
import 'package:community_app/tenant/store.dart';
import 'package:community_app/tenant/tenants.dart';
import 'package:community_app/widgets/tab_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'nav.dart';
import 'tracking.dart';

const _society = ClientConfig(clientId: '7007', regNo: '7007', name: 'Zephyr Court Residents', baseUrl: 'https://test.infrasure-tech.com', projectId: '3');

AppState _app({MemoryStore? mem, MockFeedRepository? repo}) => AppState(
  tenants: MockTenantRepository(delay: Duration.zero, clients: const [_society]),
  settingsRepo: MockClientSettingsRepository(delay: Duration.zero),
  auth: MockAuthRepository(delay: Duration.zero),
  feedRepo: repo ?? MockFeedRepository(delay: Duration.zero),
  clients: ClientStore(mem ?? MemoryStore()),
  bio: _NoBio(),
  client: _society,
  session: MockAuthRepository.sessionFor(_society, 'demo'),
);

void main() {
  setUpAll(loadAppFont); // the test font's wide square glyphs would overflow rows that fit on a phone

  test('match: title or text, any case, a straight apostrophe finds a curly one; the type only when asked', () async {
    final all = (await MockFeedRepository(delay: Duration.zero).list(_society, pageSize: 50)).posts;
    List<String> ids(String q, {bool type = false}) => [for (final p in all) if (p.matches(q, type: type)) p.id]..sort();
    expect(ids('CRICKET'), ['p1']); // title
    expect(ids('tank cleaning'), ['p3']); // text
    expect(ids("residents'"), ['p2']); // curly in the post
    expect(ids('daily thought'), isEmpty);
    expect(ids('daily thought', type: true), ['p4', 'p9']);
    expect(ids('quick notice', type: true), ['p12', 'p5', 'p8']);
  });

  test('search holds every post (not only the feed\'s first page); a reaction shows in both', () async {
    final f = FeedController(MockFeedRepository(delay: Duration.zero));
    await f.open(_society);
    await f.loadAll(_society);
    expect((f.posts.length, f.all!.length), (FeedController.pageSize, 12));
    final far = f.all!.last.id; // beyond the first page
    expect(f.posts.any((p) => p.id == far), isFalse);
    final total = f.post(far)!.reactions.total;
    expect(await f.react(far, Reaction.like), isTrue);
    expect(f.all!.last.reactions.total, total + 1);
    f.reset();
    expect((f.all, f.allFailed), (null, false));
  });

  test('recent searches: newest first, no repeats, five at most, saved per society, gone with the session', () async {
    final mem = MemoryStore();
    final s = _app(mem: mem);
    for (final q in ['one', 'two', 'three', 'four', 'five', 'Two', '  ', 'six']) {
      s.addRecent(q);
    }
    expect(s.recent, ['six', 'Two', 'five', 'four', 'three']);
    await Future<void>.delayed(Duration.zero);
    expect(await ClientStore(mem).recentSearches(_society), s.recent);
    final again = _app(mem: mem);
    await again.loadRecent();
    expect(again.recent, s.recent);
    again.clearRecent();
    await Future<void>.delayed(Duration.zero);
    expect(again.recent, isEmpty);
    expect(await ClientStore(mem).recentSearches(_society), isEmpty);
    s.addRecent('mine');
    await s.usePassword();
    expect(s.recent, isEmpty);
    expect(mem.values.containsKey('search.7007'), isFalse);
    s.dispose();
    again.dispose();
  });

  test('the bell counts 1 to 9, then "9+"', () {
    expect([1, 2, 9, 10, 42].map(badgeLabel), ['1', '2', '9', '9+', '9+']);
  });

  group('screens', () {
    Future<AppState> open(WidgetTester tester, String screen, {MockFeedRepository? repo}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final s = _app(repo: repo);
      await tester.pumpWidget(CommunityApp(state: s));
      s.endSplash();
      await goTo(tester, {'home': Paths.home, 'community': Paths.community, 'search': Paths.search}[screen]!);
      await _frames(tester);
      return s;
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    }

    Future<void> type(WidgetTester tester, String q) async {
      await tester.enterText(find.byType(TextField), q);
      await _frames(tester);
    }

    Future<void> tap(WidgetTester tester, Finder f) async {
      await tester.ensureVisible(f);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(f);
      await _frames(tester);
    }

    testWidgets('Home\'s magnifier opens Search with the field focused and no tab bar; Back goes Home', (tester) async {
      final h = tester.ensureSemantics();
      await open(tester, 'home');
      await tester.tap(find.bySemanticsLabel('Search'));
      await _frames(tester);
      expect(where(tester), Paths.search);
      expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);
      expect(find.textContaining('Search your'), findsOneWidget);
      expect(find.byType(GlassTabBar), findsNothing); // the tab bar is gone
      expect(squeezedTexts(tester), isEmpty);
      await tester.tap(find.byKey(const Key('back')));
      await _frames(tester);
      expect(where(tester), Paths.home);
      await close(tester);
      h.dispose();
    });

    testWidgets('results in groups; a post opens over Search, with its comments; recents fill the field again', (tester) async {
      final s = await open(tester, 'search');
      await type(tester, 'a');
      expect(find.text('SERVICES'), findsOneWidget);
      expect(find.text('PEOPLE'), findsOneWidget);
      expect(find.text('COMMUNITY POSTS'), findsOneWidget);
      expect(squeezedTexts(tester), isEmpty);

      await type(tester, 'cricket');
      expect(find.text('SERVICES'), findsNothing);
      expect(find.text('PEOPLE'), findsNothing);
      await tap(tester, find.text('Inter-block Cricket Final'));
      expect(where(tester), Paths.post('p1'));
      expect(find.byType(FeedCard), findsOneWidget);
      await tap(tester, find.textContaining('Comments ('));
      expect(find.text('Block B is ready! 🏏'), findsOneWidget);
      Navigator.of(s.navigatorKey.currentContext!).pop();
      await _frames(tester);
      await tester.binding.handlePopRoute(); // Android Back: the results again, the words kept
      await _frames(tester);
      expect(where(tester), Paths.search);
      expect(find.text('Inter-block Cricket Final'), findsOneWidget);

      await type(tester, 'zzzz');
      expect(find.textContaining('zzzz”'), findsOneWidget);
      expect(find.textContaining('No results for'), findsOneWidget);
      await type(tester, '');
      expect(find.text('RECENT SEARCHES'), findsOneWidget);
      await tap(tester, find.text('cricket'));
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'cricket');
      await type(tester, '');
      await tap(tester, find.textContaining('Clear'));
      expect(s.recent, isEmpty);
      expect(find.text('RECENT SEARCHES'), findsNothing);
      await close(tester);
    });

    testWidgets('a service and a person open their screens; reopening starts empty', (tester) async {
      await open(tester, 'search');
      await type(tester, 'maint');
      await tap(tester, find.text('Maintenance').first);
      expect(where(tester), Paths.maintenance);
      await back(tester);
      expect(where(tester), Paths.search);
      await back(tester);
      await pushTo(tester, Paths.search);
      await _frames(tester);
      expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, '');
      await type(tester, 'rohan');
      await tap(tester, find.text('Rohan Rao'));
      expect(where(tester), Paths.profile);
      await close(tester);
    });

    testWidgets('Home header: search, bell and avatar the same size, evenly spaced, all on a 360dp phone with big text', (tester) async {
      final h = tester.ensureSemantics();
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final s = _app();
      await tester.pumpWidget(CommunityApp(state: s));
      s.endSplash();
      await goTo(tester, Paths.home);
      await _frames(tester);
      final search =  tester.getRect(find.bySemanticsLabel('Search'));
      final bell = tester.getRect(find.bySemanticsLabel('Notifications, 2 unread'));
      final avatar = tester.getRect(find.bySemanticsLabel(RegExp('^Profile')).first);
      for (final r in [search, bell, avatar]) {
        expect(r.size, const Size(50, 50));
      }
      expect(bell.left - search.right, avatar.left - bell.right);
      expect(avatar.right, lessThanOrEqualTo(360));
      expect(tester.takeException(), isNull);
      await close(tester);
      h.dispose();
    });

    testWidgets('bell: badge, Today and Earlier, a tap reads one, "Mark all as read" reads all; Back returns to the screen it came from', (tester) async {
      final h = tester.ensureSemantics();
      final s = await open(tester, 'community');
      expect(find.text('2'), findsOneWidget); // the badge
      await tester.tap(find.bySemanticsLabel('Notifications, 2 unread'));
      await _frames(tester);
      expect(where(tester), Paths.notifications);
      expect(find.text('TODAY'), findsOneWidget);
      expect(find.text('EARLIER'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.byType(GlassTabBar), findsNothing); // no tab bar
      expect(find.bySemanticsLabel(RegExp('Unread')), findsNWidgets(2));
      expect(squeezedTexts(tester), isEmpty);

      await tap(tester, find.text('Maintenance due'));
      expect(s.unread, {1});
      expect(find.bySemanticsLabel(RegExp('Unread')), findsOneWidget);
      await tap(tester, find.textContaining('Mark all'));
      expect(s.unread, isEmpty);
      expect(find.textContaining('Mark all'), findsNothing);

      await tester.binding.handlePopRoute(); // Android Back
      await _frames(tester);
      expect(where(tester), Paths.community);
      expect(find.bySemanticsLabel('Notifications'), findsOneWidget);
      expect(find.text('2'), findsNothing); // the badge is gone

      await goTo(tester, Paths.home);
      await _frames(tester);
      await tester.tap(find.bySemanticsLabel('Notifications'));
      await _frames(tester);
      await tester.tap(find.byKey(const Key('back')));
      await _frames(tester);
      expect(where(tester), Paths.home);

      s.unread.addAll(List.generate(12, (i) => i));
      await goTo(tester, Paths.community);
      s.readNotification(0);
      await _frames(tester);
      expect(find.text('9+'), findsWidgets);
      await close(tester);
      h.dispose();
    });

    testWidgets('keyboard up: the tab bar is gone; keyboard down: it slides back', (tester) async {
      final h = tester.ensureSemantics();
      await open(tester, 'community');
      double top() => tester.getTopLeft(find.byType(GlassTabBar)).dy;
      final rest = top();
      tester.view.viewInsets = const FakeViewPadding(bottom: 900); // 300dp of keyboard
      await tester.pump();
      expect(find.byType(GlassTabBar), findsNothing); // not drawn at all, not merely moved down
      // Not read out either: the screen reader's tree (not a widget's cached node) no longer has the tab.
      expect(find.semantics.byLabel('Home'), findsNothing);

      tester.view.resetViewInsets();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(top(), greaterThan(rest)); // on its way
      await _frames(tester);
      expect(top(), rest);
      await tester.tap(find.bySemanticsLabel('Home')); // and it works again
      await _frames(tester);
      expect(where(tester), Paths.home);
      await close(tester);
      h.dispose();
    });

    testWidgets('a failed post search offers Retry, not "No results"', (tester) async {
      final repo = MockFeedRepository(delay: Duration.zero)..failing = true;
      await open(tester, 'search', repo: repo);
      await type(tester, 'cricket');
      expect(find.textContaining('Couldn’t search the posts'), findsOneWidget);
      expect(find.textContaining('No results'), findsNothing);
      repo.failing = false;
      await tap(tester, find.textContaining('Couldn’t search the posts'));
      expect(find.text('Inter-block Cricket Final'), findsOneWidget);
      expect(where(tester), Paths.search);
      await close(tester);
    });

    testWidgets('Community: the magnifier searches posts by title, text and type, within the chip; closing restores the feed', (tester) async {
      final h = tester.ensureSemantics();
      final s = await open(tester, 'community');
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.bySemanticsLabel('Search posts'));
      await _frames(tester);
      expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);

      await type(tester, 'daily thought'); // by type
      expect(find.textContaining('Daily Thought ·'), findsWidgets);
      expect(find.textContaining('Notice ·'), findsNothing);
      await tap(tester, find.text('Events'));
      expect(find.text('No results for “daily thought”'), findsOneWidget);
      await type(tester, 'yoga'); // by title, and beyond the first page
      expect(find.text('Yoga and wellness morning'), findsOneWidget);
      expect(find.byType(FeedCard), findsOneWidget);
      expect(squeezedTexts(tester), isEmpty);

      await tester.binding.handlePopRoute(); // Back closes the search first
      await _frames(tester);
      expect((where(tester), s.postSearch, s.postQuery.text), (Paths.community, false, ''));
      expect(find.byType(TextField), findsNothing);
      expect(s.feed.filter, FeedFilter.events);
      expect(find.byType(FeedCard), findsWidgets);
      await close(tester);
      h.dispose();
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

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
