"""Gold category glyphs of the mobile Emotes window (mobile/emotes.lua).

  Mobile/mobile-emote-icons.tga  1024x256, 128 cells, 8 a row:
    all, favorites, greetings, positive, social, actions, combat, other,
    then (second row) the header emblem's waving hand.

Social, Actions and Combat are the gold glyphs of the Quick Menu's Follow,
Autorun and Assist buttons, lifted off their dark discs; the rest is drawn
here. Keep the cell order in step with EM.ICONS.

Usage: python -B tools/make_mobile_emote_icons.py
"""
import math

from PIL import Image, ImageChops, ImageDraw

from make_mobile_spell_rings import DIR

CELL = 128
SUPER = 4
GOLD_TOP = (255, 214, 118)
GOLD_BOTTOM = (226, 164, 55)


def gold(mask):
    """The mask filled with the Quick Menu glyphs' vertical gold ramp."""
    ramp = Image.new("RGBA", mask.size)
    draw = ImageDraw.Draw(ramp)
    height = mask.size[1]
    for y in range(height):
        t = y / (height - 1)
        colour = tuple(int(a + (b - a) * t) for a, b in zip(GOLD_TOP, GOLD_BOTTOM))
        draw.line((0, y, mask.size[0], y), fill=colour + (255,))
    ramp.putalpha(mask)
    return ramp


def drawn(paint):
    """A glyph painted in a 100x100 box, supersampled."""
    side = CELL * SUPER
    mask = Image.new("L", (side, side), 0)
    k = side / 100.0

    def box(*values):
        return [v * k for v in values]

    paint(ImageDraw.Draw(mask), box, k)
    return gold(mask.resize((CELL, CELL), Image.LANCZOS))


def grid(draw, box, k):
    for x in (16, 54):
        for y in (16, 54):
            draw.rounded_rectangle(box(x, y, x + 30, y + 30), radius=6 * k, fill=255)


def star(draw, box, k):
    points = []
    for n in range(10):
        radius = 42 if n % 2 == 0 else 18
        angle = math.radians(-90 + n * 36)
        points.append(((50 + radius * math.cos(angle)) * k, (53 + radius * math.sin(angle)) * k))
    draw.polygon(points, fill=255)


def bubble(draw, box, k):
    draw.ellipse(box(10, 14, 90, 76), fill=255)
    draw.polygon([(24 * k, 60 * k), (16 * k, 90 * k), (48 * k, 73 * k)], fill=255)
    for x in (32, 50, 68):
        draw.ellipse(box(x - 6, 39, x + 6, 51), fill=0)


def heart(draw, box, k):
    draw.ellipse(box(10, 16, 54, 60), fill=255)
    draw.ellipse(box(46, 16, 90, 60), fill=255)
    draw.polygon([(14 * k, 49 * k), (86 * k, 49 * k), (50 * k, 90 * k)], fill=255)


def dots(draw, box, k):
    for x in (22, 50, 78):
        draw.ellipse(box(x - 11, 39, x + 11, 61), fill=255)


def hand(draw, box, k):
    def finger(x0, y0, x1, y1, width):
        draw.line(box(x0, y0, x1, y1), fill=255, width=int(width * k))
        for x, y in ((x0, y0), (x1, y1)):
            r = width / 2
            draw.ellipse(box(x - r, y - r, x + r, y + r), fill=255)

    finger(40, 60, 34, 24, 12)
    finger(51, 58, 50, 15, 12)
    finger(62, 59, 66, 19, 12)
    finger(70, 63, 80, 33, 11)
    finger(41, 73, 20, 52, 13)
    draw.ellipse(box(33, 46, 76, 90), fill=255)
    # The two motion arcs of a wave.
    draw.arc(box(2, 4, 48, 50), 175, 250, fill=255, width=int(5 * k))
    draw.arc(box(54, 48, 98, 96), 0, 70, fill=255, width=int(5 * k))


def lifted(name):
    """The gold glyph of a Quick Menu button, without its dark disc."""
    src = Image.open(DIR / (name + ".tga")).convert("RGBA")
    r, g, b, a = src.split()
    warm = ImageChops.subtract(r, b).point(lambda v: max(0, min(255, (v - 40) * 4)))
    bright = r.point(lambda v: max(0, min(255, (v - 90) * 4)))
    mask = ImageChops.multiply(ImageChops.multiply(warm, bright), a)
    glyph = src.copy()
    glyph.putalpha(mask)
    glyph = glyph.crop(mask.getbbox())
    scale = (CELL * 0.86) / max(glyph.size)
    glyph = glyph.resize((round(glyph.width * scale), round(glyph.height * scale)), Image.LANCZOS)
    out = Image.new("RGBA", (CELL, CELL), GOLD_TOP + (0,))
    out.paste(glyph, ((CELL - glyph.width) // 2, (CELL - glyph.height) // 2))
    return out


def main():
    cells = [
        drawn(grid), drawn(star), drawn(bubble), drawn(heart),
        lifted("qa-follow"), lifted("qa-autorun"), lifted("qa-assist"), drawn(dots),
        drawn(hand),
    ]
    sheet = Image.new("RGBA", (CELL * 8, CELL * 2), GOLD_TOP + (0,))
    for n, cell in enumerate(cells):
        sheet.paste(cell, ((n % 8) * CELL, (n // 8) * CELL))
    sheet.save(DIR / "mobile-emote-icons.tga", format="TGA", compression="tga_rle")
    print("wrote mobile-emote-icons.tga %dx%d" % sheet.size)


if __name__ == "__main__":
    main()
