import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../app/routes.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../tenant/helpdesk.dart';
import '../theme/tokens.dart';
import '../widgets/app_page.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/pressable.dart';

/// `/helpdesk` — the resident's tickets, with a filter and a sticky "New ticket"; pull down to load again.
class HelpdeskScreen extends StatefulWidget {
  const HelpdeskScreen({super.key});

  @override
  State<HelpdeskScreen> createState() => _HelpdeskScreenState();
}

class _HelpdeskScreenState extends State<HelpdeskScreen> {
  @override
  void initState() {
    super.initState();
    // After the first frame: loading tells the app's listeners, which must not happen while the tree builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppScope.of(context).helpdesk.load().ignore();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), h = s.helpdesk;
    void newTicket() => context.push(Paths.helpdeskNew);
    return ListenableBuilder(
      listenable: h,
      builder: (context, _) {
        final c = context.tokens;
        final all = h.tickets;
        final empty = all != null && all.isEmpty;
        Widget note(String text, {bool retry = false}) => Glass(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(text, style: Txt.body(c.sub, w: w600)),
                if (retry) LinkBtn(bold: 'Retry', top: 10, align: Alignment.centerLeft, onTap: () => h.load(refresh: true)),
              ]),
            );
        final Widget body;
        if (all == null) {
          body = h.err != null ? note(h.err!, retry: true) : note('Loading tickets…');
        } else if (empty) {
          body = Glass(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('No tickets yet', style: Txt.title(c.ink)),
              const SizedBox(height: 4),
              Text('Raise a request and we’ll keep you posted here.', style: Txt.sub(c.sub)),
              const SizedBox(height: 18),
              PrimaryBtn('+ New ticket', onTap: newTicket),
            ]),
          );
        } else {
          final shown = h.shown;
          body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Chips(filter: h.filter, onPick: h.setFilter),
            const SizedBox(height: 14),
            if (shown.isEmpty)
              note('No ${h.filter.label.toLowerCase()} tickets')
            else
              for (final t in shown) Padding(padding: const EdgeInsets.only(bottom: 12), child: TicketCard(t, onTap: () => context.push(Paths.ticket(t.id)))),
          ]);
        }
        return InnerPage(
          title: 'Helpdesk',
          sub: 'My tickets',
          onRefresh: () async {
            await h.load(refresh: true);
            if (h.err != null && h.tickets != null) s.toast('Couldn’t refresh your tickets');
          },
          footer: empty ? null : PrimaryBtn('+ New ticket', onTap: newTicket),
          children: [body],
        );
      },
    );
  }
}

/// All · Open · Resolved.
class _Chips extends StatelessWidget {
  const _Chips({required this.filter, required this.onPick});
  final TicketFilter filter;
  final void Function(TicketFilter f) onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Row(children: [
      for (final f in TicketFilter.values)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Pressable(
            onTap: () => onPick(f),
            label: '${f.label} tickets',
            child: f == filter
                ? CssBox(radius: 999, color: c.control, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9), child: Text(f.label, style: Txt.sub(c.onControl, w: w700)))
                : Glass(radius: 999, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9), child: Text(f.label, style: Txt.sub(c.sub, w: w600))),
          ),
        ),
    ]);
  }
}

/// One ticket in the list: subject and status, then number and type, then priority and date.
class TicketCard extends StatelessWidget {
  const TicketCard(this.t, {super.key, required this.onTap});
  final Ticket t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final line = [if (t.number.isNotEmpty) t.number, if (t.type.isNotEmpty) t.type].join(' · ');
    return Pressable(
      onTap: onTap,
      child: Glass(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(t.subject, maxLines: 2, overflow: TextOverflow.ellipsis, style: Txt.body(c.ink, w: w700))),
            const SizedBox(width: 12),
            StatusPill(t.status),
          ]),
          if (line.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.sub(c.sub))),
          const SizedBox(height: 10),
          Row(children: [
            if (t.priority.isNotEmpty) PriorityText(t.priority),
            const Spacer(),
            if (t.createdAt != null) Text(ticketDate(t.createdAt!), style: Txt.sub(c.muted)),
          ]),
        ]),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key});
  final TicketStatus status;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final (fill, ink) = switch (status) {
      TicketStatus.open => (c.accentSoft, c.accentInk),
      TicketStatus.inProgress => (c.controlInk.withValues(alpha: .14), c.controlInk),
      TicketStatus.resolved => (c.okSoft, c.ok),
      TicketStatus.closed => (c.sub.withValues(alpha: .14), c.sub),
    };
    return CssBox(
      radius: 20,
      color: fill,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      insets: [sh(0, 1, 0, 0, c.pillInset)],
      child: Text(status.label, style: Txt.sub(ink, w: w700)),
    );
  }
}

/// "● High": the dot is red for the urgent ones.
class PriorityText extends StatelessWidget {
  const PriorityText(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final l = label.toLowerCase();
    final dot = l.contains('high') || l.contains('urgent') || l.contains('critical') ? c.danger : (l.contains('low') ? c.muted : c.accentInk);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
      const SizedBox(width: 6),
      Text(label, style: Txt.sub(c.sub, w: w600)),
    ]);
  }
}
