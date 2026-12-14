"""Small original PNG fixtures for Rook's shop and the opening rooms."""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / "assets/original"
INK, EDGE, WOOD, HONEY, PAPER = "#343436", "#615043", "#8d6a4e", "#c79b6a", "#e5d4a9"


def canvas(w, h):
    im = Image.new("RGBA", (w, h))
    return im, ImageDraw.Draw(im)


def tabletop(d, w, top, y=18):
    d.rectangle((4, y - 2, 7, y + 7), EDGE)
    d.rectangle((w - 8, y - 2, w - 5, y + 7), EDGE)
    d.polygon([(1, y - 5), (5, top), (w - 6, top), (w - 2, y - 5),
               (w - 2, y), (1, y)], WOOD, outline=INK)
    d.polygon([(3, y - 6), (6, top + 1), (w - 7, top + 1), (w - 4, y - 6)], HONEY)
    d.line((3, y - 3, w - 4, y - 3), "#b28a64")


def register():
    im, d = canvas(33, 32)
    tabletop(d, 33, 10, 23)
    d.rectangle((5, 23, 27, 30), "#655441")
    for x in (6, 14, 23):
        d.line((x, 24, x, 29), "#8f7353")
    d.polygon([(6, 14), (8, 6), (16, 5), (20, 10), (20, 15)], "#4f5c59", outline=INK)
    d.rectangle((9, 7, 16, 9), "#899387")
    d.line((8, 12, 17, 12), "#bcd2a4")
    d.rectangle((22, 12, 27, 16), PAPER)
    d.line((23, 13, 26, 13), "#9f916c")
    im.save(OUT / "rook-checkout.png")


def radio():
    im, d = canvas(20, 32)
    d.polygon([(2, 13), (4, 9), (15, 9), (17, 12), (17, 31), (2, 31)], WOOD, outline=INK)
    d.rectangle((4, 15, 15, 19), "#534d42")
    d.rectangle((5, 16, 13, 17), "#af986e")
    d.rectangle((5, 21, 14, 27), "#594d45")
    for x in (6, 8, 11, 13):
        d.line((x, 22, x, 26), "#887968")
    d.line((4, 12, 15, 12), HONEY)
    d.point((14, 18), "#d8b274")
    im.save(OUT / "rook-radio-console.png")


def workbench():
    im, d = canvas(32, 29)
    tabletop(d, 32, 10, 20)
    d.rectangle((5, 17, 26, 24), WOOD, outline=EDGE)
    d.line((6, 19, 25, 19), HONEY)
    d.line((13, 19, 13, 24), EDGE)
    d.point((10, 21), "#cfb17d")
    d.point((19, 21), "#cfb17d")
    d.rectangle((5, 7, 10, 13), "#6f7a73", outline=INK)
    d.line((7, 8, 11, 8), "#b3b5a6")
    d.rectangle((15, 11, 26, 13), "#535c55")
    d.point((15, 10), "#d2c4a4")
    d.line((20, 10, 24, 10), "#82765b")
    im.save(OUT / "rook-repair-bench.png")


def hardware():
    im, d = canvas(27, 27)
    tabletop(d, 27, 8, 18)
    d.rectangle((4, 10, 22, 12), "#837356")
    for x in (5, 11, 17):
        d.rectangle((x, 7, x + 3, 10), "#637270")
        d.point((x + 1, 8), "#c2cfb1")
    d.line((4, 23, 22, 23), EDGE)
    im.save(OUT / "rook-hardware-stand.png")


def storage():
    sheet = Image.new("RGBA", (136, 36))
    for k in range(4):
        im, d = canvas(34, 36)
        d.rectangle((1, 2, 32, 35), "#393b37")
        d.rectangle((3, 3, 30, 34), "#53534a")
        for h, y in enumerate((6, 19)):
            slots = (((5,8),(15,6),(23,5)), ((5,10),(19,9)),
                     ((6,6),(18,9)), ((5,5),(13,8),(23,5)))[(h + k) % 4]
            for j,(x,w) in enumerate(slots):
                height=6+(x+y+k)%4
                dye=("#846f54","#807f64","#a0815c","#79796c")[(j+k+h)%4]
                d.rectangle((x,y+11-height,x+w,y+10), dye, outline="#5b503f")
                d.line((x+1,y+12-height,x+w-1,y+12-height), "#ac9064")
                if w > 6:
                    d.point((x+4,y+7), "#ccb691")
            d.line((2, y+11, 31, y+11), "#b08d61")
            d.line((2, y+12, 31, y+12), "#4d483e")
        for x in (2,30):
            d.line((x,3,x,34), "#a0835c")
        sheet.paste(im, (34*k, 0))
    sheet.save(OUT / "rook-parts-rack.png")

    im, d = canvas(32, 22)
    d.polygon([(1,7),(7,1),(24,1),(30,6),(30,19),(25,21),(2,20)], "#97754e", outline=EDGE)
    d.polygon([(3,7),(8,3),(24,3),(28,7)], "#bd9663")
    d.line((3, 9, 28, 9), "#ceb17e")
    d.line((3, 17, 28, 17), "#b59062")
    for x in (5,25):
        d.line((x,8,x,20), "#5e584d",width=2)
    d.ellipse((12,10,19,17), "#665448")
    d.line((13,13,16,11,18,14,16,16,13,14), "#ddba7b")
    im.save(OUT / "rook-stamped-crate.png")

    im, d = canvas(32, 25)
    tabletop(d, 32, 8, 16)
    d.polygon([(8,11),(11,5),(21,4),(25,8),(24,12),(15,12)], "#5b5147")
    d.polygon([(10,10),(12,5),(18,6),(22,5),(24,10),(18,10),(16,11)], PAPER)
    for x in (12,19):
        d.line((x,8,x+4,8), "#9d8b6d")
    d.line((17,7,17,10), "#b59267")
    im.save(OUT / "rook-open-ledger.png")


def home():
    im, d = canvas(28, 27)
    tabletop(d, 28, 8, 18)
    d.rectangle((6, 16, 22, 23), "#8b6446", outline="#674c3c")
    d.line((8,17,20,17), "#ac825a")
    d.rectangle((9,9,16,13), "#d5c294")
    d.point((10,10), "#876c55")
    d.line((11,11,15,11), "#9b845d")
    d.line((17,12,22,10), "#3c4847")
    im.save(OUT / "greyford-landlord-desk.png")

    im, d = canvas(24, 25)
    d.polygon([(1,8),(5,3),(19,3),(22,7),(22,24),(1,24)], "#8a8b7b", outline="#4a514f")
    d.polygon([(3,8),(6,4),(18,4),(21,7),(20,9),(3,9)], "#d5ccb2")
    d.line((3,10,20,10), "#514b42")
    d.rectangle((5,13,18,21), "#585d56")
    d.rectangle((6,14,17,19), "#747767")
    d.line((7,14,16,14), "#b3ad92")
    d.ellipse((7,4,10,6), "#4e5955")
    d.ellipse((14,5,18,7), "#4e5955")
    d.point((18,11), "#d8b375")
    im.save(OUT / "greyford-enamel-stove.png")


def toolkit():
    im, d = canvas(29, 19)
    d.rectangle((0, 7, 28, 17), "#5b513f", outline=INK)
    d.polygon([(2, 6), (5, 2), (25, 2), (28, 6), (27, 11), (2, 11)], "#727764", outline=INK)
    d.line((3, 8, 24, 8), "#9a9d80")
    d.line((4, 12, 24, 12), "#c09e68")
    d.rectangle((11, 10, 17, 15), "#4a4b41")
    d.line((12,11,16,11), "#b1a77a")
    d.line((2,18,26,18), "#424345")
    im.save(OUT / "rook-repair-toolkit.png")


if __name__ == "__main__":
    register()
    radio()
    workbench()
    hardware()
    storage()
    home()
    toolkit()
