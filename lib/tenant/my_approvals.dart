import 'package:flutter/foundation.dart';

import 'auth.dart' show SessionContext;
import 'client.dart';
import 'module_data.dart';
import 'permissions.dart' show why;

enum ApprovalAction {
  approve('Approved'),
  reject('Rejected');

  const ApprovalAction(this.status);

  /// What the request's status reads once this is done.
  final String status;
}

/// One request waiting for, or already given, an answer, as the society's server lists it.
class Approval {
  const Approval({required this.id, required this.title, this.category, this.status, this.requested, this.unit, this.facts = const []});
  final String id, title;
  final String? category, status, requested, unit;

  /// The details sheet: what the server says about it, one line each.
  final List<Fact> facts;

  /// Waiting for an answer: no status at all, or one that says so. Approved, rejected, cancelled or closed ones are history.
  bool get pending => status == null || RegExp(r'pend|wait|await|submit|open|new|review').hasMatch(status!.toLowerCase());

  Approval answered(ApprovalAction a) => Approval(id: id, title: title, category: category, status: a.status, requested: requested, unit: unit, facts: [for (final (l, v) in facts) (l, l == 'Status' ? a.status : v)]);
}

class MyApprovals {
  const MyApprovals([this.approvals = const []]);
  static const empty = MyApprovals();
  final List<Approval> approvals;

  bool get isEmpty => approvals.isEmpty;
  List<Approval> get pending => [for (final a in approvals) if (a.pending) a];
  List<Approval> get history => [for (final a in approvals) if (!a.pending) a];
}

// The names the approval rows are read by. The test account has no approval, so these are the server's usual spellings (the
// create call's own: ApprovalCategory, Title), not yet seen on a real row.
const _title = ['Title', 'Subject', 'ApprovalTitle', 'Name'];
const _category = ['ApprovalCategory', 'Category', 'Type'];
const _status = ['Status', 'ApprovalStatus'];
const _details = ['Description', 'Details', 'Remarks', 'Notes'];
const _date = ['CreatedDate', 'CreatedOn', 'RequestDate', 'RequestedOn', 'SubmittedOn', 'Date'];
const _unit = ['LotNumber', 'UnitName', 'BlockName'];

/// The requests in a my-approvals answer. Null-safe: a request needs a title (or a category), everything else may be
/// missing. Throws [FormatException] when the answer says no or is not this shape.
MyApprovals parseMyApprovals(Object? body) {
  final d = answerFields(body);
  final out = <Approval>[];
  for (final r in d.rows('approvals')) {
    final category = r.any(_category), title = r.any(_title) ?? category;
    if (title == null) continue;
    String? requested;
    for (final k in _date) {
      requested ??= r.date(k);
    }
    final status = r.any(_status), unit = r.str('LotNumber') ?? [r.str('BlockName'), r.str('UnitName')].whereType<String>().join('-');
    out.add(Approval(
      id: r.any(['Id', 'ApprovalId']) ?? '$title ${requested ?? ''}',
      title: title,
      category: category == title ? null : category,
      status: status,
      requested: requested,
      unit: unit.isEmpty ? null : unit,
      facts: [
        for (final (l, v) in <(String, String?)>[
          ('Request', title),
          ('Category', category),
          ('Status', status),
          ('Requested', requested),
          ('Unit', unit.isEmpty ? null : unit),
          ('Details', r.any(_details)),
        ])
          if (v != null) (l, v),
        ...r.others([..._title, ..._category, ..._status, ..._details, ..._date, ..._unit]),
      ],
    ));
  }
  return MyApprovals(out);
}

const approvalsPath = '/api/mobile-app/my-approvals';

abstract class ApprovalsRepository extends ModuleRepository<MyApprovals> {
  /// Whether the app can send an answer (approve or reject) to the server yet.
  bool get canAct => true;

  /// Approves or rejects one request ([reason]: what the resident wrote, if anything). Throws when the server refuses or
  /// cannot be reached.
  Future<void> act(ClientConfig c, SessionContext x, String id, ApprovalAction action, {String? reason});
}

// shortcut: the list is the GET /api/mobile-app/my-approvals; the POST /mobileapp/oss/my-approvals of the brief is a create
// call (422: UnitID, ApprovalCategory, Title). The answer call, POST /mobileapp/oss/my-approvals/{id}/action, is not sent:
// its body (the field that says approve or reject, the reason) is in neither the brief nor any answer seen, and it must
// never be tried on real data. TODO(backend): get its body, then send it in [act] and make [canAct] true.
class HttpApprovalsRepository extends ApprovalsRepository {
  HttpApprovalsRepository(this.api);
  final ServerApi api;

  @override
  Future<MyApprovals> fetch(ClientConfig c, SessionContext x) async => parseMyApprovals((await api.dio(c).get<Object?>(approvalsPath)).data);

  @override
  bool get canAct => false;

  @override
  Future<void> act(ClientConfig c, SessionContext x, String id, ApprovalAction action, {String? reason}) async => throw UnsupportedError('the body of the answer call is not known yet');
}

/// The requests, and answering one: once at a time per request, then the list is asked for again.
class ApprovalsController extends LoadController<MyApprovals> {
  ApprovalsController(ApprovalsRepository repo, super.client, super.context)
      : _repo = repo,
        super(what: 'your approvals', fetch: repo.fetch, ready: () => repo.ready, demo: () => MyApprovals.empty);
  final ApprovalsRepository _repo;
  final _acting = <String>{};

  bool get canAct => _repo.canAct;

  /// True once the server took the answer (the list shows it so at once, and is then loaded again); false when it
  /// refused, could not be reached, or this request is already being answered.
  Future<bool> act(Approval a, ApprovalAction action, {String? reason}) async {
    final c = client, x = context;
    if (c == null || x == null || !_repo.canAct || !_acting.add(a.id)) return false;
    notifyListeners();
    final era = this.era;
    try {
      await _repo.act(c, x, a.id, action, reason: reason);
      if (era != this.era) return true;
      final d = data;
      if (d != null) data = MyApprovals([for (final o in d.approvals) o.id == a.id ? o.answered(action) : o]);
    } catch (e) {
      debugPrint('Approval not answered: ${why(e)}');
      return false;
    } finally {
      _acting.remove(a.id);
      notifyListeners();
    }
    await load(refresh: true);
    return true;
  }
}
