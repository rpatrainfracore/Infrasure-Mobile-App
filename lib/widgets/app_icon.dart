import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/icons.dart';

/// `<svg class="i"><use href="#i-NAME"/></svg>`: 24x24 viewBox, stroke-only,
/// coloured with `currentColor` (the surrounding text colour by default).
class AppIcon extends StatelessWidget {
  const AppIcon(this.name, {super.key, this.size = 22, this.color, this.stroke = 1.7});

  final String name;
  final double size;
  final Color? color;
  final double stroke;

  static final _cache = <String, String>{};

  @override
  Widget build(BuildContext context) {
    final col = color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF000000);
    if (col.a == 0) return SizedBox.square(dimension: size);
    final svg = _cache.putIfAbsent(
      '$name/$stroke',
      () => '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#000" '
          'stroke-width="$stroke" stroke-linecap="round" stroke-linejoin="round">${iconPaths[name]}</svg>',
    );
    return SvgPicture.string(
      svg,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(col, BlendMode.srcIn),
    );
  }
}

/// A full-colour inline SVG (SSO brand marks).
class RawSvg extends StatelessWidget {
  const RawSvg(this.svg, {super.key, this.size = 20});
  final String svg;
  final double size;
  @override
  Widget build(BuildContext context) => SvgPicture.string(svg, width: size, height: size);
}
