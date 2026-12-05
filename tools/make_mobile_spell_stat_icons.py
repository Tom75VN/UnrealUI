"""Spell card stat icons for the mobile Spellbook (mobile/spellbook.lua).

The source (user art 2026-12-02, 47x81) shows a mana drop over an hourglass
on an opaque dark background. Each is cut from its band, the background
colour is keyed out by colour distance (the darker outline keeps a partial
alpha, so the icon keeps its rim), the colour is un-blended from that
background, and the result is cropped, centred on a square and written as:
  spellbook-stat-mana.tga  64
  spellbook-stat-cast.tga  64
Range uses the quest journal's crosshair (ui/mobile-target-mark).

Usage: python -B tools/make_mobile_spell_stat_icons.py
"""
from PIL import Image

from make_mobile_spell_rings import DIR, SRC, bleed

SIZE = 64
MARGIN = 2
LOW, HIGH = 14, 70          # colour distance: fully keyed .. fully opaque
BANDS = (("spellbook-stat-mana", 0, 40), ("spellbook-stat-cast", 40, 81))


def key_out(band):
    w, h = band.size
    corners = [band.getpixel(p)[:3] for p in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1))]
    bg = tuple(sum(c[i] for c in corners) / 4.0 for i in range(3))
    out = Image.new("RGBA", band.size)
    for y in range(h):
        for x in range(w):
            r, g, b = band.getpixel((x, y))[:3]
            dist = ((r - bg[0]) ** 2 + (g - bg[1]) ** 2 + (b - bg[2]) ** 2) ** 0.5
            a = (dist - LOW) / float(HIGH - LOW)
            a = 0.0 if a < 0 else 1.0 if a > 1 else a
            if a <= 0:
                continue
            px = [int(round(min(255, max(0, bg[i] + (c - bg[i]) / a)))) for i, c in enumerate((r, g, b))]
            out.putpixel((x, y), (px[0], px[1], px[2], int(round(a * 255))))
    return out


def main():
    src = Image.open(SRC / "spellbook-stat-icons.png").convert("RGBA")
    for name, top, bottom in BANDS:
        icon = key_out(src.crop((0, top, src.width, bottom)))
        left, upper, right, lower = icon.split()[3].getbbox()
        side = max(right - left, lower - upper)
        square = Image.new("RGBA", (side, side))
        square.paste(icon.crop((left, upper, right, lower)),
                     ((side - (right - left)) // 2, (side - (lower - upper)) // 2))
        art = SIZE - 2 * MARGIN
        out = Image.new("RGBA", (SIZE, SIZE))
        out.paste(square.resize((art, art), Image.LANCZOS), (MARGIN, MARGIN))
        bleed(out).save(DIR / (name + ".tga"), format="TGA", compression="tga_rle")
        print("wrote %s.tga %dx%d (source %dx%d)" % (name, SIZE, SIZE, right - left, lower - upper))


if __name__ == "__main__":
    main()
