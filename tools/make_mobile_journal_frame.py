"""Bronze frame border of every mobile window (mobile/frameborder.lua: quest
journal, Spellbook, Inventory): media/Textures/Mobile/ui/mobile-frame-border-*.tga.
unrealQuest's mobile quest journal carries the same art under its own names
(media/Textures/QuestLog/Mobile/UQ_Journal_Frame_*.tga), copied from here.

The source pieces (tools/art/mobile/journal-frame/, as imported from
unrealQuest) do not match each other: the left corners and the left edge are
darker than the right ones, the side lines fade towards the corners' joins,
and the top and bottom edges are opaque where their corners are transparent,
so a dark band sticks out past the rounded corners. This rebuilds a
consistent set, keeping the art's own colours (gold gains only):
  - top corners: the brighter TR, mirrored into TL;
  - bottom corners: the top corner flipped, so the frame is symmetric and
    has no dark ledge below the gold line (user 2026-12-02); the line sits
    as far from the bottom as the top one from the top, so a fill inset
    alike on both sides ends under the dark rim (bags.lua bw.pieces);
  - each corner's straight side brought to one line brightness, SIDE_PEAK;
  - T, B: the corners' join column repeated, so the seams are exact and the
    edges are transparent wherever their corners are;
  - L, R: the corners' join row (blended top to bottom, now the same), R
    the mirror of L.
Sizes are unchanged; every piece uses its whole canvas
(frameborder.lua PIECES).

Usage: python -B tools/make_mobile_journal_frame.py
"""
from PIL import Image, ImageOps

from make_mobile_spell_rings import DIR, SRC

SOURCE = SRC / "journal-frame"
OUT = DIR / "ui"
PREFIX = "UQ_Journal_Frame_"   # source names
OUT_PREFIX = "mobile-frame-border-"

SIDE_PEAK = 165.0       # side line brightness, every corner and edge
SIDE_BAND = 12          # texels of the side rim, from the outer edge
TOP_SIDE_ROWS = (34, 64)    # TR's straight side


def load(name):
    return Image.open(SOURCE / (PREFIX + name + ".tga")).convert("RGBA")


def save(image, name):
    path = OUT / (OUT_PREFIX + name.lower() + ".tga")
    image.save(path, format="TGA", compression="tga_rle")
    print("wrote %s %dx%d" % (path.name, image.width, image.height))


def luma(px):
    return (px[0] + px[1] + px[2]) / 3.0


def gain(px, g):
    return tuple(min(255, int(round(c * g))) for c in px[:3]) + (px[3],)


def level_side(image, rows, columns):
    """Each row's brightest side texel to SIDE_PEAK, the row scaled alike."""
    for y in range(rows[0], rows[1]):
        peak = max(luma(image.getpixel((x, y))) for x in columns)
        if peak < 8:
            continue
        g = SIDE_PEAK / peak
        for x in columns:
            image.putpixel((x, y), gain(image.getpixel((x, y)), g))


def column_strip(source, x, top, height, width):
    out = Image.new("RGBA", (width, height))
    for y in range(height):
        px = source.getpixel((x, top + y))
        for ox in range(width):
            out.putpixel((ox, y), px)
    return out


def blended_rows(top_row, bottom_row, height):
    width = len(top_row)
    out = Image.new("RGBA", (width, height))
    for y in range(height):
        t = y / float(height - 1)
        for x in range(width):
            a, b = top_row[x], bottom_row[x]
            out.putpixel((x, y), tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(4)))
    return out


def main():
    tr = load("TR")
    level_side(tr, TOP_SIDE_ROWS, range(64 - SIDE_BAND, 64))
    tl = ImageOps.mirror(tr)

    bl = ImageOps.flip(tl)
    br = ImageOps.mirror(bl)

    top = column_strip(tl, 63, 0, 32, 256)
    bottom = column_strip(bl, 63, 32, 32, 256)
    left = blended_rows([tl.getpixel((x, 63)) for x in range(32)],
                        [bl.getpixel((x, 0)) for x in range(32)], 256)
    right = ImageOps.mirror(left)

    for name, image in (("TL", tl), ("TR", tr), ("BL", bl), ("BR", br),
                        ("T", top), ("B", bottom), ("L", left), ("R", right)):
        save(image, name)


if __name__ == "__main__":
    main()
