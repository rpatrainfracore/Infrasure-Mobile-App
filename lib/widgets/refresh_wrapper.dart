import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../theme/tokens.dart';

/// Pull to refresh, the same on every screen (the app's colours). A pull asks for [onRefresh] (the screen's own data; it
/// throws when it cannot be had) together with the resident's modules and the society's settings, then a light tap, or a
/// toast when something failed. A short page can be pulled too.
///
/// The spinner does not travel with the finger (Material's would pass over the heading as it comes down): it fades in
/// where [edge] says, its top, in the band between the status bar (or the Back button's row) and the first heading, so
/// it covers no title or chip, and stays there until the page is loaded.
class RefreshWrapper extends StatefulWidget {
  const RefreshWrapper({super.key, required this.child, this.onRefresh, this.edge = 0});
  final Widget child;
  final Future<void> Function()? onRefresh;
  final double edge;

  /// A tab's page: [edge] is the status bar and this much.
  static const gap = 4.0;

  @override
  State<RefreshWrapper> createState() => _RefreshWrapperState();
}

class _RefreshWrapperState extends State<RefreshWrapper> {
  final _status = ValueNotifier<RefreshIndicatorStatus?>(null);

  @override
  void dispose() {
    _status.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final behavior = ScrollConfiguration.of(context);
    return Stack(children: [
      Positioned.fill(
        child: RefreshIndicator.noSpinner(
          onRefresh: () => AppScope.of(context).refreshAll(widget.onRefresh),
          // A change can come while the page is laid out: told after it.
          onStatusChange: (s) => Future.microtask(() {
            if (mounted) _status.value = s;
          }),
          child: ScrollConfiguration(
            behavior: behavior.copyWith(physics: AlwaysScrollableScrollPhysics(parent: behavior.getScrollPhysics(context))),
            child: widget.child,
          ),
        ),
      ),
      Positioned(
        top: widget.edge,
        left: 0,
        right: 0,
        child: IgnorePointer(
          child: ValueListenableBuilder(
            valueListenable: _status,
            builder: (context, st, _) {
              final shown = st == RefreshIndicatorStatus.drag || st == RefreshIndicatorStatus.armed || st == RefreshIndicatorStatus.snap || st == RefreshIndicatorStatus.refresh;
              return Center(
                child: AnimatedOpacity(
                  opacity: shown ? 1 : 0,
                  duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 160),
                  child: RefreshSpinner(value: st == RefreshIndicatorStatus.drag ? .3 : null),
                ),
              );
            },
          ),
        ),
      ),
    ]);
  }
}

/// The spinner: a ring in the brand's readable ink on a disc, with an edge of the same ink (all at 3:1 or more on the
/// page, light and dark), so it shows on any background. [value] null: spinning.
class RefreshSpinner extends StatelessWidget {
  const RefreshSpinner({super.key, this.value});
  final double? value;

  static const size = 42.0;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.refreshDisc,
        border: Border.all(color: c.primaryInk, width: 1.5),
        boxShadow: [BoxShadow(color: c.shade.withValues(alpha: .25), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: CircularProgressIndicator(strokeWidth: 3.5, value: value, color: c.primaryInk, backgroundColor: c.primaryInk.withValues(alpha: .18)),
    );
  }
}
