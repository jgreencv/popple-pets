#!/usr/bin/env python3
"""Body sockets for the hero sheets: where the head, shoulders, hips and hands are in every frame.

  python3 assets_src/v06/gen_sockets.py            (run from the repo root; rewrites data/visuals/*_sockets.json)

Input : assets_src/v06/sockets_base.json = sockets placed by hand on idle frame 0 of each drawn direction.
Output: data/visuals/<gen>_<hero>_sockets.json = the same sockets for EVERY frame of every animation, relative to
        the feet anchor in sheet pixels (x as drawn; the engine mirrors x when it plays the row flipped).

How frames are tracked: the head box and the hip box of idle frame 0 are matched (exact colour, small search
window) against each frame. Head sockets move with the head match, hip sockets with the hip match, shoulders with
the mean of both. That follows the idle bob and the walk sway; on wide swings it is an approximation.

New sheet (e.g. a 104-112 px hero): point "sheets" at it and re-run. Sockets scale about the feet by
target_height / height until they are re-placed by hand in sockets_base.json.
"""
import json, os, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
HEAD = ("crown", "ear_l", "ear_r", "eye", "neck")
MID = ("sh_l", "sh_r", "back")
LOW = ("hip", "hip_l", "hip_r", "tail", "hand", "off")


def load(path):
    meta = json.load(open(os.path.join(ROOT, path)))
    img = np.array(Image.open(os.path.join(ROOT, os.path.dirname(path), meta["image"])).convert("RGBA")).astype(np.int32)
    key = (img[..., 0] << 16) | (img[..., 1] << 8) | img[..., 2]
    key = np.where(img[..., 3] > 0, key + 1, 0)
    return meta, key


def canvas(meta, key, fidx, pad=24):
    """One frame on a padded canvas whose (pad + ax, pad + ay) is the feet anchor. Returns (array, origin)."""
    f = meta["frames"][fidx]
    cell = key[f["y"]:f["y"] + f["h"], f["x"]:f["x"] + f["w"]]
    out = np.zeros((cell.shape[0] + pad * 2, cell.shape[1] + pad * 2), dtype=np.int64)
    out[pad:pad + cell.shape[0], pad:pad + cell.shape[1]] = cell
    return out, (pad + meta["anchor"][0], pad + meta["anchor"][1])


def match(tmpl, frame, origin, box, search):
    """Best (dx, dy) of template box (anchor-relative x0, y0, x1, y1) inside the frame."""
    x0, y0, x1, y1 = box
    best, arg = -1, (0, 0)
    ox, oy = origin
    solid = tmpl > 0
    for dy in range(-search, search + 1):
        for dx in range(-search, search + 1):
            ya, xa = oy + y0 + dy, ox + x0 + dx
            if ya < 0 or xa < 0 or ya + (y1 - y0) > frame.shape[0] or xa + (x1 - x0) > frame.shape[1]:
                continue
            win = frame[ya:ya + (y1 - y0), xa:xa + (x1 - x0)]
            score = int(np.sum((win == tmpl) & solid)) * 3 + int(np.sum((win > 0) == solid)) - (abs(dx) + abs(dy))
            if score > best:
                best, arg = score, (dx, dy)
    return arg


def run(hero, cfg):
    metas = [load(p) for p in cfg["sheets"]]
    m0, k0 = metas[0]
    ax, ay = m0["anchor"]
    scale = float(m0.get("target_height", cfg["height"])) / float(cfg["height"])
    base = {}
    for d, socks in cfg["dirs"].items():
        base[d] = {n: (None if v is None else [round((v[0] - ax) * scale), round((v[1] - ay) * scale)]) for n, v in socks.items()}
    out = {"hero": hero, "unit": "sheet px from the feet anchor", "target_height": m0.get("target_height", cfg["height"]),
           "sockets": list(HEAD + MID + LOW), "base": base, "anims": {}}
    tmpls = {}
    for d in base:
        an = m0["anims"].get("idle_" + d)
        if an is None:
            continue
        fr, org = canvas(m0, k0, an["frames"][0])
        b = base[d]
        hb = (b["crown"][0] - 16, b["crown"][1] - 6, b["crown"][0] + 16, b["crown"][1] + 22)
        lb = (b["hip"][0] - 16, b["hip"][1] - 10, b["hip"][0] + 16, b["hip"][1] + 8)
        cut = lambda bx: fr[org[1] + bx[1]:org[1] + bx[3], org[0] + bx[0]:org[0] + bx[2]].copy()
        tmpls[d] = (hb, cut(hb), lb, cut(lb))
    for meta, key in metas:
        for name, an in meta["anims"].items():
            if "_" not in name:
                continue
            stem, d = name.rsplit("_", 1)
            if d not in tmpls:
                continue
            hb, ht, lb, lt = tmpls[d]
            tumble = stem in cfg.get("tumble", [])
            frames = []
            for fidx in an["frames"]:
                fr, org = canvas(meta, key, fidx)
                hd = match(ht, fr, org, hb, 10 if stem != "idle" else 4)
                ld = match(lt, fr, org, lb, 6 if stem != "idle" else 2)
                md = (round((hd[0] + ld[0]) / 2), round((hd[1] + ld[1]) / 2))
                row = {}
                for group, dlt in ((HEAD, hd), (MID, md), (LOW, ld)):
                    for n in group:
                        v = base[d].get(n)
                        row[n] = None if v is None else [v[0] + dlt[0], v[1] + dlt[1]]
                frames.append(row)
            out["anims"][name] = {"tumble": tumble, "frames": frames}
    dst = os.path.join(ROOT, cfg["out"])
    with open(dst, "w") as fh:
        json.dump(out, fh, separators=(",", ":"))
    print("wrote", cfg["out"], len(out["anims"]), "anims")


if __name__ == "__main__":
    cfg = json.load(open(os.path.join(HERE, "sockets_base.json")))
    for hero, c in cfg["heroes"].items():
        if len(sys.argv) > 1 and hero not in sys.argv[1:]:
            continue
        run(hero, c)
