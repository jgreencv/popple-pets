#!/usr/bin/env python3
"""Bake the Hunto world-map terrain for the pixel world map prototype.

Reads data/world/hunto.json (town and road map positions, 0-100) and data/regions.json (dojos),
and writes into proto/world_map/data/:
  height.png  RG16 height (R = high byte, G = low byte), 0..1 of MAX_H world units
  albedo.png  painted ground colour (biomes, towns, paddies, tea terraces, snow, ochre hills)
  masks.png   R = gold road, G = river / canal water, B = town footprint
  forest.png  forest density (Godot scatters tree instances from it)
  hunto_map.json  nodes (towns, roads, dojos, harvest sites, storehouses, crane stops) + links

Deterministic (fixed seed). Run from the repo root:  python3 tools/world_map/gen_hunto_map.py
Nothing here is final art: it is the stand-in the Godot prototype renders through its pixel pass.
"""
import json
import math
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "proto", "world_map", "data")
N = 1024            # texture size; map 0-100 -> 0..N
WORLD = 200.0       # world units across the map (1 map unit = 2 world units)
MAX_H = 44.0        # world units at height 1.0
SEED = 7

rng = np.random.default_rng(SEED)
ys, xs = np.mgrid[0:N, 0:N].astype(np.float32)
MX = xs / N * 100.0  # map x 0-100
MY = ys / N * 100.0  # map y 0-100 (down = south)


# ---------------------------------------------------------------- noise
def value_noise(freq, seed):
    r = np.random.default_rng(seed)
    g = r.random((freq + 2, freq + 2)).astype(np.float32)
    fx = xs / N * freq
    fy = ys / N * freq
    ix = np.floor(fx).astype(int)
    iy = np.floor(fy).astype(int)
    tx = fx - ix
    ty = fy - iy
    tx = tx * tx * (3 - 2 * tx)
    ty = ty * ty * (3 - 2 * ty)
    a = g[iy, ix]
    b = g[iy, ix + 1]
    c = g[iy + 1, ix]
    d = g[iy + 1, ix + 1]
    return (a * (1 - tx) + b * tx) * (1 - ty) + (c * (1 - tx) + d * tx) * ty


def fbm(base, octaves, seed, gain=0.5):
    out = np.zeros((N, N), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        out += amp * value_noise(base * 2 ** o, seed + o * 31)
        tot += amp
        amp *= gain
    return out / tot


def ridged(base, octaves, seed):
    out = np.zeros((N, N), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        n = value_noise(base * 2 ** o, seed + o * 17)
        out += amp * (1 - np.abs(n * 2 - 1)) ** 2
        tot += amp
        amp *= 0.5
    return out / tot


def blob(cx, cy, r):
    d2 = ((MX - cx) ** 2 + (MY - cy) ** 2) / (r * r)
    return np.exp(-d2)


def seg_dist(px, py, ax, ay, bx, by):
    vx, vy = bx - ax, by - ay
    t = np.clip(((px - ax) * vx + (py - ay) * vy) / (vx * vx + vy * vy + 1e-9), 0, 1)
    return np.hypot(px - (ax + t * vx), py - (ay + t * vy)), t


def catmull(pts, steps=24):
    """Smooth a polyline through pts (list of (x, y))."""
    p = [pts[0]] + list(pts) + [pts[-1]]
    out = []
    for i in range(1, len(p) - 2):
        p0, p1, p2, p3 = p[i - 1], p[i], p[i + 1], p[i + 2]
        for s in range(steps):
            t = s / steps
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2 + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3) for k in range(2)))
    out.append(pts[-1])
    return out


def poly_dist(pts):
    d = np.full((N, N), 1e9, np.float32)
    along = np.zeros((N, N), np.float32)
    total = sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))
    acc = 0.0
    for i in range(len(pts) - 1):
        (ax, ay), (bx, by) = pts[i], pts[i + 1]
        seg = math.dist(pts[i], pts[i + 1])
        x0, x1 = min(ax, bx) - 8, max(ax, bx) + 8
        y0, y1 = min(ay, by) - 8, max(ay, by) + 8
        j0, j1 = max(0, int(x0 / 100 * N)), min(N, int(x1 / 100 * N) + 1)
        i0, i1 = max(0, int(y0 / 100 * N)), min(N, int(y1 / 100 * N) + 1)
        sub_x, sub_y = MX[i0:i1, j0:j1], MY[i0:i1, j0:j1]
        dd, t = seg_dist(sub_x, sub_y, ax, ay, bx, by)
        cur = d[i0:i1, j0:j1]
        m = dd < cur
        cur[m] = dd[m]
        along[i0:i1, j0:j1][m] = ((acc + t * seg) / max(total, 1e-6))[m]
        acc += seg
    return d, along


# ---------------------------------------------------------------- data
world = json.load(open(os.path.join(ROOT, "data", "world", "hunto.json")))
regions = json.load(open(os.path.join(ROOT, "data", "regions.json")))
palettes = json.load(open(os.path.join(ROOT, "data", "world", "palettes.json")))
areas = {a["id"]: a for a in world["areas"]}
towns = [a for a in world["areas"] if a["kind"] == "town"]
towns.sort(key=lambda a: a["order"])
roads = [a for a in world["areas"] if a["kind"] == "road"]

# ---------------------------------------------------------------- height
h = 0.10 + 0.10 * fbm(4, 6, SEED)

# coast: open sea along the south, a deep bay under Suiren, west shore below Kirimori
coast_y = 88 + 4 * np.sin(MX * 0.11) + 5 * (fbm(6, 4, SEED + 5) - 0.5) * 2
land = np.clip((coast_y - MY) / 5.0, -1, 1)
bay = blob(25, 92, 11)
land = land - 1.6 * bay
west = np.clip((MX - (5 + 4 * np.sin(MY * 0.13) + 10 * (fbm(5, 4, SEED + 6) - 0.5))) / 4.0, -1, 1)
land = np.minimum(land, west + np.clip((50 - MY) / 6, 0, 3))
east_sea = np.clip((96 - MX + 0.35 * (MY - 60) + 10 * (fbm(5, 4, SEED + 7) - 0.5)) / 4.0, -1, 1)
land = np.minimum(land, east_sea + np.clip((58 - MY) / 6, 0, 3))

# mountains
rid = ridged(5, 6, SEED + 11)
mount = np.zeros((N, N), np.float32)
mount += 0.78 * blob(15, 26, 15) * (0.5 + 0.8 * rid)           # NW massif behind Kirimori
mount += 0.80 * blob(21, 33, 6) * (0.4 + 1.0 * rid)            # Frostpine spires
mount += 0.70 * np.exp(-(seg_dist(MX, MY, 24, 10, 62, 4)[0] / 9) ** 2) * (0.5 + 0.7 * rid)  # north ridge
mount += 0.45 * blob(48, 13, 7) * (0.6 + 0.5 * rid)            # Kanaoka mining hill
mount += 0.55 * blob(88, 12, 12) * (0.5 + 0.6 * rid)           # Ishikiri quarry hills
mount += 0.30 * blob(78, 22, 8) * (0.6 + 0.4 * rid)            # Stonecutters' ochre hills
mount += 0.22 * blob(72, 31, 9)                                # Hanyao plateau
mount += 0.25 * blob(40, 60, 12) * (0.5 + 0.6 * rid)           # central downs
mount += 0.22 * blob(84, 72, 10) * (0.5 + 0.6 * rid)           # south-east hills
mount += 0.75 * np.exp(-((MY + 4) / 10) ** 2) * (0.4 + 0.8 * rid)  # far north wall (out of bounds)
h += mount

# terraces for tea at Kirimori
kiri = blob(12, 42, 7)
h = h * (1 - 0.6 * kiri) + 0.6 * kiri * (np.round(h * 30) / 30)

# lowlands flattened where the marsh towns sit
for cx, cy, r, lvl in ((16, 64, 10, 0.055), (84, 50, 9, 0.05), (22, 80, 7, 0.045), (64, 68, 7, 0.08), (50, 40, 6, 0.11)):
    b = blob(cx, cy, r)
    h = h * (1 - b) + lvl * b
# Hanyao sits on a low plateau
b = blob(70, 30, 5)
h = h * (1 - b) + 0.26 * b
# Ishikiri quarry pit
h -= 0.10 * blob(88, 18, 3)

# rivers: carve channels that only run downhill
river_main = catmull([(52, 2), (49, 14), (51, 26), (50, 40), (55, 54), (64, 66), (56, 76), (42, 82), (30, 87), (26, 92)])
canal = catmull([(50.5, 40), (58, 37), (64, 33), (70, 30)])
fen = catmull([(90, 44), (84, 50), (78, 58), (70, 64), (64, 67)])
water = np.zeros((N, N), np.float32)
for pts, width, top, bottom in ((river_main, 0.9, 0.30, 0.0), (canal, 0.45, 0.115, 0.11), (fen, 0.6, 0.07, 0.075)):
    d, along = poly_dist(pts)
    lvl = top + (bottom - top) * along
    bank = np.clip(1 - (d - width) / 3.0, 0, 1)
    h = np.where(bank > 0, h * (1 - bank) + np.minimum(h, lvl - 0.004) * bank, h)
    water = np.maximum(water, (d < width).astype(np.float32))
# ponds in the heron marsh and the mirror paddies
pond_n = fbm(18, 3, SEED + 40)
for cx, cy, r in ((84, 50, 7), (16, 64, 6)):
    m = (blob(cx, cy, r) > 0.35) & (pond_n > 0.6)
    water = np.maximum(water, m.astype(np.float32))

sea_level = 0.03
# the map's outer rim sinks under the sea so the region never ends in a cut wall
rim = np.minimum.reduce([MX, 100 - MX, MY, 100 - MY]) + 14 * (fbm(4, 4, SEED + 8) - 0.5)
land = np.minimum(land, (rim - 4.0) / 9.0)
coast_t = np.clip(land, 0, 1)
h = np.where(land < 0, np.minimum(h, sea_level + land * 0.08), sea_level + (h - sea_level) * coast_t * coast_t * (3 - 2 * coast_t))
h = np.clip(h, 0.0, 1.0)

# ---------------------------------------------------------------- slope + shading helpers
gy, gx = np.gradient(h * MAX_H, WORLD / N)
slope = np.hypot(gx, gy)


def hexc(s):
    s = s.lstrip("#")
    return np.array([int(s[i:i + 2], 16) for i in (0, 2, 4)], np.float32) / 255.0


def paint(base, mask, col):
    m = np.clip(mask, 0, 1)[..., None]
    return base * (1 - m) + col * m


# ---------------------------------------------------------------- albedo
n1 = fbm(24, 4, SEED + 50)
n2 = fbm(64, 3, SEED + 60)
grass_a, grass_b = hexc("#5f9e58"), hexc("#8fb35e")
alb = grass_a * (1 - n1[..., None]) + grass_b * n1[..., None]
alb = alb * (0.92 + 0.16 * n2[..., None])

# meadow warmth in the east, cooler greens in the north-west
warm = np.clip((MX - 55) / 40, 0, 1) * np.clip((70 - MY) / 40, 0, 1)
alb = paint(alb, warm * 0.45, hexc("#b8b066"))

# ochre hills (Stonecutters' Way, Ishikiri)
ochre = np.clip(blob(80, 18, 11) * 1.6, 0, 1) * (0.6 + 0.4 * n1)
alb = paint(alb, ochre, hexc("#c99a5e"))
quarry = blob(88, 18, 3.5) > 0.4
alb = paint(alb, quarry.astype(np.float32) * 0.9, hexc("#e6dccb"))

# marsh tones
marsh = np.clip(blob(16, 64, 11) + blob(84, 50, 10), 0, 1)
alb = paint(alb, marsh * 0.7, hexc("#8e9a5a"))

# mirror paddies (Ashibe): grid of flooded plots
pad_zone = blob(17, 66, 8) > 0.3
px = (np.floor(MX / 1.4) + np.floor(MY / 1.1)) % 3
paddy = pad_zone & (np.mod(MX, 1.4) > 0.18) & (np.mod(MY, 1.1) > 0.16)
alb = np.where(paddy[..., None], np.where((px == 0)[..., None], hexc("#9fd0c8"), hexc("#b7d98a")), alb)

# tea terraces (Kirimori): bright contour stripes
tea_zone = (kiri > 0.25) & (slope < 1.4)
stripe = (np.mod(h * 30 + 0.02, 1.0) < 0.55)
alb = np.where((tea_zone & stripe)[..., None], hexc("#8fd16a"), np.where(tea_zone[..., None], hexc("#4f8f55"), alb))

# sand on the coast
sand = (h < sea_level + 0.012) & (land > -0.2)
alb = paint(alb, sand.astype(np.float32) * 0.85, hexc("#e8d6a8"))

# rock on steep slopes, snow on the peaks
rock = np.clip((slope - 0.9) / 0.8, 0, 1)
alb = paint(alb, rock * 0.85, hexc("#8f8496") * (0.85 + 0.3 * n2[..., None]))
snow = np.clip((h - 0.80) / 0.10 + (n1 - 0.5) * 1.5, 0, 1)
alb = paint(alb, snow, hexc("#eee8f6"))

# forest density (trees are instanced in Godot; ground under them goes dark)
forest = fbm(10, 4, SEED + 70)
forest = np.clip((forest - 0.48) * 4.0, 0, 1)
forest += np.clip(blob(30, 22, 9) * 1.4, 0, 1)            # Sugimine cedar ridge
forest += np.clip(np.exp(-(seg_dist(MX, MY, 30, 24, 48, 14)[0] / 3) ** 2), 0, 1)  # Sunset Cedar Road
forest += 0.7 * np.clip(blob(58, 70, 8), 0, 1)             # Tomoshibi banyan groves
forest *= (h > sea_level + 0.02) * (h < 0.62) * (slope < 1.6) * (1 - marsh * 0.8) * (1 - kiri) * (1 - ochre * 0.7)
forest = np.clip(forest, 0, 1)

# towns: footprints with roofs in the town's own hue
town_mask = np.zeros((N, N), np.float32)
for t in towns:
    cx, cy = t["map"]
    pal = palettes.get(t["id"], {})
    roof = hexc(pal.get("slots", {}).get("roof", "#a0522d"))
    roof = roof * 0.75 + hexc("#9a6a5a") * 0.25                 # muted at map scale
    wall = hexc(pal.get("slots", {}).get("wall", "#e8e0d0"))
    r = 1.9 if t["id"] != "hanyao" else 2.8
    b = blob(cx, cy, r)
    town_mask = np.maximum(town_mask, (b > 0.25).astype(np.float32))
    # packed-earth lanes and yards; the houses themselves are 3D instances placed by Godot
    alb = paint(alb, np.clip((b - 0.2) * 3, 0, 1) * 0.8, hexc("#c9b495") * (0.9 + 0.2 * n2[..., None]))
    forest = forest * (1 - (b > 0.15))

# water bodies take the water colour in albedo (shader adds the shine)
alb = paint(alb, water, hexc("#4a7fb0"))
seaw = h <= sea_level + 0.0005
alb = np.where(seaw[..., None], hexc("#3d6e9c"), alb)

# subtle baked ambient occlusion from local height difference
blur = h.copy()
for _ in range(6):
    blur = (blur + np.roll(blur, 3, 0) + np.roll(blur, -3, 0) + np.roll(blur, 3, 1) + np.roll(blur, -3, 1)) / 5
ao = np.clip(1 - (blur - h) * 6, 0.7, 1.0)
alb = alb * ao[..., None] * (1 - 0.22 * forest[..., None])
alb = np.clip(alb, 0, 1)

# ---------------------------------------------------------------- roads (gold lines)
road_mask = np.zeros((N, N), np.float32)
road_paths = {}
seq = [t["id"] for t in towns]
road_by_pair = {}
for r in roads:
    a, b = r["id"].split("_")[1:3]
    road_by_pair[(int(a), int(b))] = r
wig = fbm(12, 3, SEED + 90)
for i in range(len(seq) - 1):
    ta, tb = areas[seq[i]], areas[seq[i + 1]]
    r = road_by_pair.get((i + 1, i + 2))
    mids = [tuple(r["map"])] if r else []
    pts = [tuple(ta["map"])] + mids + [tuple(tb["map"])]
    # bend each road a little so it reads hand-built, not ruler-straight
    bent = [pts[0]]
    for k in range(1, len(pts)):
        (ax, ay), (bx, by) = pts[k - 1], pts[k]
        mx, my = (ax + bx) / 2, (ay + by) / 2
        nx, ny = -(by - ay), (bx - ax)
        ln = math.hypot(nx, ny) or 1
        off = float(wig[int(min(N - 1, my / 100 * N)), int(min(N - 1, mx / 100 * N))] - 0.5) * 6
        bent += [(mx + nx / ln * off, my + ny / ln * off), (bx, by)]
    path = catmull(bent, 16)
    road_paths[(r["id"] if r else f"{seq[i]}-{seq[i + 1]}")] = path
    d, _ = poly_dist(path)
    road_mask = np.maximum(road_mask, np.clip(1.0 - (d - 0.08) / 0.30, 0, 1))
forest = forest * (1 - np.clip(road_mask * 2, 0, 1))

# ---------------------------------------------------------------- write textures
os.makedirs(OUT, exist_ok=True)
h16 = np.round(h * 65535).astype(np.uint32)
Image.fromarray(np.dstack([(h16 >> 8), (h16 & 255), np.zeros_like(h16)]).astype(np.uint8), "RGB").save(os.path.join(OUT, "height.png"))
Image.fromarray((alb * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, "albedo.png"))
masks = np.dstack([road_mask, water, town_mask])
Image.fromarray((masks * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, "masks.png"))
Image.fromarray((forest * 255).astype(np.uint8), "L").save(os.path.join(OUT, "forest.png"))
# world-space normal (x, z on the map plane, y up), packed 0..1
nx_, nz_ = -gx, -gy
ny_ = np.ones_like(nx_)
ln = np.sqrt(nx_ ** 2 + ny_ ** 2 + nz_ ** 2)
nrm = np.dstack([nx_ / ln, ny_ / ln, nz_ / ln]) * 0.5 + 0.5
Image.fromarray((nrm * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, "normal.png"))


# tileable noise for fog and clouds (R, G, B = coarse, mid, fine)
def tile_noise(size, freq, seed):
    r = np.random.default_rng(seed)
    g = r.random((freq, freq)).astype(np.float32)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / size * freq
    ix, iy = np.floor(xx).astype(int), np.floor(yy).astype(int)
    tx, ty = xx - ix, yy - iy
    tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
    a, b = g[iy % freq, ix % freq], g[iy % freq, (ix + 1) % freq]
    c, d = g[(iy + 1) % freq, ix % freq], g[(iy + 1) % freq, (ix + 1) % freq]
    return (a * (1 - tx) + b * tx) * (1 - ty) + (c * (1 - tx) + d * tx) * ty


def tile_fbm(size, freq, octs, seed):
    o = sum(0.5 ** k * tile_noise(size, freq * 2 ** k, seed + k) for k in range(octs))
    return o / sum(0.5 ** k for k in range(octs))


nz = np.dstack([tile_fbm(256, 4, 4, 300), tile_fbm(256, 8, 4, 400), tile_fbm(256, 16, 3, 500)])
nz = (nz - nz.min()) / (nz.max() - nz.min())
Image.fromarray((nz * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, "noise.png"))


# ---------------------------------------------------------------- nodes + links
def height_at(mx, my):
    j = int(np.clip(mx / 100 * N, 0, N - 1))
    i = int(np.clip(my / 100 * N, 0, N - 1))
    return float(h[i, j]) * MAX_H


nodes = []
for t in towns:
    nodes.append({"id": t["id"], "kind": "town", "name": t["name"], "name_tbd": t.get("name_tbd", False), "order": t["order"],
                  "level": t.get("level"), "map": t["map"], "hue": palettes.get(t["id"], {}).get("hue", 30)})
for r in roads:
    nodes.append({"id": r["id"], "kind": "road", "name": r["name"], "name_tbd": r.get("name_tbd", True), "map": r["map"]})
dojo_off = {"suiren": (3.2, -2.6), "kirimori": (-3.6, -3.0), "hanyao": (4.2, -3.4), "town_10": (3.6, 2.8)}
hunto = [r for r in regions["regions"] if r["id"] == "hunto"][0]
for d in hunto["dojos"]:
    t = areas[d["town"]]
    ox, oy = dojo_off.get(d["town"], (3, -3))
    nodes.append({"id": "dojo_" + d["id"], "kind": "dojo", "name": d["name"], "element": d["element"], "town": d["town"],
                  "map": [t["map"][0] + ox, t["map"][1] + oy]})
# harvest sites (WORLD-harvest-economy.md section 4) placed around their town
sites = [
    ("suiren_weirs", "suiren", "fishing", (-4.0, 3.0)), ("suiren_reeds", "suiren", "reeds", (-5.0, -3.5)),
    ("kirimori_terraces", "kirimori", "tea", (3.5, 2.5)), ("kirimori_patch", "kirimori", "picking", (4.5, -1.0)),
    ("kirimori_icehouse", "kirimori", "ice", (-1.0, -6.0)), ("ashibe_paddies", "town_2", "picking", (3.0, 3.5)),
    ("sugimine_cedars", "town_4", "logging", (-3.5, -3.0)), ("sugimine_undergrowth", "town_4", "foraging", (3.0, 3.5)),
    ("kanaoka_mine", "town_5", "mining", (-3.0, -3.0)), ("kanaoka_charcoal", "town_5", "firing", (3.5, -2.5)),
    ("nagawa_fishing", "town_6", "fishing", (-3.5, 3.0)), ("hanyao_quarry", "hanyao", "mining", (-2.0, -6.0)),
    ("hanyao_cedars", "hanyao", "logging", (5.5, -5.0)), ("hanyao_meadow", "hanyao", "insects", (6.0, 3.0)),
    ("hanyao_dragon_kiln", "hanyao", "firing", (-5.5, 2.5)), ("ishikiri_quarry", "town_8", "mining", (1.5, 3.5)),
    ("sagihara_marsh", "town_9", "reeds", (-4.0, 3.0)), ("sagihara_night_fen", "town_9", "foraging", (4.0, 4.0)),
    ("tomoshibi_grove", "town_10", "picking", (-4.5, 2.0)),
]
for sid, town, job, (ox, oy) in sites:
    t = areas[town]
    nodes.append({"id": sid, "kind": "site", "job": job, "town": town, "name": sid.split("_", 1)[1].replace("_", " ").title(),
                  "map": [t["map"][0] + ox, t["map"][1] + oy]})
nodes.append({"id": "harvest_home", "kind": "storehouse", "name": "Harvest Home", "town": "kirimori", "map": [areas["kirimori"]["map"][0] - 3.5, areas["kirimori"]["map"][1] + 2.0]})
nodes.append({"id": "hanyao_stall", "kind": "market", "name": "Harvest Market", "town": "hanyao", "map": [areas["hanyao"]["map"][0] + 0.5, areas["hanyao"]["map"][1] + 4.5]})
for s in world["routes"][0]["stops"]:
    t = areas[s]
    nodes.append({"id": "crane_" + s, "kind": "crane", "name": "Crane deck", "town": s, "map": [t["map"][0] - 2.4, t["map"][1] + 2.6]})
for n in nodes:
    n["pos"] = [n["map"][0] / 100 * WORLD, height_at(*n["map"]), n["map"][1] / 100 * WORLD]

links = []
for i in range(len(seq) - 1):
    links.append({"a": seq[i], "b": seq[i + 1], "kind": "road"})
for sid, town, job, _ in sites:
    links.append({"a": sid, "b": town, "kind": "worker"})
links.append({"a": "harvest_home", "b": "kirimori", "kind": "worker"})
links.append({"a": "hanyao_stall", "b": "hanyao", "kind": "worker"})
for a, b in (("hanyao", "town_6"), ("hanyao", "town_8"), ("hanyao", "town_9"), ("town_6", "town_5"), ("kirimori", "town_2"), ("kirimori", "town_4")):
    links.append({"a": a, "b": b, "kind": "courier"})

paths = {k: [[float(p[0]) / 100 * WORLD, float(p[1]) / 100 * WORLD] for p in v] for k, v in road_paths.items()}
json.dump({"_doc": "Baked by tools/world_map/gen_hunto_map.py from data/world/hunto.json + data/regions.json + bible WORLD-harvest-economy.md sites. Positions: map 0-100; pos = world units (x, height, z). Prototype data only.",
           "world_size": WORLD, "max_height": MAX_H, "sea_level": sea_level * MAX_H, "tex": N,
           "nodes": nodes, "links": links, "road_paths": paths},
          open(os.path.join(OUT, "hunto_map.json"), "w"), indent=1)
print("wrote", OUT, "nodes", len(nodes), "links", len(links))
