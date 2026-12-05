#!/usr/bin/env python3
"""Renders each area to a PNG preview (PIL) or ASCII fallback.

Usage: python3 tools/world/preview.py [area_id ...] [--out DIR] [--scale N]
Default out: /mnt/project-files/popple-pets/farm/environment/maps/
Legend: terrain in the town palette; props drawn as their sprite box rising from the ground point (colossal in
red outline), scatter simulated (the engine's own seed will differ), exits magenta, arenas white outline,
vistas cyan, harvest nodes orange, doors gold, launch/docks teal, wilds violet dots, points white dots.
"""
from __future__ import annotations

import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
import worldlib as W  # noqa: E402

REACH = "--reach" in sys.argv
OUT = "/mnt/project-files/popple-pets/farm/environment/maps/"


def hexrgb(h, a=255):
    return (int(h[1:3], 16), int(h[3:5], 16), int(h[5:7], 16), a)


def main():
    args = [x for x in sys.argv[1:] if x != "--reach"]
    out = OUT
    scale = 6
    if "--out" in args:
        i = args.index("--out")
        out = args[i + 1]
        del args[i:i + 2]
    if "--scale" in args:
        i = args.index("--scale")
        scale = int(args[i + 1])
        del args[i:i + 2]
    hunto = W.load_json("data/world/hunto.json")
    ids = args or [a["id"] for a in hunto["areas"]]
    kit = W.load_kit()
    pals = W.load_json("data/world/palettes.json")
    os.makedirs(out, exist_ok=True)
    try:
        from PIL import Image, ImageDraw  # noqa: F401
        have_pil = True
    except ImportError:
        have_pil = False
    for aid in ids:
        ar = W.load_area(aid)
        grid, _ = W.area_grid(ar)
        if have_pil:
            render_png(ar, grid, kit, pals.get(ar.get("palette", aid), pals.get("suiren")), os.path.join(out, aid + ".png"), scale)
        else:
            with open(os.path.join(out, aid + ".txt"), "w") as f:
                f.write("\n".join("".join(r) for r in grid))
        print("preview:", aid)


def kit_size(k):
    if "standin" in k:
        return k["standin"]["size"]
    if "src" in k and "rect" in k["src"]:
        return k["src"]["rect"][2:]
    return [32, 32]


def kit_color(k, pal):
    if "standin" in k:
        c = k["standin"]["colors"][0]
        if k.get("tint") and k["tint"] in pal.get("slots", {}):
            c = pal["slots"][k["tint"]]
        return hexrgb(c)
    return (200, 170, 150, 255)


def render_png(ar, grid, kit, pal, path, S):
    from PIL import Image, ImageDraw
    h = len(grid)
    w = len(grid[0])
    img = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 255))
    d = ImageDraw.Draw(img, "RGBA")
    T = pal["terrain"]
    water = pal.get("water", ["#4a6a9a", "#3a5a8a", "#6a9aca"])
    sky = pal.get("sky", ["#2a2450", "#5a4a8a", "#c8789a", "#ffcf8a"])
    rng = random.Random(1)
    for j in range(h):
        for i in range(w):
            c = grid[j][i]
            if c in T:
                col = T[c][(i * 7 + j * 3) % 3 if (i + j) % 4 == 0 else 0]
            elif c == "~":
                col = water[0] if (i + j) % 5 else water[2]
            elif c == "=":
                col = "#a8784a"
            elif c in "bv":
                col = "#9a6a48" if c == "b" else "#8a5a3a"
            elif c == "x":
                col = sky[min(3, j * 4 // h)]
            else:
                col = "#ff00ff"
            d.rectangle([i * S, j * S, i * S + S - 1, j * S + S - 1], fill=hexrgb(col))
    # cliff shading: darker bottom edge where cliff meets lower ground
    for j in range(h - 1):
        for i in range(w):
            if grid[j][i] == "c" and grid[j + 1][i] != "c":
                d.rectangle([i * S, j * S + S - 2, i * S + S - 1, j * S + S - 1], fill=(20, 15, 25, 160))
    # simulated scatter
    items = []
    for s in ar.get("scatter", []):
        kits = s["kit"] if isinstance(s["kit"], list) else [s["kit"]]
        on = s.get("on", "g")
        x, y, rw, rh = s["rect"]
        cand = [(i, j) for j in range(y, min(h, y + rh)) for i in range(x, min(w, x + rw)) if grid[j][i] in on]
        r = random.Random(s.get("seed", 0))
        r.shuffle(cand)
        placed = []
        gap = s.get("gap", 2)
        for (i, j) in cand:
            if len(placed) >= s["count"]:
                break
            if all(abs(i - a) >= gap or abs(j - b) >= gap for a, b in placed):
                placed.append((i, j))
                items.append((kits[r.randrange(len(kits))], i + 0.5, j + 0.9, False))
    for p in ar.get("props", []):
        items.append((p["kit"], p["at"][0], p["at"][1], True))
    items.sort(key=lambda t: t[2])
    for kid, x, y, explicit in items:
        k = kit.get(kid)
        if not k:
            continue
        sw, sh = kit_size(k)
        px = x * S
        py = y * S
        bw = sw / 32 * S
        bh = sh / 32 * S
        col = kit_color(k, pal)
        shape = k.get("standin", {}).get("shape") or {"tree": "tree", "deco": "pile", "light": "post"}.get(k.get("group"), "box")
        if shape == "tree":
            d.ellipse([px - bw / 2, py - bh, px + bw / 2, py - bh * 0.25], fill=col, outline=(15, 25, 20, 200))
            d.rectangle([px - 1, py - bh * 0.3, px + 1, py], fill=(70, 45, 35, 255))
        elif shape in ("pile",) or kid in ("reeds", "lily_pad", "lily_lotus"):
            d.ellipse([px - bw / 2, py - bh, px + bw / 2, py], fill=col[:3] + (190,))
        else:
            d.rectangle([px - bw / 2, py - bh, px + bw / 2, py], fill=col[:3] + (235,), outline=(20, 15, 20, 220))
            if shape in ("house", "tower"):
                d.rectangle([px - bw / 2, py - bh, px + bw / 2, py - bh * 0.6], fill=hexrgb(k["standin"]["colors"][1] if "standin" in k else "#7a3a3a")[:3] + (235,))
        if k.get("class") == "colossal":
            d.rectangle([px - bw / 2, py - bh, px + bw / 2, py], outline=(255, 60, 60, 255), width=2)
        if "light" in k:
            d.ellipse([px - S * 1.2, py - bh - S * 0.4, px + S * 1.2, py - bh + S * 2], fill=(255, 200, 110, 70))
    def box(r, col, width=2):
        x, y, rw, rh = r
        d.rectangle([x * S, y * S, (x + rw) * S - 1, (y + rh) * S - 1], outline=col, width=width)
    for a in ar.get("arenas", []):
        box(a["rect"], (255, 255, 255, 230))
    for v in ar.get("vistas", []):
        box(v["rect"], (80, 240, 255, 255))
    for e in ar.get("exits", []):
        box(e["rect"], (255, 0, 220, 255), 3)
        sx, sy = e["spawn"]
        d.ellipse([sx * S - 4, sy * S - 4, sx * S + 4, sy * S + 4], fill=(255, 0, 220, 255))
    def dot(p, col, r=4):
        d.ellipse([p[0] * S - r, p[1] * S - r, p[0] * S + r, p[1] * S + r], fill=col, outline=(0, 0, 0, 255))
    for n in ar.get("harvest_nodes", []):
        dot(n["at"], (255, 150, 30, 255), 6)
    for dr in ar.get("doors", []):
        dot(dr["at"], (255, 220, 60, 255), 7)
    for l in ar.get("launch", []) + ar.get("docks", []):
        dot(l["at"], (60, 230, 200, 255), 6)
    for wd in ar.get("wilds", []):
        dot(wd["at"], (190, 110, 255, 255), 3)
    for pk in ar.get("packs", []):
        x, y = pk["at"]
        r = pk["r"] * S
        d.ellipse([x * S - r, y * S - r, x * S + r, y * S + r], outline=(190, 110, 255, 255), width=2)
    for name, p in ar.get("points", {}).items():
        if not name.startswith("_"):
            dot(p, (255, 255, 255, 255), 3)
    if REACH:
        blk = W.blocked_cells(ar, grid, kit)
        ex = ar.get("exits", [])
        comp = W.flood(grid, blk, [W.cell(ex[0]["spawn"])]) if ex else set()
        for j in range(h):
            for i in range(w):
                if (i, j) in blk:
                    d.rectangle([i * S, j * S, i * S + S - 1, j * S + S - 1], fill=(0, 0, 0, 110))
                elif grid[j][i] in W.WALK and (i, j) not in comp:
                    d.rectangle([i * S, j * S, i * S + S - 1, j * S + S - 1], fill=(255, 0, 0, 120))
    img.save(path)


if __name__ == "__main__":
    main()
