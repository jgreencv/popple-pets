#!/usr/bin/env python3
"""Bakes the 5x7 Popple Pets pixel font into BMFont files Godot imports as bitmap FontFiles.
  assets/fonts/px.fnt / px.png        white glyphs with a baked dark outline (tint with font_color)
  assets/fonts/px_ink.fnt / px_ink.png  plain glyphs, no outline (ink on paper: the Popple Scroll)
Lowercase maps to the uppercase glyphs. usage: python3 tools/make_pixel_font.py"""
import os, sys
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from pixel_glyphs import GLYPHS

INK = (26, 18, 32, 255)
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'fonts')

def bake(name, outline):
    chars = list(GLYPHS.keys())
    cw, ch, per = 8, 10, 16
    W, H = cw * per, ch * ((len(chars) + per - 1) // per)
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    px = im.load()
    lines = []
    for i, c in enumerate(chars):
        rows = GLYPHS[c].split('|'); gw = len(rows[0])
        ox, oy = (i % per) * cw, (i // per) * ch
        on = lambda x, y: 0 <= y < 7 and 0 <= x < gw and rows[y][x] == '#'
        for y in range(-1, 8):
            for x in range(-1, gw + 1):
                if on(x, y):
                    px[ox + 1 + x, oy + 1 + y] = (255, 255, 255, 255)
                elif outline and any(on(x + dx, y + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
                    px[ox + 1 + x, oy + 1 + y] = INK
        codes = {ord(c)} | ({ord(c.lower())} if c.lower() != c else set())
        for code in codes:
            lines.append(f'char id={code} x={ox} y={oy} width={gw + 2} height=9 xoffset=-1 yoffset=0 xadvance={gw + 1} page=0 chnl=15')
    im.save(os.path.join(OUT, name + '.png'))
    with open(os.path.join(OUT, name + '.fnt'), 'w') as f:
        f.write(f'info face="{name}" size=9 bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=0 aa=0 padding=0,0,0,0 spacing=0,0\n')
        f.write(f'common lineHeight=11 base=8 scaleW={W} scaleH={H} pages=1 packed=0\n')
        f.write(f'page id=0 file="{name}.png"\n')
        f.write(f'chars count={len(lines)}\n')
        f.write('\n'.join(lines) + '\n')

os.makedirs(OUT, exist_ok=True)
bake('px', True)
bake('px_ink', False)
print('ok')
