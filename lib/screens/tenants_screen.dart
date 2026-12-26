import 'package:material_ui/material_ui.dart';

import '../core/styles.dart';
import '../tenant/my_tenants.dart';
import '../tenant/permissions.dart';
import '../theme/tokens.dart';
import '../theme/tones.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/pill.dart';
import '../widgets/sheet.dart';
import 'module_page.dart';

/// "My Tenants": the unit the tenants are of, and the tenants the society's server lists: name, unit, lease dates and
/// status; a tap opens everything the server says about one.
class TenantsScreen extends StatelessWidget {
  const TenantsScreen({super.key});

  @override
  Widget build(BuildContext context) => LoadedPage<MyTenants>(
        module: AppModule.myTenants,
        controller: (s) => s.myTenants,
        isEmpty: (d) => d.isEmpty,
        emptyTitle: 'No tenants yet',
        emptySub: 'Your society hasn’t listed a tenant for your unit. Pull down to check again.',
        soonSub: 'You’ll see your tenants here soon.',
        content: (context, d) {
          final c = context.tokens;
          return [
            if (d.property.isNotEmpty) ...[const H3('Your property'), FactCard(d.property)],
            const H3('Tenants'),
            if (d.tenants.isEmpty) Glass(padding: const EdgeInsets.all(20), child: Text('No tenant is listed for your unit.', style: Txt.sub(c.sub))),
            for (final t in d.tenants) Padding(padding: const EdgeInsets.only(bottom: 12), child: _TenantCard(t)),
          ];
        },
      );
}

/// Green for a lease that runs, amber for one that has ended, blue for anything else the server says.
Tone _tone(String status) {
  final s = status.toLowerCase();
  if (RegExp(r'expir|vacat|terminat|ended|inactive|former|past|left').hasMatch(s)) return Tone.amber;
  return RegExp(r'active|current|live|ongoing').hasMatch(s) ? Tone.green : Tone.blue;
}

class _TenantCard extends StatelessWidget {
  const _TenantCard(this.t);
  final Tenant t;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final sub = [?t.unit, ?t.lease].join(' · ');
    return ItemCard(
      leading: Orb(child: Text(t.name[0].toUpperCase(), style: ts(16, w: w700, c: c.ink))),
      title: t.name,
      sub: sub.isEmpty ? null : sub,
      trailing: t.status == null ? null : TonePill(t.status!, _tone(t.status!)),
      chev: t.status == null,
      onTap: () => showGlassSheet(context, (sheet) => GlassSheet(step: 0, children: [
            SheetHead(t.name, sub.isEmpty ? 'Tenant' : sub),
            if (t.facts.isEmpty) Text('The society has no more details.', style: Txt.sub(c.sub)),
            for (final (l, v) in t.facts) SheetFact(l, v),
            LinkBtn(bold: 'Close', top: 12, onTap: () => Navigator.pop(sheet)),
          ])),
    );
  }
}
