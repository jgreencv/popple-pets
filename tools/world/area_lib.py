"""Area builder used by gen_world.py. Produces data/world/areas/<id>.json in the PLAN section 3.3 schema.

All coordinates are cells (32 world units). Walkable routes are drawn with rects (see worldlib rasterisation
note), organic shapes with ellipses and lines.
"""
from __future__ import annotations

import random

import worldlib as W


class Area:
    def __init__(self, aid, w, h, fill="g", palette=None, time="dusk", backdrop=None, **extra):
        self.id = aid
        self.w = w
        self.h = h
        self.fill = fill
        self.palette = palette or aid
        self.time = time
        self.backdrop = backdrop or [
            {"kind": "sky"},
            {"kind": "clouds", "parallax": 0.03, "drift": 0.2},
            {"kind": "ridge", "seed": 3, "height": 0.5, "haze": 3, "parallax": 0.06},
            {"kind": "ridge", "seed": 7, "height": 0.32, "haze": 1, "parallax": 0.12},
        ]
        self.extra = extra
        self.ops = []
        self.grid = [[fill] * w for _ in range(h)]
        self.props = []
        self.scatters = []
        self.exits = []
        self.points = {}
        self.doors = []
        self.nodes = []
        self.launch = []
        self.docks = []
        self.wilds = []
        self.packs = []
        self.vistas = []
        self.signs = []
        self.arenas = []
        self.districts = []
        self.rng = random.Random(hash(aid) & 0xFFFF)

    # ------------------------------------------------------------ terrain
    def _op(self, op):
        self.ops.append(op)
        W.apply_op(self.grid, op)

    def rect(self, x, y, w, h, t):
        x, y, w, h = int(x), int(y), int(w), int(h)
        if w <= 0 or h <= 0:
            return
        self._op({"rect": [x, y, w, h], "t": t})

    def ell(self, cx, cy, rx, ry, t):
        self._op({"ellipse": [cx, cy, rx, ry], "t": t})

    def line(self, pts, w, t):
        self._op({"line": [list(p) for p in pts], "w": w, "t": t})

    def path(self, pts, w, t="d"):
        """Axis-aligned polyline of rects. Points are centre cells; width w cells."""
        lo = (w - 1) // 2
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            if x0 == y0 == x1 == y1:
                continue
            if y0 == y1:
                a, b = sorted((x0, x1))
                self.rect(a - lo, y0 - lo, b - a + w, w, t)
            elif x0 == x1:
                a, b = sorted((y0, y1))
                self.rect(x0 - lo, a - lo, w, b - a + w, t)
            else:
                # staircase: alternate short horizontal and vertical steps
                steps = max(abs(x1 - x0), abs(y1 - y0)) // 3 + 1
                px, py = x0, y0
                for i in range(1, steps + 1):
                    nx = x0 + (x1 - x0) * i // steps
                    ny = y0 + (y1 - y0) * i // steps
                    self.path([(px, py), (nx, py), (nx, ny)], w, t)
                    px, py = nx, ny

    def jag(self, side, base, amp, t, seed=1, step=(3, 7), start=0, end=None):
        """Organic edge band along a map side: chunks of random length with random depth."""
        r = random.Random(seed)
        L = self.w if side in "ns" else self.h
        end = L if end is None else end
        i = start
        while i < end:
            n = min(r.randint(*step), end - i)
            d = base + r.randint(0, amp)
            if side == "n":
                self.rect(i, 0, n, d, t)
            elif side == "s":
                self.rect(i, self.h - d, n, d, t)
            elif side == "w":
                self.rect(0, i, d, n, t)
            else:
                self.rect(self.w - d, i, d, n, t)
            i += n

    def band(self, x0, x1, y, th, t="c", gaps=(), gap_t="s", seed=0, wobble=0):
        """Horizontal cliff band (elevation step) from x0 to x1 at row y, thickness th, with stair gaps
        [(x, w)]. wobble shifts chunks up/down by up to `wobble` rows so it reads as rock, not a wall."""
        r = random.Random(seed or (x0 * 31 + y))
        x = x0
        while x < x1:
            n = min(r.randint(4, 9), x1 - x)
            dy = r.randint(-wobble, wobble) if wobble else 0
            self.rect(x, y + dy, n, th + (1 if wobble and r.random() < 0.4 else 0), t)
            x += n
        for gx, gw in gaps:
            self.rect(gx, y - wobble - 1, gw, th + 2 * wobble + 3, gap_t)

    def vband(self, x, y0, y1, th, t="c", gaps=(), gap_t="s", seed=0, wobble=0):
        r = random.Random(seed or (y0 * 17 + x))
        y = y0
        while y < y1:
            n = min(r.randint(4, 9), y1 - y)
            dx = r.randint(-wobble, wobble) if wobble else 0
            self.rect(x + dx, y, th + (1 if wobble and r.random() < 0.4 else 0), n, t)
            y += n
        for gy, gh in gaps:
            self.rect(x - wobble - 1, gy, th + 2 * wobble + 3, gh, gap_t)

    def t_at(self, x, y):
        x, y = int(x), int(y)
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.grid[y][x]
        return "x"

    # ------------------------------------------------------------ placements
    def prop(self, kit, x, y, pid=None, flip=False):
        p = {"kit": kit, "at": [x, y]}
        if flip:
            p["flip"] = True
        if pid:
            p["id"] = pid
        self.props.append(p)
        return p

    def row(self, kits, x0, x1, y, step, flip_alt=True, jitter=0, seed=0):
        """Place props along a row at ground line y from x0 to x1 every `step` cells (kits cycle)."""
        r = random.Random(seed or (x0 * 13 + y * 7))
        i = 0
        x = x0
        while x <= x1:
            k = kits[i % len(kits)]
            jx = r.uniform(-jitter, jitter) if jitter else 0
            self.prop(k, round(x + jx, 1), y, flip=(flip_alt and i % 2 == 1))
            i += 1
            x += step

    def col(self, kits, x, y0, y1, step):
        i = 0
        y = y0
        while y <= y1:
            self.prop(kits[i % len(kits)], x, y)
            i += 1
            y += step

    def scatter(self, kits, x, y, w, h, count, on="g", gap=2, seed=None):
        x, y, w, h = int(x), int(y), int(w), int(h)
        x = max(0, x)
        y = max(0, y)
        w = min(w, self.w - x)
        h = min(h, self.h - y)
        if w <= 0 or h <= 0 or count <= 0:
            return
        self.scatters.append({"kit": kits if isinstance(kits, list) else [kits], "rect": [x, y, w, h],
                              "count": int(count), "seed": seed if seed is not None else len(self.scatters) * 7 + 3,
                              "on": on, "gap": gap})

    def exit(self, eid, rect, spawn, face, kit="road_gate"):
        e = {"id": eid, "rect": list(rect), "spawn": list(spawn), "face": face}
        if kit:
            e["kit"] = kit
        self.exits.append(e)

    def point(self, name, x, y):
        self.points[name] = [x, y]

    def door(self, did, x, y, dojo="", encounter="", sign=""):
        self.doors.append({"id": did, "dojo": dojo, "encounter": encounter, "at": [x, y], "sign": sign})

    def node(self, site, x, y, kit):
        self.nodes.append({"site": site, "at": [x, y], "kit": kit})

    def wild(self, sp, x, y, lv):
        self.wilds.append({"species": sp, "at": [x, y], "level": lv})

    def pack(self, x, y, r, sp, lv):
        self.packs.append({"at": [x, y], "r": r, "species": list(sp), "level": lv})

    def vista(self, vid, rect, name, line, zoom=0.5):
        self.vistas.append({"id": vid, "rect": list(rect), "zoom": zoom, "name": name, "line": line})

    def sign(self, x, y, text):
        self.signs.append({"at": [x, y], "text": text})

    def arena(self, aid, rect, note=""):
        a = {"id": aid, "rect": list(rect)}
        if note:
            a["_note"] = note
        self.arenas.append(a)

    def district(self, name, rect, note):
        self.districts.append({"name": name, "rect": list(rect), "note": note})

    # ------------------------------------------------------------ output
    def to_json(self):
        d = {"id": self.id, "size": [self.w, self.h], "palette": self.palette, "time": self.time, "scene": ""}
        d.update(self.extra)
        d["backdrop"] = self.backdrop
        d["layout"] = {"fill": self.fill, "ops": self.ops}
        d["props"] = self.props
        d["scatter"] = self.scatters
        d["exits"] = self.exits
        d["points"] = self.points
        d["doors"] = self.doors
        d["harvest_nodes"] = self.nodes
        d["launch"] = self.launch
        d["docks"] = self.docks
        d["wilds"] = self.wilds
        d["packs"] = self.packs
        d["vistas"] = self.vistas
        d["signs"] = self.signs
        d["arenas"] = self.arenas
        if self.districts:
            d["_districts"] = self.districts
        return d
