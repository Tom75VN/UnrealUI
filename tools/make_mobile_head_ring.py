"""Portrait ring of the mobile merchant / NPC header (mobile/merchant.lua).

The Modern WoW portrait ring with its gold band slightly widened inwards, filling the
whole canvas: portrait-ring-thick.tga. Resampled along each radius, so the
gold keeps its shading around the circle and the inner shadow its width.

Usage: python -B tools/make_mobile_head_ring.py
"""
import numpy as np
from PIL import Image

from make_mobile_spell_rings import DIR, bleed

SIZE = 256
SOURCE = DIR.parent / "modern-wow" / "ui" / "frame" / "portrait-ring.tga"
CELL = (16, 16, 137, 137)   # the ring in the source, in texels
BAND = 7.0                  # the source's gold band, from the outer edge
THICKEN = 1.3
SUPER = 4


def main():
    source = np.array(Image.open(SOURCE).convert("RGBA").crop(CELL)
                      .convert("RGBa"), dtype=float)
    side = source.shape[0]
    centre, radius = (side - 1) / 2.0, side / 2.0

    big = SIZE * SUPER
    y, x = np.mgrid[0:big, 0:big]
    x = (x + 0.5) / big * side - 0.5 - centre
    y = (y + 0.5) / big * side - 0.5 - centre
    r = np.hypot(x, y)
    depth = radius - r                      # inwards from the outer edge
    wide = BAND * THICKEN
    from_depth = np.where(depth < wide, depth / THICKEN, depth - (wide - BAND))
    scale = (radius - from_depth) / np.maximum(r, 1e-6)
    sx = np.clip(centre + x * scale, 0, side - 1.001)
    sy = np.clip(centre + y * scale, 0, side - 1.001)

    x0, y0 = sx.astype(int), sy.astype(int)
    fx, fy = (sx - x0)[..., None], (sy - y0)[..., None]
    top = source[y0, x0] * (1 - fx) + source[y0, x0 + 1] * fx
    low = source[y0 + 1, x0] * (1 - fx) + source[y0 + 1, x0 + 1] * fx
    out = top * (1 - fy) + low * fy
    out[r > radius] = 0

    image = Image.frombytes("RGBa", (big, big),
                            np.clip(out + 0.5, 0, 255).astype("uint8").tobytes())
    image = image.resize((SIZE, SIZE), Image.BOX).convert("RGBA")
    bleed(image).save(DIR / "portrait-ring-thick.tga", format="TGA",
                      compression="tga_rle")
    print("wrote portrait-ring-thick.tga %dx%d" % (SIZE, SIZE))


if __name__ == "__main__":
    main()
