"""scratch check: strips of selected anims from a built sheet."""
import json, sys, os
import numpy as np
from PIL import Image, ImageDraw
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'sprites', 'v063')
S = '/tmp/claude-0/-home-user/419f8244-33ea-59c0-8177-3813d2824d9c/scratchpad/'
name, keys, z = sys.argv[1], sys.argv[2].split(','), int(sys.argv[3]) if len(sys.argv) > 3 else 3
js = json.load(open(os.path.join(OUT, name + '.json')))
sh = Image.open(os.path.join(OUT, js['image']))
cw, ch = js['cell']
rows = []
for k in keys:
    a = js['anims'][k]
    tiles = [sh.crop((f['x'], f['y'], f['x'] + cw, f['y'] + ch)) for f in (js['frames'][i] for i in a['frames'])]
    r = Image.new('RGBA', (len(tiles) * (cw + 2), ch), (110, 130, 110, 255))
    for i, t in enumerate(tiles):
        r.alpha_composite(t, (i * (cw + 2), 0))
    d = ImageDraw.Draw(r); d.text((2, 2), k, fill=(255, 255, 0, 255))
    rows.append(r)
W = max(r.width for r in rows)
c = Image.new('RGB', (W, sum(r.height for r in rows)), (60, 60, 60))
y = 0
for r in rows:
    c.paste(r, (0, y)); y += r.height
c = c.resize((c.width * z, c.height * z), Image.NEAREST)
c.save(S + 'peek.png'); print(c.size)
