"""Builds a society's Android launcher icon from its logo (bundled clients; see lib/tenant/launcher_icon.dart).

    python tool/make_launcher_icon.py <key> <logo.png>

<key> is the resource suffix, lower case (e.g. dhruvi -> @mipmap/ic_launcher_dhruvi). Writes, under android/app/src/main/res:
  drawable-*dpi/ic_launcher_<key>_foreground.png   the mark, inside the 66dp safe zone of the 108dp layer
  drawable-*dpi/ic_launcher_<key>_background.png   full bleed, in the logo's own colours
  mipmap-anydpi-v26/ic_launcher_<key>.xml          the adaptive icon
  mipmap-*dpi/ic_launcher_<key>.png                round legacy icon (before Android 8)

A logo that is a filled tile (an app-icon style square with a mark on it) gives its gradient to the background and
its mark to the foreground, so the launcher's mask never shows the tile's own corners. A logo on a clear background
goes on white, like the demo brands.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

RES = Path(__file__).resolve().parent.parent / 'android/app/src/main/res'
DENSITIES = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}
LAYER, SAFE_R = 108, 26  # dp: adaptive layer, and the radius the mark stays within (safe zone is 33; less leaves air)


def build(key: str, logo_path: str) -> None:
    logo = Image.open(logo_path).convert('RGBA')
    n = 1024
    logo = logo.resize((n, n), Image.LANCZOS)
    px = np.asarray(logo).astype(np.float32)
    alpha = px[..., 3] / 255
    solid = (alpha < .06).mean() < .25

    ys, xs = np.mgrid[0:n, 0:n].astype(np.float32) / n  # 0..1 over the logo
    if solid:
        # The tile's colour field, as a plane per channel, fitted on its opaque, colourful pixels (not the mark).
        rgb = px[..., :3]
        sat = rgb.max(-1) - rgb.min(-1)
        base = (alpha > .98) & (sat > 30)
        A = np.stack([np.ones(base.sum()), xs[base], ys[base]], 1)
        coef = np.linalg.lstsq(A, rgb[base], rcond=None)[0]  # 3x3: intercept, x, y per channel
        fitted = coef[0] + xs[..., None] * coef[1] + ys[..., None] * coef[2]
        dist = np.abs(rgb - fitted).sum(-1)
        mark_a = np.clip((dist - 40) / 80, 0, 1) * alpha  # pixels clearly off the gradient are the mark
        mark = np.dstack([rgb, mark_a * 255]).astype(np.uint8)
    else:
        coef = None
        mark_a = alpha
        mark = px.astype(np.uint8)

    # Scale so the mark's farthest pixel from the centre lands on the safe radius.
    m = mark_a > .1
    r = np.sqrt((xs[m] - .5) ** 2 + (ys[m] - .5) ** 2).max()
    logo_dp = SAFE_R / r  # the logo's side, in dp of the 108dp layer
    mark_img = Image.fromarray(mark, 'RGBA')

    for d, k in DENSITIES.items():
        side = round(LAYER * k)
        lp = round(logo_dp * k)
        fg = Image.new('RGBA', (side, side), (0, 0, 0, 0))
        fg.alpha_composite(mark_img.resize((lp, lp), Image.LANCZOS), ((side - lp) // 2, (side - lp) // 2))
        if coef is not None:
            # The fitted gradient, extended over the whole layer in the logo's own coordinates.
            g = (np.arange(side, dtype=np.float32) - (side - lp) / 2) / lp
            gy, gx = np.meshgrid(g, g, indexing='ij')
            bgpx = coef[0] + gx[..., None] * coef[1] + gy[..., None] * coef[2]
            bg = Image.fromarray(np.dstack([np.clip(bgpx, 0, 255), np.full((side, side), 255)]).astype(np.uint8), 'RGBA')
        else:
            bg = Image.new('RGBA', (side, side), (255, 255, 255, 255))
        out = RES / f'drawable-{d}'
        fg.save(out / f'ic_launcher_{key}_foreground.png', optimize=True)
        bg.save(out / f'ic_launcher_{key}_background.png', optimize=True)

        # Legacy: 48dp, the middle 72dp of the layer under a circle.
        icon = Image.alpha_composite(bg, fg)
        cut = round((LAYER - 72) / 2 * k)
        icon = icon.crop((cut, cut, side - cut, side - cut)).resize((round(48 * k),) * 2, Image.LANCZOS)
        mask = Image.new('L', (icon.width * 4,) * 2, 0)
        ImageDraw.Draw(mask).ellipse((0, 0, mask.width - 1, mask.height - 1), fill=255)
        icon.putalpha(Image.fromarray(np.minimum(np.asarray(icon)[..., 3], np.asarray(mask.resize(icon.size, Image.LANCZOS)))))
        icon.save(RES / f'mipmap-{d}' / f'ic_launcher_{key}.png', optimize=True)

    (RES / 'mipmap-anydpi-v26' / f'ic_launcher_{key}.xml').write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        f'  <background android:drawable="@drawable/ic_launcher_{key}_background"/>\n'
        f'  <foreground android:drawable="@drawable/ic_launcher_{key}_foreground"/>\n'
        '</adaptive-icon>\n', encoding='utf-8')
    print(f'{key}: {"tile" if solid else "mark"} logo, drawn {logo_dp:.0f}dp in the {LAYER}dp layer')


if __name__ == '__main__':
    if len(sys.argv) != 3 or not sys.argv[1].isidentifier() or sys.argv[1] != sys.argv[1].lower():
        sys.exit(__doc__)
    build(sys.argv[1], sys.argv[2])
