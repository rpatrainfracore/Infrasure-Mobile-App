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

  /// The server's feed is not there yet: Community says "almost ready", no calls.
  bool get soon => !repo.ready;

  bool get empty => _loaded && !loading && !error && posts.isEmpty;

  /// Every post of the society, for search; null until [loadAll] has them. [allFailed]: it could not, and has none.
  // shortcut: search runs on the phone over up to [searchPages] pages; use a server search endpoint once there is one.
  List<FeedPost>? all;
  bool allFailed = false;
  int _allRun = 0;
  static const searchPageSize = 50, searchPages = 10;

  Future<void> loadAll([ClientConfig? c]) async {
    c ??= _client;
    if (c == null || soon) return;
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
    if (soon) return;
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

  final _reactRuns = <String, int>{}; // only the latest tap's answer may settle a post

  /// Sets the resident's reaction on a post (null: takes it back): shown at once, undone if the server refuses.
  /// False when it was undone.
  Future<bool> react(String postId, Reaction? r) async {
    final c = _client, before = post(postId);
    if (c == null || before == null) return false;
    final run = _reactRuns[postId] = (_reactRuns[postId] ?? 0) + 1;
    _replace(before.copyWith(reactions: before.reactions.withMine(r)));
    Reactions? settled;
    var ok = true;
    try {
      settled = (await repo.react(c, postId, r)).reactions;
    } catch (e) {
      debugPrint('Reaction not saved: $e');
      settled = before.reactions;
      ok = false;
    }
    final now = post(postId);
    if (now != null && _reactRuns[postId] == run) _replace(now.copyWith(reactions: settled));
    return ok;
  }

  /// The comments of a post (throws if they cannot be loaded; the sheet says so).
  Future<List<FeedComment>> comments(String postId) {
    final c = _client;
    if (c == null) return Future.value(const []);
    return repo.comments(c, postId);
  }

  /// Who reacted (throws if it cannot be loaded).
  Future<List<Reactor>> reactors(String postId, {String? commentId}) {
    final c = _client;
    if (c == null) return Future.value(const []);
    return repo.reactors(c, postId, commentId: commentId);
  }

  /// A comment call that may fail: null when it did.
  Future<T?> _try<T>(String what, Future<T> Function(ClientConfig c) call) async {
    final c = _client;
    if (c == null) return null;
    try {
      return await call(c);
    } catch (e) {
      debugPrint('$what: $e');
      return null;
    }
  }

  void _moveCount(String postId, int by) {
    final p = post(postId);
    if (p != null) _replace(p.copyWith(commentCount: (p.commentCount + by).clamp(0, 1 << 30)));
  }

  /// Adds the resident's comment (or reply to [parentId]); the post's count follows. Null when it could not be sent.
  Future<FeedComment?> addComment(String postId, String text, {String? parentId}) async {
    final t = text.trim();
    if (t.isEmpty) return null;
    final n = await _try('Comment not sent', (c) => repo.addComment(c, postId, t, parentId: parentId));
    if (n != null) _moveCount(postId, 1);
    return n;
  }

  Future<FeedComment?> reactToComment(String postId, String commentId, Reaction? r) => _try('Reaction not saved', (c) => repo.reactToComment(c, postId, commentId, r));

  Future<FeedComment?> editComment(String postId, String commentId, String text) async {
    final t = text.trim();
    if (t.isEmpty) return null;
    return _try('Comment not edited', (c) => repo.editComment(c, postId, commentId, t));
  }

  /// False when it could not be deleted.
  Future<bool> deleteComment(String postId, String commentId) async {
    final n = await _try('Comment not deleted', (c) => repo.deleteComment(c, postId, commentId));
    if (n != null) _moveCount(postId, -n);
    return n != null;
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
