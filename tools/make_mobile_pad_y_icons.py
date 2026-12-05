"""Y icons of the mobile controller bar (mobile/gamepadbar.lua).

Splits tools/art/mobile/pad-y-icons.webp (gold glyphs on a transparent
canvas, 3 x 2 grid of 512 cells; user art 2026-12-05) and puts each on the
quick actions' plain disc (hud-menu-disc.tga). Order, top left to bottom
right: self, group, invite, pet, inspect (last cell empty). One scale for
all, so the glyphs keep the sheet's relative sizes.
-> pad-y-<key>.tga 256x256

Usage: python -B tools/make_mobile_pad_y_icons.py
"""
from pathlib import Path
from PIL import Image
from make_mobile_hud_icons import DIR, SIZE

SRC = Path(__file__).resolve().parent / "art" / "mobile" / "pad-y-icons.webp"
NAMES = ["self", "group", "invite", "pet", "inspect"]
COLS, ROWS = 3, 2
SHARE = 0.60  # the largest glyph side as a share of the disc
NOISE = 12  # alpha below this is speckle in the source canvas
PAD = 4  # source pixels kept around a glyph for its soft shadow


def cut(src, n):
    cw, ch = src.width // COLS, src.height // ROWS
    x0, y0 = n % COLS * cw, n // COLS * ch
    cell = src.crop((x0, y0, x0 + cw, y0 + ch))
    cell.putalpha(cell.split()[3].point(lambda v: v if v >= NOISE else 0))
    box = cell.split()[3].point(lambda v: 255 if v > 128 else 0).getbbox()
    return cell.crop((box[0] - PAD, box[1] - PAD, box[2] + PAD, box[3] + PAD))


def main():
    src = Image.open(SRC).convert("RGBA")
    disc = Image.open(DIR / "hud-menu-disc.tga").convert("RGBA")
    glyphs = [cut(src, n) for n in range(len(NAMES))]
    scale = SIZE * SHARE / max(max(g.size) - 2 * PAD for g in glyphs)
    for name, glyph in zip(NAMES, glyphs):
        w, h = round(glyph.width * scale), round(glyph.height * scale)
        small = glyph.resize((w, h), Image.LANCZOS)
        out = disc.copy()
        out.alpha_composite(small, ((SIZE - w) // 2, (SIZE - h) // 2))
        path = DIR / ("pad-y-%s.tga" % name)
        out.save(path, format="TGA", compression="tga_rle")
        print("wrote %s %dx%d" % (path.name, w, h))


if __name__ == "__main__":
    main()
