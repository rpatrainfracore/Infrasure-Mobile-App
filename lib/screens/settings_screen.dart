import 'package:flutter/widgets.dart';

import '../app/app_state.dart';
import '../core/colors.dart';
import '../core/css.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/layouts.dart';
import '../widgets/pressable.dart';

/// `#settings` — grouped rows, sync, sign out.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = AppColors.of(context);
    void soon() => s.toast('Coming soon — we’re working on it');

    Widget item(String icon, String title, {String? sub, bool chev = false, bool last = false, Color? text, required VoidCallback onTap}) => Pressable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: c.line, width: borderPx(context)))),
            child: ItemRow(leading: Ico(icon, size: 40, color: text), title: title, sub: sub, chev: chev, color: text),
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

    return MainPage(id: 'settings', children: [
      const PageHead('Settings', 'Account, data and security'),
      group([
        item('users', 'Linked accounts', sub: 'Switch between flats', chev: true, onTap: soon),
        item('sync', 'Sync now', sub: s.synced, onTap: sync),
        item('cal', 'Financial year', sub: '2025–26', last: true, onTap: soon),
      ]),
      group([item('key', 'Change password', chev: true, last: true, onTap: soon)]),
      group([item('out', 'Sign out', text: AppColors.danger, last: true, onTap: () => s.load(() => s.go('login')))]),
    ]);
  }
}
