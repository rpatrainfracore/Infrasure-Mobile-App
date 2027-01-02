import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../app/routes.dart';
import '../tenant/demo_resident.dart';
import '../tenant/helpdesk.dart' show ticketDate;
import '../tenant/maintenance.dart';
import '../tenant/permissions.dart';
import '../theme/tokens.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/layouts.dart';
import '../widgets/pressable.dart';
import 'financial_year.dart';
import 'modules.dart';
import 'notifications_screen.dart';

/// `#home` — greeting, maintenance due card, quick actions, services.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.tokens;
    final h = DateTime.now().hour;
    final me = s.me;
    // The owner's name (the sign-in's, else the Profile's own record); only without one, the account's.
    final name = me?.ownerName ?? s.profile.data?.ownerName ?? s.profile.data?.accountName ?? me?.name ?? DemoResidentData.firstName;
    // The chip: the building (the society's name before one is known) and the financial year being looked at.
    final fy = me == null ? s.financialYear : me.financialYearLabel;
    final chip = [me?.buildingName ?? ClientScope.nameOf(context), ?fy].join(' · ');
    final subStyle = Txt.sub(c.sub);
    final p = s.permissions;
    final list = servicesFor(p);

    double subHeight(BuildContext context, double width) {
      final style = DefaultTextStyle.of(context).style.merge(subStyle);
      var h = 0.0;
      for (final t in [for (final m in AppModule.values) m.sub, helpdeskService.$3]) { // the tallest of all, so no tile changes height
        final p = TextPainter(text: TextSpan(text: t, style: style), textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context))
          ..layout(maxWidth: width);
        h = math.max(h, p.height);
        p.dispose();
      }
      return h;
    }

    Widget tile(Service service) {
      final (icon, title, sub, module) = service;
      void onTap() => module == null ? context.push(Paths.helpdesk) : openModule(context, module);
      return Pressable(
          onTap: onTap,
          child: Glass(
            padding: const EdgeInsets.all(16),
            child: LayoutBuilder(
              builder: (context, box) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Ico(icon),
                const SizedBox(height: 14),
                // One word that must not break: it shrinks a little instead with large system text.
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(title, style: Txt.body(c.ink, w: w700))),
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: subHeight(context, box.maxWidth)),
                  child: Text(sub, style: subStyle),
                ),
              ]),
            ),
          ),
        );
    }

    // Two to a row; a last one alone keeps its half.
    Widget grid(List<Widget> items) => Column(children: [
          for (var i = 0; i < items.length; i += 2)
            Padding(
              padding: EdgeInsets.only(bottom: i + 2 < items.length ? 12 : 0),
              child: Row(children: [
                Expanded(child: items[i]),
                const SizedBox(width: 12),
                Expanded(child: i + 1 < items.length ? items[i + 1] : const SizedBox.shrink()),
              ]),
            ),
        ]);

    return MainPage(id: 'home', onRefresh: () async {
      await s.maintenance.load(refresh: true);
      if (s.maintenance.err != null) throw StateError('bills not loaded');
    }, children: [
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 22),
        // The society's line sits under the row, so the three buttons never squeeze it.
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Each on one line: on a narrow phone or with big text it shrinks beside the buttons.
                FittedBox(fit: BoxFit.scaleDown, child: Text(h < 12 ? 'Good morning,' : h < 17 ? 'Good afternoon,' : 'Good evening,', style: Txt.body(c.sub))),
                FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: Txt.display(c.ink))),
              ]),
            ),
            const SizedBox(width: 8),
            GlassIconButton('search', label: 'Search', onTap: () => context.push(Paths.search)),
            const SizedBox(width: 8),
            const NotificationBell(),
            const SizedBox(width: 8),
            Pressable(
              scale: 1,
              haptic: Haptic.click,
              label: 'Profile',
              onTap: p.allows(AppModule.myProfile) ? () => context.go(Paths.profile) : null, // no Profile tab either
              child: CssBox(
                radius: 999,
                width: 50,
                height: 50,
                layers: [
                  CssRadial(const Offset(.3, .22), [(c.shine, 0), (c.shine, .09), (null, .36)]),
                  CssLinear(160, [(c.avatarTop, 0), (c.avatarBottom, 1)]),
                ],
                border: c.avatarBorder,
                insets: [sh(0, -5, 8, 0, c.avatarInset)],
                shadows: [sh(0, 8, 18, -8, c.avatarGlow)],
                child: Center(child: Text(name[0].toUpperCase(), style: ts(18, w: w700, c: c.avatarInk, ls: 0))),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          // The society's own logo, then the building and the year: tapping it switches the year.
          Pressable(
            onTap: () => showFinancialYearSheet(context, s),
            label: 'Financial year: $chip',
            child: Glass(
              radius: 999,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const BrandLogo(height: 18),
                const SizedBox(width: 6),
                Flexible(child: Text(chip, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.sub(c.sub, w: w600))),
              ]),
            ),
          ),
        ]),
      ),
      const ModulesBanner(),
      // While the modules are asked for, their places show skeletons; the real ones fade in over them.
      AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 300),
        child: KeyedSubtree(
          key: ValueKey(p.pending ? 'pending' : [for (final m in AppModule.values) if (p.allows(m)) m.key].join(' ')), // a module comes or goes: the tiles fade
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: p.pending
              ? [
                  const SkeletonDue(),
                  const H3('Quick actions'),
                  grid([const SkeletonTile(), tile(helpdeskService)]),
                  const H3('Services'),
                  grid([for (var i = 0; i < AppModule.values.length - 1; i++) const SkeletonTile(), tile(helpdeskService)]),
                ]
              : [
                  if (p.allows(AppModule.myMaintenance)) _DueCard(state: s, onTap: () => context.push(Paths.maintenance)),
                  const H3('Quick actions'),
                  grid([for (final x in list) if (x.$4 == AppModule.myMaintenance || x.$4 == null) tile(x)]), // My Maintenance (when allowed) and Helpdesk
                  const H3('Services'),
                  grid([for (final x in list) tile(x)]),
                ]),
        ),
      ),
    ]);
  }
}

/// `.due` amber glass card with `.pay` button: the bills still to pay, from [MaintenanceController].
class _DueCard extends StatefulWidget {
  const _DueCard({required this.state, required this.onTap});
  final AppState state;
  final VoidCallback onTap;

  @override
  State<_DueCard> createState() => _DueCardState();
}

class _DueCardState extends State<_DueCard> {
  @override
  void initState() {
    super.initState();
    Future.microtask(widget.state.maintenance.load);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: widget.state.maintenance, builder: (context, _) => _card(context));

  Widget _card(BuildContext context) {
    final c = context.tokens;
    final ink = c.dueInk, m = widget.state.maintenance, onTap = widget.onTap;
    final bills = m.pending, paid = m.bills != null && bills.isEmpty, now = DateTime.now();
    final failed = m.bills == null && m.err != null; // nothing to show: say so, and Retry asks again
    final first = bills.firstOrNull, due = first?.dueDate, late = first != null && first.overdue(now);
    final title = paid ? 'All clear' : (bills.length > 1 ? '${bills.length} bills due' : (first == null ? 'Maintenance' : (first.group != null ? first.label : '${first.month.split(' ').first} maintenance')));
    return DueBox(
      child:
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Above the row, not beside the button: the eyebrow needs the card's full width on a 360dp phone.
          Text(title.toUpperCase(), style: Txt.eyebrow(ink)),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(paid ? '₹0 due' : (m.bills == null ? '—' : rupees(m.totalDue)), style: Txt.amount(ink))),
                const SizedBox(height: 4),
                Text(paid ? 'You’re up to date' : (failed ? m.err! : due == null ? ' ' : (late ? 'Overdue since ${ticketDate(due)}' : 'Due on ${ticketDate(due)}')), style: Txt.sub(ink, w: w600)),
              ]),
            ),
            Pressable(
              onTap: failed ? () => m.load() : onTap,
              haptic: Haptic.click,
              scale: .94,
              ms: 200,
              child: CssBox(
                radius: 24,
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                color: c.duePill,
                layers: [CssRadial(const Offset(.3, 0), [(c.duePillShine, 0), (null, .6)], rx: .8, ry: .6)],
                insets: [sh(0, 1, 0, 0, c.duePillInset)],
                shadows: [sh(0, 10, 18, -8, c.duePillShadow)],
                child: Text(failed ? 'Retry' : (paid ? 'View' : 'Pay now'), style: Txt.button(c.shine)),
              ),
            ),
          ]),
        ]),
    );
  }
}
