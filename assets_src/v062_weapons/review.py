#!/usr/bin/env python3
"""Review renders for the v0.6.2 weapon sets (not shipped).

usage: python3 assets_src/v062_weapons/review.py <hero> <weapon> <out_dir> [--scale 4]
  contact-<hero>-<weapon>-<anim>.png   every facing (rows s se e ne n) x every frame at 4x; column 0 = the v5
                                       original (same anim, or idle for new anims); grey cell borders, cyan feet line
  gif-<hero>-<weapon>-<anim>.gif       the anim at its fps, 4x, all five facings side by side
  strip-<hero>-<weapon>-<anim>.png     the GIF's frames laid out left to right (for reviewing without a player)
  overview-<hero>-<weapon>.png         every row of both sheets at 2x on one page
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import wcommon as W  # noqa: E402

BG = (118, 116, 128, 255)
GRID = (90, 88, 100, 255)
BASE = (60, 220, 230, 255)


def load(path_json):
    js = json.load(open(path_json))
    img = np.array(Image.open(os.path.join(os.path.dirname(path_json), js["image"])).convert("RGBA"))
    return js, img


def cell(js, img, anim, i):
    fr = js["frames"][js["anims"][anim]["frames"][i]]
    return img[fr["y"]:fr["y"] + fr["h"], fr["x"]:fr["x"] + fr["w"]]


def tile(a, s, anchor, border=True, bg=BG):
    h, w = a.shape[:2]
    im = Image.new("RGBA", (w, h), bg)
    im.alpha_composite(Image.fromarray(np.ascontiguousarray(a)))
    im = im.resize((w * s, h * s), Image.NEAREST)
    if border:
        d = ImageDraw.Draw(im)
        d.rectangle([0, 0, w * s - 1, h * s - 1], outline=GRID)
        y = (anchor[1] + 1) * s
        d.line([(0, y), (w * s, y)], fill=BASE)
    return im


def groups(js):
    g = []
    for a in js["anims"]:
        k = a.rsplit("_", 1)[0]
        if k not in g:
            g.append(k)
    return g


def review(hero, weapon, out, s=4):
    os.makedirs(out, exist_ok=True)
    stems = [("%s-%s" % (hero, weapon), hero), ("%s-%s-action" % (hero, weapon), hero + "-action")]
    over_rows = []
    for stem, vstem in stems:
        js, img = load(os.path.join(W.OUT, stem + ".json"))
        vjs, vimg = load(os.path.join(W.V5, vstem + ".json"))
        mjs, mimg = load(os.path.join(W.V5, hero + ".json"))
        Wc, Hc = js["cell"]
        anc = js["anchor"]
        for g in groups(js):
            dirs = ["%s_%s" % (g, d) for d in js["directions"]]
            n = max(js["anims"][a]["count"] for a in dirs)
            sheet = Image.new("RGBA", ((n + 1) * Wc * s + 8, len(dirs) * Hc * s), (70, 68, 78, 255))
            for r, a in enumerate(dirs):
                if a in vjs["anims"]:
                    ref = cell(vjs, vimg, a, 0)
                else:
                    ref = W.place(cell(mjs, mimg, "idle_" + a.rsplit("_", 1)[1], 0), mjs["anchor"], (Wc, Hc), anc)
                sheet.paste(tile(ref, s, anc), (0, r * Hc * s))
                for i in range(js["anims"][a]["count"]):
                    sheet.paste(tile(cell(js, img, a, i), s, anc), ((i + 1) * Wc * s + 8, r * Hc * s))
            sheet.save(os.path.join(out, "contact-%s-%s-%s.png" % (hero, weapon, g)))
            # GIF + strip (all facings side by side)
            frames = []
            for i in range(n):
                fr = Image.new("RGBA", (len(dirs) * Wc * s, Hc * s), BG)
                for k, a in enumerate(dirs):
                    c = js["anims"][a]["count"]
                    fr.paste(tile(cell(js, img, a, i % c), s, anc, False), (k * Wc * s, 0))
                frames.append(fr)
            fps = js["anims"][dirs[0]]["fps"]
            pal = [f.convert("RGB").quantize(colors=255, method=Image.MEDIANCUT) for f in frames]
            pal[0].save(os.path.join(out, "gif-%s-%s-%s.gif" % (hero, weapon, g)), save_all=True,
                        append_images=pal[1:], duration=int(1000 / fps), loop=0, disposal=2)
            strip = Image.new("RGBA", (n * Wc * 2, len(dirs) * Hc * 2), BG)
            for i in range(n):
                for k, a in enumerate(dirs):
                    c = js["anims"][a]["count"]
                    strip.paste(tile(cell(js, img, a, i % c), 2, anc), (i * Wc * 2, k * Hc * 2))
            strip.save(os.path.join(out, "strip-%s-%s-%s.png" % (hero, weapon, g)))
    return out


if __name__ == "__main__":
    a = sys.argv[1:]
    review(a[0], a[1], a[2], int(a[a.index("--scale") + 1]) if "--scale" in a else 4)
