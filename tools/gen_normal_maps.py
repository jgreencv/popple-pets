#!/usr/bin/env python3
"""v0.6 lighting: generates bevel normal maps for the sprite sheets (numpy + Pillow only, deterministic).

For every sheet under assets/sprites/** (minus SKIP) writes assets/lighting/normals/<path under assets/>,
e.g. assets/sprites/v5/girl.png -> assets/lighting/normals/sprites/v5/girl.png. Lighting.normal_for() finds them.

Algorithm (docs/lighting/PLAN.md 2.3):
  mask = alpha > 0.5; dist = 4-neighbour erosion distance, capped at CAP px
  height = sqrt(dist / CAP) * BEVEL + luminance * LUMA; 3x3 box blur
  normal = normalize(-dh/dx, +dh/dy (G up), 1); x and y quantized to 1/8 steps
  R,G = normal x / y (Godot rebuilds z from them; verified), B = rim mask read by lit_sprite.gdshader
  (255 within RIM px of the silhouette, 0 elsewhere), no alpha.
Per-sheet tunables go in TUNE (hand-made maps can later replace any output file at the same path).

Run: python3 tools/gen_normal_maps.py   (prints the total size; it must stay under 1.5 MB)
"""
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SRC = os.path.join(ROOT, "assets", "sprites")
OUT = os.path.join(ROOT, "assets", "lighting", "normals")
LIMIT = 1.5 * 1024 * 1024

# First pass skips mount / ride sheets and vfx sheets (VRAM on iPhone, PLAN 4).
SKIP = ("akarima", "whalesy", "kazetsuru", "-ride-", "vfx-")
SKIP_DIRS = ("sprites/v4/",)  # v4 Popple sheets are no longer referenced (v6 replaced them)
CAP = 5
RIM = 2
DEFAULT = {"bevel": 4.5, "luma": 1.0}
TUNE = {
    # "sprites/v6/p04-koiloo.png": {"bevel": 3.0, "luma": 0.6},
}


def shift(a, dy, dx):
    out = np.zeros_like(a)
    h, w = a.shape
    ys = slice(max(dy, 0), h + min(dy, 0))
    yd = slice(max(-dy, 0), h + min(-dy, 0))
    xs = slice(max(dx, 0), w + min(dx, 0))
    xd = slice(max(-dx, 0), w + min(-dx, 0))
    out[yd, xd] = a[ys, xs]
    return out


def erosion_distance(mask, cap):
    dist = np.zeros(mask.shape, np.float64)
    cur = mask.copy()
    for i in range(1, cap + 1):
        dist[cur] = i
        cur = cur & shift(cur, 1, 0) & shift(cur, -1, 0) & shift(cur, 0, 1) & shift(cur, 0, -1)
        if not cur.any():
            break
    return dist  # 1 on the outer ring .. cap inside


def blur3(a):
    s = np.zeros_like(a)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            s += shift(a, dy, dx)
    return s / 9.0


def make(path, tune):
    im = np.asarray(Image.open(path).convert("RGBA"), dtype=np.float64) / 255.0
    mask = im[:, :, 3] > 0.5
    dist = erosion_distance(mask, CAP)
    lum = im[:, :, 0] * 0.299 + im[:, :, 1] * 0.587 + im[:, :, 2] * 0.114
    h = np.where(mask, np.sqrt(dist / CAP) * tune["bevel"] + lum * tune["luma"], 0.0)
    h = blur3(h)
    dx = (shift(h, 0, -1) - shift(h, 0, 1)) * 0.5  # h[x+1] - h[x-1]
    dy = (shift(h, -1, 0) - shift(h, 1, 0)) * 0.5  # h[y+1] - h[y-1] (image y down)
    nx = -dx
    ny = dy  # G up: height growing downward means the surface faces up
    nz = np.ones_like(nx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    nx, ny = nx / ln, ny / ln
    nx = np.round(nx * 8.0) / 8.0
    ny = np.round(ny * 8.0) / 8.0
    r = np.where(mask, nx * 0.5 + 0.5, 0.5)
    g = np.where(mask, ny * 0.5 + 0.5, 0.5)
    b = np.where(mask & (dist <= RIM), 1.0, 0.0)
    rgb = np.dstack([r, g, b])
    return Image.fromarray(np.clip(rgb * 255.0 + 0.5, 0, 255).astype(np.uint8), "RGB")


def main():
    total = 0
    count = 0
    for dirpath, _dirs, files in sorted(os.walk(SRC)):
        _dirs.sort()
        for f in sorted(files):
            if not f.endswith(".png"):
                continue
            src = os.path.join(dirpath, f)
            rel = os.path.relpath(src, os.path.join(ROOT, "assets")).replace(os.sep, "/")
            if any(k in f for k in SKIP) or any(rel.startswith(d) for d in SKIP_DIRS):
                continue
            tune = dict(DEFAULT)
            tune.update(TUNE.get(rel, {}))
            dst = os.path.join(OUT, rel)
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            make(src, tune).save(dst, optimize=True)
            n = os.path.getsize(dst)
            total += n
            count += 1
            print("%-48s %8d bytes" % (rel, n))
    print("%d maps, total %d bytes (%.2f MB, limit 1.5 MB)" % (count, total, total / 1048576.0))
    if total > LIMIT:
        print("ERROR: normal maps exceed the 1.5 MB budget", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
