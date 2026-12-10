import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../theme/tokens.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../widgets/app_icon.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/layouts.dart';
import '../widgets/pressable.dart';
import 'pay_sheets.dart';
import 'upi_sheet.dart';

/// `#maintenance` — dues list and payment: UPI opens the resident's UPI app; card and net banking go through the gateway.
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
                Text('₹4,250', style: Txt.title(c.ink).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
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
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: on ? c.primary : c.glassBorder),
            duration: const Duration(milliseconds: 250),
            builder: (context, border, _) => Glass(
              border: border,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              shadows: on ? [sh(0, 0, 0, 3, c.selectRing), sh(0, 14, 30, -16, c.glassShadow)] : null,
              insets: on ? [sh(0, 1, 0, 0, c.glassHi)] : null,
              child: Row(children: [
                Ico(icon),
                const SizedBox(width: 14),
                Expanded(child: Text(label, style: Txt.body(c.ink, w: w700))),
                _Radio(on: on),
              ]),
            ),
          ),
        ),
      );
    }

    return MainPage(id: 'maintenance', children: [
      BackBtn(onTap: () => s.show(s.origin)),
      const PageHead('Maintenance', 'Your dues and payment history'),
      row('October 2023', s.paid, pending: s.payPending),
      if (s.payRef != null) ...[
        const SizedBox(height: 12),
        ItemCard(
          button: false,
          leading: Ico(s.paid ? 'receipt' : 'wait'),
          title: s.paid ? 'Paid via ${s.payVia}' : 'Pending in ${s.payVia}',
          sub: 'Ref ${s.payRef}${s.payBankRef == null ? '' : ' · UPI ref ${s.payBankRef}'}',
        ),
      ],
      const SizedBox(height: 12),
      row('September 2023', true),
      const SizedBox(height: 12),
      row('August 2023', true),
      const H3('Payment method'),
      method('card', 'card', 'Credit or debit card'),
      method('net banking', 'bank', 'Net banking'),
      method('UPI', 'qr', 'UPI'),
      const SizedBox(height: 24),
      PrimaryBtn(
        s.paid ? 'You’re up to date' : (s.payPending ? 'Payment pending' : 'Pay ₹4,250 securely'),
        disabled: s.paid || s.payPending, // a pending payment must not be paid twice
        onTap: () => switch (s.method) {
          'UPI' => showUpiSheet(context, s),
          'card' => showCardSheet(context, s),
          _ => showBankSheet(context, s),
        },
      ),
    ]);
  }
}

/// `.radio` — .3s cubic-bezier(.3,1.5,.5,1) to the checked state.
class _Radio extends StatelessWidget {
  const _Radio({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: on ? 1 : 0),
      duration: const Duration(milliseconds: 300),
      curve: Ease.spring,
      builder: (context, t, _) => Transform.scale(
        scale: 1 + .08 * t,
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: on ? CssRadial(const Offset(.3, .25), [(c.radioHi, 0), (c.primary, 1)]) : null,
            border: Border.all(color: Color.lerp(c.divider, c.primary, t.clamp(0.0, 1.0))!, width: borderPx(context, 2)),
          ),
          child: Center(child: AppIcon('ok', size: 13, color: c.onPrimary.withValues(alpha: t.clamp(0.0, 1.0)))),
        ),
      ),
    );
  }
}
