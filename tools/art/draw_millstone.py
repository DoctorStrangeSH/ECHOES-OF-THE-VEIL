#!/usr/bin/env python3
"""Paint the Millstone's unique native-scale oak bar and its split millstone."""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2] / "assets" / "original"


def main():
    bar = Image.new("RGBA", (66, 22))
    d = ImageDraw.Draw(bar)
    d.polygon([(3, 0), (62, 0), (65, 3), (65, 8), (63, 9), (63, 21),
               (60, 21), (60, 20), (5, 20), (5, 21), (2, 21), (2, 9),
               (0, 8), (0, 3)], fill="#322223")
    d.polygon([(3, 1), (62, 1), (64, 3), (64, 6), (1, 6), (1, 3)], fill="#9e684a")
    d.line([(3, 1), (62, 1)], fill="#c59062")
    for x, y, l in [(4, 3, 11), (23, 3, 9), (39, 3, 19), (11, 5, 16), (34, 5, 14), (52, 5, 11)]:
        d.line([(x, y), (x + l, y)], fill="#a96e4a")
    d.rectangle((1, 7, 64, 8), fill="#6c4237")
    d.line([(3, 9), (62, 9)], fill="#b48058")
    d.rectangle((4, 10, 61, 19), fill="#524739")
    for x in (6, 25, 44):
        d.rectangle((x, 11, x+15, 17), fill="#2f4037")
        d.line([(x+1, 12), (x+14, 12)], fill="#627160")
        d.line([(x+1, 16), (x+14, 16)], fill="#27342e")
    d.line([(6, 18), (59, 18)], fill="#be915d")
    d.point((6, 18), fill="#e1b774")
    d.point((59, 18), fill="#e1b774")
    bar.save(ROOT / "millstone-bar.png", optimize=True)

    stone = Image.new("RGBA", (18, 12))
    d = ImageDraw.Draw(stone)
    for outline, gray, light in (
        ([(7, 0), (3, 1), (1, 3), (1, 8), (3, 10), (7, 11), (7, 7), (5, 6), (5, 4), (7, 3)], "#8c7c75", "#baaa91"),
        ([(10, 0), (14, 1), (16, 3), (16, 8), (14, 10), (10, 11), (10, 7), (12, 6), (12, 4), (10, 3)], "#7d7270", "#a99c8d"),
    ):
        d.polygon(outline, fill=gray, outline="#4c403f")
        d.line([outline[1], outline[0]], fill=light)
    d.point([(3, 3), (4, 8), (14, 3), (13, 8)], fill="#5b5150")
    stone.save(ROOT / "millstone-split-stone.png", optimize=True)


if __name__ == "__main__":
    main()
