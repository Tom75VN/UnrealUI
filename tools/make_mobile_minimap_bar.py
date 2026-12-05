"""Minimap zone bar and map frame for the mobile HUD (mobile/minimap.lua).

  minimap-bar-open.tga      256x64  cut-corner plate, drawn in three slices
  minimap-bar-closed.tga    256x64  rounded plate, same slices
  minimap-bar-arrow-up.tga  64x64   gold chevron; -down is its mirror
  minimap-gold-frame.tga    256x256 plain gold map frame

CAP (slice width) and the frame's outer edge must match mobile/minimap.lua.

Usage: python -B tools/make_mobile_minimap_bar.py
"""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from make_mobile_spell_rings import DIR, bleed

S = 4
W, H = 256, 64
CAP = 40
EDGE = 3        # transparent margin, holds the drop shadow
LINE = 4        # rim thickness


def gradient(w, h, top, bottom):
    t = np.linspace(0, 1, h)[:, None, None]
    rgb = np.array(top)[None, None, :] * (1 - t) + np.array(bottom)[None, None, :] * t
    return Image.fromarray(np.broadcast_to(rgb, (h, w, 3)).round().astype("uint8"))


def plate(inset, rounded):
    mask = Image.new("L", (W * S, H * S), 0)
    d = ImageDraw.Draw(mask)
    a = (EDGE + inset) * S
    x1, y1 = W * S - 1 - a, H * S - 1 - a
    if rounded:
        d.rounded_rectangle((a, a, x1, y1), radius=(y1 - a) // 2, fill=255)
    else:
        c = (12 - inset * 0.4) * S
        d.polygon([(a + c, a), (x1 - c, a), (x1, a + c), (x1, y1 - c),
                   (x1 - c, y1), (a + c, y1), (a, y1 - c), (a, a + c)], fill=255)
    return mask.resize((W, H), Image.LANCZOS)


def bar(rounded):
    outer, inner = plate(0, rounded), plate(LINE, rounded)
    out = Image.new("RGBA", (W, H))
    shadow = outer.filter(ImageFilter.GaussianBlur(1.6))
    out.alpha_composite(Image.merge("RGBA", [Image.new("L", (W, H), 0)] * 3 + [shadow]))
    rim = gradient(W, H, (176, 138, 88), (118, 80, 38))
    rim.putalpha(outer)
    out.alpha_composite(rim)
    # A dark seam between the rim and the fill.
    seam = Image.new("RGB", (W, H), (10, 8, 6))
    seam.putalpha(inner)
    out.alpha_composite(seam)
    if rounded:
        fill = gradient(W, H, (30, 27, 24), (20, 17, 15))
    else:
        fill = gradient(W, H, (48, 46, 43), (14, 13, 12))
    fill.putalpha(plate(LINE + 1.5, rounded))
    out.alpha_composite(fill)
    return out


def arrow():
    n = 64
    mask = Image.new("L", (n * S, n * S), 0)
    d = ImageDraw.Draw(mask)
    pts = [(x * S, y * S) for x, y in
           ((32, 15), (59, 41), (52, 48), (32, 29), (12, 48), (5, 41))]
    d.polygon(pts, fill=255)
    mask = mask.resize((n, n), Image.LANCZOS)
    out = Image.new("RGBA", (n, n))
    shadow = mask.filter(ImageFilter.GaussianBlur(2))
    out.alpha_composite(Image.merge("RGBA", [Image.new("L", (n, n), 0)] * 3 + [shadow]))
    gold = gradient(n, n, (255, 214, 110), (206, 138, 40))
    gold.putalpha(mask)
    out.alpha_composite(gold)
    return out


def frame():
    n = 256
    out = Image.new("RGBA", (n, n))
    d = ImageDraw.Draw(out)
    # (inset, colour), outside in: dark edge, lit gold, deep gold, inner shadow.
    rings = [(0, (20, 14, 6, 200)), (1, (112, 80, 34, 255)), (2, (226, 190, 108, 255)),
             (3, (214, 172, 84, 255)), (4, (150, 108, 44, 255)), (5, (70, 46, 16, 255)),
             (6, (0, 0, 0, 120)), (7, (0, 0, 0, 70)), (8, (0, 0, 0, 34))]
    for i, colour in rings:
        d.rectangle((i, i, n - 1 - i, n - 1 - i), outline=colour)
    return out


def save(img, name):
    bleed(img).save(DIR / (name + ".tga"), format="TGA", compression="tga_rle")
    print("wrote %s.tga %dx%d" % (name, img.width, img.height))


def main():
    save(bar(False), "minimap-bar-open")
    save(bar(True), "minimap-bar-closed")
    up = arrow()
    save(up, "minimap-bar-arrow-up")
    save(up.transpose(Image.FLIP_TOP_BOTTOM), "minimap-bar-arrow-down")
    save(frame(), "minimap-gold-frame")


if __name__ == "__main__":
    main()
