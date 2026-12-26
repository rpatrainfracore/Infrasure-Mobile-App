import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../tenant/module_data.dart';
import '../tenant/permissions.dart';
import '../theme/tokens.dart';
import '../widgets/app_page.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../theme/tones.dart';
import '../widgets/controls.dart';
import '../widgets/pill.dart';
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
      builder: (context, _) => InnerPage(
        title: widget.module.title,
        sub: widget.sub ?? widget.module.sub,
        footer: widget.footer,
        onRefresh: () => refreshLoaded(l),
        children: loadedBody(context, l, module: widget.module, isEmpty: widget.isEmpty, emptyTitle: widget.emptyTitle, emptySub: widget.emptySub, soonSub: widget.soonSub, content: widget.content),
      ),
    );
  }
}

/// Pull to refresh: loads again, and throws when it could not (the page then says so).
Future<void> refreshLoaded(LoadController<Object?> l) async {
  await l.load(refresh: true);
  if (l.err != null) throw StateError('not loaded');
}

/// What a loaded screen shows for the state of [l]: "almost ready", the error with Retry, a skeleton, "nothing yet", or
/// [content] once there is data.
List<Widget> loadedBody<T>(
  BuildContext context,
  LoadController<T> l, {
  required AppModule module,
  required bool Function(T data) isEmpty,
  required String emptyTitle,
  required String emptySub,
  required String soonSub,
  required List<Widget> Function(BuildContext context, T data) content,
}) {
  final c = context.tokens;
  final data = l.data;
  if (l.soon) return [SoonCard(icon: module.icon, title: '${module.title} is almost ready', sub: soonSub)];
  if (data == null && l.err != null) {
    return [
      Glass(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l.err!, style: Txt.body(c.sub, w: w600)),
          LinkBtn(bold: 'Retry', top: 10, align: Alignment.centerLeft, onTap: () => l.load(refresh: true)),
        ]),
      ),
    ];
  }
  if (data == null) return [for (var i = 0; i < 2; i++) const Padding(padding: EdgeInsets.only(bottom: 12), child: SkeletonCard())];
  if (isEmpty(data)) {
    return [
      Glass(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(emptyTitle, style: Txt.title(c.ink)),
          const SizedBox(height: 4),
          Text(emptySub, style: Txt.sub(c.sub)),
        ]),
      ),
    ];
  }
  return content(context, data);
}

/// A card of label and value rows, a hairline between them.
class FactCard extends StatelessWidget {
  const FactCard(this.facts, {super.key});
  final List<Fact> facts;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Glass(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: Column(children: [
        for (final (i, (label, value)) in facts.indexed)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(border: i == facts.length - 1 ? null : Border(bottom: BorderSide(color: c.divider, width: borderPx(context)))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Flexible(child: Text(label, style: Txt.body(c.sub))),
              const SizedBox(width: 16),
              Flexible(child: Text(value, textAlign: TextAlign.right, style: Txt.body(c.ink, w: w700))),
            ]),
          ),
      ]),
    );
  }
}

/// Each group's heading and card.
List<Widget> factGroupWidgets(List<FactGroup> groups) => [
      for (final g in groups) ...[H3(g.title), FactCard(g.facts)],
    ];

/// A status word as a pill, at most a third of a phone wide (a long one is cut short).
class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) => ConstrainedBox(constraints: const BoxConstraints(maxWidth: 120), child: TonePill(status, statusTone(status)));
}

/// The colour of a status word a server sends ("Active", "Cancelled", "Pending approval"...): red for a no, amber for
/// waiting or over, green for a yes or running, blue for anything else.
Tone statusTone(String status) {
  final s = status.toLowerCase();
  if (RegExp(r'cancel|reject|declin|denied|fail').hasMatch(s)) return Tone.red;
  if (RegExp(r'pend|wait|hold|expir|vacat|terminat|ended|inactive|former|past|left').hasMatch(s)) return Tone.amber;
  return RegExp(r'active|current|live|ongoing|confirm|approv|accept|complet|done|paid').hasMatch(s) ? Tone.green : Tone.blue;
}
