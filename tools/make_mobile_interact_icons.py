"""Interaction icons for the mobile interact button (mobile/interactbutton.lua).

Each user-supplied 130px source in tools/art/mobile/interact/ is scaled to a
128px TGA: interact-<name>.tga from Pointer_<name>_on.png.

The NPC dialogue (mobile/gossip.lua) draws the same art without the pointer
triangle in its top-left corner, centred: gossip-<name>.tga (gossip-mail.tga is
the mailbox window's portrait, mobile/mail.lua). Its row divider,
gossip-separator.tga, is the mobile map menu's vertical separator with both
ends faded.

Usage: python -B tools/make_mobile_interact_icons.py
"""
from PIL import Image, ImageFilter

from make_mobile_spell_rings import DIR, SRC, bleed

SIZE = 128
# Names the NPC dialogue draws.
GOSSIP = ("buy", "flightmaster", "interact", "lootall", "mail", "quest",
          "questturnin", "speak", "trainer")
# Drawn by the dialogue only: no interact button art.
GOSSIP_ONLY = ("questturnin",)
SOLID = 8       # alpha above this belongs to a shape
MARGIN = 3      # source pixels cleared around the pointer, for its soft edge
FADE = 0.25     # share of the divider's height that fades at each end


def pointer_pixels(alpha):
    """The connected shape that starts nearest the top-left corner."""
    width, height = alpha.size
    px = alpha.load()
    corner = sorted(((x, y) for x in range(width // 4)
                     for y in range(height // 4)), key=lambda p: p[0] + p[1])
    start = next(p for p in corner if px[p] > SOLID)
    seen, todo = {start}, [start]
    while todo:
        x, y = todo.pop()
        for nx in (x - 1, x, x + 1):
            for ny in (y - 1, y, y + 1):
                if (0 <= nx < width and 0 <= ny < height
                        and (nx, ny) not in seen and px[nx, ny] > SOLID):
                    seen.add((nx, ny))
                    todo.append((nx, ny))
    # Joined to the icon: a flood fill would take the icon with it.
    if max(x + y for x, y in seen) > width * 0.6:
        raise SystemExit("pointer touches the icon")
    return seen


def without_pointer(source):
    """The icon alone, centred on a square canvas."""
    art = source.copy()
    alpha = art.getchannel("A")
    shape = Image.new("L", art.size, 0)
    for point in pointer_pixels(alpha):
        shape.putpixel(point, 255)
    shape = shape.filter(ImageFilter.MaxFilter(MARGIN * 2 + 1))
    art.paste((0, 0, 0, 0), (0, 0), shape)
    box = art.getchannel("A").point(lambda a: 255 if a > SOLID else 0).getbbox()
    art = art.crop(box)
    side = max(art.size) + 4
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(art, ((side - art.width) // 2, (side - art.height) // 2))
    return canvas


def write(source, name):
    # Premultiplied resize, so see-through pixels add no colour fringe.
    art = source.convert("RGBa")
    out = art.resize((SIZE, SIZE), Image.LANCZOS).convert("RGBA")
    bleed(out).save(DIR / (name + ".tga"), format="TGA",
                    compression="tga_rle")
    print("wrote %s.tga %dx%d" % (name, SIZE, SIZE))


def separator():
    art = Image.open(DIR / "worldmap" /
                     "uui-mobilemap-menu-separator-vertical.tga").convert("RGBA")
    width, height = art.size
    px = art.load()
    for y in range(height):
        t = min(1.0, min(y, height - 1 - y) / (height * FADE))
        keep = t * t * (3 - 2 * t)
        for x in range(width):
            r, g, b, a = px[x, y]
            px[x, y] = (r, g, b, round(a * keep))
    art.save(DIR / "gossip-separator.tga", format="TGA", compression="tga_rle")
    print("wrote gossip-separator.tga %dx%d" % (width, height))


def main():
    separator()
    for path in sorted((SRC / "interact").glob("Pointer_*_on.png")):
        name = path.stem[len("Pointer_"):-len("_on")]
        source = Image.open(path).convert("RGBA")
        if name not in GOSSIP_ONLY:
            write(source, "interact-" + name)
        if name in GOSSIP:
            write(without_pointer(source), "gossip-" + name)


if __name__ == "__main__":
    main()
