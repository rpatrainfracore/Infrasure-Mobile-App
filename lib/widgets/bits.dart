import 'package:material_ui/material_ui.dart';

import '../core/colors.dart';
import '../core/css.dart';
import '../core/styles.dart';
import 'app_icon.dart';
import 'box.dart';
import 'pressable.dart';

/// `.ico` (+ `.g` `.b` `.p` variants): 46px glossy circle with an icon.
class Ico extends StatelessWidget {
  const Ico(this.icon, {super.key, this.v = ''});
  final String icon;
  final String v;

  static const _t = {
    '': (Color(0xFFFFE6B8), Color(0xFFF6BB5F), Color(0xFFD98A1C), Color(0xFF7A4705)),
    'g': (Color(0xFFD4F0DF), Color(0xFF8FD3A9), Color(0xFF3F9457), Color(0xFF1D6A3B)),
    'b': (Color(0xFFD6E9F9), Color(0xFF8FC2EA), Color(0xFF3A82B5), Color(0xFF1D5D93)),
    'p': (Color(0xFFE6DCF9), Color(0xFFB9A3EA), Color(0xFF7048B0), Color(0xFF4F2F98)),
  };

  @override
  Widget build(BuildContext context) {
    final (t1, t2, tc, fg) = _t[v]!;
    return CssBox(
      radius: 999,
      width: 46,
      height: 46,
      layers: [
        CssRadial(const Offset(.3, .22), [(const Color(0xFFFFFFFF), 0), (const Color(0xFFFFFFFF), .09), (const Color(0x00FFFFFF), .34)]),
        CssLinear(160, [(t1, 0), (t2, 1)]),
      ],
      insets: [sh(0, -6, 10, 0, const Color(0x1F000000)), sh(0, 1, 2, 0, const Color(0xCCFFFFFF))],
      shadows: [sh(0, 8, 16, -8, tc)],
      child: Center(child: AppIcon(icon, color: fg)),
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
