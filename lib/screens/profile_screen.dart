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
    final me = AppScope.of(context).me;
    // The signed-in resident's own data; the demo resident's for a demo server's session.
    final name = me == null ? DemoResidentData.fullName : (me.fullName ?? me.name);
    final role = me == null ? '${DemoResidentData.role} · ${DemoResidentData.flat}' : [?me.residenceType, ?me.lotNumber].join(' · ');
    final place = me == null ? DemoResidentData.place : me.buildingName;
    final contact = me == null
        ? [('Phone', DemoResidentData.phone), ('Owner ID', DemoResidentData.ownerId)]
        : [('Username', me.username), if (me.email != null) ('Email', me.email!), if (me.mobile != null) ('Mobile', me.mobile!), if (me.ownerId != null) ('Owner ID', me.ownerId!)];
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
        padding: const EdgeInsets.only(top: 26), // room for the refresh spinner above the card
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
              child: Center(child: Text(name[0].toUpperCase(), style: ts(34, w: w700, c: c.heroInk))),
            ),
            const SizedBox(height: 14),
            Text(name, textAlign: TextAlign.center, style: Txt.display(c.ink)),
            const SizedBox(height: 8),
            if (role.isNotEmpty)
              CssBox(
                radius: 20,
                color: c.accentSoft,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                insets: [sh(0, 1, 0, 0, c.avatarBorder)],
                child: Text(role, style: Txt.sub(c.accentInk, w: w700)),
              ),
            if (place != null) ...[
              const SizedBox(height: 10),
              Text(place, textAlign: TextAlign.center, style: Txt.sub(c.sub)),
            ],
          ]),
        ),
      ),
      const H3('Society'),
      // The society's own logo and name, from the ERP.
      ItemCard(
        button: false,
        title: ClientScope.nameOf(context),
        sub: role.isEmpty ? null : role,
        leading: const Orb(child: BrandLogo(height: 26, width: 26)),
      ),
      const H3('Contact details'),
      Glass(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        child: Column(children: [for (final (i, (k, v)) in contact.indexed) kv(k, v, last: i == contact.length - 1)]),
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
