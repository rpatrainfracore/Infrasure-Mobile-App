import 'package:flutter/widgets.dart';

import '../app/app_state.dart';
import '../tenant/demo_resident.dart';
import '../theme/tokens.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/layouts.dart';

/// `ITEMS`: name, type, icon, favourite, go.
final searchItems = [
  ('Maintenance', 'Bills & receipts', 'tool', true, 'maintenance'),
  ('Visitors', 'Pre-approve guests', 'users', true, null),
  ('Meetings', 'AGM & notices', 'cal', false, null),
  ('Helpdesk', 'Raise a request', 'chat', false, null),
  for (final (name, relation) in DemoResidentData.household) (name, 'Household · $relation', 'user', false, null),
];

/// `#search` — segmented filter + live search.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _q = TextEditingController();
  String _mode = 'all';

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.tokens;
    final q = _q.text.trim().toLowerCase();
    final list = searchItems.where((x) => (_mode == 'all' || x.$4) && '${x.$1} ${x.$2}'.toLowerCase().contains(q)).toList();

    Widget seg(String id, String label) {
      final on = _mode == id;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _mode = id),
          child: Semantics(
            button: true,
            selected: on,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: on ? 1 : 0),
              duration: const Duration(milliseconds: 300),
              curve: Ease.css,
              builder: (context, t, _) => CssBox(
                radius: 18,
                height: 42,
                layers: on
                    ? [CssLinear(180, [(c.segTop, 0), (c.segBottom, 1)])]
                    : const [],
                insets: on ? [sh(0, 1, 0, 0, c.segInset)] : const [],
                // The chosen side: raised, with an edge in the control colour and the label in full ink.
                border: on ? Color.lerp(c.glassBorder, c.control, t) : null,
                shadows: [sh(0, 4, 10, -4, c.segShadow(t))],
                child: Center(child: Text(label, style: Txt.sub(Color.lerp(c.sub, c.ink, t)!, w: w700))),
              ),
            ),
          ),
        ),
      );
    }

    return MainPage(id: 'search', children: [
      const PageHead('Search', 'Find services, people and more'),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Glass(radius: 22, padding: const EdgeInsets.all(4), child: Row(children: [seg('all', 'All'), seg('fav', 'Favourites')])),
      ),
      GlassField(controller: _q, icon: 'search', hint: 'Try “maintenance”', onChanged: (_) => setState(() {})),
      if (list.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 36),
          child: Column(children: [
            Text('No results for “${_q.text.trim()}”', textAlign: TextAlign.center, style: Txt.body(c.ink, w: w700)),
            const SizedBox(height: 4),
            Text('Check the spelling or try another word.', textAlign: TextAlign.center, style: Txt.sub(c.sub)),
          ]),
        ),
      for (final x in list)
        Padding(
          padding: EdgeInsets.only(bottom: x == list.last ? 0 : 12),
          child: ItemCard(
            leading: Ico(x.$3),
            title: x.$1,
            sub: x.$2,
            chev: true,
            onTap: () => x.$5 != null ? s.go(x.$5!) : s.toast('Coming soon — we’re working on it'),
          ),
        ),
    ]);
  }
}
