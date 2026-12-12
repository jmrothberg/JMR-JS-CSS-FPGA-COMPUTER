"""Generate original indexed art for the two perspective games. No external assets."""
from pathlib import Path
import math
import random
import sys

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from functional_model.jsb_format import build_artx
from tools.compile_js import _build_title_palette, _harvest_source_colors, _quantize_sprites


def export(stem, images):
    target = ROOT/'storage'/stem
    colors = _harvest_source_colors(target.with_suffix('.HTML').read_text())
    palette = _build_title_palette(images, colors)
    sheets = _quantize_sprites(images, palette)
    target.with_suffix('.ARTX').write_bytes(build_artx(palette, sheets))


def rgb(v, scale=1):
    return tuple(max(0, min(255, round(scale*c))) for c in v)


def mix(a, b, t):
    return rgb([x+(y-x)*t for x,y in zip(a,b)])


def sky(night):
    rng = random.Random(842)
    im = Image.new('RGBA',(640,160))
    pen = ImageDraw.Draw(im)
    for y in range(160):
        col = mix((16,16,57),(118,94,157),y/160) if night else mix((39,123,214),(206,243,250),y/146)
        pen.line((0,y,639,y),col)
    if night:
        for _ in range(230):
            pen.point((rng.randrange(640),rng.randrange(120)), '#d9fbff')
    else:
        for x in range(0,640,70):
            y = rng.randrange(22,76)
            for j in range(5):
                h = rng.randrange(3,11)
                pen.rectangle((x+7*j,y-h,x+7*j+14,y+1),'#c6e8fa')
                pen.rectangle((x+7*j,y-h,x+7*j+14,y-2),'#f5fcff')
    pen.rectangle((202,42,222,62),'#fff9c9')
    for i, col in enumerate(['#8cbbd6','#6299ad','#407d83','#306267']):
        ink = rgb(bytes.fromhex(col[1:]),.48 if night else 1)
        for x in range(0,640,4):
            h = 100+i*15+int(14*math.sin(x*math.pi/64+i*2)+5*math.cos(x*math.pi/16+i))
            h=min(159,h)
            pen.rectangle((x,h,x+3,159),ink)
            if not i and h<91:
                pen.rectangle((x,h,x+3,91),'#b8c9e7' if night else '#f3faff')
    return im


def materials():
    rng = random.Random(512)
    colors = [0,0x86bf38,0x99603c,0x9496a4,0x747786,0x94562c,0x418c38,0xeacc89,
              0xc58447,0xb46938,0x414353,0xe3ac75,0x22cad7,0x323044,0xffc646]
    im = Image.new('RGBA',(64,240))
    for i, color in enumerate(colors):
        for x in range(16):
            for y in range(16):
                value = color
                shade = rng.choice([.8,.93,1,1,1.12,1.18])
                if i == 1 and y>2+rng.randrange(3):
                    value = colors[2]
                if i == 5:
                    shade *= [.75,1.05,1,.7,1.15][x%5]
                if i in (8,9) and (y%4==0 or (x+6*(y//4))%14==0):
                    shade *= .58
                if i == 4 and (y%5==0 or (x+4*(y//5))%8==0):
                    shade *= .61
                if i == 6 and rng.randrange(5)==0:
                    shade *= .56
                if i in (10,11,12) and rng.randrange(5):
                    value=colors[3]
                if y==15 or x==15:
                    shade *= .72
                for j,light in enumerate([1,.72,.45,1.2]):
                    c = colors[1] if i==1 and j==3 else value
                    im.putpixel((j*16+x,i*16+y),rgb(c.to_bytes(3,'big'),light*shade))
    return im


def starport():
    rng = random.Random(1977)
    im = Image.new('RGBA', (960,578))
    p = ImageDraw.Draw(im)
    for y in range(191):
        p.line((0,y,959,y),mix((5,6,31),(95,45,123),(y/190)**2))
    for _ in range(3200):
        x=rng.randrange(960)
        y=round(240-x*.26+rng.gauss(0,16))
        p.point((x,y),rng.choice(['#413276','#685399','#743f9d']))
    for _ in range(850):
        x,y=rng.randrange(960),rng.randrange(186)
        if rng.randrange(20)==0:
            p.line((x,y-3,x,y+3),'#9bafff')
            p.line((x-2,y,x+2,y),'#9bafff')
        p.point((x,y),rng.choice(['#fdfbd9','#8c9adf','#dca5f8']))
    for x,y,r in [(624,103,67),(312,82,19)]:
        p.ellipse((x-r-2,y-r-2,x+r+2,y+r+2),'#72bdff')
        for dy in range(-r,r+1):
            w=math.sqrt(r*r-dy*dy)
            p.line((x-w,y+dy,x+w,y+dy),mix((197,248,255),(52,66,172),.5+.5*dy/r))
            if w>5 and rng.randrange(4)==0:
                p.line((x-w+2,y+dy,x+w-2,y+dy),'#85a9fc')
        p.ellipse((x-r+14,y-r+9,x+r-1,y+r-1),'#1a1851')
    for layer in range(3):
        for i in range(0,960,9):
            h=round(rng.uniform(.3,1)*min(114,abs(i-480)*.37)*(1-layer*.33))
            y=190-h
            w=rng.randrange(8,25)
            p.rectangle((i,y,i+w,198),['#493076','#272555','#151634'][layer])
            p.line((i,y,i+w,y),'#907bbd')
            if h>36:
                p.line((i+4,y-14,i+4,y),'#6261aa',2)
                p.point((i+4,y-14),'#ff737c')
            for j in range(y+3,188,6):
                p.line((i+3,j,i+rng.randrange(4,w),j),rng.choice(['#ffd17b','#85d5ee','#493a87']))
    # Project the deck and vertical service panels to a common vanishing point.
    def pt(u,v,t):
        return round(480+u*t),round(181+v*t)
    def panel(u,v,a,b,t,s,color,edge=None):
        p.polygon([pt(u,v,t),pt(a,b,t),pt(a,b,s),pt(u,v,s)],color,edge)
    panel(-400,356,400,356,0,1.2,'#141331')
    for side in (-1,1):
        u=side*340
        panel(u,-61,u,356,0,1.2,'#12112a')
        for t in [1.3/(1+.37*k) for k in range(50)]:
            s=t/(1+t*.285)
            panel(0,356,u,356,t,s,'#363859','#697198')
            for a,b in [(24,30),(110,121),(220,248),(277,324)]:
                panel(side*a,356,side*b,356,t,s,'#1b1b3c')
            panel(side*225,356,side*233,356,t*.99,s,'#6cf8ff')
            for a,b in [(-60,-31),(-27,43),(55,185),(192,240),(252,333),(338,350)]:
                panel(u,a,u,b,t,s,'#474471','#8994bf')
                if b-a>40:
                    panel(u,a+6,u,b-10,.98*t,s*1.015,'#212148','#161631')
                    for v in range(a+16,b-14,12):
                        panel(u,v,u,v+4,.96*t,s*1.04,rng.choice(['#505482','#313761','#7a74a7']))
            for a,col in [(-61,'#85e9ff'),(44,'#ffbe63'),(246,'#fa6358'),(332,'#a9bcff')]:
                panel(u,a,u,a+7,t,.35*t+.65*s,col)
            panel(u,94,u,158,t,.68*t+.32*s,'#696991','#171936')
            panel(u,108,u,138,t,.77*t+.23*s,'#b0c0f0')
    return im


def fighter():
    im=Image.new('RGBA',(200,104))
    p=ImageDraw.Draw(im)
    ink='#100f29'
    for sign in (-1,1):
        def shape(coords,color,outline=None):
            p.polygon([(100+sign*u,v) for u,v in coords],color,outline)
        shape([(12,32),(92,63),(98,75),(32,68),(8,82)],'#687893',ink)
        shape([(13,33),(91,63),(96,70),(20,58)],'#e6e4d1')
        shape([(42,46),(64,54),(72,66),(47,62)],'#d53734')
        shape([(49,49),(56,52),(61,64),(55,63)],'#fff1ce')
        shape([(84,38),(87,38),(90,76),(82,76)],'#ceddf4',ink)
        shape([(84,40),(86,40),(86,53),(84,53)],'#ff5c37')
        shape([(10,60),(45,13),(52,14),(43,61)],'#deebef',ink)
        shape([(28,49),(45,15),(50,15),(44,47)],'#b42832')
        shape([(16,37),(28,29),(40,36),(44,75),(10,75)],'#8493ac',ink)
        shape([(17,38),(30,31),(38,40),(36,64),(18,64)],'#fff3d6')
        x=100+sign*27
        for r,col in [(18,ink),(16,'#8991ac'),(13,'#361840'),(11,'#ff3862'),(8,'#ffa080'),(5,'#ffffce')]:
            p.ellipse((x-r,74-r,x+r,74+r),col)
    p.polygon([(96,6),(104,6),(117,54),(110,88),(90,88),(83,54)],'#ecede4',ink)
    p.polygon([(96,23),(104,23),(111,49),(89,49)],'#183e72',ink)
    p.polygon([(97,24),(101,24),(95,45),(91,46)],'#57ebff')
    p.rectangle((92,57,108,83),'#6a728e',ink)
    for y in range(60,82,5):
        p.line((94,y,106,y),ink,2)
    return im


def flight_art():
    atlas=Image.new('RGBA',(600,160))
    for i,angle in enumerate([12,0,-12]):
        atlas.paste(fighter().rotate(angle),(200*i,0))
    p=ImageDraw.Draw(atlas)
    for sign in [-1,1]:
        p.polygon([(40,121),(40+sign*37,106),(40+sign*32,133),(40+sign*39,155),
                   (40,143)],'#272343','#ff936e',2)
        for y in range(121,145,5):
            p.line((40+sign*17,y,40+sign*29,y-4),'#9387b4',2)
    for r,col in [(16,'#0d0e23'),(13,'#9086a2'),(11,'#560e44'),(8,'#fb2953'),(5,'#fff389')]:
        p.ellipse((40-r,132-r,40+r,132+r),col)
    rng=random.Random(23)
    for r,col in [(25,'#ff3830'),(19,'#ff973e'),(13,'#ffffb3')]:
        p.polygon([(120+math.cos(i)*rng.uniform(.45,1)*r,132+math.sin(i)*rng.uniform(.4,1)*r)
                   for i in [n*.23 for n in range(28)]],col)
    return atlas


def tank_horizon():
    rng=random.Random(840)
    im=Image.new("RGBA",(1200,178))
    pen=ImageDraw.Draw(im)
    for y in range(178):
        pen.line((0,y,1199,y),mix((3,5,25),(72,30,104),(y/178)**2))
    for _ in range(305):
        pen.point((rng.randrange(1200),rng.randrange(135)),'#9bcaec')
    for y in range(-59,60):
        if y>6 and y%8<3:
            continue
        r=math.sqrt(59**2-y*y)
        pen.line((480-r,101+y,480+r,101+y),mix((255,225,90),(254,35,98),(y+59)/118))
    for layer in [0,1]:
        y0=162
        for x in range(0,1200,40):
            y=162 if x==1160 else rng.randrange(85+45*layer,171)
            pen.polygon([(x,y0),(x+40,y),(x+40,178),(x,178)],['#322267','#0c112b'][layer])
            pen.line((x,y0,x+40,y),'#48cbed' if layer else '#fa619e',2)
            pen.line((x,y0,x+20,177),'#29376d')
            y0=y
    return im


def race_car():
    im=Image.new('RGBA',(168,92))
    p=ImageDraw.Draw(im)
    p.ellipse((0,70,167,91),'#1b1922')
    for x in [12,130]:
        p.rounded_rectangle((x,40,x+25,83),5,'#19171e')
    p.polygon([(9,61),(17,35),(38,28),(51,6),(116,6),(131,28),(153,35),
               (160,61),(147,75),(21,75)],'#ce1824','#57132d',2)
    p.polygon([(39,32),(54,10),(113,10),(128,32)],'#202940','#ff9372',2)
    p.polygon([(45,29),(56,12),(99,12)],'#5476a0')
    p.polygon([(12,51),(20,35),(148,35),(157,51)],'#f94d33')
    for x in [30,129]:
        p.rectangle((x,17,x+8,42),'#401326')
        p.rectangle((x,17,x+3,42),'#ffab85')
    p.rectangle((8,14,159,21),'#ff5035','#340f21',2)
    p.rectangle((18,47,150,64),'#561527')
    for x in [29,47,121,139]:
        p.ellipse((x-7,49,x+7,62),'#ff2217','#ff9580',2)
        p.ellipse((x-3,52,x+3,58),'#ffce6b')
    p.rectangle((68,50,100,62),'#ffde8e')
    p.text((73,49),'084',fill='#342244')
    for x in range(34,137,9):
        p.rectangle((x,68,x+4,73),'#1f1821')
    return im


if __name__ == '__main__':
    export('MINDCRFT',[materials(),sky(False),sky(True)])
    export('STARWARS',[starport(),flight_art()])
    export('TANK',[tank_horizon()])
    export('RIDGERAC',[race_car()])
    from tools.pack_doom import main as pack_doom
    pack_doom()
