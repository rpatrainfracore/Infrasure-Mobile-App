import 'package:material_ui/material_ui.dart';

import '../core/colors.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/layouts.dart';

/// `#profile` — hero, contact details, household.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    Widget kv(String k, String v, {bool last = false}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 15),
          decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: c.line, width: borderPx(context)))),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(k, style: Txt.body(c.sub)),
            Text(v, style: Txt.body(c.ink, w: w700)),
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
            Text('Aditi Rao', style: Txt.display(c.ink)),
            const SizedBox(height: 8),
            CssBox(
              radius: 20,
              color: c.accentSoft,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              insets: [sh(0, 1, 0, 0, const Color(0x99FFFFFF))],
              child: Text('Owner · B-1204', style: Txt.sub(c.accentInk, w: w700)),
            ),
            const SizedBox(height: 10),
            Text('Block B, 12th floor', textAlign: TextAlign.center, style: Txt.sub(c.sub)),
          ]),
        ),
      ),
      const H3('Contact details'),
      Glass(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        child: Column(children: [kv('Phone', '+91 98200 11234'), kv('Owner ID', 'OWN-10482', last: true)]),
      ),
      const H3('Household'),
      ItemCard(
        button: false,
        title: 'Rohan Rao',
        sub: 'Spouse',
        leading: Orb(child: Text('R', style: ts(16, w: w700, c: c.ink))),
      ),
    ]);
  }
}
