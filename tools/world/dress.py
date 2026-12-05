"""v0.6 environment LOOK pass: dresses every data-built area with street life, so towns read dense and lived in.

Adds explicit props (marked "dress": 1) on top of the designed props, and removes its own previous ones first, so it
is idempotent and safe to re-run after the layout changes. Seeded per area: the same input gives the same output.

Passes, in order (each skips reserved cells: exits, spawns, doors, harvest nodes, launch decks, docks, signs, story
points, wilds and packs with a margin, and vistas; and never puts a solid foot on a path or plaza edge). Arenas stay
clear of everything solid: only tall grass and flowers grow inside them:
  1. street-front houses: grass along the north side of a street in town gets houses whose fronts face the street
  2. frontage clutter: planters, barrels, crates, benches, stone lanterns, laundry lines, fences, carts by the houses
  3. plaza features: deep stone plazas get planted trees, lantern pairs, benches and wells on a loose lattice, with
     the walk lines through the plaza left open
  4. gardens and edges: fences along fields, hedges and bushes, trees and flower beds at the edge of town
  5. water: cattails and reeds on shores, lily pads and boats on open water, stilt huts on marsh banks
  6. wild ground: bushes, tall grass and rocks along roads and in the countryside
Every solid placement is checked with a flood fill: if it cuts off any walkable cell, it is taken back.
Budget: the area's props + scatter stay at or under 880 (the validator's limit is 900).

    python3 tools/world/dress.py [area ids]      # default: every data-built area
"""
from __future__ import annotations

import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
import worldlib as W  # noqa: E402

ROOT = W.ROOT
BUDGET = 880
PATH = set("sdb=v")
GREEN = set("gf")
ARENA_COVER = ("grass_tall", "flowers")


def kit_cells(kit, kid, at, w, h):
    k = kit[kid]
    if not W.kit_solid(k):
        return []
    return W.cells_of_px(W.foot_rect_px(at, k["foot"]), w, h)


class Dresser:
    def __init__(self, aid, kit):
        self.aid = aid
        self.kit = kit
        self.path = os.path.join(ROOT, "data/world/areas/%s.json" % aid)
        with open(self.path, encoding="utf-8") as f:
            self.area = json.load(f)
        a = self.area
        a["props"] = [p for p in a.get("props", []) if not p.get("dress")]
        self.grid = W.raster(a)
        self.h = len(self.grid)
        self.w = len(self.grid[0])
        self.rng = random.Random(sum(ord(c) * (i + 1) for i, c in enumerate(aid)) * 7919)
        self.blk = W.blocked_cells(a, self.grid, kit)
        self.res = set()
        self.arena = set()
        self.used = set()  # cells taken by dressing (solid or not): keeps things from piling on each other
        self.visual = set()  # cells covered by a building's body: no other building drawn over them
        self._reserve()
        self.count = len(a["props"]) + sum(int(s.get("count", 0)) for s in a.get("scatter", []))
        starts = [W.cell(e["spawn"]) for e in a.get("exits", [])]
        self.starts = starts
        self.comp = W.flood(self.grid, self.blk, starts[:1])
        self.added = []
        self.house_kits = self._house_kits()
        self.urban = self._urban()
        self.dist_s = self._plaza_depth()

    # ------------------------------------------------------------------ setup
    def code(self, x, y):
        return self.grid[y][x] if 0 <= x < self.w and 0 <= y < self.h else ""

    def _mark(self, c, r):
        for j in range(c[1] - r, c[1] + r + 1):
            for i in range(c[0] - r, c[0] + r + 1):
                self.res.add((i, j))

    def _rect(self, r, m=0):
        x, y, rw, rh = r
        for j in range(int(y) - m, int(y + rh) + m):
            for i in range(int(x) - m, int(x + rw) + m):
                self.res.add((i, j))

    def _reserve(self):
        a = self.area
        for e in a.get("exits", []):
            self._rect(e["rect"], 2)
            self._mark(W.cell(e["spawn"]), 2)
        for key in ("doors", "harvest_nodes", "launch", "docks"):
            for d in a.get(key, []):
                self._mark(W.cell(d["at"]), 2)
        for d in a.get("signs", []):
            self._mark(W.cell(d["at"]), 1)
        for name, p in a.get("points", {}).items():
            if not name.startswith("_"):
                self._mark(W.cell(p), 2)
        for d in a.get("wilds", []):
            self._mark(W.cell(d["at"]), 1)
        for pk in a.get("packs", []):
            self._mark(W.cell(pk["at"]), int(math.ceil(pk.get("r", 3))))
        for ar in a.get("arenas", []):
            # arenas stay clear of anything solid; only low ground cover (tall grass, flowers) may grow inside
            x, y, rw, rh = ar["rect"]
            for j in range(int(y) - 1, int(y + rh) + 1):
                for i in range(int(x) - 1, int(x + rw) + 1):
                    self.arena.add((i, j))
        for v in a.get("vistas", []):
            self._rect(v["rect"], 1)
        for p in a.get("props", []):
            k = self.kit.get(p.get("kit"), {})
            f = k.get("foot", [0, 0])
            c = W.cell(p["at"])
            if W.kit_solid(k):
                for cc in kit_cells(self.kit, p["kit"], p["at"], self.w, self.h):
                    self.used.add(cc)
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        self.used.add((cc[0] + dx, cc[1] + dy))
            # bodies of tall things: keep buildings from being drawn into each other
            st = k.get("standin", {}).get("size") or (k.get("src", {}).get("rect", [0, 0, 32, 32])[2:])
            if k.get("group") == "house" or k.get("class") == "colossal":
                bw = int(math.ceil(st[0] / 64.0))
                bh = int(math.ceil(st[1] / 32.0))
                for j in range(c[1] - bh, c[1] + 1):
                    for i in range(c[0] - bw, c[0] + bw + 1):
                        self.visual.add((i, j))
            elif not f or f[0] == 0:  # walk-through gates and bridges: keep their span clear
                if k.get("class") == "colossal" or "gate" in p.get("kit", "") or "bridge" in p.get("kit", ""):
                    bw = int(math.ceil(st[0] / 64.0))
                    for j in range(c[1] - 2, c[1] + 2):
                        for i in range(c[0] - bw, c[0] + bw + 1):
                            self.res.add((i, j))

    def _house_kits(self):
        used = [p["kit"] for p in self.area.get("props", []) if self.kit.get(p["kit"], {}).get("group") == "house"]
        pool = [k for k in used if k in ("house_small", "house_mid", "house_wide", "house_tall", "house_teal", "house_red",
                                         "house_stilt", "longhouse", "house_stilt_teal")]
        if not pool:
            pool = ["house_small", "house_mid", "house_small", "house_tall"]
        # keep variety: always offer the small and mid stand-ins too
        return pool + ["house_small", "house_mid", "house_small"]

    def _urban(self):
        """Cells within 12 of a designed house (towns) form the built-up area."""
        seeds = [W.cell(p["at"]) for p in self.area.get("props", []) if self.kit.get(p["kit"], {}).get("group") == "house"]
        urb = set()
        for (cx, cy) in seeds:
            for j in range(cy - 10, cy + 11):
                for i in range(cx - 12, cx + 13):
                    if 0 <= i < self.w and 0 <= j < self.h:
                        urb.add((i, j))
        return urb

    def _plaza_depth(self):
        d = {}
        for y in range(self.h):
            for x in range(self.w):
                if self.grid[y][x] not in "sr" or (self.grid[y][x] == "r" and (x, y) not in self.urban):
                    continue
                r = 0
                while r < 6:
                    r += 1
                    ring = [(x + i, y - r) for i in range(-r, r + 1)] + [(x + i, y + r) for i in range(-r, r + 1)] + \
                           [(x - r, y + j) for j in range(-r, r + 1)] + [(x + r, y + j) for j in range(-r, r + 1)]
                    if any(self.code(i, j) not in "sr" for i, j in ring):
                        break
                d[(x, y)] = r - 1
        return d

    # ------------------------------------------------------------------ placing
    def free(self, cells, codes=GREEN, allow_used=False):
        for c in cells:
            if not (0 <= c[0] < self.w and 0 <= c[1] < self.h):
                return False
            if c in self.res or c in self.blk or (c in self.used and not allow_used):
                return False
            if self.grid[c[1]][c[0]] not in codes:
                return False
        return True

    def place(self, kid, at, codes=GREEN, margin=1, body=None, check=True):
        if self.count >= BUDGET or kid not in self.kit:
            return False
        at = [round(at[0], 2), round(at[1], 2)]
        k = self.kit[kid]
        cells = kit_cells(self.kit, kid, at, self.w, self.h)
        if not cells:
            cells = [W.cell([at[0], at[1] - 0.2])]
            solid = False
        else:
            solid = True
        if self.arena and any(c in self.arena for c in cells):
            if solid or kid not in ARENA_COVER:
                return False
        if not self.free(cells, codes):
            return False
        if body:
            if any(c in self.visual or c in self.res or self.code(c[0], c[1]) in PATH for c in body):
                return False
        if solid and check:
            blk2 = self.blk | set(cells)
            comp2 = W.flood(self.grid, blk2, self.starts[:1])
            lost = self.comp - comp2 - set(cells)
            if lost:
                return False
            self.blk = blk2
            self.comp = comp2
        for c in cells:
            for j in range(c[1] - margin, c[1] + margin + 1):
                for i in range(c[0] - margin, c[0] + margin + 1):
                    self.used.add((i, j))
        if body:
            self.visual |= set(body)
        p = {"kit": kid, "at": at, "dress": 1}
        if self.rng.random() < 0.5:
            p["flip"] = True
        self.area["props"].append(p)
        self.count += 1
        self.added.append(kid)
        return True

    def edge_cells(self, codes_from=GREEN, codes_to=PATH):
        out = []
        for y in range(self.h):
            for x in range(self.w):
                if self.grid[y][x] in codes_from:
                    for d, (dx, dy) in enumerate(((0, 1), (0, -1), (1, 0), (-1, 0))):
                        if self.code(x + dx, y + dy) in codes_to:
                            out.append((x, y, d))
                            break
        return out

    # ------------------------------------------------------------------ passes
    def street_houses(self, limit):
        n = 0
        cand = [(x, y) for (x, y, d) in self.edge_cells() if d == 0 and (x, y) in self.urban]
        self.rng.shuffle(cand)
        cand.sort(key=lambda c: (c[1], c[0]))
        for (x, y) in cand:
            if n >= limit:
                break
            kid = self.rng.choice(self.house_kits)
            k = self.kit[kid]
            st = k.get("standin", {}).get("size") or k.get("src", {}).get("rect", [0, 0, 128, 128])[2:]
            body = self.body_cells(x, y, st)
            if self.place(kid, [x + 0.5, y + 1.0], margin=1, body=body):
                n += 1
        return n

    @staticmethod
    def body_cells(x, y, st):
        """Cells a building's picture covers when its ground contact is the bottom of cell (x, y)."""
        x0 = int(math.floor(x + 0.5 - st[0] / 64.0 + 0.05))
        x1 = int(math.floor(x + 0.5 + st[0] / 64.0 - 0.05))
        bh = int(math.ceil(st[1] / 32.0 * 0.85))
        return [(i, j) for j in range(y - bh + 1, y + 1) for i in range(x0, x1 + 1)]

    def infill(self, limit):
        """Back-lot houses: fills the grass inside town blocks with houses in loose rows (fronts south)."""
        n = 0
        cand = [c for c in self.urban if self.code(c[0], c[1]) == "g"]
        cand.sort(key=lambda c: (c[1], c[0]))
        start = self.rng.randrange(3)
        for (x, y) in cand:
            if n >= limit:
                break
            if (x + start) % 2:
                continue
            kid = self.rng.choice(["house_small", "house_small", "house_mid", "shrine_small"] + self.house_kits[:2])
            k = self.kit[kid]
            st = k.get("standin", {}).get("size") or k.get("src", {}).get("rect", [0, 0, 128, 128])[2:]
            body = self.body_cells(x, y, st)
            if self.place(kid, [x + 0.5, y + 1.0], margin=1, body=body):
                n += 1
        return n

    def frontage(self, limit):
        n = 0
        cand = [(x, y, d) for (x, y, d) in self.edge_cells() if (x, y) in self.urban]
        self.rng.shuffle(cand)
        small = ["planter", "planter", "barrels", "crate_stack", "stone_lantern_deco", "bench", "bush_flower", "planter_tree",
                 "barrel_stack", "flowers"]
        for (x, y, d) in cand:
            if n >= limit:
                break
            r = self.rng.random()
            if r < 0.12:
                kid = "laundry_line"
            elif r < 0.22:
                kid = "fence_wood"
            elif r < 0.28:
                kid = self.rng.choice(["hay_cart", "mine_cart"] if "town_5" == self.aid else ["hay_cart", "bench"])
            elif r < 0.31:
                kid = "well"
            elif r < 0.36:
                kid = "tree_round"
            else:
                kid = self.rng.choice(small)
            if self.place(kid, [x + 0.5 + self.rng.uniform(-0.2, 0.2), y + 0.85], margin=1):
                n += 1
        return n

    def plazas(self, limit):
        n = 0
        deep = [c for c, d in self.dist_s.items() if d >= 3]
        if not deep:
            return 0
        ox = self.rng.randrange(8)
        oy = self.rng.randrange(6)
        features = [["planter_tree"], ["stone_lantern_deco", "stone_lantern_deco"], ["planter_tree", "bench"], ["well"],
                    ["planter", "planter_tree", "planter"], ["tree_round"], ["stall_market"], ["stall_food", "barrels"],
                    ["stall_market", "stall_food"], ["crate_stack", "stall_food"]]
        deep = [c for c, d in self.dist_s.items() if d >= 3]
        for (x, y) in sorted(deep, key=lambda c: (c[1], c[0])):
            if n >= limit:
                break
            if (x + ox) % 6 != 0 or (y + oy) % 5 != 0:
                continue
            fs = self.rng.choice(features)
            if len(fs) == 1:
                if self.place(fs[0], [x + 0.5, y + 0.9], codes={"s", "r"}, margin=2):
                    n += 1
            else:
                for i, kid in enumerate(fs):
                    if self.place(kid, [x - 1 + 2 * i * (2 / max(1, len(fs) - 1)) / 2 + 0.5, y + 0.9], codes={"s", "r"}, margin=1):
                        n += 1
        return n

    def gardens(self, limit):
        n = 0
        # fences around fields
        cand = [(x, y, d) for (x, y, d) in self.edge_cells({"g"}, {"f"})]
        self.rng.shuffle(cand)
        for (x, y, d) in cand[: limit]:
            if n >= limit // 2:
                break
            if self.place("fence_wood", [x + 0.5, y + 0.8], margin=1):
                n += 1
        # town edge greenery
        edge = [(x, y) for (x, y) in self.urban if self.code(x, y) == "g"]
        self.rng.shuffle(edge)
        for (x, y) in edge:
            if n >= limit:
                break
            kid = self.rng.choice(["tree_round", "hedge", "bush", "bush_flower", "flowers", "tree_round_big", "planter_tree",
                                   "bamboo_clump", "bush", "flowers"])
            if self.place(kid, [x + 0.5, y + 0.9], margin=1):
                n += 1
        return n

    def water(self, limit):
        n = 0
        shore = [(x, y) for (x, y, d) in self.edge_cells({"g", "d"}, {"~"})]
        self.rng.shuffle(shore)
        marsh = self.aid in ("town_9", "road_8_9", "road_1_2", "town_6", "road_9_10")
        for (x, y) in shore:
            if n >= limit * 0.55:
                break
            r = self.rng.random()
            kid = "cattails" if r < 0.45 else ("reeds_tall" if r < 0.75 else "reeds")
            if marsh and r > 0.86:
                kid = "stilt_hut"
            if self.place(kid, [x + 0.5 + self.rng.uniform(-0.3, 0.3), y + 0.95], codes=GREEN | {"d"}, margin=0):
                n += 1
        near = 2 if not marsh else 5  # marshes: lilies and boats out on the open water too
        wet = [(x, y) for y in range(self.h) for x in range(self.w) if self.grid[y][x] == "~"
               and any(self.code(x + dx, y + dy) in W.LAND for dx in (-near, 0, near) for dy in (-near, 0, near))]
        self.rng.shuffle(wet)
        for (x, y) in wet:
            if n >= limit:
                break
            r = self.rng.random()
            kid = "lily_pad" if r < 0.55 else ("lily_lotus" if r < 0.78 else ("reeds" if r < 0.88 else "sampan"))
            if self.place(kid, [x + 0.5, y + 0.8], codes={"~"}, margin=1 if kid != "sampan" else 2):
                n += 1
        return n

    def rockfields(self, limit):
        """Quarry floors and rocky ground: cut-stone stacks, carts, crates and boulders on a loose lattice."""
        n = 0
        rocks = [(x, y) for y in range(self.h) for x in range(self.w) if self.grid[y][x] == "r" and (x, y) not in self.urban]
        if len(rocks) < 60:
            return 0
        ox = self.rng.randrange(5)
        oy = self.rng.randrange(4)
        pool = ["stone_stack", "rock_small", "rock_big", "crate_stack", "boulder_moss", "stone_stack", "rock_small",
                "barrels", "mine_cart"]
        for (x, y) in rocks:
            if n >= limit:
                break
            if (x + ox) % 5 or (y + oy) % 4:
                continue
            jx = self.rng.randint(-1, 1)
            if self.place(self.rng.choice(pool), [x + jx + 0.5, y + 0.9], codes={"r"}, margin=1):
                n += 1
        return n

    def wild(self, limit):
        n = 0
        cand = [(x, y) for (x, y, d) in self.edge_cells(GREEN | {"r"}, PATH | {"r", "~"}) if (x, y) not in self.urban]
        cand += [(x, y) for y in range(0, self.h, 2) for x in range(0, self.w, 2) if self.grid[y][x] == "g" and (x, y) not in self.urban]
        self.rng.shuffle(cand)
        pool = ["grass_tall", "bush", "grass_tall", "flowers", "rock_small", "bush_flower", "boulder_moss", "tree_round",
                "grass_tall", "bush"]
        if self.aid in ("road_3_4", "town_4", "kirimori", "road_2_3", "road_4_5"):
            pool += ["pine", "cedar", "pine"]
        if self.aid in ("town_9", "road_8_9"):
            pool += ["cattails", "reeds_tall", "grass_tall", "dead_tree"]
        for (x, y) in cand:
            if n >= limit:
                break
            kid = self.rng.choice(pool)
            if self.place(kid, [x + 0.5 + self.rng.uniform(-0.3, 0.3), y + 0.9], codes=GREEN | {"r"}, margin=1):
                n += 1
        return n

    def arena_cover(self):
        """Tall grass and flowers on a loose lattice inside the fight-width arenas (about one per 30 cells)."""
        n = 0
        for ar in self.area.get("arenas", []):
            x, y, rw, rh = [int(v) for v in ar["rect"]]
            if rw * rh < 1200:
                continue
            for j in range(y + 1, y + rh - 1, 5):
                for i in range(x + 1 + (j // 5 % 2) * 3, x + rw - 1, 6):
                    cx = i + self.rng.randint(-2, 2)
                    cy = j + self.rng.randint(-1, 2)
                    if self.code(cx, cy) != "g":
                        continue
                    kid = "flowers" if self.rng.random() < 0.4 else "grass_tall"
                    if self.place(kid, [cx + 0.5 + self.rng.uniform(-0.3, 0.3), cy + 0.9], margin=0):
                        n += 1
        return n

    def run(self):
        stats = {"arena": self.arena_cover()}
        room = BUDGET - self.count
        is_town = not self.aid.startswith("road_")
        if is_town:
            stats["houses"] = self.street_houses(int(room * 0.12))
            stats["infill"] = self.infill(int(room * 0.12))
            stats["frontage"] = self.frontage(int(room * 0.3))
            stats["plazas"] = self.plazas(int(room * 0.1))
            stats["gardens"] = self.gardens(int(room * 0.14))
        marsh = self.aid in ("town_9", "road_8_9", "road_1_2", "town_6", "road_9_10")
        stats["water"] = self.water(int((BUDGET - self.count) * (0.5 if marsh else (0.3 if is_town else 0.35))))
        stats["rock"] = self.rockfields(int((BUDGET - self.count) * 0.3))
        stats["wild"] = self.wild(BUDGET - self.count - 10)
        return stats

    def save(self):
        with open(self.path, encoding="utf-8") as f:
            orig = f.read()
        txt = dump_area(self.area)
        if txt != orig:
            with open(self.path, "w", encoding="utf-8") as f:
                f.write(txt)


def dump_area(a):
    """Same writer as gen_world.py (compact_json): one line per small object, so diffs stay readable."""
    return compact_json(a) + "\n"


def compact_json(o, ind=0):
    flat = json.dumps(o, ensure_ascii=False)
    if len(flat) <= 110 or not isinstance(o, (dict, list)):
        return flat
    pad = "  " * (ind + 1)
    if isinstance(o, dict):
        items = ["%s%s: %s" % (pad, json.dumps(k), compact_json(v, ind + 1)) for k, v in o.items()]
        return "{\n" + ",\n".join(items) + "\n" + "  " * ind + "}"
    items = [pad + compact_json(v, ind + 1) for v in o]
    return "[\n" + ",\n".join(items) + "\n" + "  " * ind + "]"


def main():
    kit = W.load_kit()
    hunto = W.load_json("data/world/hunto.json")
    ids = sys.argv[1:] or [a["id"] for a in hunto["areas"]]
    for aid in ids:
        d = Dresser(aid, kit)
        if d.area.get("scene"):
            continue
        before = d.count
        stats = d.run()
        d.save()
        print("dress %-10s %3d -> %3d  %s" % (aid, before, d.count, stats))


if __name__ == "__main__":
    main()
