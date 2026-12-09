import 'package:material_ui/material_ui.dart';

import '../core/colors.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/layouts.dart';

/// `#profile` — hero, contact & ownership, family members.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    Widget kv(String k, String v, {bool last = false}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 15),
          decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: c.line, width: borderPx(context)))),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(k, style: ts(15, c: c.muted)),
            Text(v, style: ts(15, w: w650, c: c.ink)),
          ]),
        );

    return MainPage(id: 'profile', children: [
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Glass(
          radius: 34,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
          child: Column(children: [
            CssBox(
              radius: 999,
              width: 92,
              height: 92,
              layers: [
                CssRadial(const Offset(.3, .22), [(Colors.white, 0), (Colors.white, .08), (null, .32)]),
                CssLinear(160, [(const Color(0xFFFFE6B8), 0), (const Color(0xFFF6BB5F), 1)]),
              ],
              insets: [sh(0, -8, 14, 0, const Color(0x1F000000)), sh(0, 2, 3, 0, const Color(0xCCFFFFFF))],
              shadows: [sh(0, 16, 28, -12, const Color(0xFFD98A1C))],
              child: Center(child: Text('A', style: ts(34, w: w700, c: const Color(0xFF7A4705)))),
            ),
            const SizedBox(height: 14),
            Text('Aditi Rao', style: ts(24, w: w700, c: c.ink, ls: -.03)),
            const SizedBox(height: 8),
            CssBox(
              radius: 20,
              color: c.accentSoft,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              insets: [sh(0, 1, 0, 0, const Color(0x99FFFFFF))],
              child: Text('Owner', style: ts(13, w: w650, c: c.accentInk)),
            ),
            const SizedBox(height: 14),
            Text('Block B, 12th Floor · B-1204', textAlign: TextAlign.center, style: ts(14, c: c.muted)),
          ]),
        ),
      ),
      const H3('Contact & ownership'),
      Glass(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        child: Column(children: [kv('Phone', '+91 98200 11234'), kv('Owner ID', 'OWN-10482', last: true)]),
      ),
      const H3('Family members'),
      ItemCard(
        button: false,
        title: 'Rohan Rao',
        sub: 'Spouse',
        leading: CssBox(
          radius: 999,
          width: 46,
          height: 46,
          layers: [
            CssRadial(const Offset(.3, .22), [(Colors.white, 0), (Colors.white, .09), (null, .34)]),
            CssLinear(160, [(const Color(0xFFD4F0DF), 0), (const Color(0xFF8FD3A9), 1)]),
          ],
          insets: [sh(0, -5, 8, 0, const Color(0x1A000000))],
          child: Center(child: Text('R', style: ts(16, w: w700, c: const Color(0xFF1D6A3B)))),
        ),
      ),
    ]);
  }
}
