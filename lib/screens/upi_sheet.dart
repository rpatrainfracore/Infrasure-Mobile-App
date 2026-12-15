import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../payments/upi.dart';
import '../tenant/demo_resident.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/bits.dart';
import '../widgets/controls.dart';
import '../widgets/overlays.dart';
import '../widgets/sheet.dart';

const _amount = DemoResidentData.dueAmount, _note = DemoResidentData.payNote;

/// Opens the UPI sheet for October's dues.
Future<void> showUpiSheet(BuildContext context, AppState s) => showGlassSheet(context, (_) => UpiSheet(state: s));

enum _Step { details, apps, paying, failed }

/// Pay with UPI: who to pay, then which UPI app; the app reports back here.
class UpiSheet extends StatefulWidget {
  const UpiSheet({super.key, required this.state, this.channel = const UpiChannel()});
  final AppState state;
  final UpiChannel channel;
  @override
  State<UpiSheet> createState() => _UpiSheetState();
}

class _UpiSheetState extends State<UpiSheet> with WidgetsBindingObserver {
  final _pa = TextEditingController(), _pn = TextEditingController();
  String? _paErr;
  var _step = _Step.details;
  List<UpiApp>? _apps; // null while loading
  UpiApp? _app; // the app paying, or the last one tried
  int _attempt = 0; // an older attempt's late answer is ignored
  Timer? _giveUp;

  String get _society => widget.state.clientName; // the UPI receiver name unless the resident types one

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _giveUp?.cancel();
    _pa.dispose();
    _pn.dispose();
    super.dispose();
  }

  /// Back from the UPI app: its answer normally arrives right away; if none comes, the payment did not complete.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || _step != _Step.paying) return;
    _giveUp?.cancel();
    _giveUp = Timer(const Duration(seconds: 3), () {
      if (mounted && _step == _Step.paying) setState(() => _step = _Step.failed);
    });
  }

  void _next() {
    final e = vpaError(_pa.text);
    setState(() => _paErr = e);
    if (e != null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _step = _Step.apps);
    if (_apps == null) _loadApps();
  }

  Future<void> _loadApps() async {
    List<UpiApp> apps;
    try {
      apps = await widget.channel.apps();
    } catch (e) {
      apps = const [];
    }
    if (mounted) setState(() => _apps = apps);
  }

  Future<void> _pay(UpiApp app) async {
    if (_step == _Step.paying) return; // a double tap opens one payment
    final attempt = ++_attempt;
    final tr = newTxnRef(); // new for every attempt
    setState(() {
      _step = _Step.paying;
      _app = app;
    });
    String? raw;
    try {
      raw = await widget.channel.pay(app, upiUri(pa: _pa.text, pn: _pn.text.trim().isEmpty ? _society : _pn.text, amount: _amount, tn: _note, tr: tr));
    } on PlatformException {
      raw = null;
    }
    if (!mounted || attempt != _attempt) return;
    _giveUp?.cancel();
    final r = parseUpiResponse(raw);
    if (r.status == UpiStatus.failed) return setState(() => _step = _Step.failed);
    widget.state.upiResult(app.label, tr, r);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return GlassSheet(
      step: _step,
      children: switch (_step) {
        _Step.details => _details(c),
        _Step.apps => _chooser(c),
        _Step.paying => _paying(),
        _Step.failed => _failed(),
      },
    );
  }

  List<Widget> _details(AppTokens c) => [
        SheetHead('Pay with UPI', 'Paying $_society. Your UPI app will ask for your PIN.'),
        const FieldLabel('Pay to (UPI ID)'),
        GlassField(
          controller: _pa,
          icon: 'qr',
          hint: 'e.g. society@okaxis',
          keyboard: TextInputType.emailAddress,
          formatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
          err: _paErr != null,
          onChanged: (_) {
            if (_paErr != null) setState(() => _paErr = null);
          },
          onSubmit: _next,
        ),
        ErrMsg(_paErr ?? '', show: _paErr != null),
        const FieldLabel('Receiver name', optional: true),
        GlassField(controller: _pn, icon: 'user', hint: _society, onSubmit: _next),
        const SheetFact('Amount', DemoResidentData.due),
        const SheetFact('Note', _note),
        const SizedBox(height: 6),
        PrimaryBtn('Choose UPI app', onTap: _next),
      ];

  List<Widget> _chooser(AppTokens c) {
    final apps = _apps;
    return [
      SheetHead('Choose UPI app', 'Pay ${DemoResidentData.due} to ${_pa.text.trim()}'),
      if (apps == null)
        const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: Ring(size: 34)))
      else if (apps.isEmpty)
        const SheetMessage('receiptx', 'No UPI app found on this phone. Install Google Pay, PhonePe or any bank UPI app.')
      else
        for (final a in apps)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ItemCard(
              leading: Orb(size: 46, child: a.icon == null ? AppIcon('qr', color: c.ink) : ClipOval(child: Image.memory(a.icon!, width: 30, height: 30, gaplessPlayback: true))),
              title: a.label,
              chev: true,
              onTap: () => _pay(a),
            ),
          ),
      LinkBtn(bold: 'Edit details', top: 8, onTap: () => setState(() => _step = _Step.details)),
    ];
  }

  List<Widget> _paying() => [
        SheetHead('Complete the payment in ${_app?.label ?? 'your UPI app'}', 'Come back here when you’re done.'),
        const Padding(padding: EdgeInsets.only(bottom: 18), child: Center(child: Ring(size: 34))),
      ];

  List<Widget> _failed() => [
        SheetMessage('receiptx', 'Payment not completed', sub: 'Nothing was confirmed by ${_app?.label ?? 'the UPI app'}. Try again, or pick another app.'),
        const SizedBox(height: 8),
        PrimaryBtn('Retry', onTap: () => _pay(_app!)),
        LinkBtn(bold: 'Choose another app', top: 16, onTap: () => setState(() => _step = _Step.apps)),
      ];

}
