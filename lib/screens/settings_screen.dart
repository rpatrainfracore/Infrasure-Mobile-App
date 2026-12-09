import 'package:flutter/widgets.dart';

import '../app/app_state.dart';
import '../core/colors.dart';
import '../core/css.dart';
import '../widgets/app_icon.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/layouts.dart';
import '../widgets/pressable.dart';

/// `#settings` — grouped rows, sync, log out.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = AppColors.of(context);
    void soon() => s.toast('Coming soon');

    /// `.sico`: tinted circle using its own `currentColor`.
    Widget sico(String icon, Color col) => CssBox(
          radius: 999,
          width: 40,
          height: 40,
          color: mix(col, .14),
          layers: [CssRadial(const Offset(.3, .22), [(const Color(0xCCFFFFFF), 0), (const Color(0xCCFFFFFF), .08), (null, .34)])],
          insets: [sh(0, -4, 8, 0, mix(col, .14))],
          child: Center(child: AppIcon(icon, color: col)),
        );

    Widget item(String icon, Color col, String title, {String? sub, bool chev = false, bool last = false, Color? text, required VoidCallback onTap}) => Pressable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: c.line, width: borderPx(context)))),
            child: ItemRow(leading: sico(icon, col), title: title, sub: sub, chev: chev, color: text),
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
      const PageHead('Settings', 'Manage your account'),
      group([
        item('users', const Color(0xFF7048B0), 'Manage accounts', sub: 'Multi-login', chev: true, onTap: soon),
        item('sync', const Color(0xFF3A82B5), 'Sync data', sub: s.synced, onTap: sync),
        item('cal', const Color(0xFF4E62A9), 'Financial year', sub: 'FY 2025–26', last: true, onTap: soon),
      ]),
      group([item('key', c.accent, 'Change password', chev: true, last: true, onTap: soon)]),
      group([item('out', AppColors.danger, 'Log out', text: AppColors.danger, last: true, onTap: () => s.load(() => s.go('login')))]),
    ]);
  }
}
