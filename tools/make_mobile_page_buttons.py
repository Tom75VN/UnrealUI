"""Action bar page buttons for the mobile touch HUD (mobile/pagebuttons.lua).

The source holds two buttons side by side: dark (idle, left half) and gold
(selected, right half). Each is cropped to its own outline, stretched to a
square, cut to a disc under the spell buttons' gold ring and written as a TGA
close to the drawn pixel size:
  page-button.tga           128
  page-button-selected.tga  128

Faint alpha noise around the source art is cut before the box is measured. A
transparent margin lets the edge fade; MARGIN must match pagebuttons.lua.

Usage: python -B tools/make_mobile_page_buttons.py
"""
from PIL import Image, ImageDraw

from make_mobile_spell_rings import DIR, SRC, bleed

SIZE = 128
MARGIN = 1
NOISE = 16
DISC = 0.90     # fill disc diameter / button side: ends under the ring's metal
SUPER = 4       # mask supersampling
NAMES = ("page-button", "page-button-selected")


def round_off(square):
    """Round button (user layout 2026-12-01): the square art's fill cut to a
    disc that ends under the spell ring's metal, then the same gold rim as the
    spell buttons on top (run make_mobile_spell_rings.py first)."""
    super_size = SIZE * SUPER
    mask = Image.new("L", (super_size, super_size), 0)
    edge = super_size * (1 - DISC) / 2
    ImageDraw.Draw(mask).ellipse((edge, edge, super_size - edge, super_size - edge), fill=255)
    mask = mask.resize((SIZE, SIZE), Image.LANCZOS)
    out = Image.new("RGBA", (SIZE, SIZE))
    out.paste(square, (0, 0), mask)
    ring = Image.open(DIR / "small-spell-ring.tga").convert("RGBA").resize((SIZE, SIZE), Image.LANCZOS)
    out.alpha_composite(ring)
    return out


def main():
    sheet = Image.open(SRC / "bar-page-buttons.webp").convert("RGBA")
    half = sheet.width // 2
    for index, name in enumerate(NAMES):
        src = sheet.crop((index * half, 0, (index + 1) * half, sheet.height))
        alpha = src.split()[3].point(lambda v: 0 if v < NOISE else v)
        src.putalpha(alpha)
        art = SIZE - 2 * MARGIN
        # Pillow premultiplies RGBA here; BOX averages every source pixel once.
        button = src.crop(alpha.getbbox()).resize((art, art), Image.BOX)
        out = Image.new("RGBA", (SIZE, SIZE))
        out.paste(button, (MARGIN, MARGIN))
        out = round_off(out)
        bleed(out).save(DIR / (name + ".tga"), format="TGA",
                        compression="tga_rle")
        print("wrote %s.tga %dx%d" % (name, SIZE, SIZE))


if __name__ == "__main__":
    main()
