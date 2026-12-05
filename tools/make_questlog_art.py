"""Builds the Quest Log's category art (modules/questlogdesign.lua).

UnrealQuest's own files keep their left half transparent for the mobile
journal's text, so they cover only half of the desktop details page. These are
cut from the same masters for this page: wider, squeezed a little, warmed to
the parchment and faded out on every side. The fade along the top and right is
taken from the page art itself, so its torn edge and shading stay visible.

    python -B tools/make_questlog_art.py [--preview DIR]

Reads  UUI_QUESTLOG_ART_SOURCE (the masters) and UnrealQuest's shipped art keys
Writes media/Textures/modern-wow/questlog-art/uuiql-<name>.blp (BLP2 DXT5, full
       mip chain, textures.addon_blp2_dxt5_map_tiles_supported) and
       core/questlogart.lua, the list of keys that have a file: a missing
       texture cannot be detected on this client
       (textures.gettexture_echoes_missing_path).
"""

import glob
import io
import os
import struct
import sys

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = os.environ.get("UUI_QUESTLOG_ART_SOURCE",
                        "D:/Development/unrealQuest_Data/Zones-Image")
KEYS = os.path.join(ROOT, "..", "unrealQuest", "media", "Textures", "QuestLog")
OUT = os.path.join(ROOT, "media", "Textures", "modern-wow", "questlog-art")
INDEX = os.path.join(ROOT, "core", "questlogart.lua")
UI = os.path.join(ROOT, "media", "Textures", "modern-wow", "ui")

# UnrealQuest's category folder -> the folder holding its masters.
FOLDERS = {
    "Zones": "Masters", "Classes": "#Classes/Masters",
    "Dungeons": "#Dungeons/Masters", "Profession": "#Profession/Masters",
    "Raids": "#Raids/Masters",
}

# Masters filed under another name.
MASTER_NAMES = {
    "silverpine-forest": "silverpine-forest.png",
    # Both wings are one area; UnrealQuest shows one picture for them.
    "blackrock-spire": "lower-blackrock-spire-generation.png",
}

SIZE = (512, 128)
# The box the art is drawn in, in the 676x440 window; the same numbers as
# M.modernWow.questLog.categoryArt (core/media.lua).
WINDOW = (676.0, 440.0)
BOX = (348.0, 74.0, 288.0, 80.0)

# The part of a master that is kept, as fractions of its width and height. Not
# the full height, so it is the vertical centre.
CROP = (0.37, 0.16, 0.985, 0.84)
WARM = np.array([1.0, 0.87, 0.66])
WARM_MIX = 0.42
MAX_ALPHA = 0.90


def smooth(x, low, high):
    t = np.clip((x - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def page():
    """The details page under the box, as drawn."""
    left = Image.open(os.path.join(UI, "questlog-left-large-v2.tga")).convert("RGBA")
    right = Image.open(os.path.join(UI, "questlog-right-large.tga")).convert("RGBA")
    left, right = left.crop((0, 0, 896, 823)), right.crop((0, 0, 298, 823))
    width, height = 1352, 880
    seam = int(round(width * 896 / 1194.0))
    sheet = Image.new("RGBA", (width, height))
    sheet.paste(left.resize((seam, height), Image.LANCZOS), (0, 0))
    sheet.paste(right.resize((width - seam, height), Image.LANCZOS), (seam, 0))
    return sheet


def page_mask(sheet):
    """1 on open parchment, 0 under its torn edge and dark border."""
    k = sheet.width / WINDOW[0]
    x, y, w, h = [v * k for v in BOX]
    cut = sheet.crop((int(x), int(y), int(x + w), int(y + h))).convert("RGB")
    cut = cut.filter(ImageFilter.GaussianBlur(3)).resize(SIZE, Image.BILINEAR)
    luma = np.asarray(cut, float).dot([0.299, 0.587, 0.114])
    return smooth(luma, 70, 135)


def build(path, mask):
    master = Image.open(path).convert("RGB")
    w, h = master.size
    box = (int(CROP[0] * w), int(CROP[1] * h), int(CROP[2] * w), int(CROP[3] * h))
    rgb = np.asarray(master.crop(box).resize(SIZE, Image.LANCZOS), float) / 255

    u = (np.arange(SIZE[0]) + 0.5) / SIZE[0]
    v = ((np.arange(SIZE[1]) + 0.5) / SIZE[1])[:, None]
    luma = rgb.dot([0.299, 0.587, 0.114])
    warm = rgb * WARM * 1.06
    rgb = np.clip(rgb * (1 - WARM_MIX) + warm * WARM_MIX, 0, 1)

    side = smooth(u, 0.02, 0.48)[None, :] ** 1.15
    bottom = 1 - smooth(v, 0.66, 0.98)
    # Bright upper parts (skies) thin out towards the top; dark ones stay.
    dark = 1 - smooth(luma, 0.42, 0.78)
    sky = 0.30 + 0.70 * smooth(v, 0.0, 0.62)
    top = np.maximum(sky, dark) * smooth(v, -0.04, 0.07)
    # The quest title's dark ink runs over the upper left of the picture.
    title = 1 - 0.65 * (1 - smooth(u, 0.32, 0.62))[None, :] * (1 - smooth(v, 0.24, 0.46))
    alpha = np.clip(side * bottom * top * title * mask * MAX_ALPHA, 0, 1)
    out = np.dstack([rgb, alpha])
    return Image.fromarray((out * 255 + 0.5).astype("uint8"), "RGBA")


def dxt5(image):
    buffer = io.BytesIO()
    w, h = image.size
    # Blocks are 4x4; a smaller mip is padded by repeating its edge.
    if w < 4 or h < 4:
        image = image.resize((max(w, 4), max(h, 4)), Image.NEAREST)
    image.save(buffer, "DDS", pixel_format="DXT5")
    return buffer.getvalue()[128:]


def save_blp(image, path):
    mips, w, h = [], image.width, image.height
    while True:
        mips.append(dxt5(image.resize((w, h), Image.BOX)))
        if w == 1 and h == 1:
            break
        w, h = max(1, w // 2), max(1, h // 2)
    offset, offsets, sizes = 20 + 64 + 64 + 1024, [], []
    for data in mips:
        offsets.append(offset)
        sizes.append(len(data))
        offset += len(data)
    offsets += [0] * (16 - len(offsets))
    sizes += [0] * (16 - len(sizes))
    with open(path, "wb") as handle:
        handle.write(b"BLP2" + struct.pack("<I4B2I", 1, 2, 8, 7, 1, *image.size))
        handle.write(struct.pack("<16I", *offsets))
        handle.write(struct.pack("<16I", *sizes))
        handle.write(b"\0" * 1024)
        for data in mips:
            handle.write(data)


def masters():
    """(UnrealQuest art key, master path) for every key with a master."""
    found, missing = [], []
    for folder in sorted(FOLDERS):
        for path in sorted(glob.glob(os.path.join(KEYS, folder, "*.blp"))):
            name = os.path.splitext(os.path.basename(path))[0]
            master = os.path.join(SOURCE, FOLDERS[folder],
                                  MASTER_NAMES.get(name, name + "-generation.png"))
            if os.path.exists(master):
                found.append((folder, name, master))
            else:
                missing.append(folder + "/" + name)
    return found, missing


def main():
    preview = None
    if "--preview" in sys.argv:
        preview = sys.argv[sys.argv.index("--preview") + 1]
    sheet = page()
    mask = page_mask(sheet)
    found, missing = masters()
    if not found:
        sys.exit("no masters under " + SOURCE)

    if preview:
        k = sheet.width / WINDOW[0]
        x, y, w, h = [int(v * k) for v in BOX]
        tiles = []
        for folder, name, master in found:
            view = sheet.copy()
            art = build(master, mask).resize((w, h), Image.LANCZOS)
            view.alpha_composite(art, (x, y))
            tiles.append((name, view.crop((x - 24, y - 24, x + w + 24, y + h + 40)).convert("RGB")))
        columns, (tw, th) = 4, tiles[0][1].size
        tw, th = tw // 2, th // 2
        rows = (len(tiles) + columns - 1) // columns
        contact = Image.new("RGB", (columns * (tw + 4), rows * (th + 4)))
        for i, (name, tile) in enumerate(tiles):
            contact.paste(tile.resize((tw, th), Image.LANCZOS),
                          ((i % columns) * (tw + 4), (i // columns) * (th + 4)))
            if name in ("the-barrens", "silverpine-forest", "blackrock-spire"):
                tile.save(os.path.join(preview, "ql-%s.png" % name))
        contact.save(os.path.join(preview, "ql-contact.png"))
    else:
        os.makedirs(OUT, exist_ok=True)
        lines = []
        for folder, name, master in found:
            save_blp(build(master, mask), os.path.join(OUT, "uuiql-%s.blp" % name))
            lines.append('  ["%s\\\\%s"] = "uuiql-%s",' % (folder, name, name))
        with open(INDEX, "w", encoding="utf-8", newline="\n") as handle:
            handle.write("-- unrealUI :: core/questlogart.lua\n--\n"
                         "-- UnrealQuest's art key -> this addon's Quest Log art file.\n"
                         "-- Generated by tools/make_questlog_art.py; do not edit.\n\n"
                         "if not UnrealUI or UnrealUI.mobile then return end -- mobile: see core/init.lua\n"
                         "UnrealUI.media.modernWow.questLog.artFiles = {\n")
            handle.write("\n".join(lines) + "\n}\n")
    print(len(found), "built; no master:", ", ".join(missing) or "none")


main()
