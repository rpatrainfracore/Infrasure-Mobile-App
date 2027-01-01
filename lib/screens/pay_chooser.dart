import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/styles.dart';
import '../tenant/maintenance.dart';
import '../tenant/permissions.dart' show why;
import '../payments/upi.dart' show upiId;
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/overlays.dart';
import '../widgets/bits.dart';
import '../widgets/controls.dart';
import '../widgets/sheet.dart';
import '../tenant/helpdesk.dart' show ticketDate, ticketDateTime;
import 'pay_sheets.dart';
import 'upi_sheet.dart';

enum PayMethod { card, bank, upi }

/// Pay [bill]: choose card, net banking or UPI, then that method's sheet (opened once the chooser is gone: a sheet
/// opened in the same breath as another closes is ignored).
Future<void> showPay(BuildContext context, AppState s, Bill bill) async {
  PayMethod? pick;
  s.maintenance.loadConfig().ignore();
  await showGlassSheet(context, (_) => _PayChooser(state: s, bill: bill, onPick: (m) => pick = m));
  if (!context.mounted) return;
  switch (pick) {
    case PayMethod.card:
      await showCardSheet(context, s, bill);
    case PayMethod.bank:
      await showBankSheet(context, s, bill);
    case PayMethod.upi:
      await showUpiSheet(context, s, bill);
    case null:
  }
}

class _PayChooser extends StatelessWidget {
  const _PayChooser({required this.state, required this.bill, required this.onPick});
  final AppState state;
  final Bill bill;
  final void Function(PayMethod m) onPick;

  @override
  Widget build(BuildContext context) {
    void pick(PayMethod m) {
      onPick(m);
      Navigator.pop(context);
    }

    return GlassSheet(
      step: 0,
      children: [
        SheetHead('Pay ${rupees(bill.amount)}', 'Maintenance – ${bill.label}'),
        ItemCard(leading: const Ico('card'), title: 'Credit or debit card', chev: true, onTap: () => pick(PayMethod.card)),
        const SizedBox(height: 10),
        ItemCard(leading: const Ico('bank'), title: 'Net banking', chev: true, onTap: () => pick(PayMethod.bank)),
        const SizedBox(height: 10),
        ListenableBuilder(
          listenable: state.maintenance,
          builder: (context, _) {
            final cfg = state.maintenance.config;
            final ready = cfg?.upiReady ?? false;
            final id = ready ? upiId(cfg!.upiId!) : null; // as it is sent: trimmed and lower case
            return Opacity(
              opacity: ready ? 1 : .55,
              child: ItemCard(
                leading: const Ico('qr'),
                title: 'UPI',
                sub: id != null ? 'Pay to\n$id' : (cfg == null ? 'Checking…' : 'UPI isn’t set up for your society yet'),
                trailing: id == null ? null : _CopyId(state: state, id: id),
                chev: ready,
                button: ready,
                onTap: ready ? () => pick(PayMethod.upi) : null,
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Copies the society's UPI ID, so it can be pasted into a UPI app's "Pay to UPI ID" to check it.
class _CopyId extends StatelessWidget {
  const _CopyId({required this.state, required this.id});
  final AppState state;
  final String id;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Copy UPI ID',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            Clipboard.setData(ClipboardData(text: id)).ignore();
            state.toast('UPI ID copied');
          },
          child: SizedBox(width: 40, height: 44, child: Center(child: AppIcon('copy', size: 20, color: context.tokens.muted))),
        ),
      );
}

/// The receipt of a paid bill: the society, the amount, when and how, the references; shareable as text. A bill the
/// society's server paid out also asks for the society's own receipt: its details are added, or, if it is a file (a
/// PDF), it is handed to the phone's share sheet (which can open it too).
Future<void> showReceiptSheet(BuildContext context, AppState s, Bill bill) => showGlassSheet(context, (_) => _Receipt(state: s, bill: bill));

class _Receipt extends StatefulWidget {
  const _Receipt({required this.state, required this.bill});
  final AppState state;
  final Bill bill;

  @override
  State<_Receipt> createState() => _ReceiptState();
}

class _ReceiptState extends State<_Receipt> {
  ReceiptAnswer? _answer;
  bool _loading = false, _failed = false, _sharing = false;

  bool get _asks => widget.bill.payment?.receiptId != null;

  @override
  void initState() {
    super.initState();
    if (_asks) _fetch();
  }

  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final a = await widget.state.maintenance.receipt(widget.bill);
      if (!mounted) return;
      setState(() => _answer = a);
    } catch (e) {
      debugPrint('Receipt not loaded: ${why(e)}');
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// One share at a time: a second tap while the sheet is being handed over does nothing.
  Future<void> _share(Future<void> Function() go) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      await go();
    } catch (e) {
      debugPrint('Receipt not shared: ${why(e)}');
      if (mounted) widget.state.toast('Couldn’t share the receipt');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bill = widget.bill, state = widget.state, p = bill.payment!, c = context.tokens;
    final a = _answer;
    final file = a is ReceiptFile ? a : null;
    return GlassSheet(
      step: _loading ? 1 : (_failed ? 2 : (a == null ? 0 : 3)),
      children: [
        SheetHead(state.clientName, 'Payment receipt'),
        SheetFact('Bill', bill.label),
        SheetFact('Amount', rupees(bill.amount)),
        SheetFact('Paid on', p.paidAt.hour == 0 && p.paidAt.minute == 0 ? ticketDate(p.paidAt) : ticketDateTime(p.paidAt)), // a server that sends only the day has no time to show
        SheetFact('Paid via', p.method),
        if (p.reference.isNotEmpty) SheetFact('Reference', p.reference),
        if (p.receiptNo != null) SheetFact('Receipt no', p.receiptNo!),
        if (p.bank != null) SheetFact('Bank', p.bank!),
        if (p.paidBy != null) SheetFact('Paid by', p.paidBy!),
        if (p.bankRef != null) SheetFact('Bank reference', p.bankRef!),
        if (a is ReceiptFacts) for (final (l, v) in a.facts) SheetFact(l, v),
        if (_loading) Padding(padding: const EdgeInsets.only(bottom: 12), child: Row(children: [const Ring(size: 20, stroke: 2.5), const SizedBox(width: 12), Text('Loading the society’s receipt…', style: Txt.sub(c.sub))])),
        if (_failed) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('We couldn’t load the society’s receipt.', style: Txt.sub(c.sub))),
        if (_failed) LinkBtn(bold: 'Retry', top: 0, align: Alignment.centerLeft, onTap: _fetch),
        const SizedBox(height: 6),
        if (file != null)
          PrimaryBtn('Open or share receipt', onTap: _sharing ? null : () => _share(() => state.shareFile(file.bytes, file.name, file.mime)))
        else
          PrimaryBtn('Share receipt', onTap: _sharing ? null : () => _share(() => state.shareText(receiptText(bill, state.clientName)))),
        LinkBtn(bold: 'Close', top: 16, onTap: () => Navigator.pop(context)),
      ],
    );
  }
}
