import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../core/css.dart';
import '../core/styles.dart';
import '../theme/brand.dart';
import 'app_icon.dart';
import 'box.dart';
import 'pressable.dart';

/// `.ico`: neutral glass circle with an ink icon.
class Ico extends StatelessWidget {
  const Ico(this.icon, {super.key, this.size = 46, this.color, this.tint});
  final String icon;
  final double size;
  final Color? color;

  /// A wash over the glass circle (a chosen item's).
  final Color? tint;

  @override
  Widget build(BuildContext context) => Orb(size: size, tint: tint, child: AppIcon(icon, color: color ?? context.tokens.ink));
}

/// Neutral glass circle behind icons and avatar letters: the cards' glass with no tint.
class Orb extends StatelessWidget {
  const Orb({super.key, this.size = 46, this.tint, required this.child});
  final double size;
  final Color? tint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return CssBox(
      radius: 999,
      width: size,
      height: size,
      color: c.orbFill,
      layers: [if (tint != null) CssLinear(0, [(tint!, 0), (tint!, 1)]), ...glassLayers(c)],
      border: c.glassBorder,
      insets: [sh(0, -5, 8, 0, c.orbShade), ...glassInsets(c)],
      shadows: [sh(0, 6, 12, -6, c.glassShadow)],
      child: Center(child: child),
    );
  }
}

/// A round glass button with one icon, the size of Home's avatar unless [size] says; the target is never under 48.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton(this.icon, {super.key, required this.label, required this.onTap, this.size = 50});
  final String icon, label;
  final VoidCallback onTap;
  final double size;

  @override
  // A node of its own: beside a title it would otherwise be read out as part of the heading.
  Widget build(BuildContext context) => Semantics(
    container: true,
    child: Pressable(
      label: label,
      scale: .94,
      haptic: Haptic.click,
      onTap: onTap,
      child: SizedBox.square(
        dimension: size < 48 ? 48 : size,
        child: Center(child: Glass(radius: 999, width: size, height: size, child: Center(child: AppIcon(icon, color: context.tokens.ink)))),
      ),
    ),
  );
}

/// The deep gradient card for money owed (Home's due card, Maintenance's total); white text sits on it.
class DueBox extends StatelessWidget {
  const DueBox({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return CssBox(
      radius: 32,
      clip: true,
      padding: const EdgeInsets.all(24),
      layers: [
        // Faint gloss only: white text sits on this card, so it must stay deep enough for AA.
        CssRadial(const Offset(.18, 0), [(c.dueGloss, 0), (null, .6)], rx: .7, ry: .6),
        CssLinear(135, [(c.dueTop, 0), (c.dueBottom, 1)]),
      ],
      border: c.dueBorder,
      blur: 20,
      insets: [sh(0, 2, 2, 0, c.dueInsetHi), sh(0, -14, 24, 0, c.dueInsetLo)],
      shadows: [sh(0, 24, 40, -18, c.dueTop)],
      child: Stack(clipBehavior: Clip.none, children: [
        // .due:after highlight bubble (right -30px, top -50px of the padding box)
        Positioned(
          right: -54,
          top: -74,
          width: 120,
          height: 120,
          child: CssBox(radius: 999, layers: [CssRadial(const Offset(.35, .35), [(c.dueGloss, 0), (null, .65)])]),
        ),
        child,
      ]),
    );
  }
}

/// `.dot` unread marker.
class Dot extends StatelessWidget {
  const Dot({super.key});
  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return CssBox(
      radius: 999,
      width: 10,
      height: 10,
      layers: [
        CssRadial(const Offset(.3, .3), [(c.accentLight, 0), (c.accent, 1)]),
      ],
      shadows: [sh(0, 0, 10, 0, c.dotGlow)],
    );
  }
}

/// `.card.item` row: leading, title/subtitle, trailing. [inButton] mirrors
/// that text inside `<button>` gets `letter-spacing: normal`.
class ItemCard extends StatelessWidget {
  const ItemCard({super.key, required this.leading, required this.title, this.sub, this.trailing, this.onTap, this.button = true, this.chev = false, this.titleLines});
  final Widget leading;
  final String title;
  final String? sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool button, chev;
  final int? titleLines;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      button: button,
      child: Glass(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: ItemRow(leading: leading, title: title, sub: sub, trailing: trailing, chev: chev, titleLines: titleLines),
      ),
    );
  }
}

/// The inside of an `.item`: gap 14, body-bold title, sub line.
class ItemRow extends StatelessWidget {
  const ItemRow({super.key, required this.leading, required this.title, this.sub, this.trailing, this.chev = false, this.color, this.titleLines});
  final Widget leading;
  final String title;
  final String? sub;
  final Widget? trailing;
  final bool chev;
  final Color? color;
  final int? titleLines;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Row(
      children: [
        leading,
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, maxLines: titleLines, overflow: titleLines == null ? null : TextOverflow.ellipsis, style: Txt.body(color ?? c.ink, w: w700)),
              if (sub != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(noOrphan(sub!), style: Txt.sub(c.sub)),
                ),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 14), trailing!],
        if (chev) ...[const SizedBox(width: 14), AppIcon('r', size: 18, color: c.muted)],
      ],
    );
  }
}

/// `.title` + `.sub` (margins collapse: 6 / 4 / 22); [trailing] sits at the title's right.
class PageHead extends StatelessWidget {
  const PageHead(this.title, this.sub, {super.key, this.trailing, this.eyebrow});
  final String title, sub;
  final Widget? trailing;

  /// A small line above the title, in the accent colour.
  final String? eyebrow;
  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (eyebrow != null) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(eyebrow!.toUpperCase(), style: Txt.eyebrow(c.accentInk))),
          if (trailing == null)
            Text(title, style: Txt.display(c.ink))
          else
            // Beside buttons the title stays on one line, shrinking if it has to.
            Row(children: [Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(title, style: Txt.display(c.ink)))), const SizedBox(width: 10), trailing!]),
          const SizedBox(height: 4),
          Text(noOrphan(sub), style: Txt.body(c.sub)),
        ],
      ),
    );
  }
}

/// `.eyebrow` (margins 26 4 12 by default).
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.top = 26, this.bottom = 12, this.h = 4});
  final String text;
  final double top, bottom, h;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(h, top, h, bottom),
    child: Text(text.toUpperCase(), style: Txt.eyebrow(context.tokens.primaryInk)),
  );
}

/// `h3` (margins 28 2 14).
class H3 extends StatelessWidget {
  const H3(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 28, 2, 14),
    child: Text(text, style: Txt.title(context.tokens.ink)),
  );
}

/// A brand's logo: as it is in light mode; on dark (dark mode or [onDark]) a two-tone mark gets its light version
/// (the dark-mode filter), while a logo with its own background (a tile, see [solidLogo]) stays as it is.
/// [brand] defaults to the one the app wears.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.brand, required this.height, this.width, this.onDark = false, this.alignment = Alignment.center});
  final BrandConfig? brand;
  final double height;
  final double? width;
  final bool onDark;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final ctl = BrandScope.of(context);
    final b = brand ?? ctl.brand;
    ctl.ensure(b); // reads this logo's colours once (async), for its dark-mode filter
    // A downloaded logo that cannot be shown falls back to Infrasure's.
    final img = Image(
      image: b.logo,
      height: height,
      width: width,
      fit: BoxFit.contain,
      alignment: alignment,
      semanticLabel: b.name,
      errorBuilder: (_, _, _) => Image.asset(infrasure.logoAsset, height: height, width: width, fit: BoxFit.contain, alignment: alignment, semanticLabel: b.name),
    );
    final dark = onDark || MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    return dark && !ctl.isSolid(b) ? ColorFiltered(colorFilter: ColorFilter.matrix(ctl.paletteFor(b).logoOnDark), child: img) : img;
  }
}

/// `.brand`: the current brand's logo on the auth screens.
class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.only(bottom: 24),
        child: Align(alignment: Alignment.centerLeft, child: BrandLogo(height: 56, width: 210, alignment: Alignment.centerLeft)),
      );
}
