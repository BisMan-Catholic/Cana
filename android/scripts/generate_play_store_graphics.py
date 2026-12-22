#!/usr/bin/env python3
"""Render the Google Play icon and feature graphic from the Apple app's icon and mark."""

import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parent
# The Apple app's 1024 px icon (scripts/render-icons.sh makes it from Design/cana-icon.svg) and the mark alone.
ICON = REPO / "App/Resources/Assets.xcassets/AppIcon.appiconset/icon-ios.png"
MARK = REPO / "Design/cana-mark.png"
NAVY_TOP = (23, 53, 100)
NAVY_BOTTOM = (11, 26, 54)
TEAL = (79, 209, 197)
WHITE = (255, 255, 255)
# Arial or a font with Arial's widths first, so the text fits the same on every machine; DejaVu Sans is wider.
FONT_CANDIDATES = {
    False: (
        Path("/System/Library/Fonts/Supplemental/Arial.ttf"),
        Path("/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf"),
        Path("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"),
    ),
    True: (
        Path("/System/Library/Fonts/Supplemental/Arial Bold.ttf"),
        Path("/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"),
        Path("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"),
    ),
}


def load_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    for candidate in FONT_CANDIDATES[bold]:
        if candidate.is_file():
            return ImageFont.truetype(str(candidate), size=size)
    raise FileNotFoundError("Install Liberation Sans, Arial or DejaVu Sans to render Play graphics.")


def save_png(image: Image.Image, path: Path, size: tuple[int, int], max_bytes: int) -> None:
    if image.size != size:
        raise ValueError(f"{path.name} must be {size[0]}x{size[1]}.")
    image.save(path, format="PNG", optimize=True)
    if path.stat().st_size > max_bytes:
        raise ValueError(f"{path.name} exceeds the {max_bytes}-byte limit.")


def gradient(size: tuple[int, int]) -> Image.Image:
    """The icon's navy, lighter at the top left, as on the Apple icon."""
    width, height = size
    image = Image.new("RGB", size)
    pixels = image.load()
    for y in range(height):
        for x in range(width):
            t = (x / width + y / height) / 2
            pixels[x, y] = tuple(round(a + (b - a) * t) for a, b in zip(NAVY_TOP, NAVY_BOTTOM))
    return image


def make_icon(output_path: Path) -> None:
    # Play wants a square, full-bleed 512 px icon and rounds the corners itself.
    icon = Image.open(ICON).convert("RGB").resize((512, 512), Image.Resampling.LANCZOS)
    save_png(icon, output_path, (512, 512), 1_000_000)


def make_feature_graphic(output_path: Path) -> None:
    graphic = gradient((1024, 500))
    mark = Image.open(MARK).convert("RGBA").resize((380, 380), Image.Resampling.LANCZOS)
    graphic.paste(mark, (60, 60), mark)

    draw = ImageDraw.Draw(graphic)
    draw.rectangle((492, 92, 495, 408), fill=TEAL)
    draw.text((548, 150), "Cana", font=load_font(64, bold=True), fill=WHITE)
    draw.text((551, 238), "Your NFP chart, on Android", font=load_font(27, bold=True), fill=TEAL)
    draw.text((551, 292), "Creighton  •  Billings  •  Marquette", font=load_font(20), fill=WHITE)
    draw.text((551, 328), "Sympto-Thermal  •  CCL  •  Boston Cross Check", font=load_font(20), fill=WHITE)
    save_png(graphic, output_path, (1024, 500), 15_000_000)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output-dir", type=Path, default=ROOT / "play-store-assets")
    args = parser.parse_args()
    args.output_dir.mkdir(parents=True, exist_ok=True)

    make_icon(args.output_dir / "app-icon-512.png")
    make_feature_graphic(args.output_dir / "feature-graphic-1024x500.png")


if __name__ == "__main__":
    main()
