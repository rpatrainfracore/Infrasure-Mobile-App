import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../app/routes.dart';
import '../tenant/demo_resident.dart';
import '../theme/tokens.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/layouts.dart';
import '../widgets/pressable.dart';
import 'notifications_screen.dart';

/// The services (icon, name, what for): Home's tiles, and what Search finds. Each tile keeps room for the tallest
/// sub line, so all tiles stay one height.
const services = [
  ('tool', 'Maintenance', 'Bills & receipts'),
  ('users', 'Visitors', 'Pre-approve guests'),
  ('cal', 'Meetings', 'AGM & notices'),
  ('chat', 'Helpdesk', 'Raise a request'),
];

/// `#home` — greeting, maintenance due card, quick actions, services.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.tokens;
    final h = DateTime.now().hour;
    void soon() => s.toast('Coming soon — we’re working on it');
    final subStyle = Txt.sub(c.sub);

    double subHeight(BuildContext context, double width) {
      final style = DefaultTextStyle.of(context).style.merge(subStyle);
      var h = 0.0;
      for (final (_, _, t) in services) {
        final p = TextPainter(text: TextSpan(text: t, style: style), textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context))
          ..layout(maxWidth: width);
        h = math.max(h, p.height);
        p.dispose();
      }
      return h;
    }

    Widget tile((String, String, String) service, VoidCallback onTap) {
      final (icon, title, sub) = service;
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

    final maint = tile(services[0], () => context.push(Paths.maintenance));
    final visitor = tile(services[1], soon);

    return MainPage(id: 'home', children: [
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 22),
        // The society's line sits under the row, so the three buttons never squeeze it.
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Each on one line: on a narrow phone or with big text it shrinks beside the buttons.
                FittedBox(fit: BoxFit.scaleDown, child: Text(h < 12 ? 'Good morning,' : h < 17 ? 'Good afternoon,' : 'Good evening,', style: Txt.body(c.sub))),
                FittedBox(fit: BoxFit.scaleDown, child: Text(DemoResidentData.firstName, style: Txt.display(c.ink))),
              ]),
            ),
            const SizedBox(width: 8),
            GlassIconButton('search', label: 'Search', onTap: () => context.push(Paths.search)),
            const SizedBox(width: 8),
            const NotificationBell(),
            const SizedBox(width: 8),
            Pressable(
              scale: 1,
              label: 'Profile',
              onTap: () => context.go(Paths.profile),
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
                child: Center(child: Text(DemoResidentData.firstName[0], style: ts(18, w: w700, c: c.avatarInk, ls: 0))),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          // The flat, then the society's own logo and name from the ERP.
          Glass(
            radius: 999,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('${DemoResidentData.flat} · ', style: Txt.sub(c.sub, w: w600)),
              const BrandLogo(height: 18),
              const SizedBox(width: 6),
              Flexible(child: Text(ClientScope.nameOf(context), maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.sub(c.sub, w: w600))),
            ]),
          ),
        ]),
      ),
      _DueCard(paid: s.paid, onTap: () => context.push(Paths.maintenance)),
      const H3('Quick actions'),
      Row(children: [Expanded(child: maint), const SizedBox(width: 12), Expanded(child: visitor)]),
      const H3('Services'),
      Row(children: [Expanded(child: maint), const SizedBox(width: 12), Expanded(child: visitor)]),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: tile(services[2], soon)),
        const SizedBox(width: 12),
        Expanded(child: tile(services[3], soon)),
      ]),
    ]);
  }
}

/// `.due` amber glass card with `.pay` button.
class _DueCard extends StatelessWidget {
  const _DueCard({required this.paid, required this.onTap});
  final bool paid;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final ink = c.dueInk;
    return CssBox(
      radius: 32,
      clip: true,
      padding: const EdgeInsets.all(24),
      layers: [
        // Faint gloss only: white text sits on this card, so it must stay deep enough for AA.
        CssRadial(const Offset(.18, 0), [(c.dueGloss, 0), (null, .6)], rx: .7, ry: .6),
        CssLinear(135, [(c.dueTop, 0), (c.dueBottom, 1)]),
      ],
      border: c.dueBorder,
      blur: 20,
      insets: [sh(0, 2, 2, 0, c.dueInsetHi), sh(0, -14, 24, 0, c.dueInsetLo)],
      shadows: [sh(0, 24, 40, -18, c.dueTop)],
      child: Stack(clipBehavior: Clip.none, children: [
        // .due:after highlight bubble (right -30px, top -50px of the padding box)
        Positioned(
          right: -54,
          top: -74,
          width: 120,
          height: 120,
          child: CssBox(radius: 999, layers: [CssRadial(const Offset(.35, .35), [(c.dueGloss, 0), (null, .65)])]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Above the row, not beside the button: the eyebrow needs the card's full width on a 360dp phone.
          Text((paid ? 'All clear' : '${DemoResidentData.dueMonth} maintenance').toUpperCase(), style: Txt.eyebrow(ink)),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(paid ? '₹0 due' : DemoResidentData.due, style: Txt.amount(ink))),
                const SizedBox(height: 4),
                Text(paid ? 'You’re up to date' : 'Due on ${DemoResidentData.dueOn}', style: Txt.sub(ink, w: w600)),
              ]),
            ),
            Pressable(
              onTap: onTap,
              scale: .94,
              ms: 200,
              child: CssBox(
                radius: 24,
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                color: c.duePill,
                layers: [CssRadial(const Offset(.3, 0), [(c.duePillShine, 0), (null, .6)], rx: .8, ry: .6)],
                insets: [sh(0, 1, 0, 0, c.duePillInset)],
                shadows: [sh(0, 10, 18, -8, c.duePillShadow)],
                child: Text(paid ? 'View' : 'Pay now', style: Txt.button(c.shine)),
              ),
            ),
          ]),
        ]),
      ]),
    );
  }
}
