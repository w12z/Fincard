"""Compress all raster image assets under assets/ uniformly as WebP."""

import argparse
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
WEBP_QUALITY = 82
WEBP_METHOD = 6
RASTER_SUFFIXES = {".png", ".jpg", ".jpeg", ".webp"}
NON_WEBP_SUFFIXES = {".png", ".jpg", ".jpeg"}


def has_alpha(image: Image.Image) -> bool:
    """Return True when the image contains an alpha channel or transparency."""
    return image.mode in {"RGBA", "LA", "PA"} or "transparency" in image.info


def save_compressed_webp(image: Image.Image, target: Path) -> None:
    """Convert image to RGB/RGBA and save atomically as metadata-free WebP."""
    converted = image.convert("RGBA" if has_alpha(image) else "RGB")
    target.parent.mkdir(parents=True, exist_ok=True)
    temporary = target.with_suffix(".webp.part")
    converted.save(
        temporary,
        format="WEBP",
        quality=WEBP_QUALITY,
        method=WEBP_METHOD,
    )
    temporary.replace(target)


def _group_name(path: Path, root: Path) -> str:
    relative = path.relative_to(root)
    return relative.parts[0] if len(relative.parts) > 1 else "."


def _format_mb(byte_count: int) -> str:
    return f"{byte_count / (1024 * 1024):.2f} MB"


def compress_directory(root: Path) -> int:
    """Compress all raster images under root to WebP and remove replaced originals."""
    files = sorted(
        path for path in root.rglob("*")
        if path.is_file() and path.suffix.lower() in RASTER_SUFFIXES
    )
    if not files:
        print(f"No raster images found under {root}")
        return 0

    stats: dict[str, list[int]] = {}
    outputs: list[tuple[int, Path]] = []

    for path in files:
        group = _group_name(path, root)
        bucket = stats.setdefault(group, [0, 0, 0])
        before_bytes = path.stat().st_size
        target = path.with_suffix(".webp")

        with Image.open(path) as image:
            save_compressed_webp(image, target)

        after_bytes = target.stat().st_size
        bucket[0] += 1
        bucket[1] += before_bytes
        bucket[2] += after_bytes
        outputs.append((after_bytes, target))

        if path.suffix.lower() != ".webp":
            path.unlink()
            old_import = Path(f"{path}.import")
            if old_import.exists():
                old_import.unlink()

    total_count = sum(v[0] for v in stats.values())
    total_before = sum(v[1] for v in stats.values())
    total_after = sum(v[2] for v in stats.values())

    print(f"{'Folder':<14} {'Count':>6} {'Before':>10} {'After':>10} {'Saved':>8}")
    print("-" * 52)
    for group in sorted(stats):
        count, before_bytes, after_bytes = stats[group]
        pct = (1.0 - after_bytes / before_bytes) * 100.0 if before_bytes else 0.0
        print(
            f"{group:<14} {count:>6} {_format_mb(before_bytes):>10} "
            f"{_format_mb(after_bytes):>10} {pct:>7.1f}%"
        )
    print("-" * 52)
    total_pct = (1.0 - total_after / total_before) * 100.0 if total_before else 0.0
    print(
        f"{'TOTAL':<14} {total_count:>6} {_format_mb(total_before):>10} "
        f"{_format_mb(total_after):>10} {total_pct:>7.1f}%"
    )

    print("\nTop 5 largest output files:")
    for size_bytes, out_path in sorted(outputs, reverse=True)[:5]:
        print(f"  {size_bytes / 1024:>7.1f} KB  {out_path.relative_to(root)}")
    return 0


def check_directory(root: Path) -> int:
    """Verify no non-WebP raster images or stale import files remain and all WebPs are valid."""
    violations: list[str] = []

    for path in sorted(root.rglob("*")):
        if not path.is_file():
            continue
        name_lower = path.name.lower()
        suffix_lower = path.suffix.lower()
        if suffix_lower in NON_WEBP_SUFFIXES:
            violations.append(f"Non-WebP raster file present: {path.relative_to(root)}")
        elif any(name_lower.endswith(f"{ext}.import") for ext in NON_WEBP_SUFFIXES):
            violations.append(f"Stale non-WebP import file present: {path.relative_to(root)}")

    webp_files = sorted(
        path for path in root.rglob("*")
        if path.is_file() and path.suffix.lower() == ".webp"
    )
    total_bytes = 0
    largest: tuple[int, Path] | None = None

    for path in webp_files:
        size_bytes = path.stat().st_size
        if size_bytes <= 0:
            violations.append(f"Empty WebP file: {path.relative_to(root)}")
            continue
        try:
            with Image.open(path) as image:
                if image.format != "WEBP":
                    violations.append(
                        f"Unexpected format {image.format!r} for {path.relative_to(root)}"
                    )
                if image.size[0] <= 0 or image.size[1] <= 0:
                    violations.append(f"Invalid dimensions {image.size} for {path.relative_to(root)}")
                image.load()
        except Exception as error:
            violations.append(f"Corrupt WebP {path.relative_to(root)}: {error}")
            continue
        total_bytes += size_bytes
        if largest is None or size_bytes > largest[0]:
            largest = (size_bytes, path)

    if violations:
        for item in violations:
            print(f"ERROR: {item}")
        return 1

    largest_desc = (
        f"{largest[0] / 1024:.1f} KB ({largest[1].relative_to(root)})"
        if largest is not None
        else "n/a"
    )
    print(
        f"OK: {len(webp_files)} WebP files, total {_format_mb(total_bytes)}, "
        f"largest {largest_desc}"
    )
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root",
        type=Path,
        default=ROOT / "assets",
        help="Root directory containing raster assets (default: assets/)",
    )
    parser.add_argument(
        "--check",
        action="store_true",
        help="Verify all raster images under --root are valid WebP files",
    )
    args = parser.parse_args()
    root = args.root.resolve()
    if args.check:
        return check_directory(root)
    return compress_directory(root)


if __name__ == "__main__":
    raise SystemExit(main())
