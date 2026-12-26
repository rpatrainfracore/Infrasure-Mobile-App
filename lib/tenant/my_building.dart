import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/network/client_api_client.dart';
import 'auth.dart';
import 'client.dart';
import 'helpdesk.dart' show ticketDate;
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

// The society's server names its fields in mixed styles (BuildingName, committeeMeetingAddress, building_id), so a field
// is looked up by its name in lower case without underscores.
class _Fields {
  _Fields(Map<Object?, Object?> m) : _m = {for (final e in m.entries) _n('${e.key}'): e.value};
  final Map<String, Object?> _m;
  static String _n(String k) => k.toLowerCase().replaceAll('_', '');
  Object? operator [](String k) => _m[_n(k)];

  String? str(String k) {
    final v = this[k];
    if (v == null || v is Map || v is List) return null;
    final s = '$v'.trim();
    return s.isEmpty ? null : s;
  }

  int? integer(String k) {
    final v = this[k];
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim()) ?? double.tryParse(v.trim())?.toInt();
    return null;
  }

  bool flag(String k) {
    final v = this[k];
    if (v is bool) return v;
    return const {'1', 'true', 'yes', 'y'}.contains('$v'.trim().toLowerCase());
  }

  /// A date as "24 Dec 2026"; text that is not a date as it is.
  String? date(String k) {
    final s = str(k);
    if (s == null) return null;
    final d = DateTime.tryParse(s);
    return d == null ? s : ticketDate(d);
  }

  List<_Fields> rows(String k) {
    final v = this[k];
    return v is List ? [for (final x in v) if (x is Map) _Fields(x)] : const [];
  }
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
  final j = body is String ? jsonDecode(body) : body;
  if (j is! Map || j['status'] == false || j['data'] is! Map) throw const FormatException('not the expected answer');
  final d = _Fields(j['data'] as Map);
  final b = d['building'] is Map ? _Fields(d['building'] as Map) : _Fields(const {});
  final ctx = d['context'] is Map ? _Fields(d['context'] as Map) : _Fields(const {});
  final s = d['summary'] is Map ? _Fields(d['summary'] as Map) : null;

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

/// The society's own server, as the signed-in resident ([ClientApiClient]: their user token, never the app's mobile
/// token; the building and the financial year are added as query parameters). Checked on the real server: it answers 200
/// with or without them.
class HttpMyBuildingRepository implements MyBuildingRepository {
  HttpMyBuildingRepository(this.store, {required this.refresh, this.adapter});
  final ClientStore store;
  final HttpClientAdapter? adapter;
  final Future<Session> Function(ClientConfig c, Session s) refresh;
  final _apis = <String, ClientApiClient>{};

  static const path = '/api/mobile-app/my-building';

  @override
  bool get ready => apiReady(path);

  @override
  Future<MyBuilding> fetch(ClientConfig c, SessionContext x) async {
    final dio = _apis.putIfAbsent('${c.clientId} ${c.baseUrl}', () => ClientApiClient(c, store, adapter: adapter, refresh: (s) => refresh(c, s))).dio;
    return parseMyBuilding((await dio.get<Object?>(path)).data);
  }
}

/// The resident's building. It belongs to one society, building and year: a change of any of them (or signing out) drops
/// what is held. Loads when its screen opens.
class MyBuildingController extends ChangeNotifier {
  MyBuildingController(this.repo, this._client, this._context);
  final MyBuildingRepository repo;
  final ClientConfig? Function() _client;
  final SessionContext? Function() _context;

  /// Null until the first load.
  MyBuilding? building;
  bool loading = false, _opened = false;
  String? err;

  int _era = 0;
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// The server's building is not there yet: "almost ready", no calls. (A demo server's session has no server to ask.)
  bool get soon => !repo.ready && _context() != null;

  /// Signed out or another society, building or year: nothing is kept.
  void reset() {
    _era++;
    building = null;
    err = null;
    loading = false;
    notifyListeners();
  }

  /// The context changed: what was held is dropped, and loaded again if the screen had been opened.
  void reload() {
    reset();
    if (_opened) load().ignore();
  }

  Future<void> load({bool refresh = false}) async {
    _opened = true;
    final c = _client(), x = _context();
    if (c == null || soon || loading || (building != null && !refresh)) return;
    if (x == null) {
      building = MyBuilding.empty;
      notifyListeners();
      return;
    }
    final era = _era;
    loading = true;
    err = null;
    notifyListeners();
    try {
      final b = await repo.fetch(c, x);
      if (era == _era) building = b;
    } catch (e) {
      debugPrint('Building not loaded: ${e is DioException ? (e.response?.statusCode ?? e.type.name) : e.runtimeType}');
      if (era == _era) err = 'We couldn’t load your building';
    } finally {
      if (era == _era) {
        loading = false;
        notifyListeners();
      }
    }
  }
}
