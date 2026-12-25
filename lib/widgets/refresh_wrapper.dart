import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../theme/tokens.dart';

/// Pull to refresh, the same on every screen (the app's colours, the spinner under the header at [edge]). A pull asks for
/// [onRefresh] (the screen's own data; it throws when it cannot be had) together with the resident's modules and the
/// society's settings, then a light tap, or a toast when something failed. A short page can be pulled too.
class RefreshWrapper extends StatelessWidget {
  const RefreshWrapper({super.key, required this.child, this.onRefresh, this.edge = 0});
  final Widget child;
  final Future<void> Function()? onRefresh;
  final double edge;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final behavior = ScrollConfiguration.of(context);
    return RefreshIndicator(
      onRefresh: () => AppScope.of(context).refreshAll(onRefresh),
      edgeOffset: edge,
      color: c.controlInk,
      backgroundColor: c.sheetBg,
      child: ScrollConfiguration(
        behavior: behavior.copyWith(physics: AlwaysScrollableScrollPhysics(parent: behavior.getScrollPhysics(context))),
        child: child,
      ),
    );
  }
}
