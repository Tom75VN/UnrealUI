"""Header emblem of the mobile Spellbook (mobile/spellbook.lua).

The quest journal's emblem (ui/mobile-quest-emblem.tga) with
the blue book inside its gold ring painted over by the ring's own black
interior, so the Spellbook draws the Quick Menu's Spellbook icon there:
  spellbook-header-emblem.tga  256x128 (same canvas and art box as the source)

CENTRE and RADIUS are the ring's black interior, measured on the source
(inner gold line at x 23-26 / 122-125, y 8 / 100); keep SB.EMBLEM in step.

Usage: python -B tools/make_mobile_spellbook_emblem.py
"""
from PIL import Image, ImageDraw

from make_mobile_spell_rings import DIR

CENTRE = (74.0, 54.5)
RADIUS = 44.0
SUPER = 4


def main():
    src = Image.open(DIR / "ui" / "mobile-quest-emblem.tga").convert("RGBA")
    w, h = src.size
    mask = Image.new("L", (w * SUPER, h * SUPER), 0)
    cx, cy, r = CENTRE[0] * SUPER, CENTRE[1] * SUPER, RADIUS * SUPER
    ImageDraw.Draw(mask).ellipse((cx - r, cy - r, cx + r, cy + r), fill=255)
    mask = mask.resize((w, h), Image.LANCZOS)
    black = Image.new("RGBA", (w, h), (0, 0, 0, 255))
    out = src.copy()
    out.paste(black, (0, 0), mask)
    out.save(DIR / "spellbook-header-emblem.tga", format="TGA", compression="tga_rle")
    print("wrote spellbook-header-emblem.tga %dx%d" % (w, h))


if __name__ == "__main__":
    main()
