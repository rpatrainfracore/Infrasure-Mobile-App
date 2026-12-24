import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/icons.dart';
import '../core/styles.dart';
import '../payments/card.dart';
import '../payments/gateway.dart';
import '../tenant/maintenance.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/overlays.dart';
import '../widgets/pressable.dart';
import '../widgets/sheet.dart';

Future<void> showCardSheet(BuildContext context, AppState s, Bill bill) => showGlassSheet(context, (_) => CardSheet(state: s, bill: bill));
Future<void> showBankSheet(BuildContext context, AppState s, Bill bill) => showGlassSheet(context, (_) => BankSheet(state: s, bill: bill));

/// What both sheets do with the gateway's answer: success records the payment and closes; failure stays to retry.
mixin _Paying<T extends StatefulWidget> on State<T> implements BankChallenge {
  AppState get app;
  Bill get bill;
  bool _busy = false; // one payment at a time: double taps do nothing
  PaymentResult? _fail;
  String _working = '';

  /// Runs [r] through the gateway; returns true if the sheet should show the failure.
  Future<bool> _run(PaymentRequest r, String working, void Function() showWorking) async {
    if (_busy) return false;
    _busy = true;
    _working = working;
    showWorking();
    final PaymentResult res;
    try {
      res = await app.gateway.pay(r, this);
    } finally {
      _busy = false;
    }
    if (!mounted) return false;
    if (res.status != PayStatus.failed) {
      app.recordPayment(bill, via: res.via, ref: res.ref ?? '', pending: res.status == PayStatus.pending);
      Navigator.pop(context);
      return false;
    }
    _fail = res;
    return true;
  }

  List<Widget> _workingView() => [
        SheetHead(_working, 'Keep the app open.'),
        const Padding(padding: EdgeInsets.only(bottom: 18), child: Center(child: Ring(size: 34))),
      ];
}

enum _CardStep { form, working, otp, failed }

/// Pay by card (test mode): card details, then the bank's OTP page, then the result.
class CardSheet extends StatefulWidget {
  const CardSheet({super.key, required this.state, required this.bill});
  final AppState state;
  final Bill bill;
  @override
  State<CardSheet> createState() => _CardSheetState();
}

class _CardSheetState extends State<CardSheet> with _Paying<CardSheet> {
  final _num = TextEditingController(), _name = TextEditingController(), _exp = TextEditingController(), _cvv = TextEditingController(), _otp = TextEditingController();
  String? _numErr, _nameErr, _expErr, _otpErr;
  var _step = _CardStep.form;
  Completer<String?>? _otpWait;
  String _via = '';

  @override
  AppState get app => widget.state;
  @override
  Bill get bill => widget.bill;

  @override
  void initState() {
    super.initState();
    _num.addListener(_brandChanged);
  }

  CardBrand _brand = CardBrand.unknown;
  void _brandChanged() {
    final b = cardBrand(_num.text);
    if (b != _brand) setState(() => _brand = b);
  }

  @override
  void dispose() {
    _otpWait?.complete(null); // closed on the OTP page: the payment is cancelled
    for (final c in [_num, _name, _exp, _cvv, _otp]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pay() async {
    final ne = cardNumberError(_num.text), na = _name.text.trim().isEmpty ? 'Enter the name on the card' : null;
    final ee = expiryError(_exp.text, DateTime.now()) ?? cvvError(_cvv.text, _brand);
    setState(() {
      _numErr = ne;
      _nameErr = na;
      _expErr = ee;
    });
    if (ne != null || na != null || ee != null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final card = CardDetails(number: _num.text, name: _name.text.trim(), expiry: _exp.text, cvv: _cvv.text);
    final failed = await _run(PaymentRequest(amount: bill.amount, note: 'Maintenance – ${bill.month}', card: card), 'Contacting your bank…', () => setState(() => _step = _CardStep.working));
    if (failed) setState(() => _step = _CardStep.failed);
  }

  @override
  Future<String?> otp(String via, double amount) {
    if (!mounted) return Future.value(); // the sheet was closed while the bank was contacted
    _via = via;
    _otp.clear();
    _otpErr = null;
    setState(() => _step = _CardStep.otp);
    return (_otpWait = Completer<String?>()).future;
  }

  @override
  Future<bool?> bankPage(Bank bank, double amount) => throw UnsupportedError('Card payments have no bank page');

  void _answerOtp(String? code) {
    if (code != null && !RegExp(r'^\d{6}$').hasMatch(code)) return setState(() => _otpErr = 'Enter the 6-digit OTP');
    FocusManager.instance.primaryFocus?.unfocus();
    final w = _otpWait;
    _otpWait = null;
    setState(() {
      _working = code == null ? 'Cancelling…' : 'Verifying…';
      _step = _CardStep.working;
    });
    w?.complete(code);
  }

  @override
  Widget build(BuildContext context) => GlassSheet(
        step: _step,
        children: switch (_step) {
          _CardStep.form => _form(),
          _CardStep.working => _workingView(),
          _CardStep.otp => _otpPage(),
          _CardStep.failed => [
              SheetMessage('receiptx', 'Payment failed', sub: _fail?.reason),
              const SizedBox(height: 8),
              PrimaryBtn('Retry', onTap: _pay),
              LinkBtn(bold: 'Use another card', top: 16, onTap: () => setState(() => _step = _CardStep.form)),
            ],
        },
      );

  List<Widget> _form() {
    final err = _expErr;
    return [
      SheetHead('Pay by card', 'Paying ${app.clientName}. Visa, Mastercard, RuPay or Amex.', tag: app.gateway.testMode ? const TestModeTag() : null),
      const FieldLabel('Card number'),
      GlassField(
        controller: _num,
        icon: 'card',
        hint: '1234 5678 9012 3456',
        keyboard: TextInputType.number,
        formatters: [CardNumberFormatter()],
        autofill: const [AutofillHints.creditCardNumber],
        err: _numErr != null,
        onChanged: (_) {
          if (_numErr != null) setState(() => _numErr = null);
        },
        trailing: _CardMark(_brand),
      ),
      ErrMsg(_numErr ?? '', show: _numErr != null),
      const FieldLabel('Name on card'),
      GlassField(
        controller: _name,
        icon: 'user',
        hint: 'As printed on the card',
        autofill: const [AutofillHints.creditCardName],
        err: _nameErr != null,
        onChanged: (_) {
          if (_nameErr != null) setState(() => _nameErr = null);
        },
      ),
      ErrMsg(_nameErr ?? '', show: _nameErr != null),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const FieldLabel('Expiry'),
            GlassField(
              controller: _exp,
              hint: 'MM/YY',
              padH: 14,
              keyboard: TextInputType.number,
              formatters: [ExpiryFormatter()],
              autofill: const [AutofillHints.creditCardExpirationDate],
              err: err != null && !err.contains('CVV'),
              onChanged: (_) => setState(() => _expErr = null),
            ),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const FieldLabel('CVV'),
            GlassField(
              controller: _cvv,
              hint: _brand.cvvLength == 4 ? '••••' : '•••',
              padH: 14,
              obscure: true,
              keyboard: TextInputType.number,
              formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
              autofill: const [AutofillHints.creditCardSecurityCode],
              err: err != null && err.contains('CVV'),
              onChanged: (_) => setState(() => _expErr = null),
            ),
          ]),
        ),
      ]),
      ErrMsg(err ?? '', show: err != null),
      SheetFact('Amount', rupees(bill.amount)),
      if (app.gateway.testMode) const _Hint('Test cards: 4111 1111 1111 1111 succeeds, 4000 0000 0000 0002 is declined. Any future expiry and CVV.'),
      PrimaryBtn('Pay ${rupees(bill.amount)}', onTap: _pay),
    ];
  }

  /// The bank's 3-D Secure page, simulated in test mode.
  List<Widget> _otpPage() => [
        SheetHead('Verifying with your bank', '$_via · ${rupees(bill.amount)}', tag: app.gateway.testMode ? const TestModeTag() : null),
        SheetMessage('shield', 'Enter the OTP your bank sent to your phone.', sub: app.gateway.testMode ? 'Test mode: any 6 digits work.' : null),
        const FieldLabel('One-time password'),
        GlassField(
          controller: _otp,
          icon: 'lock',
          hint: 'Enter the 6-digit OTP',
          keyboard: TextInputType.number,
          formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          autofill: const [AutofillHints.oneTimeCode],
          err: _otpErr != null,
          onChanged: (_) {
            if (_otpErr != null) setState(() => _otpErr = null);
          },
          onSubmit: () => _answerOtp(_otp.text),
        ),
        ErrMsg(_otpErr ?? '', show: _otpErr != null),
        PrimaryBtn('Verify and pay', onTap: () => _answerOtp(_otp.text)),
        LinkBtn(bold: 'Cancel payment', top: 16, onTap: () => _answerOtp(null)),
      ];
}

enum _BankStep { pick, working, page, failed }

/// Pay by net banking (test mode): pick a bank, then its (simulated) page, then the result.
class BankSheet extends StatefulWidget {
  const BankSheet({super.key, required this.state, required this.bill});
  final AppState state;
  final Bill bill;
  @override
  State<BankSheet> createState() => _BankSheetState();
}

class _BankSheetState extends State<BankSheet> with _Paying<BankSheet> {
  final _q = TextEditingController();
  var _step = _BankStep.pick;
  Bank? _bank;
  Completer<bool?>? _pageWait;

  @override
  AppState get app => widget.state;
  @override
  Bill get bill => widget.bill;

  @override
  void dispose() {
    _pageWait?.complete(null); // closed on the bank page: the payment is cancelled
    _q.dispose();
    super.dispose();
  }

  Future<void> _choose(Bank b) async {
    FocusManager.instance.primaryFocus?.unfocus();
    _bank = b;
    final failed = await _run(PaymentRequest(amount: bill.amount, note: 'Maintenance – ${bill.month}', bank: b), 'Opening ${b.name}…', () => setState(() => _step = _BankStep.working));
    if (failed) setState(() => _step = _BankStep.failed);
  }

  @override
  Future<String?> otp(String via, double amount) => throw UnsupportedError('Net banking has no card OTP');

  @override
  Future<bool?> bankPage(Bank bank, double amount) {
    if (!mounted) return Future.value(); // the sheet was closed meanwhile
    setState(() => _step = _BankStep.page);
    return (_pageWait = Completer<bool?>()).future;
  }

  void _answer(bool? ok) {
    final w = _pageWait;
    _pageWait = null;
    setState(() {
      _working = ok == null ? 'Cancelling…' : 'Confirming with ${_bank?.name}…';
      _step = _BankStep.working;
    });
    w?.complete(ok);
  }

  @override
  Widget build(BuildContext context) => GlassSheet(
        step: _step,
        children: switch (_step) {
          _BankStep.pick => _pick(),
          _BankStep.working => _workingView(),
          _BankStep.page => _page(),
          _BankStep.failed => [
              SheetMessage('receiptx', 'Payment failed', sub: _fail?.reason),
              const SizedBox(height: 8),
              PrimaryBtn('Retry', onTap: () => _choose(_bank!)),
              LinkBtn(bold: 'Choose another bank', top: 16, onTap: () => setState(() => _step = _BankStep.pick)),
            ],
        },
      );

  List<Widget> _pick() {
    final c = context.tokens;
    final q = _q.text.trim().toLowerCase();
    final found = [for (final b in banks) if (q.isNotEmpty && '${b.name} ${b.code}'.toLowerCase().contains(q)) b];
    final popular = [for (final b in banks) if (b.popular) b];
    Widget tile(Bank b) => Pressable(
          onTap: () => _choose(b),
          label: b.name, // read once, in full: the short code under the icon is for the eye
          child: ExcludeSemantics(
            child: Glass(
            radius: 18,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            child: Column(children: [
              const Ico('bank', size: 38),
              const SizedBox(height: 8),
              FittedBox(fit: BoxFit.scaleDown, child: Text(b.short ?? b.code, maxLines: 1, style: Txt.sub(c.ink, w: w700))),
            ]),
            ),
          ),
        );
    return [
      SheetHead('Pay by net banking', 'Paying ${app.clientName}. Choose your bank.', tag: app.gateway.testMode ? const TestModeTag() : null),
      GlassField(controller: _q, icon: 'search', hint: 'Search banks', mb: 16, onChanged: (_) => setState(() {})),
      if (q.isEmpty)
        for (var row = 0; row < popular.length; row += 4)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              for (var i = row; i < row + 4; i++) ...[
                if (i > row) const SizedBox(width: 8),
                Expanded(child: i < popular.length ? tile(popular[i]) : const SizedBox()),
              ],
            ]),
          )
      else if (found.isEmpty)
        SheetMessage('bank', 'No bank matches “${_q.text.trim()}”', sub: 'Try another name.')
      else
        for (final b in found)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ItemCard(leading: const Ico('bank'), title: b.name, chev: true, onTap: () => _choose(b)),
          ),
    ];
  }

  /// The bank's page, simulated in test mode: approve or fail on purpose.
  List<Widget> _page() => [
        SheetHead(_bank?.name ?? 'Your bank', app.gateway.testMode ? 'Simulated bank page: no real money moves.' : 'Approve the payment.', tag: app.gateway.testMode ? const TestModeTag() : null),
        SheetFact('Pay to', app.clientName),
        SheetFact('Amount', rupees(bill.amount)),
        SheetFact('Note', 'Maintenance – ${bill.month}'),
        const SizedBox(height: 6),
        PrimaryBtn('Success', onTap: () => _answer(true)),
        const SizedBox(height: 12),
        SsoBtn(icon: const AppIcon('receiptx', size: 20), label: 'Failure', onTap: () => _answer(false)),
        LinkBtn(bold: 'Cancel', top: 16, onTap: () => _answer(null)),
      ];
}

/// Small muted help text in a sheet.
class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
        child: Text(noOrphan(text), style: Txt.sub(context.tokens.sub)),
      );
}

/// The card network's mark inside the card number field.
class _CardMark extends StatelessWidget {
  const _CardMark(this.brand);
  final CardBrand brand;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    Widget word(String w, Color ink, {Color? fill}) => Container(
          height: 22,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: fill ?? c.shine, borderRadius: BorderRadius.circular(5), border: Border.all(color: c.divider)),
          child: Text(w, style: TextStyle(color: fill != null ? c.shine : ink, fontSize: 11, fontWeight: FontWeight.w800, fontStyle: FontStyle.italic, letterSpacing: .3)),
        );
    final mark = switch (brand) {
      CardBrand.visa => word('VISA', visaInk),
      CardBrand.mastercard => const SizedBox(width: 34, height: 22, child: RawSvg(mastercardSvg)),
      CardBrand.rupay => word('RuPay', rupayInk),
      CardBrand.amex => word('AMEX', amexBlue, fill: amexBlue),
      CardBrand.unknown => const SizedBox.shrink(),
    };
    return Semantics(label: brand == CardBrand.unknown ? null : brand.label, child: AnimatedSwitcher(duration: const Duration(milliseconds: 180), child: KeyedSubtree(key: ValueKey(brand), child: mark)));
  }
}
