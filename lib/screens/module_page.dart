import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/styles.dart';
import '../tenant/module_data.dart';
import '../tenant/permissions.dart';
import '../theme/tokens.dart';
import '../widgets/app_page.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import 'feed_cards.dart';
import 'modules.dart' show SoonCard;

/// A module's inner screen on its [LoadController]: it loads when opened and shows, in turn, "almost ready" (the
/// server's path is not agreed), a skeleton, the error with Retry, "nothing yet", or [content]. Pull down loads again.
class LoadedPage<T> extends StatefulWidget {
  const LoadedPage({
    super.key,
    required this.module,
    required this.controller,
    required this.content,
    required this.isEmpty,
    required this.emptyTitle,
    required this.emptySub,
    required this.soonSub,
    this.sub,
    this.footer,
  });
  final AppModule module;
  final LoadController<T> Function(AppState s) controller;
  final List<Widget> Function(BuildContext context, T data) content;
  final bool Function(T data) isEmpty;
  final String emptyTitle, emptySub, soonSub;

  /// Under the title; the module's own line by default.
  final String? sub;
  final Widget? footer;

  @override
  State<LoadedPage<T>> createState() => _LoadedPageState<T>();
}

class _LoadedPageState<T> extends State<LoadedPage<T>> {
  @override
  void initState() {
    super.initState();
    // After the first frame: loading tells the app's listeners, which must not happen while the tree builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller(AppScope.of(context)).load().ignore();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.controller(AppScope.of(context));
    return ListenableBuilder(
      listenable: l,
      builder: (context, _) {
        final c = context.tokens;
        final data = l.data;
        final List<Widget> body;
        if (l.soon) {
          body = [SoonCard(icon: widget.module.icon, title: '${widget.module.title} is almost ready', sub: widget.soonSub)];
        } else if (data == null && l.err != null) {
          body = [
            Glass(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.err!, style: Txt.body(c.sub, w: w600)),
                LinkBtn(bold: 'Retry', top: 10, align: Alignment.centerLeft, onTap: () => l.load(refresh: true)),
              ]),
            ),
          ];
        } else if (data == null) {
          body = [for (var i = 0; i < 2; i++) const Padding(padding: EdgeInsets.only(bottom: 12), child: SkeletonCard())];
        } else if (widget.isEmpty(data)) {
          body = [
            Glass(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.emptyTitle, style: Txt.title(c.ink)),
                const SizedBox(height: 4),
                Text(widget.emptySub, style: Txt.sub(c.sub)),
              ]),
            ),
          ];
        } else {
          body = widget.content(context, data);
        }
        return InnerPage(
          title: widget.module.title,
          sub: widget.sub ?? widget.module.sub,
          footer: widget.footer,
          onRefresh: () async {
            await l.load(refresh: true);
            if (l.err != null) throw StateError('${widget.module.key} not loaded');
          },
          children: body,
        );
      },
    );
  }
}
