"""Trim generated UI textures: crop studio margins, key the seal backdrop, keep sizes.

Run after tools/generate_ui_textures.py. Pure local image work, no API calls.
"""

from pathlib import Path

from PIL import Image

UI = Path(__file__).resolve().parents[1] / "assets" / "ui"


def crop_inner(path, keep, size):
    with Image.open(path) as image:
        rgb = image.convert("RGB")
        width, height = rgb.size
        dx = int(width * (1.0 - keep) / 2.0)
        dy = int(height * (1.0 - keep) / 2.0)
        cropped = rgb.crop((dx, dy, width - dx, height - dy))
        cropped.resize(size, Image.Resampling.LANCZOS).save(path, format="PNG")
    print(f"{path.name}: cropped to {keep:.0%} and resized to {size}")


def key_seal(path, size):
    with Image.open(path) as image:
        rgba = image.convert("RGBA")
        pixels = rgba.load()
        for y in range(rgba.size[1]):
            for x in range(rgba.size[0]):
                r, g, b, _ = pixels[x, y]
                high = max(r, g, b)
                low = min(r, g, b)
                saturation = (high - low) / high if high else 0.0
                if saturation < 0.16 and high > 150:
                    pixels[x, y] = (r, g, b, 0)
        box = rgba.getbbox()
        if box is not None:
            rgba = rgba.crop(box)
        side = max(rgba.size)
        canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
        canvas.paste(rgba, ((side - rgba.size[0]) // 2, (side - rgba.size[1]) // 2))
        canvas.resize(size, Image.Resampling.LANCZOS).save(path, format="PNG")
    print(f"{path.name}: backdrop keyed and trimmed to {size}")


def main():
    # paper still comes back as a sheet on white: trim to the sheet, keep full size.
    crop_inner(UI / "paper.png", 0.78, (1280, 1280))
    key_seal(UI / "seal.png", (256, 256))


if __name__ == "__main__":
    main()
