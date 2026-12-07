#!/usr/bin/env python3
"""World Bible sprite kit contact sheets from assets/sprites/v062/manifest.json.

usage: python3 assets_src/v062_weapons/kits.py OUT_DIR
  OUT_DIR/kit-class-<weapon>.png  rows = hero x race (Hunfolk first), columns = idle s / e / n, walk e, draw mid,
                                  ready, each attack row's key frame (e facing for the action columns)
  OUT_DIR/kit-race-<race>.png     rows = hero x weapon, same columns
  OUT_DIR/kits.json               every sheet in the manifest: paths (repo-relative), hero, weapon, race, cell,
                                  anchor, anims, status
  OUT_DIR/kit-anim-<weapon>.gif   Hunfolk boy + girl, e facing: draw then the first attack (2x)
All 2x nearest, labelled, palette-quantised.
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
V062 = os.path.join(ROOT, "assets", "sprites", "v062")
RACES = [None, "yomayu", "sagiri", "iwabe", "rillkin"]
RACE_NAME = {None: "hunfolk", "yomayu": "yomayu", "sagiri": "sagiri", "iwabe": "iwabe", "rillkin": "rillkin"}
WEAPONS = ["sword", "spear", "bow", "staff", "knife"]
CLASS_NAME = {"sword": "Sword Master", "spear": "Lancer", "bow": "Archer", "staff": "Light Bearer",
              "knife": "Beast Tamer"}
ATTACKS = {"sword": ["slash1", "slash2", "rising"], "spear": ["thrust1", "thrust2", "sweep"],
           "bow": ["aim", "fire", "fire2"], "staff": ["cast", "throw"], "knife": ["stab1", "stab2", "whistle"]}
COLS = ["idle s", "idle e", "idle n", "walk e", "draw", "ready", "attack 1", "attack 2", "attack 3"]
BG = (96, 98, 112)
GRID = (78, 80, 92)
TXT = (235, 235, 240)
LOCK = {None: set(["sword", "spear", "bow", "staff", "knife"]), "sagiri": {"sword", "spear", "bow"},
        "rillkin": {"knife"}, "iwabe": {"staff"}, "yomayu": {"staff"}}
LABEL_W = 170
HEAD_H = 34
S = 4
G = 2  # gif scale
FONT = ImageFont.load_default(size=20)
FONT_S = ImageFont.load_default(size=17)
_cache = {}
# concept-sheet front views (x0, y0, x1, y1 in the 2688x1520 sheets): boy, girl
CONCEPT = {"sagiri": ("r02-sagiri.png", (282, 13, 780, 1082), (1545, 20, 1990, 1082)),
           "rillkin": ("r03-rillkin.png", (87, 188, 659, 1021), (1600, 195, 2056, 1021)),
           "iwabe": ("r04-iwabe.png", (40, 13, 699, 941), (1546, 13, 2016, 941)),
           "yomayu": ("r05-yomayu.png", (34, 13, 632, 1035), (1546, 13, 2070, 1035))}
CONCEPT_DIR = "/mnt/project-files/popple-pets/bible/character/art/races"


def sheet(path_json):
    if path_json not in _cache:
        js = json.load(open(path_json))
        img = np.array(Image.open(os.path.join(os.path.dirname(path_json), js["image"])).convert("RGBA"))
        _cache[path_json] = (js, img)
    return _cache[path_json]


def cell(path_json, anim, i):
    js, img = sheet(path_json)
    a = js["anims"].get(anim)
    if a is None:
        return None, None
    i = min(i, a["count"] - 1)
    fr = js["frames"][a["frames"][i]]
    return img[fr["y"]:fr["y"] + fr["h"], fr["x"]:fr["x"] + fr["w"]], tuple(js["anchor"])


def key_frame(a):
    ev = a.get("events") or {}
    for k in ("hit_frame", "release_frame", "whistle_frame"):
        if k in ev:
            return ev[k]
    if ev.get("hold_frames"):
        return ev["hold_frames"][0]
    return a["count"] // 2


def row_cells(entry):
    """[(array, anchor) or None] * len(COLS) for one manifest entry."""
    mj = os.path.join(V062, entry["sheet"])
    aj = os.path.join(V062, entry["action"])
    out = [cell(mj, "idle_s", 0), cell(mj, "idle_e", 0), cell(mj, "idle_n", 0), cell(mj, "walk_e", 2)]
    ajs = sheet(aj)[0]
    dr = ajs["anims"]["draw_e"]
    out.append(cell(aj, "draw_e", dr["count"] // 2))
    out.append(cell(aj, "ready_e", 0))
    for name in ATTACKS[entry["weapon"]]:
        a = ajs["anims"][name + "_e"]
        out.append(cell(aj, name + "_e", key_frame(a)))
    while len(out) < len(COLS):
        out.append((None, None))
    return out


def bbox_rel(arr, anchor):
    al = arr[:, :, 3] > 0
    ys, xs = np.nonzero(al)
    if not len(xs):
        return None
    return xs.min() - anchor[0], ys.min() - anchor[1], xs.max() - anchor[0], ys.max() - anchor[1]


def compose(title, rows, path):
    """rows: [(label, [(arr, anchor)...])]. One shared slot size (union of content boxes, feet aligned)."""
    x0 = y0 = 10 ** 6
    x1 = y1 = -10 ** 6
    for _, cells in rows:
        for arr, anc in cells:
            if arr is None:
                continue
            b = bbox_rel(arr, anc)
            if b:
                x0, y0, x1, y1 = min(x0, b[0]), min(y0, b[1]), max(x1, b[2]), max(y1, b[3])
    pad = 2
    sw, sh = (x1 - x0 + 1 + 2 * pad), (y1 - y0 + 1 + 2 * pad)
    W = LABEL_W + len(COLS) * sw * S
    H = HEAD_H * 2 + len(rows) * sh * S
    im = Image.new("RGB", (W, H), BG)
    dr = ImageDraw.Draw(im)
    dr.text((8, 6), title, fill=TXT, font=FONT)
    for c, name in enumerate(COLS):
        dr.text((LABEL_W + c * sw * S + 6, HEAD_H + 6), name, fill=TXT, font=FONT_S)
    for r, (label, cells) in enumerate(rows):
        top = HEAD_H * 2 + r * sh * S
        dr.line([(0, top), (W, top)], fill=GRID)
        for k, ln in enumerate(label.split("\n")):
            dr.text((8, top + 10 + 24 * k), ln, fill=TXT, font=FONT)
        # ground line
        gy = top + (pad - y0) * S + S
        dr.line([(LABEL_W, gy), (W, gy)], fill=GRID)
        for c, (arr, anc) in enumerate(cells):
            left = LABEL_W + c * sw * S
            dr.line([(left, top), (left, top + sh * S)], fill=GRID)
            if arr is None:
                continue
            ox = (pad - x0) - anc[0]
            oy = (pad - y0) - anc[1]
            tile = Image.new("RGBA", (sw, sh), (0, 0, 0, 0))
            src = Image.fromarray(arr)
            tile.alpha_composite(src, (0, 0), (max(0, -ox), max(0, -oy))) if (ox < 0 or oy < 0) else \
                tile.alpha_composite(src, (ox, oy))
            tile = tile.resize((sw * S, sh * S), Image.NEAREST)
            im.paste(tile, (left, top), tile)
    q = im.quantize(colors=256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    tmp = path + ".tmp.png"
    q.save(tmp, optimize=True)
    os.replace(tmp, path)
    return os.path.getsize(path)


def gif(weapon, entries, path):
    """Hunfolk boy + girl side by side, e facing: draw then the first attack, 2x."""
    seqs = []
    for e in entries:
        aj = os.path.join(V062, e["action"])
        js = sheet(aj)[0]
        seq = []
        for name in ("draw", ATTACKS[weapon][0]):
            a = js["anims"][name + "_e"]
            for i in range(a["count"]):
                seq.append((cell(aj, name + "_e", i), 1000 // a["fps"]))
        seqs.append(seq)
    n = max(len(s) for s in seqs)
    cw, ch = 112, 120
    frames, durs = [], []
    for k in range(n):
        im = Image.new("RGB", (cw * len(seqs) * G, ch * G), BG)
        dur = 80
        for j, s in enumerate(seqs):
            (arr, anc), d = s[min(k, len(s) - 1)]
            dur = d
            t = Image.fromarray(arr).resize((arr.shape[1] * G, arr.shape[0] * G), Image.NEAREST)
            im.paste(t, (j * cw * G, 0), t)
        frames.append(im.quantize(colors=128, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
        durs.append(dur)
    durs[-1] = 600
    tmp = path + ".tmp.gif"
    frames[0].save(tmp, save_all=True, append_images=frames[1:], duration=durs, loop=0, optimize=True)
    os.replace(tmp, path)
    return os.path.getsize(path)


def compare(race, ents, path):
    """concept front views (scaled to the sprite's 4x height) next to the s idle at 4x, boy then girl."""
    fn, bb, gb = CONCEPT[race]
    sheet_img = Image.open(os.path.join(CONCEPT_DIR, fn)).convert("RGB")
    tiles = []
    for hero, box in (("boy", bb), ("girl", gb)):
        e = next(v for (h, w, r), v in sorted(ents.items(), key=lambda kv: str(kv[0])) if h == hero and r == race)
        arr, anc = cell(os.path.join(V062, e["sheet"]), "idle_s", 0)
        al = arr[:, :, 3] > 0
        ys, xs = np.nonzero(al)
        spr = Image.fromarray(arr[ys.min():ys.max() + 1, xs.min():xs.max() + 1])
        spr = spr.resize((spr.width * S, spr.height * S), Image.NEAREST)
        con = sheet_img.crop(box)
        con = con.resize((int(con.width * spr.height / con.height), spr.height), Image.LANCZOS)
        tiles.append((hero, con, spr))
    pad = 24
    Hh = max(t[2].height for t in tiles) + 2 * pad + 40
    W = sum(t[1].width + t[2].width + 3 * pad for t in tiles) + pad
    im = Image.new("RGB", (W, Hh), (238, 232, 226))
    dr = ImageDraw.Draw(im)
    dr.text((pad, 8), "%s: concept front (left) vs sprite idle s at 4x (right)" % race, fill=(40, 30, 40), font=FONT)
    x = pad
    for hero, con, spr in tiles:
        y = Hh - pad - spr.height
        im.paste(con, (x, Hh - pad - con.height))
        x += con.width + pad
        bgt = Image.new("RGB", spr.size, (238, 232, 226))
        bgt.paste(spr, (0, 0), spr)
        im.paste(bgt, (x, y))
        x += spr.width + 2 * pad
    q = im.quantize(colors=256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    tmp = path + ".tmp.png"
    q.save(tmp, optimize=True)
    os.replace(tmp, path)
    return os.path.getsize(path)


def main(argv):
    out = argv[0]
    os.makedirs(out, exist_ok=True)
    man = json.load(open(os.path.join(V062, "manifest.json")))
    ents = {(s["hero"], s["weapon"], s.get("race")): s for s in man["sets"] if s["weapon"] in LOCK[s.get("race")]}
    sizes = {}
    missing = []
    for w in WEAPONS:
        rows = []
        for race in RACES:
            if w not in LOCK[race]:
                continue
            for hero in ("boy", "girl"):
                e = ents.get((hero, w, race))
                if not e:
                    missing.append("%s-%s-%s" % (hero, w, RACE_NAME[race]))
                    continue
                rows.append(("%s\n%s\n%s" % (hero, RACE_NAME[race], e["status"]), row_cells(e)))
        p = os.path.join(out, "kit-class-%s.png" % w)
        sizes[p] = compose("Class kit: %s (%s), rows = hero x race (locked), action columns facing e, 4x"
                           % (CLASS_NAME[w], w), rows, p)
    for race in RACES:
        rows = []
        for hero in ("boy", "girl"):
            for w in WEAPONS:
                e = ents.get((hero, w, race))
                if not e:
                    continue
                rows.append(("%s\n%s\n%s" % (hero, w, e["status"]), row_cells(e)))
        p = os.path.join(out, "kit-race-%s.png" % RACE_NAME[race])
        sizes[p] = compose("Race kit: %s, rows = hero x class weapon, action columns facing e, 4x" % RACE_NAME[race],
                           rows, p)
    for race in ("sagiri", "rillkin", "iwabe", "yomayu"):
        p = os.path.join(out, "compare-%s.png" % race)
        sizes[p] = compare(race, ents, p)
    for w in WEAPONS:
        es = [ents[(h, w, None)] for h in ("boy", "girl") if (h, w, None) in ents]
        p = os.path.join(out, "kit-anim-%s.gif" % w)
        sizes[p] = gif(w, es, p)
    # index
    idx = []
    for s in man["sets"]:
        if s["weapon"] not in LOCK[s.get("race")]:
            continue
        for kind, key in (("move", "sheet"), ("action", "action")):
            js = sheet(os.path.join(V062, s[key]))[0]
            idx.append({"path": "assets/sprites/v062/" + js["image"], "json": "assets/sprites/v062/" + s[key],
                        "kind": kind, "hero": s["hero"], "weapon": s["weapon"], "class": CLASS_NAME[s["weapon"]],
                        "race": RACE_NAME[s.get("race")], "cell": js["cell"], "anchor": js["anchor"],
                        "anims": sorted({k.rsplit("_", 1)[0] for k in js["anims"]},
                                        key=lambda a: list(js["anims"]).index(a + "_s")),
                        "status": s["status"]})
    kit = {"version": 1, "source": "assets/sprites/v062/manifest.json",
           "contact_sheets": sorted(os.path.basename(p) for p in sizes),
           "columns": COLS, "scale": S, "race_class_lock": {RACE_NAME[k]: sorted(v) for k, v in LOCK.items()},
           "mechanic_placeholder": "rillkin future Mechanic class uses the knife set (no new art)",
           "sheets": idx, "missing_combinations": missing}
    tmp = os.path.join(out, "kits.json.tmp")
    with open(tmp, "w") as fh:
        json.dump(kit, fh, indent=1)
        fh.write("\n")
    os.replace(tmp, os.path.join(out, "kits.json"))
    for p, n in sizes.items():
        print("%7.0f KB  %s" % (n / 1024, p))
    print("missing:", missing)


if __name__ == "__main__":
    main(sys.argv[1:])
