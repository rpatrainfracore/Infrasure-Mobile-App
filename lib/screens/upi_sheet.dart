import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../payments/upi.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/overlays.dart';

const _amount = 4250.0, _note = 'Maintenance – October';

bool _sheetOpen = false;

/// Opens the UPI sheet for October's dues; a second tap while it is opening does nothing.
Future<void> showUpiSheet(BuildContext context, AppState s) async {
  if (_sheetOpen) return;
  _sheetOpen = true;
  try {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: context.tokens.scrim,
      isScrollControlled: true,
      // The sheet is its own route, outside AppScope: it gets the app state directly.
      builder: (_) => UpiSheet(state: s),
    );
  } finally {
    _sheetOpen = false;
  }
}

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

  String get _society => widget.state.client?.name ?? 'Society';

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
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: CssBox(
            radius: 28,
            color: c.sheetBg,
            layers: glassLayers(c),
            border: c.glassBorder,
            insets: glassInsets(c),
            shadows: [sh(0, 18, 34, -12, c.glassShadow)],
            blur: 26,
            sat: 1.8,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .85),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                child: AnimatedSize(
                  duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  alignment: Alignment.topCenter,
                  child: Column(
                    key: ValueKey(_step),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: switch (_step) {
                      _Step.details => _details(c),
                      _Step.apps => _chooser(c),
                      _Step.paying => _paying(c),
                      _Step.failed => _failed(c),
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _head(AppTokens c, String title, String sub) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Txt.title(c.ink)),
          const SizedBox(height: 4),
          Text(noOrphan(sub), style: Txt.sub(c.sub)),
        ]),
      );

  Widget _fact(AppTokens c, String k, String v) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
        child: Row(children: [
          Text(k, style: Txt.body(c.sub)),
          const Spacer(),
          Text(v, style: Txt.body(c.ink, w: w700).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
      );

  List<Widget> _details(AppTokens c) => [
        _head(c, 'Pay with UPI', 'Your UPI app will ask for your PIN.'),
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
        _fact(c, 'Amount', '₹4,250'),
        _fact(c, 'Note', _note),
        const SizedBox(height: 6),
        PrimaryBtn('Choose UPI app', onTap: _next),
      ];

  List<Widget> _chooser(AppTokens c) {
    final apps = _apps;
    return [
      _head(c, 'Choose UPI app', 'Pay ₹4,250 to ${_pa.text.trim()}'),
      if (apps == null)
        const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: Ring(size: 34)))
      else if (apps.isEmpty)
        _message(c, 'receiptx', 'No UPI app found on this phone. Install Google Pay, PhonePe or any bank UPI app.')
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

  List<Widget> _paying(AppTokens c) => [
        _head(c, 'Complete the payment in ${_app?.label ?? 'your UPI app'}', 'Come back here when you’re done.'),
        const Padding(padding: EdgeInsets.only(bottom: 18), child: Center(child: Ring(size: 34))),
      ];

  List<Widget> _failed(AppTokens c) => [
        _message(c, 'receiptx', 'Payment not completed', sub: 'Nothing was confirmed by ${_app?.label ?? 'the UPI app'}. Try again, or pick another app.'),
        const SizedBox(height: 8),
        PrimaryBtn('Retry', onTap: () => _pay(_app!)),
        LinkBtn(bold: 'Choose another app', top: 16, onTap: () => setState(() => _step = _Step.apps)),
      ];

  /// An icon with a message (empty list, failure).
  Widget _message(AppTokens c, String icon, String title, {String? sub}) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Ico(icon),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(noOrphan(title), style: Txt.body(c.ink, w: sub == null ? w500 : w700)),
              if (sub != null) ...[const SizedBox(height: 2), Text(noOrphan(sub), style: Txt.sub(c.sub))],
            ]),
          ),
        ]),
      );
}
