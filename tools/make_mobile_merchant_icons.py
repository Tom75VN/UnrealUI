"""Merchant icons for the mobile merchant window (mobile/merchant.lua).

Target: tools/art/mobile/merchant-icons.webp (user art 2026-12-04): gold
coins, money sack and undo arrow on a transparent canvas. Each is cut out and
centred on a 64px square: merchant-coins.tga (Merchant, Buy),
merchant-junk.tga (Sell Junk), merchant-buyback.tga (Buyback). merchant-coins-bronze and
merchant-buyback-bronze (user art 2026-12-04, one icon per source) replace the
gold ones on gold buttons.

Usage: python -B tools/make_mobile_merchant_icons.py
"""
from PIL import Image

from make_mobile_spell_rings import DIR, SRC, bleed

SIZE, MARGIN = 64, 1
# Name, source and the columns holding it (None: the whole image).
ICONS = (
    ("coins", "merchant-icons.webp", (0, 560)),
    ("junk", "merchant-icons.webp", (560, 1000)),
    ("buyback", "merchant-icons.webp", (1000, 1536)),
    ("coins-bronze", "merchant-coins-bronze.webp", None),
    ("buyback-bronze", "merchant-buyback-bronze.png", None),
)


def main():
    for name, source, columns in ICONS:
        part = Image.open(SRC / source).convert("RGBA")
        # The sources carry faint specks, and solid colour stops just short of 255.
        part.putalpha(part.getchannel("A").point(
            lambda a: 0 if a < 24 else 255 if a >= 250 else a))
        if columns:
            part = part.crop((columns[0], 0, columns[1], part.height))
        part = part.crop(part.getchannel("A").getbbox())
        scale = (SIZE - 2 * MARGIN) / max(part.size)
        width, height = [max(1, round(v * scale)) for v in part.size]
        # Premultiplied resize, so see-through pixels add no colour fringe.
        art = part.convert("RGBa").resize((width, height), Image.LANCZOS)
        out = Image.new("RGBA", (SIZE, SIZE))
        out.paste(art.convert("RGBA"), ((SIZE - width) // 2, (SIZE - height) // 2))
        bleed(out).save(DIR / ("merchant-%s.tga" % name), format="TGA",
                        compression="tga_rle")
        print("wrote merchant-%s.tga from %dx%d" % (name, part.width, part.height))


if __name__ == "__main__":
    main()
