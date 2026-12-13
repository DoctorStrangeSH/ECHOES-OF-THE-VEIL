#!/usr/bin/env python3
"""Original game-resolution freshwater, shore and park court art."""
import argparse
import json
from pathlib import Path
from random import Random
from PIL import Image, ImageDraw

ROOT=Path(__file__).resolve().parents[2]
ART=ROOT/'assets/original'

def freshwater():
    im=Image.new('RGB',(96,32),'#3a8392')
    d=ImageDraw.Draw(im)
    ripples=[(2,7,5),None,(7,11,4),(3,4,7),None,(7,5,4),None,(5,9,6),(8,4,4),None,(2,11,7),(4,6,6)]
    for i,coords in enumerate(ripples):
        if coords is None: continue
        x,y,w=coords
        x+=16*(i%6); y+=16*(i//6)
        d.line((x,y,x+w-1,y),fill=('#438e9b','#478e99')[i%2])
        if w>=6:
            d.line((x+1,y,x+2,y),fill='#5299a0')
    return im

def lake_bank():
    rows=json.loads((ROOT/'data/regions/millwood.json').read_text())['layout']
    assert len(set(map(len,rows)))==1
    w,h=len(rows[0]),len(rows)
    im=Image.new('RGBA',(w*16,h*16))
    d=ImageDraw.Draw(im)
    rng=Random(6208)
    water='wu'
    bank='gd'
    for y,row in enumerate(rows):
        for x,t in enumerate(row):
            if t not in water: continue
            for dx,dy in [(0,-1),(0,1),(-1,0),(1,0)]:
                nx,ny=x+dx,y+dy
                if not (0<=nx<w and 0<=ny<h and rows[ny][nx] in bank): continue
                edge=(x*16+(15 if dx>0 else 0),y*16+(15 if dy>0 else 0))
                step=(1,0) if dy else (0,1)
                for k in range(16):
                    px,py=(edge[0]+step[0]*k,edge[1]+step[1]*k)
                    depth=2+int(((px//3+py//3)%7)<3)
                    for inner in range(depth+2):
                        pt=(px-dx*inner,py-dy*inner)
                        color=('#585c45','#856f52','#658577','#539382','#468c8b')[inner]
                        d.point(pt,fill=color)
                    if 5<=k<=10 and k%3==0 and rng.random()<.30 and rows[ny][nx]=='g':
                        # Roots on the bank, pale slivers at still-water level.
                        d.point((px,py),fill='#a18d64')
                        d.point((px-dx*5,py-dy*5),fill='#57999a')
    return im

def soccer():
    w,h=192,288
    im=Image.new('RGBA',(w,h))
    d=ImageDraw.Draw(im);rng=Random(66)
    d.rounded_rectangle((1,1,w-2,h-2),radius=4,fill='#427c4c')
    d.rectangle((3,4,w-4,h-5),fill='#508a53')
    for y in range(4,h-4,24):
        d.rectangle((4,y,w-5,min(h-5,y+11)),fill='#558d56')
    for _ in range(560):
        x=rng.randrange(5,w-5);y=rng.randrange(5,h-5)
        d.point((x,y),fill=rng.choice(('#528b55','#598e58','#4e8753','#5b925a')))
    line='#d3d4b0'
    d.rectangle((7,7,w-8,h-8),outline=line,width=1)
    d.line((7,h//2,w-8,h//2),fill=line)
    d.ellipse((w//2-24,h//2-24,w//2+24,h//2+24),outline=line)
    d.rectangle((w//2-1,h//2-1,w//2+1,h//2+1),fill=line)
    for lower in (False,True):
        y=lambda k: h-1-k if lower else k
        for half,depth in [(47,54),(27,27)]:
            d.line((w//2-half,y(8),w//2-half,y(depth),w//2+half,y(depth),w//2+half,y(8)),fill=line)
        d.point((w//2,y(41)),fill=line)
    # The old field baked its goals into the surface, so rebuild them
    # here as silhouettes rather than leaving only painted penalty boxes.
    for y0 in (12,h-29):
        x0=w//2-27; x1=w//2+27
        d.rectangle((x0+2,y0+2,x1+3,y0+16),fill="#3e704c")
        d.rectangle((x0,y0,x1,y0+13),fill="#688962")
        for nx in range(x0+3,x1,4):
            d.line((nx,y0+2,nx,y0+12),fill="#879f78")
        for ny in (y0+4,y0+8,y0+12):
            d.line((x0+1,ny,x1-1,ny),fill="#90a37d")
        d.line((x0,y0+14,x0,y0,x1,y0,x1,y0+14),fill="#dedbc1",width=2)
        d.point((x0+1,y0+1),fill="#eeebcf")
    return im

def basketball():
    w,h=224,176
    im=Image.new('RGBA',(w,h))
    d=ImageDraw.Draw(im);rng=Random(626)
    d.rounded_rectangle((1,1,w-2,h-2),radius=4,fill='#605756')
    d.rectangle((3,3,w-4,h-4),fill='#8a7970')
    for _ in range(788):
        x=rng.randrange(4,w-4);y=rng.randrange(4,h-4)
        d.point((x,y),fill=rng.choice(('#8d7c73','#87776e','#907f75')))
    for left,right in [(8,53),(w-54,w-9)]:
        d.rectangle((left,h//2-29,right,h//2+29),fill='#987866')
    line='#d0b694'
    d.rectangle((7,7,w-8,h-8),outline=line)
    d.line((w//2,7,w//2,h-8),fill=line)
    d.ellipse((w//2-23,h//2-23,w//2+23,h//2+23),outline=line)
    for mirror in (False,True):
        x=lambda k: w-1-k if mirror else k
        d.line((x(7),h//2-29,x(53),h//2-29,x(53),h//2+29,x(7),h//2+29),fill=line)
        left,right=sorted((x(53-15),x(53+15)))
        d.ellipse((left,h//2-16,right,h//2+16),outline=line)
        for y in range(10,h-10):
            # Circle equation clipped to the actual playable court.
            xx=int((66**2-(y-h//2)**2)**.5) if abs(y-h//2)<=66 else -100
            if xx>=0: d.point((x(12+xx),y),fill=line)
    # Posts and boards sit at the two short ends, with the rim extending
    # inward. Keep the hardware that was integrated in the previous asset.
    for mirror in (False,True):
        x=lambda k: w-1-k if mirror else k
        d.line((x(7),h//2-26,x(7),h//2+14),fill="#49494b",width=3)
        d.line((x(8),h//2-25,x(8),h//2+13),fill="#949496")
        d.line((x(7),h//2-16,x(18),h//2-16),fill="#515154",width=2)
        l,r=sorted((x(15),x(18)))
        d.rectangle((l,h//2-25,r,h//2-7),fill="#d2cdba",outline="#58565a")
        l,r=sorted((x(17),x(25)))
        d.ellipse((l,h//2-14,r,h//2-8),outline="#b04f40",width=2)
        d.line((x(20),h//2-7,x(22),h//2-4),fill="#d9cdb0")
    return im

def buoy(red=True):
    im=Image.new("RGBA",(16,16))
    d=ImageDraw.Draw(im)
    d.line((2,12,13,12),fill="#579da488")
    d.line((4,14,10,14),fill="#54a4a972")
    d.ellipse((4,5,11,12),fill="#28444a")
    d.ellipse((5,5,10,11),fill="#b54739" if red else "#5a804b")
    d.line((6,6,9,6),fill="#e98761" if red else "#a5af67")
    d.point((7,7),fill="#f3b580" if red else "#c6c988")
    d.line((7,3,8,4),fill="#4c553f")
    return im

def jetty_post():
    im=Image.new("RGBA",(16,32))
    d=ImageDraw.Draw(im)
    d.line((3,26,12,26),fill="#6da4a386")
    d.line((5,28,10,28),fill="#569ca177")
    d.rectangle((5,9,10,25),fill="#493e32")
    d.rectangle((6,10,9,23),fill="#9b7b50")
    d.line((6,10,6,23),fill="#cfac78")
    d.ellipse((5,7,10,10),fill="#ccad80")
    d.line((5,15,10,15),fill="#584c39")
    d.line((5,16,10,16),fill="#e0b583")
    return im


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check',action='store_true')
    args=parser.parse_args()
    for name,draw in [('millwood-freshwater',freshwater),('millwood-lake-bank',lake_bank),
                      ('greyford-football-pitch',soccer),('greyford-basketball-court',basketball),
                      ('millwood-buoy-red',buoy),('millwood-buoy-green',lambda:buoy(False)),('millwood-jetty-post',jetty_post)]:
        im=draw()
        p=ART/(name+'.png')
        if args.check:
            old=Image.open(p)
            assert old.mode==im.mode and old.size==im.size and old.tobytes()==im.tobytes(),name
        else: im.save(p,optimize=True)
        print(name,im.size)
if __name__=='__main__': main()
