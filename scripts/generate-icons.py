#!/usr/bin/env python3
"""Build a full-bleed iOS AppIcon set from the existing web app icon (which is pre-rounded)."""
from __future__ import annotations

import json
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SRC_CANDIDATES = [
    Path("/workspace/wonder-ios/phonepilot/ios/icons/icon-512.png"),
    ROOT / "WonderAssistant/WebApp/icons/icon-512.png",
]
DEST = ROOT / "WonderAssistant/Assets.xcassets/AppIcon.appiconset"

# Classic iPhone + iPad + marketing sizes so any Xcode on macos-latest is happy.
ICONS = [
    ("icon-20.png", 20, "ipad", "1x", "20x20"),
    ("icon-40.png", 40, "iphone", "2x", "20x20"),
    ("icon-40.png", 40, "ipad", "2x", "20x20"),
    ("icon-60.png", 60, "iphone", "3x", "20x20"),
    ("icon-29.png", 29, "ipad", "1x", "29x29"),
    ("icon-58.png", 58, "iphone", "2x", "29x29"),
    ("icon-58.png", 58, "ipad", "2x", "29x29"),
    ("icon-87.png", 87, "iphone", "3x", "29x29"),
    ("icon-40-1x.png", 40, "ipad", "1x", "40x40"),
    ("icon-80.png", 80, "iphone", "2x", "40x40"),
    ("icon-80.png", 80, "ipad", "2x", "40x40"),
    ("icon-120.png", 120, "iphone", "3x", "40x40"),
    ("icon-120.png", 120, "iphone", "2x", "60x60"),
    ("icon-180.png", 180, "iphone", "3x", "60x60"),
    ("icon-76.png", 76, "ipad", "1x", "76x76"),
    ("icon-152.png", 152, "ipad", "2x", "76x76"),
    ("icon-167.png", 167, "ipad", "2x", "83.5x83.5"),
    ("icon-1024.png", 1024, "ios-marketing", "1x", "1024x1024"),
]


def find_src() -> Path:
    for p in SRC_CANDIDATES:
        if p.is_file():
            return p
    raise SystemExit("generate-icons: no icon-512.png found")


def fill_rounded_corners(im: Image.Image) -> Image.Image:
    """The PWA icon is a rounded square with transparent corners. iOS applies its own mask,
    so we extend the edge colors into the corners and drop the alpha channel."""
    im = im.convert("RGBA")
    w, h = im.size
    px = im.load()
    # Fill left/right transparent runs on each row from the nearest opaque pixel.
    for y in range(h):
        opaque = [x for x in range(w) if px[x, y][3] > 0]
        if not opaque:
            continue
        left, right = opaque[0], opaque[-1]
        for x in range(0, left):
            px[x, y] = px[left, y]
        for x in range(right + 1, w):
            px[x, y] = px[right, y]
    # Fill fully transparent rows (top/bottom of the rounded rect) from the nearest filled row.
    filled = [y for y in range(h) if any(px[x, y][3] > 0 for x in range(w))]
    if not filled:
        raise SystemExit("generate-icons: source icon is fully transparent")
    first, last = filled[0], filled[-1]
    for y in range(0, first):
        for x in range(w):
            px[x, y] = px[x, first]
    for y in range(last + 1, h):
        for x in range(w):
            px[x, y] = px[x, last]
    return im.convert("RGB")


def main() -> int:
    src = find_src()
    print("source icon:", src)
    square = fill_rounded_corners(Image.open(src))
    DEST.mkdir(parents=True, exist_ok=True)
    written: dict[str, int] = {}
    images = []
    seen_files = set()
    for filename, size, idiom, scale, pt in ICONS:
        if filename not in written:
            out = square.resize((size, size), Image.Resampling.LANCZOS)
            dest = DEST / filename
            out.save(dest, format="PNG")
            written[filename] = size
            print(f"  {filename} {size}x{size}")
        images.append({
            "filename": filename,
            "idiom": idiom,
            "scale": scale,
            "size": pt,
        })
        seen_files.add(filename)
    contents = {"images": images, "info": {"author": "xcode", "version": 1}}
    (DEST / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")
    print("wrote", DEST / "Contents.json", "files:", len(written))
    return 0


if __name__ == "__main__":
    sys.exit(main())
