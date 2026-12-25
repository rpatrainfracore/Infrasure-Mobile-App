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

/// A reaction a resident can give (and take back): one at a time on a post or a comment.
enum Reaction {
  like('👍', 'Like'),
  love('❤️', 'Love'),
  haha('😆', 'Haha'),
  wow('😮', 'Wow'),
  sad('😢', 'Sad'),
  angry('😡', 'Angry');

  const Reaction(this.emoji, this.label);
  final String emoji, label;

  static Reaction? parse(Object? v) => values.asNameMap()['$v'];
}

/// How many gave which reaction, and the signed-in resident's own.
class Reactions {
  const Reactions([this.counts = const {}, this.mine]);
  final Map<Reaction, int> counts;
  final Reaction? mine;

  int count(Reaction r) => counts[r] ?? 0;
  int get total => counts.values.fold(0, (a, b) => a + b);

  /// The reactions given, most first (ties in the bar's order).
  List<Reaction> get top => [for (final r in Reaction.values) if (count(r) > 0) r]..sort((a, b) => count(b) != count(a) ? count(b) - count(a) : a.index - b.index);

  /// With the resident's reaction now [r] (null: taken back); the counts move with it.
  Reactions withMine(Reaction? r) {
    if (r == mine) return this;
    final n = {...counts};
    if (mine != null) n[mine!] = (count(mine!) - 1).clamp(0, 1 << 30);
    if (r != null) n[r] = (n[r] ?? 0) + 1;
    return Reactions(n, r);
  }

  /// "You and 41 others" when the resident is one of them, else the number.
  String get summary {
    if (mine == null) return '$total';
    final others = total - 1;
    return others <= 0 ? 'You' : 'You and $others ${others == 1 ? 'other' : 'others'}';
  }

  // TODO(backend): assumed shape {reactions: {like: n, love: n, ...}, my_reaction: like|... (or my_reactions: [..])}.
  static Reactions parse(Map<Object?, Object?> j) {
    final raw = j['reactions'] is Map ? j['reactions'] as Map : const {};
    final list = j['my_reactions'];
    final mine = Reaction.parse(j['my_reaction']) ?? (list is List && list.isNotEmpty ? Reaction.parse(list.first) : null);
    return Reactions({for (final r in Reaction.values) if (_int(raw[r.name]) > 0) r: _int(raw[r.name])}, mine);
  }
}

/// One person and the reaction they gave.
class Reactor {
  const Reactor(this.name, this.reaction, {this.mine = false});
  final String name;
  final Reaction reaction;
  final bool mine;

  static Reactor? tryParse(Object? j) {
    if (j is! Map) return null;
    final name = _str(j['name'] ?? j['user_name']), r = Reaction.parse(j['reaction']);
    return name == null || r == null ? null : Reactor(name, r, mine: j['mine'] == true);
  }
}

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
  const FeedComment({required this.id, required this.author, required this.text, required this.at, this.mine = false, this.parentId, this.reactions = const Reactions(), this.edited = false});
  final String id, author, text;
  final DateTime at;

  /// Written by the signed-in resident: they may edit or delete it.
  final bool mine;

  /// The comment this one replies to. One level: a reply to a reply carries the same parent.
  final String? parentId;
  final Reactions reactions;
  final bool edited;

  FeedComment copyWith({String? text, Reactions? reactions, bool? edited}) =>
      FeedComment(id: id, author: author, text: text ?? this.text, at: at, mine: mine, parentId: parentId, reactions: reactions ?? this.reactions, edited: edited ?? this.edited);

  static FeedComment? tryParse(Object? j) {
    if (j is! Map) return null;
    final id = _str(j['id']), text = _str(j['text'] ?? j['comment']);
    final at = DateTime.tryParse(_str(j['created_at'] ?? j['createdAt']) ?? '');
    if (id == null || text == null || at == null) return null;
    return FeedComment(
      id: id,
      author: _str(j['author'] ?? j['user_name']) ?? 'Resident',
      text: text,
      at: at.toLocal(),
      mine: j['mine'] == true,
      parentId: _str(j['parent_id'] ?? j['parentId']),
      reactions: Reactions.parse(j),
      edited: j['edited'] == true || _str(j['edited_at']) != null,
    );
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
    this.reactions = const Reactions(),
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
  final Reactions reactions;
  final int commentCount;

  /// True when [q] is in the title or the text (with [type], also in the type's name).
  bool matches(String q, {bool type = false}) => textMatches('$title\n$body${type ? '\n${this.type.label}' : ''}', q);

  FeedPost copyWith({Reactions? reactions, int? commentCount}) => FeedPost(
        id: id,
        type: type,
        createdAt: createdAt,
        title: title,
        body: body,
        badge: badge,
        images: images,
        startsAt: startsAt,
        venue: venue,
        reactions: reactions ?? this.reactions,
        commentCount: commentCount ?? this.commentCount,
      );

  // TODO(backend): the society ERP's real feed shape. Assumed, and parsed forgivingly:
  // {id, type: event|notice|thought|quick_notice, title, description, created_at (ISO), badge: important|urgent,
  //  images: [url | {url}], starts_at, venue, reactions + my_reaction (see [Reactions.parse]), comment_count}.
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
      reactions: Reactions.parse(j),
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

/// A comment's age: "Just now", "5m", "2h", "3d", "6w".
String shortTime(DateTime at, DateTime now) {
  final d = now.difference(at);
  if (d.inSeconds < 60) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  return d.inDays < 7 ? '${d.inDays}d' : '${d.inDays ~/ 7}w';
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
  /// False while the server's paths are not agreed (see [apiReady]): Community says "almost ready", nothing is asked.
  bool get ready => true;

  /// [page] counts from 1.
  Future<FeedPage> list(ClientConfig c, {FeedFilter filter = FeedFilter.all, int page = 1, int pageSize = 8});

  /// Sets the resident's reaction on [postId] (null: takes it back); the post as the server now has it.
  Future<FeedPost> react(ClientConfig c, String postId, Reaction? r);

  /// Who reacted to a post, or with [commentId] to one of its comments.
  Future<List<Reactor>> reactors(ClientConfig c, String postId, {String? commentId});

  /// Every comment and reply of a post, oldest first.
  Future<List<FeedComment>> comments(ClientConfig c, String postId);
  Future<FeedComment> addComment(ClientConfig c, String postId, String text, {String? parentId});
  Future<FeedComment> reactToComment(ClientConfig c, String postId, String commentId, Reaction? r);

  /// Only the resident's own comment.
  Future<FeedComment> editComment(ClientConfig c, String postId, String commentId, String text);

  /// Only the resident's own comment; its replies go with it. How many comments went.
  Future<int> deleteComment(ClientConfig c, String postId, String commentId);
}

/// Demo posts, until the society ERP serves a feed. Nothing here names a society: the cards wear the connected
/// one's name and logo. Images are drawn by the app (`mock://tile/<n>`); `mock://broken` stands for one that fails.
class MockFeedRepository implements FeedRepository {
  MockFeedRepository({this.delay = const Duration(milliseconds: 450), DateTime Function()? now}) : _now = now ?? DateTime.now;

  @override
  bool get ready => true;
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

  DioException _refused(String path) => DioException(requestOptions: RequestOptions(path: '/mock/feed/$path'), type: DioExceptionType.badResponse);

  int _post(String id) {
    final i = _posts.indexWhere((p) => p.id == id);
    return i < 0 ? throw _refused(id) : i;
  }

  int _comment(String postId, String id, {bool mine = false}) {
    final i = _comments[postId]?.indexWhere((m) => m.id == id) ?? -1;
    return i < 0 || (mine && !_comments[postId]![i].mine) ? throw _refused('$postId/$id') : i;
  }

  void _count(int post) => _posts[post] = _posts[post].copyWith(commentCount: _comments[_posts[post].id]?.length ?? 0);

  @override
  Future<FeedPost> react(ClientConfig c, String postId, Reaction? r) async {
    await _wait();
    final i = _post(postId);
    return _posts[i] = _posts[i].copyWith(reactions: _posts[i].reactions.withMine(r));
  }

  static const _first = ['Priya', 'Karan', 'Meera', 'Arjun', 'Sneha', 'Vikram', 'Ananya', 'Rahul', 'Kavya', 'Imran', 'Neha', 'Sanjay', 'Divya', 'Rohit', 'Farah', 'Amit'];
  static const _last = ['Nair', 'Mehta', 'Joshi', 'Shah', 'Iyer', 'Verma', 'Desai', 'Khan', 'Rao', 'Gupta', 'Das', 'Kulkarni', 'Menon'];

  @override
  Future<List<Reactor>> reactors(ClientConfig c, String postId, {String? commentId}) async {
    await _wait();
    final of = commentId == null ? _posts[_post(postId)].reactions : _comments[postId]![_comment(postId, commentId)].reactions;
    var i = 0;
    String name() {
      final n = '${_first[i % _first.length]} ${_last[(i ~/ _first.length + i) % _last.length]}';
      i++;
      return n;
    }

    return [
      if (of.mine != null) Reactor('You', of.mine!, mine: true),
      for (final r in of.top)
        for (var n = r == of.mine ? 1 : 0; n < of.count(r); n++) Reactor(name(), r),
    ];
  }

  @override
  Future<List<FeedComment>> comments(ClientConfig c, String postId) async {
    await _wait();
    return List.of(_comments[postId] ?? const []);
  }

  @override
  Future<FeedComment> addComment(ClientConfig c, String postId, String text, {String? parentId}) async {
    await _wait();
    final i = _post(postId);
    final parent = parentId == null ? null : _comments[postId]![_comment(postId, parentId)];
    final n = FeedComment(id: 'c${DateTime.now().microsecondsSinceEpoch}', author: 'You', text: text, at: _now(), mine: true, parentId: parent?.parentId ?? parent?.id);
    (_comments[postId] ??= []).add(n);
    _count(i);
    return n;
  }

  @override
  Future<FeedComment> reactToComment(ClientConfig c, String postId, String commentId, Reaction? r) async {
    await _wait();
    final i = _comment(postId, commentId), list = _comments[postId]!;
    return list[i] = list[i].copyWith(reactions: list[i].reactions.withMine(r));
  }

  @override
  Future<FeedComment> editComment(ClientConfig c, String postId, String commentId, String text) async {
    await _wait();
    final i = _comment(postId, commentId, mine: true), list = _comments[postId]!;
    return list[i] = list[i].copyWith(text: text, edited: true);
  }

  @override
  Future<int> deleteComment(ClientConfig c, String postId, String commentId) async {
    await _wait();
    _comment(postId, commentId, mine: true);
    final list = _comments[postId]!, before = list.length;
    list.removeWhere((m) => m.id == commentId || m.parentId == commentId);
    _count(_post(postId));
    return before - list.length;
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
        reactions: const Reactions({Reaction.like: 24, Reaction.love: 9, Reaction.haha: 3}),
        commentCount: 3,
      ),
      FeedPost(
        id: 'p2',
        type: PostType.notice,
        createdAt: ago(const Duration(hours: 5)),
        title: 'Clubhouse renovation: residents’ consultation',
        body: 'The managing committee plans to renovate the clubhouse and wants your say on the layout, the gym equipment and the opening hours. A short consultation runs until the end of the month: share your suggestions at the office or reply here. The final plan will be put to a vote at the next general meeting.',
        badge: PostBadge.important,
        reactions: const Reactions({Reaction.like: 17, Reaction.love: 2, Reaction.wow: 2}),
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
        reactions: const Reactions({Reaction.like: 31, Reaction.sad: 6, Reaction.angry: 3}),
        commentCount: 4,
      ),
      FeedPost(
        id: 'p4',
        type: PostType.thought,
        createdAt: ago(const Duration(hours: 8)),
        body: 'A community is like a garden: it grows well only when everyone takes a little care of it.',
        reactions: const Reactions({Reaction.like: 42, Reaction.love: 28, Reaction.wow: 1}),
        commentCount: 1,
      ),
      FeedPost(
        id: 'p5',
        type: PostType.quick,
        createdAt: ago(const Duration(minutes: 40)),
        body: 'Lift 2 in Block C is working again after maintenance.',
        reactions: const Reactions({Reaction.like: 8, Reaction.love: 1}),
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
        reactions: const Reactions({Reaction.like: 56, Reaction.love: 33, Reaction.haha: 4, Reaction.wow: 2}),
        commentCount: 11,
      ),
      FeedPost(
        id: 'p7',
        type: PostType.notice,
        createdAt: ago(const Duration(days: 2, hours: 3)),
        title: 'Parking rules for visitors',
        body: 'Visitor vehicles must use the marked bays near the main gate. Cars parked in resident slots or on the internal road will be reported to the security office.',
        reactions: const Reactions({Reaction.like: 12}),
        commentCount: 2,
      ),
      FeedPost(
        id: 'p8',
        type: PostType.quick,
        createdAt: ago(const Duration(days: 2, hours: 9)),
        body: 'Garden lights near the children’s park have been fixed.',
        reactions: const Reactions({Reaction.like: 5, Reaction.love: 2}),
      ),
      FeedPost(
        id: 'p9',
        type: PostType.thought,
        createdAt: ago(const Duration(days: 3, hours: 6)),
        body: 'Kindness costs nothing, yet it changes everything: say good morning to a neighbour today.',
        reactions: const Reactions({Reaction.like: 36, Reaction.love: 19}),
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
        reactions: const Reactions({Reaction.like: 21, Reaction.love: 7}),
        commentCount: 2,
      ),
      FeedPost(
        id: 'p11',
        type: PostType.notice,
        createdAt: ago(const Duration(days: 5)),
        title: 'Fire safety drill',
        body: 'A fire safety drill will be held in all blocks on Saturday morning. The alarm will sound for a few minutes; please follow the guidance of the volunteers and assemble at the main ground.',
        badge: PostBadge.important,
        reactions: const Reactions({Reaction.like: 14, Reaction.love: 1}),
        commentCount: 1,
      ),
      FeedPost(
        id: 'p12',
        type: PostType.quick,
        createdAt: ago(const Duration(days: 6)),
        body: 'The society office is closed on Sunday; the security desk will take messages.',
        reactions: const Reactions({Reaction.like: 3}),
      ),
    ];
    _comments['p1'] = [
      FeedComment(id: 'c1', author: 'Priya Nair', text: 'Block B is ready! 🏏', at: ago(const Duration(hours: 20)), reactions: const Reactions({Reaction.like: 4, Reaction.love: 2})),
      FeedComment(id: 'c2', author: 'Karan Mehta', text: 'What time should the players come?', at: ago(const Duration(hours: 18))),
      FeedComment(id: 'c3', author: 'Meera Joshi', text: 'I will bring the refreshments.', at: ago(const Duration(hours: 6)), reactions: const Reactions({Reaction.like: 1})),
    ];
    // Replies under the question about timing (counted like any comment).
    _comments['p6'] = [
      FeedComment(id: 'p6-q', author: 'Karan Mehta', text: 'Can we bring guests to the dinner?', at: ago(const Duration(days: 2))),
      for (final (i, t) in ['Yes, two per family.', 'Please tell the office by Friday.', 'Thank you!'].indexed)
        FeedComment(id: 'p6-r$i', parentId: 'p6-q', author: const ['Meera Joshi', 'Priya Nair', 'Karan Mehta'][i], text: t, at: ago(Duration(days: 1, hours: 10 - i))),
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
    for (final list in _comments.values) {
      list.sort((a, b) => a.at.compareTo(b.at));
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

  // TODO(backend): real endpoints. {id} is the post's id, {cid} the comment's. Assumed: react = POST {reaction: name|null}
  // returning the post or comment; reactors = GET {items: [{name, reaction, mine}]}; add = POST {text, parent_id};
  // edit = PATCH {text}; delete = DELETE returning {deleted: n} (a comment's replies go with it). The server, not the
  // app, must refuse editing or deleting someone else's comment.
  static const listPath = '/TODO/feed',
      reactPath = '/TODO/feed/{id}/react',
      reactorsPath = '/TODO/feed/{id}/reactions',
      commentsPath = '/TODO/feed/{id}/comments',
      commentPath = '/TODO/feed/{id}/comments/{cid}',
      commentReactPath = '/TODO/feed/{id}/comments/{cid}/react';

  @override
  bool get ready => apiReady(listPath);

  ClientApiClient _api(ClientConfig c) => _apis.putIfAbsent('${c.clientId} ${c.baseUrl}', () => ClientApiClient(c, store, refresh: (s) => refresh(c, s)));

  static String _at(String path, String id, [String cid = '']) => path.replaceFirst('{id}', Uri.encodeComponent(id)).replaceFirst('{cid}', Uri.encodeComponent(cid));

  static FeedComment _one(Object? j) => FeedComment.tryParse(j) ?? (throw const FormatException('feed: no comment in the response'));

  static List<Object?> _items(Object? j) {
    final raw = j is Map ? j['items'] : j;
    return raw is List ? raw : (throw const FormatException('feed: no list in the response'));
  }

  @override
  Future<FeedPage> list(ClientConfig c, {FeedFilter filter = FeedFilter.all, int page = 1, int pageSize = 8}) async {
    final r = await _api(c).dio.get<Object?>(listPath, queryParameters: {'page': page, 'page_size': pageSize, if (filter != FeedFilter.all) 'filter': filter.name});
    return FeedPage.parse(r.data, pageSize: pageSize);
  }

  @override
  Future<FeedPost> react(ClientConfig c, String postId, Reaction? r) async {
    final res = await _api(c).dio.post<Object?>(_at(reactPath, postId), data: {'reaction': r?.name});
    return FeedPost.tryParse(res.data) ?? (throw const FormatException('feed: no post in the reaction response'));
  }

  @override
  Future<List<Reactor>> reactors(ClientConfig c, String postId, {String? commentId}) async {
    final res = await _api(c).dio.get<Object?>(_at(reactorsPath, postId), queryParameters: {'comment_id': ?commentId});
    return [for (final j in _items(res.data)) ?Reactor.tryParse(j)];
  }

  @override
  Future<List<FeedComment>> comments(ClientConfig c, String postId) async {
    final res = await _api(c).dio.get<Object?>(_at(commentsPath, postId));
    return [for (final j in _items(res.data)) ?FeedComment.tryParse(j)];
  }

  @override
  Future<FeedComment> addComment(ClientConfig c, String postId, String text, {String? parentId}) async {
    final res = await _api(c).dio.post<Object?>(_at(commentsPath, postId), data: {'text': text, 'parent_id': ?parentId});
    return _one(res.data);
  }

  @override
  Future<FeedComment> reactToComment(ClientConfig c, String postId, String commentId, Reaction? r) async {
    final res = await _api(c).dio.post<Object?>(_at(commentReactPath, postId, commentId), data: {'reaction': r?.name});
    return _one(res.data);
  }

  @override
  Future<FeedComment> editComment(ClientConfig c, String postId, String commentId, String text) async {
    final res = await _api(c).dio.patch<Object?>(_at(commentPath, postId, commentId), data: {'text': text});
    return _one(res.data);
  }

  @override
  Future<int> deleteComment(ClientConfig c, String postId, String commentId) async {
    final res = await _api(c).dio.delete<Object?>(_at(commentPath, postId, commentId));
    final n = res.data is Map ? _int((res.data as Map)['deleted']) : 0;
    return n > 0 ? n : 1;
  }
}
