import 'package:flutter/widgets.dart';

const w500 = FontWeight.w500;
const w600 = FontWeight.w600;
const w700 = FontWeight.w700;
const w800 = FontWeight.w800;

/// The tightest letter-spacing any text may have, as a fraction of its size (em). Beyond this the words run together:
/// a real font's space is only about .27em wide. [ts] and [Txt] assert it; a test checks every rendered text.
const minTracking = -.04;

/// Text style with CSS-like letter-spacing in **em** (`ls: -.02` is 2% of the size, not 0.02px: it is multiplied by
/// [size]); used for the avatar letters outside the type scale.
TextStyle ts(double size, {FontWeight w = FontWeight.w400, Color? c, double ls = -.011, double? h}) {
  assert(ls >= minTracking, 'ts(ls: $ls) is in em and below $minTracking: words would run together. Use Txt for px.');
  return TextStyle(fontSize: size, fontWeight: w, color: c, letterSpacing: ls * size, height: h, leadingDistribution: TextLeadingDistribution.even);
}

/// The app's type scale (Plus Jakarta Sans, the theme font). Every screen takes its text from these roles.
/// Letter-spacing here is in logical px.
abstract final class Txt {
  /// Page titles and names.
  static TextStyle display(Color c) => _r(30, w800, c, -.6);

  /// Money: tabular figures so amounts line up.
  static TextStyle amount(Color c) => _r(36, w800, c, -.8).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  /// Section headings.
  static TextStyle title(Color c) => _r(17, w700, c, -.2);

  /// Body copy; w700 for list-item titles and values.
  static TextStyle body(Color c, {FontWeight w = w500}) => _r(15, w, c, 0, h: 1.45);

  /// Secondary lines, hints, small labels.
  static TextStyle sub(Color c, {FontWeight w = w500}) => _r(13.5, w, c, 0);

  /// Eyebrows: show the text with toUpperCase().
  static TextStyle eyebrow(Color c) => _r(11.5, w700, c, 1.2);

  static TextStyle button(Color c) => _r(15.5, w700, c, 0);

  /// A quote (Daily Thought): large, semibold, open lines.
  static TextStyle quote(Color c) => _r(21, w600, c, -.1, h: 1.4);

  /// Letter-spacing here is in px; [_r] refuses a value that squeezes the words together.
  static TextStyle _r(double size, FontWeight w, Color c, double ls, {double? h}) {
    assert(ls / size >= minTracking, 'letterSpacing $ls on size $size is tighter than $minTracking em');
    return TextStyle(fontSize: size, fontWeight: w, color: c, letterSpacing: ls, height: h, leadingDistribution: TextLeadingDistribution.even);
  }
}

/// Glues the last two words with a no-break space, so wrapped text never ends on one lone word.
String noOrphan(String s) {
  final i = s.lastIndexOf(' ');
  return i < 0 ? s : '${s.substring(0, i)}\u00A0${s.substring(i + 1)}';
}

/// `.page{padding:22px 20px 132px}`
const pagePad = EdgeInsets.fromLTRB(20, 22, 20, 132);

/// `.auth{padding:28px 24px}`
const authPad = EdgeInsets.symmetric(horizontal: 24, vertical: 28);
