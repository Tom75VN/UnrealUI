"""Quick-action icons for the mobile touch HUD (mobile/quickactions.lua).

Splits tools/art/mobile/quick-actions.webp (eight dark discs on a
transparent canvas, 4 x 2 grid; user art 2026-12-01) into one TGA per disc,
cropped, squared and re-cut to a clean circle like the jump / target icons.
Order, top left to bottom right:
  follow, assist, nearest friend, look back,
  enemy plates, sit, walk, autorun
-> qa-<key>.tga 256x256

tools/art/mobile/quick-menu.webp (one disc; user art 2026-12-01) is cut the
same way -> hud-quick-menu.tga 256x256 (QuickActionsButton, opens the menu).

The same disc without a glyph (user request 2026-12-01: Game Menu icons on
the HUD sit on exactly the quick actions' disc) -> hud-menu-disc.tga 256x256.
Each pixel is the median of the written discs' dark (non-glyph) pixels there,
lightly blurred to clear glyph shadows.

Usage: python -B tools/make_mobile_quick_icons.py
"""
from pathlib import Path
from PIL import Image, ImageFilter
from make_mobile_hud_icons import DIR, round_cut

SRC = Path(__file__).resolve().parent / "art" / "mobile" / "quick-actions.webp"
NAMES = [
    "qa-follow", "qa-assist", "qa-nearest-friend", "qa-look-back",
    "qa-enemy-plates", "qa-sit", "qa-walk", "qa-autorun",
]
COLS, ROWS = 4, 2
MENU_SRC = SRC.parent / "quick-menu.webp"


def make_menu():
    menu = Image.open(MENU_SRC).convert("RGBA")
    box = menu.split()[3].point(lambda v: 255 if v > 128 else 0).getbbox()
    out = round_cut(menu.crop(box))
    out.save(DIR / "hud-quick-menu.tga", format="TGA", compression="tga_rle")
    print("wrote hud-quick-menu.tga from box %s" % (box,))


def is_disc(p):
    r, g, b, _ = p
    return max(r, g, b) < 100 and r - b < 32


def make_disc():
    # Every plain quick-action disc (not the lit "-on" ones) and the menu's.
    files = sorted(f for f in DIR.glob("qa-*.tga")
                   if not f.stem.endswith("-on") and f.stem != "qa-active-halo")
    files.append(DIR / "hud-quick-menu.tga")
    discs = [Image.open(f).convert("RGBA") for f in files]
    size = discs[0].size
    pixels = [d.load() for d in discs]
    out = Image.new("RGBA", size)
    o = out.load()
    for y in range(size[1]):
        for x in range(size[0]):
            ps = [p[x, y] for p in pixels]
            dark = sorted([p for p in ps if is_disc(p)] or ps, key=lambda p: p[0] + p[1] + p[2])
            m = dark[len(dark) // 2]
            o[x, y] = (m[0], m[1], m[2], sorted(p[3] for p in ps)[len(ps) // 2])
    rgb = out.convert("RGB").filter(ImageFilter.GaussianBlur(2))
    out = Image.merge("RGBA", rgb.split() + (out.split()[3],))
    out.save(DIR / "hud-menu-disc.tga", format="TGA", compression="tga_rle")
    print("wrote hud-menu-disc.tga from %d discs" % len(discs))


def main():
    src = Image.open(SRC).convert("RGBA")
    cw, ch = src.width / COLS, src.height / ROWS
    for n, name in enumerate(NAMES):
        x0, y0 = int(n % COLS * cw), int(n // COLS * ch)
        cell = src.crop((x0, y0, int(x0 + cw), int(y0 + ch)))
        box = cell.split()[3].point(lambda v: 255 if v > 128 else 0).getbbox()
        out = round_cut(cell.crop(box))
        out.save(DIR / (name + ".tga"), format="TGA", compression="tga_rle")
        print("wrote %s.tga from cell box %s" % (name, box))
    make_menu()
    make_disc()


if __name__ == "__main__":
    main()
