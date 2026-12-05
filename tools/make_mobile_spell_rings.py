"""Spell-button rings for the mobile touch HUD (mobile/roundbuttons.lua).

Crops each source PNG to its ring (the art sits off centre on a larger,
slightly non-square canvas), stretches that box to a square and writes TGAs
close to the drawn pixel size. The earlier 512 px files were drawn 3-6x
smaller, which breaks the thin rim lines into jagged steps:
  small-spell-ring.tga        128 (ActionButton2-8, jump, target, grid button)
  small-spell-ring-large.tga  256 (quick actions drawer)
  main-spell-ring.tga         256 (ActionButton1)

A 1 px transparent margin lets the outer edge fade, and transparent pixels
take the nearest rim colour so filtering never pulls in black.

Sources live in tools/art/mobile, never next to the TGA: given an
extensionless path the client loaded the same-named PNG instead (raw,
off-centre canvas: the ring drew as a small ellipse, emulator 2026-12-01).

Prints the ring's inner radius as a fraction of the outer one; the icon disc
in roundbuttons.lua must end just past it so the stepped edge stays hidden.

Usage: python -B tools/make_mobile_spell_rings.py
"""
import math
from pathlib import Path
import numpy as np
from PIL import Image

SRC = Path(__file__).resolve().parent / "art" / "mobile"
DIR = Path(__file__).resolve().parent.parent / "media" / "Textures" / "Mobile"
RINGS = (  # output, source, size
    ("small-spell-ring", "small-spell-ring", 128),
    ("small-spell-ring-large", "small-spell-ring", 256),
    ("main-spell-ring", "main-spell-ring", 256),
)
MARGIN = 1


def inner_ratio(img):
    a = img.split()[3]
    w, h = a.size
    c, R = w / 2.0, w / 2.0
    radii = []
    for deg in range(0, 360, 5):
        t = math.radians(deg)
        r = 0
        while r < R and a.getpixel((int(c + r * math.cos(t)), int(c + r * math.sin(t)))) <= 128:
            r += 1
        radii.append(r / R)
    return min(radii), sum(radii) / len(radii)


def bleed(img):
    """Give transparent pixels the colour of their nearest rim pixel."""
    px = np.array(img)
    known = px[..., 3] > 0
    while not known.all():
        total = np.zeros(px.shape[:2] + (3,))
        count = np.zeros(px.shape[:2])
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            k = np.roll(known, (dy, dx), (0, 1))
            total += np.roll(px[..., :3], (dy, dx), (0, 1)) * k[..., None]
            count += k
        grow = ~known & (count > 0)
        px[..., :3][grow] = (total[grow] / count[grow][:, None]).astype("uint8")
        known |= grow
    return Image.fromarray(px, "RGBA")


def main():
    for name, source, size in RINGS:
        src = Image.open(SRC / (source + ".png")).convert("RGBA")
        box = src.split()[3].point(lambda v: 255 if v > 128 else 0).getbbox()
        art = size - 2 * MARGIN
        # Pillow premultiplies RGBA here; BOX averages every source pixel once.
        ring = src.crop(box).resize((art, art), Image.BOX)
        out = Image.new("RGBA", (size, size))
        out.paste(ring, (MARGIN, MARGIN))
        out = bleed(out)
        out.save(DIR / (name + ".tga"), format="TGA", compression="tga_rle")
        lo, avg = inner_ratio(out)
        print("wrote %s.tga %dx%d inner radius min %.3f avg %.3f" % (name, size, size, lo, avg))


if __name__ == "__main__":
    main()
