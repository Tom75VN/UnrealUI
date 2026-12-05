"""Downsample supplied race alcoves; bake UI opacity/shadow into one TGA per race.

Usage: python -B tools/make_mobile_character_art.py [source directory]
Source artwork is preserved. Requires Pillow; no generated or repainted content.
"""
import argparse
from pathlib import Path

from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / "media/Textures/Mobile/character"
RACES = {
    "human": "human", "dwarf": "dwarf", "gnome": "gnome",
    "night-elve": "night-elf", "orc": "orc", "tauren": "tauren",
    "troll": "troll", "undead": "undead",
}
SIZE = 256


def smooth(value):
    value = max(0.0, min(1.0, value))
    return value * value * (3 - 2 * value)


def convert(path):
    with Image.open(path) as source:
        # Premultiplied resizing prevents dark fringes around the cutout.
        art = source.convert("RGBA").convert("RGBa").resize(
            (SIZE, SIZE), Image.Resampling.LANCZOS).convert("RGBA")
    alpha = art.getchannel("A")
    shadow = Image.new("RGBA", art.size, (0, 0, 0, 0))
    shadow.putalpha(alpha.filter(ImageFilter.GaussianBlur(5)).point(lambda a: round(a * 0.55)))
    pixels = art.load()
    for y in range(SIZE):
        for x in range(SIZE):
            r, g, b, a = pixels[x, y]
            u, v = x / (SIZE - 1), y / (SIZE - 1)
            sides = smooth(min(u, 1 - u) / 0.20)
            ends = smooth(min(v / 0.09, (1 - v) / 0.13))
            shade = 0.66 + 0.24 * sides
            pixels[x, y] = (round(r * shade), round(g * shade), round(b * shade),
                               round(a * 0.88 * (0.28 + 0.72 * sides) * ends))
    result = Image.alpha_composite(shadow, art)
    # Fade the shadow too, so no rectangular seam survives at canvas edges.
    pixels = result.load()
    for y in range(SIZE):
        for x in range(SIZE):
            r, g, b, a = pixels[x, y]
            edge = smooth(min(x, y, SIZE - 1 - x, SIZE - 1 - y) / 12)
            pixels[x, y] = (r, g, b, round(a * edge))
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", nargs="?", type=Path,
                        default=Path(r"D:\Development\unrealUI_data\Character"))
    args = parser.parse_args()
    sources = [(args.source / (name + ".png"), race) for name, race in RACES.items()]
    for path, _ in sources:
        if not path.is_file():
            raise FileNotFoundError(path)
    DEST.mkdir(parents=True, exist_ok=True)
    total = 0
    for source, race in sources:
        output = DEST / ("mobile-character-scene-" + race + ".tga")
        convert(source).save(output, format="TGA", compression="tga_rle")
        total += output.stat().st_size
        print(f"{output.name}: {SIZE}x{SIZE} RGBA, {output.stat().st_size:,} bytes")
    print(f"Total: {total:,} bytes; one {SIZE * SIZE * 4:,}-byte texture loaded per character")


if __name__ == "__main__":
    main()
