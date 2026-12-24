import 'package:flutter/painting.dart';

/// The colours of status and priority pills. They mean the same in every society: pending and medium amber, open
/// blue, in progress purple, resolved, closed and low green, high and urgent red. They do not follow the brand.
enum Tone { green, amber, blue, purple, red }

/// A pill's fill and its text. Light: a soft solid fill with a dark ink. Dark: the ink's own colour, faint, over the
/// card. Each reads at 4.5:1 on the page and on glass (tested against every brand's page colours).
({Color fill, Color ink}) toneColors(Tone t, {required bool dark}) {
  final (light, bright) = switch (t) {
    Tone.green => (const Color(0xFF17623A), const Color(0xFF7EDCA0)),
    Tone.amber => (const Color(0xFF7D4A00), const Color(0xFFF8C466)),
    Tone.blue => (const Color(0xFF1B4C9A), const Color(0xFF9DC5FF)),
    Tone.purple => (const Color(0xFF5530A8), const Color(0xFFC9B5FF)),
    Tone.red => (const Color(0xFF9E2127), const Color(0xFFFF9A9E)),
  };
  return dark ? (fill: bright.withValues(alpha: .18), ink: bright) : (fill: Color.alphaBlend(light.withValues(alpha: .13), const Color(0xFFFFFFFF)), ink: light);
}
