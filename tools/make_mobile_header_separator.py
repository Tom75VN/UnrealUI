"""Header separator of the mobile windows (mobile/professions.lua, user
request 2026-12-05): a thin vertical gold line between a header's title and
its subtitle, fading out at its top and bottom.

Drawn here, not imported: the line's gold runs from the light middle to the
darker ends of mobile/spellbook-stat-separator.tga; a faint glow column on
each side softens it. The fade is baked into the alpha, so the window draws
the whole canvas with no gradient call.
  media/Textures/Mobile/ui/mobile-header-separator.tga  32 x 256

Usage: python -B tools/make_mobile_header_separator.py
"""
from pathlib import Path

from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "media" / "Textures" / "Mobile" / "ui" / "mobile-header-separator.tga"
WIDTH, HEIGHT = 32, 256
# Columns of the line: core (2 texels, full alpha) and glow beside it.
CORE = (15, 16)
GLOW = ((14, 0.35), (17, 0.35), (13, 0.12), (18, 0.12))
LIGHT = (232, 204, 120)   # middle of the line
DARK = (170, 122, 40)     # its ends
FADE = 0.38               # share of the height faded at each end


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def main():
    image = Image.new("RGBA", (WIDTH, HEIGHT), (0, 0, 0, 0))
    for y in range(HEIGHT):
        v = (y + 0.5) / HEIGHT
        edge = min(v, 1 - v)                 # 0 at an end, 0.5 in the middle
        alpha = smooth(edge / FADE)
        mix = smooth(edge / 0.5)             # light in the middle
        colour = tuple(round(DARK[i] + (LIGHT[i] - DARK[i]) * mix) for i in range(3))
        for x in CORE:
            image.putpixel((x, y), colour + (round(255 * alpha),))
        for x, share in GLOW:
            image.putpixel((x, y), colour + (round(255 * alpha * share),))
    image.save(OUT)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
