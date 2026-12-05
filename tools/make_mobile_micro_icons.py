"""Micro bar icons for the mobile quick menu (mobile/quickmicrobar.lua).

Repacks tools/art/mobile/micro-icons.png (user art 2026-12-01, 1024x1024,
icons in tightly packed cells of different sizes) into 128x128 cells, with the
world map from micro-icons-extra.webp (user art 2026-12-01, 2000x1000):
  micro-icons.tga  1024x512, 8 columns
Even cells are the normal icon, odd cells its dark (pressed) version, in the
ICONS order. Each pair is centred on the normal icon's solid pixels, so the
icon does not move when pressed. Art scale is unchanged.

Usage: python -B tools/make_mobile_micro_icons.py
"""
from pathlib import Path
from PIL import Image

SRC = Path(__file__).resolve().parent / "art" / "mobile" / "micro-icons.png"
EXTRA = SRC.parent / "micro-icons-extra.webp"
DIR = Path(__file__).resolve().parent.parent / "media" / "Textures" / "Mobile"
CELL, COLS, SHEET = 128, 8, (1024, 512)

# name, normal box, dark box (left, top, right, bottom in the source), and the
# source file when it is not SRC
ICONS = [
    ("character", (358, 618, 453, 748), (358, 488, 453, 618)),
    ("spellbook", (247, 388, 358, 518), (247, 258, 358, 388)),
    ("professions", (650, 0, 780, 128), (520, 0, 650, 128)),
    ("talents", (481, 128, 598, 258), (364, 128, 481, 258)),
    ("questlog", (453, 749, 525, 879), (453, 619, 525, 749)),
    ("social", (618, 258, 748, 358), (488, 258, 618, 358)),
    ("finder", (260, 0, 390, 128), (130, 0, 260, 128)),
    ("worldmap", (877, 234, 1005, 350), (877, 117, 1005, 233), EXTRA),
    ("bags", (0, 778, 122, 908), (0, 648, 122, 778)),
    ("gamemenu", (0, 388, 128, 518), (0, 258, 128, 388)),
    ("help", (247, 778, 348, 908), (247, 648, 348, 778)),
]


def main():
    sheet = Image.new("RGBA", SHEET, (0, 0, 0, 0))
    for n, entry in enumerate(ICONS):
        name, up, down = entry[:3]
        path = entry[3] if len(entry) > 3 else SRC
        src = Image.open(path).convert("RGBA")
        alpha = src.crop(up).split()[3]
        box = alpha.point(lambda v: 255 if v > 200 else 0).getbbox()
        dx = CELL // 2 - (box[0] + box[2]) // 2
        dy = CELL // 2 - (box[1] + box[3]) // 2
        for k, rect in enumerate((up, down)):
            cell = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
            cell.paste(src.crop(rect), (dx, dy))
            i = n * 2 + k
            sheet.paste(cell, (i % COLS * CELL, i // COLS * CELL))
        print("%-12s solid %s in %s" % (name, box, up))
    sheet.save(DIR / "micro-icons.tga", format="TGA", compression="tga_rle")


if __name__ == "__main__":
    main()
