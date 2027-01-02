import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../app/app_state.dart';
import '../app/routes.dart';
import '../theme/tokens.dart';
import '../core/css.dart';
import '../widgets/bits.dart';
import '../widgets/controls.dart';
import '../widgets/box.dart';
import '../widgets/layouts.dart';
import '../widgets/pressable.dart';
import '../widgets/sheet.dart';

/// `#settings` — grouped rows, sync, sign out.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.tokens;

    Widget item(String icon, String title, {String? sub, bool chev = false, bool last = false, Color? text, Widget? trailing, required VoidCallback onTap}) => Pressable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: c.divider, width: borderPx(context)))),
            child: ItemRow(leading: Ico(icon, size: 40, color: text), title: title, sub: sub, chev: chev, color: text, trailing: trailing),
          ),
        );

    Widget group(List<Widget> items) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Glass(padding: const EdgeInsets.symmetric(horizontal: 16), child: Column(children: items)),
        );

    void sync() => s.load(() {
          final d = DateTime.now();
          final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
          s.sync('$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}');
        });

    // Turning it on asks for a fingerprint / face first.
    Future<void> bio() async {
      if (s.bioOn) {
        await s.disableBio();
        return s.toast('Biometric login is off');
      }
      s.toast(await s.enableBio() ? 'Biometric login is on' : 'Biometric login not turned on');
    }

    return MainPage(id: 'settings', onRefresh: () async {
      await s.loadFinancialYears(retry: true);
      if (s.financialYearsErr != null) throw StateError('years not loaded');
    }, children: [
      const PageHead('Settings', 'Account, data and security'),
      // The society this app is signed in to: its own logo and name, from the ERP.
      const Eyebrow('Society', top: 0),
      group([
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: ItemRow(leading: const Orb(size: 40, child: BrandLogo(height: 24, width: 24)), title: ClientScope.nameOf(context), sub: 'Your society'),
        ),
      ]),
      const Eyebrow('Account and data', top: 12),
      group([
        item('users', 'Linked accounts', sub: 'Switch between flats', chev: true, onTap: () => context.push(Paths.linkedAccounts)),
        item('sync', 'Sync now', sub: s.synced, onTap: sync),
        item('cal', 'Financial year', sub: s.financialYear, chev: true, last: true, onTap: () => context.push(Paths.financialYear)),
      ]),
      const Eyebrow('Security', top: 12),
      group([
        // Only on phones with a fingerprint or face set up (or still on, so it can be turned off).
        if (s.bioAvailable || s.bioOn)
          Semantics(
            toggled: s.bioOn,
            child: item('finger', 'Biometric login', sub: 'Fingerprint, face or screen lock', trailing: GlassSwitch(on: s.bioOn), onTap: bio),
          ),
        Semantics(
          toggled: s.hideRecents,
          child: item('lock', 'Hide app in Recents', sub: 'Show a blank card and block screenshots', trailing: GlassSwitch(on: s.hideRecents), onTap: () => s.setHideRecentsOn(!s.hideRecents)),
        ),
        item('key', 'Change password', chev: true, last: true, onTap: () => context.push(Paths.password)),
      ]),
      group([item('out', 'Sign out', sub: 'Ends the session and biometric login on this phone', text: c.danger, last: true, onTap: () => showGlassSheet(context, (_) => _SignOutSheet(onConfirm: () => s.busyWhile(s.signOut))))]),
    ]);
  }
}

/// "Sign out of Infrasure?": nothing ends until the resident says so.
class _SignOutSheet extends StatelessWidget {
  const _SignOutSheet({required this.onConfirm});
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) => GlassSheet(
        step: 0,
        children: [
          const SheetHead('Sign out of Infrasure?', 'You’ll need to sign in again, and biometric login on this phone is turned off.'),
          PrimaryBtn('Sign out', onTap: () {
            Navigator.pop(context);
            onConfirm();
          }),
          LinkBtn(bold: 'Cancel', top: 16, onTap: () => Navigator.pop(context)),
        ],
      );
}
