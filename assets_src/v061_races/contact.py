#!/usr/bin/env python3
"""Self-check contact sheets for the v0.6.1 race sheets (not shipped).

usage: python3 assets_src/v061_races/contact.py <race> [--out DIR] [--scale 4]
  anim-<race>-<hero>-<anim>.png  every frame of every facing at --scale, Hunfolk frame 0 in column 0,
                                 cell borders (grey), feet anchor line (cyan)
  contact-<race>.png             idle frame 0, s se e ne n, both heroes, beside Hunfolk at 3x, head ruler
  swap-<race>-<hero>.png         idle s/e/n with 4 class palette swaps (from class_looks.json ramps)
  sil-lineup.png                 black silhouettes, idle s and e, Hunfolk + every built race
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import common as C  # noqa: E402

BG = (118, 116, 128, 255)
GRID = (90, 88, 100, 255)
BASE = (60, 220, 230, 255)


def load(path_json):
    js = json.load(open(path_json))
    img = np.array(Image.open(os.path.join(os.path.dirname(path_json), js["image"])).convert("RGBA"))
    return js, img


def cell_of(js, img, anim, i):
    fr = js["frames"][js["anims"][anim]["frames"][i]]
    return img[fr["y"]:fr["y"] + fr["h"], fr["x"]:fr["x"] + fr["w"]]


def fit(a, a_anchor, cell, anchor):
    W, H = cell
    out = np.zeros((H, W, 4), np.uint8)
    dx, dy = anchor[0] - a_anchor[0], anchor[1] - a_anchor[1]
    h, w = a.shape[:2]
    ys, xs = max(0, dy), max(0, dx)
    out[ys:min(H, dy + h), xs:min(W, dx + w)] = a[ys - dy:min(H, dy + h) - dy, xs - dx:min(W, dx + w) - dx]
    return out


def tile(a, scale, anchor, border=True):
    h, w = a.shape[:2]
    bg = Image.new("RGBA", (w, h), BG)
    bg.alpha_composite(Image.fromarray(a))
    im = bg.resize((w * scale, h * scale), Image.NEAREST)
    d = ImageDraw.Draw(im)
    if border:
        d.rectangle([0, 0, w * scale - 1, h * scale - 1], outline=GRID)
        y = (anchor[1] + 1) * scale
        d.line([(0, y), (w * scale, y)], fill=BASE)
    return im


def anim_sheets(race, hero, out, scale):
    for kind in C.KINDS:
        stem = "%s-%s" % (hero, race) + ("" if kind == "move" else "-action")
        js, img = load(os.path.join(C.OUT, stem + ".json"))
        vjs, vimg = load(os.path.join(C.V5, (hero if kind == "move" else hero + "-action") + ".json"))
        groups = []
        for a in js["anims"]:
            g = a.rsplit("_", 1)[0]
            if g not in groups:
                groups.append(g)
        W, H = js["cell"]
        for g in groups:
            dirs = [g + "_" + d for d in js["directions"]]
            n = max(js["anims"][a]["count"] for a in dirs)
            sheet = Image.new("RGBA", ((n + 1) * W * scale + 8, len(dirs) * H * scale), (70, 68, 78, 255))
            for r, a in enumerate(dirs):
                ref = fit(cell_of(vjs, vimg, a, 0), vjs["anchor"], (W, H), js["anchor"])
                sheet.paste(tile(ref, scale, js["anchor"]), (0, r * H * scale))
                for i in range(js["anims"][a]["count"]):
                    sheet.paste(tile(cell_of(js, img, a, i), scale, js["anchor"]),
                                ((i + 1) * W * scale + 8, r * H * scale))
            sheet.save(os.path.join(out, "anim-%s-%s-%s.png" % (race, hero, g)))


def contact(race, out):
    scale = 3
    rows = []
    for hero in C.HEROES:
        js, img = load(os.path.join(C.OUT, "%s-%s.json" % (hero, race)))
        vjs, vimg = load(os.path.join(C.V5, hero + ".json"))
        W, H = js["cell"]
        Wc = max(W, 64) + 8
        Hc = max(H, 96) + 6
        anc = (Wc // 2, Hc - 4)
        strip = Image.new("RGBA", (Wc * 10 * scale + 60, Hc * scale), BG)
        d = ImageDraw.Draw(strip)
        for k, dd in enumerate(js["directions"]):
            v = fit(cell_of(vjs, vimg, "idle_" + dd, 0), vjs["anchor"], (Wc, Hc), anc)
            r = fit(cell_of(js, img, "idle_" + dd, 0), js["anchor"], (Wc, Hc), anc)
            strip.paste(tile(v, scale, anc, False), (60 + (2 * k) * Wc * scale, 0))
            strip.paste(tile(r, scale, anc, False), (60 + (2 * k + 1) * Wc * scale, 0))
        gy = (anc[1] + 1) * scale
        d.line([(0, gy), (strip.width, gy)], fill=BASE)
        # head ruler: 22 px heads (v5 head ~23 px) from the ground up
        for hh in range(0, 6):
            y = gy - hh * 22 * scale
            d.line([(0, y), (50, y)], fill=(255, 255, 255, 255))
            d.text((4, y - 12), "%dh" % hh, fill=(255, 255, 255, 255))
        rows.append(strip)
    sheet = Image.new("RGBA", (max(r.width for r in rows), sum(r.height for r in rows)), BG)
    y = 0
    for r in rows:
        sheet.paste(r, (0, y))
        y += r.height
    sheet.save(os.path.join(out, "contact-%s.png" % race))


def swaps(race, out):
    cl = json.load(open(os.path.join(C.ROOT, "data", "visuals", "class_looks.json")))
    ramps = cl["ramps"]
    looks = [{"cape": "red"}, {"cape": "white", "sash": "slate"}, {"cape": "olive", "sash": "green"},
             {"cape": "pale_gold", "sash": "white", "legs": "cream"}]
    for hero in C.HEROES:
        js, img = load(os.path.join(C.OUT, "%s-%s.json" % (hero, race)))
        W, H = js["cell"]
        sheet = Image.new("RGBA", (W * 3 * 5 * 2, H * 2), BG)
        for k, dd in enumerate(["s", "e", "n"]):
            base = cell_of(js, img, "idle_" + dd, 0).copy()
            variants = [base]
            for lk in looks:
                a = base.copy()
                for part, rn in lk.items():
                    src = C.PARTS[hero].get(part, [])
                    dst = ramps[rn]
                    for i, c in enumerate(src):
                        j = int(round(i * (len(dst) - 1) / max(1, len(src) - 1)))
                        m = C.color_mask(base, [c])
                        a[m] = C.rgba(dst[j])
                variants.append(a)
            for v, a in enumerate(variants):
                sheet.paste(tile(a, 2, js["anchor"], False), ((k * 5 + v) * W * 2, 0))
        sheet.save(os.path.join(out, "swap-%s-%s.png" % (race, hero)))


def rolls(race, out):
    """roll-<race>-<hero>.png: per facing, the 6 v5 roll frames then the 6 race frames, 3x, feet line."""
    for hero in C.HEROES:
        js, img = load(os.path.join(C.OUT, "%s-%s-action.json" % (hero, race)))
        vjs, vimg = load(os.path.join(C.V5, hero + "-action.json"))
        W, H = js["cell"]
        sc = 3
        sheet = Image.new("RGBA", (12 * W * sc + 12, 5 * H * sc), (70, 68, 78, 255))
        for r, d in enumerate(js["directions"]):
            a = "roll_" + d
            for i in range(6):
                ref = fit(cell_of(vjs, vimg, a, i), vjs["anchor"], (W, H), js["anchor"])
                sheet.paste(tile(ref, sc, js["anchor"]), (i * W * sc, r * H * sc))
                sheet.paste(tile(cell_of(js, img, a, i), sc, js["anchor"]), ((6 + i) * W * sc + 12, r * H * sc))
        sheet.save(os.path.join(out, "roll-%s-%s.png" % (race, hero)))


def silhouettes(out):
    races = [r for r in ["yomayu", "iwabe", "sagiri", "rillkin"]
             if os.path.exists(os.path.join(C.OUT, "girl-%s.json" % r))]
    scale = 2
    Wc, Hc = 104, 140
    anc = (Wc // 2, Hc - 4)
    sheet = Image.new("RGBA", (Wc * scale * 2 * (len(races) + 1), Hc * scale * 2), (235, 232, 226, 255))
    for hi, hero in enumerate(C.HEROES):
        col = 0
        for race in ["hunfolk"] + races:
            p = os.path.join(C.V5, hero + ".json") if race == "hunfolk" else os.path.join(C.OUT, "%s-%s.json" % (hero, race))
            js, img = load(p)
            for dd in ("s", "e"):
                a = fit(cell_of(js, img, "idle_" + dd, 0), js["anchor"], (Wc, Hc), anc).copy()
                m = a[:, :, 3] > 0
                a[m] = (20, 18, 24, 255)
                im = Image.fromarray(a).resize((Wc * scale, Hc * scale), Image.NEAREST)
                sheet.alpha_composite(im, (col * Wc * scale, hi * Hc * scale))
                col += 1
    sheet.save(os.path.join(out, "sil-lineup.png"))


def main(argv):
    out = os.path.join("/tmp/claude-0/-home-user/419f8244-33ea-59c0-8177-3813d2824d9c/scratchpad/team/races")
    scale = 4
    race = None
    i = 0
    while i < len(argv):
        if argv[i] == "--out":
            out = argv[i + 1]
            i += 2
        elif argv[i] == "--scale":
            scale = int(argv[i + 1])
            i += 2
        else:
            race = argv[i]
            i += 1
    os.makedirs(out, exist_ok=True)
    for hero in C.HEROES:
        anim_sheets(race, hero, out, scale)
    contact(race, out)
    rolls(race, out)
    swaps(race, out)
    silhouettes(out)
    print("contact sheets in", out)


if __name__ == "__main__":
    main(sys.argv[1:])
