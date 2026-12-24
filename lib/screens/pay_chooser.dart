import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../tenant/maintenance.dart';
import '../widgets/bits.dart';
import '../widgets/controls.dart';
import '../widgets/sheet.dart';
import '../tenant/helpdesk.dart' show ticketDateTime;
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
        SheetHead('Pay ${rupees(bill.amount)}', 'Maintenance – ${bill.month}'),
        ItemCard(leading: const Ico('card'), title: 'Credit or debit card', chev: true, onTap: () => pick(PayMethod.card)),
        const SizedBox(height: 10),
        ItemCard(leading: const Ico('bank'), title: 'Net banking', chev: true, onTap: () => pick(PayMethod.bank)),
        const SizedBox(height: 10),
        ListenableBuilder(
          listenable: state.maintenance,
          builder: (context, _) {
            final cfg = state.maintenance.config;
            final ready = cfg?.upiReady ?? false;
            return Opacity(
              opacity: ready ? 1 : .55,
              child: ItemCard(
                leading: const Ico('qr'),
                title: 'UPI',
                sub: ready ? null : (cfg == null ? 'Checking…' : 'UPI isn’t set up for your society yet'),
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

/// The receipt of a paid bill: the society, the amount, when and how, the references; shareable as text.
Future<void> showReceiptSheet(BuildContext context, AppState s, Bill bill) => showGlassSheet(context, (_) => _Receipt(state: s, bill: bill));

class _Receipt extends StatelessWidget {
  const _Receipt({required this.state, required this.bill});
  final AppState state;
  final Bill bill;

  @override
  Widget build(BuildContext context) {
    final p = bill.payment!;
    return GlassSheet(
      step: 0,
      children: [
        SheetHead(state.clientName, 'Payment receipt'),
        SheetFact('Bill', bill.month),
        SheetFact('Amount', rupees(bill.amount)),
        SheetFact('Paid on', ticketDateTime(p.paidAt)),
        SheetFact('Paid via', p.method),
        SheetFact('Reference', p.reference),
        if (p.bankRef != null) SheetFact('Bank reference', p.bankRef!),
        const SizedBox(height: 6),
        PrimaryBtn('Share receipt', onTap: () => state.shareText(receiptText(bill, state.clientName))),
        LinkBtn(bold: 'Close', top: 16, onTap: () => Navigator.pop(context)),
      ],
    );
  }
}
