import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/styles.dart';
import '../tenant/my_bookings.dart';
import '../tenant/permissions.dart';
import '../theme/tokens.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/pill.dart';
import '../widgets/sheet.dart';
import 'module_page.dart';

/// "My Bookings": the resident's amenity bookings as the society's server lists them, under Upcoming, Past and Cancelled.
/// A tap opens the booking; an upcoming one can be cancelled there, after a confirmation.
class BookingsScreen extends StatefulWidget {
  const BookingsScreen({super.key});

  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends State<BookingsScreen> {
  static const _names = ['Upcoming', 'Past', 'Cancelled'];
  int _tab = 0;

  @override
  Widget build(BuildContext context) => LoadedPage<MyBookings>(
        module: AppModule.myBookings,
        controller: (s) => s.bookings,
        isEmpty: (d) => d.isEmpty,
        emptyTitle: 'No bookings yet',
        emptySub: 'Your amenity bookings will show here. Pull down to check again.',
        soonSub: 'You’ll see your bookings here soon.',
        content: (context, d) {
          final shown = d.of(BookingPhase.values[_tab], DateTime.now());
          return [
            GlassSegmented(labels: _names, index: _tab, onChanged: (i) => setState(() => _tab = i)),
            const SizedBox(height: 16),
            if (shown.isEmpty) Glass(padding: const EdgeInsets.all(20), child: Text('No ${_names[_tab].toLowerCase()} bookings.', style: Txt.sub(context.tokens.sub))),
            for (final b in shown) Padding(padding: const EdgeInsets.only(bottom: 12), child: _BookingCard(b)),
          ];
        },
      );
}

class _BookingCard extends StatelessWidget {
  const _BookingCard(this.b);
  final Booking b;

  @override
  Widget build(BuildContext context) => ItemCard(
        leading: const Ico('calchk'),
        title: b.title,
        sub: b.when,
        trailing: b.status == null ? null : TonePill(b.status!, statusTone(b.status!)),
        chev: b.status == null,
        onTap: () => showGlassSheet(context, (_) => _BookingSheet(b)),
      );
}

/// The booking's details; "Cancel booking" asks first (the sheet turns to the question), then cancels once.
class _BookingSheet extends StatefulWidget {
  const _BookingSheet(this.b);
  final Booking b;

  @override
  State<_BookingSheet> createState() => _BookingSheetState();
}

class _BookingSheetState extends State<_BookingSheet> {
  bool _asking = false, _busy = false;

  Future<void> _cancel() async {
    if (_busy) return;
    setState(() => _busy = true);
    final s = AppScope.of(context);
    final nav = Navigator.of(context);
    final ok = await s.bookings.cancel(widget.b);
    s.toast(ok ? 'Booking cancelled' : 'Couldn’t cancel the booking');
    if (!mounted) return;
    if (ok) {
      nav.pop();
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.b, c = context.tokens;
    final cancellable = b.phase(DateTime.now()) == BookingPhase.upcoming;
    return GlassSheet(
      step: _asking,
      children: [
        SheetHead(b.title, _asking ? 'Cancel booking' : (b.when ?? 'Booking')),
        if (_asking) ...[
          Padding(padding: const EdgeInsets.only(bottom: 20), child: Text('Cancel this booking? This can’t be undone.', style: Txt.body(c.ink))),
          PrimaryBtn(_busy ? 'Cancelling…' : 'Yes, cancel booking', disabled: _busy, onTap: _cancel),
          LinkBtn(bold: 'Keep booking', top: 16, disabled: _busy, onTap: () => setState(() => _asking = false)),
        ] else ...[
          if (b.facts.isEmpty) Text('The society has no more details.', style: Txt.sub(c.sub)),
          for (final (l, v) in b.facts) SheetFact(l, v),
          if (cancellable) LinkBtn(bold: 'Cancel booking', top: 8, onTap: () => setState(() => _asking = true)),
          LinkBtn(bold: 'Close', top: cancellable ? 4 : 12, onTap: () => Navigator.pop(context)),
        ],
      ],
    );
  }
}
