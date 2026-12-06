#!/usr/bin/env python3
"""Bakes the v0.4 UI font into BMFont files Godot imports as bitmap FontFiles.

Source: DotGothic16 (Fontworks Inc., SIL Open Font License 1.1), a pixel font drawn on a 16 px grid.
The TTF is vendored, subset to Latin, in assets_src/fonts/ (licence: assets/fonts/OFL-DotGothic16.txt).

The game's world and UI units are half-pixels of the 960x540 base (stretch scale 2). These fonts are drawn on
the 960x540 pixel grid: glyphs are rendered at 16 px with no antialiasing, and the FontFile is used with
fixed_size 18, so font_size 9 draws them at 0.5 scale = one glyph pixel per native 960x540 pixel (crisp, the
"2x detail" text), and font_size 18 draws them pixel-doubled (the chunky display size for titles).

  assets/fonts/ui.fnt / .png            regular, white with a 1 px ink outline (tint with font_color)
  assets/fonts/ui_ink.fnt / .png        regular, no outline (ink on paper: the Popple Scroll)
  assets/fonts/ui_bold.fnt / .png       bold (1 px horizontal smear), with the ink outline
  assets/fonts/ui_bold_ink.fnt / .png   bold, no outline

Metrics (native px): line height 22, base 16, cap height 13. Caps sit 2 px above the baseline so the
existing layouts (drawn for the old 5x7 font: baseline = top + 8 logical) keep their vertical rhythm.

usage: python3 tools/make_ui_font.py
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageChops

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, '..')
TTF = os.path.join(ROOT, 'assets_src', 'fonts', 'DotGothic16-Latin.ttf')
OUT = os.path.join(ROOT, 'assets', 'fonts')
INK = (26, 18, 32, 255)
SIZE = 16
LINE_H = 22
BASE = 16
CAPS_ABOVE_BASE = 2

CHARS = [chr(c) for c in range(32, 127)] + list('·×éèü–—‘’“”…•←↑→↓★☆●○▲▼◆')


def render(font, ch, bold):
    im = Image.new('L', (40, 40), 0)
    d = ImageDraw.Draw(im)
    d.fontmode = '1'
    d.text((8, 4), ch, font=font, fill=255)
    if bold:
        im = ImageChops.lighter(im, ImageChops.offset(im, 1, 0))
    return im


def bake(name, outline, bold):
    font = ImageFont.truetype(TTF, SIZE)
    h_box = render(font, 'H', False).getbbox()
    caps_bottom = h_box[3]  # exclusive row of the H baseline in the render canvas
    glyphs = []
    for ch in CHARS:
        im = render(font, ch, bold)
        adv = int(round(font.getlength(ch))) + (1 if bold else 0)
        if ch == ' ':
            adv = 7
        box = im.getbbox()
        if box is None:
            glyphs.append((ch, None, 0, 0, adv))
            continue
        pad = 1 if outline else 0
        x0, y0, x1, y1 = box[0] - pad, box[1] - pad, box[2] + pad, box[3] + pad
        g = im.crop((x0, y0, x1, y1))
        rgba = Image.new('RGBA', g.size, (0, 0, 0, 0))
        if outline:
            o = g
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    o = ImageChops.lighter(o, ImageChops.offset(g, dx, dy))
            rgba.paste(Image.new('RGBA', g.size, INK), (0, 0), o)
        rgba.paste(Image.new('RGBA', g.size, (255, 255, 255, 255)), (0, 0), g)
        xoff = x0 - 8
        yoff = BASE - CAPS_ABOVE_BASE - (caps_bottom - y0)
        glyphs.append((ch, rgba, xoff, yoff, adv))
    # pack in rows
    W = 256
    x = y = 0
    row_h = 0
    placed = []
    for ch, im, xo, yo, adv in glyphs:
        if im is None:
            placed.append((ch, 0, 0, 0, 0, xo, yo, adv))
            continue
        w, h = im.size
        if x + w + 1 > W:
            x = 0
            y += row_h + 1
            row_h = 0
        placed.append((ch, x, y, w, h, xo, yo, adv, im))
        x += w + 1
        row_h = max(row_h, h)
    H = y + row_h + 1
    H = 1 << (H - 1).bit_length()
    atlas = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    lines = []
    for p in placed:
        ch, px, py, w, h, xo, yo, adv = p[:8]
        if len(p) == 9:
            atlas.paste(p[8], (px, py))
        lines.append(f'char id={ord(ch)} x={px} y={py} width={w} height={h} xoffset={xo} yoffset={yo} xadvance={adv} page=0 chnl=15')
    atlas.save(os.path.join(OUT, name + '.png'))
    with open(os.path.join(OUT, name + '.fnt'), 'w') as f:
        f.write(f'info face="{name}" size=18 bold={1 if bold else 0} italic=0 charset="" unicode=1 stretchH=100 smooth=0 aa=0 padding=0,0,0,0 spacing=1,1\n')
        f.write(f'common lineHeight={LINE_H} base={BASE} scaleW={W} scaleH={H} pages=1 packed=0\n')
        f.write(f'page id=0 file="{name}.png"\n')
        f.write(f'chars count={len(lines)}\n')
        f.write('\n'.join(lines) + '\n')


def subset():
    """Subsets the full DotGothic16 TTF (from google/fonts) to Latin + the symbols above, once."""
    full = os.path.join(ROOT, 'assets_src', 'fonts', 'DotGothic16-Regular.ttf')
    if os.path.exists(TTF) or not os.path.exists(full):
        return
    from fontTools import subset as fts
    opts = fts.Options()
    opts.layout_features = []
    s = fts.Subsetter(opts)
    f = fts.load_font(full, opts)
    s.populate(unicodes=[ord(c) for c in CHARS])
    s.subset(f)
    fts.save_font(f, TTF, opts)
    os.remove(full)


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    subset()
    bake('ui', True, False)
    bake('ui_ink', False, False)
    bake('ui_bold', True, True)
    bake('ui_bold_ink', False, True)
    print('ok')
