"""Art for the mobile bag window (mobile/bags.lua), media/Textures/Mobile/bags.

The window wears the mobile quest journal's bronze chrome (user request,
2026-12-01): the shared pieces in media/Textures/Mobile/ui (names in
mobile/uiart.lua), one copy for every mobile window (never copied per window).

The close button is not drawn here: every mobile window draws the red X cell
of media/Textures/modern-wow/buttons/128RedButton.tga (mobile/uiart.lua).

ItemSlot, ItemRim, Menu* and Icon_* are drawn here: the item slot face, its
tintable quality rim, the Bag Options menu and category boxes (user reference
image, 2026-12-01), and the tool and action glyphs.

Usage: python -B tools/make_mobile_bag_art.py
"""
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
ADDONS = ROOT.parent
DST = ROOT / "media" / "Textures" / "Mobile" / "bags"
UI = ROOT / "media" / "Textures" / "Mobile" / "ui"



GOLD = (236, 190, 92, 255)
DEEP = (120, 80, 24, 255)
SS = 8


def save(im, name, size=64):
    im = im.resize((size, size), Image.LANCZOS)
    im.save(DST / (name + ".tga"), format="TGA", compression="tga_rle")
    print("wrote %s.tga" % name)


def slot_art():
    n = 64 * SS
    im = Image.new("RGBA", (n, n))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, n - 1, n - 1), 5 * SS, fill=(8, 7, 6, 255))
    d.rounded_rectangle((SS, SS, n - 1 - SS, n - 1 - SS), 4 * SS,
                        fill=(96, 88, 76, 255))
    d.rounded_rectangle((3 * SS, 3 * SS, n - 1 - 3 * SS, n - 1 - 3 * SS),
                        3 * SS, fill=(14, 13, 12, 255))
    save(im, "ItemSlot")
    im = Image.new("RGBA", (n, n), (255, 255, 255, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((SS, SS, n - 1 - SS, n - 1 - SS), 4 * SS,
                        outline=(255, 255, 255, 255), width=3 * SS)
    save(im, "ItemRim")


def glyph(name, draw):
    n = 64 * SS
    mask = Image.new("L", (n, n))
    draw(ImageDraw.Draw(mask))
    out = Image.new("RGBA", (n, n), DEEP[:3] + (0,))
    edge = Image.new("L", (n, n))
    for dx, dy in ((2, 2), (-1, -1), (2, -1), (-1, 2), (0, 2), (2, 0)):
        edge.paste(255, (dx * SS, dy * SS), mask)
    out.paste(Image.new("RGBA", (n, n), DEEP), (0, 0), edge)
    out.paste(Image.new("RGBA", (n, n), GOLD), (0, 0), mask)
    save(out, "Icon_" + name)


def tinted(name, draw, color, deep):
    """A glyph in its own colours; `draw` gets the mask and a cut mask."""
    n = 64 * SS
    mask = Image.new("L", (n, n))
    draw(ImageDraw.Draw(mask))
    top = Image.new("RGBA", (n, n))
    d = ImageDraw.Draw(top)
    for y in range(n):
        f = 1.15 - 0.45 * y / n
        d.line((0, y, n, y), fill=tuple(min(255, int(v * f)) for v in color) + (255,))
    edge = Image.new("L", (n, n))
    for dx, dy in ((2, 2), (-2, -2), (2, -2), (-2, 2), (0, 2), (2, 0), (-2, 0), (0, -2)):
        edge.paste(255, (dx * SS // 2, dy * SS // 2), mask)
    out = Image.new("RGBA", (n, n), deep + (0,))
    out.paste(Image.new("RGBA", (n, n), deep + (255,)), (0, 0), edge)
    out.paste(top, (0, 0), mask)
    save(out, "Icon_" + name)


def chest(d):
    d.rounded_rectangle(box(6, 12, 58, 30), 8 * SS, fill=255)
    d.rectangle(box(6, 24, 58, 29), fill=255)
    d.rectangle(box(6, 33, 25, 54), fill=255)
    d.rectangle(box(39, 33, 58, 54), fill=255)
    d.rectangle(box(25, 43, 39, 54), fill=255)
    d.rectangle(box(27, 26, 37, 40), fill=255)
    d.ellipse(box(30, 29, 34, 33), fill=0)
    for x in (14, 47):
        d.rectangle(box(x, 12, x + 2, 54), fill=0)


def coins(d):
    def pile(x, y, n):
        for i in range(n):
            yy = y - i * 8
            d.ellipse(box(x, yy, x + 30, yy + 14), fill=0)
            d.ellipse(box(x + 1, yy - 1, x + 29, yy + 11), fill=255)
            d.ellipse(box(x + 7, yy + 1, x + 23, yy + 9), outline=0, width=SS)
    pile(28, 36, 4)
    pile(4, 47, 3)


def trash(d):
    d.rounded_rectangle(box(10, 13, 54, 20), 2 * SS, fill=255)
    d.rounded_rectangle(box(24, 6, 40, 15), 3 * SS, outline=255, width=4 * SS)
    d.polygon(pts((14, 23), (50, 23), (47, 58), (17, 58)), fill=255)
    for x in (23, 30, 37):
        d.rounded_rectangle(box(x, 28, x + 4, 53), 2 * SS, fill=0)


def gear(d):
    import math
    for i in range(8):
        a = math.pi * i / 4
        def at(r, t):
            return (32 + r * math.cos(a + t), 32 + r * math.sin(a + t))
        d.polygon(pts(at(18, -0.32), at(28, -0.2), at(28, 0.2), at(18, 0.32)), fill=255)
    d.ellipse(box(12, 12, 52, 52), fill=255)
    d.ellipse(box(23, 23, 41, 41), fill=0)


def dots(d):
    for x in (6, 25, 44):
        d.ellipse(box(x, 25, x + 14, 39), fill=255)


def menu_art():
    # 64x64 nine-slice: 16 px corners; a bright gold rim on a dark fill.
    n = 64 * SS
    im = Image.new("RGBA", (n, n))
    d = ImageDraw.Draw(im)
    for i, (col, inset) in enumerate((((0, 0, 0, 200), 0), ((122, 82, 24, 255), 1),
                                      ((232, 182, 84, 255), 1.75), ((96, 64, 20, 255), 3),
                                      ((13, 12, 11, 255), 4))):
        d.rounded_rectangle((inset * SS, inset * SS, n - 1 - inset * SS, n - 1 - inset * SS),
                            (10 - inset) * SS, fill=col)
    save(im, "MenuFrame")
    # The same frame drawn quietly: a category box.
    im = Image.new("RGBA", (n, n))
    d = ImageDraw.Draw(im)
    for col, inset in (((0, 0, 0, 160), 0), ((104, 92, 74, 255), 1),
                       ((9, 8, 8, 255), 2.5)):
        d.rounded_rectangle((inset * SS, inset * SS, n - 1 - inset * SS, n - 1 - inset * SS),
                            (6 - inset) * SS, fill=col)
    save(im, "BoxFrame")
    # Arrow on the top rim: the lower 4 px cover the rim under it.
    im = Image.new("RGBA", (n, n))
    d = ImageDraw.Draw(im)
    d.polygon(pts((4, 60), (32, 24), (60, 60)), fill=(122, 82, 24, 255))
    d.polygon(pts((6, 60), (32, 26.5), (58, 60)), fill=(232, 182, 84, 255))
    d.polygon(pts((10, 60), (32, 31.5), (54, 60)), fill=(96, 64, 20, 255))
    d.polygon(pts((11.5, 60), (32, 34), (52.5, 60)), fill=(13, 12, 11, 255))
    d.rectangle(box(11.5, 59.5, 52.5, 64), fill=(13, 12, 11, 255))
    save(im, "MenuArrow")
    # Fading divider and the title's ornament (line growing to a diamond).
    im = Image.new("RGBA", (256, 8), (200, 150, 66, 0))
    for x in range(256):
        a = int(150 * min(1, x / 40, (255 - x) / 40))
        for y in (3, 4):
            im.putpixel((x, y), (200, 150, 66, a))
    im.save(DST / "MenuLine.tga", format="TGA", compression="tga_rle")
    w, h = 128, 16
    im = Image.new("RGBA", (w * 4, h * 4), (226, 178, 88, 0))
    d = ImageDraw.Draw(im)
    for x in range(0, 112 * 4):
        a = int(255 * x / (112 * 4))
        d.line((x, 30, x, 33), fill=(226, 178, 88, a))
    d.polygon([(108 * 4, 32), (114 * 4, 14), (120 * 4, 32), (114 * 4, 50)], fill=(226, 178, 88, 255))
    im.resize((w, h), Image.LANCZOS).save(DST / "MenuOrnament.tga", format="TGA", compression="tga_rle")
    tinted("Chest", chest, (236, 176, 60), (70, 40, 8))
    tinted("Coins", coins, (240, 196, 84), (78, 50, 12))
    tinted("CoinsOff", coins, (136, 134, 130), (40, 40, 40))
    tinted("Trash", trash, (222, 60, 44), (66, 10, 8))
    tinted("Gear", gear, (236, 190, 92), (78, 50, 12))
    glyph("Dots", dots)


def pts(*xy):
    return [(x * SS, y * SS) for x, y in xy]


def box(a, b, c, d):
    return (a * SS, b * SS, c * SS, d * SS)


def search(d):
    d.ellipse(box(8, 8, 42, 42), outline=255, width=6 * SS)
    d.line(pts((38, 38), (55, 55)), fill=255, width=8 * SS)


def sort(d):
    d.polygon(pts((8, 24), (20, 8), (32, 24), (24, 24), (24, 54), (16, 54), (16, 24)), fill=255)
    d.polygon(pts((32, 40), (44, 56), (56, 40), (48, 40), (48, 10), (40, 10), (40, 40)), fill=255)


def stack(d):
    d.polygon(pts((32, 6), (58, 19), (32, 32), (6, 19)), fill=255)
    for y in (0, 12):
        d.polygon(pts((6, 30 + y), (32, 43 + y), (58, 30 + y), (58, 36 + y), (32, 49 + y), (6, 36 + y)), fill=255)


def use(d):
    d.line(pts((10, 34), (26, 50), (54, 14)), fill=255, width=10 * SS, joint="curve")


def link(d):
    d.rounded_rectangle(box(5, 22, 35, 42), 10 * SS, outline=255, width=6 * SS)
    d.rounded_rectangle(box(29, 22, 59, 42), 10 * SS, outline=255, width=6 * SS)


def move(d):
    d.rectangle(box(28, 14, 36, 50), fill=255)
    d.rectangle(box(14, 28, 50, 36), fill=255)
    d.polygon(pts((32, 3), (43, 17), (21, 17)), fill=255)
    d.polygon(pts((32, 61), (43, 47), (21, 47)), fill=255)
    d.polygon(pts((3, 32), (17, 21), (17, 43)), fill=255)
    d.polygon(pts((61, 32), (47, 21), (47, 43)), fill=255)


def star(d):
    import math
    p = []
    for i in range(10):
        r = 28 if i % 2 == 0 else 12
        a = math.pi * i / 5 - math.pi / 2
        p.append((32 + r * math.cos(a), 33 + r * math.sin(a)))
    d.polygon(pts(*p), fill=255)


def main():
    DST.mkdir(parents=True, exist_ok=True)

    slot_art()
    menu_art()
    for draw in (search, sort, stack, use, link, move, star):
        glyph(draw.__name__.capitalize(), draw)


if __name__ == "__main__":
    main()
