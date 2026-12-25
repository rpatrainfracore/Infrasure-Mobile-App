import 'package:flutter/widgets.dart';

import '../app/app_state.dart';
import '../theme/tokens.dart';
import '../core/styles.dart';
import 'app_page.dart';
import 'refresh_wrapper.dart';

/// `.auth`: flex column, vertically centred, min-height 100%, padding 28 24.
class AuthPage extends StatelessWidget {
  const AuthPage({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppPage(
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Padding(
              padding: authPad + EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
              child: Center(
                child: SizedBox(
                  width: double.infinity,
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.page`: a tab's scrolling block, with room for the floating tab bar; [id] is the tab (its scroll is kept).
class MainPage extends StatelessWidget {
  const MainPage({super.key, required this.id, required this.children, this.onRefresh});
  final String id;
  final List<Widget> children;

  /// What a pull to refresh loads besides the modules and the society's settings (the page's own data).
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) => RefreshWrapper(
        onRefresh: onRefresh,
        edge: MediaQuery.paddingOf(context).top + RefreshWrapper.gap, // the room between the status bar and the heading
        child: SingleChildScrollView(
          controller: AppScope.of(context).scrolls[id],
          padding: pagePad + MediaQuery.paddingOf(context), // the status bar above, the navigation bar below
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      );
}

/// `.auth h1` and `.auth p`.
class AuthHead extends StatelessWidget {
  const AuthHead(this.title, this.text, {super.key});
  final String title, text;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(noOrphan(title), style: Txt.display(c.ink)),
      const SizedBox(height: 8),
      Text(noOrphan(text), style: Txt.body(c.sub)),
      const SizedBox(height: 30),
    ]);
  }
}

/// `.or` divider: "or continue with".
class OrDivider extends StatelessWidget {
  const OrDivider(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final line = Expanded(child: Container(height: 1, color: c.divider));
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 18),
      child: Row(children: [
        line,
        const SizedBox(width: 12),
        Text(text, style: Txt.sub(c.sub, w: w600)),
        const SizedBox(width: 12),
        line,
      ]),
    );
  }
}

/// `.divline`
class DivLine extends StatelessWidget {
  const DivLine({super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 22),
        height: 1,
        color: context.tokens.divider,
      );
}

/// `.sec` form section heading.
class Sec extends StatelessWidget {
  const Sec(this.text, {super.key, this.top = 26});
  final String text;
  final double top;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(4, top, 4, 14),
        child: Text(text.toUpperCase(), style: Txt.eyebrow(context.tokens.primaryInk)),
      );
}
