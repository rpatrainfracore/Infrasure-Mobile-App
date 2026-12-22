import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/styles.dart';
import '../tenant/buildings.dart';
import '../theme/tokens.dart';
import 'app_icon.dart';
import 'bits.dart';
import 'controls.dart';
import 'pressable.dart';
import 'sheet.dart';

/// More buildings than this and the sheet has a search box.
const buildingSearchAbove = 8;

/// The sign-in screen's Building field: a glass field that opens a sheet of the society's buildings. Shows loading, an
/// empty list and a failure (with Retry) in its own place. [err]: nothing is chosen yet and the resident tried to sign in.
class BuildingField extends StatelessWidget {
  const BuildingField({super.key, this.err = false});
  final bool err;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = context.tokens;
    final list = s.buildings, chosen = s.building;
    final problem = s.buildingsLoading ? null : (s.buildingsErr ?? (list != null && list.isEmpty ? 'No buildings found for this society' : null));
    final canPick = !s.buildingsLoading && problem == null && list != null;

    final Widget text;
    if (problem != null) {
      text = Text(problem, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.body(c.danger));
    } else if (!canPick) {
      text = Text('Loading buildings…', style: Txt.body(c.placeholder));
    } else {
      text = Text(
        chosen == null ? 'Select your building' : buildingLabel(chosen, list),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Txt.body(chosen == null ? c.placeholder : c.sub),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Semantics(
        button: canPick,
        label: 'Building',
        value: problem ?? (!canPick ? 'Loading' : (chosen == null ? 'Choose one' : buildingLabel(chosen, list))),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: canPick
              ? () {
                  FocusManager.instance.primaryFocus?.unfocus();
                  showGlassSheet(context, (_) => _BuildingSheet(buildings: list, chosen: chosen, onPick: s.selectBuilding));
                }
              : null,
          child: FieldShell(
            focused: false,
            err: err || problem != null,
            child: Row(children: [
              AppIcon('bld', color: c.muted),
              const SizedBox(width: 12),
              Expanded(child: text),
              if (problem != null)
                Pressable(
                  onTap: () => s.loadBuildings(retry: true),
                  label: 'Retry',
                  child: Padding(padding: const EdgeInsets.only(left: 12), child: Text('Retry', style: Txt.body(c.controlInk, w: w700))),
                )
              else if (canPick)
                AppIcon('r', size: 18, color: c.muted),
            ]),
          ),
        ),
      ),
    );
  }
}

class _BuildingSheet extends StatefulWidget {
  const _BuildingSheet({required this.buildings, required this.chosen, required this.onPick});
  final List<Building> buildings;
  final Building? chosen;
  final void Function(Building b) onPick;

  @override
  State<_BuildingSheet> createState() => _BuildingSheetState();
}

class _BuildingSheetState extends State<_BuildingSheet> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.buildings;
    final q = _q.text.trim().toLowerCase();
    final shown = [for (final b in all) if (q.isEmpty || buildingLabel(b, all).toLowerCase().contains(q)) b];
    return GlassSheet(step: 'pick', children: [
      const SheetHead('Select your building', 'Choose where you live.'),
      if (all.length > buildingSearchAbove) GlassField(controller: _q, icon: 'search', hint: 'Search buildings', mb: 16, onChanged: (_) => setState(() {})),
      if (shown.isEmpty)
        SheetMessage('bld', 'No building matches “${_q.text.trim()}”', sub: 'Try another name.')
      else
        for (final b in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ItemCard(
              leading: const Ico('bld'),
              title: buildingLabel(b, all),
              trailing: b == widget.chosen ? AppIcon('ok', size: 18, color: context.tokens.controlInk) : null,
              onTap: () {
                widget.onPick(b);
                Navigator.pop(context);
              },
            ),
          ),
    ]);
  }
}
