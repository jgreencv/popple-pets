"""Pale gold crown overlay for a sprite-set sheet: one crown per frame, seated on the head's top (PP-S76)."""
import json, sys
import numpy as np
from PIL import Image
P = {'b': (255, 246, 208), 'g': (236, 214, 150), 'h': (255, 240, 190), 'd': (176, 146, 82), 'o': (90, 64, 34)}
FRONT = ["..b..b..b..",
         "..g..g..g..",
         ".ogg.g.ggo.",
         ".ogghghggo.",
         ".oddddddd o".replace(' ', 'o'),
         ]
SIDE = ["..b..b..",
        "..g..g..",
        ".oggggo.",
        ".oghghgo",
        ".odddddo"]
def stamp(out, pat, x0, y0):
    for j, row in enumerate(pat):
        for i, ch in enumerate(row):
            if ch in P:
                x, y = x0 + i, y0 + j
                if 0 <= x < out.shape[1] and 0 <= y < out.shape[0]:
                    out[y, x, :3] = P[ch]; out[y, x, 3] = 255
def main(sheet_json, out_png):
    d = json.load(open(sheet_json))
    im = np.array(Image.open(sheet_json.replace('.json', '.png')).convert('RGBA'))
    out = np.zeros_like(im)
    side = d.get('faces') == 'side'
    for f in d['frames']:
        x, y, w, h = f['x'], f['y'], f['w'], f['h']
        a = im[y:y + h, x:x + w, 3] > 128
        rows = np.nonzero(a.any(1))[0]
        if rows.size == 0:
            continue
        top = rows[0]
        band = a[top:top + 4]
        cols = np.nonzero(band.any(0))[0]
        cx = int(round((cols[0] + cols[-1]) / 2))
        pat = FRONT
        x0 = x + cx - len(pat[0]) // 2
        y0 = y + top - len(pat) + 3      # seated three rows into the hair
        stamp(out, pat, x0, y0)
    Image.fromarray(out, 'RGBA').save(out_png)
if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
