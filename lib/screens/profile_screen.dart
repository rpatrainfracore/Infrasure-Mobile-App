import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../tenant/demo_resident.dart';
import '../theme/tokens.dart';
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
    final c = context.tokens;
    Widget kv(String k, String v, {bool last = false}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 15),
          decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: c.divider, width: borderPx(context)))),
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
                CssRadial(const Offset(.3, .22), [(c.shine, 0), (c.shine, .08), (null, .32)]),
                CssLinear(160, [(c.heroTop, 0), (c.heroBottom, 1)]),
              ],
              insets: [sh(0, -8, 14, 0, c.heroInsetLo), sh(0, 2, 3, 0, c.heroInsetHi)],
              shadows: [sh(0, 16, 28, -12, c.accent)],
              child: Center(child: Text(DemoResidentData.firstName[0], style: ts(34, w: w700, c: c.heroInk))),
            ),
            const SizedBox(height: 14),
            Text(DemoResidentData.fullName, style: Txt.display(c.ink)),
            const SizedBox(height: 8),
            CssBox(
              radius: 20,
              color: c.accentSoft,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              insets: [sh(0, 1, 0, 0, c.avatarBorder)],
              child: Text('${DemoResidentData.role} · ${DemoResidentData.flat}', style: Txt.sub(c.accentInk, w: w700)),
            ),
            const SizedBox(height: 10),
            Text(DemoResidentData.place, textAlign: TextAlign.center, style: Txt.sub(c.sub)),
          ]),
        ),
      ),
      const H3('Society'),
      // The society's own logo and name, from the ERP.
      ItemCard(
        button: false,
        title: ClientScope.nameOf(context),
        sub: '${DemoResidentData.role} · ${DemoResidentData.flat}',
        leading: const Orb(child: BrandLogo(height: 26, width: 26)),
      ),
      const H3('Contact details'),
      Glass(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        child: Column(children: [kv('Phone', DemoResidentData.phone), kv('Owner ID', DemoResidentData.ownerId, last: true)]),
      ),
      const H3('Household'),
      for (final (name, relation) in DemoResidentData.household)
        ItemCard(
          button: false,
          title: name,
          sub: relation,
          leading: Orb(child: Text(name[0], style: ts(16, w: w700, c: c.ink))),
        ),
    ]);
  }
}
