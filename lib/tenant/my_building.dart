import 'package:dio/dio.dart';

import '../core/network/client_api_client.dart';
import 'auth.dart';
import 'client.dart';
import 'module_data.dart';
import 'store.dart';

/// A flat or shop: its name (number) and whether it is the resident's own.
class BuildingUnit {
  const BuildingUnit({required this.id, required this.name, this.mine = false});
  final String id, name;
  final bool mine;
}

class BuildingFloor {
  const BuildingFloor({required this.id, required this.name, this.units = const []});
  final String id, name;
  final List<BuildingUnit> units;
}

/// A wing / block, with its floors. The counts are the server's own, or counted from the floors when it sent none.
class BuildingBlock {
  const BuildingBlock({required this.id, required this.name, this.description, this.floorCount = 0, this.unitCount = 0, this.myUnitCount = 0, this.floors = const []});
  final String id, name;
  final String? description;
  final int floorCount, unitCount, myUnitCount;
  final List<BuildingFloor> floors;
}

/// One line of the building's details: a label and its value, already as text (a date reads "24 Dec 2026").
typedef BuildingFact = (String label, String value);

/// A titled group of [BuildingFact]s (only the facts the server has are in it, and only groups with any are kept).
class BuildingFactGroup {
  const BuildingFactGroup(this.title, this.facts);
  final String title;
  final List<BuildingFact> facts;
}

/// The building the resident lives in, as the society's server describes it.
class MyBuilding {
  const MyBuilding({
    this.name,
    this.number,
    this.address,
    this.state,
    this.lotsTotal,
    this.lotsActive,
    this.blockCount,
    this.floorCount,
    this.unitCount,
    this.myUnitCount,
    this.groups = const [],
    this.blocks = const [],
  });

  /// Nothing known (a demo server's session has no building to ask).
  static const empty = MyBuilding();

  final String? name, number, address, state;
  final int? lotsTotal, lotsActive, blockCount, floorCount, unitCount, myUnitCount;
  final List<BuildingFactGroup> groups;
  final List<BuildingBlock> blocks;

  /// Nothing at all to show.
  bool get isEmpty => name == null && number == null && address == null && state == null && lotsTotal == null && lotsActive == null && blocks.isEmpty && groups.isEmpty && (unitCount ?? 0) == 0;

  /// The resident's own units: block, floor and unit name.
  List<(String block, String floor, String unit)> get mine => [
        for (final b in blocks)
          for (final f in b.floors)
            for (final u in f.units)
              if (u.mine) (b.name, f.name, u.name),
      ];
}

BuildingFactGroup? _group(String title, List<(String, String?)> rows) {
  final facts = <BuildingFact>[for (final (l, v) in rows) if (v != null) (l, v)];
  return facts.isEmpty ? null : BuildingFactGroup(title, facts);
}

/// The building the server describes. Null-safe: every field may be missing, null, text or a number. Throws
/// [FormatException] when the answer says no, has no `data`, or is not JSON.
// The server sends 0 for lots a society never filled in (while it lists 82 units): that is not a count to show.
int? _set(int? n) => n != null && n > 0 ? n : null;

MyBuilding parseMyBuilding(Object? body) {
  final d = answerFields(body);
  final b = d.map('building') ?? Fields(const {});
  final ctx = d.map('context') ?? Fields(const {});
  final s = d.map('summary');

  final blocks = <BuildingBlock>[
    for (final x in d.rows('blocks'))
      () {
        final floors = [
          for (final f in x.rows('floors'))
            BuildingFloor(
              id: f.str('id') ?? '',
              name: f.str('name') ?? '',
              units: [for (final u in f.rows('units')) BuildingUnit(id: u.str('id') ?? '', name: u.str('name') ?? '', mine: u.flag('mine'))],
            ),
        ];
        final units = floors.fold(0, (n, f) => n + f.units.length), mine = floors.fold(0, (n, f) => n + f.units.where((u) => u.mine).length);
        return BuildingBlock(
          id: x.str('BlockID') ?? '',
          name: x.str('BlockName') ?? '',
          description: x.str('ShortDescription'),
          floorCount: x.integer('floor_count') ?? floors.length,
          unitCount: x.integer('unit_count') ?? units,
          myUnitCount: x.integer('my_unit_count') ?? mine,
          floors: floors,
        );
      }(),
  ];

  final address = [for (final k in ['Location1', 'Location2', 'Location3']) b.str(k)].whereType<String>().join(', ');
  final post = b.str('LocationPostCode');
  final state = b.str('State');
  final line = [if (address.isNotEmpty) address, ?state, ?post].join(' · ');

  // shortcut: bank, tax and valuation fields the server also sends are not shown; add a group here if a society wants them.
  final groups = [
    _group('Meetings', [
      ('Last AGM', b.date('LastAGM')),
      ('Next AGM', b.date('NextAGM')),
      ('AGM time', b.str('NextAGMTimeAndState')),
      ('AGM venue', b.str('AGMAddress')),
      ('Last committee meeting', b.date('LastCommitteeMeetingDate')),
      ('Next committee meeting', b.date('NextCommitteeMeetingDate')),
      ('Committee meeting time', b.str('nextCommitteeMeetingTime')),
      ('Committee meeting venue', b.str('committeeMeetingAddress')),
    ]),
    _group('Management', [
      ('Account manager', b.str('AccountManager')),
      ('Assistant account manager', b.str('AssistantAccountManager')),
      ('Finance manager', b.str('FinanceManager')),
    ]),
    _group('Audit', [
      ('Auditor', b.str('Auditor')),
      ('Last audit', b.date('LastAuditDate')),
    ]),
    _group('Plan', [
      ('Plan number', b.str('PlanNumber')),
      ('CTS number', b.str('CtsNumber')),
    ]),
  ].whereType<BuildingFactGroup>().toList();

  final floors = blocks.fold(0, (n, x) => n + x.floorCount), units = blocks.fold(0, (n, x) => n + x.unitCount), mine = blocks.fold(0, (n, x) => n + x.myUnitCount);
  return MyBuilding(
    name: b.str('BuildingName') ?? ctx.str('building_name'),
    number: b.str('BuildingNumber'),
    address: line.isEmpty ? null : line,
    state: state,
    lotsTotal: _set(b.integer('LotsTotal')),
    lotsActive: _set(b.integer('LotsActive')),
    blockCount: s?.integer('blocks') ?? (blocks.isEmpty ? null : blocks.length),
    floorCount: s?.integer('floors') ?? (blocks.isEmpty ? null : floors),
    unitCount: s?.integer('units') ?? (blocks.isEmpty ? null : units),
    myUnitCount: s?.integer('my_units') ?? (blocks.isEmpty ? null : mine),
    groups: groups,
    blocks: blocks,
  );
}

abstract class MyBuildingRepository {
  /// False while the server's path is not agreed (see [apiReady]): the screen says "almost ready", nothing is asked.
  bool get ready => true;

  Future<MyBuilding> fetch(ClientConfig c, SessionContext x);
}

/// The society's own server ([ServerApi]). Checked on the real server: it answers 200 with or without the building and year.
class HttpMyBuildingRepository implements MyBuildingRepository {
  HttpMyBuildingRepository(ClientStore store, {required Future<Session> Function(ClientConfig c, Session s) refresh, HttpClientAdapter? adapter}) : _api = ServerApi(store, refresh: refresh, adapter: adapter);
  final ServerApi _api;

  static const path = '/api/mobile-app/my-building';

  @override
  bool get ready => apiReady(path);

  @override
  Future<MyBuilding> fetch(ClientConfig c, SessionContext x) async => parseMyBuilding((await _api.dio(c).get<Object?>(path)).data);
}

/// The resident's building (see [LoadController]); loads when its screen opens.
class MyBuildingController extends LoadController<MyBuilding> {
  MyBuildingController(MyBuildingRepository repo, super.client, super.context)
      : super( what: 'your building', fetch: repo.fetch, ready: () => repo.ready, demo: () => MyBuilding.empty);

  MyBuilding? get building => data;
}
