import 'package:flutter/widgets.dart';

import '../app/app_state.dart';
import '../core/colors.dart';
import '../core/styles.dart';
import '../widgets/bits.dart';
import '../widgets/controls.dart';
import '../widgets/layouts.dart';

const communities = [
  ('Skyline Heights', 'Satellite, Ahmedabad', 'REG-48210'),
  ('Green Meadows Society', 'Bopal, Ahmedabad', 'REG-51375'),
  ('Lakeview Residency', 'Vastrapur, Ahmedabad', 'REG-60482'),
  ('Sunrise Apartments', 'Prahlad Nagar, Ahmedabad', 'REG-39127'),
  ('Palm Grove Enclave', 'Gota, Ahmedabad', 'REG-72915'),
];

/// `#noreg` — find your society by name.
class FindCommunityScreen extends StatefulWidget {
  const FindCommunityScreen({super.key});
  @override
  State<FindCommunityScreen> createState() => _FindCommunityScreenState();
}

class _FindCommunityScreenState extends State<FindCommunityScreen> {
  final _q = TextEditingController();
  bool _err = false;
  List<(String, String, String)>? _found; // null = list cleared

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _search(AppState s) {
    final q = _q.text.trim().toLowerCase();
    final bad = q.length < 2;
    setState(() {
      _err = bad;
      if (bad) _found = null;
    });
    if (bad) return;
    s.load(() {
      if (mounted) setState(() => _found = communities.where((c) => '${c.$1} ${c.$2}'.toLowerCase().contains(q)).toList());
    }, ms: 700);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = AppColors.of(context);
    final found = _found;
    return AuthPage(id: 'noreg', children: [
      BackBtn(onTap: () => s.go('register')),
      const Brand(),
      const AuthHead('Search your society', 'Type its name and pick it to fill in your registration number.'),
      GlassField(
        controller: _q,
        icon: 'search',
        hint: 'Society name',
        err: _err,
        mb: 12,
        onChanged: (_) => setState(() => _err = false),
        onSubmit: () => _search(s),
      ),
      ErrMsg('Type at least 2 letters to search.', show: _err, top: 0),
      PrimaryBtn('Search', onTap: () => _search(s)),
      const SizedBox(height: 18),
      if (found != null && found.isNotEmpty) ...[
        Eyebrow('${found.length}${found.length > 1 ? ' societies found' : ' society found'}', top: 0, bottom: 12),
        for (final m in found)
          Padding(
            padding: EdgeInsets.only(bottom: m == found.last ? 0 : 12),
            child: ItemCard(
              leading: const Ico('bld'),
              title: m.$1,
              sub: m.$2,
              chev: true,
              onTap: () {
                s.reg.text = m.$3;
                s.setRegErr(false);
                s.go('register');
                s.toast('Registration number added');
              },
            ),
          ),
      ],
      if (found != null && found.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 36),
          child: Column(children: [
            Text('No society found', textAlign: TextAlign.center, style: Txt.body(c.ink, w: w700)),
            const SizedBox(height: 4),
            Text('Try another name or ask your society office.', textAlign: TextAlign.center, style: Txt.sub(c.sub)),
          ]),
        ),
      LinkBtn(plain: 'Can’t find it? ', bold: 'Ask your society office', onTap: () => s.toast('Your society office can share it')),
    ]);
  }
}
