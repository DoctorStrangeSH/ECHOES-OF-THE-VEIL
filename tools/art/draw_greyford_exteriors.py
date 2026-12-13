#!/usr/bin/env python3
"""Draw original pixel art at the game's native resolution. No pack inputs."""

import argparse
import io
import json
from pathlib import Path
from random import Random

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "assets/original"
CELL = 16


def oak_door():
    im = Image.new("RGBA", (36, 44))
    d = ImageDraw.Draw(im)
    # Isolated oak door and visible, freestanding jambs, not a cut-out facade.
    d.polygon([(7, 37), (27, 37), (34, 41), (32, 43), (3, 43), (1, 41)], fill="#26353b50")
    d.polygon([(5, 5), (9, 2), (25, 2), (30, 5), (30, 39), (28, 41), (6, 41), (5, 39)], fill="#2c2026")
    d.polygon([(7, 6), (11, 3), (25, 3), (28, 6), (28, 39), (26, 40), (7, 40)], fill="#583735")
    d.polygon([(8, 6), (11, 4), (24, 4), (26, 6), (25, 8), (9, 8)], fill="#a16a48")
    d.line([(9, 8), (9, 37)], fill="#b78153", width=1)
    d.line([(10, 8), (10, 37)], fill="#794e3c", width=1)
    d.line([(26, 8), (26, 37)], fill="#3c2a2a", width=1)
    d.rectangle((12, 9, 24, 37), fill="#6d4435")
    for x, y0, y1 in [(13, 11, 35), (16, 20, 33), (17, 8, 32), (21, 12, 36), (23, 9, 34)]:
        d.line([(x, y0), (x, y1)], fill="#794936")
    for top, bottom in [(11, 20), (26, 34)]:
        d.rectangle((14, top, 22, bottom), fill="#422c2a")
        d.line([(14, bottom), (22, bottom), (22, top)], fill="#916144")
        d.rectangle((16, top + 2, 20, bottom - 2), fill="#84533b")
        d.line([(16, bottom - 2), (16, top + 2), (20, top + 2)], fill="#a16945")
    d.rectangle((21, 21, 23, 24), fill="#583735")
    d.rectangle((22, 21, 23, 23), fill="#b18355")
    d.line([(20, 22), (22, 22)], fill="#e1ba76")
    d.point((23, 24), fill="#2d2225")
    d.line([(6, 39), (27, 39)], fill="#bd946d")
    d.line([(8, 40), (25, 40)], fill="#483c3b")
    d.point((8, 9), fill="#cfaa7f")
    d.point((8, 37), fill="#cfaa7f")
    # Two tiny scattered Veil marks remain readable through the existing shimmer.
    d.point((2, 20), fill="#7fa9a6")
    d.point((33, 12), fill="#a2c2b2")
    d.point((31, 31), fill="#658698")
    return im


def tidal_atlas():
    # Identical flat edges on every tile; local glints never form a tile grid.
    # No dark patches: the quiet water is the quietest value in the composition.
    im = Image.new("RGB", (96, 32), "#4199aa")
    d = ImageDraw.Draw(im)
    glints = [
        [], [(3, 7, 6)], [], [(6, 3, 5)], [(8, 11, 3)], [],
        [(3, 11, 6), (5, 12, 3)], [], [(2, 5, 4)], [], [(7, 8, 6)], [(5, 13, 4)],
    ]
    for i, marks in enumerate(glints):
        dx, dy = i % 6 * CELL, i // 6 * CELL
        for x, y, width in marks:
            d.line((dx+x, dy+y, dx+x+width-1, dy+y), fill="#50a9b5")
            if width >= 5:
                d.point((dx+x+2, dy+y), fill="#63b6be")
    return im


def rows_for(name):
    return json.loads((ROOT / "data/regions" / f"{name}.json").read_text())["layout"]


def harbour_masonry():
    rows = rows_for("greyford_harbour")
    first_quay = next(y for y, row in enumerate(rows) if set(row) == {"o"}) * CELL
    w = len(rows[0]) * CELL
    im = Image.new("RGBA", (w, first_quay + 7))
    d = ImageDraw.Draw(im)
    # Basalt retaining wall under a single continuous coping line.
    d.rectangle((0, first_quay - 5, w - 1, first_quay + 3), fill="#455860")
    d.line((0, first_quay - 7, w - 1, first_quay - 7), fill="#5fb3bb")
    d.line((0, first_quay - 6, w - 1, first_quay - 6), fill="#3d7b8b")
    d.rectangle((0, first_quay - 1, w - 1, first_quay + 5), fill="#849397")
    d.line((0, first_quay - 1, w - 1, first_quay - 1), fill="#a4b0ae")
    d.line((0, first_quay + 5, w - 1, first_quay + 5), fill="#53646e")
    for x in range(19, w, 24):
        d.line((x, first_quay, x, first_quay + 4), fill="#626f76")
        d.point((x + 1, first_quay), fill="#a4b0ae")

    docks = {}
    for y, row in enumerate(rows[:first_quay // CELL]):
        for x, cell in enumerate(row):
            if cell == "p":
                docks[x] = min(docks.get(x, y), y)
    groups = []
    for x in sorted(docks):
        if groups and groups[-1][-1] + 1 == x and docks[groups[-1][0]] == docks[x]:
            groups[-1].append(x)
        else:
            groups.append([x])
    for group in groups:
        left, right = group[0] * CELL, (group[-1] + 1) * CELL - 1
        north = docks[group[0]] * CELL
        # The planks overlap the quay coping, as a gangway should. Each piece
        # has a lit top edge and supported sides instead of bare cut tiles.
        d.rectangle((left - 2, north + 2, right + 2, first_quay - 1), fill="#397f8a")
        d.rectangle((left, north, right, first_quay + 3), fill="#514235")
        d.rectangle((left + 2, north + 2, right - 2, first_quay + 1), fill="#a17c55")
        for index, y in enumerate(range(north + 2, first_quay + 2, 4)):
            d.rectangle((left + 2, y, right - 2, min(y + 2, first_quay + 1)),
                        fill=("#a17c55", "#97734e", "#a8835c", "#9d7654", "#a48159")[index % 5])
            d.line((left + 3, y, right - 4, y), fill="#b7986c")
            d.line((left + 8 + index % 4, y + 1, right - 9, y + 1), fill="#96714c")
            d.point((left + 3, y + 1), fill="#665540")
            d.point((right - 3, y + 1), fill="#665540")
        d.line((left + 1, north + 1, right - 1, north + 1), fill="#c6a575")
        d.line((left + 1, north + 2, left + 1, first_quay + 1), fill="#bc9767")
        d.line((right - 1, north + 2, right - 1, first_quay + 2), fill="#6e5140")
    # Moor the four authored boat silhouettes to the near side of a jetty.
    # This layer is listed before the boat props, so knots tuck beneath hulls.
    for tie in [[(124, 92), (128, 93), (135, 101)],
                [(346, 78), (353, 81), (364, 80)],
                [(548, 84), (542, 87), (533, 75)],
                [(572, 130), (579, 132), (591, 127)]]:
        d.line(tie, fill="#61564b")
        d.point(tie[0], fill="#e0b985")
    return im


def park_paving():
    rows = rows_for("greyford_park")
    w, h = len(rows[0]) * CELL, len(rows) * CELL
    im = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(im)
    rng = Random(1962)
    # A patch can sit against unpainted grass because the flat green shares
    # its exact midtone. The path is not a sharp white halo on the grass side.
    lawn = "#479757"
    path_colours = ["#c9bfb0", "#cec3b3", "#cfc5b7", "#d0c7ba", "#c7bca9"]
    court_colours = ["#b59579", "#b99b80", "#c2a386", "#bc9a7f"]
    for y, row in enumerate(rows):
        for x, kind in enumerate(row):
            if kind not in "sb":
                continue
            x0, y0 = x * CELL, y * CELL
            d.rectangle((x0, y0, x0 + 15, y0 + 15), fill=rng.choice(path_colours if kind == "s" else court_colours))
            d.line((x0, y0, x0 + 15, y0), fill="#a99e91" if kind == "s" else "#a18671")
            joint = 0 if y % 2 == 0 else 8
            d.line((x0 + joint, y0 + 1, x0 + joint, y0 + 15), fill="#ada297" if kind == "s" else "#a58974")
            d.line((x0 + 2, y0 + 2, x0 + 5, y0 + 2), fill="#d4cbbe" if kind == "s" else "#caad94")

    for y, row in enumerate(rows):
        for x, kind in enumerate(row):
            if kind != "g":
                continue
            around = [rows[ny][nx] for nx, ny in ((x+1,y), (x-1,y), (x,y+1), (x,y-1), (x+1,y+1), (x+1,y-1), (x-1,y+1), (x-1,y-1))
                      if 0 <= nx < w // CELL and 0 <= ny < h // CELL]
            if not any(k in "sb" for k in around):
                continue
            x0, y0 = x * CELL, y * CELL
            d.rectangle((x0, y0, x0 + 15, y0 + 15), fill=lawn)
            n = y > 0 and rows[y-1][x] in "sb"
            s = y+1 < len(rows) and rows[y+1][x] in "sb"
            west = x > 0 and row[x-1] in "sb"
            east = x+1 < len(row) and row[x+1] in "sb"
            # Dark grounded grass at the stone/mown-lawn join, no pale fringe.
            if n:
                d.line((x0, y0, x0 + 15, y0), fill="#427846")
            if s:
                d.line((x0, y0 + 15, x0 + 15, y0 + 15), fill="#427846")
            if west:
                d.line((x0, y0, x0, y0 + 15), fill="#427846")
            if east:
                d.line((x0 + 15, y0, x0 + 15, y0 + 15), fill="#427846")
            if (n or s or west or east) and rng.random() < 0.62:
                tx, ty = x0 + rng.randint(4, 11), y0 + rng.randint(4, 11)
                d.line((tx, ty, tx + 2, ty), fill="#589961")
                d.point((tx, ty - 1), fill="#589961")
    return im


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="verify the committed pixels are reproducible")
    check = parser.parse_args().check
    art = {"veil-oak-door": oak_door(), "greyford-tidal-water": tidal_atlas(),
           "greyford-quay-coping": harbour_masonry(), "greyford-park-paving": park_paving()}
    for name, image in art.items():
        path = ART / (name + ".png")
        stream = io.BytesIO()
        image.save(stream, format="PNG", optimize=True)
        if check:
            with Image.open(path) as actual:
                assert actual.mode == image.mode and actual.size == image.size and actual.tobytes() == image.tobytes(), name
        else:
            path.write_bytes(stream.getvalue())
        print(name, image.size)


if __name__ == "__main__":
    main()
