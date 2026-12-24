import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/styles.dart';
import '../tenant/helpdesk.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/pressable.dart';
import '../widgets/sheet.dart';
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
  bool _loading = true, _sending = false;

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
    try {
      final d = await AppScope.of(context).helpdesk.detail(widget.id);
      if (mounted) setState(() => _d = d);
    } catch (_) {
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
    Widget note(String text, {bool retry = false}) => Glass(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text, style: Txt.body(c.sub, w: w600)),
            if (retry) LinkBtn(bold: 'Retry', top: 10, align: Alignment.centerLeft, onTap: _load),
          ]),
        );
    return InnerPage(
      title: 'Ticket',
      sub: 'Ticket details',
      onRefresh: _load,
      children: [
        if (d == null) _loading ? note('Loading ticket…') : note('We couldn’t load this ticket', retry: true) else ..._body(c, d, s),
      ],
    );
  }

  List<Widget> _body(AppTokens c, TicketDetail d, AppState s) {
    final t = d.ticket;
    final facts = [
      ('Reference', t.reference),
      ('Type', t.type),
      ('Category', t.category),
      ('Submitted', t.submittedAt == null ? '' : ticketDateTime(t.submittedAt!)),
      ('Due date', t.dueDate == null ? '' : ticketDate(t.dueDate!)),
      ('Preferred date', d.preferredDate == null ? '' : ticketDate(d.preferredDate!)),
      ('Escalation', d.escalation),
    ].where((f) => f.$2.isNotEmpty);
    return [
      Text(t.subject, style: Txt.title(c.ink)),
      const SizedBox(height: 10),
      Row(children: [StatusPill(t.status), const SizedBox(width: 14), if (t.priority.isNotEmpty) PriorityPill(t.priority)]),
      const SizedBox(height: 18),
      Glass(padding: const EdgeInsets.fromLTRB(16, 16, 16, 4), child: Column(children: [for (final (k, v) in facts) SheetFact(k, v)])),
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
        for (final u in d.updates) Padding(padding: const EdgeInsets.only(bottom: 10), child: _Update(u)),
      if (s.helpdesk.canReply) ...[
        const SizedBox(height: 14),
        GlassField(controller: _reply, hint: 'Write a reply', textarea: true, mb: 14),
        PrimaryBtn(_sending ? 'Sending…' : 'Send reply', disabled: _sending, onTap: _send),
      ],
    ];
  }
}

class _Update extends StatelessWidget {
  const _Update(this.u);
  final TicketUpdate u;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Glass(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text([if (u.author.isNotEmpty) u.author, if (u.at != null) ticketDate(u.at!)].join(' · '), style: Txt.sub(c.sub, w: w600))),
          if (u.status != null) StatusPill(u.status!),
        ]),
        const SizedBox(height: 6),
        Text(u.message, style: Txt.body(c.ink)),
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
