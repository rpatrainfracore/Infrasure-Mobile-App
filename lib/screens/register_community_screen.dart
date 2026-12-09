import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/app_state.dart';
import '../core/colors.dart';
import '../core/css.dart';
import '../core/styles.dart';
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
  'Community details',
  const Fld('cName', 'Community name', ic: 'bld', ph: 'e.g. Skyline Heights', req: true),
  const Fld('cType', 'Community type', t: 'select', ic: 'bld', req: true, o: ['Apartment / Condominium', 'Gated villas / Bungalows', 'Row houses', 'Township', 'Commercial complex', 'Mixed use']),
  const Fld('cSoc', 'Society registration no.', opt: true, ic: 'hash', ph: 'If already registered'),
  Fld('cUnits', 'No. of units / houses / flats', t: 'number', ic: 'users', ph: 'e.g. 120', req: true, chk: (v) => (double.tryParse(v) ?? 0) > 0 ? null : 'Enter a valid number of units.'),
  (const Fld('cBlocks', 'Blocks / towers', t: 'number', opt: true, ph: 'e.g. 4'), const Fld('cYear', 'Year established', t: 'number', opt: true, ph: 'e.g. 2015')),
  const Fld('cMgmt', 'Currently managed by', t: 'select', ic: 'users', opt: true, o: ['Managing committee', 'Property manager / agency', 'Builder / developer', 'Not yet formed']),
  'Community address',
  const Fld('aLine', 'Address line', ic: 'search', ph: 'Building / society name, street', req: true),
  const Fld('aArea', 'Area / locality', ic: 'search', ph: 'e.g. Satellite', req: true),
  const Fld('aLand', 'Landmark', opt: true, ic: 'search', ph: 'Near…'),
  (
    const Fld('aCity', 'City', ph: 'e.g. Ahmedabad', req: true),
    Fld('aPin', 'Pincode', t: 'tel', ph: '6 digits', req: true, chk: (v) => RegExp(r'^\d{6}$').hasMatch(v) ? null : 'Enter a valid 6-digit pincode.'),
  ),
  const Fld('aState', 'State', ic: 'search', ph: 'e.g. Gujarat', req: true),
  'Key person details',
  const Fld('kName', 'Full name', ic: 'user', ph: 'Name of key contact', req: true),
  const Fld('kRole', 'Designation', t: 'select', ic: 'user', req: true, o: ['Chairman', 'Secretary', 'Treasurer', 'Committee member', 'Property manager', 'Builder / developer', 'Other']),
  Fld('kMob', 'Mobile number', t: 'tel', ic: 'chat', ph: '10-digit mobile', req: true, chk: (v) => _phone(v) ? null : 'Enter a valid 10-digit mobile number.'),
  Fld('kAlt', 'Alternate mobile', t: 'tel', opt: true, ic: 'chat', ph: 'Optional', chk: (v) => v.isEmpty || _phone(v) ? null : 'Enter a valid alternate mobile number.'),
  Fld('kMail', 'Email address', t: 'email', ic: 'chat', ph: 'name@example.com', req: true, chk: (v) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(v) ? null : 'Enter a valid email address.'),
  const Fld('kTime', 'Best time to contact', t: 'select', ic: 'cal', opt: true, o: ['Morning (9–12)', 'Afternoon (12–4)', 'Evening (4–8)', 'Anytime']),
  'What are you looking for?',
  #chips,
  const Fld('rGo', 'Expected start', t: 'select', ic: 'cal', opt: true, o: ['Immediately', 'Within 1 month', '1–3 months', 'Just exploring']),
  const Fld('rNote', 'Additional notes', t: 'textarea', ic: 'chat', opt: true, ph: 'Anything else we should know…'),
];

const needs = ['Maintenance billing', 'Visitor management', 'Helpdesk / complaints', 'Meetings & notices', 'Accounting', 'Amenity booking', 'Staff management', 'Security & patrol', 'Parking'];

final List<Fld> allFields = [
  for (final x in form)
    if (x is Fld) x else if (x is (Fld, Fld)) ...[x.$1, x.$2],
];

/// `#regcom` — register your community.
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
        m = 'Please fill in all the required fields.';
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
    if (first == null && _need.isEmpty) msg = 'Select at least one thing you are looking for.';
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
      s.toast('Request submitted. We’ll contact you soon');
      if (mounted) {
        setState(() {
          for (final c in _ctl.values) {
            c.clear();
          }
          _need.clear();
        });
      }
      s.later(900, () => s.go('register'));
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

  Widget _chips(AppColors c) => Padding(
        key: _chipsKey,
        padding: const EdgeInsets.only(bottom: 18),
        child: Wrap(spacing: 10, runSpacing: 10, children: [
          for (final n in needs)
            Pressable(
              scale: .95,
              ms: 200,
              onTap: () => setState(() {
                _need.contains(n) ? _need.remove(n) : _need.add(n);
                _msgOn = false;
              }),
              child: Glass(
                radius: 20,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                layers: _need.contains(n) ? [CssLinear(0, [(c.accentSoft, 0), (c.accentSoft, 1)])] : null,
                border: _need.contains(n) ? c.accent : null,
                child: Text(n, style: ts(14, w: w600, c: _need.contains(n) ? c.accentInk : c.muted, ls: 0)),
              ),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = AppColors.of(context);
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
    return AuthPage(id: 'regcom', children: [
      BackBtn(onTap: () => s.go('register')),
      const Brand(),
      const AuthHead('Register your community', 'Tell us about your community and our team will get in touch.', small: true),
      ...kids,
      ErrMsg(_msg, show: _msgOn),
      PrimaryBtn('Submit request', onTap: () => _submit(s)),
    ]);
  }
}
