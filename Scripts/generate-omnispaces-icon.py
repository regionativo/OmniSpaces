#!/usr/bin/env python3
"""Draw the OmniSpaces app icon, menu bar symbol and startup logo.

    uv run --with fonttools Scripts/generate-omnispaces-icon.py path/to/Anton-Regular.ttf

A tiled Desktop with one window current. Needs rsvg-convert (librsvg) and iconutil. The results are
committed, so building OmniSpaces does not need this.
"""

import subprocess
import sys
import tempfile
from pathlib import Path

from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parents[1]
APP_RESOURCES = ROOT / "Sources/OmniWM/Resources"
PAPER, SURFACE, GRID = "#F1EDE4", "#F6F3EC", "#D6CFBF"
INK, PURPLE, ORANGE = "#111111", "#5B2A9E", "#F26B1D"
X, Y, W, H = 176, 216, 672, 592
SPLIT_X, SPLIT_Y = X + W * 0.56, Y + H / 2


def frame(color, stroke):
    return (f'<path d="M{X} {Y}H{X + W}V{Y + H}H{X}ZM{SPLIT_X} {Y}V{Y + H}M{SPLIT_X} {SPLIT_Y}H{X + W}" '
            f'fill="none" stroke="{color}" stroke-width="{stroke}"/>')


def current(color):
    return f'<rect x="{X}" y="{Y}" width="{SPLIT_X - X}" height="{H}" fill="{color}"/>'


def svg(box, body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{box}">{body}</svg>'


def app_icon(grid):
    lines = "".join(f"M{i} 0V1024M0 {i}H1024" for i in range(64, 1024, 128)) if grid else ""
    return svg("0 0 1024 1024", (
        f'<rect width="1024" height="1024" fill="{PAPER}"/><path d="{lines}" stroke="{GRID}" stroke-width="4"/>'
        f'<rect x="{X - 30 + 40}" y="{Y - 30 + 40}" width="{W + 60}" height="{H + 60}" fill="{ORANGE}"/>'
        f'<rect x="{X}" y="{Y}" width="{W}" height="{H}" fill="{SURFACE}"/>{current(PURPLE)}{frame(INK, 60)}'
    ))


def lockup(font_path):
    font = TTFont(font_path)
    glyphs, names = font.getGlyphSet(), font.getBestCmap()
    height, scale = 676, 676 / font["OS/2"].sCapHeight
    pen_x, body = 890 + 130, current("#FFF") + frame("#FFF", 84)
    for letter in "OMNISPACES.":
        name, pen = names[ord(letter)], SVGPathPen(glyphs)
        glyphs[name].draw(pen)
        body += (f'<path transform="translate({pen_x:.1f} {174 + height}) scale({scale:.4f} {-scale:.4f})" '
                 f'd="{pen.getCommands()}" fill="{ORANGE if letter == "." else "#FFF"}"/>')
        pen_x += glyphs[name].width * scale * 1.02
    return svg(f"114 144 {pen_x - 114 + 20:.0f} 736", body)


def convert(source, output, *options):
    subprocess.run(["rsvg-convert", *options, "-o", str(output)], input=source.encode(), check=True)


def main():
    pdf = ("-f", "pdf", "-h")
    convert(svg("102 102 820 820", current("#000") + frame("#000", 84)), APP_RESOURCES / "OmniSpacesStatusTemplate.pdf",
            *pdf, "24", "-w", "24")
    convert(lockup(sys.argv[1]), APP_RESOURCES / "OmniSpacesLaunchLockup.pdf", *pdf, "192", "-a")
    with tempfile.TemporaryDirectory(suffix=".iconset") as folder:
        for size in (16, 32, 128, 256, 512):
            for scale in (1, 2):
                pixels = size * scale
                name = f"icon_{size}x{size}{'@2x' if scale == 2 else ''}.png"
                convert(app_icon(grid=pixels > 64), Path(folder) / name, "-w", str(pixels), "-h", str(pixels))
        subprocess.run(["iconutil", "-c", "icns", folder, "-o", str(ROOT / "Resources/OmniSpaces.icns")], check=True)


if __name__ == "__main__":
    main()
