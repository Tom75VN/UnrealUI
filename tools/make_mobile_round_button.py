"""Round action-button art for the mobile touch HUD (mobile/roundbuttons.lua).

All files are 256x256, centred discs on the icon's square
(the rings come from make_mobile_spell_rings.py):
  actionbutton-pushed     dark disc (pressed state)
  actionbutton-highlight  faint white disc (hover / last tap)
  actionbutton-checked    gold inner glow (active action, equipped border)
  actionbutton-flash      red disc (auto-attack flash)

The icon disc itself is drawn at 0.9375 of the radius (30/32), under the
ring's inner edge (0.875), so the stepped strip edge is always covered.

Usage: python -B tools/make_mobile_round_button.py
"""
import math
from pathlib import Path
from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "media" / "Textures" / "Mobile"
SIZE = 256
SS = 4
R = SIZE / 2.0
RING_IN = 0.875
DISC = 0.9375


def render(shade):
    """shade(d, y) -> (r, g, b, a) with d = radius fraction, y = 0 top..1 bottom."""
    img = Image.new("RGBA", (SIZE, SIZE))
    px = img.load()
    for py in range(SIZE):
        for pxi in range(SIZE):
            acc = [0.0, 0.0, 0.0, 0.0]
            for sy in range(SS):
                for sx in range(SS):
                    x = pxi + (sx + 0.5) / SS
                    y = py + (sy + 0.5) / SS
                    d = math.hypot(x - R, y - R) / R
                    c = shade(d, y / SIZE)
                    a = c[3]
                    acc[0] += c[0] * a
                    acc[1] += c[1] * a
                    acc[2] += c[2] * a
                    acc[3] += a
            n = SS * SS
            a = acc[3] / n
            if a > 0:
                px[pxi, py] = (int(acc[0] / acc[3]), int(acc[1] / acc[3]),
                               int(acc[2] / acc[3]), int(round(a * 255)))
            else:
                px[pxi, py] = (0, 0, 0, 0)
    return img


def disc(color, alpha, soft=0.0):
    def shade(d, _y):
        if d > DISC:
            return (0, 0, 0, 0)
        a = alpha
        if soft > 0:
            a = alpha * (0.55 + 0.45 * (1.0 - d / DISC))
        return color + (a,)
    return shade


def glow(d, _y):
    if d > RING_IN or d < 0.62:
        return (0, 0, 0, 0)
    t = (d - 0.62) / (RING_IN - 0.62)
    return (255, 214, 96, 0.95 * t * t)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    files = {
        "actionbutton-pushed": disc((0, 0, 0), 0.45),
        "actionbutton-highlight": disc((255, 255, 255), 0.22, soft=1.0),
        "actionbutton-checked": glow,
        "actionbutton-flash": disc((220, 30, 20), 0.55),
    }
    for name, shade in files.items():
        render(shade).save(OUT / (name + ".tga"), format="TGA", compression="tga_rle")
        print("wrote", name + ".tga")


if __name__ == "__main__":
    main()
