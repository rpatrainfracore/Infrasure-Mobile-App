import 'module_data.dart';

/// One committee member, as the society's server lists them.
class CommitteeMember {
  const CommitteeMember({required this.id, required this.name, this.designation, this.active = true, this.unit, this.mobile, this.email, this.since, this.left, this.rank = const (0, 0)});
  final String id, name;
  final String? designation, unit, mobile, email;
  final bool active;

  /// When they joined and, for a former member, left.
  final DateTime? since, left;

  /// (hierarchy level, display order): the chairman first.
  final (int, int) rank;

  /// What a dialer takes: digits, and a leading +.
  String? get dial {
    final d = mobile?.replaceAll(RegExp(r'[^0-9+]'), '');
    return d == null || d.replaceAll('+', '').isEmpty ? null : d;
  }
}

class Committee {
  const Committee(this.members);
  static const empty = Committee([]);
  final List<CommitteeMember> members;

  bool get isEmpty => members.isEmpty;
  List<CommitteeMember> get current => [for (final m in members) if (m.active) m];
  List<CommitteeMember> get former => [for (final m in members) if (!m.active) m];
}

/// The committee the server lists. Null-safe: a member needs a name, everything else may be missing. Current members come
/// first, then former ones, each by the server's own order. Throws [FormatException] for an answer that is no good.
Committee parseCommittee(Object? body) {
  final d = answerFields(body);
  final out = <CommitteeMember>[];
  for (final r in d.rows('members')) {
    final name = r.any(['Name', 'MemberName', 'FullName']);
    if (name == null) continue;
    final status = r.str('MemberStatus')?.toLowerCase();
    final left = r.when('ResignationDate');
    final unit = r.str('LotNumber') ?? [r.str('BlockName'), r.str('UnitName')].whereType<String>().join('-');
    out.add(CommitteeMember(
      id: r.str('Id') ?? name,
      name: name,
      designation: r.str('Designation'),
      active: status == null ? left == null : status == 'active',
      unit: unit.isEmpty ? null : unit,
      mobile: r.str('Mobile'),
      email: r.str('EmailId') ?? r.str('Email'),
      since: r.when('AppointmentDate'),
      left: left,
      rank: (r.integer('HierarchyLevel') ?? 999, r.integer('DisplayOrder') ?? 999),
    ));
  }
  final first = [...out]; // List.sort is not stable: ties keep the server's order by this
  int byRank(CommitteeMember a, CommitteeMember b) {
    if (a.active != b.active) return a.active ? -1 : 1;
    final c = a.rank.$1 != b.rank.$1 ? a.rank.$1.compareTo(b.rank.$1) : a.rank.$2.compareTo(b.rank.$2);
    return c != 0 ? c : first.indexOf(a).compareTo(first.indexOf(b));
  }

  return Committee(out..sort(byRank));
}

const committeePath = '/api/mobile-app/my-committee';
