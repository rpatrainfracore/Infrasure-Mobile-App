import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../tenant/my_profile.dart';
import '../tenant/permissions.dart';
import '../theme/tokens.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/layouts.dart';
import 'module_page.dart';

/// `#profile` — the resident as the society's server describes them: hero, the society, then the groups of details the
/// server has (contact, flat, emergency contact, vehicles, tenant). Pull down to load again.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    // After the first frame: loading tells the app's listeners, which must not happen while the tree builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppScope.of(context).profile.load().ignore();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppScope.of(context).profile;
    return ListenableBuilder(
      listenable: l,
      builder: (context, _) => MainPage(
        id: 'profile',
        onRefresh: () => refreshLoaded(l),
        children: [
          // Room for the refresh spinner above the first card.
          const SizedBox(height: 30),
          ...loadedBody(context, l,
              module: AppModule.myProfile,
              isEmpty: (d) => d.isEmpty,
              emptyTitle: 'No profile details yet',
              emptySub: 'Your society hasn’t added them. Pull down to check again.',
              soonSub: 'You’ll see your details here soon.',
              content: _content),
        ],
      ),
    );
  }
}

List<Widget> _content(BuildContext context, MyProfile d) {
  final c = context.tokens;
  final name = d.name ?? 'Your profile';
  return [
    Glass(
      radius: 34,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(children: [
        _Avatar(name: name, photoUrl: d.photoUrl),
        const SizedBox(height: 14),
        Text(name, textAlign: TextAlign.center, style: Txt.display(c.ink)),
        const SizedBox(height: 8),
        if (d.role != null)
          CssBox(
            radius: 20,
            color: c.accentSoft,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            insets: [sh(0, 1, 0, 0, c.avatarBorder)],
            child: Text(d.role!, style: Txt.sub(c.accentInk, w: w700)),
          ),
        if (d.place != null) ...[
          const SizedBox(height: 10),
          Text(d.place!, textAlign: TextAlign.center, style: Txt.sub(c.sub)),
        ],
      ]),
    ),
    const H3('Society'),
    // The society's own logo and name, from the ERP.
    ItemCard(
      button: false,
      title: ClientScope.nameOf(context),
      sub: d.role,
      leading: const Orb(child: BrandLogo(height: 26, width: 26)),
    ),
    ...factGroupWidgets(d.groups),
    if (d.household.isNotEmpty) ...[
      const H3('Household'),
      for (final (n, relation) in d.household) ItemCard(button: false, title: n, sub: relation, leading: Orb(child: Text(n[0], style: ts(16, w: w700, c: c.ink)))),
    ],
  ];
}

/// Their photo when the server has one (the initial when it has none or it cannot be shown).
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, this.photoUrl});
  final String name;
  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final initial = Center(child: Text(name[0].toUpperCase(), style: ts(34, w: w700, c: c.heroInk)));
    return CssBox(
      radius: 999,
      width: 92,
      height: 92,
      layers: [
        CssRadial(const Offset(.3, .22), [(c.shine, 0), (c.shine, .08), (null, .32)]),
        CssLinear(160, [(c.heroTop, 0), (c.heroBottom, 1)]),
      ],
      insets: [sh(0, -8, 14, 0, c.heroInsetLo), sh(0, 2, 3, 0, c.heroInsetHi)],
      shadows: [sh(0, 16, 28, -12, c.accent)],
      child: photoUrl == null ? initial : ClipOval(child: Image.network(photoUrl!, width: 92, height: 92, fit: BoxFit.cover, errorBuilder: (_, _, _) => initial)),
    );
  }
}
