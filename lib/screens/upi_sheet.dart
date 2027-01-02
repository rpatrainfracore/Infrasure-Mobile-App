import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/styles.dart';
import '../payments/upi.dart';
import '../tenant/maintenance.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/bits.dart';
import '../widgets/controls.dart';
import '../widgets/overlays.dart';
import '../widgets/sheet.dart';

/// Opens the UPI sheet for [bill].
Future<void> showUpiSheet(BuildContext context, AppState s, Bill bill) => showGlassSheet(context, (_) => UpiSheet(state: s, bill: bill));

enum _Step { apps, paying, failed }

/// Pay [bill] with UPI: straight to the phone's UPI apps. The society's UPI ID and name come from its payment settings
/// (never typed here); the app opens with them, the amount and the note filled in, and reports back here.
class UpiSheet extends StatefulWidget {
  const UpiSheet({super.key, required this.state, required this.bill, this.channel = const UpiChannel()});
  final AppState state;
  final Bill bill;
  final UpiChannel channel;
  @override
  State<UpiSheet> createState() => _UpiSheetState();
}

class _UpiSheetState extends State<UpiSheet> with WidgetsBindingObserver {
  var _step = _Step.apps;
  List<UpiApp>? _apps; // null while loading
  UpiApp? _app; // the app paying, or the last one tried
  int _attempt = 0; // an older attempt's late answer is ignored
  Timer? _giveUp;

  PaymentConfig get _config => widget.state.maintenance.config ?? const PaymentConfig();
  String get _payee => _config.payeeName ?? widget.state.clientName;
  String get _note => 'Maintenance – ${widget.bill.label}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_config.upiReady) _loadApps();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _giveUp?.cancel();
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

  Future<void> _loadApps() async {
    List<UpiApp> apps;
    try {
      apps = await widget.channel.apps();
    } catch (e) {
      apps = const [];
    }
    if (mounted) setState(() => _apps = apps);
  }

  /// The backend's order reference when it gives one (and it has letters or digits), else one of ours, never made before.
  Future<String> _newRef() async {
    try {
      final order = await widget.state.maintenance.orderRef?.call(widget.bill);
      if (order != null && upiRef(order).isNotEmpty) return upiRef(order);
    } catch (_) {} // no order reference: carry on as without the API
    return widget.state.newUpiRef(widget.bill);
  }

  Future<void> _pay(UpiApp app) async {
    if (_step == _Step.paying || !_config.upiReady) return; // a double tap opens one payment
    final attempt = ++_attempt;
    setState(() {
      _step = _Step.paying;
      _app = app;
    });
    final bill = widget.bill;
    final tr = await _newRef(); // new for every attempt, Retry too
    await widget.state.saveUpiAttempt(bill, tr, app: app.label);
    String? raw;
    try {
      final link = upiUri(pa: _config.upiId!, pn: _payee, amount: bill.amount, tn: _note, mc: _config.merchantCode, tr: tr);
      if (kDebugMode) debugPrint(describeUpiLink(link)); // masked; never in a release build
      raw = await widget.channel.pay(app, link);
    } on PlatformException {
      raw = null;
    }
    final r = parseUpiResponse(raw);
    widget.state.saveUpiAttempt(bill, tr, result: r.status.name).ignore();
    if (!mounted || attempt != _attempt) return;
    _giveUp?.cancel();
    if (r.status == UpiStatus.failed) return setState(() => _step = _Step.failed);
    widget.state.upiResult(bill, app.label, tr, r);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return GlassSheet(
      step: _step,
      children: switch (_step) {
        _Step.apps => _chooser(c),
        _Step.paying => _paying(),
        _Step.failed => _failed(),
      },
    );
  }

  List<Widget> _chooser(AppTokens c) {
    final apps = _apps;
    return [
      SheetHead('Choose UPI app', 'Pay ${rupees(widget.bill.amount)} to $_payee'),
      if (_config.upiReady)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text('Paying $_payee · ${upiId(_config.upiId!)}', style: Txt.sub(c.muted)),
        ),
      if (!_config.upiReady)
        const SheetMessage('receiptx', 'UPI isn’t set up for your society yet', sub: 'Pay by card or net banking instead.')
      else if (apps == null)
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
