"""Final pass over assets/sprites/v063 sheets so the race art holds up at world size (the game draws hero
sheets at half size, at dusk, next to bold flat sprites): more saturation and contrast, a near-black plum
outline, and the outline grown one pixel outward so it survives the half-size draw.

    python3 assets_src/v063_races/punch.py        (run once after build.py; refuses to run twice)
    python3 assets_src/v063_races/punch.py yomayu (after `build.py yomayu` on an already punched folder: punches only
                                                   the sheets build.py listed under manifest "unpunched" that match)
"""
import glob
import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "sprites", "v063")
SAT, CON, PIVOT = 1.35, 1.28, 0.52
INK = np.array([34, 20, 40], dtype=np.float32)


def punch(path):
    im = Image.open(path).convert("RGBA")
    a = np.asarray(im).astype(np.float32)
    rgb, al = a[..., :3] / 255.0, a[..., 3] > 127
    lum = (rgb * [0.299, 0.587, 0.114]).sum(-1, keepdims=True)
    rgb = lum + (rgb - lum) * SAT
    rgb = (rgb - PIVOT) * CON + PIVOT
    rgb = np.clip(rgb, 0, 1) * 255.0
    # darkest pixels on the silhouette edge become ink
    pad = np.pad(al, 1)
    edge = al & ~(pad[:-2, 1:-1] & pad[2:, 1:-1] & pad[1:-1, :-2] & pad[1:-1, 2:])
    rgb[edge] = rgb[edge] * 0.25 + INK * 0.75
    # grow the outline one pixel outward
    grow = ~al & (pad[:-2, 1:-1] | pad[2:, 1:-1] | pad[1:-1, :-2] | pad[1:-1, 2:])
    rgb[grow] = INK
    out = np.dstack([rgb, np.where(al | grow, 255, 0)]).astype(np.uint8)
    Image.fromarray(out, "RGBA").save(path, optimize=True)


def main(filters):
    mpath = os.path.join(ROOT, "manifest.json")
    man = json.load(open(mpath))
    if filters:
        todo = [f for f in man.get("unpunched", []) if any(k in f for k in filters)]
        if not todo:
            sys.exit("nothing unpunched matches %s: rebuild those sheets with build.py first" % filters)
        for f in todo:
            punch(os.path.join(ROOT, f))
            print("punched", f)
        left = [f for f in man["unpunched"] if f not in todo]
        if left:
            man["unpunched"] = left
        else:
            del man["unpunched"]
        json.dump(man, open(mpath, "w"), indent=1)
        return
    if man.get("unpunched"):
        sys.exit("some sheets are unpunched (%s): run punch.py with a filter" % man["unpunched"])
    if man.get("punched"):
        sys.exit("already punched: rebuild the sheets with build.py first")
    for p in sorted(glob.glob(os.path.join(ROOT, "*.png"))):
        punch(p)
    man["punched"] = True
    json.dump(man, open(mpath, "w"), indent=1)


if __name__ == "__main__":
    main(sys.argv[1:])
