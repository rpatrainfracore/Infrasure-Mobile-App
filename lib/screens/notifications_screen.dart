import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../app/app_state.dart';
import '../app/routes.dart';
import '../core/styles.dart';
import '../feed/feed.dart';
import '../tenant/demo_resident.dart';
import '../theme/tokens.dart';
import '../widgets/app_page.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';

/// The number on the bell: 1 to 9, then "9+".
String badgeLabel(int n) => n > 9 ? '9+' : '$n';

/// The bell in Home's and Community's headers, with the unread count on it (gone when all are read).
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.tokens;
    final n = s.unreadCount;
    return Stack(clipBehavior: Clip.none, children: [
      GlassIconButton('bell', label: n == 0 ? 'Notifications' : 'Notifications, $n unread', onTap: () => context.push(Paths.notifications)),
      if (n > 0)
        Positioned(
          top: -3,
          right: -3,
          child: IgnorePointer(
            child: ExcludeSemantics(
              // The accent as an ink on the page reads at 4.5:1, so the page's colour reads on it too.
              child: Container(
                constraints: const BoxConstraints(minWidth: 20),
                height: 20,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.accentInk, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.base, width: 1.5)),
                child: Text(badgeLabel(n), textScaler: TextScaler.noScaling, style: ts(11, w: w800, c: c.base, ls: 0, h: 1)),
              ),
            ),
          ),
        ),
    ]);
  }
}

/// `/notifications` — full screen, from the bell: today's and earlier ones. A tap marks one read.
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day);
    final today = [for (final n in s.notices) if (!n.at.isBefore(midnight)) n];
    final earlier = [for (final n in s.notices) if (n.at.isBefore(midnight)) n];

    List<Widget> group(String title, List<AppNotice> list, {double top = 26}) => [
          if (list.isNotEmpty) Eyebrow(title, top: top),
          for (final n in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _Row(n, unread: s.unread.contains(n.id), midnight: midnight, onTap: () => s.readNotification(n.id)),
            ),
        ];

    return InnerPage(title: 'Notifications', sub: 'Updates from ${ClientScope.nameOf(context)}', children: [
      if (s.unreadCount > 0) LinkBtn(bold: 'Mark all as read', top: 0, align: Alignment.centerRight, onTap: s.readAllNotifications),
      ...group('Today', today, top: 8),
      ...group('Earlier', earlier, top: today.isEmpty ? 8 : 14),
      if (s.notices.isEmpty)
        Glass(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('You’re all caught up', style: Txt.title(context.tokens.ink)),
            const SizedBox(height: 4),
            Text('Bills to pay, requests waiting and your next booking will show here.', style: Txt.sub(context.tokens.sub)),
          ]),
        ),
    ]);
  }
}

class _Row extends StatelessWidget {
  const _Row(this.n, {required this.unread, required this.midnight, required this.onTap});
  final AppNotice n;
  final bool unread;
  final DateTime midnight;
  final VoidCallback onTap;

  /// "10:42 AM" today, "Yesterday", then "12 Dec".
  String get _when {
    if (n.live) return 'Now';
    if (n.at.isBefore(midnight)) {
      return n.at.isBefore(DateTime(midnight.year, midnight.month, midnight.day - 1)) ? '${n.at.day} ${monthShort(n.at)}' : 'Yesterday';
    }
    final h = n.at.hour % 12 == 0 ? 12 : n.at.hour % 12;
    return '$h:${n.at.minute.toString().padLeft(2, '0')}\u00A0${n.at.hour < 12 ? 'AM' : 'PM'}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return ItemCard(
      button: unread,
      leading: Ico(n.icon),
      title: n.title,
      sub: n.body,
      onTap: unread ? onTap : null,
      // Time on top, the unread dot under it (or room for it, so read and unread rows line up).
      trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(_when, style: Txt.sub(c.sub)),
        const SizedBox(height: 8),
        unread ? Semantics(label: 'Unread', child: const Dot()) : const SizedBox(height: 10),
      ]),
    );
  }
}
