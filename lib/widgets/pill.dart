import 'package:material_ui/material_ui.dart';

import '../core/styles.dart';
import '../theme/tokens.dart';
import '../theme/tones.dart';
import 'box.dart';

/// A small label in one of the fixed meaning colours ([Tone]), with an optional dot.
class TonePill extends StatelessWidget {
  const TonePill(this.label, this.tone, {super.key, this.dot = false});
  final String label;
  final Tone tone;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final (:fill, :ink) = toneColors(tone, dark: c.dark);
    return CssBox(
      radius: 20,
      color: fill,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (dot) ...[Container(width: 7, height: 7, decoration: BoxDecoration(color: ink, shape: BoxShape.circle)), const SizedBox(width: 6)],
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.sub(ink, w: w700))),
      ]),
    );
  }
}
