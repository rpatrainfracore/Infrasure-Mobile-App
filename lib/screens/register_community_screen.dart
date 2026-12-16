import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/app_state.dart';
import '../theme/tokens.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../widgets/app_page.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/layouts.dart';
import '../widgets/pressable.dart';

/// One entry of the HTML `FORM` config. [chk] returns an error or null.
class Fld {
  const Fld(this.id, this.l, {this.t = 'text', this.ic, this.ph = '', this.req = false, this.opt = false, this.o, this.chk});
  final String id, l, t, ph;
  final String? ic;
  final bool req, opt;
  final List<String>? o;
  final String? Function(String v)? chk;
}

bool _phone(String v) => RegExp(r'^\d{10}$').hasMatch(v.replaceAll(RegExp(r'[\s-]|^\+91'), ''));

/// Items: String = `.sec`, Fld = field, (Fld, Fld) = `.row2`, #chips = needs chips.
final List<Object> form = [
  'Society details',
  const Fld('cName', 'Society name', ic: 'bld', ph: 'As registered', req: true),
  const Fld('cType', 'Society type', t: 'select', ic: 'bld', req: true, o: ['Apartments', 'Gated villas', 'Row houses', 'Township', 'Commercial complex', 'Mixed use']),
  const Fld('cSoc', 'Registration number', opt: true, ic: 'hash', ph: 'If already registered'),
  Fld('cUnits', 'Number of flats or units', t: 'number', ic: 'users', ph: 'e.g. 120', req: true, chk: (v) => (double.tryParse(v) ?? 0) > 0 ? null : 'Enter how many flats or units there are.'),
  (const Fld('cBlocks', 'Towers', t: 'number', opt: true, ph: 'e.g. 4'), const Fld('cYear', 'Year built', t: 'number', opt: true, ph: 'e.g. 2015')),
  const Fld('cMgmt', 'Managed by', t: 'select', ic: 'users', opt: true, o: ['Managing committee', 'Property manager or agency', 'Builder or developer', 'Not formed yet']),
  'Address',
  const Fld('aLine', 'Address line', ic: 'search', ph: 'Building and street', req: true),
  const Fld('aArea', 'Area', ic: 'search', ph: 'e.g. Satellite', req: true),
  const Fld('aLand', 'Landmark', opt: true, ic: 'search', ph: 'e.g. Opposite the park'),
  (
    const Fld('aCity', 'City', ph: 'e.g. Ahmedabad', req: true),
    Fld('aPin', 'Pincode', t: 'tel', ph: '6 digits', req: true, chk: (v) => RegExp(r'^\d{6}$').hasMatch(v) ? null : 'Pincode should be 6 digits.'),
  ),
  const Fld('aState', 'State', ic: 'search', ph: 'e.g. Gujarat', req: true),
  'Key contact',
  const Fld('kName', 'Full name', ic: 'user', ph: 'Who should we call?', req: true),
  const Fld('kRole', 'Role', t: 'select', ic: 'user', req: true, o: ['Chairman', 'Secretary', 'Treasurer', 'Committee member', 'Property manager', 'Builder or developer', 'Other']),
  Fld('kMob', 'Mobile number', t: 'tel', ic: 'chat', ph: '10-digit mobile', req: true, chk: (v) => _phone(v) ? null : 'Mobile number should be 10 digits.'),
  Fld('kAlt', 'Alternate mobile', t: 'tel', opt: true, ic: 'chat', ph: '10-digit mobile', chk: (v) => v.isEmpty || _phone(v) ? null : 'Alternate number should be 10 digits.'),
  Fld('kMail', 'Email', t: 'email', ic: 'chat', ph: 'name@example.com', req: true, chk: (v) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(v) ? null : 'Enter an email like name@example.com.'),
  const Fld('kTime', 'Best time to call', t: 'select', ic: 'cal', opt: true, o: ['Morning (9–12)', 'Afternoon (12–4)', 'Evening (4–8)', 'Anytime']),
  'What do you need?',
  #chips,
  const Fld('rGo', 'When to start', t: 'select', ic: 'cal', opt: true, o: ['Right away', 'Within a month', 'In 1–3 months', 'Just exploring']),
  const Fld('rNote', 'Notes', t: 'textarea', ic: 'chat', opt: true, ph: 'Anything else we should know?'),
];

const needs = ['Maintenance billing', 'Visitor management', 'Helpdesk & complaints', 'Meetings & notices', 'Accounting', 'Amenity booking', 'Staff management', 'Security & patrol', 'Parking'];

final List<Fld> allFields = [
  for (final x in form)
    if (x is Fld) x else if (x is (Fld, Fld)) ...[x.$1, x.$2],
];

/// `#regcom` — register your society.
class RegisterCommunityScreen extends StatefulWidget {
  const RegisterCommunityScreen({super.key});
  @override
  State<RegisterCommunityScreen> createState() => _RegisterCommunityScreenState();
}

class _RegisterCommunityScreenState extends State<RegisterCommunityScreen> {
  final _ctl = {for (final f in allFields) f.id: TextEditingController()};
  final _keys = {for (final f in allFields) f.id: GlobalKey()};
  final _chipsKey = GlobalKey();
  final _errs = <String>{};
  final _need = <String>{};
  String _msg = '';
  bool _msgOn = false;

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _edited(String id) => setState(() {
        _errs.remove(id);
        _msgOn = false;
      });

  void _submit(AppState s) {
    String? first;
    var msg = '';
    _errs.clear();
    for (final f in allFields) {
      final v = _ctl[f.id]!.text.trim();
      String? m;
      if (f.req && v.isEmpty) {
        m = 'Fill in the highlighted fields.';
      } else if (v.isNotEmpty && f.chk != null) {
        m = f.chk!(v);
      }
      if (m != null) {
        _errs.add(f.id);
        if (first == null) {
          first = f.id;
          msg = m;
        }
      }
    }
    if (first == null && _need.isEmpty) msg = 'Pick at least one thing you need.';
    setState(() {
      _msg = msg;
      _msgOn = msg.isNotEmpty;
    });
    if (msg.isNotEmpty) {
      final ctx = (first == null ? _chipsKey : _keys[first]!).currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, alignment: .5, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    s.load(() {
      s.toast('Request sent — we’ll be in touch soon');
      if (mounted) {
        setState(() {
          for (final c in _ctl.values) {
            c.clear();
          }
          _need.clear();
        });
      }
      s.later(900, () {
        if (mounted) goBack(context);
      });
    });
  }

  Widget _field(Fld f, {bool half = false}) {
    final ic = half ? null : f.ic;
    final err = _errs.contains(f.id);
    final ctl = _ctl[f.id]!;
    final Widget input;
    if (f.t == 'select') {
      input = SelectField(controller: ctl, options: f.o!, title: f.l, icon: ic, err: err, padH: half ? 14 : 18, onChanged: () => _edited(f.id));
    } else {
      input = GlassField(
        controller: ctl,
        icon: ic,
        hint: f.ph,
        err: err,
        padH: half ? 14 : 18,
        textarea: f.t == 'textarea',
        keyboard: switch (f.t) {
          'number' => TextInputType.number,
          'tel' => TextInputType.phone,
          'email' => TextInputType.emailAddress,
          _ => TextInputType.text,
        },
        formatters: f.t == 'number' ? [FilteringTextInputFormatter.digitsOnly] : null,
        onChanged: (_) => _edited(f.id),
      );
    }
    return KeyedSubtree(
      key: _keys[f.id],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [FieldLabel(f.l, optional: f.opt), input]),
    );
  }

  Widget _chips(AppTokens c) => Padding(
        key: _chipsKey,
        padding: const EdgeInsets.only(bottom: 18),
        child: Wrap(spacing: 10, runSpacing: 10, children: [
          for (final n in needs)
            Pressable(
              scale: .95,
              haptic: Haptic.click,
              ms: 200,
              onTap: () => setState(() {
                _need.contains(n) ? _need.remove(n) : _need.add(n);
                _msgOn = false;
              }),
              child: Glass(
                radius: 20,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                layers: _need.contains(n) ? [CssLinear(0, [(c.controlTint, 0), (c.controlTint, 1)]), ...glassLayers(c)] : null,
                border: _need.contains(n) ? c.control : null,
                shadows: _need.contains(n) ? [sh(0, 0, 0, 1, c.control), ...glassShadows(c)] : null,
                child: Text(n, style: Txt.sub(_need.contains(n) ? c.controlInk : c.sub, w: _need.contains(n) ? w700 : w600)),
              ),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.tokens;
    final kids = <Widget>[];
    var first = true;
    for (final x in form) {
      if (x is String) {
        // .sec margin-top 26 collapses with the previous field's 18px margin
        kids.add(Sec(x, top: first ? 26 : 8));
        first = false;
      } else if (x is Fld) {
        kids.add(_field(x));
      } else if (x is (Fld, Fld)) {
        kids.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _field(x.$1, half: true)),
          const SizedBox(width: 12),
          Expanded(child: _field(x.$2, half: true)),
        ]));
      } else {
        kids.add(_chips(c));
      }
    }
    return AuthPage(children: [
      BackBtn(onTap: () => goBack(context)),
      const Brand(),
      const AuthHead('Bring your society on board', 'Tell us about your society and we’ll get in touch.'),
      ...kids,
      ErrMsg(_msg, show: _msgOn),
      PrimaryBtn('Send request', onTap: () => _submit(s)),
    ]);
  }
}
