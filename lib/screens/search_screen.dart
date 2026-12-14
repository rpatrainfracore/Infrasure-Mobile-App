import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/app_state.dart';
import '../core/styles.dart';
import '../feed/feed.dart';
import '../tenant/demo_resident.dart';
import '../theme/tokens.dart';
import '../widgets/bits.dart';
import '../widgets/controls.dart';
import '../widgets/layouts.dart';
import 'feed_cards.dart';
import 'home_screen.dart';

const _postIcons = {PostType.event: 'cal', PostType.notice: 'news', PostType.thought: 'quote', PostType.quick: 'megaphone'};

/// Post results shown at once; typing more narrows them.
const _maxPosts = 20;

/// `#search` — full screen, from Home's magnifier: services, household and the society's posts, as you type. A post
/// opens here (Back returns to the results); a service or person opens its screen.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _q = TextEditingController();
  final _focus = FocusNode();
  bool _on = false;

  /// The screen stays mounted while hidden, so each opening starts it afresh here.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = AppScope.of(context);
    final on = s.current == 'search';
    if (on == _on) return;
    _on = on;
    if (!on) return;
    _q.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_on) return;
      s.loadRecent();
      s.feed.loadAll(s.client);
      _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _q.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([s.feed, _q]),
      builder: (context, _) {
        final post = s.searchPost == null ? null : s.feed.post(s.searchPost!);
        if (post != null) {
          return MainPage(id: 'search', children: [BackBtn(onTap: () => s.openSearchPost(null)), FeedCard(post, key: ValueKey(post.id))]);
        }
        final q = _q.text.trim();
        return MainPage(id: 'search', children: [
          BackBtn(onTap: () => s.show(s.backTo)),
          const PageHead('Search', 'Find services, people and more'),
          GlassField(controller: _q, focusNode: _focus, icon: 'search', hint: 'Try “maintenance”', action: TextInputAction.search, onSubmit: () => s.addRecent(_q.text)),
          if (q.isEmpty) ..._idle(context, s) else ..._results(context, s, q),
        ]);
      },
    );
  }

  /// Nothing typed: the recent searches, or what can be searched.
  List<Widget> _idle(BuildContext context, AppState s) {
    if (s.recent.isEmpty) return const [_Message('Search your society', 'Services, your household and community posts.')];
    return [
      Row(children: [
        const Expanded(child: Eyebrow('Recent searches', top: 0)),
        LinkBtn(bold: 'Clear', top: 0, onTap: s.clearRecent),
      ]),
      for (final r in s.recent)
        _Result(
          icon: 'clock',
          title: r,
          onTap: () {
            _q.value = TextEditingValue(text: r, selection: TextSelection.collapsed(offset: r.length));
            s.addRecent(r);
          },
        ),
    ];
  }

  List<Widget> _results(BuildContext context, AppState s, String q) {
    final c = context.tokens;
    final found = [for (final x in services) if (textMatches('${x.$2} ${x.$3}', q)) x];
    final people = [for (final (name, relation) in DemoResidentData.household) if (textMatches('$name $relation', q)) (name, relation)];
    final posts = [...?s.feed.all?.where((p) => p.matches(q))];
    final failed = s.feed.allFailed;
    final loading = s.client != null && s.feed.all == null && !failed;

    void open(VoidCallback go) {
      s.addRecent(q);
      go();
    }

    return [
      if (found.isNotEmpty) const Eyebrow('Services', top: 0),
      for (final (icon, name, sub) in found)
        _Result(icon: icon, title: name, sub: sub, onTap: () => open(() => name == 'Maintenance' ? s.go('maintenance') : s.toast('Coming soon — we’re working on it'))),
      if (people.isNotEmpty) const Eyebrow('People', top: 6),
      for (final (name, relation) in people) _Result(icon: 'user', title: name, sub: 'Household · $relation', onTap: () => open(() => _household(s))),
      if (posts.isNotEmpty || loading || failed) const Eyebrow('Community posts', top: 6),
      for (final p in posts.take(_maxPosts))
        _Result(
          icon: _postIcons[p.type]!,
          title: p.title.isEmpty ? p.body : p.title,
          sub: '${p.type.label} · ${relativeTime(p.createdAt, DateTime.now())}',
          onTap: () => open(() => s.openSearchPost(p.id)),
        ),
      if (posts.length > _maxPosts) Text('Showing the first $_maxPosts posts. Type more to narrow them down.', textAlign: TextAlign.center, style: Txt.sub(c.sub)),
      if (loading) Text('Searching posts…', textAlign: TextAlign.center, style: Txt.sub(c.sub)),
      if (failed) LinkBtn(plain: 'Couldn’t search the posts. ', bold: 'Retry', top: 0, onTap: s.feed.loadAll),
      if (found.isEmpty && people.isEmpty && posts.isEmpty && !loading && !failed) _Message('No results for “$q”', 'Check the spelling or try another word.'),
    ];
  }

  /// The household is at the end of Profile: open it there.
  void _household(AppState s) {
    s.show('profile');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final sc = s.scrolls['profile']!;
      if (sc.hasClients) sc.jumpTo(sc.position.maxScrollExtent);
    });
  }
}

class _Result extends StatelessWidget {
  const _Result({required this.icon, required this.title, this.sub, required this.onTap});
  final String icon, title;
  final String? sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: ItemCard(leading: Ico(icon), title: title, titleLines: 2, sub: sub, chev: true, onTap: onTap),
      );
}

class _Message extends StatelessWidget {
  const _Message(this.title, this.sub);
  final String title, sub;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36),
      child: Column(children: [
        Text(noOrphan(title), textAlign: TextAlign.center, style: Txt.body(c.ink, w: w700)),
        const SizedBox(height: 4),
        Text(noOrphan(sub), textAlign: TextAlign.center, style: Txt.sub(c.sub)),
      ]),
    );
  }
}
