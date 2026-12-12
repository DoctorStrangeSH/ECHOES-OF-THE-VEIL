#!/usr/bin/env python3
"""Original 1× pixel art for The Mooring. Does not read the private art pack."""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / "assets/original"
OUT.mkdir(exist_ok=True)


def box(d, x, y, w, h, color):
    d.rectangle((x, y, x + w - 1, y + h - 1), fill=color)


def harbour():
    # One view across the quay. The 12px between the openings is hidden by the wall.
    im = Image.new("RGB", (148, 26), "#95ada9")
    d = ImageDraw.Draw(im)
    box(d, 0, 0, 148, 5, "#a9bcad")
    box(d, 0, 6, 148, 3, "#a4b9b1")
    d.polygon([(0, 12), (12, 9), (24, 10), (35, 7), (44, 9), (57, 8),
               (74, 12), (89, 11), (102, 9), (121, 11), (137, 8), (147, 9),
               (147, 17), (0, 17)], fill="#798f88")
    box(d, 0, 15, 148, 11, "#648f8f")
    box(d, 0, 17, 148, 2, "#7ca1a1")
    box(d, 0, 24, 148, 2, "#5b8588")
    # The town end: dark warehouse, cream sail-loft, quay pilings.
    for x, y, w, roof, wall in [
        (1, 9, 20, "#465f62", "#677f7d"),
        (23, 8, 15, "#4e6467", "#82928a"),
        (41, 12, 15, "#566c6b", "#6d8884"),
    ]:
        d.polygon([(x, y), (x + w // 2, y - 4), (x + w - 1, y),
                   (x + w - 1, 16), (x, 16)], fill=roof)
        box(d, x + 1, y + 1, w - 2, 16 - y, wall)
        for sx in range(x + 3, x + w - 2, 5):
            box(d, sx, y + 3, 2, 2, "#bcc4a7")
            if y + 6 < 16:
                box(d, sx, y + 6, 2, 1, "#576f70")
    box(d, 0, 17, 63, 2, "#5c716e")
    d.line([(0, 17), (62, 17)], fill="#b9bca1")
    for x in [9, 31, 48, 61]:
        box(d, x, 19, 1, 4, "#526d71")
    d.line([(45, 13), (45, 1), (64, 1)], fill="#556f72")
    d.line([(52, 4), (45, 4), (61, 1)], fill="#718587")
    d.line([(62, 1), (62, 8)], fill="#657f82")
    # The sea end: ferry profile and breakwater beacon.
    d.polygon([(84, 19), (88, 21), (119, 21), (128, 18), (128, 17),
               (84, 17)], fill="#405f66")
    d.line([(86, 18), (125, 18)], fill="#a5a58b")
    box(d, 95, 13, 23, 4, "#cad0b2")
    box(d, 98, 11, 12, 2, "#9ba9a0")
    for x in [98, 103, 109, 114]:
        box(d, x, 14, 2, 2, "#587b80")
    box(d, 108, 8, 3, 4, "#627975")
    box(d, 108, 8, 3, 1, "#8c7666")
    d.line([(117, 13), (117, 4)], fill="#5b777b")
    d.line([(117, 4), (122, 7)], fill="#6c8988")
    d.line([(124, 16), (145, 15), (147, 15)], fill="#697e76")
    box(d, 139, 9, 3, 6, "#a4a698")
    box(d, 138, 8, 5, 2, "#5a7674")
    box(d, 140, 8, 2, 1, "#c8bf90")
    for x, y, n in [(6, 22, 7), (20, 23, 13), (52, 21, 12), (58, 24, 16),
                    (85, 23, 11), (99, 24, 13), (117, 22, 17), (138, 23, 8)]:
        box(d, x, y, n, 1, "#90afb0" if y != 24 else "#76a1a0")
    return im


def window(view, start, name):
    im = Image.new("RGBA", (80, 44))
    d = ImageDraw.Draw(im)
    box(d, 1, 4, 78, 35, "#213337")
    box(d, 2, 5, 76, 33, "#435b58")
    box(d, 4, 7, 72, 29, "#253b42")
    im.paste(view.crop((start, 0, start + 68, 26)), (6, 8))
    # Narrow mullions shadow the glass; reflections are short, never tiled.
    for x in (28, 51):
        box(d, x, 7, 2, 28, "#344c4d")
        box(d, x, 8, 1, 25, "#677972")
    if start == 0:
        d.line([(8, 9), (20, 9)], fill="#c6cabb")
        d.line([(53, 9), (60, 9)], fill="#bac5b5")
    else:
        d.line([(12, 9), (24, 9)], fill="#bbc7b7")
        d.line([(55, 9), (68, 9)], fill="#c0cbbb")
    box(d, 1, 4, 78, 1, "#748178")
    box(d, 1, 35, 78, 3, "#293f41")
    box(d, 0, 38, 80, 3, "#6f553d")
    box(d, 1, 38, 78, 1, "#ad8861")
    box(d, 3, 41, 74, 1, "#453b33")
    im.save(OUT / name)


def serving_counter():
    im = Image.new("RGBA", (100, 40))
    d = ImageDraw.Draw(im)
    # A single joinery piece: front, plinth and worktop share the same baseline.
    d.polygon([(3, 18), (8, 14), (92, 14), (97, 17), (97, 34),
               (94, 37), (5, 37), (2, 34), (2, 20)], fill="#382922")
    box(d, 5, 20, 90, 14, "#75513c")
    box(d, 6, 21, 88, 2, "#8e6445")
    for x, w in [(8, 19), (29, 19), (50, 19), (71, 20)]:
        box(d, x, 24, w, 9, "#533a30")
        box(d, x + 1, 25, w - 2, 6, "#896044")
        box(d, x + 2, 25, w - 4, 1, "#ab7954")
        box(d, x + 2, 30, w - 4, 1, "#694735")
    box(d, 5, 35, 90, 2, "#4c372c")
    box(d, 4, 17, 92, 3, "#b08a65")
    box(d, 6, 16, 86, 2, "#d0ad7d")
    box(d, 5, 20, 90, 1, "#4d3d33")
    # Recessed glass case, with two trays. All frame pieces end at the worktop.
    d.polygon([(9, 15), (10, 5), (14, 2), (54, 2), (58, 6), (59, 16)],
              fill="#314448")
    d.polygon([(12, 13), (13, 5), (53, 5), (56, 8), (56, 13)], fill="#6d8b8b")
    box(d, 13, 10, 43, 4, "#557477")
    for x, c in [(16, "#bd8d5f"), (22, "#d2ae76"), (28, "#ac7754"),
                 (35, "#c39a70"), (42, "#ab6d59"), (49, "#d2ad75")]:
        box(d, x, 11, 4, 2, c)
        box(d, x + 1, 10, 2, 1, "#e1c49b")
    d.line((14, 5, 53, 5), fill="#a2b9af")
    d.line((16, 7, 24, 7), fill="#9ab0aa")
    d.line((46, 7, 51, 7), fill="#9ab0aa")
    box(d, 11, 14, 47, 2, "#af956e")
    # One register, settled onto the same countertop; a receipt peeks out.
    d.polygon([(72, 16), (73, 10), (76, 6), (88, 6), (91, 13), (91, 16)],
              fill="#344748")
    box(d, 77, 7, 10, 3, "#69797a")
    box(d, 78, 8, 7, 1, "#bdc5a5")
    box(d, 75, 12, 14, 2, "#9ba7a0")
    for x in (76, 79, 82, 85):
        box(d, x, 13, 1, 1, "#4b5c5b")
    box(d, 83, 4, 4, 2, "#d3d1a9")
    box(d, 71, 15, 21, 2, "#293c3d")
    im.save(OUT / "mooring-counter.png")


def armchairs():
    # Side elevation: the back is on the outside, the seat opens to the table.
    im = Image.new("RGBA", (20, 24))
    d = ImageDraw.Draw(im)
    d.polygon([(1, 5), (4, 3), (9, 3), (11, 5), (11, 10), (17, 10),
               (19, 12), (19, 18), (17, 20), (3, 20), (1, 18)], fill="#332f31")
    d.polygon([(3, 6), (5, 5), (8, 5), (9, 7), (9, 13), (16, 13),
               (17, 12), (17, 18), (4, 18), (3, 16)], fill="#8b4944")
    d.line((5, 5, 8, 5), fill="#c77c61")
    d.line((4, 7, 4, 14), fill="#b56855")
    box(d, 7, 13, 9, 3, "#aa6252")
    box(d, 7, 13, 8, 1, "#c77e60")
    box(d, 5, 16, 12, 2, "#713a3d")
    box(d, 4, 19, 13, 1, "#855b42")
    box(d, 4, 20, 2, 2, "#483329")
    box(d, 15, 20, 2, 2, "#483329")
    im.save(OUT / "mooring-chair-east.png")
    im.transpose(Image.Transpose.FLIP_LEFT_RIGHT).save(OUT / "mooring-chair-west.png")


def back_bar():
    im = Image.new("RGBA", (90, 37))
    d = ImageDraw.Draw(im)
    # The coffee machine and ceramic cups sit on the counter, never on a second layer.
    box(d, 1, 17, 88, 17, "#473832")
    box(d, 2, 20, 86, 12, "#77604b")
    box(d, 3, 21, 84, 1, "#9d7b57")
    for x in (4, 25, 46, 67):
        box(d, x, 23, 19, 8, "#604938")
        box(d, x + 1, 23, 17, 6, "#84634a")
        box(d, x + 8, 24, 4, 1, "#b28a5d")
    box(d, 2, 32, 86, 2, "#5e4637")
    box(d, 0, 17, 90, 3, "#bb9a70")
    box(d, 1, 17, 88, 1, "#d5b68b")
    # Chrome-panel coffee machine.
    box(d, 7, 4, 24, 13, "#3e5051")
    box(d, 9, 5, 20, 6, "#8c9d97")
    box(d, 10, 5, 18, 1, "#bac3b4")
    box(d, 10, 12, 18, 3, "#5c6e6c")
    box(d, 10, 16, 18, 1, "#adb5a5")
    for x in (12, 18, 24):
        box(d, x, 7, 2, 2, "#405858")
    box(d, 14, 12, 2, 1, "#aa8368")
    box(d, 13, 14, 4, 2, "#d4c6a9")
    box(d, 21, 12, 2, 1, "#aa8368")
    box(d, 20, 14, 4, 2, "#d4c6a9")
    for x, y, col in [(38, 13, "#d7c8a9"), (44, 13, "#a8bdb0"), (51, 10, "#9bb6a7"), (58, 12, "#d8c29b")]:
        box(d, x, y, 4, 17 - y, col)
        box(d, x+4, y+1, 1, 2, "#c7bca2")
    # Dated provision jars: different colors, same worktop.
    for x, y, col in [(70, 8, "#877b58"), (77, 11, "#8e6455"), (82, 9, "#657e74")]:
        box(d, x, y, 4, 17 - y, col)
        box(d, x, y, 4, 1, "#c0a885")
        box(d, x + 1, y + 3, 3, 2, "#c8b38f")
    im.save(OUT / "mooring-back-bar.png")


def booth():
    im = Image.new("RGBA", (48, 28))
    d = ImageDraw.Draw(im)
    d.polygon([(2, 6), (5, 3), (42, 3), (45, 6), (47, 21), (44, 24),
               (3, 24), (0, 21)], fill="#383032")
    box(d, 5, 5, 38, 13, "#804748")
    box(d, 5, 5, 38, 1, "#b4755f")
    for x in (13, 23, 33):
        box(d, x, 7, 1, 6, "#6f3a40")
        box(d, x + 1, 9, 1, 1, "#a66b5a")
    box(d, 5, 15, 38, 5, "#a35e54")
    box(d, 5, 15, 38, 1, "#c17b62")
    for x in (1, 43):
        box(d, x, 13, 4, 9, "#714539")
        box(d, x, 13, 4, 1, "#be8b67")
    box(d, 3, 21, 42, 3, "#976a4e")
    box(d, 5, 24, 3, 2, "#49382e")
    box(d, 40, 24, 3, 2, "#49382e")
    im.save(OUT / "mooring-booth.png")


if __name__ == "__main__":
    vista = harbour()
    window(vista, 0, "mooring-window-town.png")
    window(vista, 80, "mooring-window-sea.png")
    serving_counter()
    armchairs()
    back_bar()
    booth()
