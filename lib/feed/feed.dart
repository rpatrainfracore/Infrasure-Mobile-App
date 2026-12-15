import 'package:dio/dio.dart';

import '../core/network/client_api_client.dart';
import '../tenant/auth.dart';
import '../tenant/client.dart';
import '../tenant/store.dart';

/// What a post is. Quick notices are the small ones; the rest are full cards.
enum PostType {
  event('Society Event'),
  notice('Notice'),
  thought('Daily Thought'),
  quick('Quick Notice');

  const PostType(this.label);
  final String label;
}

/// The two flags a post can carry: amber and red.
enum PostBadge { important, urgent }

/// A reaction a resident can give (and take back).
enum Reaction { like, love }

/// The Community screen's chips. Notices include quick notices.
enum FeedFilter {
  all('All'),
  events('Events'),
  notices('Notices'),
  thoughts('Thoughts');

  const FeedFilter(this.label);
  final String label;

  bool matches(PostType t) => switch (this) {
        FeedFilter.all => true,
        FeedFilter.events => t == PostType.event,
        FeedFilter.notices => t == PostType.notice || t == PostType.quick,
        FeedFilter.thoughts => t == PostType.thought,
      };
}

class FeedComment {
  const FeedComment({required this.id, required this.author, required this.text, required this.at, this.mine = false});
  final String id, author, text;
  final DateTime at;

  /// Written by the signed-in resident.
  final bool mine;

  static FeedComment? tryParse(Object? j) {
    if (j is! Map) return null;
    final id = _str(j['id']), text = _str(j['text'] ?? j['comment']);
    final at = DateTime.tryParse(_str(j['created_at'] ?? j['createdAt']) ?? '');
    if (id == null || text == null || at == null) return null;
    return FeedComment(id: id, author: _str(j['author'] ?? j['user_name']) ?? 'Resident', text: text, at: at.toLocal(), mine: j['mine'] == true);
  }
}

/// One entry of a society's feed. The society itself (name, logo) is never part of it: the card wears the connected
/// society's, from the ERP's client config.
class FeedPost {
  const FeedPost({
    required this.id,
    required this.type,
    required this.createdAt,
    this.title = '',
    this.body = '',
    this.badge,
    this.images = const [],
    this.startsAt,
    this.venue,
    this.likes = 0,
    this.loves = 0,
    this.liked = false,
    this.loved = false,
    this.commentCount = 0,
  });

  final String id;
  final PostType type;
  final DateTime createdAt;
  final String title, body;
  final PostBadge? badge;
  final List<String> images;

  /// Events: when and where.
  final DateTime? startsAt;
  final String? venue;
  final int likes, loves, commentCount;
  final bool liked, loved;

  /// True when [q] is in the title or the text (with [type], also in the type's name).
  bool matches(String q, {bool type = false}) => textMatches('$title\n$body${type ? '\n${this.type.label}' : ''}', q);

  bool reacted(Reaction r) => r == Reaction.like ? liked : loved;
  int count(Reaction r) => r == Reaction.like ? likes : loves;

  /// This post with [r] given or taken back; the count moves with it.
  FeedPost toggled(Reaction r) {
    final on = !reacted(r);
    final d = on ? 1 : -1;
    return r == Reaction.like ? copyWith(liked: on, likes: (likes + d).clamp(0, 1 << 30)) : copyWith(loved: on, loves: (loves + d).clamp(0, 1 << 30));
  }

  FeedPost copyWith({int? likes, int? loves, bool? liked, bool? loved, int? commentCount}) => FeedPost(
        id: id,
        type: type,
        createdAt: createdAt,
        title: title,
        body: body,
        badge: badge,
        images: images,
        startsAt: startsAt,
        venue: venue,
        likes: likes ?? this.likes,
        loves: loves ?? this.loves,
        liked: liked ?? this.liked,
        loved: loved ?? this.loved,
        commentCount: commentCount ?? this.commentCount,
      );

  // TODO(backend): the society ERP's real feed shape. Assumed, and parsed forgivingly:
  // {id, type: event|notice|thought|quick_notice, title, description, created_at (ISO), badge: important|urgent,
  //  images: [url | {url}], starts_at, venue, reactions: {like: n, love: n}, my_reactions: [like|love], comment_count}.
  // A post without an id, a date or a known type is left out rather than shown half-empty.
  static FeedPost? tryParse(Object? j) {
    if (j is! Map) return null;
    final id = _str(j['id']);
    final created = DateTime.tryParse(_str(j['created_at'] ?? j['createdAt']) ?? '');
    final type = switch (_str(j['type'])) {
      'event' || 'society_event' => PostType.event,
      'notice' => PostType.notice,
      'thought' || 'daily_thought' => PostType.thought,
      'quick' || 'quick_notice' => PostType.quick,
      _ => null,
    };
    if (id == null || created == null || type == null) return null;
    final reactions = j['reactions'] is Map ? j['reactions'] as Map : const {};
    final mine = j['my_reactions'] is List ? (j['my_reactions'] as List).map((e) => '$e').toSet() : const <String>{};
    return FeedPost(
      id: id,
      type: type,
      createdAt: created.toLocal(),
      title: _str(j['title']) ?? '',
      body: _str(j['description'] ?? j['body']) ?? '',
      badge: switch (_str(j['badge'])) { 'important' => PostBadge.important, 'urgent' => PostBadge.urgent, _ => null },
      images: [
        if (j['images'] is List)
          for (final i in j['images'] as List)
            ?_str(i is Map ? i['url'] : i),
      ],
      startsAt: DateTime.tryParse(_str(j['starts_at'] ?? j['startsAt']) ?? '')?.toLocal(),
      venue: _str(j['venue']),
      likes: _int(reactions['like']),
      loves: _int(reactions['love']),
      liked: mine.contains('like'),
      loved: mine.contains('love'),
      commentCount: _int(j['comment_count']),
    );
  }
}

/// Search's match: anywhere in [text], whatever the case; a typed ' finds ’.
bool textMatches(String text, String q) {
  String fold(String s) => s.toLowerCase().replaceAll('’', "'");
  return fold(text).contains(fold(q));
}

/// One page of the feed.
class FeedPage {
  const FeedPage(this.posts, {required this.hasMore});
  final List<FeedPost> posts;
  final bool hasMore;

  /// A response of {items | data: [...], has_more}, or a bare list. Without `has_more`, a full page means more follow.
  static FeedPage parse(Object? j, {required int pageSize}) {
    final raw = j is List ? j : (j is Map ? (j['items'] ?? j['data']) : null);
    if (raw is! List) throw const FormatException('feed: no list of posts');
    final posts = [for (final p in raw) ?FeedPost.tryParse(p)];
    final more = j is Map && j['has_more'] is bool ? j['has_more'] as bool : raw.length >= pageSize;
    return FeedPage(posts, hasMore: more);
  }
}

String? _str(Object? v) {
  final s = v?.toString().trim();
  return s == null || s.isEmpty || s == 'null' ? null : s;
}

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

/// "1 day ago", "in 13 hours", "just now": [at] seen from [now].
String relativeTime(DateTime at, DateTime now) {
  final d = at.difference(now);
  final s = d.abs().inSeconds;
  if (s < 60) return 'just now';
  String u(int n, String unit) => n == 1 ? '1 $unit' : '$n ${unit}s';
  final days = s ~/ 86400;
  final body = s < 3600
      ? u(s ~/ 60, 'minute')
      : s < 86400
          ? u(s ~/ 3600, 'hour')
          : days < 30
              ? u(days, 'day')
              : days < 365
                  ? u(days ~/ 30, 'month')
                  : u(days ~/ 365, 'year');
  return d.isNegative ? '$body ago' : 'in $body';
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String monthShort(DateTime d) => _months[d.month - 1];

/// "Sat, 25 Dec · 6:00 PM" (no-break spaces keep the time whole).
String eventWhen(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${_weekdays[d.weekday - 1]}, ${d.day} ${monthShort(d)} · $h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// Where the feed comes from. Every call is for one society ([ClientConfig]).
abstract class FeedRepository {
  /// [page] counts from 1.
  Future<FeedPage> list(ClientConfig c, {FeedFilter filter = FeedFilter.all, int page = 1, int pageSize = 8});

  /// Gives or takes back [r] on [postId]; the post as the server now has it.
  Future<FeedPost> react(ClientConfig c, String postId, Reaction r, {required bool on});
  Future<List<FeedComment>> comments(ClientConfig c, String postId);
  Future<FeedComment> addComment(ClientConfig c, String postId, String text);
}

/// Demo posts, until the society ERP serves a feed. Nothing here names a society: the cards wear the connected
/// one's name and logo. Images are drawn by the app (`mock://tile/<n>`); `mock://broken` stands for one that fails.
class MockFeedRepository implements FeedRepository {
  MockFeedRepository({this.delay = const Duration(milliseconds: 450), DateTime Function()? now}) : _now = now ?? DateTime.now;
  final Duration delay;
  final DateTime Function() _now;

  /// Test hook: the next calls fail with a network error while this is true.
  bool failing = false;

  late final List<FeedPost> _posts = _seed(_now());
  final _comments = <String, List<FeedComment>>{};

  Future<void> _wait() async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (failing) throw DioException(requestOptions: RequestOptions(path: '/mock/feed'), type: DioExceptionType.connectionError);
  }

  @override
  Future<FeedPage> list(ClientConfig c, {FeedFilter filter = FeedFilter.all, int page = 1, int pageSize = 8}) async {
    await _wait();
    final all = _posts.where((p) => filter.matches(p.type)).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final from = (page - 1) * pageSize;
    if (from >= all.length) return const FeedPage([], hasMore: false);
    final to = from + pageSize;
    return FeedPage(all.sublist(from, to.clamp(0, all.length)), hasMore: to < all.length);
  }

  @override
  Future<FeedPost> react(ClientConfig c, String postId, Reaction r, {required bool on}) async {
    await _wait();
    final i = _posts.indexWhere((p) => p.id == postId);
    if (i < 0) throw DioException(requestOptions: RequestOptions(path: '/mock/feed/$postId'), type: DioExceptionType.badResponse);
    if (_posts[i].reacted(r) != on) _posts[i] = _posts[i].toggled(r);
    return _posts[i];
  }

  @override
  Future<List<FeedComment>> comments(ClientConfig c, String postId) async {
    await _wait();
    return List.of(_comments[postId] ?? const []);
  }

  @override
  Future<FeedComment> addComment(ClientConfig c, String postId, String text) async {
    await _wait();
    final i = _posts.indexWhere((p) => p.id == postId);
    final n = FeedComment(id: 'c${DateTime.now().microsecondsSinceEpoch}', author: 'You', text: text, at: _now(), mine: true);
    (_comments[postId] ??= []).add(n);
    if (i >= 0) _posts[i] = _posts[i].copyWith(commentCount: _comments[postId]!.length);
    return n;
  }

  List<FeedPost> _seed(DateTime now) {
    DateTime ago(Duration d) => now.subtract(d);
    DateTime at(int days, int hour, [int minute = 0]) {
      final d = now.add(Duration(days: days));
      return DateTime(d.year, d.month, d.day, hour, minute);
    }

    final posts = [
      FeedPost(
        id: 'p1',
        type: PostType.event,
        createdAt: ago(const Duration(days: 1)),
        title: 'Inter-block Cricket Final',
        body: 'The final of this season’s cricket tournament is on. Come and cheer for your block: tea, snacks and a prize ceremony follow the match. Players, please report 30 minutes before the start.',
        startsAt: now.add(const Duration(hours: 13)),
        venue: 'Main ground',
        likes: 24,
        loves: 9,
        commentCount: 3,
      ),
      FeedPost(
        id: 'p2',
        type: PostType.notice,
        createdAt: ago(const Duration(hours: 5)),
        title: 'Clubhouse renovation: residents’ consultation',
        body: 'The managing committee plans to renovate the clubhouse and wants your say on the layout, the gym equipment and the opening hours. A short consultation runs until the end of the month: share your suggestions at the office or reply here. The final plan will be put to a vote at the next general meeting.',
        badge: PostBadge.important,
        likes: 17,
        loves: 2,
        commentCount: 6,
      ),
      FeedPost(
        id: 'p3',
        type: PostType.notice,
        createdAt: ago(const Duration(hours: 2)),
        title: 'Water supply interruption tomorrow',
        body: 'Water supply will be interrupted from 10 AM to 4 PM tomorrow for tank cleaning and valve repairs. Please store water in advance. Supply resumes in the evening.',
        badge: PostBadge.urgent,
        images: const ['mock://broken'],
        likes: 31,
        loves: 0,
        commentCount: 4,
      ),
      FeedPost(
        id: 'p4',
        type: PostType.thought,
        createdAt: ago(const Duration(hours: 8)),
        body: 'A community is like a garden: it grows well only when everyone takes a little care of it.',
        likes: 42,
        loves: 28,
        commentCount: 1,
      ),
      FeedPost(
        id: 'p5',
        type: PostType.quick,
        createdAt: ago(const Duration(minutes: 40)),
        body: 'Lift 2 in Block C is working again after maintenance.',
        likes: 8,
        loves: 1,
      ),
      FeedPost(
        id: 'p6',
        type: PostType.event,
        createdAt: ago(const Duration(days: 3)),
        title: 'Festival of Lights celebration',
        body: 'Rangoli, music and a community dinner for all families. Volunteers are welcome to help with the decorations: sign up at the society office. Photos from last year’s celebration are below.',
        startsAt: at(12, 18, 30),
        venue: 'Clubhouse lawn',
        images: const ['mock://tile/0', 'mock://tile/1', 'mock://tile/2', 'mock://tile/3', 'mock://tile/4'],
        likes: 56,
        loves: 33,
        commentCount: 11,
      ),
      FeedPost(
        id: 'p7',
        type: PostType.notice,
        createdAt: ago(const Duration(days: 2, hours: 3)),
        title: 'Parking rules for visitors',
        body: 'Visitor vehicles must use the marked bays near the main gate. Cars parked in resident slots or on the internal road will be reported to the security office.',
        likes: 12,
        loves: 0,
        commentCount: 2,
      ),
      FeedPost(
        id: 'p8',
        type: PostType.quick,
        createdAt: ago(const Duration(days: 2, hours: 9)),
        body: 'Garden lights near the children’s park have been fixed.',
        likes: 5,
        loves: 2,
      ),
      FeedPost(
        id: 'p9',
        type: PostType.thought,
        createdAt: ago(const Duration(days: 3, hours: 6)),
        body: 'Kindness costs nothing, yet it changes everything: say good morning to a neighbour today.',
        likes: 36,
        loves: 19,
      ),
      FeedPost(
        id: 'p10',
        type: PostType.event,
        createdAt: ago(const Duration(days: 4)),
        title: 'Yoga and wellness morning',
        body: 'A free guided yoga session for all age groups, followed by a short talk on healthy habits.',
        startsAt: at(3, 6, 30),
        venue: 'Garden pavilion',
        images: const ['mock://tile/5', 'mock://tile/6'],
        likes: 21,
        loves: 7,
        commentCount: 2,
      ),
      FeedPost(
        id: 'p11',
        type: PostType.notice,
        createdAt: ago(const Duration(days: 5)),
        title: 'Fire safety drill',
        body: 'A fire safety drill will be held in all blocks on Saturday morning. The alarm will sound for a few minutes; please follow the guidance of the volunteers and assemble at the main ground.',
        badge: PostBadge.important,
        likes: 14,
        loves: 1,
        commentCount: 1,
      ),
      FeedPost(
        id: 'p12',
        type: PostType.quick,
        createdAt: ago(const Duration(days: 6)),
        body: 'The society office is closed on Sunday; the security desk will take messages.',
        likes: 3,
        loves: 0,
      ),
    ];
    _comments['p1'] = [
      FeedComment(id: 'c1', author: 'Priya Nair', text: 'Block B is ready! 🏏', at: ago(const Duration(hours: 20))),
      FeedComment(id: 'c2', author: 'Karan Mehta', text: 'What time should the players come?', at: ago(const Duration(hours: 18))),
      FeedComment(id: 'c3', author: 'Meera Joshi', text: 'I will bring the refreshments.', at: ago(const Duration(hours: 6))),
    ];
    // Every post has as many comments as its count says.
    const authors = ['Priya Nair', 'Karan Mehta', 'Meera Joshi'];
    const texts = ['Thanks for the update.', 'Noted.', 'Good to know, thank you.', 'Thanks for sharing.'];
    for (final p in posts) {
      final list = _comments[p.id] ??= [];
      final age = now.difference(p.createdAt);
      for (var i = list.length; i < p.commentCount; i++) {
        list.add(FeedComment(id: '${p.id}-$i', author: authors[i % authors.length], text: texts[i % texts.length], at: p.createdAt.add(age * ((i + 1) / (p.commentCount + 1)))));
      }
    }
    return posts;
  }
}

/// The feed on the society's own ERP, through [ClientApiClient] (the signed-in resident's token, one refresh and retry
/// on a 401). Not in use yet: the app runs on [MockFeedRepository] until the endpoints below exist.
// TODO(backend): confirm every path, parameter and response shape with the society ERP team, then use this in main.dart.
class HttpFeedRepository implements FeedRepository {
  HttpFeedRepository(this.store, {required this.refresh});
  final ClientStore store;
  final Future<Session> Function(ClientConfig c, Session s) refresh;
  final _apis = <String, ClientApiClient>{};

  // TODO(backend): real endpoints: list, react, comments, add comment. {id} is the post's id.
  static const listPath = '/TODO/feed', reactPath = '/TODO/feed/{id}/react', commentsPath = '/TODO/feed/{id}/comments';

  ClientApiClient _api(ClientConfig c) => _apis.putIfAbsent('${c.clientId} ${c.baseUrl}', () => ClientApiClient(c, store, refresh: (s) => refresh(c, s)));

  static String _at(String path, String id) => path.replaceFirst('{id}', Uri.encodeComponent(id));

  @override
  Future<FeedPage> list(ClientConfig c, {FeedFilter filter = FeedFilter.all, int page = 1, int pageSize = 8}) async {
    final r = await _api(c).dio.get<Object?>(listPath, queryParameters: {'page': page, 'page_size': pageSize, if (filter != FeedFilter.all) 'filter': filter.name});
    return FeedPage.parse(r.data, pageSize: pageSize);
  }

  @override
  Future<FeedPost> react(ClientConfig c, String postId, Reaction r, {required bool on}) async {
    final res = await _api(c).dio.post<Object?>(_at(reactPath, postId), data: {'reaction': r.name, 'on': on});
    final p = FeedPost.tryParse(res.data);
    if (p == null) throw const FormatException('feed: no post in the reaction response');
    return p;
  }

  @override
  Future<List<FeedComment>> comments(ClientConfig c, String postId) async {
    final res = await _api(c).dio.get<Object?>(_at(commentsPath, postId));
    final raw = res.data is Map ? (res.data as Map)['items'] : res.data;
    if (raw is! List) throw const FormatException('feed: no list of comments');
    return [for (final j in raw) ?FeedComment.tryParse(j)];
  }

  @override
  Future<FeedComment> addComment(ClientConfig c, String postId, String text) async {
    final res = await _api(c).dio.post<Object?>(_at(commentsPath, postId), data: {'text': text});
    final n = FeedComment.tryParse(res.data);
    if (n == null) throw const FormatException('feed: no comment in the response');
    return n;
  }
}
