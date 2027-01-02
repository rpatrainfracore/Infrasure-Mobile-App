import 'dart:async';

import 'package:community_app/app/routes.dart';
import 'package:community_app/tenant/module_data.dart';
import 'package:community_app/tenant/my_profile.dart';
import 'package:community_app/tenant/store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';
import 'module_harness.dart';
import 'nav.dart';
import 'tracking.dart';

/// The answer's shape as the society's server sends it (checked on the real server): most of the owner record is null.
Map<String, Object?> sample({Map<String, Object?> account = const {}, Map<String, Object?> owner = const {}, Object? photo}) => {
      'status': true,
      'message': 'Fetched',
      'data': {
        'context': {'building_id': '1003', 'building_name': 'Test Tower', 'financial_year_id': 12, 'financial_year_label': '2026-27'},
        'account': {'name': 'Pat Resident', 'username': 'pat', 'email': 'pat@example.test', 'mobile': 9876543210, 'role': 'Owner', 'active': true, 'verified': true, ...account},
        'photo_url': photo,
        'owner': {
          'OwnerID': 1,
          'LotNumber': 'A-101',
          'OwnerName': 'Patricia Resident',
          'ResidenceType': 'Owner',
          'OwnerMobNo1': '9876500000',
          'OwnerMobNo2': null,
          'PossessionDate': '2020-01-15',
          'PossessionDateFormatted': '15 Jan 2020',
          'OwnershipType': 'Individual',
          'OwnershipPercentage': null,
          'PropertyUsage': 'Residential',
          'PropertyStatus': 'Active',
          'BuildingName': 'Test Tower',
          'BlockName': 'A',
          'FloorName': '1',
          'UnitName': '101',
          'TenantName': null,
          'IDType': null,
          'IDNumber': '123456789',
          'GSTNumber': 'GST-SECRET',
          'ParkingSlot': null,
          ...owner,
        },
      },
    };

void main() {
  setUpAll(loadAppFont);

  group('parsing', () {
    test('the server\'s answer: the hero, and only the groups and facts it has', () {
      final p = parseMyProfile(sample());
      expect((p.name, p.accountName, p.ownerName, p.role, p.place, p.photoUrl), ('Pat Resident', 'Pat Resident', 'Patricia Resident', 'Owner · A-101', 'Test Tower', null));
      expect([for (final g in p.groups) g.title], ['Contact details', 'Your flat']);
      final contact = {for (final (l, v) in p.groups.first.facts) l: v};
      expect(contact, {'Username': 'pat', 'Email': 'pat@example.test', 'Mobile': '9876543210', 'Account': 'Active · Verified'}); // the mobile came as a number
      final flat = {for (final (l, v) in p.groups[1].facts) l: v};
      expect(flat, {'Owner': 'Patricia Resident', 'Lot number': 'A-101', 'Location': 'A · Floor 1 · Unit 101', 'Ownership': 'Individual', 'Used as': 'Residential', 'Status': 'Active', 'Possession': '15 Jan 2020'});
      expect(p.household, isEmpty);
    });

    test('ID numbers, GST and the like are never shown', () {
      final all = [for (final g in parseMyProfile(sample()).groups) for (final (_, v) in g.facts) v].join('|');
      expect(all, isNot(contains('123456789')));
      expect(all, isNot(contains('GST-SECRET')));
    });

    test('more of the owner record fills more groups: emergency contact, vehicles, tenant, personal', () {
      final p = parseMyProfile(sample(owner: {
        'EmergencyContactName': 'Em Contact',
        'EmergencyContactNo': '9000000000',
        'EmergencyRelationship': 'Sibling',
        'ParkingSlot': 'P-12',
        'ParkingSlotCount': 1,
        'VehicleRegistrationNumbers': 'XX-00-AA-0000',
        'TenantName': 'Ten Ant',
        'TenantMobNo1': '9111111111',
        'DateOfBirthFormatted': '01 Feb 1990',
        'Gender': 'Female',
        'OwnershipPercentage': 50,
      }));
      expect([for (final g in p.groups) g.title], ['Contact details', 'Your flat', 'Personal', 'Emergency contact', 'Parking and vehicles', 'Tenant']);
      expect({for (final (l, v) in p.groups[1].facts) l: v}['Share'], '50%');
      expect({for (final (l, v) in p.groups[4].facts) l: v}, {'Parking slot': 'P-12', 'Slots': '1', 'Vehicles': 'XX-00-AA-0000'});
    });

    test('the name falls back to the owner record, the photo to the owner\'s file; nothing at all is empty', () {
      final p = parseMyProfile(sample(account: {'name': null}, owner: {'PhotoPathUrl': 'https://x.test/p.jpg'}));
      expect((p.name, p.accountName, p.photoUrl), ('Patricia Resident', null, 'https://x.test/p.jpg')); // the greeting then keeps the sign-in's name
      expect(parseMyProfile({'status': true, 'data': {'account': {}, 'owner': {}}}).isEmpty, isTrue);
      expect(parseMyProfile({'status': true, 'data': {}}).isEmpty, isTrue);
      expect(MyProfile.empty.isEmpty, isTrue);
    });

    test('an answer that is no good throws', () {
      for (final bad in [null, 'nope', {'status': false, 'data': {}}, {'status': true}]) {
        expect(() => parseMyProfile(bad), throwsA(anything), reason: '$bad');
      }
    });
  });

  test('the server: GET /api/mobile-app/my-profile as the resident', () async {
    final store = ClientStore(MemoryStore());
    await store.saveSession(c1004, testSession());
    final http = FakeHttp((o) async => jsonResponse(200, sample()));
    final repo = HttpModuleRepository(ServerApi(store, refresh: (c, s) async => s, adapter: http), profilePath, parseMyProfile);
    expect((await repo.fetch(c1004, testContext())).name, 'Pat Resident');
    final o = http.seen.single;
    expect((o.method, o.path, o.headers['Authorization']), ('GET', '/api/mobile-app/my-profile', 'Bearer $userToken'));
    expect(o.queryParameters, {'building_id': '1003', 'financial_year_id': '12'});
  });

  group('the screen', () {
    testWidgets('Profile shows the server\'s details, not the login\'s: name, pill, building, the society, the groups', (tester) async {
      final r = FakeRepo(() => parseMyProfile(sample()));
      final s = makeState(profile: r);
      await pumpApp(tester, s);
      await goTo(tester, Paths.profile);
      await settle(tester);
      expect(where(tester), Paths.profile);
      for (final x in ['Pat Resident', 'Owner · A-101', 'Test Tower', 'Contact details', 'pat@example.test', '9876543210', 'Active · Verified', 'Your flat', 'A · Floor 1 · Unit 101', '15 Jan 2020']) {
        expect(find.textContaining(x), findsWidgets, reason: x);
      }
      expect(t('Household'), findsNothing); // the server sends none: nothing made up
      expect(find.text('Aditi Rao'), findsNothing);
      expect(r.asked, 1);
      await closeApp(tester);
    });

    testWidgets('a photo that cannot be shown leaves the initial; an error offers Retry; no details: "No profile details yet"', (tester) async {
      final r = FakeRepo(() => parseMyProfile(sample(photo: 'https://x.test/p.jpg')));
      await pumpApp(tester, makeState(profile: r));
      await goTo(tester, Paths.profile);
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(t('P'), findsOneWidget);
      await closeApp(tester);

      final bad = FakeRepo(() => parseMyProfile(sample()))..failWith = StateError('down');
      await pumpApp(tester, makeState(profile: bad));
      await goTo(tester, Paths.profile);
      await settle(tester);
      expect(t('We couldn’t load your profile'), findsOneWidget);
      bad.failWith = null;
      await tester.tap(t('Retry'));
      await settle(tester);
      expect(find.textContaining('Pat Resident'), findsWidgets);
      await closeApp(tester);

      await pumpApp(tester, makeState(profile: FakeRepo(() => MyProfile.empty)));
      await goTo(tester, Paths.profile);
      await settle(tester);
      expect(t('No profile details yet'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('while it loads: a skeleton, no details; the first answer fills it', (tester) async {
      final r = FakeRepo(() => parseMyProfile(sample()))..gate = Completer<void>();
      await pumpApp(tester, makeState(profile: r));
      await goTo(tester, Paths.profile);
      await settle(tester);
      expect(find.textContaining('Pat Resident'), findsNothing);
      r.gate!.complete();
      await settle(tester);
      expect(find.textContaining('Pat Resident'), findsWidgets);
      await closeApp(tester);
    });
  });
}
