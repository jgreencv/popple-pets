#!/usr/bin/env python3
"""Bake the 3D Atlas data from the world map prototype's Hunto bake (one source for both maps).

Input  : proto/world_map/data/height.png (RG16) + hunto_map.json, made by tools/world_map/gen_hunto_map.py
         from data/world/hunto.json (branch claude/project-thread-vyc75h until it merges).
Output : three_d/data/hunto_atlas.json  {world_size, max_height, sea_level, n, h[n*n] (0..max_height, 0.1 steps),
         nodes[{id,name,kind,level,pos}], roads{id: [[x,z],...]}}
usage  : python3 three_d/tools/bake_hunto_3d.py SRC_DIR [N=128]
"""
import json, os, sys
import numpy as np
from PIL import Image

src = sys.argv[1]
n = int(sys.argv[2]) if len(sys.argv) > 2 else 128
meta = json.load(open(os.path.join(src, "hunto_map.json")))
im = np.asarray(Image.open(os.path.join(src, "height.png")).convert("RGB")).astype(np.float32)
h = (im[..., 0] * 256 + im[..., 1]) / 65535.0
k = h.shape[0] // n
h = h[: n * k, : n * k].reshape(n, k, n, k).mean(axis=(1, 3)) * meta["max_height"]
roads = {}
for rid, pts in meta["road_paths"].items():
    roads[rid] = [[round(p[0], 2), round(p[1], 2)] for p in pts[::6]] + [[round(pts[-1][0], 2), round(pts[-1][1], 2)]]
out = {
    "_doc": __doc__.strip().splitlines()[0],
    "world_size": meta["world_size"], "max_height": meta["max_height"], "sea_level": round(meta["sea_level"], 3), "n": n,
    "h": [round(float(v), 1) for v in h.flatten()],
    "nodes": [{k2: nd[k2] for k2 in ("id", "name", "kind", "level", "pos") if k2 in nd} for nd in meta["nodes"]],
    "roads": roads,
}
dst = os.path.join(os.path.dirname(__file__), "..", "data", "hunto_atlas.json")
json.dump(out, open(dst, "w"), separators=(",", ":"))
print("wrote", os.path.normpath(dst), os.path.getsize(dst), "bytes")
