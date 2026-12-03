#!/usr/bin/env python3
"""Turns raw simulator screenshots into the FAQ's pictures: circles the control, crops to the part of the screen
around it, and saves each into WindRun/Assets.xcassets/FAQ/ as a JPEG image set.

Each raw screenshot NAME.png comes with NAME.json from FAQShotsUITests (or written by hand for the watch):

    {"name": "settings-units", "rect": [x, y, width, height], "screen": [width, height]}

`rect` is the control's frame and `screen` the screen's size, both in points; the PNG can be at any scale.
`rect` may be a list of rects, to circle several controls with one outline around them all.

    python3 scripts/faq/shots/annotate.py RAW_DIR            # every shot in RAW_DIR
    python3 scripts/faq/shots/annotate.py RAW_DIR NAME ...   # only these

Needs Pillow (pip install pillow).
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[3]
ASSETS = ROOT / "WindRun" / "Assets.xcassets" / "FAQ"
# Orange, as the FAQ's diagrams mark "ease off": it stands out on light and dark screens and isn't the app's
# teal, so it never reads as part of the screen. Red is kept for heart rate.
RING = (255, 149, 0)
WIDTH = 720  # pixels across, plenty for a picture about 340 points wide at 2x


def union(rects: list[list[float]]) -> list[float]:
    x0 = min(r[0] for r in rects)
    y0 = min(r[1] for r in rects)
    x1 = max(r[0] + r[2] for r in rects)
    y1 = max(r[1] + r[3] for r in rects)
    return [x0, y0, x1 - x0, y1 - y0]


def annotate(png: Path, meta: dict) -> Image.Image:
    image = Image.open(png).convert("RGB")
    scale = image.width / meta["screen"][0]
    rect = meta["rect"]
    rect = union(rect) if isinstance(rect[0], list) else rect
    x, y, w, h = (v * scale for v in rect)
    pad = 10 * scale
    # An ellipse round a wide control would swell far past it, so wide ones get a rounded rectangle.
    box = [x - pad, y - pad, x + w + pad, y + h + pad]
    box = [max(2, box[0]), max(2, box[1]), min(image.width - 3, box[2]), min(image.height - 3, box[3])]
    draw = ImageDraw.Draw(image)
    stroke = int(round(3.5 * scale))
    if w > 2.2 * h:
        draw.rounded_rectangle(box, radius=min(box[3] - box[1], 120) / 2, outline=RING, width=stroke)
    else:
        draw.ellipse(box, outline=RING, width=stroke)

    # The whole width, and a slice of height around the control, at most 1.3 times the width tall.
    tall = min(image.height, int(image.width * meta.get("aspect", 1.3)))
    middle = (box[1] + box[3]) / 2
    top = int(min(max(0, middle - tall / 2), image.height - tall))
    if meta.get("full"):
        top, tall = 0, image.height
    image = image.crop((0, top, image.width, top + tall))
    if image.width > WIDTH:
        image = image.resize((WIDTH, round(image.height * WIDTH / image.width)), Image.LANCZOS)
    return image


def save(name: str, image: Image.Image) -> Path:
    folder = ASSETS / f"{name}.imageset"
    folder.mkdir(parents=True, exist_ok=True)
    for old in folder.glob("*.jpg"):
        old.unlink()
    image.save(folder / f"{name}.jpg", "JPEG", quality=78, optimize=True, progressive=True)
    contents = {
        "images": [{"filename": f"{name}.jpg", "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1},
    }
    (folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")
    return folder / f"{name}.jpg"


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    raw = Path(sys.argv[1])
    names = sys.argv[2:] or sorted(p.stem for p in raw.glob("*.json"))
    ASSETS.mkdir(parents=True, exist_ok=True)
    (ASSETS / "Contents.json").write_text(json.dumps(
        {"info": {"author": "xcode", "version": 1}, "properties": {"provides-namespace": True}}, indent=2) + "\n")
    for name in names:
        meta = json.loads((raw / f"{name}.json").read_text())
        out = save(meta.get("name", name), annotate(raw / f"{name}.png", meta))
        print(f"{out.relative_to(ROOT)}  {out.stat().st_size // 1024} KB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
