"""Shared helpers for the v0.6 world data tools (validator, preview, generator).

Pure Python, no Godot. Mirrors PLAN section 3 (frozen schema) as DESIGN reads it.

Rasterisation used here (DEV's AreaLayout should match; listed in docs/changes/v06-environment-design.md):
- rect [x, y, w, h]: cells x..x+w-1, y..y+h-1 (clipped to the map).
- ellipse [cx, cy, rx, ry]: cell (i, j) when ((i+0.5-cx)/rx)^2 + ((j+0.5-cy)/ry)^2 <= 1.
- line [[x, y], ...] with width w: cell (i, j) when the distance from its centre (i+0.5, j+0.5)
  to any segment is <= w/2. Paths that must stay walkable are drawn with rects in our data, so a
  small difference in line edges never cuts a route.
- ops run in order, later ops overwrite.
"""
from __future__ import annotations

import base64
import json
import math
import os
import re
import struct
from collections import deque

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TILE = 32
WALK = set("gsdbfr=v")
LAND = set("gsdbfr")
CODES = set("gsdbfr~=vcx")


def load_json(rel: str):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return json.load(f)


# ---------------------------------------------------------------- grid

def raster(area: dict) -> list[list[str]]:
    w, h = area["size"]
    lay = area.get("layout", {})
    grid = [[lay.get("fill", "g")] * w for _ in range(h)]
    for op in lay.get("ops", []):
        apply_op(grid, op)
    return grid


def apply_op(grid, op):
    h = len(grid)
    w = len(grid[0])
    t = op["t"]
    if "rect" in op:
        x, y, rw, rh = op["rect"]
        for j in range(max(0, int(y)), min(h, int(y + rh))):
            for i in range(max(0, int(x)), min(w, int(x + rw))):
                grid[j][i] = t
    elif "ellipse" in op:
        cx, cy, rx, ry = op["ellipse"]
        for j in range(max(0, int(cy - ry - 1)), min(h, int(cy + ry + 2))):
            for i in range(max(0, int(cx - rx - 1)), min(w, int(cx + rx + 2))):
                if ((i + 0.5 - cx) / rx) ** 2 + ((j + 0.5 - cy) / ry) ** 2 <= 1.0:
                    grid[j][i] = t
    elif "line" in op:
        pts = op["line"]
        r = op.get("w", 1) / 2.0
        for a, b in zip(pts, pts[1:]):
            x0 = int(min(a[0], b[0]) - r - 1)
            x1 = int(max(a[0], b[0]) + r + 2)
            y0 = int(min(a[1], b[1]) - r - 1)
            y1 = int(max(a[1], b[1]) + r + 2)
            for j in range(max(0, y0), min(h, y1)):
                for i in range(max(0, x0), min(w, x1)):
                    if seg_dist(i + 0.5, j + 0.5, a, b) <= r:
                        grid[j][i] = t


def seg_dist(px, py, a, b):
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    L = dx * dx + dy * dy
    if L == 0:
        return math.hypot(px - ax, py - ay)
    u = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / L))
    return math.hypot(px - (ax + u * dx), py - (ay + u * dy))


# ---------------------------------------------------------------- Suiren (scene-backed) grid

def scene_grid(scene_res: str) -> tuple[list[list[str]], list]:
    """Read terrain from a hand-built scene's TileMapLayers. Returns (grid, solid prop rects in px)."""
    path = os.path.join(ROOT, scene_res.replace("res://", ""))
    t = open(path, encoding="utf-8").read()
    m = re.search(r"metadata/map_size = Vector2\(([\d.]+), ([\d.]+)\)", t)
    w = int(float(m.group(1))) // TILE
    h = int(float(m.group(2))) // TILE

    def layer(name):
        mm = re.search(r'\[node name="%s" type="TileMapLayer"[^\]]*\]\s*\ntile_map_data = PackedByteArray\("([^"]*)"\)' % name, t)
        cells = {}
        if not mm:
            return cells
        b = base64.b64decode(mm.group(1))
        for i in range(2, len(b) - 11, 12):
            x, y, s, ax, ay, alt = struct.unpack("<hhHHHH", b[i:i + 12])
            cells[(x, y)] = (s, ax, ay, alt)
        return cells

    water = layer("Water")
    ground = layer("Ground")
    gmap = {(11, 1): "s", (12, 1): "b", (13, 1): "v", (14, 1): "b"}
    grid = [["x"] * w for _ in range(h)]
    for j in range(h):
        for i in range(w):
            if (i, j) in ground:
                c = ground[(i, j)]
                grid[j][i] = gmap.get((c[1], c[2]), "g")
            elif (i, j) in water:
                grid[j][i] = "=" if water[(i, j)][3] == 1 else "~"
    # solid props: StaticBody2D under Actors/Props with a RectangleShape2D collider
    shapes = {}
    for sm in re.finditer(r'\[sub_resource type="RectangleShape2D" id="([^"]+)"\]\s*\nsize = Vector2\(([-\d.]+), ([-\d.]+)\)', t):
        shapes[sm.group(1)] = (float(sm.group(2)), float(sm.group(3)))
    solids = []
    blocks = re.split(r"\n(?=\[node )", t)
    body_pos = {}
    for blk in blocks:
        hm = re.match(r'\[node name="([^"]+)" type="(\w+)" parent="([^"]+)"', blk)
        if not hm:
            continue
        name, typ, parent = hm.groups()
        pm = re.search(r"\nposition = Vector2\(([-\d.]+), ([-\d.]+)\)", blk)
        pos = (float(pm.group(1)), float(pm.group(2))) if pm else (0.0, 0.0)
        if parent == "Actors/Props" and typ == "StaticBody2D":
            body_pos[name] = pos
        if typ == "CollisionShape2D" and parent.startswith("Actors/Props/"):
            owner = parent.split("/")[-1]
            if owner in body_pos:
                sm = re.search(r'shape = SubResource\("([^"]+)"\)', blk)
                if sm and sm.group(1) in shapes:
                    sw, sh = shapes[sm.group(1)]
                    bx, by = body_pos[owner]
                    cx, cy = bx + pos[0], by + pos[1]
                    solids.append((cx - sw / 2, cy - sh / 2, cx + sw / 2, cy + sh / 2))
    return grid, solids


# ---------------------------------------------------------------- props and blocking

def foot_rect_px(at, foot):
    """Collider rect in px for a prop whose ground contact is cell `at` (bottom centre)."""
    x = at[0] * TILE
    y = at[1] * TILE
    fw, fh = foot
    return (x - fw / 2.0, y - fh, x + fw / 2.0, y)


def cells_of_px(r, w, h):
    x0, y0, x1, y1 = r
    out = []
    for j in range(max(0, int(math.floor(y0 / TILE))), min(h, int(math.ceil(y1 / TILE)))):
        for i in range(max(0, int(math.floor(x0 / TILE))), min(w, int(math.ceil(x1 / TILE)))):
            # count the cell only when the overlap is real (more than 4 px both ways)
            ox = min(x1, (i + 1) * TILE) - max(x0, i * TILE)
            oy = min(y1, (j + 1) * TILE) - max(y0, j * TILE)
            if ox > 4 and oy > 4:
                out.append((i, j))
    return out


def kit_solid(kit: dict) -> bool:
    if kit.get("solid") is False:
        return False
    f = kit.get("foot", [0, 0])
    return bool(f) and f[0] > 0 and f[1] > 0


def blocked_cells(area, grid, kit):
    """Cells a walker cannot enter because of explicit solid props, plus (pessimistic) every
    candidate cell of a scatter rect whose kits are solid."""
    h = len(grid)
    w = len(grid[0])
    blk = set()
    for p in area.get("props", []):
        k = kit.get(p.get("kit"))
        if not k or not kit_solid(k):
            continue
        for c in cells_of_px(foot_rect_px(p["at"], k["foot"]), w, h):
            blk.add(c)
    for s in area.get("scatter", []):
        kits = s["kit"] if isinstance(s["kit"], list) else [s["kit"]]
        if not any(kit_solid(kit.get(k, {})) for k in kits):
            continue
        on = s.get("on", "g")
        ons = set(on) if isinstance(on, str) else set(on)
        x, y, rw, rh = s["rect"]
        for j in range(max(0, int(y)), min(h, int(y + rh))):
            for i in range(max(0, int(x)), min(w, int(x + rw))):
                if grid[j][i] in ons:
                    blk.add((i, j))
    return blk


def flood(grid, blk, starts):
    h = len(grid)
    w = len(grid[0])
    seen = set()
    q = deque()
    for s in starts:
        if 0 <= s[0] < w and 0 <= s[1] < h and grid[s[1]][s[0]] in WALK and s not in blk:
            seen.add(s)
            q.append(s)
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < w and 0 <= ny < h and (nx, ny) not in seen and grid[ny][nx] in WALK and (nx, ny) not in blk:
                seen.add((nx, ny))
                q.append((nx, ny))
    return seen


def cell(p):
    return (int(math.floor(p[0])), int(math.floor(p[1])))


def near_cells(p, r=1):
    c = cell(p)
    return [(c[0] + dx, c[1] + dy) for dy in range(-r, r + 1) for dx in range(-r, r + 1)]


def load_kit():
    return load_json("data/world/prop_kit.json")["props"]


def load_area(aid):
    return load_json("data/world/areas/%s.json" % aid)


def area_grid(area):
    """(grid, extra_blocked) for an area, scene-backed or data-built."""
    if area.get("scene"):
        grid, solids = scene_grid(area["scene"])
        h = len(grid)
        w = len(grid[0])
        blk = set()
        for r in solids:
            for c in cells_of_px(r, w, h):
                blk.add(c)
        # the scene's top Bounds wall reaches y = 40 px: row 0 is not standable
        for i in range(w):
            blk.add((i, 0))
        return grid, blk
    return raster(area), None
