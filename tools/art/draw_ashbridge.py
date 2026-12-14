"""Original Ashbridge sprites at gameplay scale, without source-atlas pixels."""
from pathlib import Path
import random

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / "assets/original"
INK = "#263139"
BRASS = "#dec28c"
FONT = {
    "A": (2, 5, 7, 5, 5), "B": (6, 5, 6, 5, 6), "C": (3, 4, 4, 4, 3),
    "D": (6, 5, 5, 5, 6), "E": (7, 4, 6, 4, 7), "G": (3, 4, 5, 5, 3),
    "K": (5, 5, 6, 5, 5), "M": (5, 7, 7, 5, 5), "N": (5, 7, 7, 7, 5),
    "O": (2, 5, 5, 5, 2), "R": (6, 5, 6, 5, 5), "S": (3, 4, 2, 1, 6),
    "U": (5, 5, 5, 5, 7), " ": (0, 0, 0, 0, 0),
}


def bitmap_text(d, word, cx, y, color=BRASS):
    x = cx - (4 * len(word) - 1) // 2
    for ch in word:
        for dy, bits in enumerate(FONT[ch]):
            for dx in range(3):
                if bits & (1 << (2 - dx)):
                    d.point((x + dx, y + dy), fill=color)
        x += 4


def window(d, x, y, w, h):
    d.rectangle((x, y + 3, x + w - 1, y + h + 2), "#776c5d")
    d.polygon([(x, y + 4), (x + 3, y), (x + w - 4, y),
               (x + w - 1, y + 4), (x + w - 1, y + h), (x, y + h)], INK)
    d.rectangle((x + 2, y + 5, x + w - 3, y + h - 2), "#4d6c75")
    d.polygon([(x + 3, y + 6), (x + w - 4, y + 6), (x + 3, y + h - 5)], "#6d8b8b")
    d.line((x + w // 2, y + 4, x + w // 2, y + h - 1), "#3c5053")
    d.line((x + 2, y + h // 2, x + w - 3, y + h // 2), "#8ca09b")
    d.rectangle((x - 1, y + h, x + w, y + h + 2), "#c8baa1")


def facade():
    im = Image.new("RGBA", (112, 176))
    d = ImageDraw.Draw(im)
    d.rectangle((3, 53, 108, 173), "#92806a", outline=INK)
    d.rectangle((5, 53, 105, 166), "#b29e81")
    for band, y in enumerate(range(58, 168, 8)):
        d.line((5, y, 105, y), "#9f8c72")
        for x in range(7 + 7 * (band % 2), 104, 16):
            d.line((x, y - 6, x, y - 1), "#a69176")
    for x in (8, 100):
        d.rectangle((x, 59, x + 3, 152), "#c1ac89")
    rng = random.Random(1861)
    for _ in range(75):
        x, y = rng.randrange(6, 105), rng.randrange(57, 159)
        d.point((x, y), rng.choice(("#b9a489", "#ab977c", "#bfa98c")))
    # Slate mansard and copper seams, with three glazed upper bays.
    d.polygon([(1, 54), (12, 38), (19, 9), (91, 9), (99, 38),
               (110, 54), (108, 58), (3, 58)], "#46615e", outline=INK)
    d.polygon([(13, 36), (20, 11), (90, 11), (98, 36)], "#65776b")
    for y in range(14, 53, 6):
        x0 = max(4, int(21 - (y - 10) * .40))
        d.line((x0, y, 111 - x0, y), "#536a64")
        for x in range(x0 + (y % 4) * 2, 110 - x0, 10):
            d.point((x, y + 1), "#839187")
    d.rectangle((17, 7, 94, 10), "#879584", outline=INK)
    d.rectangle((1, 53, 110, 58), "#727c68", outline=INK)
    d.line((3, 55, 108, 55), "#a0a590")
    for x in (25, 50, 75):
        window(d, x, 20, 11, 19)
    for x in (16, 43, 74):
        window(d, x, 75, 20, 31)
    for x in (15, 75):
        window(d, x, 124, 22, 30)
    d.rectangle((7, 111, 104, 114), "#85735e")
    d.line((8, 112, 103, 112), "#d0bd9b")
    d.polygon([(35, 122), (55, 111), (76, 122), (76, 129), (35, 129)],
              "#cbb697", outline="#74665a")
    d.line((39, 122, 55, 114, 71, 122), "#ecdbba", width=1)
    d.rectangle((40, 123, 71, 130), "#3e5050", outline="#6f604d")
    bitmap_text(d, "MUSEUM", 55, 124)
    d.rectangle((39, 131, 73, 167), "#d0bb98", outline="#8b7962")
    d.rectangle((44, 134, 68, 167), "#3c4e4c", outline=INK)
    for x in (46, 57):
        d.rectangle((x, 137, x + 9, 150), "#6d827c", outline="#4d6460")
        d.line((x + 1, 148, x + 7, 138), "#879890")
        d.rectangle((x, 154, x + 9, 164), "#4a5750", outline="#68766a")
    d.point((54, 152), BRASS)
    d.point((58, 152), BRASS)
    d.rectangle((6, 168, 104, 172), "#9b8c76", outline="#6c6155")
    d.rectangle((39, 168, 73, 173), "#ae9e86", outline="#75675c")
    d.line((39, 172, 73, 172), "#d5c6ab")
    im.save(OUT / "ashbridge-museum-facade.png")


def bookshop():
    im = Image.new("RGBA", (112, 48))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 111, 46), "#53624f", outline=INK)
    d.rectangle((1, 8, 110, 12), "#7b8971", outline="#48574a")
    d.rectangle((27, 4, 85, 15), "#3e493e", outline="#9c8b69")
    bitmap_text(d, "BOOKS", 56, 7)
    for x, w in [(8, 28), (72, 32)]:
        d.rectangle((x - 1, 17, x + w, 44), "#8f876b", outline=INK)
        d.rectangle((x + 2, 19, x + w - 3, 40), "#555e56", outline="#abb1a0")
        for y in (28, 38):
            d.line((x + 3, y, x + w - 4, y), "#b29269")
            for k, xx in enumerate(range(x + 4, x + w - 4, 4)):
                fill = ("#8b614e", "#c5a674", "#758982", "#b88562")[k % 4]
                d.rectangle((xx, y - 4 - k % 3, xx + 2, y - 1), fill)
        d.line((x + w - 3, 20, x + w - 12, 29), "#8d9d91")
    d.rectangle((43, 19, 67, 45), "#333f3c", outline="#978b73")
    d.rectangle((47, 21, 63, 44), "#586e66", outline="#303f3c")
    d.rectangle((50, 23, 60, 33), "#809287", outline="#394d45")
    d.rectangle((51, 37, 59, 42), "#6e7c68", outline="#475c51")
    d.point((61, 35), BRASS)
    d.line((1, 46, 110, 46), "#aca089")
    im.save(OUT / "ashbridge-bookshop.png")


def displays():
    im = Image.new("RGBA", (36, 31))
    d = ImageDraw.Draw(im)
    d.polygon([(2, 14), (7, 11), (30, 11), (33, 14), (33, 29),
               (29, 30), (5, 30), (2, 29)], "#725943", outline="#393531")
    d.rectangle((5, 20, 30, 28), "#85684d", outline="#a9875e")
    d.polygon([(3, 14), (7, 2), (29, 2), (33, 14), (30, 20), (5, 20)],
              "#7d8c83", outline="#404d4a")
    d.polygon([(8, 4), (28, 4), (30, 14), (5, 14)], "#b9ad86", outline="#cabf9a")
    d.polygon([(10, 5), (18, 6), (26, 4), (27, 12), (18, 14), (8, 12)],
              "#e1cfa1", outline="#a79877")
    d.line((18, 6, 18, 13), "#bda982")
    for y in (8, 10, 12):
        d.line((11, y, 15, y), "#a49372")
        d.line((21, y, 25, y - 1), "#a49372")
    d.rectangle((14, 23, 23, 25), BRASS)
    im.save(OUT / "ashbridge-census-display.png")

    im = Image.new("RGBA", (46, 37))
    d = ImageDraw.Draw(im)
    d.polygon([(4, 22), (12, 10), (35, 10), (42, 22), (42, 34),
               (38, 36), (7, 36), (4, 34)], "#72634e", outline="#363d37")
    d.polygon([(5, 22), (13, 11), (34, 11), (41, 22), (36, 26), (10, 26)],
              "#869071", outline="#454f41")
    d.polygon([(7, 21), (13, 19), (24, 21), (36, 17), (41, 21),
               (36, 25), (22, 24), (11, 25)], "#567c84")
    d.line((16, 20, 21, 24), "#c8b398", width=2)
    for x, y, shade, roof in [(12, 17, "#cfb496", "#966b56"),
                               (18, 15, "#bfb394", "#9d7657"),
                               (26, 19, "#d1b49a", "#786052"),
                               (30, 16, "#beb29b", "#626d65"),
                               (34, 19, "#b8a689", "#786958")]:
        d.rectangle((x, y - 4, x + 4, y), shade, outline="#646552")
        d.polygon([(x - 1, y - 4), (x + 2, y - 7), (x + 5, y - 4)], roof)
        d.point((x + 2, y - 2), "#536868")
    d.rectangle((9, 29, 37, 33), "#8a785d", outline="#aa9876")
    d.line((14, 30, 25, 30), BRASS)
    im.save(OUT / "ashbridge-town-model.png")


def stone_floor():
    im = Image.new("RGBA", (32, 32))
    d = ImageDraw.Draw(im)
    rng = random.Random(1863)
    for x, y, base, rim in [(0, 0, "#a6a18f", "#b3ad99"), (16, 0, "#a39d8b", "#aca694"),
                            (0, 16, "#9f9988", "#ada794"), (16, 16, "#a39e8d", "#b1ab96")]:
        d.rectangle((x, y, x + 15, y + 15), base)
        d.line((x, y, x + 14, y), rim)
        d.line((x, y + 1, x, y + 14), rim)
        d.line((x + 15, y, x + 15, y + 15), "#938e7f")
        d.line((x, y + 15, x + 15, y + 15), "#948f80")
        for _ in range(7):
            xx, yy = x + rng.randrange(2, 14), y + rng.randrange(2, 14)
            d.point((xx, yy), rng.choice(("#aca693", "#9d9787", "#aaa491")))
    im.save(OUT / "ashbridge-stone-floor.png")


if __name__ == "__main__":
    facade()
    bookshop()
    displays()
    stone_floor()
