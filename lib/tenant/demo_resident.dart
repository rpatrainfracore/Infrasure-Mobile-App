// TODO(erp): everything here is demo data for the signed-in resident (name, flat, household, dues, a visitor). Replace
// it with the resident's own data from the client's ERP API once that API exists. Never add a society's name, logo or
// colours here: those come only from the ERP's ClientConfig (AppState.clientName, BrandLogo, context.tokens).

/// The signed-in resident, until the client's ERP API serves them.
abstract final class DemoResidentData {
  static const firstName = 'Aditi', fullName = 'Aditi Rao', flat = 'B-1204', role = 'Owner', place = 'Block B, 12th floor';
  static const phone = '+91 98200 11234', ownerId = 'OWN-10482';

  /// Household members: name, relation.
  static const household = [('Rohan Rao', 'Spouse')];

  /// The open bill and the paid ones before it.
  static const dueAmount = 4250.0, due = '₹4,250', dueMonth = 'October', dueBill = 'October 2023', dueOn = '5 Aug';
  static const paidBills = ['September 2023', 'August 2023'];
  static const payNote = 'Maintenance – $dueMonth';

  /// The visitor in the demo notification.
  static const visitor = 'Amit Sharma';
}
