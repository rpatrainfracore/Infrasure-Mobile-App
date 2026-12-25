import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../tenant/financial_years.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/sheet.dart';

/// `#settings/financial-year` — the years the resident can look at; picking another asks first.
class FinancialYearScreen extends StatefulWidget {
  const FinancialYearScreen({super.key});

  @override
  State<FinancialYearScreen> createState() => _FinancialYearScreenState();
}

class _FinancialYearScreenState extends State<FinancialYearScreen> {
  @override
  void initState() {
    super.initState();
    // After the first frame: loading tells the app's listeners, which must not happen while the tree builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppScope.of(context).loadFinancialYears().ignore();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return InnerPage(title: 'Financial year', sub: 'Choose the year to look at', onRefresh: () async {
      await s.loadFinancialYears(retry: true);
      if (s.financialYearsErr != null) throw StateError('years not loaded');
    }, children: [
      FinancialYearRows(app: s, onPick: (y) => showFinancialYearSheet(context, s, pending: y)),
    ]);
  }
}

/// Opens the sheet that switches the financial year: with no [pending] year it lists them, and picking one asks first;
/// with one, it asks straight away.
Future<void> showFinancialYearSheet(BuildContext context, AppState app, {FinancialYear? pending}) {
  app.loadFinancialYears().ignore();
  return showGlassSheet(context, (_) => _FinancialYearSheet(app: app, pending: pending));
}

/// The years as rows: the one the resident is on has a tick and "Current", the others can be picked. Loading, none and a
/// failure (with Retry) say so in the same place.
class FinancialYearRows extends StatelessWidget {
  const FinancialYearRows({super.key, required this.app, required this.onPick});
  final AppState app;
  final void Function(FinancialYear y) onPick;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final c = context.tokens;
        final years = app.financialYears, now = app.me?.financialYearId;
        Widget note(String text, {bool retry = false}) => Glass(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(text, style: Txt.body(c.sub, w: w600)),
                if (retry) LinkBtn(bold: 'Retry', top: 10, align: Alignment.centerLeft, onTap: () => app.loadFinancialYears(retry: true)),
              ]),
            );
        if (app.financialYearsErr != null && years == null) return note(app.financialYearsErr!, retry: true);
        if (years == null) return note('Loading financial years…');
        if (years.isEmpty) return note('No financial year available');
        return Column(children: [
          for (final y in years)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ItemCard(
                leading: const Ico('cal'),
                title: y.label,
                button: y.id != now,
                chev: y.id != now,
                trailing: y.id == now ? const _Current() : null,
                onTap: y.id == now ? null : () => onPick(y),
              ),
            ),
        ]);
      },
    );
  }
}

/// The tick and "Current" pill of the year being looked at.
class _Current extends StatelessWidget {
  const _Current();

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      CssBox(
        radius: 20,
        color: c.accentSoft,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        insets: [sh(0, 1, 0, 0, c.avatarBorder)],
        child: Text('Current', style: Txt.sub(c.accentInk, w: w700)),
      ),
      const SizedBox(width: 8),
      AppIcon('ok', size: 18, color: c.controlInk),
    ]);
  }
}

class _FinancialYearSheet extends StatefulWidget {
  const _FinancialYearSheet({required this.app, this.pending});
  final AppState app;
  final FinancialYear? pending;

  @override
  State<_FinancialYearSheet> createState() => _FinancialYearSheetState();
}

class _FinancialYearSheetState extends State<_FinancialYearSheet> {
  late FinancialYear? _pending = widget.pending;

  void _switch(FinancialYear y) {
    Navigator.pop(context);
    widget.app.switchFinancialYear(y).ignore();
  }

  @override
  Widget build(BuildContext context) {
    final p = _pending;
    return GlassSheet(
      step: p?.id ?? 'list',
      children: p == null
          ? [
              const SheetHead('Financial year', 'Choose the year to look at.'),
              FinancialYearRows(app: widget.app, onPick: (y) => setState(() => _pending = y)),
            ]
          : [
              SheetHead('Switch to ${p.label}?', 'Dues and history will show this year’s data.'),
              PrimaryBtn('Switch', onTap: () => _switch(p)),
              LinkBtn(bold: 'Cancel', top: 14, onTap: () => Navigator.pop(context)),
            ],
    );
  }
}
