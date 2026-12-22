"""Studio reviewer, sprite pass (Dec 22, ALIGNMENT PP-S33, PP-S37, PP-S41).

Checks a sprite frame at game size against the Final Fantasy Tactics Advance craft rules on the canvas:
  - colours: 16 or fewer (one GBA-style palette)
  - outline: the outer edge is drawn in the sprite's darkest colours, not left soft
  - face: at least 2 dark eye pixels with skin or body colour around them in the head
  - size: people about 30 to 36 px tall, Popples about 20 to 24 px
Prints PASS or FAIL per rule. Usage: python3 tools/review/sprite_check.py <png> [--kind person|popple]
A frame from a sheet can be given as <png>@x,y,w,h.
"""
import sys
from PIL import Image
import numpy as np


def load(arg):
    path, _, box = arg.partition("@")
    im = Image.open(path).convert("RGBA")
    if box:
        x, y, w, h = map(int, box.split(","))
        im = im.crop((x, y, x + w, y + h))
    bb = im.getbbox()
    return im.crop(bb) if bb else im


def check(im, kind):
    a = np.array(im).astype(int)
    on = a[:, :, 3] > 0
    cols = {tuple(c) for c in a[on][:, :3].tolist()}
    lum = lambda c: 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]
    dark_cut = sorted(lum(c) for c in cols)[max(0, len(cols) // 5)] if cols else 0
    edge = on & ~(np.pad(on, 1)[2:, 1:-1] & np.pad(on, 1)[:-2, 1:-1] & np.pad(on, 1)[1:-1, 2:] & np.pad(on, 1)[1:-1, :-2])
    edge_dark = np.mean([lum(a[y, x]) <= dark_cut for y, x in zip(*np.nonzero(edge))]) if edge.any() else 0
    h = im.height
    head = a[: max(1, int(h * (0.45 if kind == "person" else 0.6)))]
    hon = head[:, :, 3] > 0
    darkest = min(lum(c) for c in cols)
    eyes = 0
    for y, x in zip(*np.nonzero(hon)):
        if lum(head[y, x]) <= darkest + 12 and 1 <= x < head.shape[1] - 1 and hon[y, x - 1] and hon[y, x + 1]:
            if lum(head[y, x - 1]) > darkest + 40 or lum(head[y, x + 1]) > darkest + 40:
                eyes += 1
    lo, hi = (30, 36) if kind == "person" else (20, 24)
    return [
        ("colours", len(cols) <= 16, f"{len(cols)} (16 or fewer)"),
        ("outline", edge_dark >= 0.6, f"{edge_dark:.0%} of the edge is dark (60% or more)"),
        ("face", eyes >= 2, f"{eyes} eye pixels inside the head"),
        ("size", lo <= h <= hi, f"{im.width} x {h} px (height {lo} to {hi})"),
    ]


if __name__ == "__main__":
    kind = "popple" if "--kind" in sys.argv and sys.argv[sys.argv.index("--kind") + 1] == "popple" else "person"
    arg = sys.argv[1]
    res = check(load(arg), kind)
    for name, ok, detail in res:
        print(f"{'PASS' if ok else 'FAIL'}  {name:8s} {detail}")
    sys.exit(0 if all(r[1] for r in res) else 1)
