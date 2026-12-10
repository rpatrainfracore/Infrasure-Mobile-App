import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/icons.dart';
import '../theme/tokens.dart';

/// A named Phosphor icon (see `appIcons`), coloured with the surrounding text colour by default.
class AppIcon extends StatelessWidget {
  const AppIcon(this.name, {super.key, this.size = 22, this.color});

  final String name;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      Icon(appIcons[name], size: size, color: color ?? DefaultTextStyle.of(context).style.color ?? context.tokens.ink);
}

/// A full-colour inline SVG (SSO brand marks).
class RawSvg extends StatelessWidget {
  const RawSvg(this.svg, {super.key, this.size = 20});
  final String svg;
  final double size;
  @override
  Widget build(BuildContext context) => SvgPicture.string(svg, width: size, height: size);
}
