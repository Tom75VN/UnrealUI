"""Build the Quick Menu drawer art used by mobile/quickactions.lua.

Sources (tools/art/mobile/):
  quick-drawer-sheet.png  empty chrome parts on transparent pixels, derived
                          from the user's Quick Menu reference (2026-12-01)
  quick-actions.webp      the user's action icons on dark discs
  quick-actions-more.webp, quick-actions-enemy.webp
                          the user's other action glyphs, no discs
  faction-*.png           faction emblems (from unrealQuest's dialogue art)

Every part is cut on its measured solid edge and re-sliced to the aspect the
drawer draws it at, so corners never stretch. Sizes are in reference pixels:
the drawer is 587 x 1070 (the user's image, full screen height).

Usage: python -B tools/make_mobile_quick_drawer.py
"""
from pathlib import Path
import math

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "tools" / "art" / "mobile"
OUT = ROOT / "media" / "Textures" / "Mobile"
LANCZOS = Image.Resampling.LANCZOS


def load_sheet():
    """The sheet's faint fringe (alpha under ~50) carries stray colours."""
    sheet = np.array(Image.open(ART / "quick-drawer-sheet.png").convert("RGBA")).astype(float)
    sheet[..., 3] = np.clip((sheet[..., 3] - 50) / 205 * 255, 0, 255)
    return Image.fromarray(sheet.astype("uint8"), "RGBA")


def resize(image, size):
    """Premultiplied resize: transparent pixels never bleed their colour."""
    a = np.array(image.convert("RGBA")).astype("float32")
    alpha = a[..., 3:4] / 255.0
    bands = [Image.fromarray(band) for band in np.moveaxis(
        np.concatenate([a[..., :3] * alpha, a[..., 3:4]], axis=2), 2, 0)]
    out = np.stack([np.array(b.resize(size, LANCZOS)) for b in bands], axis=2)
    alpha = np.clip(out[..., 3:4], 0, 255) / 255.0
    rgb = np.where(alpha > 0.002, out[..., :3] / np.maximum(alpha, 0.002), 0)
    out = np.concatenate([np.clip(rgb, 0, 255), alpha * 255], axis=2)
    return Image.fromarray(out.round().astype("uint8"), "RGBA")


def slices(image, scale, size, left, right, top, bottom):
    """Uniform `scale`, then stretch only the middle to reach `size`."""
    w, h = round(image.width * scale), round(image.height * scale)
    image = resize(image, (w, h))
    out = Image.new("RGBA", size)
    xs = ((0, left, 0, left), (left, w - right, left, size[0] - right),
          (w - right, w, size[0] - right, size[0]))
    ys = ((0, top, 0, top), (top, h - bottom, top, size[1] - bottom),
          (h - bottom, h, size[1] - bottom, size[1]))
    for x0, x1, dx0, dx1 in xs:
        for y0, y1, dy0, dy1 in ys:
            if x1 <= x0 or y1 <= y0 or dx1 <= dx0 or dy1 <= dy0:
                continue
            part = image.crop((x0, y0, x1, y1))
            if part.size != (dx1 - dx0, dy1 - dy0):
                part = resize(part, (dx1 - dx0, dy1 - dy0))
            out.paste(part, (dx0, dy0))
    return out


def save(name, image, size):
    path = OUT / (name + ".tga")
    resize(image, size).save(path, format="TGA", compression="tga_rle")
    print("wrote %s" % path.name)


def panel(sheet):
    # 2x reference pixels. The bottom gold line sits 20 px above the screen
    # edge; everything outside the frame is the panel's own near-black.
    out = Image.new("RGBA", (1174, 2140), (17, 17, 17, 255))
    art = slices(sheet.crop((83, 21, 632, 862)), 2.3, (1174, 2122), 190, 190, 190, 190)
    out.alpha_composite(art, (0, 0))
    out.putalpha(255)
    save("quick-drawer-panel", out, (512, 1024))
    # The shortcut list (mobile/quickpicker.lua), 420 wide.
    out = Image.new("RGBA", (840, 2140), (17, 17, 17, 255))
    art = slices(sheet.crop((83, 21, 632, 862)), 2.3, (840, 2122), 190, 190, 190, 190)
    out.alpha_composite(art, (0, 0))
    out.putalpha(255)
    save("quick-drawer-list-panel", out, (512, 1024))


def boxed(sheet, box, scale, size, caps, pad):
    """A part whose solid edge fills `size`, with `pad` left for its glow."""
    x0, y0, x1, y1 = box
    margin = pad / scale
    part = sheet.crop((round(x0 - margin), round(y0 - margin),
                       round(x1 + margin), round(y1 + margin)))
    return slices(part, scale, (size[0] + 2 * pad, size[1] + 2 * pad),
                  caps[0] + pad, caps[0] + pad, caps[1] + pad, caps[1] + pad)


def soften(image):
    """The resting button's rim is greyer and quieter than the sheet's."""
    a = np.array(image).astype(float)
    grey = a[..., :3].mean(axis=2, keepdims=True)
    a[..., :3] = (grey + (a[..., :3] - grey) * 0.5) * 0.85
    a[..., :3] = np.clip(a[..., :3] + 3, 0, 255)
    return Image.fromarray(a.round().astype("uint8"), "RGBA")


def chrome(sheet):
    # Shortcut buttons: 259 x 102 with a 5 px glow margin, at 2x.
    for name, box in (("quick-drawer-button", (718, 49, 1424, 214)),
                      ("quick-drawer-button-selected", (717, 247, 1424, 414))):
        scale = 204.0 / (box[3] - box[1])
        part = boxed(sheet, box, scale, (518, 204), (70, 60), 10)
        if name == "quick-drawer-button":
            part = soften(part)
        save(name, part, (512, 256))
    # A chosen row of the shortcut list: 368 x 52.
    box = (717, 247, 1424, 414)
    save("quick-drawer-list-selected",
         boxed(sheet, box, 104.0 / 167, (736, 104), (50, 40), 10), (512, 128))
    # The tab bar is one empty bar; the selected tab covers its half.
    box = (734, 448, 1415, 546)
    save("quick-drawer-tab", boxed(sheet, box, 126.0 / 98, (1060, 126), (90, 50), 8), (1024, 128))
    box = (730, 575, 1416, 675)
    save("quick-drawer-tab-selected",
         boxed(sheet, box, 136.0 / 100, (526, 136), (100, 60), 8), (512, 128))
    tab_third(sheet)
    box = (1509, 79, 1652, 214)
    save("quick-drawer-close", boxed(sheet, box, 1.0, (142, 136), (50, 50), 6), (128, 128))
    box = (1513, 584, 1650, 649)
    save("quick-drawer-toggle-on", boxed(sheet, box, 1.0, (137, 65), (40, 25), 4), (128, 64))
    box = (1513, 496, 1650, 561)
    save("quick-drawer-toggle-off", boxed(sheet, box, 1.0, (137, 65), (40, 25), 4), (128, 64))


def tab_third(sheet):
    """The selected tab over one of three: 183 x 80, sliced so the ends keep."""
    box = (730, 575, 1416, 675)
    save("quick-drawer-tab-selected-third",
         boxed(sheet, box, 136.0 / 100, (350, 136), (100, 60), 8), (512, 128))


def line():
    """A thin gold rule, bright in the middle, gone at both ends."""
    w, h = 512, 8
    out = np.zeros((h, w, 4))
    out[..., :3] = (186, 138, 62)
    x = np.abs(np.linspace(-1, 1, w))
    fade = np.clip((1 - x) / 0.55, 0, 1) ** 0.8
    for y, k in ((2, 0.22), (3, 1.0), (4, 0.8), (5, 0.22)):
        out[y, :, 3] = 255 * k * fade
    image = Image.fromarray(out.round().astype("uint8"), "RGBA")
    image.save(OUT / "quick-drawer-line.tga", format="TGA", compression="tga_rle")
    print("wrote quick-drawer-line.tga")


def diamond(sheet):
    part = sheet.crop((1088, 713, 1134, 759))
    mask = Image.new("L", (46 * 4, 46 * 4))
    ImageDraw.Draw(mask).polygon([(92, 8), (176, 92), (92, 176), (8, 92)], fill=255)
    a = np.array(part)
    a[..., 3] = np.minimum(a[..., 3], np.array(mask.resize((46, 46), LANCZOS)))
    save("quick-drawer-diamond", Image.fromarray(a, "RGBA"), (32, 32))


# Disc centres in quick-actions.webp, in its own reading order.
ICONS = {
    "follow": (231, 233), "assist": (667, 233),
    "nearest-friend": (1104, 233), "look-back": (1540, 233),
    "enemy-plates": (230, 660), "sit": (666, 660),
    "walk": (1103, 660), "autorun": (1540, 660),
}
HALF = 160


def icons():
    """The gold glyphs without their discs: opacity from the gold itself."""
    src = np.array(Image.open(ART / "quick-actions.webp").convert("RGB")).astype(float)
    for name, (cx, cy) in ICONS.items():
        cut = src[cy - HALF:cy + HALF, cx - HALF:cx + HALF]
        red = cut[..., 0]
        alpha = np.clip((red - 62) / 120.0, 0, 1)
        back = np.array((32.0, 28.0, 24.0))
        safe = np.maximum(alpha[..., None], 0.05)
        rgb = np.clip((cut - (1 - alpha[..., None]) * back) / safe, 0, 255)
        out = np.concatenate([rgb, alpha[..., None] * 255], axis=2)
        save("quick-drawer-icon-" + name,
             Image.fromarray(out.round().astype("uint8"), "RGBA"), (128, 128))


# The user's other glyphs (2026-12-01, transparent): file and bounding box.
MORE = {
    "friend-plates": ("quick-actions-more.webp", (43, 221, 375, 440)),
    "sheathe": ("quick-actions-more.webp", (460, 148, 746, 504)),
    "top-down": ("quick-actions-more.webp", (1629, 165, 1969, 497)),
    "last-enemy": ("quick-actions-enemy.webp", (156, 161, 660, 839)),
    "previous-enemy": ("quick-actions-enemy.webp", (889, 147, 1438, 820)),
}


def blank_disc():
    """The eight round icons' own disc, with the gold left out.

    The mirrored discs help; what gold still covers takes the disc's centre
    colour, and a blur inside the rim hides the seams.
    """
    discs = []
    for name in ICONS:
        a = np.array(Image.open(OUT / ("qa-%s.tga" % name)).convert("RGBA")).astype(float)
        edge = a[..., 3].copy()
        a[(a[..., 0] - a[..., 2]) > 22] = np.nan
        discs += [a, a[:, ::-1]]
    stack = np.stack(discs)
    gold = np.isnan(stack).all(axis=0)
    stack[:, gold] = 0
    disc = np.nanmedian(stack, axis=0)
    disc[gold[..., 0]] = (30, 26, 22, 255)
    disc[..., 3] = edge
    image = Image.fromarray(disc.round().astype("uint8"), "RGBA")
    soft = image.filter(ImageFilter.GaussianBlur(7))
    mask = Image.new("L", image.size)
    ImageDraw.Draw(mask).ellipse((16, 16, image.width - 16, image.height - 16), fill=255)
    image.paste(soft, (0, 0), mask.filter(ImageFilter.GaussianBlur(4)))
    return image


def more_icons():
    """Drawer glyphs, and the same on the round disc for a pinned slot."""
    disc = blank_disc()
    for name, (source, box) in MORE.items():
        glyph = Image.open(ART / source).convert("RGBA").crop(box)
        side = max(glyph.size)
        for share, size, back in ((0.80, 128, None), (0.60, 256, disc)):
            scale = size * share / side
            w, h = round(glyph.width * scale), round(glyph.height * scale)
            out = back.copy() if back else Image.new("RGBA", (size, size))
            out.alpha_composite(resize(glyph, (w, h)), ((size - w) // 2, (size - h) // 2))
            save(("qa-" if back else "quick-drawer-icon-") + name, out, (size, size))


def active_icons():
    """An active HUD action: dark glyph on a lit gold disc, and its halo."""
    s = 1024
    yy, xx = np.mgrid[0:s, 0:s]
    d = np.hypot(xx - (s - 1) / 2, yy - (s - 1) / 2) / (s / 2)
    light = np.hypot(xx - s * 0.5, yy - s * 0.36) / (s * 0.66)
    k = np.clip(light, 0, 1)[..., None] ** 1.3
    disc = np.zeros((s, s, 4))
    disc[..., :3] = (np.array((255, 226, 128)) * (1 - k) + np.array((214, 140, 26)) * k)
    # Darker towards the rim, so the ring still reads.
    disc[..., :3] *= (1 - 0.45 * np.clip((d - 0.80) / 0.2, 0, 1) ** 1.5)[..., None]
    disc[..., 3] = 255 * np.clip((0.99 - d) / 0.008, 0, 1)
    disc = resize(Image.fromarray(np.clip(disc, 0, 255).round().astype("uint8"), "RGBA"),
                  (256, 256))
    for name in list(ICONS) + list(MORE):
        glyph = Image.open(OUT / ("quick-drawer-icon-%s.tga" % name)).convert("RGBA")
        # The round icons' glyph size: 0.60 of the disc (0.80 in these files).
        side = round(256 * (0.62 / 0.80))
        mask = glyph.getchannel("A").resize((side, side), LANCZOS)
        ink = Image.new("RGBA", (side, side), (46, 26, 4, 255))
        ink.putalpha(mask)
        shine = Image.new("RGBA", (side, side), (255, 240, 180, 255))
        shine.putalpha(mask.point(lambda v: int(v * 0.55)))
        out = disc.copy()
        at = (256 - side) // 2
        out.alpha_composite(shine, (at, at + 2))
        out.alpha_composite(ink, (at, at))
        save("qa-%s-on" % name, out, (256, 256))

    # Halo: the disc it surrounds ends at 0.62 of the half side.
    s = 256
    yy, xx = np.mgrid[0:s, 0:s]
    d = np.hypot(xx - (s - 1) / 2, yy - (s - 1) / 2) / (s / 2)
    halo = np.zeros((s, s, 4))
    halo[..., :3] = (255, 190, 60)
    halo[..., 3] = 255 * 0.85 * np.clip((1 - d) / 0.38, 0, 1) ** 2.0
    # Hollow under the ring and the disc.
    halo[..., 3] *= np.clip((d - 0.64) / 0.04, 0, 1)
    Image.fromarray(halo.round().astype("uint8"), "RGBA").save(
        OUT / "qa-active-halo.tga", format="TGA", compression="tga_rle")
    print("wrote qa-active-halo.tga")


def gear():
    s, teeth = 1024, 8
    c = s / 2
    mask = Image.new("L", (s, s))
    draw = ImageDraw.Draw(mask)
    points = []
    for n in range(teeth):
        mid = 2 * math.pi * n / teeth
        for da, r in ((-0.25, 0.36), (-0.15, 0.485), (0.15, 0.485), (0.25, 0.36)):
            points.append((c + s * r * math.sin(mid + da), c - s * r * math.cos(mid + da)))
    draw.polygon(points, fill=255)
    r = s * 0.375
    draw.ellipse((c - r, c - r, c + r, c + r), fill=255)
    r = s * 0.205
    draw.ellipse((c - r, c - r, c + r, c + r), fill=0)
    out = np.zeros((s, s, 4))
    t = np.linspace(0, 1, s)[:, None]
    for n, (top, bottom) in enumerate(((186, 132), (140, 94), (74, 44))):
        out[..., n] = top + (bottom - top) * t
    out[..., 3] = np.array(mask)
    save("quick-drawer-gear", Image.fromarray(out.round().astype("uint8"), "RGBA"), (64, 64))


def emblems():
    """Plain grey emblems: the drawer sets how faint they are."""
    for faction in ("horde", "alliance"):
        a = np.array(Image.open(ART / ("faction-%s.png" % faction)).convert("RGBA")).astype(float)
        a[..., :3] = 255
        a[..., 3] = np.clip(a[..., 3] / max(1.0, np.percentile(a[..., 3], 99)) * 255, 0, 255)
        image = Image.fromarray(a.round().astype("uint8"), "RGBA")
        image = image.crop(image.getchannel("A").getbbox())
        side = max(image.size)
        square = Image.new("RGBA", (side, side), (255, 255, 255, 0))
        square.paste(image, ((side - image.width) // 2, (side - image.height) // 2))
        save("quick-drawer-" + faction, square, (128, 128))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    sheet = load_sheet()
    panel(sheet)
    chrome(sheet)
    line()
    diamond(sheet)
    icons()
    more_icons()
    active_icons()
    gear()
    emblems()


if __name__ == "__main__":
    main()
