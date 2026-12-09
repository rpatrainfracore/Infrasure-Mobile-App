import 'package:flutter/widgets.dart';

import '../app/app_state.dart';
import '../widgets/bits.dart';
import '../widgets/layouts.dart';

/// `#notifications` — tapping an unread item clears its dot (and the badge).
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return MainPage(id: 'notifications', children: [
      const PageHead('Notifications', 'Stay on top of what’s happening'),
      const Eyebrow('Today', top: 0),
      ItemCard(
        leading: const Ico('tool'),
        title: 'Maintenance reminder',
        sub: '₹4,250 due 5 Aug',
        trailing: s.dots.contains(0) ? const Dot() : null,
        onTap: () => s.readNotification(0),
      ),
      const SizedBox(height: 12),
      ItemCard(
        leading: const Ico('users', v: 'p'),
        title: 'Visitor at gate',
        sub: 'Amit Sharma is waiting at Gate 2',
        trailing: s.dots.contains(1) ? const Dot() : null,
        onTap: () => s.readNotification(1),
      ),
      const Eyebrow('Earlier'),
      const ItemCard(leading: Ico('cal', v: 'b'), title: 'Committee meeting', sub: 'AGM on 2 Aug, 6 PM', button: false),
    ]);
  }
}
