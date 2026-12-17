#!/usr/bin/env python3
"""Subset bundled fonts to the project's active Unicode corpus + GB2312 L1."""

from __future__ import annotations

import json
import os
import shutil
import sys
from pathlib import Path
from typing import Iterable

from fontTools import subset
from fontTools.ttLib import TTFont

REPO_ROOT = Path(__file__).resolve().parent.parent
SCAN_DIRS = ("data", "presentation", "core", "app")
SCAN_SUFFIXES = {".json", ".gd", ".tscn", ".tres"}

EXTRA_SYMBOLS = (
    "·•●○▲▼◀▶←→↑↓≥≤×−—…「」『』《》【】（）％￥：；，。？！、～"
    "准批联再动签"
    "°±‰€£¥§©®™✓□△▽"
)
STORY_SYMBOLS = "·•…「」『』《》【】（）％￥：；，。？！、～"


def gb2312_level1_chars() -> set[int]:
    """Return the standard 3,755 Simplified Chinese GB2312 Level-1 codepoints."""
    codes: set[int] = set()
    for b1 in range(0xB0, 0xD8):
        for b2 in range(0xA1, 0xFF):
            if b1 == 0xD7 and b2 >= 0xFA:
                continue
            try:
                ch = bytes([b1, b2]).decode("gb2312")
            except UnicodeDecodeError:
                continue
            if len(ch) == 1:
                codes.add(ord(ch))
    return codes


def collect_project_codepoints(repo_root: Path) -> tuple[set[int], set[int]]:
    """Return (all_codepoints, story_codepoints) used in the project."""
    all_codes: set[int] = set(range(0x20, 0x7F))
    all_codes.update(ord(c) for c in EXTRA_SYMBOLS)

    story_codes: set[int] = set(range(0x20, 0x7F))
    story_codes.update(ord(c) for c in STORY_SYMBOLS)

    story_keys = {
        "description",
        "epilogue",
        "title",
        "subtitle",
        "act",
        "story_log",
        "label",
        "flavor_text",
        "display_name",
    }

    def walk_json(obj: object, in_story: bool = False) -> None:
        if isinstance(obj, dict):
            for k, v in obj.items():
                walk_json(v, in_story or (k in story_keys))
        elif isinstance(obj, list):
            for item in obj:
                walk_json(item, in_story)
        elif isinstance(obj, str) and in_story:
            for ch in obj:
                if ord(ch) >= 32:
                    story_codes.add(ord(ch))

    for dname in SCAN_DIRS:
        base = repo_root / dname
        if not base.exists():
            continue
        for path in base.rglob("*"):
            if not path.is_file() or path.suffix not in SCAN_SUFFIXES:
                continue
            text = path.read_text(encoding="utf-8", errors="ignore")
            for ch in text:
                if ord(ch) >= 32:
                    all_codes.add(ord(ch))
            if path.suffix == ".json":
                try:
                    data = json.loads(text)
                    walk_json(data, False)
                except json.JSONDecodeError:
                    pass

    return all_codes, story_codes


def font_cmap(font_path: Path) -> set[int]:
    font = TTFont(str(font_path))
    try:
        cmap = font.getBestCmap() or {}
        return set(cmap.keys())
    finally:
        font.close()


def subset_font(src: Path, dst: Path, unicodes: Iterable[int]) -> None:
    opts = subset.Options()
    opts.layout_features = ["*"]
    opts.glyph_names = False
    opts.legacy_cmap = True
    opts.symbol_cmap = True
    opts.name_IDs = ["*"]
    opts.name_legacy = True
    opts.name_languages = ["*"]
    opts.hinting = True
    opts.drop_tables = []

    font = subset.load_font(str(src), opts)
    subsetter = subset.Subsetter(opts)
    subsetter.populate(unicodes=sorted(set(unicodes)))
    subsetter.subset(font)
    subset.save_font(font, str(dst), opts)
    font.close()


def main(argv: list[str]) -> int:
    if len(argv) != 3:
        print("Usage: subset_fonts.py <raw_dir> <out_dir>", file=sys.stderr)
        return 2

    raw_dir = Path(argv[1]).resolve()
    out_dir = Path(argv[2]).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    all_codes, story_codes = collect_project_codepoints(REPO_ROOT)
    gb_codes = gb2312_level1_chars()
    target_codes = all_codes | gb_codes

    print(
        f"Corpus: {len(all_codes)} project chars, {len(story_codes)} story chars, "
        f"{len(target_codes)} total target codepoints (incl. GB2312 L1)"
    )

    # For HuiwenMincho (display titles/stamps only), include all project codepoints plus top ~600 common chars so size stays lean.
    gb_sorted = sorted(gb_codes)
    huiwen_codes = all_codes | set(gb_sorted[:600])

    jobs = [
        ("HuiwenMincho.ttf", "HuiwenMincho.ttf", False, huiwen_codes),
        ("SourceHanSerifCN-SemiBold.otf", "SourceHanSerifCN-SemiBold.otf", True, target_codes),
        ("SourceHanSansCN-Regular.otf", "SourceHanSansCN-Regular.otf", True, target_codes),
        ("SourceHanSansCN-Medium.otf", "SourceHanSansCN-Medium.otf", True, target_codes),
    ]

    for src_name, dst_name, require_full, job_codes in jobs:
        src = raw_dir / src_name
        dst = out_dir / dst_name
        if not src.exists():
            print(f"ERROR: Missing raw font {src}", file=sys.stderr)
            return 1
        avail = font_cmap(src)
        missing_all = [chr(c) for c in sorted(all_codes - avail) if c >= 32]
        if missing_all:
            msg = f"[{src_name}] missing {len(missing_all)} project chars: {''.join(missing_all[:40])}"
            if require_full:
                print(f"ERROR: {msg}", file=sys.stderr)
                return 1
            print(f"WARN: {msg}")
        subset_font(src, dst, job_codes & avail)
        print(f"Generated {dst_name}: {dst.stat().st_size / (1024 * 1024):.2f} MB")

    # Story font selection: prefer ZhuqueFangsong if it covers all story chars.
    zhuque_src = raw_dir / "ZhuqueFangsong-Regular.ttf"
    shs_reg_src = out_dir / "SourceHanSerifCN-Regular.otf"
    if (raw_dir / "SourceHanSerifCN-Regular.otf").exists():
        shs_reg_src = raw_dir / "SourceHanSerifCN-Regular.otf"

    if zhuque_src.exists():
        avail_zq = font_cmap(zhuque_src)
        missing_story = [chr(c) for c in sorted(story_codes - avail_zq) if c >= 32]
        missing_proj = [chr(c) for c in sorted(all_codes - avail_zq) if c >= 32]
        print(
            f"[ZhuqueFangsong-Regular.ttf] missing {len(missing_story)} story chars"
            f" ({''.join(missing_story[:40])}), {len(missing_proj)} total project chars"
        )
        subset_font(zhuque_src, out_dir / "ZhuqueFangsong-Regular.ttf", target_codes & avail_zq)
        print(
            f"Generated ZhuqueFangsong-Regular.ttf: "
            f"{(out_dir / 'ZhuqueFangsong-Regular.ttf').stat().st_size / (1024 * 1024):.2f} MB"
        )
    else:
        print("WARN: ZhuqueFangsong-Regular.ttf not found in raw_dir")

    # Copy Cinzel & licenses directly (Cinzel is already small)
    for fname in ("Cinzel.ttf", "Cinzel-OFL.txt", "SourceHanSans-OFL.txt", "ZhuqueFangsong-OFL.txt"):
        src = raw_dir / fname
        if src.exists():
            shutil.copy2(src, out_dir / fname)
            print(f"Copied {fname}: {(out_dir / fname).stat().st_size / 1024:.1f} KB")

    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
