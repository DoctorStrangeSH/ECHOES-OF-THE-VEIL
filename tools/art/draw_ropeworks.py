#!/usr/bin/env python3
"""Native-size pixel dressings for the industrial story route."""
from pathlib import Path
from PIL import Image,ImageDraw
art = Path(__file__).resolve().parents[2] / 'assets' / 'original'


def main():
    i=Image.new('RGBA',(36,29));d=ImageDraw.Draw(i)
    d.rectangle((0,0,35,28),fill='#302822'); d.rectangle((1,1,34,26),fill='#674838',outline='#ab7e53')
    d.rectangle((3,4,32,24),fill='#49392f'); d.rectangle((3,3,32,4),fill='#c18d5c')
    for j,x in enumerate((5,11,17,23,29)):
     d.rectangle((x,8+(j%2)*2,x+3,22),fill='#aa9e8a' if j==4 else '#e4cba3')
     d.point((x+1,13+(j%2)*2),fill='#9d6044')
     if j<4:d.point((x+1,17),fill='#536e69')
    d.line((3,24,32,24),fill='#9c6e4a');d.line((2,26,34,26),fill='#3a2925')
    i.save(art/'ropeworks-time-cards.png',optimize=True)

    i=Image.new('RGBA',(17,28));d=ImageDraw.Draw(i)
    d.rectangle((7,13,9,26),fill='#58433a');d.line((7,13,7,26),fill='#815e4c')
    d.rectangle((0,0,16,14),fill='#51413a');d.rectangle((1,1,15,12),fill='#8c6b42',outline='#dcb478')
    d.line((4,5,12,5),fill='#e5c692');d.line((5,8,11,8),fill='#b5a170')
    d.point((3,10),fill='#4c473d');d.point((13,4),fill='#4c473d')
    i.save(art/'ropeworks-brass-plate.png',optimize=True)

    # A single native-scale dressing, not hundreds of tiles or collider props.
    i=Image.new('RGBA',(624,32));d=ImageDraw.Draw(i)
    for x in (14,309,606):
     for a in range(10):
      d.line((x-8+a,30,x+9+a,30), fill=(24,21,24,26))
     d.polygon([(x-4,9),(x+3,9),(x+3,27),(x+8,28),(x+8,30),(x-8,30),
                (x-8,28),(x-4,26)],fill='#4c3730',outline='#352a29')
     d.line((x-3,13,x-3,25),fill='#9a6d4c')
     d.line((x+4,29,x-6,29),fill='#76543f')
    last=None
    for x in range(624):
     y=9+int(2.4*(1-((x-312)/312)**2))
     if last is not None:d.line((x-1,last+1,x,y+1),fill='#553b2f',width=3)
     last=y
    for x in range(624):
     y=9+int(2.4*(1-((x-312)/312)**2))
     d.point((x,y),fill=('#bc9362','#d3ac75','#a57e54','#a57e54')[x%4])
     d.point((x,y+1),fill=('#866347','#9e7551','#8c6748','#a77c51')[x%4])
    for x in (14,309,606):
     y=9+int(2.4*(1-((x-312)/312)**2))
     d.line((x-1,y-2,x-1,y+4),fill='#d1a878');d.line((x+2,y-2,x+2,y+2),fill='#745343')
    i.save(art/'ropewalk-hemp-line.png',optimize=True)

    i=Image.new("RGBA",(11,19)); d=ImageDraw.Draw(i)
    d.polygon([(2,1),(8,1),(9,3),(9,5),(10,6),(10,14),(7,16),(7,18),(3,18),(3,16),(0,14),(0,6),(1,5),(1,3)],fill="#423638")
    d.rectangle((2,6,8,14),fill="#8d694a")
    d.rectangle((3,7,7,13),fill="#dca875")
    d.line((4,8,4,12),fill="#f7cf8e")
    d.line((6,7,6,13),fill="#a67750")
    d.rectangle((1,2,9,4),fill="#6b5750")
    i.save(art/"ropeworks-work-lamp.png",optimize=True)

    i=Image.new("RGBA",(31,36)); d=ImageDraw.Draw(i)
    d.rectangle((4,17,6,34),fill="#48372e")
    d.rectangle((24,17,26,34),fill="#48372e")
    d.line((4,21,4,34),fill="#987259")
    d.line((24,21,24,34),fill="#987259")
    d.polygon([(1,0),(29,0),(30,2),(30,21),(0,21),(0,2)],fill="#412f28")
    d.rectangle((2,2,28,18),fill="#89644b",outline="#b18c65")
    for x,y,w,h in [(5,5,8,10),(15,5,5,6),(19,12,7,4)]:
     d.rectangle((x,y,x+w,y+h),fill="#cbb88f")
     d.line((x+1,y+3,x+w-1,y+3),fill="#766c59")
     d.point((x+w//2,y+1),fill="#ac6050")
    d.line((2,19,28,19),fill="#604834")
    i.save(art/"ropeworks-notice-board.png",optimize=True)

    i=Image.new("RGBA",(30,33)); d=ImageDraw.Draw(i)
    d.polygon([(2,1),(27,1),(29,4),(29,32),(0,32),(0,4)],fill="#413d3c")
    d.rectangle((2,4,27,29),fill="#807c72",outline="#968c7b")
    d.rectangle((4,5,25,29),fill="#363c3b")
    d.rectangle((5,7,24,28),fill="#54605b")
    d.line((5,27,24,27),fill="#827d6c")
    d.line((14,8,14,27),fill="#353939")
    d.rectangle((7,10,12,15),fill="#303737",outline="#947958")
    d.rectangle((17,10,22,15),fill="#303737",outline="#947958")
    d.line((8,11,11,11),fill="#cba673")
    d.line((18,11,21,11),fill="#cba673")
    d.point([(12,20),(17,20)],fill="#d0aa72")
    d.rectangle((0,30,29,32),fill="#6a6257")
    d.line((2,30,27,30),fill="#a89a87")
    i.save(art/"ropeworks-shed-threshold.png",optimize=True)


if __name__ == "__main__":
    main()
