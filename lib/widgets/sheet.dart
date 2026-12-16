import 'package:material_ui/material_ui.dart';

import '../core/css.dart';
import '../core/styles.dart';
import '../theme/tokens.dart';
import 'bits.dart';
import 'box.dart';

bool _sheetOpen = false;

/// Opens a payment sheet; while one is open (or opening), another tap does nothing. The sheet is its own
/// route, outside AppScope, so builders get the app state passed in.
/// [over] is for a sheet opened from inside another (who reacted to a comment).
Future<void> showGlassSheet(BuildContext context, WidgetBuilder builder, {bool over = false}) async {
  if (_sheetOpen && !over) return;
  _sheetOpen = true;
  try {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true, // over the tab bar, not inside a tab
      useSafeArea: true, // a tall sheet with the keyboard up stops below the status bar
      backgroundColor: Colors.transparent,
      barrierColor: context.tokens.scrim,
      isScrollControlled: true,
      builder: builder,
    );
  } finally {
    if (!over) _sheetOpen = false;
  }
}

/// The glass bottom sheet: above the keyboard, scrolls when tall, eases between steps ([step] changes).
class GlassSheet extends StatelessWidget {
  const GlassSheet({super.key, required this.step, required this.children, this.footer});
  final Object step;
  final List<Widget> children;

  /// Stays at the bottom while [children] scroll (the comment box).
  final Widget? footer;

  Widget _column() => Column(key: ValueKey(step), crossAxisAlignment: CrossAxisAlignment.stretch, children: children);

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: CssBox(
            radius: 28,
            color: c.sheetBg,
            layers: glassLayers(c),
            border: c.glassBorder,
            insets: glassInsets(c),
            shadows: [sh(0, 18, 34, -12, c.glassShadow)],
            blur: 26,
            sat: 1.8,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .88),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(20, 22, 20, footer == null ? 20 : 8),
                    // A list over a [footer] just grows: eased, a new last row could not be scrolled to yet.
                    child: footer != null
                        ? _column()
                        : AnimatedSize(
                            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
                            curve: Curves.easeOut,
                            alignment: Alignment.topCenter,
                            child: _column(),
                          ),
                  ),
                ),
                if (footer != null) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 14), child: footer),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A sheet's title and line under it; [tag] sits at the right (e.g. [TestModeTag]).
class SheetHead extends StatelessWidget {
  const SheetHead(this.title, this.sub, {super.key, this.tag});
  final String title, sub;
  final Widget? tag;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(noOrphan(title), style: Txt.title(c.ink)),
            const SizedBox(height: 4),
            Text(noOrphan(sub), style: Txt.sub(c.sub)),
          ]),
        ),
        if (tag != null) ...[const SizedBox(width: 12), tag!],
      ]),
    );
  }
}

/// An "Amount ₹…"-style row.
class SheetFact extends StatelessWidget {
  const SheetFact(this.label, this.value, {super.key});
  final String label, value;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
      child: Row(children: [
        Text(label, style: Txt.body(c.sub)),
        const SizedBox(width: 16),
        Expanded(
          child: Text(value, textAlign: TextAlign.end, style: Txt.body(c.ink, w: w700).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        ),
      ]),
    );
  }
}

/// An icon with a message (an empty list, a failure).
class SheetMessage extends StatelessWidget {
  const SheetMessage(this.icon, this.title, {super.key, this.sub});
  final String icon, title;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Ico(icon),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(noOrphan(title), style: Txt.body(c.ink, w: sub == null ? w500 : w700)),
            if (sub != null) ...[const SizedBox(height: 2), Text(noOrphan(sub!), style: Txt.sub(c.sub))],
          ]),
        ),
      ]),
    );
  }
}

/// The small "Test mode" pill on sheets that only simulate payments.
class TestModeTag extends StatelessWidget {
  const TestModeTag({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return CssBox(
      radius: 20,
      color: c.accentSoft,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      insets: [sh(0, 1, 0, 0, c.pillInset)],
      child: Text('TEST MODE', style: Txt.eyebrow(c.accentInk).copyWith(fontSize: 10.5)),
    );
  }
}
