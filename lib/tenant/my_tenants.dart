import 'maintenance.dart' show rupees;
import 'module_data.dart';

/// One tenant of the resident's unit, as the society's server lists them.
class Tenant {
  const Tenant({required this.id, required this.name, this.unit, this.status, this.start, this.end, this.facts = const []});
  final String id, name;
  final String? unit, status;

  /// The lease dates, as text ("01 Apr 2025").
  final String? start, end;

  /// The details sheet: what the server says about them, one line each.
  final List<Fact> facts;

  /// "01 Apr 2025 – 31 Mar 2026", "From 01 Apr 2025", "Until 31 Mar 2026"; null with neither date.
  String? get lease => start != null && end != null ? '$start – $end' : (start != null ? 'From $start' : (end != null ? 'Until $end' : null));
}

/// The resident's unit and the tenants living in it.
class MyTenants {
  const MyTenants({this.property = const [], this.tenants = const []});
  static const empty = MyTenants();

  /// The unit the tenants are of: lot, block, floor, unit, type.
  final List<Fact> property;
  final List<Tenant> tenants;

  bool get isEmpty => property.isEmpty && tenants.isEmpty;
}

// The names the tenant rows are read by. The test account has no tenant, so these are the server's usual spellings, not yet
// seen on a real row (shortcut: extend the lists, or the row's own names, when a society's rows come back empty).
const _name = ['TenantName', 'Name', 'FullName', 'TenantFullName'];
const _status = ['Status', 'TenantStatus', 'LeaseStatus', 'TenancyStatus'];
const _start = ['LeaseStartDate', 'AgreementStartDate', 'StartDate', 'FromDate', 'MoveInDate', 'LeaseFrom'];
const _end = ['LeaseEndDate', 'AgreementEndDate', 'EndDate', 'ToDate', 'MoveOutDate', 'LeaseTo'];
const _mobile = ['TenantMobNo1', 'MobileNo', 'Mobile', 'Phone', 'ContactNumber'];
const _email = ['TenantEmail', 'Email', 'EmailId'];
const _rent = ['Rent', 'MonthlyRent', 'RentAmount'];
const _deposit = ['Deposit', 'SecurityDeposit'];
const _unit = ['LotNumber', 'UnitName', 'BlockName', 'FloorName'];

String? _first(Fields r, List<String> keys) => r.any(keys);

String? _date(Fields r, List<String> keys) {
  for (final k in keys) {
    final v = r.date(k);
    if (v != null) return v;
  }
  return null;
}

String? _money(Fields r, List<String> keys) {
  for (final k in keys) {
    final v = r.number(k);
    if (v != null && v > 0) return rupees(v);
  }
  return null;
}

/// The tenants in a my-tenants answer. Null-safe: a tenant needs a name, everything else may be missing. Throws
/// [FormatException] when the answer says no or is not this shape.
MyTenants parseMyTenants(Object? body) {
  final d = answerFields(body);
  final p = d.map('property');
  final property = p == null
      ? const <Fact>[]
      : <Fact>[
          for (final (l, k) in [('Lot', 'LotNumber'), ('Block', 'BlockName'), ('Floor', 'FloorName'), ('Unit', 'UnitName'), ('Type', 'ResidenceType')])
            if (p.str(k) != null) (l, p.str(k)!),
        ];
  final out = <Tenant>[];
  for (final r in d.rows('tenants')) {
    final name = _first(r, _name);
    if (name == null) continue;
    final unit = r.str('LotNumber') ?? [r.str('BlockName'), r.str('UnitName')].whereType<String>().join('-');
    final status = _first(r, _status), start = _date(r, _start), end = _date(r, _end);
    final facts = <Fact>[
      for (final (l, v) in <(String, String?)>[
        ('Status', status),
        ('Unit', unit.isEmpty ? null : unit),
        ('Lease starts', start),
        ('Lease ends', end),
        ('Rent', _money(r, _rent)),
        ('Deposit', _money(r, _deposit)),
        ('Mobile', _first(r, _mobile)),
        ('E-mail', _first(r, _email)),
      ])
        if (v != null) (l, v),
      ...r.others([..._name, ..._status, ..._start, ..._end, ..._mobile, ..._email, ..._rent, ..._deposit, ..._unit]),
    ];
    out.add(Tenant(id: r.any(['Id', 'TenantId']) ?? name, name: name, unit: unit.isEmpty ? null : unit, status: status, start: start, end: end, facts: facts));
  }
  return MyTenants(property: property, tenants: out);
}

const tenantsPath = '/api/mobile-app/my-tenants';
