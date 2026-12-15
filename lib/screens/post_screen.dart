import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/styles.dart';
import '../theme/tokens.dart';
import '../widgets/app_page.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import 'feed_cards.dart';

/// `/community/post/:id` — one post of the society's feed on its own screen, with its photos, reactions and comments.
/// Opened by a search result, and by a link (a push notification) with the feed not loaded yet.
class PostScreen extends StatefulWidget {
  const PostScreen({super.key, required this.id});
  final String id;
  @override
  State<PostScreen> createState() => _PostScreenState();
}

class _PostScreenState extends State<PostScreen> {
  bool _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    final s = AppScope.of(context);
    if (s.feed.post(widget.id) == null) WidgetsBinding.instance.addPostFrameCallback((_) => s.feed.loadAll(s.client));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.tokens;
    return ListenableBuilder(
      listenable: s.feed,
      builder: (context, _) {
        final post = s.feed.post(widget.id);
        if (post != null) return InnerPage(title: post.title.isEmpty ? 'Post' : post.title, children: [FeedCard(post, key: ValueKey(post.id))]);
        final failed = s.feed.allFailed;
        return InnerPage(title: 'Post', children: [
          Glass(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              Text(failed ? 'Couldn’t load this post' : (s.feed.all == null ? 'Loading…' : 'This post is no longer there'), textAlign: TextAlign.center, style: Txt.body(c.ink, w: w700)),
              if (failed) LinkBtn(bold: 'Retry', top: 12, onTap: () => s.feed.loadAll(s.client)),
            ]),
          ),
        ]);
      },
    );
  }
}
