import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/colors.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/layouts.dart';
import '../widgets/pressable.dart';

/// The tiles' sub lines: each tile keeps room for the tallest, so all tiles stay one height.
const _tileSubs = ['Bills & receipts', 'Pre-approve guests', 'AGM & notices', 'Raise a request'];

/// `#home` — greeting, maintenance due card, quick actions, services.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = AppColors.of(context);
    final h = DateTime.now().hour;
    void soon() => s.toast('Coming soon — we’re working on it');
    final subStyle = Txt.sub(c.sub);

    double subHeight(BuildContext context, double width) {
      final style = DefaultTextStyle.of(context).style.merge(subStyle);
      var h = 0.0;
      for (final t in _tileSubs) {
        final p = TextPainter(text: TextSpan(text: t, style: style), textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context))
          ..layout(maxWidth: width);
        h = math.max(h, p.height);
        p.dispose();
      }
      return h;
    }

    Widget tile(String icon, String title, String sub, VoidCallback onTap) => Pressable(
          onTap: onTap,
          child: Glass(
            padding: const EdgeInsets.all(16),
            child: LayoutBuilder(
              builder: (context, box) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Ico(icon),
                const SizedBox(height: 14),
                Text(title, style: Txt.body(c.ink, w: w700)),
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: subHeight(context, box.maxWidth)),
                  child: Text(sub, style: subStyle),
                ),
              ]),
            ),
          ),
        );
    final maint = tile('tool', 'Maintenance', _tileSubs[0], () => s.go('maintenance'));
    final visitor = tile('users', 'Visitors', _tileSubs[1], soon);

    return MainPage(id: 'home', children: [
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 22),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(h < 12 ? 'Good morning,' : h < 17 ? 'Good afternoon,' : 'Good evening,', style: Txt.body(c.sub)),
              Text('Aditi', style: Txt.display(c.ink)),
              const SizedBox(height: 10),
              Glass(
                radius: 999,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Text('B-1204 · Skyline Heights', style: Txt.sub(c.sub, w: w600)),
              ),
            ]),
          ),
          Pressable(
            scale: 1,
            label: 'Profile',
            onTap: () => s.go('profile'),
            child: CssBox(
              radius: 999,
              width: 50,
              height: 50,
              layers: [
                CssRadial(const Offset(.3, .22), [(Colors.white, 0), (Colors.white, .09), (null, .36)]),
                CssLinear(160, [(const Color(0xFFFFF3DC), 0), (const Color(0xFFFFD9A0), 1)]),
              ],
              border: const Color(0x99FFFFFF),
              insets: [sh(0, -5, 8, 0, const Color(0x30E8921F))],
              shadows: [sh(0, 8, 18, -8, const Color(0x88E8921F))],
              child: Center(child: Text('A', style: ts(18, w: w700, c: c.accentInk, ls: 0))),
            ),
          ),
        ]),
      ),
      _DueCard(paid: s.paid, onTap: () => s.go('maintenance')),
      const H3('Quick actions'),
      Row(children: [Expanded(child: maint), const SizedBox(width: 12), Expanded(child: visitor)]),
      const H3('Services'),
      Row(children: [Expanded(child: maint), const SizedBox(width: 12), Expanded(child: visitor)]),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: tile('cal', 'Meetings', _tileSubs[2], soon)),
        const SizedBox(width: 12),
        Expanded(child: tile('chat', 'Helpdesk', _tileSubs[3], soon)),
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
    const ink = Color(0xFF3D2506);
    return CssBox(
      radius: 32,
      clip: true,
      padding: const EdgeInsets.all(24),
      layers: [
        CssRadial(const Offset(.18, 0), [(const Color(0x88FFFFFF), 0), (null, .6)], rx: .7, ry: .6),
        CssRadial(const Offset(.95, 1.1), [(const Color(0x55FFFFFF), 0), (null, .7)], rx: .5, ry: .5),
        CssLinear(135, [(const Color(0xD9F2B457), 0), (const Color(0xE6DC8420), 1)]),
      ],
      border: const Color(0x90FFFFFF),
      blur: 20,
      insets: [sh(0, 2, 2, 0, const Color(0xCCFFFFFF)), sh(0, -14, 24, 0, const Color(0x40B8650F))],
      shadows: [sh(0, 24, 40, -18, const Color(0xFFDC8420))],
      child: Stack(clipBehavior: Clip.none, children: [
        // .due:after highlight bubble (right -30px, top -50px of the padding box)
        Positioned(
          right: -54,
          top: -74,
          width: 120,
          height: 120,
          child: CssBox(radius: 999, layers: [CssRadial(const Offset(.35, .35), [(const Color(0x77FFFFFF), 0), (null, .65)])]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Above the row, not beside the button: the eyebrow needs the card's full width on a 360dp phone.
          Text((paid ? 'All clear' : 'October maintenance').toUpperCase(), style: Txt.eyebrow(ink.withValues(alpha: .75))),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(paid ? '₹0 due' : '₹4,250', style: Txt.amount(ink)),
                const SizedBox(height: 4),
                Text(paid ? 'You’re up to date' : 'Due on 5\u00A0Aug', style: Txt.sub(ink.withValues(alpha: .75), w: w600)),
              ]),
            ),
            Pressable(
              onTap: onTap,
              scale: .94,
              ms: 200,
              child: CssBox(
                radius: 24,
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                color: const Color(0xFF15171A),
                layers: [CssRadial(const Offset(.3, 0), [(const Color(0x44FFFFFF), 0), (null, .6)], rx: .8, ry: .6)],
                insets: [sh(0, 1, 0, 0, const Color(0x55FFFFFF))],
                shadows: [sh(0, 10, 18, -8, const Color(0x88000000))],
                child: Text(paid ? 'View' : 'Pay now', style: Txt.button(Colors.white)),
              ),
            ),
          ]),
        ]),
      ]),
    );
  }
}
