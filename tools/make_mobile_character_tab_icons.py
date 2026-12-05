"""Downsample the supplied gold tab icons of the mobile Character window.

Usage: python -B tools/make_mobile_character_tab_icons.py [source directory]
Each icon is trimmed to its alpha box, centred on a square canvas and saved
as one RLE TGA (mobile/character.lua CH.NEW tab* keys). Source artwork is
preserved. Requires Pillow.
"""
import argparse
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / "media/Textures/Mobile"
NAMES = ("character", "stats", "reputation", "skills", "honor")
SIZE = 128
PAD = 4  # texels of air around the trimmed art


def convert(path):
    with Image.open(path) as source:
        art = source.convert("RGBA")
    art = art.crop(art.getchannel("A").getbbox())
    side = max(art.size)
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(art, ((side - art.width) // 2, (side - art.height) // 2))
    inner = SIZE - PAD * 2
    # Premultiplied resizing prevents dark fringes around the cutout.
    small = canvas.convert("RGBa").resize((inner, inner), Image.Resampling.LANCZOS).convert("RGBA")
    result = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    result.paste(small, (PAD, PAD))
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", nargs="?", type=Path,
                        default=Path(r"D:\Development\unrealUI_data\Character\tabs"))
    args = parser.parse_args()
    for name in NAMES:
        path = args.source / (name + ".png")
        if not path.is_file():
            raise FileNotFoundError(path)
    for name in NAMES:
        output = DEST / ("character-tab-" + name + ".tga")
        convert(args.source / (name + ".png")).save(output, format="TGA", compression="tga_rle")
        print(f"{output.name}: {SIZE}x{SIZE} RGBA, {output.stat().st_size:,} bytes")


if __name__ == "__main__":
    main()
