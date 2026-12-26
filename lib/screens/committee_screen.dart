import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/styles.dart';
import '../tenant/helpdesk.dart' show ticketDate;
import '../tenant/my_committee.dart';
import '../tenant/permissions.dart';
import '../theme/tokens.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/pill.dart';
import '../theme/tones.dart';
import 'module_page.dart';

/// "My Committee": the society's committee members as its server lists them: who, in what post, and a button to call or
/// e-mail them where the server has a number or an address. Former members follow the current ones.
class CommitteeScreen extends StatelessWidget {
  const CommitteeScreen({super.key});

  @override
  Widget build(BuildContext context) => LoadedPage<Committee>(
        module: AppModule.myCommittee,
        controller: (s) => s.committee,
        isEmpty: (d) => d.isEmpty,
        emptyTitle: 'No committee yet',
        emptySub: 'Your society hasn’t listed its committee. Pull down to check again.',
        soonSub: 'You’ll see your committee members here soon.',
        content: (context, d) => [
          if (d.current.isNotEmpty) ...[
            const H3('Members'),
            for (final m in d.current) Padding(padding: const EdgeInsets.only(bottom: 12), child: _MemberCard(m)),
          ],
          if (d.former.isNotEmpty) ...[
            const H3('Former members'),
            for (final m in d.former) Padding(padding: const EdgeInsets.only(bottom: 12), child: _MemberCard(m)),
          ],
        ],
      );
}

class _MemberCard extends StatelessWidget {
  const _MemberCard(this.m);
  final CommitteeMember m;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens, s = AppScope.of(context);
    final line = [?m.designation, ?m.unit].join(' · ');
    final dates = m.active ? (m.since == null ? null : 'Since ${ticketDate(m.since!)}') : (m.left == null ? null : 'Left ${ticketDate(m.left!)}');

    Future<void> open(Uri u, String what) async {
      if (!await s.openLink(u)) s.toast('Couldn’t open $what');
    }

    return Glass(
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        Orb(child: Text(m.name[0].toUpperCase(), style: ts(16, w: w700, c: c.ink))),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.name, style: Txt.body(c.ink, w: w700)),
            if (line.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(line, style: Txt.sub(c.sub))),
            if (dates != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(dates, style: Txt.sub(c.muted))),
            if (!m.active) const Padding(padding: EdgeInsets.only(top: 6), child: Align(alignment: Alignment.centerLeft, child: TonePill('Resigned', Tone.amber))),
          ]),
        ),
        if (m.active && m.dial != null) ...[
          const SizedBox(width: 8),
          GlassIconButton('phone', label: 'Call ${m.name}', size: 44, onTap: () => open(Uri(scheme: 'tel', path: m.dial), 'the dialer')),
        ],
        if (m.active && m.email != null) ...[
          const SizedBox(width: 8),
          GlassIconButton('mail', label: 'E-mail ${m.name}', size: 44, onTap: () => open(Uri(scheme: 'mailto', path: m.email), 'your mail app')),
        ],
      ]),
    );
  }
}
