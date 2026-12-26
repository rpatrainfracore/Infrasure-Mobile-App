import 'auth.dart';
import 'client.dart';
import 'helpdesk.dart' show ticketDate;
import 'maintenance.dart';
import 'module_data.dart';
import 'my_profile.dart';
import 'permissions.dart';

// TODO(erp): everything here is demo data for the signed-in resident (name, flat, household, dues, a visitor). Replace
// it with the resident's own data from the client's ERP API once that API exists. Never add a society's name, logo or
// colours here: those come only from the ERP's ClientConfig (AppState.clientName, BrandLogo, context.tokens).

/// One entry of the resident's notifications.
class AppNotice {
  const AppNotice({required this.id, required this.icon, required this.title, required this.body, required this.at, this.module, this.live = false});
  final int id;
  final String icon, title, body;
  final DateTime at;

  /// The module it is about: without access to it, the resident does not see this notification.
  final AppModule? module;

  /// Made from what a module holds now (it says "Now", not a time).
  final bool live;
}

/// The signed-in resident, until the client's ERP API serves them.
abstract final class DemoResidentData {
  static const firstName = 'Aditi', fullName = 'Aditi Rao', flat = 'B-1204', role = 'Owner', place = 'Block B, 12th floor';
  static const phone = '+91 98200 11234', ownerId = 'OWN-10482';

  /// The financial year of a demo server's session (a real sign-in brings its own).
  static const financialYear = '2025–26';

  /// Household members: name, relation.
  static const household = [('Rohan Rao', 'Spouse')];

  /// The same amount every month.
  static const dueAmount = 4250.0;

  /// October's bill is open, due in a fortnight; September's and August's are paid.
  static List<Bill> bills(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    DateTime ago(int days) => DateTime(today.year, today.month, today.day - days, 11, 20);
    return [
      Bill(id: 'demo-2023-10', month: 'October 2023', amount: dueAmount, dueDate: DateTime(today.year, today.month, today.day + 12)),
      Bill(id: 'demo-2023-09', month: 'September 2023', amount: dueAmount, dueDate: ago(40), payment: BillPayment(paidAt: ago(44), method: 'Google Pay', reference: 'INF1693040000000482913', bankRef: '324188760512')),
      Bill(id: 'demo-2023-08', month: 'August 2023', amount: dueAmount, dueDate: ago(70), payment: BillPayment(paidAt: ago(75), method: 'Visa •• 1111', reference: 'pay_test_K7QW2M9XD4NB6T')),
    ];
  }

  /// What a demo server's session shows on Profile.
  static const profile = MyProfile(
    name: fullName,
    role: '$role · $flat',
    place: place,
    groups: [
      FactGroup('Contact details', [('Phone', phone), ('Owner ID', ownerId)]),
    ],
    household: household,
  );

  /// The visitor in the demo notification.
  static const visitor = 'Amit Sharma';

  /// Newest first. Today's are placed between midnight and [now], so they stay "today" at any hour.
  static List<AppNotice> notices(DateTime now) {
    final midnight = DateTime(now.year, now.month, now.day);
    DateTime today(double part) => midnight.add(now.difference(midnight) * part);
    return [
      // No-break spaces keep dates and times whole.
      AppNotice(id: 0, icon: 'tool', title: 'Maintenance due', body: '${rupees(dueAmount)} due on ${ticketDate(DateTime(now.year, now.month, now.day + 12))}', at: today(.9), module: AppModule.myMaintenance),
      AppNotice(id: 1, icon: 'users', title: 'Visitor at the gate', body: '$visitor is waiting at Gate 2', at: today(.6)),
      AppNotice(id: 2, icon: 'cal', title: 'AGM notice', body: 'Annual meeting on 2\u00A0Aug at 6\u00A0PM', at: DateTime(now.year, now.month, now.day - 1, 18)),
    ];
  }

  /// The ids of [notices] not yet read.
  static const unreadNotices = [0, 1];
}

/// The demo bills, until the society's server serves the resident's own. Paying changes them in memory only.
class DemoMaintenanceRepository implements MaintenanceRepository {
  const DemoMaintenanceRepository();
  @override
  Future<List<Bill>> list(ClientConfig c, SessionContext? x) async => DemoResidentData.bills(DateTime.now());
  @override
  Future<void> record(ClientConfig c, SessionContext? x, Bill bill, BillPayment payment) async {}
  @override
  Future<ReceiptAnswer> receipt(ClientConfig c, SessionContext? x, String receiptId) async => throw UnsupportedError('the demo bills have no society receipt');
}

/// The demo bills for a demo server's session (it has no building or year to ask with); the society's server for a real one.
class DemoOrServerMaintenance implements MaintenanceRepository {
  const DemoOrServerMaintenance(this.server);
  final MaintenanceRepository server;
  static const _demo = DemoMaintenanceRepository();
  MaintenanceRepository _for(SessionContext? x) => x == null ? _demo : server;
  @override
  Future<List<Bill>> list(ClientConfig c, SessionContext? x) => _for(x).list(c, x);
  @override
  Future<void> record(ClientConfig c, SessionContext? x, Bill bill, BillPayment payment) => _for(x).record(c, x, bill, payment);
  @override
  Future<ReceiptAnswer> receipt(ClientConfig c, SessionContext? x, String receiptId) => _for(x).receipt(c, x, receiptId);
}
