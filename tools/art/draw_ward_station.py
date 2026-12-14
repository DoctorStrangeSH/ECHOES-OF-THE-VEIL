#!/usr/bin/env python3
"""Original pixel-art parts for the Echo Ward depot; no atlas pixels copied."""
from pathlib import Path
import random

from PIL import Image, ImageDraw


OUT = Path(__file__).resolve().parents[2] / "assets/original"


def rect(d, x, y, w, h, fill):
    d.rectangle((x, y, x + w - 1, y + h - 1), fill=fill)


def track_bed():
    gravel = ["#34343d", "#393943", "#41404a", "#303039"]
    im = Image.new("RGB", (480, 32), gravel[0])
    d = ImageDraw.Draw(im)
    rng = random.Random(1607)
    for _ in range(1600):
        x, y = rng.randrange(479), rng.randrange(32)
        d.line((x, y, x + rng.randrange(2), y), fill=rng.choice(gravel))
    for x in range(4, 480, 12):
        rect(d, x + 1, 4, 5, 23, "#28262f")
        rect(d, x, 3, 5, 23, "#544347")
        rect(d, x, 4, 1, 21, "#65534f")
        rect(d, x + 1, 15, 3, 1, "#493d41")
    for y in (8, 22):
        rect(d, 0, y, 480, 3, "#282b36")
        rect(d, 0, y, 480, 1, "#7b7784")
        rect(d, 0, y + 1, 480, 1, "#575964")
    for x in range(54, 479, 81):
        for y in (8, 22):
            rect(d, x, y, 1, 1, "#463e42")
    im.save(OUT / "ward-track-bed.png")


def depot_entry():
    im = Image.new("RGBA", (80, 95))
    d = ImageDraw.Draw(im)
    rect(d, 3, 19, 74, 73, "#4b424b")
    rect(d, 5, 20, 70, 70, "#756163")
    for y in range(20, 88, 6):
        rect(d, 5, y + 5, 70, 1, "#645358")
        for x in range(5 + (y // 6 % 2) * 4, 74, 9):
            rect(d, x, y, 1, 5, "#68565a")
    d.polygon([(0, 27), (10, 8), (67, 8), (79, 27)], fill="#383c4e")
    d.polygon([(3, 24), (11, 9), (67, 9), (76, 24)], fill="#565666")
    for y, start in [(12, 10), (16, 8), (20, 6), (24, 4)]:
        rect(d, start, y, 80 - 2 * start, 1, "#45495b")
        for x in range(start + 3 + (y % 8), 79 - start, 8):
            rect(d, x, y - 2, 1, 2, "#686777")
    rect(d, 0, 27, 80, 3, "#2f3445")
    rect(d, 2, 27, 76, 1, "#827682")
    # Sign and inset window in warmer stone, central rail-office doors.
    rect(d, 18, 35, 44, 13, "#53484d")
    rect(d, 19, 36, 42, 10, "#9d8c75")
    rect(d, 20, 37, 40, 8, "#3f5354")
    glyph = {"D": (6, 5, 5, 5, 6), "E": (7, 4, 6, 4, 7),
             "P": (6, 5, 6, 4, 4), "O": (7, 5, 5, 5, 7), "T": (7, 2, 2, 2, 2)}
    for j,ch in enumerate("DEPOT"):
        for y, bits in enumerate(glyph[ch]):
            for x in range(3):
                if bits & 1 << (2-x):
                    rect(d, 30 + 4*j+x, 39+y, 1, 1, "#e2cf9d")
    rect(d, 22, 53, 36, 38, "#3d3a47")
    rect(d, 24, 54, 32, 36, "#97867a")
    rect(d, 26, 56, 28, 35, "#4e6467")
    for x in (28, 42):
        rect(d, x, 57, 10, 19, "#303e4d")
        rect(d, x+1, 58, 8, 17, "#6d8886")
        rect(d, x+2, 60, 6, 1, "#8ca29a")
        rect(d, x+1, 82, 8, 6, "#607776")
    rect(d, 39, 57, 2, 32, "#655f59")
    rect(d, 36, 78, 3, 1, "#ba9e72")
    rect(d, 41, 78, 3, 1, "#ba9e72")
    for x in [9, 64]:
        rect(d, x, 55, 7, 13, "#5b4d51")
        rect(d, x+1, 58, 5, 7, "#b7a08a")
        rect(d, x+2, 59, 3, 5, "#dbc79d")
    rect(d, 3, 91, 74, 2, "#91847c")
    rect(d, 22, 93, 36, 2, "#b5a59b")
    im.save(OUT / "ward-depot-entry.png")


if __name__ == "__main__":
    track_bed()
    depot_entry()
