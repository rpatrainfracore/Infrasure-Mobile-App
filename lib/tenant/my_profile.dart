import 'module_data.dart';

/// The signed-in resident, as the society's server describes them (account and the owner record of their flat). Only
/// what the server sends is here.
class MyProfile {
  const MyProfile({this.name, this.accountName, this.ownerName, this.role, this.place, this.photoUrl, this.groups = const [], this.household = const []});
  static const empty = MyProfile();

  /// The name the page is headed by, the pill under it ("Owner · A-101") and the line under that (the building).
  final String? name, role, place;

  /// The signed-in user's own name (the account's), for the greeting; [name] falls back to the owner's.
  final String? accountName, ownerName;

  /// Their own photo, when the server has one.
  final String? photoUrl;
  final List<FactGroup> groups;

  /// Household members (name, relation): only a demo server has them; the society's server sends none.
  final List<(String, String)> household;

  bool get isEmpty => name == null && role == null && place == null && groups.isEmpty && household.isEmpty;
}

/// The profile the server describes. Null-safe: every field may be missing, null, text or a number (the mobile arrives as
/// a number). Throws [FormatException] for an answer that is no good.
// shortcut: ID type and number, GST, billing details and the document files the server also sends are not shown; add a
// group here if a society wants them.
MyProfile parseMyProfile(Object? body) {
  final d = answerFields(body);
  final a = d.map('account') ?? Fields(const {});
  final o = d.map('owner') ?? Fields(const {});
  final ctx = d.map('context') ?? Fields(const {});

  final name = a.str('name') ?? o.str('OwnerName');
  final unit = [o.str('BlockName'), o.str('FloorName') == null ? null : 'Floor ${o.str('FloorName')}', o.str('UnitName') == null ? null : 'Unit ${o.str('UnitName')}'].whereType<String>().join(' · ');
  final role = [?o.str('ResidenceType') ?? a.str('role'), ?o.str('LotNumber')].join(' · ');
  final place = o.str('BuildingName') ?? ctx.str('building_name');
  String? status() {
    final parts = [if (a['active'] != null) a.flag('active') ? 'Active' : 'Inactive', if (a['verified'] != null && a.flag('verified')) 'Verified'];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  final groups = [
    factGroup('Contact details', [
      ('Username', a.str('username')),
      ('Email', a.str('email') ?? o.str('OwnerEmail')),
      ('Mobile', a.str('mobile') ?? o.str('OwnerMobNo1')),
      ('Second mobile', o.str('OwnerMobNo2')),
      ('WhatsApp', o.str('WhatsAppNumber')),
      ('Alternate contact', o.str('AlternateContact')),
      ('Alternate email', o.str('AlternateEmail')),
      ('Address', o.str('CorrespondenceAddress')),
      ('Account', status()),
    ]),
    factGroup('Your flat', [
      ('Owner', o.str('OwnerName')),
      ('Lot number', o.str('LotNumber')),
      ('Location', unit.isEmpty ? null : unit),
      ('Ownership', o.str('OwnershipType')),
      ('Share', o.str('OwnershipPercentage') == null ? null : '${o.str('OwnershipPercentage')}%'),
      ('Used as', o.str('PropertyUsage')),
      ('Status', o.str('PropertyStatus')),
      ('Possession', o.str('PossessionDateFormatted') ?? o.date('PossessionDate')),
    ]),
    factGroup('Personal', [
      ('Date of birth', o.str('DateOfBirthFormatted') ?? o.date('DateOfBirth')),
      ('Gender', o.str('Gender')),
    ]),
    factGroup('Emergency contact', [
      ('Name', o.str('EmergencyContactName')),
      ('Number', o.str('EmergencyContactNo')),
      ('Relation', o.str('EmergencyRelationship')),
    ]),
    factGroup('Parking and vehicles', [
      ('Parking slot', o.str('ParkingSlot')),
      ('Slots', o.str('ParkingSlotCount')),
      ('Vehicles', o.str('VehicleRegistrationNumbers')),
    ]),
    factGroup('Tenant', [
      ('Name', o.str('TenantName')),
      ('Mobile', o.str('TenantMobNo1')),
      ('Second mobile', o.str('TenantMobNo2')),
    ]),
  ].whereType<FactGroup>().toList();

  return MyProfile(name: name, accountName: a.str('name'), ownerName: o.str('OwnerName'), role: role.isEmpty ? null : role, place: place, photoUrl: d.str('photo_url') ?? o.str('PhotoPathUrl'), groups: groups);
}

const profilePath = '/api/mobile-app/my-profile';
