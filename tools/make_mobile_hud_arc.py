"""Backdrop of the mobile HUD spell buttons (mobile/hudarc.lua).

One soft dark crescent behind both rings of spells (user choice "3" among
mock-ups, 2026-12-01): its inner edge is a clean circle around the big button,
its outer edge hugs the outer ring (5-8) on the left and the inner ring (2-4)
at the top, and both ends fade out. Drawn fully opaque; arc.artAlpha in
hudarc.lua sets the opacity.

Writes media/Textures/Mobile/ability-wheel-arc.tga and prints the arc.artW,
artH, artX, artY values hudarc.lua must use. Adjust OUTER and rerun when
arc.offsets change.

Keep other image files of that name out of the texture folder: given an
extensionless path the client loads a same-named PNG instead of the TGA.

Usage: python -B tools/make_mobile_hud_arc.py
"""
from pathlib import Path
import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "media" / "Textures" / "Mobile" / "ability-wheel-arc.tga"

# Lengths in arc units from the big centre (its disc has radius 70), angles in
# degrees counter-clockwise from the right.
COLOR = (10, 9, 8)
INNER, INNER_SOFT = 98.0, 5.0
OUTER = ((20, 150), (55, 185), (90, 222), (112, 268), (128, 318), (150, 328),
         (175, 328), (192, 322), (212, 285), (235, 230))
OUTER_SOFT = 70.0
TIP_WIDTH = 0.25            # share of the full width left at the tips
FADE_TOP, FADE_BOTTOM = (34.0, 50.0), (230.0, 40.0)     # zero at, over
NARROW_TOP, NARROW_BOTTOM = (38.0, 70.0), (228.0, 44.0)
SIZE = 512
SUPER = 2


def smooth(v):
    v = np.clip(v, 0, 1)
    return v * v * (3 - 2 * v)


def ends(a, top, bottom):
    return smooth((a - top[0]) / top[1]) * smooth((bottom[0] - a) / bottom[1])


def outer_table():
    """OUTER smoothed (Gaussian, about 4 degrees) on a quarter-degree grid."""
    at = np.linspace(0, 360, 1441)
    values = np.interp(at, *zip(*OUTER))
    kernel = np.exp(-np.linspace(-3, 3, 97) ** 2 / 2)
    return at, np.convolve(np.pad(values, 48, mode="edge"), kernel / kernel.sum(), "valid")


def shape(x, y):
    """Opacity 0-1 at arc-unit offsets from the big centre."""
    r, a = np.hypot(x, y), np.degrees(np.arctan2(y, x)) % 360
    reach = np.interp(a, *outer_table())
    width = TIP_WIDTH + (1 - TIP_WIDTH) * ends(a, NARROW_TOP, NARROW_BOTTOM)
    outer = INNER + (reach - INNER) * width
    return smooth((r - INNER) / INNER_SOFT) * smooth((outer - r) / OUTER_SOFT) \
        * ends(a, FADE_TOP, FADE_BOTTOM)


def build():
    # Tight square around everything above half an alpha step.
    coarse = np.arange(-400.0, 401.0)
    gx, gy = np.meshgrid(coarse, coarse)
    ys, xs = np.nonzero(shape(gx, gy) > 0.5 / 255)
    lo = np.array([coarse[xs.min()], coarse[ys.min()]]) - 3
    hi = np.array([coarse[xs.max()], coarse[ys.max()]]) + 3
    side, mid = float((hi - lo).max()), (lo + hi) / 2

    n = SIZE * SUPER
    grid = ((np.arange(n) + 0.5) / n - 0.5) * side
    alpha = shape(*np.meshgrid(mid[0] + grid, mid[1] - grid))
    alpha = alpha.reshape(SIZE, SUPER, SIZE, SUPER).mean((1, 3))
    out = np.zeros((SIZE, SIZE, 4))
    out[..., :3] = COLOR                    # same colour everywhere: no edge fringe
    out[..., 3] = alpha * 255 + 0.5
    return Image.fromarray(out.astype("uint8"), "RGBA"), side, mid


def main():
    img, side, mid = build()
    img.save(OUT, format="TGA", compression="tga_rle")
    print("arc.artW, arc.artH = %.1f, %.1f" % (side, side))
    print("arc.artX, arc.artY = %.1f, %.1f" % (mid[0], mid[1]))


if __name__ == "__main__":
    main()
