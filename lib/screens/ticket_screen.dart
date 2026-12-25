import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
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
import '../widgets/sheet.dart';
import 'feed_cards.dart';
import 'helpdesk_screen.dart';

/// `/helpdesk/ticket/:id` — one ticket: status, details, photos, the timeline and, once the server takes replies, a reply box.
class TicketScreen extends StatefulWidget {
  const TicketScreen({super.key, required this.id});
  final String id;

  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  final _reply = TextEditingController();
  TicketDetail? _d;
  bool _loading = true, _sending = false, _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    _failed = false;
    try {
      final d = await AppScope.of(context).helpdesk.detail(widget.id);
      if (mounted) setState(() => _d = d);
    } catch (_) {
      _failed = true;
      // _d stays as it was: the page says it could not load (or keeps the last good copy)
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final text = _reply.text.trim();
    if (text.isEmpty || _sending) return;
    final s = AppScope.of(context);
    setState(() => _sending = true);
    try {
      final d = await s.helpdesk.reply(widget.id, text);
      if (!mounted) return;
      _reply.clear();
      setState(() => _d = d);
    } catch (_) {
      s.toast('We couldn’t send your reply. Please try again.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.tokens;
    final d = _d;
    // The list already has the top of the ticket: it shows at once while the rest loads.
    final summary = d?.ticket ?? s.helpdesk.tickets?.where((t) => t.id == widget.id).firstOrNull;
    Widget note(String text, {bool retry = false}) => Glass(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text, style: Txt.body(c.sub, w: w600)),
            if (retry) LinkBtn(bold: 'Retry', top: 10, align: Alignment.centerLeft, onTap: _load),
          ]),
        );
    return InnerPage(
      title: 'Ticket details',
      eyebrow: 'Support activity',
      sub: 'A complete view of this request.',
      onRefresh: () async {
        await _load();
        if (_failed) throw StateError('ticket not loaded');
      },
      children: [
        if (summary != null) TicketCard(summary, full: true),
        if (d == null) ...[
          if (summary != null) const SizedBox(height: 12),
          if (_loading) const SkeletonCard() else note('We couldn’t load this ticket', retry: true),
        ] else
          ..._body(c, d, s),
      ],
    );
  }

  List<Widget> _body(AppTokens c, TicketDetail d, AppState s) {
    // The card on top has the reference, type, dates and pills; what is left is here.
    final facts = [
      ('Preferred date', d.preferredDate == null ? '' : ticketDate(d.preferredDate!)),
      ('Escalation level', d.escalation),
    ].where((f) => f.$2.isNotEmpty).toList();
    return [
      if (facts.isNotEmpty) ...[
        const SizedBox(height: 12),
        Glass(padding: const EdgeInsets.fromLTRB(16, 16, 16, 4), child: Column(children: [for (final (k, v) in facts) SheetFact(k, v)])),
      ],
      if (d.description.isNotEmpty) ...[
        const Eyebrow('Description'),
        Glass(padding: const EdgeInsets.all(16), child: Text(d.description, style: Txt.body(c.ink))),
      ],
      if (d.photos.isNotEmpty) ...[
        const Eyebrow('Photos'),
        Wrap(spacing: 12, runSpacing: 12, children: [
          for (final url in d.photos)
            Pressable(
              onTap: () => showPhoto(context, NetworkImage(url)),
              label: 'View photo',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: SizedBox(width: 96, height: 96, child: Image.network(url, fit: BoxFit.cover, cacheWidth: 300, errorBuilder: (_, _, _) => ColoredBox(color: c.glassBorder, child: Center(child: AppIcon('imgx', color: c.muted))))),
              ),
            ),
        ]),
      ],
      const Eyebrow('Updates'),
      if (d.updates.isEmpty)
        Glass(padding: const EdgeInsets.all(16), child: Text('No updates yet', style: Txt.body(c.sub, w: w600)))
      else
        for (final (i, u) in d.updates.indexed) _Step(u, last: i == d.updates.length - 1),
      if (s.helpdesk.canReply) ...[
        const SizedBox(height: 14),
        GlassField(controller: _reply, hint: 'Write a reply', textarea: true, mb: 14),
        PrimaryBtn(_sending ? 'Sending…' : 'Send reply', disabled: _sending, onTap: _send),
      ],
    ];
  }
}

/// One step of the timeline: a dot on a line (in the status's colour), and the update beside it.
class _Step extends StatelessWidget {
  const _Step(this.u, {required this.last});
  final TicketUpdate u;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final dot = u.status == null ? c.accent : toneColors(statusTone(u.status!), dark: c.dark).ink;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 18,
          child: Column(children: [
            Padding(padding: const EdgeInsets.only(top: 18), child: Container(width: 12, height: 12, decoration: BoxDecoration(color: dot, shape: BoxShape.circle))),
            if (!last) Expanded(child: Container(width: 2, margin: const EdgeInsets.only(top: 4), color: c.divider)),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: last ? 0 : 12),
            child: Glass(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(u.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.sub(c.ink, w: w700))),
                  if (u.status != null) ...[const SizedBox(width: 8), StatusPill(u.status!)],
                ]),
                if (u.at != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(ticketDateTime(u.at!), style: Txt.sub(c.muted))),
                const SizedBox(height: 8),
                Text(u.message, style: Txt.body(c.ink)),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// A photo full screen: pinch to zoom, tap anywhere or the close button to leave.
Future<void> showPhoto(BuildContext context, ImageProvider image) => showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close photo',
      barrierColor: Colors.black.withValues(alpha: .92),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (ctx, _, _) => SafeArea(
        child: Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => Navigator.pop(ctx),
              child: InteractiveViewer(child: Center(child: Image(image: image, fit: BoxFit.contain, errorBuilder: (_, _, _) => const AppIcon('imgx', size: 48, color: Colors.white70)))),
            ),
          ),
          Positioned(top: 8, right: 8, child: GlassIconButton('close', label: 'Close', size: 44, onTap: () => Navigator.pop(ctx))),
        ]),
      ),
    );
