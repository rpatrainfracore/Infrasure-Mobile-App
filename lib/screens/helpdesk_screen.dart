import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../app/routes.dart';
import '../core/styles.dart';
import '../tenant/helpdesk.dart';
import '../theme/tokens.dart';
import '../theme/tones.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/pressable.dart';
import 'feed_cards.dart';

/// `/helpdesk` — "Ticket history": the resident's tickets, newest first, with a search, a filter and a sticky "New
/// ticket"; pull down (or the refresh button) to load again.
class HelpdeskScreen extends StatefulWidget {
  const HelpdeskScreen({super.key});

  @override
  State<HelpdeskScreen> createState() => _HelpdeskScreenState();
}

class _HelpdeskScreenState extends State<HelpdeskScreen> {
  final _q = TextEditingController();

  @override
  void initState() {
    super.initState();
    // After the first frame: loading tells the app's listeners, which must not happen while the tree builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppScope.of(context).helpdesk.load().ignore();
    });
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), h = s.helpdesk;
    void newTicket() => context.push(Paths.helpdeskNew);
    Future<void> refresh() async {
      await h.load(refresh: true);
      if (h.err != null && h.tickets != null) s.toast('Couldn’t refresh your tickets');
    }

    return ListenableBuilder(
      listenable: Listenable.merge([h, _q]),
      builder: (context, _) {
        final c = context.tokens;
        final all = h.tickets;
        final empty = all != null && all.isEmpty;
        final query = _q.text.trim();
        Widget note(String title, {String? sub, bool retry = false}) => Glass(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: Txt.body(c.sub, w: w600)),
                if (sub != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sub, style: Txt.sub(c.muted))),
                if (retry) LinkBtn(bold: 'Retry', top: 10, align: Alignment.centerLeft, onTap: () => h.load(refresh: true)),
              ]),
            );
        final List<Widget> body;
        if (all == null && h.err != null) {
          body = [note(h.err!, retry: true)];
        } else if (all == null) {
          body = [for (var i = 0; i < 3; i++) const Padding(padding: EdgeInsets.only(bottom: 12), child: SkeletonCard())];
        } else if (empty) {
          body = [
            Glass(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('No tickets yet', style: Txt.title(c.ink)),
                const SizedBox(height: 4),
                Text('Raise a request and we’ll keep you posted here.', style: Txt.sub(c.sub)),
                const SizedBox(height: 18),
                PrimaryBtn('+ New ticket', onTap: newTicket),
              ]),
            ),
          ];
        } else {
          final shown = h.shown(query);
          body = [
            Row(children: [
              Expanded(child: GlassField(controller: _q, icon: 'search', hint: 'Search tickets', mb: 0)),
              const SizedBox(width: 10),
              GlassIconButton('sync', label: 'Refresh', size: 58, onTap: refresh),
            ]),
            const SizedBox(height: 14),
            _Chips(filter: h.filter, onPick: h.setFilter),
            const SizedBox(height: 14),
            if (shown.isEmpty)
              note(query.isNotEmpty ? 'No tickets match' : 'No ${h.filter.label.toLowerCase()} tickets', sub: query.isNotEmpty ? 'Try another word or filter.' : null)
            else
              for (final t in shown) Padding(padding: const EdgeInsets.only(bottom: 12), child: TicketCard(t, onTap: () => context.push(Paths.ticket(t.id)))),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                AppIcon('lock', size: 15, color: c.muted),
                const SizedBox(width: 6),
                Flexible(child: Text('Only tickets created by your login are shown.', textAlign: TextAlign.center, style: Txt.sub(c.muted))),
              ]),
            ),
          ];
        }
        return InnerPage(
          title: 'Ticket history',
          eyebrow: 'Support activity',
          sub: 'A complete view of the requests you’ve raised.',
          onRefresh: refresh,
          footer: empty ? null : PrimaryBtn('+ New ticket', onTap: newTicket),
          children: body,
        );
      },
    );
  }
}

/// All · Open · Pending · Closed.
class _Chips extends StatelessWidget {
  const _Chips({required this.filter, required this.onPick});
  final TicketFilter filter;
  final void Function(TicketFilter f) onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final f in TicketFilter.values)
        Pressable(
          onTap: () => onPick(f),
          label: '${f.label} tickets',
          child: f == filter
              ? CssBox(radius: 999, color: c.control, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9), child: Text(f.label, style: Txt.sub(c.onControl, w: w700)))
              : Glass(radius: 999, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9), child: Text(f.label, style: Txt.sub(c.sub, w: w600))),
        ),
    ]);
  }
}

/// One ticket in the list: its reference and status, the request, type and category, the priority, and when it was
/// submitted and is due (red and "Overdue" once the day has passed with the ticket still not over). On the ticket's own
/// page it is the top of it: [full] shows the whole request, and without an [onTap] it is not a button.
class TicketCard extends StatelessWidget {
  const TicketCard(this.t, {super.key, this.onTap, this.full = false});
  final Ticket t;
  final VoidCallback? onTap;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final kind = [if (t.type.isNotEmpty) t.type, if (t.category.isNotEmpty) t.category].join(' · ');
    final due = t.dueDate, late = t.overdue(DateTime.now());
    return Pressable(
      onTap: onTap,
      button: onTap != null,
      child: Glass(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(child: Text(t.reference, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.sub(c.accentInk, w: w700))),
            const SizedBox(width: 12),
            StatusPill(t.status),
          ]),
          const SizedBox(height: 10),
          Text(t.subject, maxLines: full ? null : 2, overflow: full ? null : TextOverflow.ellipsis, style: Txt.body(c.ink, w: w700)),
          if (kind.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(kind, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.sub(c.muted))),
          if (t.priority.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: PriorityPill(t.priority)),
          if (t.submittedAt != null || due != null) ...[
            const SizedBox(height: 12),
            Container(height: .5, color: c.divider),
            const SizedBox(height: 10),
            Wrap(spacing: 16, runSpacing: 4, children: [
              if (t.submittedAt != null) Text('Submitted ${ticketDateTime(t.submittedAt!)}', style: Txt.sub(c.sub)),
              if (due != null) Text('Due ${ticketDate(due)}${late ? ' · Overdue' : ''}', style: Txt.sub(late ? c.danger : c.sub, w: late ? w700 : w500)),
            ]),
          ],
        ]),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, this.tone, {this.dot = false});
  final String label;
  final Tone tone;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final (:fill, :ink) = toneColors(tone, dark: c.dark);
    return CssBox(
      radius: 20,
      color: fill,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (dot) ...[Container(width: 7, height: 7, decoration: BoxDecoration(color: ink, shape: BoxShape.circle)), const SizedBox(width: 6)],
        Text(label, style: Txt.sub(ink, w: w700)),
      ]),
    );
  }
}

/// Pending amber, open blue, in progress purple, resolved and closed green.
Tone statusTone(TicketStatus s) => switch (s) {
      TicketStatus.pending => Tone.amber,
      TicketStatus.open => Tone.blue,
      TicketStatus.inProgress => Tone.purple,
      TicketStatus.resolved || TicketStatus.closed => Tone.green,
    };

class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key});
  final TicketStatus status;

  @override
  Widget build(BuildContext context) => _Pill(status.label, statusTone(status), dot: true);
}

/// Low green, high and urgent red, anything else (medium) amber.
class PriorityPill extends StatelessWidget {
  const PriorityPill(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    final l = label.toLowerCase();
    return _Pill(label, l.contains('high') || l.contains('urgent') || l.contains('critical') ? Tone.red : (l.contains('low') ? Tone.green : Tone.amber));
  }
}
