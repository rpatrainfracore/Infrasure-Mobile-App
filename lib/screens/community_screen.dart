import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../app/shell.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../feed/feed.dart';
import '../feed/feed_controller.dart';
import '../theme/tokens.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/pressable.dart';
import '../widgets/refresh_wrapper.dart';
import 'feed_cards.dart';
import 'notifications_screen.dart';

/// `#community` — the society's feed: events, notices, daily thoughts and quick notices, with filter chips, pull to
/// refresh, paging, skeletons, an empty state and an error with Retry. Loads when the tab is opened. The magnifier
/// beside the title searches the posts (title, text, type) within the chosen chip.
class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});
  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  final _searchFocus = FocusNode();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = AppScope.of(context);
    if (TabIndex.of(context) != 1 || s.client == null || s.session == null) return; // not the tab showing
    final c = s.client!;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) s.feed.open(c);
    });
  }

  @override
  void dispose() {
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final feed = s.feed;
    return ListenableBuilder(
      listenable: Listenable.merge([feed, s.postQuery]),
      builder: (context, _) {
        // Header, then the posts (or skeletons / the state card), then the paging footer.
        final q = s.postSearch ? s.postQuery.text.trim() : '';
        final searching = q.isNotEmpty;
        final posts = searching ? [...?feed.all?.where((p) => feed.filter.matches(p.type) && p.matches(q, type: true))] : feed.posts;
        final soon = feed.soon;
        final failed = !soon && (searching ? feed.allFailed : feed.error);
        // Also before the first load starts: no blank flash.
        final skeletons = !soon && (searching ? feed.all == null && !failed : posts.isEmpty && !failed && !feed.empty);
        final none = searching ? !skeletons && !failed && posts.isEmpty : feed.empty;
        final state = soon || (!skeletons && (failed || none));
        final n = skeletons ? 3 : (state ? 1 : posts.length);
        final footer = !searching && !skeletons && !state && (feed.loadingMore || feed.moreError);
        Future<void> retry() => searching ? feed.loadAll() : feed.refresh();
        Future<void> pull() async {
          await retry();
          if (searching ? feed.allFailed : feed.error) throw StateError('posts not loaded');
        }

        return RefreshWrapper(
          onRefresh: pull,
          edge: MediaQuery.paddingOf(context).top + RefreshWrapper.gap, // the room between the status bar and the heading
          child: NotificationListener<ScrollNotification>(
            onNotification: (note) {
              if (!searching && note.metrics.axis == Axis.vertical && note.metrics.extentAfter < 700) feed.loadMore();
              return false;
            },
            child: CustomScrollView(
              controller: s.scrolls['community'],
              slivers: [
                SliverPadding(
                  padding: pagePad + MediaQuery.paddingOf(context),
                  sliver: SliverList.builder(
                    itemCount: 1 + n + (footer ? 1 : 0),
                    itemBuilder: (context, i) {
                      if (i == 0) return _Head(app: s, name: ClientScope.nameOf(context), searchFocus: _searchFocus);
                      if (i > n) return _Footer(feed: feed);
                      final Widget w;
                      if (soon) {
                        w = _Notice(icon: 'news', title: 'Community is almost ready', sub: 'Posts from ${ClientScope.nameOf(context)} will show up here soon.');
                      } else if (skeletons) {
                        w = const SkeletonCard();
                      } else if (failed) {
                        w = _Notice(icon: 'warn', title: 'Couldn’t load updates', sub: 'Check your connection and try again.', retry: retry);
                      } else if (none && searching) {
                        w = _Notice(icon: 'search', title: 'No results for “$q”', sub: feed.filter == FeedFilter.all ? 'Check the spelling or try another word.' : 'Try another word, or the All filter.');
                      } else if (none) {
                        w = _Notice(icon: 'news', title: 'No updates yet', sub: 'Posts from ${ClientScope.nameOf(context)} will show up here.');
                      } else {
                        w = FeedCard(posts[i - 1], key: ValueKey(posts[i - 1].id));
                      }
                      return Padding(padding: const EdgeInsets.only(bottom: 14), child: w);
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Head extends StatelessWidget {
  const _Head({required this.app, required this.name, required this.searchFocus});
  final AppState app;
  final String name;
  final FocusNode searchFocus;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final feed = app.feed;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHead(
        'Community',
        'What’s happening in $name',
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          GlassIconButton(
            app.postSearch ? 'close' : 'search',
            label: app.postSearch ? 'Close search' : 'Search posts',
            onTap: () {
              final on = !app.postSearch;
              app.setPostSearch(on);
              if (on) WidgetsBinding.instance.addPostFrameCallback((_) => searchFocus.requestFocus());
            },
          ),
          const SizedBox(width: 8),
          const NotificationBell(),
        ]),
      ),
      if (app.postSearch) GlassField(controller: app.postQuery, focusNode: searchFocus, icon: 'search', hint: 'Search posts', action: TextInputAction.search, mb: 12),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(children: [
          for (final f in FeedFilter.values) ...[
            _Chip(f.label, on: feed.filter == f, onTap: () {
              final sc = app.scrolls['community']!;
              if (sc.hasClients) sc.jumpTo(0);
              feed.setFilter(f);
            }),
            const SizedBox(width: 8),
          ],
        ]),
      ),
      if (feed.refreshFailed)
        Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 0), child: Text('Couldn’t refresh. Pull down to try again.', style: Txt.sub(c.danger))),
      const SizedBox(height: 16),
    ]);
  }
}

/// A filter chip: the chosen one wears the brand's control colour (wash, edge and ink).
class _Chip extends StatelessWidget {
  const _Chip(this.label, {required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Pressable(
      onTap: onTap,
      haptic: Haptic.click,
      scale: .95,
      ms: 200,
      child: Semantics(
        selected: on,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Ease.css,
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? c.controlTint : c.orbFill,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? c.control : c.glassBorder, width: on ? 1.5 : 1),
          ),
          child: Text(label, style: Txt.sub(on ? c.controlInk : c.sub, w: w700)),
        ),
      ),
    );
  }
}

/// Empty and error states, on a glass card.
class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.title, required this.sub, this.retry});
  final String icon, title, sub;
  final Future<void> Function()? retry;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Glass(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
      child: Column(children: [
        Ico(icon, size: 56),
        const SizedBox(height: 16),
        Text(title, textAlign: TextAlign.center, style: Txt.title(c.ink)),
        const SizedBox(height: 6),
        Text(noOrphan(sub), textAlign: TextAlign.center, style: Txt.body(c.sub)),
        if (retry != null) ...[const SizedBox(height: 20), PrimaryBtn('Retry', onTap: retry)],
      ]),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.feed});
  final FeedController feed;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    if (feed.moreError) {
      return Padding(padding: const EdgeInsets.only(bottom: 8), child: LinkBtn(plain: 'Couldn’t load more. ', bold: 'Retry', top: 0, onTap: feed.loadMore));
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: c.primaryInk))),
    );
  }
}
