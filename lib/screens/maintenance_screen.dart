import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../tenant/helpdesk.dart' show ticketDate;
import '../tenant/maintenance.dart';
import '../tenant/permissions.dart';
import '../theme/tokens.dart';
import '../theme/tones.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/pill.dart';
import '../widgets/pressable.dart';
import '../widgets/sheet.dart';
import 'feed_cards.dart';
import 'pay_chooser.dart';

/// `/maintenance` — the resident's bills in two tabs, Pending and Paid. Paying moves a bill from one to the other.
class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key});

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  var _tab = 0; // 0 pending, 1 paid
  bool _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    final m = AppScope.of(context).maintenance;
    Future.microtask(m.load);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), m = s.maintenance;
    return ListenableBuilder(
      listenable: m,
      builder: (context, _) {
        final c = context.tokens;
        final bills = m.bills;
        final pending = m.pending, paid = [...m.paid]..sort((a, b) => b.payment!.paidAt.compareTo(a.payment!.paidAt));
        final now = DateTime.now();
        pending.sort((a, b) => (a.dueDate ?? DateTime(9999)).compareTo(b.dueDate ?? DateTime(9999)));

        final List<Widget> body;
        if (bills == null && m.err != null) {
          body = [
            Glass(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.err!, style: Txt.body(c.sub, w: w600)),
                LinkBtn(bold: 'Retry', top: 10, align: Alignment.centerLeft, onTap: () => m.load(refresh: true)),
              ]),
            ),
          ];
        } else if (bills == null) {
          body = [for (var i = 0; i < 2; i++) const Padding(padding: EdgeInsets.only(bottom: 12), child: SkeletonCard())];
        } else {
          body = [
            GlassSegmented(labels: ['Pending (${pending.length})', 'Paid (${paid.length})'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
            const SizedBox(height: 16),
            AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
              child: KeyedSubtree(
                key: ValueKey(_tab),
                child: _tab == 0 ? _PendingTab(bills: pending, total: m.totalDue, now: now, s: s) : _PaidTab(bills: paid, s: s),
              ),
            ),
          ];
        }
        return InnerPage(
          title: AppModule.myMaintenance.title,
          sub: 'Your dues and payment history',
          onRefresh: () async {
            await m.load(refresh: true);
            if (m.err != null) throw StateError('bills not loaded');
          },
          children: body,
        );
      },
    );
  }
}

class _PendingTab extends StatelessWidget {
  const _PendingTab({required this.bills, required this.total, required this.now, required this.s});
  final List<Bill> bills;
  final double total;
  final DateTime now;
  final AppState s;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens, ink = c.dueInk;
    final late = bills.where((b) => b.overdue(now)).toList();
    final waiting = bills.isNotEmpty && bills.every((b) => b.isProcessing);
    final next = bills.map((b) => b.dueDate).whereType<DateTime>().firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (bills.isNotEmpty) ...[
        DueBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('TOTAL DUE', style: Txt.eyebrow(ink))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(color: c.duePill, borderRadius: BorderRadius.circular(20)),
                child: Text(waiting ? 'Pending' : (late.isEmpty ? 'Due' : 'Overdue'), style: Txt.sub(c.shine, w: w700)),
              ),
            ]),
            const SizedBox(height: 8),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(rupees(total), style: Txt.amount(ink))),
            const SizedBox(height: 4),
            Text(
              bills.length > 1 ? '${bills.length} bills · ${late.isEmpty ? (next == null ? 'to pay' : 'next due ${ticketDate(next)}') : '${late.length} overdue'}' : (waiting ? 'Waiting for your bank to confirm' : (next == null ? 'To pay' : 'Due on ${ticketDate(next)}')),
              style: Txt.sub(ink, w: w600),
            ),
          ]),
        ),
        const SizedBox(height: 20),
      ],
      _AnimatedBills(
        bills: bills,
        empty: const _Empty('All clear 🎉', 'Nothing to pay'),
        card: (b) => _PendingCard(
          bill: b,
          now: now,
          onPay: () => showPay(context, s, b),
          onCheck: () => s.checkPayment(b),
          onPayAgain: () async {
            var again = false; // the way to pay opens once this sheet is gone: a sheet opened as another closes is ignored
            await showGlassSheet(context, (_) => _PayAgainSheet(onConfirm: () => again = true));
            if (again && context.mounted) showPay(context, s, b);
          },
        ),
      ),
    ]);
  }
}

class _PaidTab extends StatelessWidget {
  const _PaidTab({required this.bills, required this.s});
  final List<Bill> bills;
  final AppState s;

  @override
  Widget build(BuildContext context) => _AnimatedBills(
        bills: bills,
        empty: const _Empty('No payments yet', 'Bills you pay will show up here with their receipt.'),
        card: (b) => _PaidCard(bill: b, onReceipt: () => showReceiptSheet(context, s, b)),
      );
}

class _Empty extends StatelessWidget {
  const _Empty(this.title, this.sub);
  final String title, sub;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Glass(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
      child: Column(children: [
        Text(title, textAlign: TextAlign.center, style: Txt.title(c.ink)),
        const SizedBox(height: 6),
        Text(sub, textAlign: TextAlign.center, style: Txt.sub(c.sub)),
      ]),
    );
  }
}

class _PendingCard extends StatelessWidget {
  const _PendingCard({required this.bill, required this.now, required this.onPay, required this.onCheck, required this.onPayAgain});
  final Bill bill;
  final DateTime now;
  final VoidCallback onPay, onCheck, onPayAgain;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final late = bill.overdue(now), due = bill.dueDate;
    return Glass(
      padding: const EdgeInsets.all(16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(bill.label, style: Txt.sub(c.sub, w: w600)),
            const SizedBox(height: 2),
            Text(rupees(bill.amount), style: Txt.title(c.ink).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            if (bill.isProcessing)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Waiting for ${bill.payment!.method} to confirm', style: Txt.sub(c.sub)),
                  Wrap(spacing: 20, children: [
                    LinkBtn(bold: 'Check status', top: 6, onTap: onCheck),
                    LinkBtn(bold: 'Pay again', top: 6, onTap: onPayAgain),
                  ]),
                ]),
              )
            else if (due != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Due ${ticketDate(due)}${late ? ' · Overdue' : ''}', style: Txt.sub(late ? c.danger : c.sub, w: late ? w700 : w500)),
              ),
          ]),
        ),
        const SizedBox(width: 12),
        if (bill.isProcessing) const TonePill('Payment pending', Tone.amber, dot: true) else SizedBox(width: 96, child: PrimaryBtn('Pay', height: 46, onTap: onPay)),
      ]),
    );
  }
}

class _PaidCard extends StatelessWidget {
  const _PaidCard({required this.bill, required this.onReceipt});
  final Bill bill;
  final VoidCallback onReceipt;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final p = bill.payment!;
    return Glass(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(bill.label, style: Txt.sub(c.sub, w: w600)),
              const SizedBox(height: 2),
              Text(rupees(bill.amount), style: Txt.title(c.ink).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            ]),
          ),
          const TonePill('Paid', Tone.green, dot: true),
        ]),
        const SizedBox(height: 12),
        Container(height: .5, color: c.divider),
        const SizedBox(height: 10),
        Text('Paid on ${ticketDate(p.paidAt)} · ${p.method}', style: Txt.sub(c.sub)),
        if (p.reference.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text('Ref ${p.reference}', maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.sub(c.muted))),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerRight,
          child: Pressable(
            onTap: onReceipt,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                AppIcon('receipt', size: 18, color: c.accentInk),
                const SizedBox(width: 6),
                Text('View receipt', style: Txt.sub(c.accentInk, w: w700)),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// A list of bill cards where a bill that leaves folds away and one that arrives unfolds, instead of jumping.
class _AnimatedBills extends StatefulWidget {
  const _AnimatedBills({required this.bills, required this.card, required this.empty});
  final List<Bill> bills;
  final Widget Function(Bill b) card;
  final Widget empty;

  @override
  State<_AnimatedBills> createState() => _AnimatedBillsState();
}

class _Held {
  _Held(this.bill, {this.fresh = false}) : leaving = false;
  Bill bill;
  bool leaving, fresh;
}

class _AnimatedBillsState extends State<_AnimatedBills> {
  late List<_Held> _held = [for (final b in widget.bills) _Held(b)];

  @override
  void didUpdateWidget(_AnimatedBills old) {
    super.didUpdateWidget(old);
    final now = {for (final b in widget.bills) b.id: b};
    final next = <_Held>[];
    for (final h in _held) {
      final b = now.remove(h.bill.id);
      if (b != null) {
        h.bill = b;
        h.leaving = false;
        next.add(h);
      } else {
        h.leaving = true;
        next.add(h);
      }
    }
    // Arrivals go where the new list puts them: the paid tab lists the newest first.
    for (final b in now.values) {
      next.insert(widget.bills.indexWhere((x) => x.id == b.id).clamp(0, next.length), _Held(b, fresh: true));
    }
    _held = next;
  }

  void _gone(_Held h) {
    if (mounted && h.leaving) setState(() => _held.remove(h));
  }

  @override
  Widget build(BuildContext context) {
    if (_held.isEmpty) return widget.empty;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final h in _held)
        _Slot(key: ValueKey(h.bill.id), leaving: h.leaving, fresh: h.fresh, onGone: () => _gone(h), child: Padding(padding: const EdgeInsets.only(bottom: 12), child: widget.card(h.bill))),
    ]);
  }
}

/// Unfolds in when new, folds away (shrinks and fades) when [leaving], then calls [onGone].
class _Slot extends StatefulWidget {
  const _Slot({super.key, required this.child, required this.leaving, required this.fresh, required this.onGone});
  final Widget child;
  final bool leaving, fresh;
  final VoidCallback onGone;

  @override
  State<_Slot> createState() => _SlotState();
}

class _SlotState extends State<_Slot> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 380), value: widget.fresh ? 0 : 1);
  late final CurvedAnimation _curve = CurvedAnimation(parent: _a, curve: Ease.css);

  @override
  void initState() {
    super.initState();
    _a.addStatusListener((st) {
      if (st == AnimationStatus.dismissed && widget.leaving) WidgetsBinding.instance.addPostFrameCallback((_) => widget.onGone());
    });
    if (widget.fresh) _a.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _a.duration = Duration.zero;
  }

  @override
  void didUpdateWidget(_Slot old) {
    super.didUpdateWidget(old);
    if (widget.leaving && !old.leaving) {
      _a.reverse();
    } else if (!widget.leaving && old.leaving) {
      _a.forward();
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(sizeFactor: _curve, alignment: Alignment.topCenter, child: FadeTransition(opacity: _curve, child: widget.child));
}

/// Before paying a bill whose payment is still waiting: it may have gone through.
class _PayAgainSheet extends StatelessWidget {
  const _PayAgainSheet({required this.onConfirm});
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) => GlassSheet(
        step: 0,
        children: [
          const SheetHead('Pay again?', 'If money was deducted, don’t pay again — contact the society office.'),
          PrimaryBtn('Pay again', onTap: () {
            Navigator.pop(context);
            onConfirm();
          }),
          LinkBtn(bold: 'Cancel', top: 16, onTap: () => Navigator.pop(context)),
        ],
      );
}
