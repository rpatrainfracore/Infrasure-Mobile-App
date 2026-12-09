import 'package:flutter/widgets.dart';

const w500 = FontWeight.w500;
const w600 = FontWeight.w600;
const w650 = FontWeight(650);
const w700 = FontWeight.w700;

/// Text style with CSS-like letter-spacing in em. Body text uses -.011em;
/// form controls (button/input) reset to `normal`, pass `ls: 0` for those.
TextStyle ts(double size, {FontWeight w = FontWeight.w400, Color? c, double ls = -.011, double? h}) =>
    TextStyle(fontSize: size, fontWeight: w, color: c, letterSpacing: ls * size, height: h, leadingDistribution: TextLeadingDistribution.even);

/// `.page{padding:22px 20px 132px}`
const pagePad = EdgeInsets.fromLTRB(20, 22, 20, 132);

/// `.auth{padding:28px 24px}`
const authPad = EdgeInsets.symmetric(horizontal: 24, vertical: 28);
