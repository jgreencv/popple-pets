"""v0.6 environment pass 2: one fight-width arena per data-built area.

The combat camera (960x540 at CombatCam's combat zoom 0.6) shows 50 x 28 cells, so every town gets one arena of at
least 50 x 29 cells and every road one of at least 56 x 30 (an area with its own camera_zoom gets its wider view).
For each area the tool slides the wanted rect over the map and takes the cheapest spot: mostly open land already,
few designed props to clear, no exit, door, harvest node, deck, dock, sign, colossal landmark, bridge or gate inside.
Then it
  - turns the few non-land cells inside the rect into the ground around them (appended layout ops, marked "_arena"),
  - removes the designed solid props that stand inside (dress props are re-made by dress.py); lamps step out to the
    nearest edge; six `field_lantern`s (lit, no collider) and a few worn dirt patches go in,
  - splits solid scatter rects around the arena (the validator counts every scatter cell as blocked),
  - grows the existing arena that overlaps the spot (its id is kept); where none does, the field is a new arena and
    the old ones stay as they are.
Idempotent: an area whose arenas already hold the wanted size is left alone. Scene-backed Suiren (60 x 36) is skipped.
Run dress.py afterwards, then validate_world.py.

    python3 tools/world/widen_arenas.py [-n] [area ids]
"""
from __future__ import annotations

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
import worldlib as W  # noqa: E402
from dress import dump_area  # noqa: E402

VIEW = (960, 540)
COMBAT_RATIO = 0.6 / 0.75  # CombatCam combat / explore zoom (data/combat_feel.json)
TOWN = (50, 29)  # 960x540 at combat zoom 0.6 is 50 x 28.125 cells
ROAD = (56, 30)
BIG = 10 ** 6
WATER = 9.0
MAX_LIT = 24  # the validator's lit props per area


# Hand-picked spots where the cheapest one cuts something that matters (x, y of the rect).
SPOT = {
    "town_4": (102, 14),   # the cedar clearing pushed north into the cliff top (the cheapest spot cut the walled yard)
    "hanyao": (2, 28),     # the field west of the walls (see prep_hanyao)
}


def prep_hanyao(area):
    """The west field was 44 cells wide (x 2-45) between the map edge and the moat: the west moat, wall, gate and
    bridge move 6 cells east so the field holds the combat view. Appended ops, marked "_arena"."""
    ops = area["layout"]["ops"]
    if any(o.get("_arena") == "moat" for o in ops):
        return
    m = {"_arena": "moat"}
    ops += [dict(rect=[46, 26, 6, 68], t="g", **m), dict(rect=[52, 26, 3, 68], t="~", **m), dict(rect=[55, 29, 2, 62], t="c", **m),
            dict(rect=[44, 58, 8, 1], t="g", **m), dict(rect=[44, 62, 8, 1], t="g", **m), dict(rect=[44, 59, 8, 3], t="d", **m),
            dict(rect=[50, 58, 9, 5], t="=", **m)]
    keep = []
    for p in area["props"]:
        if p["kit"] == "city_gate_colossal" and p["at"] == [48.5, 63.0]:
            p["at"] = [54.5, 63.0]
        elif p["kit"] == "lantern_tall" and p["at"] == [44, 57.6]:
            p["at"] = [49, 57.9]
        elif 52 <= p["at"][0] <= 57 and 29 <= p["at"][1] <= 91 and not p.get("dress"):
            continue  # the house row that stood against the old wall
        keep.append(p)
    area["props"] = keep
    for s in area.get("scatter", []):
        if s["rect"][0] == 53 and s["rect"][2] == 15:
            s["rect"][0], s["rect"][2] = 58, 10


def prep_road_4_5(area):
    """The seven giant cedars stood at most 48 cells apart: the sixth moves 14 cells east (172 -> 186)."""
    for p in area["props"]:
        if p["kit"] == "cedar_giant" and p["at"] == [172, 25.6]:
            p["at"] = [186, 25.6]


NEW_ID = {"kirimori": "terrace_field", "town_5": "west_field", "hanyao": "west_field", "road_6_7": "north_meadow"}
PREP = {"hanyao": prep_hanyao, "road_4_5": prep_road_4_5}


def wanted(area, is_road):
    w, h = ROAD if is_road else TOWN
    if "combat_zoom" in area or "camera_zoom" in area:
        z = area.get("combat_zoom", round(area.get("camera_zoom", 0.75) * COMBAT_RATIO, 2))
        w = max(w, int(math.ceil(VIEW[0] / z / 32.0)) + 1)
        h = max(h, int(math.ceil(VIEW[1] / z / 32.0)) + 1)
    return w, h


def body(kit, p, grow=1):
    k = kit.get(p["kit"], {})
    st = k.get("standin", {}).get("size") or (k.get("src", {}).get("rect", [0, 0, 32, 32])[2:])
    c = W.cell(p["at"])
    bw = int(math.ceil(max(st[0], k.get("foot", [0, 0])[0] if k.get("foot") else 0) / 64.0)) + grow
    bh = max(1, int(math.ceil((k.get("foot", [0, 0])[1] if k.get("foot") else 0) / 32.0))) + grow
    return [(i, j) for j in range(c[1] - bh, c[1] + grow + 1) for i in range(c[0] - bw, c[0] + bw + 1)]


def widen(aid, kit, hunto, dry=False):
    path = os.path.join(W.ROOT, "data/world/areas/%s.json" % aid)
    area = W.load_area(aid)
    if area.get("scene"):
        return "%-10s scene-backed, arenas kept" % aid
    is_road = aid.startswith("road_")
    ww, wh = wanted(area, is_road)
    for ar in area.get("arenas", []):
        if ar["rect"][2] >= ww and ar["rect"][3] >= wh:
            return "%-10s %s already %dx%d" % (aid, ar["id"], ar["rect"][2], ar["rect"][3])
    props = [p for p in area.get("props", []) if not p.get("dress")]
    area["props"] = props
    if aid in PREP:
        PREP[aid](area)
        props = area["props"]
    grid = W.raster(area)
    h = len(grid)
    w = len(grid[0])
    cost = [[0.0] * w for _ in range(h)]
    hard = [[0] * w for _ in range(h)]
    nonland = [[0] * w for _ in range(h)]
    for j in range(h):
        for i in range(w):
            c = grid[j][i]
            if c not in W.LAND:
                nonland[j][i] = 1
                cost[j][i] = {"~": WATER, "c": 14.0, "x": 14.0}.get(c, 30.0)

    def mark(c, r, v=BIG):
        for j in range(c[1] - r, c[1] + r + 1):
            for i in range(c[0] - r, c[0] + r + 1):
                if 0 <= i < w and 0 <= j < h:
                    hard[j][i] = 1

    for e in area.get("exits", []):
        x, y, rw, rh = e["rect"]
        for j in range(int(y) - 2, int(y + rh) + 2):
            for i in range(int(x) - 2, int(x + rw) + 2):
                if 0 <= i < w and 0 <= j < h:
                    hard[j][i] = 1
    for key, r in (("doors", 2), ("harvest_nodes", 3), ("launch", 3), ("docks", 4), ("signs", 0)):
        for d in area.get(key, []):
            mark(W.cell(d["at"]), r)
    for name, p in area.get("points", {}).items():
        if not name.startswith("_") and name not in ("spawn", "midpoint"):
            c = W.cell(p)
            if 0 <= c[0] < w and 0 <= c[1] < h:
                cost[c[1]][c[0]] += 25.0
    for p in props:
        k = kit.get(p["kit"], {})
        kid = p["kit"]
        tree = k.get("class") == "colossal" and W.kit_solid(k) and ("cedar" in kid or "banyan" in kid or "spire" in kid or "monolith" in kid)
        keep = k.get("class") == "colossal" or "gate" in kid or "bridge" in kid or "stairs" in kid or "dojo" in kid or "arch" in kid \
            or "tower" in kid or bool(p.get("id")) or kid in ("launch_deck", "fish_weir", "mine_mouth", "harvest_marker", "bell_tower", "barge")
        cells = body(kit, p) if ((keep and not tree) or k.get("group") == "house") else W.cells_of_px(W.foot_rect_px(p["at"], k.get("foot") or [0, 0]), w, h)
        for (i, j) in cells:
            if 0 <= i < w and 0 <= j < h:
                if keep:
                    hard[j][i] = 1
                elif k.get("group") == "house":
                    cost[j][i] += 6.0
                elif W.kit_solid(k):
                    cost[j][i] += 3.0 if k.get("light") else 1.0

    def prefix(m):
        ps = [[0.0] * (w + 1) for _ in range(h + 1)]
        for j in range(h):
            row = 0.0
            for i in range(w):
                row += m[j][i]
                ps[j + 1][i + 1] = ps[j][i + 1] + row
        return ps

    pc, ph, pn = prefix(cost), prefix(hard), prefix(nonland)

    def box(ps, x, y, rw, rh):
        return ps[y + rh][x + rw] - ps[y][x + rw] - ps[y + rh][x] + ps[y][x]

    olds = area.get("arenas", [])
    best = None
    spot = SPOT.get(aid)
    for y in ([spot[1]] if spot else range(1, h - wh)):
        for x in ([spot[0]] if spot else range(1, w - ww)):
            if box(ph, x, y, ww, wh) > 0:
                continue
            c = box(pc, x, y, ww, wh)
            ov = 0
            for ar in olds:
                ax, ay, aw, ah = ar["rect"]
                ov = max(ov, max(0, min(x + ww, ax + aw) - max(x, ax)) * max(0, min(y + wh, ay + ah) - max(y, ay)))
            c -= 0.08 * ov
            if best is None or c < best[0]:
                best = (c, x, y, ov, box(pn, x, y, ww, wh))
    if os.environ.get("ARENA_DEBUG"):
        c2 = []
        for yy in range(1, h - wh, 3):
            for xx in range(1, w - ww, 3):
                if box(ph, xx, yy, ww, wh) == 0:
                    c2.append((box(pc, xx, yy, ww, wh), xx, yy, box(pn, xx, yy, ww, wh)))
        c2.sort()
        seen = []
        for c in c2:
            if all(abs(c[1] - s[1]) > 20 or abs(c[2] - s[2]) > 10 for s in seen):
                seen.append(c)
            if len(seen) >= 6:
                break
        print("   candidates (cost, x, y, nonland):", [(int(a), b, c, int(d)) for a, b, c, d in seen])
    if best is None:
        return "%-10s NO SPOT for %dx%d" % (aid, ww, wh)
    c, x, y, ov, nl = best
    rect = [x, y, ww, wh]
    inside = lambda i, j: x <= i < x + ww and y <= j < y + wh  # noqa: E731

    # 1. ground: non-land cells inside become the land around them (row runs)
    ops = area["layout"].setdefault("ops", [])
    land = {}
    for j in range(y, y + wh):
        for i in range(x, x + ww):
            if grid[j][i] in "gdfr":
                land[grid[j][i]] = land.get(grid[j][i], 0) + 1
    fillc = max(land, key=land.get) if land else "g"
    n_fill = 0
    for j in range(y, y + wh):
        i = x
        while i < x + ww:
            if grid[j][i] not in W.LAND:
                i0 = i
                while i < x + ww and grid[j][i] not in W.LAND:
                    i += 1
                ops.append({"rect": [i0, j, i - i0, 1], "t": fillc, "_arena": 1})
                n_fill += i - i0
            else:
                i += 1
    # 1b. a field raised out of open water gets a ragged shore outside the rect, so it does not read as a slab
    n_wet = sum(1 for j in range(y, y + wh) for i in range(x, x + ww) if grid[j][i] == "~")
    if n_wet > 150:
        keepout = set()
        for key, r in (("docks", 5), ("harvest_nodes", 4), ("launch", 4)):
            for d in area.get(key, []):
                c0 = W.cell(d["at"])
                keepout |= {(c0[0] + a, c0[1] + b) for a in range(-r, r + 1) for b in range(-r, r + 1)}

        def reach_out(i, j):
            # distance past the rect edge, against a wobbling depth of 1.5 to 5 cells
            dx = max(x - i, 0, i - (x + ww - 1))
            dy = max(y - j, 0, j - (y + wh - 1))
            t = (i if dy else j) * 0.37
            depth = 3.2 + 1.3 * math.sin(t) + 0.9 * math.sin(t * 2.3 + 1.1) + 0.6 * math.sin(t * 0.61 + 2.0)
            return math.hypot(dx, dy) <= depth

        for j in range(max(1, y - 6), min(h - 1, y + wh + 6)):
            i = max(1, x - 6)
            while i < min(w - 1, x + ww + 6):
                ok = lambda a: grid[j][a] == "~" and not inside(a, j) and (a, j) not in keepout and reach_out(a, j)  # noqa: E731
                if ok(i):
                    i0 = i
                    while i < min(w - 1, x + ww + 6) and ok(i):
                        i += 1
                    ops.append({"rect": [i0, j, i - i0, 1], "t": fillc, "_arena": 1})
                    n_fill += i - i0
                else:
                    i += 1
    # 1c. worn ground: a few trampled dirt patches on the grass (paths and paving inside are left as they are)
    rr = random.Random(sum(ord(ch) for ch in aid) * 131 + x * 7 + y)
    if fillc == "g":
        for (fx, fy) in ((0.24, 0.3), (0.52, 0.62), (0.78, 0.34), (0.36, 0.8), (0.7, 0.78)):
            cx = x + ww * fx + rr.uniform(-2.5, 2.5)
            cy = y + wh * fy + rr.uniform(-1.5, 1.5)
            rx = rr.uniform(2.2, 4.2)
            ry = rr.uniform(1.2, 2.2)
            for j in range(int(cy - ry - 1), int(cy + ry + 2)):
                run = [i for i in range(int(cx - rx - 1), int(cx + rx + 2))
                       if inside(i, j) and grid[j][i] == "g" and ((i + 0.5 - cx) / rx) ** 2 + ((j + 0.5 - cy) / ry) ** 2
                       <= 1.0 + 0.25 * math.sin(i * 1.7 + j * 0.9)]
                if run:
                    # one run per row (a patch is convex enough); cells that are not grass split it
                    i0 = run[0]
                    prev = run[0]
                    for i in run[1:] + [None]:
                        if i is None or i != prev + 1:
                            ops.append({"rect": [i0, j, prev - i0 + 1, 1], "t": "d", "_arena": 1})
                            i0 = i
                        prev = i if i is not None else prev
    # 2. designed solid props inside go
    gone = []
    kept = []
    moved = 0
    for p in props:
        k = kit.get(p["kit"], {})
        cells = W.cells_of_px(W.foot_rect_px(p["at"], k.get("foot") or [0, 0]), w, h) if W.kit_solid(k) else []
        c0 = W.cell(p["at"])
        if W.kit_solid(k) and k.get("light") and inside(*c0):
            # a lamp steps out to the nearest edge of the field, so the fight keeps its light
            opts = [(c0[0] - x + 1, [x - 0.5, p["at"][1]]), (x + ww - c0[0], [x + ww + 0.5, p["at"][1]]),
                    (c0[1] - y + 1, [p["at"][0], y - 0.1]), (y + wh - c0[1], [p["at"][0], y + wh + 0.9])]
            opts = [o for o in opts if 0 <= W.cell(o[1])[0] < w and 0 <= W.cell(o[1])[1] < h
                    and grid[W.cell(o[1])[1]][W.cell(o[1])[0]] in W.LAND and not hard[W.cell(o[1])[1]][W.cell(o[1])[0]]]
            if opts:
                p["at"] = [round(v, 2) for v in min(opts)[1]]
                kept.append(p)
                moved += 1
            else:
                gone.append(p["kit"])
        elif any(inside(i, j) for (i, j) in cells) or (W.kit_solid(k) and inside(*c0)) or (k.get("group") == "house" and inside(*c0)):
            gone.append(p["kit"])
        else:
            kept.append(p)
    # 2b. six low lanterns with no collider (field_lantern) so a fight here is lit
    n_lit = sum(1 for p in kept if kit.get(p["kit"], {}).get("light"))
    spots = ((0.16, 0.24), (0.84, 0.78), (0.84, 0.24), (0.16, 0.78), (0.5, 0.2), (0.5, 0.82))
    for (fx, fy) in spots[:max(0, min(6, MAX_LIT - n_lit))]:
        kept.append({"kit": "field_lantern", "at": [round(x + ww * fx + rr.uniform(-1.5, 1.5), 1), round(y + wh * fy + rr.uniform(-1.0, 1.0), 1)]})
    area["props"] = kept
    # 2c. the side fields too: a designed solid prop standing in one of the old arenas goes
    def in_old(c):
        return any(a["rect"][0] <= c[0] < a["rect"][0] + a["rect"][2] and a["rect"][1] <= c[1] < a["rect"][1] + a["rect"][3] for a in olds)

    for p in list(area["props"]):
        k = kit.get(p["kit"], {})
        if W.kit_solid(k) and in_old(W.cell(p["at"])) and k.get("class") != "colossal" and not p.get("id"):
            area["props"].remove(p)
            gone.append(p["kit"])
    # 3. solid scatter rects are split around the arena
    out = []
    for s in area.get("scatter", []):
        kits = s["kit"] if isinstance(s["kit"], list) else [s["kit"]]
        sx, sy, sw, sh = s["rect"]
        if not any(W.kit_solid(kit.get(k, {})) for k in kits) or sx >= x + ww or sx + sw <= x or sy >= y + wh or sy + sh <= y:
            out.append(s)
            continue
        parts = []
        if sy < y:
            parts.append([sx, sy, sw, y - sy])
        if sy + sh > y + wh:
            parts.append([sx, y + wh, sw, sy + sh - (y + wh)])
        my0, my1 = max(sy, y), min(sy + sh, y + wh)
        if sx < x:
            parts.append([sx, my0, x - sx, my1 - my0])
        if sx + sw > x + ww:
            parts.append([x + ww, my0, sx + sw - (x + ww), my1 - my0])
        tot = float(sw * sh)
        for n, r in enumerate(parts):
            cnt = int(round(s.get("count", 0) * r[2] * r[3] / tot))
            if cnt > 0:
                d = dict(s)
                d["rect"] = r
                d["count"] = cnt
                d["seed"] = int(s.get("seed", 0)) + 1000 * (n + 1)
                out.append(d)
    area["scatter"] = out
    # 4. the arena record: grow the old arena that overlaps most (else the first)
    tgt = None
    bo = 0.0
    for ar in olds:
        ax, ay, aw, ah = ar["rect"]
        o = max(0, min(x + ww, ax + aw) - max(x, ax)) * max(0, min(y + wh, ay + ah) - max(y, ay))
        o -= 0.001 * (abs(ax + aw / 2.0 - x - ww / 2.0) + abs(ay + ah / 2.0 - y - wh / 2.0))  # no overlap: the nearest
        if tgt is None or o > bo:
            bo, tgt = o, ar
    note = "fight-width field: holds the combat view (%d x %d cells at 960x540)" % (ww, wh)
    if bo <= 0:  # no old arena here: the old ones stay as they are and the field is a new arena
        was = "new"
        tgt = {"id": NEW_ID.get(aid, "wide_field"), "rect": rect, "_note": note}
        olds.append(tgt)
        area["arenas"] = olds
    else:
        was = list(tgt["rect"])
        tgt["rect"] = rect
        tgt["_note"] = note
    if not dry:
        with open(path, "w", encoding="utf-8") as f:
            f.write(dump_area(area))
    return "%-10s %-16s %s -> %s  cost %.0f, filled %d non-land cells (%s), removed %d props %s, moved %d lamps" % (
        aid, tgt["id"], was, rect, c, n_fill, fillc, len(gone), sorted(set(gone)), moved)


def main():
    args = [a for a in sys.argv[1:] if a != "-n"]
    dry = "-n" in sys.argv
    kit = W.load_kit()
    hunto = W.load_json("data/world/hunto.json")
    for aid in args or [a["id"] for a in hunto["areas"]]:
        print(widen(aid, kit, hunto, dry))


if __name__ == "__main__":
    main()
