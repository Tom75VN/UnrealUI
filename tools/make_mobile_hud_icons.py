"""Jump / target icons for the mobile touch HUD (mobile/roundbuttons.lua).

Target: right disc of tools/art/mobile/hud-jump-target.webp (two dark discs
on a transparent canvas; user art 2026-12-01). Jump: tools/art/mobile/
hud-jump.webp (one disc; user art 2026-12-01, replaces the left disc).
Each disc is cropped to its opaque box, stretched to a square, and re-cut
to a clean circle so its soft edge stays under the spell ring.
  hud-jump.tga   256x256 (JumpButton)
  hud-target.tga 256x256 (NearestTargetButton)

Usage: python -B tools/make_mobile_hud_icons.py
"""
import math
from pathlib import Path
from PIL import Image

ART = Path(__file__).resolve().parent / "art" / "mobile"
SRC = ART / "hud-jump-target.webp"
JUMP = ART / "hud-jump.webp"
DIR = Path(__file__).resolve().parent.parent / "media" / "Textures" / "Mobile"
SIZE = 256
EDGE = 0.985  # mask radius share: trims the anti-aliased white rim


def disc_box(img, x0, x1):
    alpha = img.crop((x0, 0, x1, img.height)).split()[3]
    box = alpha.point(lambda v: 255 if v > 128 else 0).getbbox()
    return (box[0] + x0, box[1], box[2] + x0, box[3])


def round_cut(img):
    img = img.resize((SIZE, SIZE), Image.LANCZOS).convert("RGBA")
    c = SIZE / 2.0
    r = c * EDGE
    px = img.load()
    for y in range(SIZE):
        for x in range(SIZE):
            d = math.hypot(x + 0.5 - c, y + 0.5 - c)
            cover = max(0.0, min(1.0, r - d + 0.5))
            p = px[x, y]
            px[x, y] = (p[0], p[1], p[2], int(round(p[3] * cover)))
    return img


def main():
    pair = Image.open(SRC).convert("RGBA")
    jump = Image.open(JUMP).convert("RGBA")
    for name, src, (x0, x1) in (("hud-jump", jump, (0, jump.width)),
                                ("hud-target", pair, (pair.width // 2, pair.width))):
        box = disc_box(src, x0, x1)
        out = round_cut(src.crop(box))
        out.save(DIR / (name + ".tga"), format="TGA", compression="tga_rle")
        print("wrote %s.tga from box %s" % (name, box))


if __name__ == "__main__":
    main()
