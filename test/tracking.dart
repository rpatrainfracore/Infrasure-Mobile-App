import 'package:community_app/core/styles.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The rendered texts whose words would run together: letter-spacing tighter than [minTracking] of their size, or a
/// negative word-spacing. Empty when every text on screen is fine.
List<String> squeezedTexts(WidgetTester tester) {
  final bad = <String>[];
  void visit(InlineSpan span, double? size) {
    if (span is! TextSpan) return;
    final st = span.style, sz = st?.fontSize ?? size;
    final ls = st?.letterSpacing, ws = st?.wordSpacing;
    if (sz != null && ls != null && ls / sz < minTracking - 1e-9) bad.add('"${span.toPlainText()}": letterSpacing $ls at size $sz');
    if (ws != null && ws < 0) bad.add('"${span.toPlainText()}": wordSpacing $ws');
    for (final c in span.children ?? const <InlineSpan>[]) {
      visit(c, sz);
    }
  }

  for (final r in tester.widgetList<RichText>(find.byType(RichText, skipOffstage: false))) {
    visit(r.text, null);
  }
  return bad;
}
