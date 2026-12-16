import 'dart:math' as math;

import 'package:community_app/app/app.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/app/routes.dart';
import 'package:community_app/feed/feed.dart';
import 'package:community_app/feed/feed_controller.dart';
import 'package:community_app/screens/feed_cards.dart';
import 'package:community_app/screens/reactions.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/biometrics.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/settings.dart';
import 'package:community_app/tenant/tenants.dart';
import 'package:community_app/theme/brand.dart';
import 'package:community_app/widgets/tab_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'nav.dart';
import 'tracking.dart';

const _society = ClientConfig(clientId: '7007', regNo: '7007', name: 'Zephyr Court Residents', baseUrl: 'https://test.infrasure-tech.com', projectId: '3');
final _now = DateTime(2026, 12, 24, 12);

void main() {
  setUpAll(loadAppFont); // the test font's square glyphs would measure every gap the same

  group('parsing', () {
    test('a full event, forgivingly: images as urls or {url}, reactions, mine, local times', () {
      final p = FeedPost.tryParse({
        'id': 12,
        'type': 'society_event',
        'title': ' Cricket final ',
        'description': 'Come',
        'created_at': '2026-12-23T10:00:00Z',
        'starts_at': '2026-12-25T18:00:00+05:30',
        'venue': 'Main ground',
        'badge': 'important',
        'images': ['https://x/1.jpg', {'url': 'https://x/2.jpg'}, {'nope': 1}, '', null],
        'reactions': {'like': 4, 'love': '2'},
        'my_reactions': ['love'],
        'comment_count': 3,
      })!;
      expect((p.id, p.type, p.title, p.body, p.badge, p.venue), ('12', PostType.event, 'Cricket final', 'Come', PostBadge.important, 'Main ground'));
      expect(p.images, ['https://x/1.jpg', 'https://x/2.jpg']);
      expect((p.reactions.count(Reaction.like), p.reactions.count(Reaction.love), p.reactions.mine, p.commentCount), (4, 2, Reaction.love, 3));
      expect(p.startsAt!.isUtc, isFalse);
      expect(p.createdAt.toUtc(), DateTime.utc(2026, 12, 23, 10));
    });

    test('the other types and flags', () {
      for (final (t, type) in [('notice', PostType.notice), ('thought', PostType.thought), ('daily_thought', PostType.thought), ('quick', PostType.quick), ('quick_notice', PostType.quick)]) {
        expect(FeedPost.tryParse({'id': 'a', 'type': t, 'created_at': '2026-12-01T00:00:00Z'})!.type, type, reason: t);
      }
      expect(FeedPost.tryParse({'id': 'a', 'type': 'notice', 'created_at': '2026-12-01T00:00:00Z', 'badge': 'urgent'})!.badge, PostBadge.urgent);
      expect(FeedPost.tryParse({'id': 'a', 'type': 'notice', 'created_at': '2026-12-01T00:00:00Z', 'badge': 'meh'})!.badge, isNull);
    });

    test('a post without an id, a date or a known type is left out', () {
      expect(FeedPost.tryParse({'type': 'notice', 'created_at': '2026-12-01T00:00:00Z'}), isNull);
      expect(FeedPost.tryParse({'id': 'a', 'type': 'notice'}), isNull);
      expect(FeedPost.tryParse({'id': 'a', 'type': 'notice', 'created_at': 'yesterday'}), isNull);
      expect(FeedPost.tryParse({'id': 'a', 'type': 'poll', 'created_at': '2026-12-01T00:00:00Z'}), isNull);
      expect(FeedPost.tryParse('x'), isNull);
    });

    test('pages: items / data / a bare list; has_more, else a full page means more', () {
      final one = {'id': 'a', 'type': 'notice', 'created_at': '2026-12-01T00:00:00Z'};
      expect(FeedPage.parse({'items': [one, 'junk'], 'has_more': false}, pageSize: 2).posts.length, 1);
      expect(FeedPage.parse({'data': [one, one], 'has_more': true}, pageSize: 8).hasMore, isTrue);
      expect(FeedPage.parse([one, one], pageSize: 2).hasMore, isTrue);
      expect(FeedPage.parse([one], pageSize: 2).hasMore, isFalse);
      expect(() => FeedPage.parse({'oops': 1}, pageSize: 2), throwsFormatException);
    });

    test('comments', () {
      final c = FeedComment.tryParse({'id': 1, 'author': 'Meera', 'text': 'Hi', 'created_at': '2026-12-01T00:00:00Z', 'mine': true})!;
      expect((c.id, c.author, c.text, c.mine), ('1', 'Meera', 'Hi', true));
      expect(FeedComment.tryParse({'id': 1, 'text': '', 'created_at': '2026-12-01T00:00:00Z'}), isNull);
      expect(FeedComment.tryParse({'id': 1, 'text': 'x'}), isNull);
    });
  });

  test('relative time: past, future, units, plurals', () {
    String r(Duration d) => relativeTime(_now.add(d), _now);
    expect(r(const Duration(seconds: -20)), 'just now');
    expect(r(const Duration(seconds: 20)), 'just now');
    expect(r(const Duration(minutes: -1)), '1 minute ago');
    expect(r(const Duration(minutes: -45)), '45 minutes ago');
    expect(r(const Duration(hours: -1)), '1 hour ago');
    expect(r(const Duration(hours: -5)), '5 hours ago');
    expect(r(const Duration(hours: -24)), '1 day ago');
    expect(r(const Duration(hours: -47)), '1 day ago');
    expect(r(const Duration(days: -3)), '3 days ago');
    expect(r(const Duration(hours: 13)), 'in 13 hours');
    expect(r(const Duration(hours: 1)), 'in 1 hour');
    expect(r(const Duration(minutes: 5)), 'in 5 minutes');
    expect(r(const Duration(days: 2)), 'in 2 days');
    expect(r(const Duration(days: -45)), '1 month ago');
    expect(r(const Duration(days: -800)), '2 years ago');
  });

  test('event dates read like "Fri, 25 Dec · 6:00 PM"', () {
    expect(eventWhen(DateTime(2026, 12, 25, 18)), 'Fri, 25 Dec · 6:00 PM');
    expect(eventWhen(DateTime(2026, 1, 5, 0, 5)), 'Mon, 5 Jan · 12:05 AM');
    expect(monthShort(DateTime(2026, 12, 25)), 'Dec');
  });

  testWidgets('the space check tells the old tracking (-4.2px at 21px) from the new one (words glued vs apart)', (tester) async {
    double space(double ls) {
      final p = RenderParagraph(
        TextSpan(text: 'A community is like', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontSize: 21, fontWeight: FontWeight.w600, letterSpacing: ls)),
        textDirection: TextDirection.ltr,
      )..layout(const BoxConstraints(maxWidth: 400));
      return _spaceGaps(p, 'A community is like').reduce((a, b) => a < b ? a : b);
    }

    expect(space(-4.2), lessThan(.15 * 21)); // the bug
    expect(space(-.1), greaterThan(.15 * 21)); // the fix
  });

  testWidgets('Read more: text that fits shows whole (not one line with "…"); a long one stops at 4 lines and opens fully', (tester) async {
    Future<double> height(String text) async {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(fontFamily: 'Plus Jakarta Sans', extensions: [BrandController().palette.light]),
        home: Material(child: Align(alignment: Alignment.topLeft, child: SizedBox(width: 300, child: ReadMoreText(text, key: ValueKey(text))))),
      ));
      return tester.getSize(find.text(text)).height;
    }

    final one = await height('Short.');
    expect(await height('A free guided yoga session for all age groups, followed by a talk.'), greaterThan(1.5 * one));
    final long = List.filled(30, 'water supply').join(' ');
    expect(await height(long), closeTo(4 * one, 2));
    await tester.tap(find.text('Read more'));
    await tester.pump();
    expect(tester.getSize(find.text(long)).height, greaterThan(6 * one));
  });

  test('filters: Notices include quick notices', () {
    Set<PostType> of(FeedFilter f) => PostType.values.where(f.matches).toSet();
    expect(of(FeedFilter.all), PostType.values.toSet());
    expect(of(FeedFilter.events), {PostType.event});
    expect(of(FeedFilter.notices), {PostType.notice, PostType.quick});
    expect(of(FeedFilter.thoughts), {PostType.thought});
    expect(FeedFilter.values.map((f) => f.label), ['All', 'Events', 'Notices', 'Thoughts']);
  });

  test('reaction: given, changed and taken back; one at a time, counts follow, never below zero', () {
    var r = const Reactions({Reaction.like: 4});
    r = r.withMine(Reaction.like);
    expect((r.mine, r.count(Reaction.like), r.total), (Reaction.like, 5, 5));
    r = r.withMine(Reaction.haha); // changed: the old one comes off
    expect((r.mine, r.count(Reaction.like), r.count(Reaction.haha), r.total), (Reaction.haha, 4, 1, 5));
    r = r.withMine(null);
    expect((r.mine, r.count(Reaction.haha), r.total), (null, 0, 4));
    expect(const Reactions({}, Reaction.sad).withMine(null).count(Reaction.sad), 0);
  });

  test('reaction summary: top three by count, "You and N others"', () {
    const r = Reactions({Reaction.like: 2, Reaction.angry: 1, Reaction.love: 9, Reaction.wow: 2});
    expect(r.top.take(3), [Reaction.love, Reaction.like, Reaction.wow]);
    expect(r.summary, '14');
    expect(const Reactions({Reaction.like: 42}, Reaction.like).summary, 'You and 41 others');
    expect(const Reactions({Reaction.like: 2}, Reaction.like).summary, 'You and 1 other');
    expect(const Reactions({Reaction.wow: 1}, Reaction.wow).summary, 'You');
  });

  group('mock feed', () {
    final repo = MockFeedRepository(delay: Duration.zero, now: () => _now);

    test('has every kind of the web app: event, important and urgent notices, thought, quick notice, an event with 5 images', () async {
      final all = <FeedPost>[];
      for (var page = 1;; page++) {
        final p = await repo.list(_society, page: page, pageSize: 5);
        all.addAll(p.posts);
        if (!p.hasMore) break;
      }
      expect(all.map((p) => p.type).toSet(), PostType.values.toSet());
      expect(all.any((p) => p.badge == PostBadge.important), isTrue);
      expect(all.any((p) => p.badge == PostBadge.urgent), isTrue);
      expect(all.any((p) => p.type == PostType.event && p.images.length == 5), isTrue);
      expect(all.any((p) => p.images.contains('mock://broken')), isTrue);
      expect(all.map((p) => p.id).toSet().length, all.length);
      expect(all.where((p) => p.type == PostType.event).every((p) => p.startsAt != null && p.venue != null), isTrue);
      expect(all.any((p) => p.startsAt != null && relativeTime(p.startsAt!, _now) == 'in 13 hours'), isTrue);
      // Newest first.
      for (var i = 1; i < all.length; i++) {
        expect(all[i - 1].createdAt.isBefore(all[i].createdAt), isFalse);
      }
    });

    test('a post has as many comments as its count says', () async {
      for (final p in (await repo.list(_society, pageSize: 50)).posts) {
        expect((await repo.comments(_society, p.id)).length, p.commentCount, reason: p.id);
      }
    });

    test('filters and pages', () async {
      final ev = await repo.list(_society, filter: FeedFilter.events);
      expect(ev.posts.every((p) => p.type == PostType.event), isTrue);
      final n = await repo.list(_society, filter: FeedFilter.notices);
      expect(n.posts.every((p) => p.type == PostType.notice || p.type == PostType.quick), isTrue);
      final first = await repo.list(_society, pageSize: 5), second = await repo.list(_society, page: 2, pageSize: 5);
      expect((first.posts.length, first.hasMore), (5, true));
      expect(second.posts.map((p) => p.id).toSet().intersection(first.posts.map((p) => p.id).toSet()), isEmpty);
      expect((await repo.list(_society, page: 99)).posts, isEmpty);
    });
  });

  group('controller', () {
    FeedController make({MockFeedRepository? repo}) => FeedController(repo ?? MockFeedRepository(delay: Duration.zero, now: () => _now));

    test('opens once per society, pages without duplicates, filters, resets', () async {
      final f = make();
      await f.open(_society);
      expect((f.posts.length, f.hasMore, f.loading, f.error, f.empty), (FeedController.pageSize, true, false, false, false));
      await f.open(_society); // already loaded: nothing more
      expect(f.posts.length, FeedController.pageSize);
      await f.loadMore();
      await f.loadMore();
      expect(f.posts.length, 12);
      expect(f.hasMore, isFalse);
      expect(f.posts.map((p) => p.id).toSet().length, 12);

      await f.setFilter(FeedFilter.thoughts);
      expect(f.posts.every((p) => p.type == PostType.thought), isTrue);
      expect(f.posts, isNotEmpty);

      f.reset();
      expect((f.posts.isEmpty, f.filter, f.hasMore), (true, FeedFilter.all, false));
      await f.open(const ClientConfig(clientId: '1', regNo: '1004', name: 'Other', baseUrl: 'https://test.infrasure-tech.com', projectId: '3'));
      expect(f.posts, isNotEmpty);
    });

    test('a failed first page is an error with Retry; refreshing a loaded list keeps it', () async {
      final repo = MockFeedRepository(delay: Duration.zero, now: () => _now)..failing = true;
      final f = make(repo: repo);
      await f.open(_society);
      expect((f.error, f.posts.isEmpty, f.empty), (true, true, false));
      repo.failing = false;
      await f.refresh();
      expect((f.error, f.posts.length), (false, FeedController.pageSize));
      repo.failing = true;
      await f.refresh();
      expect((f.error, f.refreshFailed, f.posts.length), (false, true, FeedController.pageSize));
      repo.failing = false;
      await f.refresh();
      expect(f.refreshFailed, isFalse);
    });

    test('a failed next page can be retried', () async {
      final repo = MockFeedRepository(delay: Duration.zero, now: () => _now);
      final f = make(repo: repo);
      await f.open(_society);
      repo.failing = true;
      await f.loadMore();
      expect((f.moreError, f.loadingMore, f.posts.length), (true, false, FeedController.pageSize));
      repo.failing = false;
      await f.loadMore();
      expect((f.moreError, f.posts.length > FeedController.pageSize), (false, true));
    });

    test('reactions show at once, settle with the server, and undo when it refuses', () async {
      final repo = MockFeedRepository(delay: Duration.zero, now: () => _now);
      final f = make(repo: repo);
      await f.open(_society);
      final id = f.posts.first.id, before = f.posts.first.reactions;
      Reactions now() => f.post(id)!.reactions;
      expect(await f.react(id, Reaction.like), isTrue);
      expect((now().mine, now().total), (Reaction.like, before.total + 1));
      expect(await f.react(id, Reaction.love), isTrue);
      expect((now().mine, now().total, now().count(Reaction.like)), (Reaction.love, before.total + 1, before.count(Reaction.like)));
      expect(await f.react(id, null), isTrue);
      expect((now().mine, now().total), (null, before.total));

      // Two quick taps: the last one is what stays.
      final first = f.react(id, Reaction.wow), second = f.react(id, Reaction.sad);
      await Future.wait([first, second]);
      expect((now().mine, now().total), (Reaction.sad, before.total + 1));
      await f.react(id, null);

      repo.failing = true;
      final pending = f.react(id, Reaction.love);
      expect(now().mine, Reaction.love); // optimistic
      expect(await pending, isFalse);
      expect((now().mine, now().total), (null, before.total));
    });

    test('who reacted: as many names as the count, mine first', () async {
      final repo = MockFeedRepository(delay: Duration.zero, now: () => _now);
      final f = make(repo: repo);
      await f.open(_society);
      await f.react('p3', Reaction.angry);
      final all = await f.reactors('p3');
      expect(all.length, f.post('p3')!.reactions.total);
      expect((all.first.name, all.first.reaction, all.first.mine), ('You', Reaction.angry, true));
      for (final r in Reaction.values) {
        expect(all.where((x) => x.reaction == r).length, f.post('p3')!.reactions.count(r), reason: r.name);
      }
      expect(all.map((x) => x.name).toSet().length, all.length);
      expect((await f.reactors('p1', commentId: 'c1')).length, 6);
    });

    test('replies are one level deep; a comment can be reacted to, edited and deleted only by its writer', () async {
      final repo = MockFeedRepository(delay: Duration.zero, now: () => _now);
      final f = make(repo: repo);
      await f.open(_society);
      await f.loadAll();
      final before = f.post('p1')!.commentCount;
      Future<FeedComment> get(String id) async => (await f.comments('p1')).firstWhere((m) => m.id == id);

      final mine = (await f.addComment('p1', 'Nice', parentId: 'c1'))!;
      expect((mine.parentId, f.post('p1')!.commentCount), ('c1', before + 1));
      final deeper = (await f.addComment('p1', 'Indeed', parentId: mine.id))!; // a reply to a reply
      expect(deeper.parentId, 'c1');

      expect((await f.reactToComment('p1', 'c2', Reaction.wow))!.reactions.mine, Reaction.wow);
      expect((await f.reactToComment('p1', 'c2', Reaction.like))!.reactions.total, 1);
      expect((await f.reactToComment('p1', 'c2', null))!.reactions.total, 0);

      final edited = (await f.editComment('p1', mine.id, '  Very nice '))!;
      expect((edited.text, edited.edited, (await get(mine.id)).text), ('Very nice', true, 'Very nice'));
      expect(await f.editComment('p1', mine.id, '   '), isNull);
      expect(await f.editComment('p1', 'c2', 'not mine'), isNull);
      expect(await f.deleteComment('p1', 'c2'), isFalse);
      expect((await get('c2')).text, 'What time should the players come?');

      // Deleting a comment takes its replies, and the count follows.
      final top = (await f.addComment('p1', 'Top'))!;
      await f.addComment('p1', 'Under it', parentId: top.id);
      expect(f.post('p1')!.commentCount, before + 4);
      expect(await f.deleteComment('p1', top.id), isTrue);
      expect(f.post('p1')!.commentCount, before + 2);
      expect((await f.comments('p1')).length, before + 2);
      repo.failing = true;
      expect(await f.deleteComment('p1', mine.id), isFalse);
      expect(f.post('p1')!.commentCount, before + 2);
    });

    test('comments: loaded, added (the count follows), empty ones ignored, failures reported', () async {
      final repo = MockFeedRepository(delay: Duration.zero, now: () => _now);
      final f = make(repo: repo);
      await f.open(_society);
      final p = f.posts.firstWhere((x) => x.id == 'p1'), before = p.commentCount;
      expect((await f.comments('p1')).length, 3);
      final n = await f.addComment('p1', '  See you there  ');
      expect((n!.text, n.mine, f.post('p1')!.commentCount), ('See you there', true, before + 1));
      expect((await f.comments('p1')).length, 4);
      expect(await f.addComment('p1', '   '), isNull);
      repo.failing = true;
      expect(await f.addComment('p1', 'x'), isNull);
      await expectLater(f.comments('p1'), throwsA(anything));
    });
  });

  test('leaving the society clears its feed; so does a session that ended', () async {
    for (final end in [(AppState s) => s.leave(), (AppState s) => s.usePassword()]) {
      final s = AppState(
        tenants: MockTenantRepository(delay: Duration.zero, clients: const [_society]),
        settingsRepo: MockClientSettingsRepository(delay: Duration.zero),
        auth: MockAuthRepository(delay: Duration.zero),
        feedRepo: MockFeedRepository(delay: Duration.zero),
        bio: _NoBio(),
        client: _society,
        session: MockAuthRepository.sessionFor(_society, 'demo'),
      );
      await s.feed.open(_society);
      expect(s.feed.posts, isNotEmpty);
      await end(s);
      expect((s.feed.posts.isEmpty, s.feed.empty, s.feed.loading), (true, false, false));
      s.dispose();
    }
  });

  test('reaction bar: 8 above the button and starting with it, 12 inside the screen, below it when there is no room', () {
    const screen = Size(360, 800), safe = EdgeInsets.only(top: 40);
    Rect at(double left, double top, [Size on = screen]) => reactionBarRect(Rect.fromLTWH(left, top, 80, 44), on, safe);
    expect(at(30, 400), const Rect.fromLTWH(30, 336, 308, 56));
    expect(at(0, 400).left, 12); // the left edge
    expect(at(250, 400).right, 348); // the right edge
    final under = at(30, 100); // no room above: the status bar, the pill and its label
    expect((under.top, under.bottom), (152, 208));
    expect(at(30, 144).bottom, 136); // just enough room
    final small = at(30, 400, const Size(320, 640));
    expect((small.left, small.width), (12, 296));
  });

  group('screen', () {
    // Semantics on, so buttons can be found by their labels.
    void screenTest(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) async {
          final h = tester.ensureSemantics();
          await body(tester);
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 2));
          h.dispose();
        });

    AppState app({MockFeedRepository? repo}) => AppState(
          tenants: MockTenantRepository(delay: Duration.zero, clients: const [_society]),
          settingsRepo: MockClientSettingsRepository(delay: Duration.zero),
          auth: MockAuthRepository(delay: Duration.zero),
          feedRepo: repo ?? MockFeedRepository(delay: Duration.zero),
          bio: _NoBio(),
          client: _society,
          session: MockAuthRepository.sessionFor(_society, 'demo'),
        );

    Future<AppState> open(WidgetTester tester, {MockFeedRepository? repo}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final s = app(repo: repo);
      await tester.pumpWidget(CommunityApp(state: s));
      s.endSplash();
      await goTo(tester, Paths.community);
      await _frames(tester);
      return s;
    }

    /// Scrolls the feed until [f] is well inside the screen (the list builds a little beyond it, and the tab bar covers the bottom).
    Future<void> reveal(WidgetTester tester, Finder f, {bool up = false}) async {
      final list = find.byType(CustomScrollView);
      for (var i = 0; i < 40; i++) {
        if (f.evaluate().isNotEmpty) {
          final y = tester.getCenter(f.first).dy;
          if (y > 150 && y < 560) return;
        }
        await tester.drag(list, Offset(0, f.evaluate().isNotEmpty && tester.getCenter(f.first).dy < 150 || up ? 150 : -150));
        await tester.pump(const Duration(milliseconds: 100));
      }
      fail('never scrolled $f into view');
    }

    String shown(WidgetTester tester) => tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? t.textSpan?.toPlainText() ?? '').join('\n').replaceAll(' ', ' ');

    screenTest('the tab bar has Community (no Search); the screen says what is happening in the society', (tester) async {
      final s = await open(tester);
      expect(tabItems.map((t) => t.$3), ['Home', 'Community', 'Profile', 'Settings']);
      final t = shown(tester);
      expect(t, contains('Community'));
      expect(t, contains('What’s happening in Zephyr Court Residents'));
      for (final chip in ['All', 'Events', 'Notices', 'Thoughts']) {
        expect(find.text(chip), findsOneWidget);
      }
      expect(t.contains('Search'), isFalse);
      expect(s.feed.posts, isNotEmpty);
      await tester.pumpWidget(const SizedBox());
    });

    screenTest('cards: the society name on each, type and relative time, badges, date tile, Read more', (tester) async {
      await open(tester);
      var t = shown(tester);
      // Newest first: the quick notice, then the urgent notice with its failed picture.
      expect(RegExp('Zephyr Court Residents').allMatches(t).length, greaterThanOrEqualTo(3)); // the header line and the cards in view
      expect(t, contains('Quick Notice · 40 minutes ago'));
      expect(t, contains('Notice · 2 hours ago'));
      expect(t, contains('Urgent'));
      expect(find.byType(ImageUnavailable), findsOneWidget);
      // The long text stops at 4 lines; Read more opens it, Show less closes it.
      await tester.tap(find.text('Read more').first);
      await _frames(tester);
      expect(find.text('Show less'), findsOneWidget);
      await tester.tap(find.text('Show less'));
      await _frames(tester);
      expect(find.text('Show less'), findsNothing);
      // Lower down: the renovation notice (Important) and the cricket event with its date tile, time and place.
      await reveal(tester, find.text('Inter-block Cricket Final'));
      t = shown(tester);
      expect(t, contains('Society Event ·'));
      expect(t, contains('Main ground'));
      expect(t, contains(eventWhen(DateTime.now().add(const Duration(hours: 13))).substring(0, 3))); // the weekday of "in 13 hours"
      expect(find.text('Dec').evaluate().length + find.text('Jan').evaluate().length + find.text('Nov').evaluate().length + find.text('Feb').evaluate().length, greaterThan(0)); // some month on the tile
      for (final other in ['Infrasure', 'Skyline', 'Green Meadows', 'Lakeview', 'Sunrise']) {
        expect(t.contains(other), isFalse, reason: other);
      }
    });

    screenTest('filter chips reload the list; Events shows only events', (tester) async {
      final s = await open(tester);
      await tester.tap(find.text('Events'));
      await _frames(tester);
      expect(s.feed.filter, FeedFilter.events);
      expect(s.feed.posts.every((p) => p.type == PostType.event), isTrue);
      final t = shown(tester);
      expect(t, contains('Society Event ·'));
      expect(t.contains('Daily Thought'), isFalse);
      await tester.ensureVisible(find.text('Thoughts')); // the chips scroll sideways when the text is big
      await tester.tap(find.text('Thoughts'));
      await _frames(tester);
      expect(shown(tester), contains('Daily Thought ·'));
      await tester.pumpWidget(const SizedBox());
    });

    screenTest('every filter: no text on the feed is tracked so tightly its words run together', (tester) async {
      await open(tester);
      for (final f in ['All', 'Events', 'Notices', 'Thoughts']) {
        await tester.ensureVisible(find.text(f));
        await tester.tap(find.text(f));
        await _frames(tester);
        expect(squeezedTexts(tester), isEmpty, reason: f);
      }
    });

    screenTest('Daily Thought: the quote is 21px semibold, centred, 1.4 lines, and every space in it shows (the old -4.2px tracking glued the words)', (tester) async {
      await open(tester);
      await tester.ensureVisible(find.text('Thoughts'));
      await tester.tap(find.text('Thoughts'));
      await _frames(tester);
      final quote = find.text('A community is like a garden: it grows well only when everyone takes a little care of it.');
      expect(quote, findsOneWidget);
      final text = tester.widget<Text>(quote), st = text.style!;
      expect((st.fontSize, st.fontWeight, st.height, text.textAlign), (21, FontWeight.w600, 1.4, TextAlign.center));
      expect(st.letterSpacing, inInclusiveRange(-.2, 0));
      expect(st.wordSpacing, isNull);
      final para = tester.renderObject<RenderParagraph>(find.descendant(of: quote, matching: find.byType(RichText)));
      final gaps = _spaceGaps(para, text.data!);
      expect(gaps.length, greaterThan(10));
      for (final g in gaps) {
        expect(g, greaterThan(.15 * 21), reason: 'a space must be at least 15% of the size wide');
      }
    });

    Finder button(String start) => find.bySemanticsLabel(RegExp('^$start'));

    // A tap above the sheet closes it: one left open would keep the next test's from opening.
    Future<void> close(WidgetTester tester) async {
      await tester.tapAt(const Offset(5, 5));
      await _frames(tester);
    }

    screenTest('tap likes and unlikes; a refused one goes back', (tester) async {
      final repo = MockFeedRepository(delay: Duration.zero);
      final s = await open(tester, repo: repo);
      final first = s.feed.posts.first;
      Reactions now() => s.feed.post(first.id)!.reactions;
      await tester.tap(button('Reaction: Like').first);
      await _frames(tester);
      expect((now().mine, now().total), (Reaction.like, first.reactions.total + 1));
      expect(find.text(now().summary), findsOneWidget); // "You and N others"
      await tester.tap(button('Reaction: Like').first);
      await _frames(tester);
      expect(now().mine, isNull);
      repo.failing = true;
      await tester.tap(button('Reaction: Like').first);
      await _frames(tester);
      expect(now().mine, isNull);
      expect(find.textContaining('Couldn’t save your reaction'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpWidget(const SizedBox());
    });

    screenTest('hold pops the six reactions: tap one, slide to another, tap the button to take it back', (tester) async {
      final s = await open(tester);
      final first = s.feed.posts.first;
      Reactions now() => s.feed.post(first.id)!.reactions;
      final btn = button('Reaction: ').first;

      // Held and let go: the bar stays, and a tap picks.
      await tester.longPress(btn);
      await _frames(tester);
      for (final r in Reaction.values) {
        expect(find.bySemanticsLabel(r.label), findsOneWidget, reason: r.name);
      }
      expect(now().mine, isNull);
      await tester.tap(find.bySemanticsLabel('Haha'));
      await _frames(tester);
      expect((now().mine, now().total), (Reaction.haha, first.reactions.total + 1));
      expect(find.bySemanticsLabel('Angry'), findsNothing);
      expect(find.text('Haha'), findsOneWidget);

      // Held and slid: the one under the finger when it lifts.
      final g = await tester.startGesture(tester.getCenter(btn));
      await tester.pump(const Duration(milliseconds: 600));
      await _frames(tester);
      await g.moveTo(tester.getCenter(find.bySemanticsLabel('Angry')));
      await tester.pump(const Duration(milliseconds: 200));
      await g.up();
      await _frames(tester);
      expect((now().mine, now().total), (Reaction.angry, first.reactions.total + 1));

      // A tap elsewhere closes the bar and changes nothing.
      await tester.longPress(btn);
      await _frames(tester);
      await tester.tapAt(const Offset(5, 5));
      await _frames(tester);
      expect(find.bySemanticsLabel('Wow'), findsNothing);
      expect(now().mine, Reaction.angry);

      await tester.tap(btn);
      await _frames(tester);
      expect((now().mine, now().total), (null, first.reactions.total));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });

    for (final (name, dark) in [('light', false), ('dark', true)]) {
      screenTest('reaction bar on a 360 screen at 1.3x text, $name: emojis sit inside the pill; off it, nothing is picked', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        tester.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final s = await open(tester);
        final first = s.feed.posts.first;
        final btn = button('Reaction: ').first;
        final at = tester.getRect(btn);
        final g = await tester.startGesture(at.center);
        await tester.pump(const Duration(milliseconds: 600));
        await _frames(tester);

        final pill = tester.getRect(find.byKey(const Key('reaction-pill')));
        expect((pill.height, pill.width), (56, 308));
        expect(pill.bottom, moreOrLessEquals(at.top - 8));
        expect(pill.left, moreOrLessEquals(math.max(12, at.left)));
        expect(pill.right, lessThanOrEqualTo(348));
        final centres = <double>[];
        for (final r in Reaction.values) {
          final face = tester.getRect(find.descendant(of: find.bySemanticsLabel(r.label), matching: find.text(r.emoji)));
          expect(face.center.dy, moreOrLessEquals(pill.center.dy, epsilon: .5), reason: r.name);
          expect(pill.contains(face.topLeft) && pill.contains(face.bottomRight), isTrue, reason: '${r.name} $face in $pill');
          centres.add(face.center.dx);
        }
        for (var i = 1; i < centres.length; i++) {
          expect(centres[i] - centres[i - 1], moreOrLessEquals(48, epsilon: .5));
        }

        // Over one, then off the pill: letting go there picks nothing, and the bar stays.
        await g.moveTo(Offset(centres[1], pill.center.dy));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Love'), findsOneWidget); // its label
        await g.moveTo(Offset(centres[1], pill.top - 30));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Love'), findsNothing);
        await g.up();
        await _frames(tester);
        expect(s.feed.post(first.id)!.reactions.mine, isNull);
        expect(find.bySemanticsLabel('Wow'), findsOneWidget);

        // Picked: the emoji flies to the button and is gone.
        await tester.tap(find.bySemanticsLabel('Wow'));
        await tester.pump(); // the flight starts
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byKey(const Key('reaction-pill')), findsNothing);
        final during = find.text(Reaction.wow.emoji).evaluate().length;
        await _frames(tester);
        expect(find.text(Reaction.wow.emoji).evaluate().length, during - 1); // the flying one is gone
        expect(s.feed.post(first.id)!.reactions.mine, Reaction.wow);
      });
    }

    screenTest('the summary opens who reacted, with a tab per reaction', (tester) async {
      final s = await open(tester);
      final first = s.feed.posts.first;
      await tester.tap(button('Reactions: ').first);
      await _frames(tester);
      expect(find.text('${first.reactions.total}\u00A0people'), findsOneWidget);
      expect(find.bySemanticsLabel('All, ${first.reactions.total}'), findsOneWidget);
      final love = first.reactions.count(Reaction.love);
      await tester.tap(find.bySemanticsLabel('Love, $love'));
      await _frames(tester);
      expect(find.bySemanticsLabel('Love'), findsNWidgets(love)); // one badge per name
      expect(find.bySemanticsLabel('Like'), findsNothing);
      await close(tester);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });

    screenTest('Comments (N) opens the sheet: writing, replying, editing and deleting', (tester) async {
      final s = await open(tester);
      await reveal(tester, find.text('Comments (3)')); // the cricket event is lower down
      await tester.tap(find.text('Comments (3)').first);
      await _frames(tester);
      expect(find.text('Priya Nair'), findsOneWidget);
      expect(find.text('Block B is ready! 🏏'), findsOneWidget);
      expect(find.text('Comment reactions: 6'), findsNothing); // a label, not text
      expect(find.bySemanticsLabel('Comment reactions: 6'), findsOneWidget);
      Future<void> send(String text, [String label = 'Send comment']) async {
        await tester.enterText(find.byType(TextField), text);
        await tester.tap(find.bySemanticsLabel(label));
        await _frames(tester);
      }

      await send('See you at the match');
      expect(find.text('See you at the match'), findsOneWidget);
      // Scrolled to: it is above the field, not behind it.
      expect(tester.getRect(find.text('See you at the match')).bottom, lessThan(tester.getRect(find.byType(TextField)).top));
      expect(find.textContaining('Just now'), findsOneWidget);
      expect(s.feed.post('p1')!.commentCount, 4);

      // A reply shows under the comment it answers.
      await tester.ensureVisible(find.text('Reply').first);
      await tester.tap(find.text('Reply').first);
      await _frames(tester);
      expect(find.text('Replying to Priya Nair'), findsOneWidget);
      await send('Go Block B');
      expect(find.text('Go Block B'), findsOneWidget);
      expect(find.text('Hide replies'), findsOneWidget);
      expect(find.text('Replying to Priya Nair'), findsNothing);
      await tester.ensureVisible(find.text('Hide replies'));
      await tester.tap(find.text('Hide replies'));
      await _frames(tester);
      expect(find.text('Go Block B'), findsNothing);
      expect(find.text('View 1 reply'), findsOneWidget);

      // Holding someone else's comment offers nothing; your own offers Edit and Delete.
      await tester.ensureVisible(find.text('Block B is ready! 🏏'));
      await tester.longPress(find.text('Block B is ready! 🏏'));
      await _frames(tester);
      expect(find.text('Your\u00A0comment'), findsNothing);
      await tester.ensureVisible(find.text('See you at the match'));
      await tester.longPress(find.text('See you at the match'));
      await _frames(tester);
      await tester.tap(find.text('Edit'));
      await _frames(tester);
      expect(find.text('Editing your comment'), findsOneWidget);
      await send('See you there', 'Save comment');
      expect(find.text('See you there'), findsOneWidget);
      expect(find.textContaining('· Edited'), findsOneWidget);
      expect(s.feed.post('p1')!.commentCount, 5);

      await tester.ensureVisible(find.text('See you there'));
      await tester.longPress(find.text('See you there'));
      await _frames(tester);
      await tester.tap(find.text('Delete'));
      await _frames(tester);
      expect(find.text('Delete this\u00A0comment?'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await _frames(tester);
      expect(find.text('See you there'), findsNothing);
      expect(s.feed.post('p1')!.commentCount, 4);
      await close(tester);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });

    screenTest('comment box: the emoji button puts one in; a comment can be held for reactions', (tester) async {
      await open(tester);
      await reveal(tester, find.text('Comments (3)'));
      await tester.tap(find.text('Comments (3)').first);
      await _frames(tester);
      await tester.enterText(find.byType(TextField), 'Yay ');
      await tester.tap(find.bySemanticsLabel('Emoji'));
      await _frames(tester);
      await tester.tap(find.text('🙏'));
      await _frames(tester);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Yay 🙏');
      await tester.tap(find.bySemanticsLabel('Emoji')); // closes it
      await _frames(tester);
      expect(find.text('🙏'), findsNothing);

      final like = button('Reaction on comment: ').at(1);
      await tester.ensureVisible(like);
      await tester.longPress(like);
      await _frames(tester);
      await tester.tap(find.bySemanticsLabel('Love'));
      await _frames(tester);
      expect(find.bySemanticsLabel('Reaction on comment: Love'), findsOneWidget);
      await close(tester);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });

    screenTest('images: up to four tiles with "+N", a broken one says "Image unavailable", a tap opens the viewer', (tester) async {
      final s = await open(tester);
      // The renovation-free image post: the festival event has 5 pictures.
      final fest = find.text('Festival of Lights celebration');
      await reveal(tester, fest);
      expect(find.text('+1'), findsOneWidget);
      expect(s.feed.post('p6')!.images.length, 5);
      // The water-supply notice's only picture fails: a placeholder, not a broken image.
      final water = find.text('Water supply interruption tomorrow');
      await reveal(tester, water, up: true);
      expect(find.byType(ImageUnavailable), findsWidgets);
      expect(find.byWidgetPredicate((w) => w is Image && w.image is NetworkImage), findsNothing); // no network picture shown broken
      // Open the viewer on the festival pictures.
      await reveal(tester, find.bySemanticsLabel('Photo 1 of 5'));
      await tester.tap(find.bySemanticsLabel('Photo 1 of 5'));
      await _frames(tester);
      expect(find.byType(ImageViewer), findsOneWidget);
      expect(find.text('1 / 5'), findsOneWidget);
      await tester.fling(find.byType(ImageViewer), const Offset(-250, 0), 1500);
      await _frames(tester);
      expect(find.text('2 / 5'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Close'));
      await _frames(tester);
      expect(find.byType(ImageViewer), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    screenTest('image viewer: a fast flick (one big step) turns the page; the counter is not underlined', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(theme: ThemeData(extensions: [BrandController().palette.light]), home: const ImageViewer(urls: ['mock://tile/0', 'mock://tile/1'])));
      final g = await tester.startGesture(const Offset(350, 400));
      await g.moveBy(const Offset(-120, 0)); // far past both slops at once, as a quick flick does
      await g.moveBy(const Offset(-120, 0));
      await g.moveBy(const Offset(-120, 0));
      await g.up();
      await _frames(tester);
      expect(find.text('2 / 2'), findsOneWidget);
      final counter = tester.widget<RichText>(find.descendant(of: find.text('2 / 2'), matching: find.byType(RichText)));
      expect(counter.text.style!.decoration, isNot(TextDecoration.underline));
    });

    screenTest('a picture that cannot load shows the placeholder (the test binding answers image requests with 400)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(theme: ThemeData(extensions: [BrandController().palette.light]), home: const SizedBox(width: 200, height: 160, child: FeedImage('https://test.infrasure-tech.com/none.jpg'))));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump();
      await tester.pump();
      expect(find.byType(ImageUnavailable), findsOneWidget);
      expect(find.text('Image unavailable'), findsOneWidget);
    });

    screenTest('pull to refresh, then the next page when scrolling to the end; no more spinner after the last', (tester) async {
      final s = await open(tester);
      expect(s.feed.posts.length, FeedController.pageSize);
      await tester.fling(find.byType(CustomScrollView), const Offset(0, -6000), 6000);
      await _frames(tester);
      await _frames(tester);
      expect(s.feed.posts.length, 12);
      expect(s.feed.hasMore, isFalse);
      await tester.fling(find.byType(CustomScrollView), const Offset(0, 6000), 6000);
      await _frames(tester);
      await tester.fling(find.byType(CustomScrollView), const Offset(0, 500), 1000);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await _frames(tester);
      expect(s.feed.posts.length, 8); // the refresh starts over from page one
      await tester.pumpWidget(const SizedBox());
    });

    screenTest('skeletons while loading, then an error with Retry, then the posts', (tester) async {
      final repo = MockFeedRepository(delay: const Duration(milliseconds: 500))..failing = true;
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final s = app(repo: repo);
      await tester.pumpWidget(CommunityApp(state: s));
      s.endSplash();
      routerOf(tester).go(Paths.community);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(SkeletonCard), findsNWidgets(3));
      await tester.pump(const Duration(seconds: 1));
      await _frames(tester);
      expect(find.byType(SkeletonCard), findsNothing);
      expect(find.text('Couldn’t load updates'), findsOneWidget);
      repo.failing = false;
      await tester.tap(find.text('Retry'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(SkeletonCard), findsNWidgets(3)); // a retry shows the skeletons again
      await tester.pump(const Duration(seconds: 1));
      await _frames(tester);
      expect(find.text('Couldn’t load updates'), findsNothing);
      expect(s.feed.posts, isNotEmpty);
      await tester.pumpWidget(const SizedBox());
    });

    screenTest('no posts: "No updates yet" with the society\'s name', (tester) async {
      final repo = _EmptyFeed();
      await open(tester, repo: repo);
      expect(find.text('No updates yet'), findsOneWidget);
      expect(shown(tester), contains('Posts from Zephyr Court Residents will show up here.'));
      await tester.pumpWidget(const SizedBox());
    });
  });
}

/// The width of each space in [text] as laid out (skipping a space at a line end).
List<double> _spaceGaps(RenderParagraph para, String text) {
  final gaps = <double>[];
  for (var i = 0; i < text.length; i++) {
    if (text[i] != ' ') continue;
    final boxes = para.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1));
    if (boxes.isEmpty || boxes.first.top != boxes.last.top) continue;
    gaps.add(boxes.fold(0.0, (a, b) => a + b.right - b.left));
  }
  return gaps;
}

class _EmptyFeed extends MockFeedRepository {
  _EmptyFeed() : super(delay: Duration.zero);
  @override
  Future<FeedPage> list(ClientConfig c, {FeedFilter filter = FeedFilter.all, int page = 1, int pageSize = 8}) async => const FeedPage([], hasMore: false);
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
