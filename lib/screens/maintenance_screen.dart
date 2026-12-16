import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../tenant/demo_resident.dart';
import '../theme/tokens.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/pressable.dart';
import 'pay_sheets.dart';
import 'upi_sheet.dart';

/// `/maintenance` — dues list and payment: UPI opens the resident's UPI app; card and net banking go through the gateway.
class MaintenanceScreen extends StatelessWidget {
  const MaintenanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.tokens;

    Widget row(String month, bool paid, {bool pending = false}) => Glass(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(month, style: Txt.sub(c.sub, w: w600)),
                const SizedBox(height: 4),
                Text(DemoResidentData.due, style: Txt.title(c.ink).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
              ]),
            ),
            CssBox(
              radius: 20,
              color: paid ? c.okSoft : c.accentSoft,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              insets: [sh(0, 1, 0, 0, c.pillInset)],
              child: Text(paid ? 'Paid' : (pending ? 'Pending' : 'Due'), style: Txt.sub(paid ? c.ok : c.accentInk, w: w700)),
            ),
          ]),
        );

    Widget method(String m, String icon, String label) {
      final on = s.method == m;
      return Padding(
        padding: EdgeInsets.only(bottom: m == 'UPI' ? 0 : 12),
        child: Pressable(
          onTap: () => s.setMethod(m),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: on ? 1 : 0),
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200),
            curve: Ease.css,
            builder: (context, t, _) {
              Color fade(Color x) => x.withValues(alpha: x.a * t);
              // Chosen: a 2dp edge in the control colour (border + 1dp ring) and its light wash, on the icon too.
              return Glass(
                border: Color.lerp(c.glassBorder, c.control, t),
                layers: [CssLinear(0, [(fade(c.controlTint), 0), (fade(c.controlTint), 1)]), ...glassLayers(c)],
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                shadows: [sh(0, 0, 0, 1, fade(c.control)), sh(0, 14, 30, -16, c.glassShadow)],
                child: Row(children: [
                  Ico(icon, tint: fade(c.controlTint), color: Color.lerp(c.ink, c.controlInk, t)),
                  const SizedBox(width: 14),
                  Expanded(child: Text(label, style: Txt.body(c.ink, w: w700))),
                  _Radio(on: on),
                ]),
              );
            },
          ),
        ),
      );
    }

    final pending = s.payPending;
    final ink = c.dueInk;
    return InnerPage(
      title: 'Maintenance',
      sub: 'Your dues and payment history',
      footer: PrimaryBtn(
        s.paid ? 'All paid' : (pending ? 'Payment pending' : 'Pay ${DemoResidentData.due} securely'),
        disabled: s.paid || pending, // a pending payment must not be paid twice
        onTap: () => switch (s.method) {
          'UPI' => showUpiSheet(context, s),
          'card' => showCardSheet(context, s),
          _ => showBankSheet(context, s),
        },
      ),
      children: [
        DueBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('TOTAL DUE', style: Txt.eyebrow(ink))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(color: c.duePill, borderRadius: BorderRadius.circular(20)),
                child: Text(s.paid ? 'Paid' : (pending ? 'Pending' : 'Due'), style: Txt.sub(c.shine, w: w700)),
              ),
            ]),
            const SizedBox(height: 8),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(s.paid ? '₹0' : DemoResidentData.due, style: Txt.amount(ink))),
            const SizedBox(height: 4),
            Text(s.paid ? 'All your bills are paid' : (pending ? 'Waiting for ${s.payVia} to confirm' : 'Due on ${DemoResidentData.dueOn}'), style: Txt.sub(ink, w: w600)),
          ]),
        ),
        const H3('Bills'),
        row(DemoResidentData.dueBill, s.paid, pending: pending),
        if (s.payRef != null) ...[
          const SizedBox(height: 12),
          ItemCard(
            button: false,
            leading: Ico(s.paid ? 'receipt' : 'wait'),
            // The receipt names the society paid, from the ERP.
            title: s.paid ? 'Paid to ${ClientScope.nameOf(context)}' : 'Pending in ${s.payVia}',
            sub: '${s.paid ? 'via ${s.payVia} · ' : ''}Ref ${s.payRef}${s.payBankRef == null ? '' : ' · UPI ref ${s.payBankRef}'}',
          ),
        ],
        for (final m in DemoResidentData.paidBills) ...[const SizedBox(height: 12), row(m, true)],
        const H3('Payment method'),
        method('card', 'card', 'Credit or debit card'),
        method('net banking', 'bank', 'Net banking'),
        method('UPI', 'qr', 'UPI'),
      ],
    );
  }
}

/// A radio: chosen, a solid circle in the control colour with a white bold check; not, an empty grey ring
/// (3:1 on the page). 200ms between the two, with a small spring in size.
class _Radio extends StatelessWidget {
  const _Radio({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: on ? 1 : 0),
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200),
      curve: Ease.spring,
      builder: (context, t, _) {
        final k = t.clamp(0.0, 1.0);
        return Transform.scale(
          scale: 1 + .06 * t,
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c.control.withValues(alpha: k),
              border: Border.all(color: Color.lerp(c.muted, c.control, k)!, width: 2),
            ),
            child: Center(child: AppIcon('ok', size: 14, color: c.onControl.withValues(alpha: k))),
          ),
        );
      },
    );
  }
}
