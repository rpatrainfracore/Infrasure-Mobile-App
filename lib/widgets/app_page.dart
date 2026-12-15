import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/styles.dart';
import '../theme/tokens.dart';
import 'app_icon.dart';
import 'box.dart';
import 'mesh_background.dart';

/// A full screen of the app: the drifting background, the safe area, the status bar's colours and the keyboard.
/// Every route sits on one (the tab shell, the sign-in screens, pushed screens); the content ends above the keyboard
/// instead of being pushed up by it.
class AppPage extends StatefulWidget {
  const AppPage({super.key, required this.child, this.pause, this.frost});
  final Widget child;

  /// Only the tab shell has tabs that slide: its background holds still then and hands the glass a still copy.
  final ValueListenable<bool>? pause;
  final ValueNotifier<Frost?>? frost;

  @override
  State<AppPage> createState() => _AppPageState();
}

class _AppPageState extends State<AppPage> {
  static final _never = ValueNotifier(false);
  static final _noFrost = ValueNotifier<Frost?>(null);

  /// One backdrop for all the glass on the page, so its blurs run in one pass.
  final _key = BackdropKey();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.tokens;
    final mq = MediaQuery.of(context);
    final kb = math.max(0.0, mq.viewInsets.bottom - mq.viewPadding.bottom);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (c.dark || s.splash ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: c.base,
        body: SafeArea(
          maintainBottomViewPadding: true,
          child: Stack(children: [
            Positioned.fill(child: MeshBackground(pause: widget.pause ?? _never, frost: widget.frost ?? _noFrost)),
            Positioned.fill(bottom: kb, child: BackdropGroup(backdropKey: _key, child: widget.child)),
          ]),
        ),
      ),
    );
  }
}

/// A screen pushed over the tabs (no tab bar): a glass bar with Back (and the title, once the page's own has scrolled
/// away), then the page. Back returns to where it was opened from, with that screen as it was.
class InnerPage extends StatefulWidget {
  const InnerPage({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  State<InnerPage> createState() => _InnerPageState();
}

class _InnerPageState extends State<InnerPage> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppPage(
        child: Column(children: [
          _Bar(title: widget.title, scroll: _scroll),
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children),
            ),
          ),
        ]),
      );
}

/// Back to the screen below; a screen opened straight from a link has none, so Back goes Home.
void goBack(BuildContext context) => context.canPop() ? context.pop() : context.go('/');

class _Bar extends StatelessWidget {
  const _Bar({required this.title, required this.scroll});
  final String title;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return CssBox(
      height: 56,
      layers: glassLayers(c),
      border: c.glassBorder,
      blur: 26,
      sat: 1.8,
      grouped: true,
      child: Stack(alignment: Alignment.center, children: [
        // The title fades in as the page's big one scrolls up under the bar.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 100),
          child: ListenableBuilder(
            listenable: scroll,
            builder: (context, _) {
              final t = scroll.hasClients ? ((scroll.offset - 24) / 32).clamp(0.0, 1.0) : 0.0;
              return Opacity(
                opacity: t,
                child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: Txt.title(c.ink)),
              );
            },
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Semantics(
            button: true,
            label: 'Back',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => goBack(context),
              child: SizedBox(
                height: 56,
                child: Padding(
                  padding: const EdgeInsets.only(left: 14, right: 20),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [AppIcon('l', color: c.ink), Text('Back', style: Txt.button(c.ink))]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// What a screen shows until it is built: its name and "Coming soon".
class ComingSoon extends StatelessWidget {
  const ComingSoon({super.key, required this.title, required this.sub});
  final String title, sub;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return InnerPage(title: title, children: [
      Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Txt.display(c.ink)),
          const SizedBox(height: 4),
          Text(sub, style: Txt.body(c.sub)),
        ]),
      ),
      Glass(
        padding: const EdgeInsets.all(20),
        child: Text('Coming soon — we’re working on it', style: Txt.body(c.sub, w: w600)),
      ),
    ]);
  }
}
