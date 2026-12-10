import 'package:flutter/widgets.dart';

import '../app/app_state.dart';
import '../core/colors.dart';
import '../core/styles.dart';
import '../widgets/bits.dart';
import '../widgets/layouts.dart';

/// `#notifications` — tapping an unread item clears its dot (and the badge).
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = AppColors.of(context);
    // Time on top, the unread dot under it (or room for it, so read and unread rows line up).
    Widget when(String time, bool unread) => Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(time, style: Txt.sub(c.sub)),
          const SizedBox(height: 8),
          unread ? const Dot() : const SizedBox(height: 10),
        ]);
    return MainPage(id: 'notifications', children: [
      const PageHead('Notifications', 'Updates from your society'),
      const Eyebrow('Today', top: 0),
      ItemCard(
        leading: const Ico('tool'),
        title: 'Maintenance due',
        sub: '₹4,250 due on 5\u00A0Aug', // no-break spaces keep dates and times whole
        trailing: when('10:42\u00A0AM', s.dots.contains(0)),
        onTap: () => s.readNotification(0),
      ),
      const SizedBox(height: 12),
      ItemCard(
        leading: const Ico('users'),
        title: 'Visitor at the gate',
        sub: 'Amit Sharma is waiting at Gate 2',
        trailing: when('9:15\u00A0AM', s.dots.contains(1)),
        onTap: () => s.readNotification(1),
      ),
      const Eyebrow('Earlier'),
      ItemCard(leading: const Ico('cal'), title: 'AGM notice', sub: 'Annual meeting on 2\u00A0Aug at 6\u00A0PM', trailing: when('Yesterday', false), button: false),
    ]);
  }
}
