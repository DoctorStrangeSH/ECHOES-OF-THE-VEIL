#!/usr/bin/env python3
"""Original Greyford inventory sprites, authored on a 16-pixel grid.

Run from the checkout root. The explicit item order is the atlas ABI; append
new tiles instead of reordering existing ones. No source images are loaded.
"""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path("assets/original/greyford-item-icons.png")
COLS = 10
INK = "#191e28"
SHADE = "#373447"
BROWN = "#67434a"
BRONZE = "#a26355"
GOLD = "#dea863"
CREAM = "#ffe3ae"
PAPER = "#c4a683"
WHITE = "#f3eee1"
STONE = "#56637b"
STEEL = "#8498aa"
SILVER = "#bacbd0"
JADE = "#41887d"
MINT = "#9bdfbe"
WINE = "#8b3c58"
RED = "#d76e64"
INDIGO = "#6264a2"
LILAC = "#b9a2d4"

icons = {}


def tile(name, draw, *args):
    im = Image.new("RGBA", (16, 16))
    draw(ImageDraw.Draw(im), *args)
    assert im.getbbox() and not im.getpixel((0, 0))[3] and name not in icons
    icons[name] = im


def poly(d, pts, fill, edge=INK):
    d.polygon(pts, fill=fill, outline=edge)


def line(d, pts, fill, width=1):
    d.line(pts, fill=fill, width=width)


def roundel(d, bg, rim, kind):
    d.ellipse((2, 2, 13, 13), fill=INK)
    d.ellipse((3, 3, 12, 12), fill=rim)
    d.ellipse((4, 4, 11, 11), fill=bg)
    line(d, [(5, 4), (8, 4)], CREAM)
    if kind == "compass":
        poly(d, [(10, 5), (9, 9), (5, 11), (7, 7)], WHITE, bg)
        line(d, [(8, 8), (10, 5)], RED)
    elif kind == "bell":
        d.arc((5, 4, 10, 10), 195, 345, fill=CREAM)
        line(d, [(5, 9), (10, 9)], CREAM)
        d.point((8, 10), CREAM)
    else:
        line(d, [(6, 6), (9, 6), (8, 9)], CREAM)
        d.point((6, 9), CREAM)


def letter(d, paper, stamp, kind):
    if kind in {"file", "book"}:
        poly(d, [(3, 4), (6, 4), (7, 3), (12, 3), (13, 12), (4, 13)], paper)
        d.rectangle((4, 5, 5, 11), fill=BROWN)
        d.rectangle((7, 6, 11, 9), fill=CREAM)
        line(d, [(8, 7), (10, 7)], stamp)
    elif kind == "photo":
        d.rectangle((3, 2, 12, 13), fill=paper, outline=INK)
        d.rectangle((4, 3, 11, 10), fill=stamp)
        poly(d, [(4, 9), (6, 7), (7, 8), (9, 5), (11, 8), (11, 10), (4, 10)], JADE, JADE)
        d.point((6, 5), CREAM)
    elif kind in {"ticket", "card"}:
        poly(d, [(2, 5), (13, 4), (13, 6), (12, 7), (13, 8), (13, 10), (3, 11)], paper)
        line(d, [(5, 7), (9, 6)], stamp)
        line(d, [(5, 9), (7, 9)], BRONZE)
        line(d, [(10, 6), (10, 9)], SHADE)
    elif kind == "page":
        poly(d, [(4, 2), (10, 2), (12, 4), (11, 13), (3, 12)], paper)
        for y in (5, 7, 9, 11):
            line(d, [(6, y), (9 - (y == 11), y)], stamp)
    else:
        d.rectangle((2, 4, 13, 11), fill=paper, outline=INK)
        line(d, [(3, 5), (7, 8), (8, 8), (12, 5)], BROWN)
        line(d, [(3, 10), (6, 8)], PAPER)
        d.rectangle((7, 7, 8, 8), fill=stamp)
        d.point((3, 5), CREAM)


def liquid(d, glass, liquid, form):
    if form == "flask":
        poly(d, [(6, 2), (9, 2), (9, 4), (11, 6), (11, 12), (10, 13), (5, 13), (4, 12), (4, 6), (6, 4)], glass)
        d.rectangle((5, 8, 10, 11), fill=liquid)
        line(d, [(6, 3), (9, 3)], GOLD)
        line(d, [(5, 7), (5, 9)], WHITE)
    else:
        poly(d, [(3, 5), (11, 5), (11, 7), (13, 7), (13, 10), (11, 11), (10, 12), (5, 12)], glass)
        line(d, [(4, 6), (10, 6)], liquid)
        line(d, [(12, 8), (12, 9)], CREAM)
        line(d, [(4, 10), (5, 11), (9, 11)], STONE)
        line(d, [(6, 2), (7, 3), (6, 4)], SILVER)


def food(d, shell, filling, form):
    if form in {"soup", "stew"}:
        poly(d, [(2, 7), (13, 7), (12, 10), (10, 12), (5, 12), (3, 10)], shell)
        line(d, [(4, 8), (11, 8)], filling, 2)
        d.point((7, 7), CREAM)
        line(d, [(5, 4), (5, 6)], SILVER)
        line(d, [(9, 3), (8, 5)], SILVER)
    elif form == "ice":
        poly(d, [(4, 7), (11, 7), (8, 14), (7, 14)], GOLD)
        d.ellipse((3, 3, 12, 9), fill=shell, outline=INK)
        line(d, [(6, 4), (9, 4)], CREAM)
        d.point((7, 6), filling)
    elif form == "rock":
        poly(d, [(3, 10), (11, 4), (13, 7), (5, 13)], shell)
        line(d, [(5, 9), (6, 10), (8, 7), (9, 8), (11, 5)], filling)
    elif form in {"basket", "platter"}:
        poly(d, [(1, 8), (14, 8), (12, 12), (3, 12)], shell)
        if form == "basket":
            d.arc((3, 3, 12, 10), 180, 360, fill=GOLD, width=2)
            line(d, [(4, 9), (11, 9)], CREAM)
            for x in (4, 6, 8, 10):
                d.point((x, 11), filling)
        else:
            poly(d, [(3, 8), (5, 5), (9, 5), (11, 7), (9, 9), (4, 9)], filling)
            line(d, [(11, 6), (12, 10)], GOLD)
            d.point((6, 6), CREAM)
    elif form == "pie":
        poly(d, [(2, 9), (3, 6), (6, 4), (10, 4), (13, 7), (13, 10), (10, 12), (5, 12)], shell)
        d.ellipse((4, 6, 11, 10), fill=filling)
        line(d, [(5, 6), (10, 9)], CREAM)
        line(d, [(6, 9), (9, 6)], GOLD)
    elif form == "sandwich":
        poly(d, [(2, 8), (9, 4), (13, 8), (13, 10), (5, 12)], shell)
        line(d, [(3, 9), (6, 10), (12, 9)], filling)
        line(d, [(6, 7), (9, 6), (11, 7)], CREAM)
    elif form == "bread":
        poly(d, [(2, 9), (4, 6), (8, 5), (12, 6), (13, 9), (11, 11), (4, 11)], shell)
        for x in (5, 8, 11):
            line(d, [(x, 7), (x - 1, 8)], CREAM)
    else:
        poly(d, [(2, 9), (5, 6), (10, 5), (13, 8), (12, 10), (8, 12), (4, 11)], shell)
        line(d, [(5, 9), (9, 7), (11, 8)], filling)
        d.point((7, 8), CREAM)


def fish(d, back, belly, accent, body, markings):
    # Every fish has a neutral underside and a separate back colour. The
    # outline changes for the eel, flatfish and deep-bodied river fish.
    if body == "eel":
        line(d, [(2, 10), (5, 8), (9, 10), (12, 8), (13, 6)], INK, 4)
        line(d, [(2, 10), (5, 8), (9, 10), (12, 8), (13, 6)], back, 2)
        d.point((12, 6), belly)
        return
    if body == "flat":
        poly(d, [(1, 7), (4, 8), (6, 5), (11, 5), (14, 8), (12, 11), (6, 11), (4, 9), (1, 10)], back)
        line(d, [(6, 10), (12, 10)], belly)
    elif body == "deep":
        poly(d, [(1, 5), (4, 7), (7, 3), (10, 4), (14, 8), (12, 10), (8, 12), (4, 9), (1, 11)], back)
        line(d, [(6, 10), (9, 10), (12, 9)], belly)
    else:
        poly(d, [(1, 5), (4, 7), (7, 5), (11, 5), (14, 7), (13, 9), (9, 10), (5, 9), (1, 11)], back)
        line(d, [(6, 8), (9, 9), (12, 8)], belly)
    d.point((12, 7), WHITE)
    d.point((13, 8), INK)
    for x, y in markings:
        d.point((x, y), accent)


def shellfish(d, carapace, shine, long):
    if long:
        poly(d, [(7, 4), (9, 4), (10, 8), (9, 12), (11, 14), (5, 14), (7, 11), (6, 8)], carapace)
        line(d, [(7, 6), (8, 11)], shine)
    else:
        poly(d, [(4, 7), (6, 6), (10, 6), (12, 8), (11, 11), (5, 11), (3, 9)], carapace)
        line(d, [(6, 7), (10, 7)], shine)
    for x, s in ((4, -1), (11, 1)):
        line(d, [(x + 2*s, 4), (x+s, 6), (x, 8)], INK, 2)
        d.point((x + 2*s, 4), shine)
        line(d, [(x, 9), (x+s, 11), (x+2*s, 11)], carapace)


def gear(d, col, trim, kind):
    if kind in {"lantern", "shade"}:
        d.arc((5, 2, 10, 7), 180, 360, fill=col)
        poly(d, [(5, 5), (10, 5), (12, 8), (11, 12), (4, 12), (3, 8)], col)
        d.rectangle((5, 7, 10, 10), fill=trim)
        line(d, [(7, 7), (7, 10)], WHITE)
        line(d, [(4, 11), (11, 11)], BROWN)
    elif kind in {"tallykey", "carkey"}:
        d.ellipse((3, 3, 8, 8), fill=col, outline=INK)
        d.point((5, 5), INK)
        line(d, [(7, 7), (12, 12)], INK, 3)
        line(d, [(7, 7), (12, 12)], col, 1)
        line(d, [(10, 10), (12, 9)], trim)
        if kind == "carkey":
            d.point((3, 4), trim)
    elif kind == "coil":
        d.arc((3, 4, 12, 12), 10, 343, fill=INK, width=4)
        d.arc((3, 4, 12, 12), 5, 334, fill=col, width=2)
        d.arc((6, 6, 10, 9), 20, 350, fill=trim)
        line(d, [(10, 10), (13, 11), (14, 10)], col)
    elif kind == "bell":
        poly(d, [(6, 2), (9, 2), (9, 4), (11, 5), (11, 9), (13, 11), (2, 11), (4, 9), (4, 6), (6, 4)], col)
        line(d, [(6, 5), (5, 8), (5, 9)], trim)
        line(d, [(7, 12), (8, 13)], BROWN, 2)
    elif kind == "clapper":
        poly(d, [(7, 2), (9, 3), (8, 8), (10, 11), (9, 13), (6, 13), (5, 11), (7, 8)], col)
        line(d, [(7, 9), (7, 11)], trim)
    elif kind == "stamp":
        poly(d, [(5, 3), (10, 3), (11, 5), (9, 8), (10, 10), (12, 11), (12, 13), (3, 13), (3, 11), (6, 10), (6, 8), (4, 5)], col)
        line(d, [(5, 11), (10, 11)], trim)
    elif kind in {"shard", "glass", "scrap"}:
        pts = [(3, 11), (5, 4), (11, 2), (13, 7), (10, 13), (6, 13)]
        if kind == "scrap":
            pts = [(2, 10), (4, 4), (7, 7), (12, 4), (13, 10), (9, 12), (4, 13)]
        poly(d, pts, col)
        poly(d, [(5, 10), (7, 5), (10, 4), (8, 10)], trim, trim)
        d.point(pts[2], WHITE)
    elif kind in {"ribbon", "laces", "wraps", "rosary", "charm"}:
        d.ellipse((3, 3, 11, 11), outline=INK, width=3)
        d.ellipse((4, 3, 11, 10), outline=col, width=2)
        if kind == "ribbon":
            line(d, [(9, 9), (12, 13)], col, 3)
            d.point((5, 4), trim)
        elif kind == "laces":
            line(d, [(4, 5), (10, 8), (5, 11), (12, 13)], trim)
        elif kind == "wraps":
            line(d, [(4, 8), (12, 8), (12, 11), (5, 11)], trim, 2)
        else:
            d.rectangle((7, 9, 9, 13), fill=trim, outline=INK)
            if kind == "rosary":
                line(d, [(6, 11), (10, 11)], col)
            else:
                d.point((8, 11), WHITE)
    elif kind == "fist":
        poly(d, [(3, 8), (4, 5), (6, 4), (10, 4), (12, 6), (12, 9), (9, 13), (5, 13), (3, 11)], col)
        line(d, [(5, 6), (10, 6)], trim)
        line(d, [(5, 9), (8, 9)], BROWN)
    else:  # tools and electrical instruments
        poly(d, [(3, 6), (5, 6), (5, 4), (10, 4), (10, 6), (12, 6), (13, 12), (2, 12)], col)
        d.rectangle((4, 7, 11, 10), fill=SHADE)
        line(d, [(5, 9), (7, 8), (9, 9), (10, 8)], trim)
        if kind == "relay":
            for x in (4, 7, 10):
                d.point((x, 5), trim)


def weapon(d, metal, light, handle, kind):
    # The grasp is at the lower-left and the tip upper-right. WeaponSwing
    # pivots the same inventory image at the grasp.
    line(d, [(3, 13), (10, 6)], INK, 3)
    line(d, [(3, 13), (10, 6)], handle, 1)
    if kind in {"sabre", "sword", "knife", "lantern_blade"}:
        tip = (12, 3) if kind != "knife" else (11, 5)
        shoulder = (9, 6) if kind != "sabre" else (10, 5)
        poly(d, [(5, 10), (7, 7), shoulder, (tip[0] + 1, tip[1] - 1), tip, (11, 7), (7, 11)], metal)
        line(d, [(7, 9), (10, 6), tip], light)
        line(d, [(4, 9), (7, 12)], INK, 2)
        line(d, [(4, 9), (7, 12)], handle)
        if kind == "lantern_blade":
            d.point((7, 8), CREAM)
    elif kind == "axe":
        poly(d, [(7, 5), (10, 2), (13, 3), (14, 7), (11, 8), (9, 7)], metal)
        line(d, [(11, 3), (13, 4), (13, 6)], light)
    elif kind == "wrench":
        poly(d, [(7, 6), (9, 3), (12, 2), (12, 4), (10, 5), (12, 6), (14, 4), (14, 7), (11, 9), (9, 8)], metal)
        line(d, [(10, 7), (12, 7)], light)
    elif kind == "trident":
        line(d, [(9, 8), (8, 6), (9, 3)], INK, 2)
        line(d, [(9, 8), (12, 8), (14, 6)], INK, 2)
        line(d, [(9, 8), (12, 3)], INK, 3)
        line(d, [(9, 7), (8, 6), (9, 3)], metal)
        line(d, [(9, 7), (12, 7), (14, 6)], metal)
        line(d, [(9, 8), (12, 3)], light)
    elif kind == "sling":
        line(d, [(7, 9), (7, 4), (9, 2)], INK, 3)
        line(d, [(7, 9), (12, 8), (13, 6)], INK, 3)
        line(d, [(7, 9), (7, 4), (9, 2)], metal)
        line(d, [(7, 9), (12, 8), (13, 6)], metal)
        line(d, [(9, 3), (10, 5), (12, 6)], light)
    else:
        poly(d, [(8, 6), (9, 3), (12, 2), (14, 4), (13, 7), (10, 8)], metal)
        line(d, [(10, 5), (12, 3)], light)
        d.point((12, 4), WHITE)


for name, kind, color, accent in (
    ("fists","fist",PAPER,CREAM), ("paper_lantern","lantern",GOLD,CREAM),
    ("shard_lantern","shade",BRONZE,MINT), ("bell_clapper","clapper",GOLD,SILVER),
    ("ford_bell","bell",BRONZE,CREAM), ("copper_wire","coil",BRONZE,GOLD),
    ("tram_relay","relay",STONE,MINT), ("scrap","scrap",STONE,STEEL),
    ("repair_kit","tool",BROWN,GOLD), ("rook_stamp","stamp",WINE,GOLD),
    ("resonator","meter",BRONZE,MINT), ("abbess_rosary","rosary",BROWN,GOLD),
    ("brigid_rosary","rosary",JADE,SILVER), ("veil_shard","shard",INDIGO,LILAC),
    ("shard_ribbon","ribbon",WINE,RED), ("sea_glass","glass",JADE,MINT),
    ("last_round_laces","laces",BROWN,CREAM), ("last_round_wraps","wraps",SHADE,WHITE),
    ("tally_key","tallykey",STEEL,CREAM), ("salt_charm","charm",JADE,GOLD),
    ("car_keys","carkey",STEEL,RED),
):
    tile(name, gear, color, accent, kind)
for name, hue, rim, kind in (
    ("tram_token",BROWN,GOLD,"token"), ("brass_compass",SHADE,GOLD,"compass"),
    ("shard_compass",INDIGO,SILVER,"compass"), ("silver_tally",STONE,SILVER,"token"),
):
    tile(name, roundel, hue, rim, kind)

for name, form, paper, stamp in (
    ("ledger_page","page",CREAM,STONE), ("agnes_file","file",PAPER,JADE),
    ("bound_index","book",INDIGO,LILAC), ("ford_register","book",BROWN,RED),
    ("abbott_photo","photo",CREAM,STONE), ("last_ticket","ticket",CREAM,JADE),
    ("agnes_card","card",SILVER,WINE), ("letter_halloway","letter",PAPER,WINE),
    ("letter_lantern","letter",CREAM,GOLD), ("letter_ivo","letter",SILVER,JADE),
    ("letter_reply","letter",CREAM,INDIGO), ("letter_edda","letter",PAPER,JADE),
    ("letter_theo","letter",PAPER,INDIGO), ("letter_jonah","letter",PAPER,GOLD),
):
    tile(name, letter, paper, stamp, form)

for name, form, outer, inner in (
    ("tea_flask","flask",JADE,GOLD), ("cocoa","cup",BROWN,CREAM),
    ("strawberry_tea","cup",WHITE,RED), ("cider","flask",BROWN,CREAM),
):
    tile(name, liquid, outer, inner, form)

for name, form, outer, inner in (
    ("sandwich","sandwich",GOLD,JADE), ("bread_roll","bread",GOLD,CREAM),
    ("mooring_bread_basket","basket",BROWN,GOLD), ("meat_pie","pie",BRONZE,BROWN),
    ("ice_cream","ice",LILAC,WINE), ("grilled_fish","platter",JADE,BRONZE),
    ("fish_and_chips","platter",CREAM,GOLD), ("veg_soup","soup",JADE,MINT),
    ("mushroom_omelette","omelette",GOLD,BROWN), ("berry_crumble","pie",PAPER,WINE),
    ("fish_pie","pie",GOLD,JADE), ("crab_stew","stew",BROWN,RED),
    ("pumpkin_pie","pie",GOLD,RED), ("ploughmans","platter",STONE,CREAM),
    ("seaside_rock","rock",RED,WHITE),
):
    tile(name, food, outer, inner, form)

for name, body, top, under, marks, spots in (
    ("mackerel","thin",INDIGO,SILVER,INK,((5,7),(7,6),(9,6))),
    ("cod","thin",BROWN,PAPER,GOLD,((6,7),(7,6),(9,7))),
    ("plaice","flat",BRONZE,PAPER,WINE,((7,7),(9,6),(10,9))),
    ("sea_bass","thin",JADE,SILVER,MINT,((6,7),(7,8),(9,8))),
    ("conger","eel",JADE,CREAM,BROWN,()),
    ("herring_1962","thin",INDIGO,WHITE,MINT,((6,7),(8,7),(10,7))),
    ("perch","deep",JADE,GOLD,INK,((6,6),(8,5),(10,6))),
    ("roach","deep",STONE,SILVER,RED,((6,7),(8,8),(10,8))),
    ("pike","thin",JADE,CREAM,GOLD,((5,7),(7,6),(9,7),(11,6))),
    ("carp","deep",BRONZE,GOLD,CREAM,((6,7),(8,7),(9,5),(10,6))),
    ("bell_carp","deep",INDIGO,PAPER,GOLD,((6,8),(7,7),(8,6),(9,7),(10,8))),
):
    tile(name, fish, top, under, marks, body, spots)

tile("harbour_crab", shellfish, BRONZE, GOLD, False)
tile("lobster", shellfish, WINE, RED, True)

for name, kind, metal, shine, grip in (
    ("wrench","wrench",STEEL,SILVER,BROWN), ("signal_rod","rod",WINE,RED,BROWN),
    ("rusted_sabre","sabre",BRONZE,GOLD,BROWN), ("census_knife","knife",STEEL,SILVER,WINE),
    ("keeper_sword","sword",STONE,SILVER,GOLD), ("lantern_blade","lantern_blade",JADE,MINT,GOLD),
    ("hatchet","axe",STEEL,SILVER,BROWN), ("dockers_axe","axe",STONE,WHITE,GOLD),
    ("quay_trident","trident",STEEL,SILVER,BROWN), ("coral_trident","trident",RED,CREAM,WINE),
    ("signal_wand","rod",GOLD,CREAM,STONE), ("tide_staff","rod",JADE,MINT,BROWN),
    ("pocket_sling","sling",BROWN,CREAM,BRONZE), ("veil_sling","sling",INDIGO,LILAC,JADE),
):
    tile(name, weapon, metal, shine, grip, kind)


def main():
    atlas = Image.new("RGBA", (16 * COLS, 16 * ((len(icons) + COLS - 1) // COLS)))
    for i, icon in enumerate(icons.values()):
        atlas.paste(icon, ((i % COLS) * 16, (i // COLS) * 16))
    atlas.save(OUT, optimize=False)


if __name__ == "__main__":
    main()
