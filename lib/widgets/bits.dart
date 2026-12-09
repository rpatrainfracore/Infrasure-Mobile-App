import 'package:material_ui/material_ui.dart';

import '../core/colors.dart';
import '../core/css.dart';
import '../core/styles.dart';
import 'app_icon.dart';
import 'box.dart';
import 'pressable.dart';

/// `.ico`: neutral glass circle with an ink icon.
class Ico extends StatelessWidget {
  const Ico(this.icon, {super.key, this.size = 46, this.color});
  final String icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Orb(size: size, child: AppIcon(icon, color: color ?? AppColors.of(context).ink));
}

/// Neutral glass circle behind icons and avatar letters: the cards' glass with no tint.
class Orb extends StatelessWidget {
  const Orb({super.key, this.size = 46, required this.child});
  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return CssBox(
      radius: 999,
      width: size,
      height: size,
      color: mix(c.ink, c.dark ? .06 : .04),
      layers: glassLayers(c),
      border: c.gb,
      insets: [sh(0, -5, 8, 0, Color(c.dark ? 0x33000000 : 0x10000000)), ...glassInsets(c)],
      shadows: [sh(0, 6, 12, -6, c.sh)],
      child: Center(child: child),
    );
  }
}

/// `.dot` unread marker.
class Dot extends StatelessWidget {
  const Dot({super.key});
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return CssBox(
      radius: 999,
      width: 10,
      height: 10,
      layers: [
        CssRadial(const Offset(.3, .3), [(const Color(0xFFFFD08A), 0), (c.accent, 1)]),
      ],
      shadows: [sh(0, 0, 10, 0, const Color(0x88F49A00))],
    );
  }
}

/// `.card.item` row: leading, title/subtitle, trailing. [inButton] mirrors
/// that text inside `<button>` gets `letter-spacing: normal`.
class ItemCard extends StatelessWidget {
  const ItemCard({super.key, required this.leading, required this.title, this.sub, this.trailing, this.onTap, this.button = true, this.chev = false});
  final Widget leading;
  final String title;
  final String? sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool button, chev;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      button: button,
      child: Glass(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: ItemRow(leading: leading, title: title, sub: sub, trailing: trailing, chev: chev, button: button),
      ),
    );
  }
}

/// The inside of an `.item`: gap 14, `b` 16/650, `small` 13.5 muted.
class ItemRow extends StatelessWidget {
  const ItemRow({super.key, required this.leading, required this.title, this.sub, this.trailing, this.chev = false, this.button = true, this.color});
  final Widget leading;
  final String title;
  final String? sub;
  final Widget? trailing;
  final bool chev, button;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final ls = button ? 0.0 : -.011;
    return Row(
      children: [
        leading,
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: ts(16, w: w650, c: color ?? c.ink, ls: ls),
              ),
              if (sub != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    sub!,
                    style: ts(13.5, c: c.muted, ls: ls),
                  ),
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

/// `.title` + `.sub` (margins collapse: 6 / 4 / 22).
class PageHead extends StatelessWidget {
  const PageHead(this.title, this.sub, {super.key});
  final String title, sub;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: ts(34, w: w700, c: c.ink, ls: -.035),
          ),
          const SizedBox(height: 4),
          Text(sub, style: ts(15, c: c.muted)),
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
    child: Text(
      text.toUpperCase(),
      style: ts(12, w: w600, c: AppColors.of(context).muted, ls: .14),
    ),
  );
}

/// `h3` (margins 28 2 14).
class H3 extends StatelessWidget {
  const H3(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 28, 2, 14),
    child: Text(
      text,
      style: ts(18, w: w650, c: AppColors.of(context).ink, ls: -.02),
    ),
  );
}

/// `.logo`: slate glossy circle with the building icon.
/// Dark mode logo: navy #22344B turns white, orange #D35400 stays. The logo has only these two
/// colours, and blue alone tells them apart (75 vs 0), so every channel is a line in blue.
const logoOnDark = <double>[
  0, 0, 44 / 75, 0, 211, //
  0, 0, 171 / 75, 0, 84,
  0, 0, 255 / 75, 0, 0,
  0, 0, 0, 1, 0,
];

/// `.brand`: the Infrasure two-tone logo.
class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) {
    final logo = Image.asset(
      'assets/branding/logo_twotone.png',
      height: 56,
      width: 210,
      fit: BoxFit.contain,
      alignment: Alignment.centerLeft,
      semanticLabel: 'Infrasure',
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Align(
        alignment: Alignment.centerLeft,
        child: AppColors.of(context).dark ? ColorFiltered(colorFilter: const ColorFilter.matrix(logoOnDark), child: logo) : logo,
      ),
    );
  }
}
