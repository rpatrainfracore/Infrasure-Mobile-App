// TODO(erp): everything here is demo data for the signed-in resident (name, flat, household, dues, a visitor). Replace
// it with the resident's own data from the client's ERP API once that API exists. Never add a society's name, logo or
// colours here: those come only from the ERP's ClientConfig (AppState.clientName, BrandLogo, context.tokens).

/// One entry of the resident's notifications.
class AppNotice {
  const AppNotice({required this.id, required this.icon, required this.title, required this.body, required this.at});
  final int id;
  final String icon, title, body;
  final DateTime at;
}

/// The signed-in resident, until the client's ERP API serves them.
abstract final class DemoResidentData {
  static const firstName = 'Aditi', fullName = 'Aditi Rao', flat = 'B-1204', role = 'Owner', place = 'Block B, 12th floor';
  static const phone = '+91 98200 11234', ownerId = 'OWN-10482';

  /// The financial year of a demo server's session (a real sign-in brings its own).
  static const financialYear = '2025–26';

  /// Household members: name, relation.
  static const household = [('Rohan Rao', 'Spouse')];

  /// The open bill and the paid ones before it.
  static const dueAmount = 4250.0, due = '₹4,250', dueMonth = 'October', dueBill = 'October 2023', dueOn = '5 Aug';
  static const paidBills = ['September 2023', 'August 2023'];
  static const payNote = 'Maintenance – $dueMonth';

  /// The visitor in the demo notification.
  static const visitor = 'Amit Sharma';

  /// Newest first. Today's are placed between midnight and [now], so they stay "today" at any hour.
  static List<AppNotice> notices(DateTime now) {
    final midnight = DateTime(now.year, now.month, now.day);
    DateTime today(double part) => midnight.add(now.difference(midnight) * part);
    return [
      // No-break spaces keep dates and times whole.
      AppNotice(id: 0, icon: 'tool', title: 'Maintenance due', body: '$due due on $dueOn', at: today(.9)),
      AppNotice(id: 1, icon: 'users', title: 'Visitor at the gate', body: '$visitor is waiting at Gate 2', at: today(.6)),
      AppNotice(id: 2, icon: 'cal', title: 'AGM notice', body: 'Annual meeting on 2\u00A0Aug at 6\u00A0PM', at: DateTime(now.year, now.month, now.day - 1, 18)),
    ];
  }

  /// The ids of [notices] not yet read.
  static const unreadNotices = [0, 1];
}
