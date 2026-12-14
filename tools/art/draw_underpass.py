"""Original 1× stone, iron and record-keeping sprites for the lower archive."""
from pathlib import Path
from random import Random

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / "assets/original"


def floors():
    a = Image.new("RGB", (96, 32))
    for j in range(2):
        for i in range(6):
            tile = Image.new("RGB", (16, 16))
            d = ImageDraw.Draw(tile)
            colors = [
                ("#50595b", "#3b474b", "#636968", "#596264"),  # channel-side slate
                ("#797971", "#535b5c", "#89897b", "#70766f"),  # dry limestone
                ("#46575a", "#283c44", "#667674", "#536461"),  # iron bearing plates
                ("#626265", "#4c5158", "#706d6d", "#6a686a"),  # archive stone
                ("#5d655f", "#414d47", "#72786b", "#666e61"),  # working bays
                ("#555a58", "#343f41", "#6e7167", "#626660"),  # dark masonry
            ][i]
            d.rectangle((0, 0, 15, 15), colors[0])
            r = Random(53 + i * 7 + j)
            for _ in range(21):
                d.point((r.randrange(16), r.randrange(16)), r.choice([colors[2], colors[3], colors[3]]))
            if i == 2:
                for y in (1, 14):
                    d.line((0, y, 15, y), colors[1])
                for x in (2, 8, 14):
                    for y in (4, 9):
                        d.line((x, y, x + 2, y + 1), colors[2])
                        d.point((x, y + 1), colors[1])
            else:
                for y in (0, 8):
                    x = (7 + 5 * ((j + y // 8) % 2)) if i != 5 else (4 + 8 * (y // 8))
                    d.line((0, y, 15, y), colors[1])
                    d.line((x, y, x, y + 7), colors[1])
                    d.line((1, y + 1, x - 1, y + 1), colors[3])
                    d.line((x + 1, y + 1, 14, y + 1), colors[3])
            a.paste(tile, (16 * i, 16 * j))
    a.save(OUT / "underpass-stone-iron.png")


def lamps():
    a = Image.new("RGBA", (16, 23))
    d = ImageDraw.Draw(a)
    d.rectangle((6, 8, 9, 22), "#303b3c")
    d.line((7, 9, 7, 20), "#777b6e")
    d.rectangle((3, 20, 12, 22), "#343d3d")
    d.polygon([(2, 6), (4, 2), (11, 2), (13, 6), (12, 12), (3, 12)], "#283536")
    d.rectangle((4, 5, 11, 10), "#a37045")
    d.rectangle((5, 6, 10, 9), "#ebbc75")
    d.line((6, 6, 9, 6), "#fff0bb")
    for x in (4, 11):
        d.line((x, 5, x, 11), "#585548")
    a.save(OUT / "underpass-steel-lamp.png")


def door():
    a = Image.new("RGBA", (23, 39))
    d = ImageDraw.Draw(a)
    d.rectangle((10, 0, 22, 38), "#283339")
    d.rectangle((12, 2, 20, 34), "#495151")
    d.line((12, 2, 12, 35), "#88897c")
    for y in (7, 30):
        d.line((10, y, 22, y), "#2c3638")
        d.point((19, y + 1), "#8f8a6e")
    d.rectangle((17, 15, 20, 21), "#2b3738")
    d.point((18, 19), "#ab8e5e")
    d.polygon([(3, 34), (11, 32), (22, 34), (22, 38), (3, 38)], "#60706e")
    d.line((4, 37, 22, 37), "#909b8e")
    a.save(OUT / "underpass-archive-threshold.png")


def shelves():
    a = Image.new("RGBA", (82, 48))
    d = ImageDraw.Draw(a)
    d.polygon([(2, 6), (9, 1), (76, 1), (80, 5), (80, 45), (75, 47), (3, 47)], "#2b3234")
    d.rectangle((5, 7, 77, 42), "#485452")
    d.rectangle((4, 4, 77, 7), "#7b8174")
    d.line((5, 8, 77, 8), "#293439")
    for x in (5, 29, 53, 77):
        d.rectangle((x, 9, x + 1, 43), "#81877a")
    for y in (12, 23, 34):
        for c in range(3):
            x = 8 + c * 24
            d.rectangle((x, y, x + 17, y + 7), "#333d3e")
            for b in range(3):
                shift = (2 * c + b + y) % 3
                p = x + b * 6
                d.rectangle((p, y + shift, p + 4, y + 7), ("#8a7456", "#737d70", "#a38d6a")[(b + c + y) % 3])
                d.line((p + 1, y + 4, p + 3, y + 4), "#c4af86")
        d.rectangle((5, y + 8, 77, y + 9), "#687570")
        d.line((5, y + 10, 77, y + 10), "#263138")
    a.save(OUT / "dry-archive-shelves.png")


def record_table():
    a = Image.new("RGBA", (50, 25))
    d = ImageDraw.Draw(a)
    d.rectangle((5, 10, 8, 24), "#3c3530")
    d.rectangle((42, 10, 45, 24), "#3c3530")
    d.polygon([(1, 11), (7, 3), (43, 3), (48, 10), (48, 15), (1, 15)], "#644e3d", outline="#34363a")
    d.polygon([(3, 10), (8, 4), (42, 4), (46, 10)], "#917457")
    d.line((3, 12, 46, 12), "#b0926c")
    for x in (11, 17, 32):
        d.polygon([(x, 8), (x + 2, 5), (x + 8, 5), (x + 8, 9), (x, 10)], "#b9a585")
        d.line((x + 3, 7, x + 6, 7), "#7e6a51")
    a.save(OUT / "dry-archive-record-table.png")
    b = Image.new("RGBA", (18, 12))
    d = ImageDraw.Draw(b)
    d.polygon([(1, 6), (4, 2), (14, 2), (16, 5), (16, 9), (3, 10)], "#473b35")
    d.rectangle((4, 4, 13, 7), "#9c7d52")
    d.line((7, 3, 12, 3), "#e8bc78")
    d.ellipse((9, 4, 13, 8), "#5b5148")
    d.point((11, 5), "#cc9e68")
    b.save(OUT / "dry-archive-resonator.png")


def fixtures():
    im = Image.new("RGBA", (30, 18))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 29, 17), "#354044")
    d.line((1, 0, 28, 0), "#848579")
    d.line((1, 17, 28, 17), "#75796f")
    for x in (4, 25):
        d.line((x, 1, x, 16), "#a5a08c")
        d.line((x + 1, 1, x + 1, 16), "#5b6462")
    for y in (4, 9, 14):
        d.line((5, y, 24, y), "#8f9788")
        d.line((5, y + 1, 24, y + 1), "#4d5857")
    im.save(OUT / "underpass-quay-stair.png")

    im = Image.new("RGBA", (73, 33))
    d = ImageDraw.Draw(im)
    d.polygon([(2, 8), (9, 2), (64, 2), (70, 7), (70, 29), (65, 32),
               (3, 32)], "#313b3d")
    d.polygon([(4, 8), (10, 4), (63, 4), (68, 8)], "#828476")
    d.line((4, 10, 68, 10), "#99a095")
    for x in (5, 26, 47):
        for y in (12, 21):
            d.rectangle((x, y, x + 18, y + 7), "#5e706a", outline="#414d4d")
            d.line((x + 1, y + 1, x + 17, y + 1), "#72847b")
            d.rectangle((x + 7, y + 2, x + 11, y + 4), "#a79674")
            d.line((x + 8, y + 6, x + 10, y + 6), "#393d3b")
    d.line((4, 30, 67, 30), "#495d57")
    im.save(OUT / "dry-archive-index-cabinets.png")


if __name__ == "__main__":
    floors()
    lamps()
    door()
    shelves()
    record_table()
    fixtures()
