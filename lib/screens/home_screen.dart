import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/colors.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/layouts.dart';
import '../widgets/pressable.dart';

/// `#home` — greeting, maintenance due card, favourites, all features.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = AppColors.of(context);
    final h = DateTime.now().hour;
    void soon() => s.toast('Coming soon');

    Widget tile(String icon, String v, String label, VoidCallback onTap) => Pressable(
          onTap: onTap,
          child: Glass(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Ico(icon, v: v),
              const SizedBox(height: 16),
              Text(label, style: ts(14.5, w: w600, c: c.ink, ls: 0)),
            ]),
          ),
        );
    final maint = tile('tool', '', 'Maintenance', () => s.go('maintenance'));
    final visitor = tile('users', 'g', 'Visitor entry', soon);

    return MainPage(id: 'home', children: [
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 22),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : 'Good evening', style: ts(14, c: c.muted)),
              const SizedBox(height: 2),
              Text('Aditi', style: ts(28, w: w700, c: c.ink, ls: -.03)),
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
      const H3('Favourites'),
      Row(children: [Expanded(child: maint), const SizedBox(width: 12), Expanded(child: visitor)]),
      const H3('All features'),
      Row(children: [Expanded(child: maint), const SizedBox(width: 12), Expanded(child: visitor)]),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: tile('cal', 'b', 'Meetings', soon)),
        const SizedBox(width: 12),
        Expanded(child: tile('chat', 'p', 'Helpdesk', soon)),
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
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(paid ? 'Maintenance' : 'Maintenance due', style: ts(13, w: w600, c: ink.withValues(alpha: .75))),
              const SizedBox(height: 10),
              Text(paid ? 'All paid' : '₹4,250', style: ts(38, w: w700, c: ink, ls: -.04)),
              const SizedBox(height: 6),
              Text(paid ? 'You’re up to date' : 'Due 5 Aug', style: ts(13, c: ink.withValues(alpha: .7))),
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
              child: Text(paid ? 'View' : 'Pay now', style: ts(14, w: w700, c: Colors.white, ls: 0)),
            ),
          ),
        ]),
      ]),
    );
  }
}
