#!/usr/bin/env python3
"""Original furnishings for Okafor's Gym, drawn at the game's 1× scale."""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / "assets/original"


def rect(d, x, y, w, h, color):
    d.rectangle((x, y, x + w - 1, y + h - 1), fill=color)


def save(im, name):
    im.save(OUT / ("okafor-" + name + ".png"))


def lockers():
    im = Image.new("RGBA", (66, 42))
    d = ImageDraw.Draw(im)
    rect(d, 1, 4, 64, 34, "#303940")
    rect(d, 3, 5, 60, 3, "#9daba6")
    for x, paint in [(3, "#586f74"), (18, "#627a7f"), (33, "#586f74"), (48, "#687e7f")]:
        rect(d, x, 9, 14, 26, paint)
        rect(d, x + 1, 10, 12, 1, "#8c9f9e")
        for y in [13, 15, 17, 29, 31]:
            rect(d, x + 3, y, 7, 1, "#43575e")
        rect(d, x + 3, 20, 4, 2, "#c2b9a2")
        rect(d, x + 10, 22, 2, 4, "#344750")
        rect(d, x + 10, 22, 1, 3, "#adbcab")
    rect(d, 3, 36, 60, 2, "#45535a")
    rect(d, 5, 38, 4, 2, "#303940")
    rect(d, 57, 38, 4, 2, "#303940")
    save(im, "lockers")


def bench():
    im = Image.new("RGBA", (58, 24))
    d = ImageDraw.Draw(im)
    rect(d, 5, 13, 5, 9, "#3d3b39")
    rect(d, 48, 13, 5, 9, "#3d3b39")
    rect(d, 8, 18, 42, 2, "#5f5545")
    d.polygon([(1, 8), (6, 3), (51, 3), (56, 8), (56, 15), (2, 15)], fill="#5c4134")
    rect(d, 6, 4, 45, 3, "#b18b5f")
    rect(d, 5, 8, 48, 3, "#9e774f")
    rect(d, 3, 12, 52, 2, "#7b5940")
    rect(d, 17, 5, 2, 1, "#715644")
    rect(d, 41, 5, 2, 1, "#715644")
    save(im, "bench")


def rail():
    im = Image.new("RGBA", (112, 35))
    d = ImageDraw.Draw(im)
    for x in (4, 104):
        rect(d, x-2, 1, 7, 10, "#34454b")
        rect(d, x-1, 3, 5, 4, "#819293")
        rect(d, x, 8, 3, 17, "#415358")
        rect(d, x, 10, 1, 12, "#839190")
    rect(d, 3, 24, 106, 7, "#34454b")
    rect(d, 3, 25, 106, 1, "#99a8a2")
    rect(d, 4, 29, 104, 1, "#556969")
    for x in (29, 81):
        rect(d, x - 1, 24, 5, 8, "#4a5759")
        rect(d, x, 26, 2, 2, "#b5b69d")
        rect(d, x, 31, 2, 3, "#647276")
    save(im, "bag-rail")


def reception():
    im = Image.new("RGBA", (40, 30))
    d = ImageDraw.Draw(im)
    d.polygon([(2, 12), (7, 8), (34, 8), (38, 12), (38, 26),
               (3, 26), (1, 24)], fill="#43352f")
    rect(d, 4, 15, 32, 9, "#7b5946")
    rect(d, 5, 17, 30, 5, "#a47852")
    rect(d, 4, 22, 32, 1, "#593f34")
    rect(d, 3, 12, 34, 3, "#c29968")
    rect(d, 7, 9, 27, 3, "#af885e")
    rect(d, 8, 9, 9, 4, "#5f685d")
    rect(d, 9, 9, 7, 3, "#d5c7a2")
    rect(d, 11, 9, 4, 1, "#857e60")
    rect(d, 27, 9, 6, 3, "#847154")
    rect(d, 28, 8, 4, 2, "#bc9b61")
    rect(d, 29, 8, 1, 1, "#e1c287")
    save(im, "reception")


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    lockers()
    bench()
    rail()
    reception()
