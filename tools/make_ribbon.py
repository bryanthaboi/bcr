#!/usr/bin/env python3
"""Render the title ribbon PNG from the engine's bundled Plain Pixel face.

    python3 tools/make_ribbon.py ../pokemon-gen1-recomp-project

TitleState draws a `versionRibbon` whole and centred on the 160px line, rolling
it in from the right, so the strip only has to be the inked text on a
transparent field.  Plain Pixel only rasterizes evenly at multiples of its 15px
design em (src/render/Font.lua), and the rows the ribbon band owns are 64..79,
so the strip is rendered at 15 and cropped to its ink.

Font: Plain Pixel, CC-BY 4.0, Douglas Vautour.
"""

import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

TEXT = "OMEGA RANDOM EDITION"
EM = 15
SCREEN = 160
BAND = 16
OUT = Path(__file__).resolve().parent.parent / "assets" / "title_ribbon.png"


def main() -> int:
    engine = Path(sys.argv[1] if len(sys.argv) > 1 else "../pokemon-gen1-recomp-project")
    ttf = engine / "assets" / "fonts" / "plainpixel" / "PlainPixel-Regular.ttf"
    if not ttf.is_file():
        print(f"no Plain Pixel at {ttf}", file=sys.stderr)
        return 1

    font = ImageFont.truetype(str(ttf), EM)
    canvas = Image.new("RGBA", (SCREEN * 2, EM * 3), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)
    # fontmode "1" turns the rasterizer's antialiasing off: PaletteFX buckets
    # by luminance, so a grey edge pixel would land in a different shade than
    # the glyph it belongs to
    draw.fontmode = "1"
    draw.text((EM, EM), TEXT, font=font, fill=(0, 0, 0, 255))

    ink = canvas.getbbox()
    if ink is None:
        print("the face rendered nothing", file=sys.stderr)
        return 1
    strip = canvas.crop(ink)
    if strip.width > SCREEN or strip.height > BAND:
        print(f"{strip.width}x{strip.height} does not fit the {SCREEN}x{BAND} "
              "ribbon band", file=sys.stderr)
        return 1

    OUT.parent.mkdir(parents=True, exist_ok=True)
    strip.save(OUT)
    print(f"{OUT.relative_to(OUT.parent.parent.parent)}: {strip.width}x{strip.height}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
