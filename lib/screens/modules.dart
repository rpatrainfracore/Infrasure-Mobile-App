import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../app/routes.dart';
import '../core/styles.dart';
import '../tenant/permissions.dart';
import '../theme/tokens.dart';
import '../widgets/app_page.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import 'feed_cards.dart';

/// A service Home shows and Search finds: icon, name, what for, and the module it belongs to (null: always there).
typedef Service = (String icon, String title, String sub, AppModule? module);

const helpdeskService = ('chat', 'Helpdesk', 'Raise a request', null);

/// What this resident may use, in Home's order, then the Helpdesk (which needs no permission).
List<Service> servicesFor(PermissionController p) => [
      for (final m in AppModule.values)
        if (p.allows(m)) (m.icon, m.title, m.sub, m),
      helpdeskService,
    ];

/// Opens [m]: Maintenance and Profile have their screens, the rest say they are coming.
void openModule(BuildContext context, AppModule m) {
  switch (m) {
    case AppModule.myMaintenance:
      context.push(Paths.maintenance);
    case AppModule.myProfile:
      context.go(Paths.profile);
    default:
      context.push(Paths.module(m));
  }
}

/// A tile's shape while the modules are asked for: blocks that breathe.
class SkeletonTile extends StatelessWidget {
  const SkeletonTile({super.key});

  @override
  Widget build(BuildContext context) => const _Breathing(
        label: 'Loading modules',
        child: _Shape(rows: [(46, 46, 23), (0, 14, 0), (110, 16, 8), (0, 8, 0), (80, 12, 8)]),
      );
}

/// The due card's place while the modules are asked for.
class SkeletonDue extends StatelessWidget {
  const SkeletonDue({super.key});

  @override
  Widget build(BuildContext context) => const _Breathing(
        label: 'Loading',
        child: _Shape(rows: [(120, 12, 6), (0, 14, 0), (180, 34, 10), (0, 10, 0), (140, 14, 7), (0, 14, 0)]),
      );
}

/// (width, height, radius) per row; a zero width is a gap.
class _Shape extends StatelessWidget {
  const _Shape({required this.rows});
  final List<(double, double, double)> rows;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Glass(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (w, h, r) in rows)
          w == 0 ? SizedBox(height: h) : Container(width: w, height: h, decoration: BoxDecoration(color: c.ink.withValues(alpha: .09), borderRadius: BorderRadius.circular(r))),
      ]),
    );
  }
}

class _Breathing extends StatefulWidget {
  const _Breathing({required this.child, required this.label});
  final Widget child;
  final String label;
  @override
  State<_Breathing> createState() => _BreathingState();
}

class _BreathingState extends State<_Breathing> with SingleTickerProviderStateMixin {
  late final _t = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!MediaQuery.disableAnimationsOf(context)) _t.repeat(reverse: true);
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: widget.label,
        excludeSemantics: true,
        child: AnimatedBuilder(
          animation: _t,
          builder: (context, child) => Opacity(opacity: 1 - .5 * Curves.easeInOut.transform(_t.value), child: child),
          child: widget.child,
        ),
      );
}

/// What the toast says when a module the resident was using is switched off.
const noAccessNow = 'You no longer have access to this module';

/// A module's screen: [child] when the resident may use it, "no access" when not. While nothing is known yet (the
/// first answer is on its way) it waits. When the module is switched off while the screen is open, a toast says so and
/// the screen closes (the Profile [tab] is closed by the tab bar's shell instead).
class ModuleGate extends StatefulWidget {
  const ModuleGate({super.key, required this.module, required this.child, this.tab = false});
  final AppModule module;
  final Widget child;
  final bool tab;

  @override
  State<ModuleGate> createState() => _ModuleGateState();
}

class _ModuleGateState extends State<ModuleGate> {
  bool _had = false;

  void _lost() {
    if (!mounted) return;
    AppScope.of(context).toast(noAccessNow);
    // Under another screen (or a sheet): Home, as the stack below is no use either.
    ModalRoute.of(context)?.isCurrent == false ? GoRouter.of(context).go(Paths.home) : _back(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = AppScope.of(context).permissions;
    final module = widget.module;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final ok = p.allows(module);
        if (_had && !ok && p.perms != null && !widget.tab) WidgetsBinding.instance.addPostFrameCallback((_) => _lost());
        _had = ok;
        if (ok) return widget.child;
        if (p.pending) return InnerPage(title: module.title, sub: module.sub, onBack: () => _back(context), children: const [SkeletonCard()]);
        return NoAccessScreen(module);
      },
    );
  }
}

void _back(BuildContext context) {
  final r = GoRouter.of(context);
  r.canPop() ? r.pop() : r.go(Paths.home);
}

class NoAccessScreen extends StatelessWidget {
  const NoAccessScreen(this.module, {super.key});
  final AppModule module;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return InnerPage(title: module.title, sub: module.sub, onBack: () => _back(context), children: [
      Glass(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          Ico('lock', color: c.sub),
          const SizedBox(height: 14),
          Text('You don’t have access to this module', textAlign: TextAlign.center, style: Txt.body(c.ink, w: w700)),
          const SizedBox(height: 4),
          Text('Ask your society if you need it.', textAlign: TextAlign.center, style: Txt.sub(c.sub)),
        ]),
      ),
    ]);
  }
}

/// A module that is switched on but not built yet.
class ModuleSoonScreen extends StatelessWidget {
  const ModuleSoonScreen(this.module, {super.key});
  final AppModule module;

  @override
  Widget build(BuildContext context) {
    return InnerPage(title: module.title, sub: module.sub, children: [SoonCard(icon: module.icon, title: 'Coming soon', sub: 'We’re building this. It’ll be available soon.')]);
  }
}

/// What a screen says while its server side is not there yet: a plain state, not an error.
class SoonCard extends StatelessWidget {
  const SoonCard({super.key, required this.icon, required this.title, required this.sub});
  final String icon, title, sub;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Glass(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      child: Column(children: [
        Ico(icon),
        const SizedBox(height: 16),
        Text(title, textAlign: TextAlign.center, style: Txt.title(c.ink)),
        const SizedBox(height: 6),
        Text(sub, textAlign: TextAlign.center, style: Txt.sub(c.sub)),
      ]),
    );
  }
}

/// "Couldn't load your modules · Retry", shown on Home while the modules are unknown after a failed try.
class ModulesBanner extends StatelessWidget {
  const ModulesBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final p = AppScope.of(context).permissions;
    final c = context.tokens;
    if (!p.unavailable) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Glass(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          Expanded(child: Text('Couldn’t load your modules', style: Txt.sub(c.sub, w: w600))),
          LinkBtn(bold: 'Retry', top: 0, onTap: p.loading ? null : () => p.load()),
        ]),
      ),
    );
  }
}
