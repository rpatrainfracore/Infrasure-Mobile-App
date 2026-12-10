import 'package:flutter/widgets.dart';

const w500 = FontWeight.w500;
const w600 = FontWeight.w600;
const w700 = FontWeight.w700;
const w800 = FontWeight.w800;

/// Text style with CSS-like letter-spacing in em; used for the avatar letters outside the type scale.
TextStyle ts(double size, {FontWeight w = FontWeight.w400, Color? c, double ls = -.011, double? h}) =>
    TextStyle(fontSize: size, fontWeight: w, color: c, letterSpacing: ls * size, height: h, leadingDistribution: TextLeadingDistribution.even);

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

  static TextStyle _r(double size, FontWeight w, Color c, double ls, {double? h}) =>
      TextStyle(fontSize: size, fontWeight: w, color: c, letterSpacing: ls, height: h, leadingDistribution: TextLeadingDistribution.even);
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
