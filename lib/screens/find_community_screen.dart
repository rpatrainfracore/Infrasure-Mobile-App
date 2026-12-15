import 'package:flutter/widgets.dart';

import '../app/app_state.dart';
import '../theme/tokens.dart';
import '../core/styles.dart';
import '../tenant/client.dart';
import '../tenant/tenants.dart';
import '../widgets/app_page.dart';
import '../widgets/bits.dart';
import '../widgets/controls.dart';
import '../widgets/layouts.dart';

/// `#noreg` — find your society by name.
class FindCommunityScreen extends StatefulWidget {
  const FindCommunityScreen({super.key});
  @override
  State<FindCommunityScreen> createState() => _FindCommunityScreenState();
}

class _FindCommunityScreenState extends State<FindCommunityScreen> {
  final _q = TextEditingController();
  bool _err = false;
  List<ClientConfig>? _found; // null = list cleared

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _search(AppState s) async {
    final q = _q.text.trim();
    final bad = q.length < 2;
    setState(() {
      _err = bad;
      if (bad) _found = null;
    });
    if (bad) return;
    try {
      final found = await s.busyWhile(() => s.tenants.search(q));
      if (mounted) setState(() => _found = found);
    } catch (e) {
      s.toast(TenantError.network.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.tokens;
    final found = _found;
    return AuthPage(children: [
      BackBtn(onTap: () => goBack(context)),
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
              leading: Orb(child: BrandLogo(brand: m.brand, height: 26, width: 26)),
              title: m.name,
              sub: m.area,
              chev: true,
              onTap: () {
                s.reg.text = m.regNo;
                s.setRegErr(null);
                goBack(context);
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
