import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../tenant/my_building.dart';
import '../tenant/permissions.dart';
import '../theme/tokens.dart';
import '../widgets/app_page.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import 'feed_cards.dart';
import 'modules.dart' show SoonCard;

/// "My Building": the building the society's server says the resident lives in: its card, the resident's own units, what
/// the server knows about it (meetings, management, audit, plan) and its blocks with their floors and units. Only what the
/// server sends is shown. Pull down to load again.
class MyBuildingScreen extends StatefulWidget {
  const MyBuildingScreen({super.key});

  @override
  State<MyBuildingScreen> createState() => _MyBuildingScreenState();
}

class _MyBuildingScreenState extends State<MyBuildingScreen> {
  @override
  void initState() {
    super.initState();
    // After the first frame: loading tells the app's listeners, which must not happen while the tree builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppScope.of(context).myBuilding.load().ignore();
    });
  }

  @override
  Widget build(BuildContext context) {
    final b = AppScope.of(context).myBuilding;
    return ListenableBuilder(
      listenable: b,
      builder: (context, _) {
        final c = context.tokens;
        final data = b.building;
        final List<Widget> body;
        if (b.soon) {
          body = [const SoonCard(icon: 'bld', title: 'My Building is almost ready', sub: 'You’ll see your building, blocks and units here soon.')];
        } else if (data == null && b.err != null) {
          body = [
            Glass(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(b.err!, style: Txt.body(c.sub, w: w600)),
                LinkBtn(bold: 'Retry', top: 10, align: Alignment.centerLeft, onTap: () => b.load(refresh: true)),
              ]),
            ),
          ];
        } else if (data == null) {
          body = [for (var i = 0; i < 2; i++) const Padding(padding: EdgeInsets.only(bottom: 12), child: SkeletonCard())];
        } else if (data.isEmpty) {
          body = [
            Glass(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('No building details yet', style: Txt.title(c.ink)),
                const SizedBox(height: 4),
                Text('Your society hasn’t added them. Pull down to check again.', style: Txt.sub(c.sub)),
              ]),
            ),
          ];
        } else {
          body = _content(context, data);
        }
        return InnerPage(
          title: AppModule.myBuilding.title,
          sub: AppModule.myBuilding.sub,
          onRefresh: () async {
            await b.load(refresh: true);
            if (b.err != null) throw StateError('building not loaded');
          },
          children: body,
        );
      },
    );
  }

  List<Widget> _content(BuildContext context, MyBuilding d) {
    final mine = d.mine;
    return [
      _Head(d),
      if (mine.isNotEmpty) ...[
        const H3('Your units'),
        Glass(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          child: Column(children: [for (final (i, (block, floor, unit)) in mine.indexed) _Row(unit, [block, floorLabel(floor)].where((s) => s.isNotEmpty).join(' · '), last: i == mine.length - 1)]),
        ),
      ],
      for (final g in d.groups) ...[
        H3(g.title),
        Glass(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          child: Column(children: [for (final (i, (label, value)) in g.facts.indexed) _Row(label, value, last: i == g.facts.length - 1)]),
        ),
      ],
      if (d.blocks.isNotEmpty) ...[
        const H3('Blocks'),
        for (final blk in d.blocks) Padding(padding: const EdgeInsets.only(bottom: 12), child: _Block(blk)),
      ],
    ];
  }
}

/// "9" is floor 9; a name like "Ground Floor" stays as it is.
String floorLabel(String name) => RegExp(r'^\d+$').hasMatch(name) ? 'Floor $name' : name;

/// The building card: number, name, address, and the counts the server has.
class _Head extends StatelessWidget {
  const _Head(this.d);
  final MyBuilding d;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final stats = <(String, int)>[
      if (d.lotsTotal != null) ('Total lots', d.lotsTotal!),
      if (d.lotsActive != null) ('Active lots', d.lotsActive!),
      if (d.blockCount != null) ('Blocks', d.blockCount!),
      if (d.floorCount != null) ('Floors', d.floorCount!),
      if (d.unitCount != null) ('Units', d.unitCount!),
      if (d.myUnitCount != null) ('Your units', d.myUnitCount!),
    ];
    return Glass(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Orb(child: Ico('bld', size: 30)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (d.number != null) Text('BUILDING NO. ${d.number}', style: Txt.eyebrow(c.primaryInk)),
              Text(d.name ?? 'Your building', style: Txt.title(c.ink)),
            ]),
          ),
        ]),
        if (d.address != null) ...[
          const SizedBox(height: 12),
          Text(d.address!, style: Txt.body(c.sub)),
        ],
        if (stats.isNotEmpty) ...[
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, box) {
            const gap = 10.0;
            final w = (box.maxWidth - 2 * gap) / 3;
            return Wrap(spacing: gap, runSpacing: gap, children: [for (final (label, n) in stats) _Stat(label, '$n', width: w)]);
          }),
        ],
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, {required this.width});
  final String label, value;
  final double width;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Semantics(
      label: '$label $value',
      excludeSemantics: true,
      child: Container(
        width: width,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(color: c.orbFill, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: Txt.title(c.ink)),
          const SizedBox(height: 2),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.sub(c.sub)),
        ]),
      ),
    );
  }
}

/// A label and its value, with a hairline under it unless [last].
class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.last = false});
  final String label, value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: c.divider, width: borderPx(context)))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Flexible(child: Text(label, style: Txt.body(c.sub))),
        const SizedBox(width: 16),
        Flexible(child: Text(value, textAlign: TextAlign.right, style: Txt.body(c.ink, w: w700))),
      ]),
    );
  }
}

/// One block: its name and counts, then each floor with its units (the resident's own filled in).
class _Block extends StatelessWidget {
  const _Block(this.b);
  final BuildingBlock b;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final counts = [
      if (b.floorCount > 0) '${b.floorCount} ${b.floorCount == 1 ? 'floor' : 'floors'}',
      if (b.unitCount > 0) '${b.unitCount} ${b.unitCount == 1 ? 'unit' : 'units'}',
      if (b.myUnitCount > 0) '${b.myUnitCount} yours',
    ].join(' · ');
    return Glass(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(b.name.isEmpty ? 'Block' : b.name, style: Txt.title(c.ink)),
        if (b.description != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(b.description!, style: Txt.sub(c.sub))),
        if (counts.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(counts, style: Txt.sub(c.muted))),
        for (final f in b.floors)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (f.name.isNotEmpty) Text(floorLabel(f.name), style: Txt.sub(c.sub, w: w600)),
              if (f.units.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [for (final u in f.units) _UnitChip(u)]),
              ],
            ]),
          ),
      ]),
    );
  }
}

class _UnitChip extends StatelessWidget {
  const _UnitChip(this.u);
  final BuildingUnit u;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Semantics(
      label: u.mine ? 'Unit ${u.name}, yours' : 'Unit ${u.name}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: u.mine ? c.control : c.orbFill,
          borderRadius: BorderRadius.circular(12),
          border: u.mine ? null : Border.all(color: c.divider, width: borderPx(context)),
        ),
        child: Text(u.name, style: Txt.sub(u.mine ? c.onControl : c.ink, w: w700)),
      ),
    );
  }
}
