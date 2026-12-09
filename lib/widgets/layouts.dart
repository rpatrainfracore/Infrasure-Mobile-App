import 'package:flutter/widgets.dart';

import '../app/app_state.dart';
import '../core/colors.dart';
import '../core/styles.dart';

/// `.auth`: flex column, vertically centred, min-height 100%, padding 28 24.
class AuthPage extends StatelessWidget {
  const AuthPage({super.key, required this.id, required this.children});
  final String id;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        controller: s.scrolls[id],
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Padding(
            padding: authPad,
            child: Center(
              child: SizedBox(
                width: double.infinity,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.page`: scrolling block with room for the floating tab bar.
class MainPage extends StatelessWidget {
  const MainPage({super.key, required this.id, required this.children});
  final String id;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        controller: AppScope.of(context).scrolls[id],
        padding: pagePad,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

/// `.auth h1` (+`.sm`) and `.auth p`.
class AuthHead extends StatelessWidget {
  const AuthHead(this.title, this.text, {super.key, this.small = false});
  final String title, text;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: ts(small ? 28 : 34, w: w700, c: c.ink, ls: -.035)),
      const SizedBox(height: 8),
      Text(text, style: ts(16, c: c.muted, h: 1.5)),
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
    final c = AppColors.of(context);
    final line = Expanded(child: Container(height: 1, color: mix(c.muted, .35)));
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 18),
      child: Row(children: [
        line,
        const SizedBox(width: 12),
        Text(text, style: ts(13, w: w600, c: c.muted)),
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
        color: mix(AppColors.of(context).muted, .3),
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
        child: Text(text.toUpperCase(), style: ts(12, w: w700, c: AppColors.of(context).accentInk, ls: .14)),
      );
}
