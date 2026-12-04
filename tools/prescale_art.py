#!/usr/bin/env python3
"""Pre-scale environment art for Godot, crisply, offline (never at runtime).

usage (repo root): python3 tools/prescale_art.py
- assets_src/hunto-town1-tiles.png (16 px tiles, farm/design/world) -> assets/tiles/hunto-town1-tiles-32.png
  integer 2x nearest, so tiles are 32 px (style bible section 1) and props match a 52 px hero.
  The JSON rects are doubled into assets/tiles/hunto-town1-tiles-32.json.
- assets_src/cloud-shrine-arena-composite.png (480x270, farm/world-scale) -> assets/backdrops/cloud-shrine-480.png
- assets_src/sf-10-tactics-cliff-v2.png (2688x1520 style frame) -> assets/backdrops/sf10-cliff-480.png
  box-filter downscale to 480x270 + 96-colour median-cut, no dither (alternative backdrop; it has
  characters painted in, so the battle uses the cloud shrine by default).
"""
import json, os
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, 'assets_src')


def tiles():
    im = Image.open(os.path.join(SRC, 'hunto-town1-tiles.png')).convert('RGBA')
    out = im.resize((im.width * 2, im.height * 2), Image.NEAREST)
    os.makedirs(os.path.join(ROOT, 'assets', 'tiles'), exist_ok=True)
    out.save(os.path.join(ROOT, 'assets', 'tiles', 'hunto-town1-tiles-32.png'), optimize=True)
    meta = json.load(open(os.path.join(SRC, 'hunto-town1-tiles.json')))
    for k, v in meta.items():
        if k == '_meta':
            v['tile'] = 32; v['size'] = [out.width, out.height]; v['image'] = 'hunto-town1-tiles-32.png'
            v['scale_note'] = '2x nearest of farm/design/world/hunto-town1-tiles.png'
            continue
        for f in ('x', 'y', 'w', 'h'):
            v[f] *= 2
    json.dump(meta, open(os.path.join(ROOT, 'assets', 'tiles', 'hunto-town1-tiles-32.json'), 'w'), indent=1)


def crisp_down(src, dst, size=(480, 270), colors=96):
    im = Image.open(src).convert('RGB')
    # crop to 16:9 first, then box-filter (area average) to the base resolution, then quantize
    w, h = im.size
    tw = int(h * 16 / 9)
    if tw < w:
        x0 = (w - tw) // 2; im = im.crop((x0, 0, x0 + tw, h))
    small = im.resize(size, Image.BOX)
    q = small.quantize(colors=colors, method=Image.MEDIANCUT, dither=Image.NONE).convert('RGB')
    q.save(dst, optimize=True)


def backdrops():
    d = os.path.join(ROOT, 'assets', 'backdrops'); os.makedirs(d, exist_ok=True)
    Image.open(os.path.join(SRC, 'cloud-shrine-arena-composite.png')).convert('RGB').save(os.path.join(d, 'cloud-shrine-480.png'))
    crisp_down(os.path.join(SRC, 'sf-10-tactics-cliff-v2.png'), os.path.join(d, 'sf10-cliff-480.png'))


if __name__ == '__main__':
    tiles(); backdrops(); print('ok')
