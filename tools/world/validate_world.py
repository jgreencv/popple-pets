#!/usr/bin/env python3
"""Headless checks for the v0.6 Hunto world data (PLAN section 5 + section 8 amendments).

Usage: python3 tools/world/validate_world.py [-v]
Prints one line per problem and a summary; exit code 1 when there are errors.
"""
from __future__ import annotations

import glob
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import worldlib as W  # noqa: E402

errors: list[str] = []
warns: list[str] = []
VERBOSE = "-v" in sys.argv


def err(msg):
    errors.append(msg)


def warn(msg):
    warns.append(msg)


def main():
    try:
        hunto = W.load_json("data/world/hunto.json")
        kit = W.load_kit()
        pals = W.load_json("data/world/palettes.json")
        harvest = W.load_json("data/harvest.json")
        regions = W.load_json("data/regions.json")
    except Exception as e:  # parse failure is fatal
        print("FATAL parse:", e)
        return 2
    species = {os.path.basename(p)[:-5] for p in glob.glob(os.path.join(W.ROOT, "data/species/*.tres"))}
    region = [r for r in regions["regions"] if r["id"] == "hunto"][0]
    town_ids = region["towns"]
    dojo_town = {d["town"]: d["id"] for d in region["dojos"]}

    # ---- kit
    for kid, k in kit.items():
        if kid.startswith("_"):
            continue
        if "src" not in k and "standin" not in k:
            err("kit %s: needs src or standin" % kid)
        if "standin" in k and k["standin"].get("shape") not in {"box", "house", "tree", "rock", "tower", "arch", "wall", "pile", "post", "boat", "deck", "gate", "stall", "cart", "stack", "citygate", "wheel", "aqueduct",
                                                                         "grove", "bamboo", "reeds", "bush", "flowers", "falls", "kiln", "barrels", "crates", "planter", "stone_lantern", "laundry", "bench", "well", "fence"}:
            err("kit %s: unknown standin shape %s" % (kid, k["standin"].get("shape")))
        if "src" in k and "atlas" in k["src"]:
            if not os.path.exists(os.path.join(W.ROOT, k["src"]["atlas"].replace("res://", ""))):
                err("kit %s: atlas file missing" % kid)
        if k.get("tint") and k["tint"] not in ("roof", "wall", "leaf", "stone", "wood", "cloth", "metal"):
            warn("kit %s: tint slot %s is not a known slot" % (kid, k["tint"]))
    colossal = {k for k, v in kit.items() if v.get("class") == "colossal"}
    lit = {k for k, v in kit.items() if "light" in v}

    # ---- palettes
    for pid, p in pals.items():
        if pid.startswith("_"):
            continue
        for key in ("tint", "light", "sky", "haze", "terrain", "slots"):
            if key not in p:
                err("palette %s: missing %s" % (pid, key))
        for code in "gsdfrc":
            if code not in p.get("terrain", {}) or len(p["terrain"][code]) != 3:
                err("palette %s: terrain %s needs [base, shade, light]" % (pid, code))

    # ---- hunto graph
    areas = hunto["areas"]
    by_id = {a["id"]: a for a in areas}
    towns = [a for a in areas if a["kind"] == "town"]
    roads = [a for a in areas if a["kind"] == "road"]
    if [a["id"] for a in sorted(towns, key=lambda a: a["order"])] != town_ids:
        err("hunto: towns must be the 10 regions.json towns in order")
    if len(roads) != 9:
        err("hunto: expected 9 roads, got %d" % len(roads))
    loaded = {}
    for a in areas:
        try:
            loaded[a["id"]] = W.load_area(a["id"])
        except Exception as e:
            err("area %s: cannot load (%s)" % (a["id"], e))
    for f in glob.glob(os.path.join(W.ROOT, "data/world/areas/*.json")):
        if os.path.basename(f)[:-5] not in by_id:
            err("area file %s is not listed in hunto.json" % os.path.basename(f))

    exits = {}
    for aid, ar in loaded.items():
        for e in ar.get("exits", []):
            exits["%s:%s" % (aid, e["id"])] = e
    linked = {}
    adj = {a["id"]: set() for a in areas}
    for ln in hunto["links"]:
        for end in (ln["a"], ln["b"]):
            if end not in exits:
                err("link %s <-> %s: exit %s does not exist" % (ln["a"], ln["b"], end))
            if end in linked:
                err("exit %s is in two links" % end)
            linked[end] = ln
        if ln.get("mode") not in ("walk", "swim", "fly"):
            err("link %s: bad mode" % ln["a"])
        a1, b1 = ln["a"].split(":")[0], ln["b"].split(":")[0]
        if ln.get("mode") == "walk" and a1 in adj and b1 in adj:
            adj[a1].add(b1)
            adj[b1].add(a1)
        for d in ln.get("requires", {}).get("dojos", []):
            if d not in dojo_town.values():
                err("link %s: unknown dojo %s" % (ln["a"], d))
    for ex in exits:
        if ex not in linked:
            err("exit %s is not linked" % ex)
    seen = {hunto["start"]["area"]}
    stack = [hunto["start"]["area"]]
    while stack:
        n = stack.pop()
        for m in adj.get(n, ()):
            if m not in seen:
                seen.add(m)
                stack.append(m)
    for t in town_ids:
        if t not in seen:
            err("graph: town %s not reachable on foot from %s" % (t, hunto["start"]["area"]))
    for r in hunto.get("routes", []):
        for s in r["stops"]:
            if s not in by_id:
                err("route %s: unknown stop %s" % (r["id"], s))
            elif s in loaded:
                key = "launch" if r["mode"] == "fly" else "docks"
                if not loaded[s].get(key):
                    err("route %s: stop %s has no %s" % (r["id"], s, key))
    if "camera" not in hunto:
        err("hunto: missing camera block")

    # ---- harvest
    site_town = {s["id"]: s["town"] for s in harvest["sites"]}
    node_count = {s: 0 for s in site_town}
    for s in harvest["sites"]:
        for y in s["yields"]:
            if y["good"] not in harvest["goods"]:
                err("harvest site %s: unknown good %s" % (s["id"], y["good"]))
        if s["job"] not in harvest["jobs"]:
            err("harvest site %s: unknown job" % s["id"])
    for t in town_ids:
        if t not in site_town.values():
            err("harvest: town %s has no site" % t)

    # ---- per area
    stats = []
    for a in areas:
        aid = a["id"]
        ar = loaded.get(aid)
        if not ar:
            continue
        check_area(a, ar, kit, colossal, lit, species, pals, site_town, node_count, dojo_town, linked, stats)
    for s, n in node_count.items():
        if n != 1:
            err("harvest site %s has %d nodes (need exactly 1)" % (s, n))

    for line in warns:
        print("WARN ", line)
    for line in errors:
        print("ERROR", line)
    if VERBOSE:
        for s in stats:
            print("  %-10s %3dx%-3d props %3d (+scatter %3d) = %3d  lit %2d  wilds %2d packs %d arenas %d vistas %d colossal %d" % s)
    print("validate_world: %d areas, %d errors, %d warnings" % (len(loaded), len(errors), len(warns)))
    return 1 if errors else 0


def check_area(a, ar, kit, colossal, lit, species, pals, site_town, node_count, dojo_town, linked, stats):
    aid = a["id"]
    kind = a["kind"]
    pre = "area %s:" % aid
    if ar.get("id") != aid:
        err(pre + " id field mismatch")
    w, h = ar["size"]
    if w > 240 or h > 120:
        err(pre + " size %dx%d above 240x120" % (w, h))
    if not ar.get("scene"):
        lo = ((140, 180), (90, 110)) if kind == "town" else ((180, 240), (50, 70))
        if not (lo[0][0] <= w <= lo[0][1] and lo[1][0] <= h <= lo[1][1]):
            err(pre + " size %dx%d outside the %s range %s" % (w, h, kind, lo))
        if ar.get("palette") not in pals:
            err(pre + " palette %s missing" % ar.get("palette"))
        for op in ar.get("layout", {}).get("ops", []):
            if op.get("t") not in W.CODES:
                err(pre + " bad terrain code %r" % op.get("t"))
    grid, extra = W.area_grid(ar)
    if len(grid) != h or len(grid[0]) != w:
        err(pre + " size %s does not match its scene (%dx%d)" % (ar["size"], len(grid[0]), len(grid)))
        return
    blk = W.blocked_cells(ar, grid, kit)
    if extra:
        blk |= extra

    # kit ids, counts, lights
    n_props = len(ar.get("props", []))
    n_scatter = sum(int(s.get("count", 0)) for s in ar.get("scatter", []))
    n_lit = 0
    n_col = 0
    for p in ar.get("props", []):
        if p.get("kit") not in kit:
            err(pre + " prop kit %s unknown" % p.get("kit"))
            continue
        n_lit += p["kit"] in lit
        n_col += p["kit"] in colossal
        x, y = p["at"]
        if not (0 <= x <= w and 0 <= y <= h):
            err(pre + " prop %s at %s off map" % (p["kit"], p["at"]))
    for s in ar.get("scatter", []):
        kits = s["kit"] if isinstance(s["kit"], list) else [s["kit"]]
        for k in kits:
            if k not in kit:
                err(pre + " scatter kit %s unknown" % k)
            elif k in lit:
                err(pre + " scatter kit %s is lit (lights must be placed by hand)" % k)
    for key in ("exits", "harvest_nodes", "doors"):
        for e in ar.get(key, []):
            if e.get("kit") and e["kit"] not in kit:
                err(pre + " %s kit %s unknown" % (key, e["kit"]))
            if e.get("kit") in lit:
                n_lit += 1
    if n_props + n_scatter > 900:
        err(pre + " %d props incl. scatter (max 900)" % (n_props + n_scatter))
    if n_lit > 48:  # the Lighting autoload owns the on-screen budget (halo fallback), so this only caps data size
        err(pre + " %d lit props (max 48)" % n_lit)

    def walk(p):
        c = W.cell(p)
        return 0 <= c[0] < w and 0 <= c[1] < h and grid[c[1]][c[0]] in W.WALK

    exits = ar.get("exits", [])
    if not exits:
        err(pre + " no exits")
        return
    # flood from the first exit spawn; all entries must share one component
    starts = [W.cell(e["spawn"]) for e in exits]
    comp = W.flood(grid, blk, [starts[0]])

    def reach(p, r=1):
        return any(c in comp for c in W.near_cells(p, r))

    for e in exits:
        sp = e["spawn"]
        x, y, rw, rh = e["rect"]
        tag = "%s exit %s" % (pre, e["id"])
        if not walk(sp):
            err(tag + " spawn %s not on walkable ground (%s)" % (sp, grid[int(sp[1])][int(sp[0])] if 0 <= sp[1] < h and 0 <= sp[0] < w else "off"))
        if W.cell(sp) in blk:
            err(tag + " spawn %s blocked by a prop" % sp)
        if W.cell(sp) not in comp:
            err(tag + " spawn %s not reachable from %s" % (sp, exits[0]["id"]))
        for o in exits:
            ox, oy, ow, oh = o["rect"]
            if ox <= sp[0] < ox + ow and oy <= sp[1] < oy + oh:
                err(tag + " spawn inside exit rect %s" % o["id"])
        dx = max(x - sp[0], 0, sp[0] - (x + rw))
        dy = max(y - sp[1], 0, sp[1] - (y + rh))
        if max(dx, dy) < 2:
            err(tag + " spawn closer than 2 cells to its rect")
        if not any((i, j) in comp for j in range(int(y), int(y + rh)) for i in range(int(x), int(x + rw))):
            err(tag + " rect not reachable on foot")
        if e.get("face") not in ("n", "e", "s", "w"):
            err(tag + " bad face")
        if "%s:%s" % (aid, e["id"]) not in linked:
            pass  # reported globally

    pts = ar.get("points", {})
    if kind == "town" and "spawn" not in pts:
        err(pre + " points.spawn missing")
    for name, p in pts.items():
        if name.startswith("_"):
            continue
        if not walk(p) or W.cell(p) not in comp:
            err(pre + " point %s %s not on reachable ground" % (name, p))

    town = a.get("town", aid if kind == "town" else None)
    for d in ar.get("doors", []):
        if not walk(d["at"]) or not reach(d["at"]):
            err(pre + " door %s %s not reachable" % (d["id"], d["at"]))
        if d.get("dojo"):
            if dojo_town.get(town) != d["dojo"] or town == "suiren":
                err(pre + " dojo door %s not allowed here" % d["dojo"])
    if town in dojo_town and town != "suiren" and not any(d.get("dojo") == dojo_town[town] for d in ar.get("doors", [])):
        err(pre + " dojo town without its dojo door")
    for n in ar.get("harvest_nodes", []):
        if n["site"] not in site_town:
            err(pre + " harvest node site %s unknown" % n["site"])
            continue
        node_count[n["site"]] += 1
        if site_town[n["site"]] != town:
            err(pre + " harvest node %s belongs to town %s" % (n["site"], site_town[n["site"]]))
        if not walk(n["at"]) or not reach(n["at"]):
            err(pre + " harvest node %s %s not reachable" % (n["site"], n["at"]))
    for l in ar.get("launch", []):
        if not walk(l["at"]) or not reach(l["at"]):
            err(pre + " launch %s not reachable" % l["at"])
    for d in ar.get("docks", []):
        if not walk(d["at"]) or not reach(d["at"]):
            err(pre + " dock %s not reachable" % d["at"])
        c = W.cell(d["at"])
        if not any(0 <= c[0] + dx < w and 0 <= c[1] + dy < h and grid[c[1] + dy][c[0] + dx] == "~" for dx in (-2, -1, 0, 1, 2) for dy in (-2, -1, 0, 1, 2)):
            err(pre + " dock %s has no water beside it" % d["at"])
    lv = a.get("level", [1, 99])
    for wd in ar.get("wilds", []):
        if wd["species"] not in species:
            err(pre + " wild species %s unknown" % wd["species"])
        if not walk(wd["at"]) or not reach(wd["at"], 2):
            err(pre + " wild %s at %s not on reachable ground" % (wd["species"], wd["at"]))
        if not (lv[0] <= wd.get("level", 0) <= lv[1]):
            err(pre + " wild %s level %s outside %s" % (wd["species"], wd.get("level"), lv))
    for pk in ar.get("packs", []):
        for s in pk["species"]:
            if s not in species:
                err(pre + " pack species %s unknown" % s)
        if not walk(pk["at"]) or not reach(pk["at"], 2):
            err(pre + " pack at %s not reachable" % pk["at"])
        if not (lv[0] <= pk.get("level", 0) <= lv[1]):
            err(pre + " pack level %s outside %s" % (pk.get("level"), lv))
    for v in ar.get("vistas", []):
        x, y, rw, rh = v["rect"]
        if not any((i, j) in comp for j in range(int(y), int(y + rh)) for i in range(int(x), int(x + rw))):
            err(pre + " vista %s not reachable" % v["id"])
    for s in ar.get("signs", []):
        if not reach(s["at"], 2):
            err(pre + " sign %s at %s not near reachable ground" % (s.get("text"), s["at"]))
    arenas = ar.get("arenas", [])
    if not arenas:
        err(pre + " no arenas")
    for ae in arenas:
        x, y, rw, rh = ae["rect"]
        minw, minh = (12, 5) if ar.get("scene") else ((16, 10) if kind == "town" else (20, 12))
        if rw < minw or rh < minh:
            err(pre + " arena %s smaller than %dx%d" % (ae["id"], minw, minh))
        cells = [(i, j) for j in range(int(y), int(y + rh)) for i in range(int(x), int(x + rw)) if 0 <= i < w and 0 <= j < h]
        good = sum(1 for c in cells if grid[c[1]][c[0]] in W.WALK and c not in blk)
        if good < 0.9 * rw * rh:
            err(pre + " arena %s only %d%% open walkable" % (ae["id"], 100 * good // max(1, rw * rh)))
        if not any(c in comp for c in cells):
            err(pre + " arena %s not reachable" % ae["id"])
    if not ar.get("vistas"):
        err(pre + " no vistas")
    if kind == "town" and not ar.get("scene") and n_col < 1:
        err(pre + " town without a colossal landmark")
    stats.append((aid, w, h, n_props, n_scatter, n_props + n_scatter, n_lit, len(ar.get("wilds", [])), len(ar.get("packs", [])), len(arenas), len(ar.get("vistas", [])), n_col))


if __name__ == "__main__":
    sys.exit(main())
