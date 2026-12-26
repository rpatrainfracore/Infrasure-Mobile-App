import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/styles.dart';
import '../tenant/my_approvals.dart';
import '../tenant/permissions.dart';
import '../theme/tokens.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/pill.dart';
import '../widgets/sheet.dart';
import 'module_page.dart';

/// "My Approvals": the requests the society's server lists for the resident, Pending first and History after. A tap opens
/// one; a pending one can be approved or rejected there, after a confirmation.
class ApprovalsScreen extends StatefulWidget {
  const ApprovalsScreen({super.key});

  @override
  State<ApprovalsScreen> createState() => _ApprovalsScreenState();
}

class _ApprovalsScreenState extends State<ApprovalsScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) => LoadedPage<MyApprovals>(
        module: AppModule.myApprovals,
        controller: (s) => s.approvals,
        isEmpty: (d) => d.isEmpty,
        emptyTitle: 'No approvals yet',
        emptySub: 'Requests that need your answer will show here. Pull down to check again.',
        soonSub: 'You’ll see your approvals here soon.',
        content: (context, d) {
          final shown = _tab == 0 ? d.pending : d.history;
          return [
            GlassSegmented(labels: ['Pending (${d.pending.length})', 'History (${d.history.length})'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
            const SizedBox(height: 16),
            if (shown.isEmpty) Glass(padding: const EdgeInsets.all(20), child: Text(_tab == 0 ? 'Nothing is waiting for you.' : 'No answered requests yet.', style: Txt.sub(context.tokens.sub))),
            for (final a in shown) Padding(padding: const EdgeInsets.only(bottom: 12), child: _ApprovalCard(a)),
          ];
        },
      );
}

class _ApprovalCard extends StatelessWidget {
  const _ApprovalCard(this.a);
  final Approval a;

  @override
  Widget build(BuildContext context) {
    final sub = [?a.category, ?a.requested].join(' · ');
    return ItemCard(
      leading: const Ico('chksq'),
      title: a.title,
      sub: sub.isEmpty ? null : sub,
      trailing: a.status == null ? null : TonePill(a.status!, statusTone(a.status!)),
      chev: a.status == null,
      onTap: () => showGlassSheet(context, (_) => _ApprovalSheet(a)),
    );
  }
}

/// The request's details; Approve and Reject ask first (the sheet turns to the question, Reject with an optional reason),
/// then send once.
class _ApprovalSheet extends StatefulWidget {
  const _ApprovalSheet(this.a);
  final Approval a;

  @override
  State<_ApprovalSheet> createState() => _ApprovalSheetState();
}

class _ApprovalSheetState extends State<_ApprovalSheet> {
  final _reason = TextEditingController();
  ApprovalAction? _asking;
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _send(ApprovalAction action) async {
    if (_busy) return;
    setState(() => _busy = true);
    final s = AppScope.of(context), nav = Navigator.of(context);
    final reason = _reason.text.trim();
    final ok = await s.approvals.act(widget.a, action, reason: reason.isEmpty || action == ApprovalAction.approve ? null : reason);
    s.toast(ok ? 'Request ${action.status.toLowerCase()}' : 'Couldn’t send your answer');
    if (!mounted) return;
    if (ok) {
      nav.pop();
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.a, c = context.tokens, s = AppScope.of(context), asking = _asking;
    final sub = [?a.category, ?a.requested].join(' · ');
    return GlassSheet(
      step: asking ?? 'details',
      children: [
        SheetHead(a.title, asking == null ? (sub.isEmpty ? 'Request' : sub) : '${asking == ApprovalAction.approve ? 'Approve' : 'Reject'} request'),
        if (asking != null) ...[
          Padding(padding: const EdgeInsets.only(bottom: 20), child: Text('${asking == ApprovalAction.approve ? 'Approve' : 'Reject'} this request? This can’t be undone.', style: Txt.body(c.ink))),
          if (asking == ApprovalAction.reject) ...[
            const FieldLabel('Reason', optional: true),
            GlassField(controller: _reason, hint: 'Why are you rejecting it?', textarea: true, mb: 20),
          ],
          PrimaryBtn(_busy ? 'Sending…' : (asking == ApprovalAction.approve ? 'Yes, approve' : 'Yes, reject'), disabled: _busy, onTap: () => _send(asking)),
          LinkBtn(bold: 'Go back', top: 16, disabled: _busy, onTap: () => setState(() => _asking = null)),
        ] else ...[
          if (a.facts.isEmpty) Text('The society has no more details.', style: Txt.sub(c.sub)),
          for (final (l, v) in a.facts) SheetFact(l, v),
          if (a.pending) ...[
            const SizedBox(height: 8),
            if (!s.approvals.canAct) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('Approving and rejecting from the app isn’t available yet.', style: Txt.sub(c.sub))),
            PrimaryBtn('Approve', disabled: !s.approvals.canAct, onTap: () => setState(() => _asking = ApprovalAction.approve)),
            LinkBtn(bold: 'Reject', top: 12, disabled: !s.approvals.canAct, onTap: () => setState(() => _asking = ApprovalAction.reject)),
          ],
          LinkBtn(bold: 'Close', top: a.pending ? 4 : 12, onTap: () => Navigator.pop(context)),
        ],
      ],
    );
  }
}
