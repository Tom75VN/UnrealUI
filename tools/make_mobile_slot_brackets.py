"""Selected-slot brackets for the mobile Spellbook (mobile/spellbook.lua).

The source (user art 2026-12-02) holds the four glowing gold corners on a
transparent canvas. Faint alpha noise is cut, the art is cropped to its glow
and centred on a square canvas, then written as one TGA:
  spellbook-slot-brackets.tga  256

MARGIN is the transparent border kept around the glow; spellbook.lua sizes
the texture from the drawn brackets, so keep SB.BRACKETS in step.

Usage: python -B tools/make_mobile_slot_brackets.py
"""
from PIL import Image

from make_mobile_spell_rings import DIR, SRC, bleed

SIZE = 256
MARGIN = 2
NOISE = 8


def main():
    src = Image.open(SRC / "spellbook-slot-brackets.png").convert("RGBA")
    alpha = src.split()[3].point(lambda v: 0 if v < NOISE else v)
    src.putalpha(alpha)
    left, top, right, bottom = alpha.getbbox()
    side = max(right - left, bottom - top)
    square = Image.new("RGBA", (side, side))
    square.paste(src.crop((left, top, right, bottom)),
                 ((side - (right - left)) // 2, (side - (bottom - top)) // 2))
    art = SIZE - 2 * MARGIN
    out = Image.new("RGBA", (SIZE, SIZE))
    out.paste(square.resize((art, art), Image.LANCZOS), (MARGIN, MARGIN))
    bleed(out).save(DIR / "spellbook-slot-brackets.tga", format="TGA",
                    compression="tga_rle")
    print("wrote spellbook-slot-brackets.tga %dx%d (source box %d)" % (SIZE, SIZE, side))


if __name__ == "__main__":
    main()
