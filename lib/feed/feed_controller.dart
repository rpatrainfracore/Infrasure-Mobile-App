import 'package:flutter/foundation.dart';

import '../tenant/client.dart';
import 'feed.dart';

/// The Community screen's state: the posts of the connected society, the chosen chip, paging, reactions and comments.
/// Loads only when the screen is opened ([open]); a different society starts over.
class FeedController extends ChangeNotifier {
  FeedController(this.repo);
  final FeedRepository repo;

  static const pageSize = 8;

  FeedFilter filter = FeedFilter.all;
  List<FeedPost> posts = [];

  /// First page on its way (a skeleton shows), or the next one ([loadingMore]).
  bool loading = false, loadingMore = false, hasMore = false;

  /// The first page failed ([error] empty list), or a later one ([moreError]).
  bool error = false, moreError = false;

  /// A pull to refresh failed while posts were showing: they stay, and the screen says so once.
  bool refreshFailed = false;
  bool _loaded = false;

  ClientConfig? _client;
  int _page = 1, _run = 0; // _run: a newer load makes older answers stale

  bool get empty => _loaded && !loading && !error && posts.isEmpty;

  /// Every post of the society, for search; null until [loadAll] has them. [allFailed]: it could not, and has none.
  // shortcut: search runs on the phone over up to [searchPages] pages; use a server search endpoint once there is one.
  List<FeedPost>? all;
  bool allFailed = false;
  int _allRun = 0;
  static const searchPageSize = 50, searchPages = 10;

  Future<void> loadAll([ClientConfig? c]) async {
    c ??= _client;
    if (c == null) return;
    _client ??= c;
    final run = ++_allRun;
    allFailed = false;
    notifyListeners();
    try {
      final out = <FeedPost>[];
      final seen = <String>{};
      for (var page = 1; page <= searchPages; page++) {
        final p = await repo.list(c, page: page, pageSize: searchPageSize);
        if (run != _allRun) return;
        out.addAll(p.posts.where((x) => seen.add(x.id)));
        if (!p.hasMore) break;
      }
      all = out;
    } catch (e) {
      if (run != _allRun) return;
      debugPrint('Posts to search not loaded: $e');
      allFailed = all == null;
    }
    notifyListeners();
  }

  /// The screen opened for [c]: loads the first page if none was loaded for this society.
  Future<void> open(ClientConfig c) async {
    if (_client?.clientId == c.clientId && (_loaded || loading)) return;
    _client = c;
    await _first();
  }

  /// Pull to refresh (and Retry): the first page again.
  Future<void> refresh() async {
    if (_client != null) await _first(keep: true);
  }

  Future<void> setFilter(FeedFilter f) async {
    if (f == filter) return;
    filter = f;
    if (_client != null) await _first();
  }

  Future<void> _first({bool keep = false}) async {
    final c = _client!;
    final run = ++_run;
    loading = true;
    error = moreError = loadingMore = refreshFailed = false;
    if (!keep) {
      posts = [];
      hasMore = false;
      _loaded = false;
    }
    notifyListeners();
    try {
      final p = await repo.list(c, filter: filter, page: 1, pageSize: pageSize);
      if (run != _run) return;
      posts = p.posts;
      hasMore = p.hasMore;
      _page = 1;
      _loaded = true;
    } catch (e) {
      if (run != _run) return;
      debugPrint('Feed not loaded: $e');
      error = posts.isEmpty;
      _loaded = posts.isNotEmpty;
      refreshFailed = posts.isNotEmpty;
    }
    loading = false;
    notifyListeners();
  }

  /// Near the end of the list: the next page, once at a time.
  Future<void> loadMore() async {
    final c = _client;
    if (c == null || !hasMore || loading || loadingMore || error) return;
    final run = _run;
    loadingMore = true;
    moreError = false;
    notifyListeners();
    try {
      final p = await repo.list(c, filter: filter, page: _page + 1, pageSize: pageSize);
      if (run != _run) return;
      final seen = posts.map((x) => x.id).toSet();
      posts = [...posts, ...p.posts.where((x) => seen.add(x.id))];
      hasMore = p.hasMore;
      _page++;
    } catch (e) {
      if (run != _run) return;
      debugPrint('More of the feed not loaded: $e');
      moreError = true;
    }
    loadingMore = false;
    notifyListeners();
  }

  /// The post in the feed and in what search holds.
  void _replace(FeedPost p) {
    List<FeedPost> put(List<FeedPost> l) => [for (final x in l) x.id == p.id ? p : x];
    posts = put(posts);
    if (all != null) all = put(all!);
    notifyListeners();
  }

  FeedPost? post(String id) => posts.where((p) => p.id == id).firstOrNull ?? all?.where((p) => p.id == id).firstOrNull;

  /// Gives or takes back [r] on a post: shown at once, undone if the server refuses. False when it was undone.
  Future<bool> toggle(String postId, Reaction r) async {
    final c = _client, before = post(postId);
    if (c == null || before == null) return false;
    final after = before.toggled(r);
    _replace(after);
    try {
      final server = await repo.react(c, postId, r, on: after.reacted(r));
      final now = post(postId);
      if (now != null) _replace(now.copyWith(likes: server.likes, loves: server.loves, liked: server.liked, loved: server.loved));
      return true;
    } catch (e) {
      debugPrint('Reaction not saved: $e');
      final now = post(postId);
      if (now != null) _replace(now.copyWith(likes: before.likes, loves: before.loves, liked: before.liked, loved: before.loved));
      return false;
    }
  }

  /// The comments of a post (throws if they cannot be loaded; the sheet says so).
  Future<List<FeedComment>> comments(String postId) {
    final c = _client;
    if (c == null) return Future.value(const []);
    return repo.comments(c, postId);
  }

  /// Adds the resident's comment; the post's count follows. Null when it could not be sent.
  Future<FeedComment?> addComment(String postId, String text) async {
    final c = _client, t = text.trim();
    if (c == null || t.isEmpty) return null;
    try {
      final n = await repo.addComment(c, postId, t);
      final p = post(postId);
      if (p != null) _replace(p.copyWith(commentCount: p.commentCount + 1));
      return n;
    } catch (e) {
      debugPrint('Comment not sent: $e');
      return null;
    }
  }

  /// Leaving the society: nothing of its feed stays.
  void reset() {
    _run++;
    _allRun++;
    all = null;
    allFailed = false;
    _client = null;
    filter = FeedFilter.all;
    posts = [];
    loading = loadingMore = hasMore = error = moreError = refreshFailed = _loaded = false;
    _page = 1;
    notifyListeners();
  }
}
