#!/usr/bin/env python3
"""Check the region 1 (Hunto) story data in data/story/hunto/.

Run from the repo root:  python3 tools/story/check_hunto.py
Checks that every file parses, that lines are [speaker, text] pairs, and that the
ids the files point at (cast, towers, Divinities, species, classes, cutscenes)
exist. Story lane only; it reads nothing outside data/.
"""
import json
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
HUNTO = os.path.join(ROOT, "data", "story", "hunto")
errors = []


def load(name):
    path = os.path.join(HUNTO, name)
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except Exception as e:  # noqa: BLE001
        errors.append(f"{name}: does not parse ({e})")
        return {}


def check_lines(where, lines):
    if isinstance(lines, str):
        return  # a pointer such as "act1.json ..."
    if not isinstance(lines, list):
        errors.append(f"{where}: lines must be a list")
        return
    for i, line in enumerate(lines):
        ok = isinstance(line, list) and len(line) == 2 and all(isinstance(x, str) for x in line)
        if not ok:
            errors.append(f"{where}[{i}]: a line must be [speaker, text]")
        elif not line[1].strip():
            errors.append(f"{where}[{i}]: empty text")


def walk_lines(where, node):
    if isinstance(node, dict):
        for k, v in node.items():
            if k in ("lines", "pre", "post", "before_lines", "after_lines", "added_lines",
                     "grant_line", "rest_line", "post_win", "post_lose"):
                check_lines(f"{where}.{k}", v)
            else:
                walk_lines(f"{where}.{k}", v)
    elif isinstance(node, list):
        for i, v in enumerate(node):
            walk_lines(f"{where}[{i}]", v)


cast = load("cast.json")
roads = load("class_roads.json")
towers = load("towers.json")
div = load("divinity.json")
cuts = load("cutscenes.json")
outline = load("outline.json")
modes = load("story_mode.json")

for name, data in (("cast", cast), ("class_roads", roads), ("towers", towers), ("divinity", div),
                   ("cutscenes", cuts), ("outline", outline), ("story_mode", modes)):
    walk_lines(name, data)

species = {f[:-5] for f in os.listdir(os.path.join(ROOT, "data", "species")) if f.endswith(".tres")}
classes = {f[:-5] for f in os.listdir(os.path.join(ROOT, "data", "classes")) if f.endswith(".tres")}
new_classes = set(roads.get("evolutions_new", {})) - {"_doc"}

wardens = {w["id"]: w for w in cast.get("tower_wardens", {}).get("list", [])}
captains = {c["id"]: c for c in cast.get("thread_captains", {}).get("list", [])}
masters = {m["id"] for m in cast.get("class_masters", [])}
divs = {d["id"]: d for d in div.get("list", [])}
tower_ids = {t["id"] for t in towers.get("towers", [])}
scene_ids = {s["id"] for s in cuts.get("scenes", [])}

# species
for s in cast.get("rival", {}).get("starter", {}).values():
    if s not in species:
        errors.append(f"cast.rival.starter: unknown species '{s}'")
for r in roads.get("roads", []):
    for s in r.get("wilds", []):
        if s not in species:
            errors.append(f"class_roads.{r['id']}.wilds: unknown species '{s}'")

# class dojos
paths = set(roads.get("path_ids", {})) - {"_note"}
for d in roads.get("class_dojos", []):
    if d["path"] not in paths:
        errors.append(f"class_roads.{d['id']}: unknown path {d['path']}")
    if d["master"] not in masters:
        errors.append(f"class_roads.{d['id']}: master '{d['master']}' not in cast.class_masters")
    halls = d.get("halls", [])
    if len(halls) != 4:
        errors.append(f"class_roads.{d['id']}: needs 4 halls (4 classes per path per region), has {len(halls)}")
    for h in halls:
        spec = h["teaches"]["class"]
        for cid in re.split(r"\|", spec):
            cid = cid.replace("{weapon}", "sword")
            if cid not in classes and cid not in new_classes:
                errors.append(f"class_roads.{d['id']}.{h['id']}: unknown class '{cid}'")

# towers
if len(tower_ids) != 4:
    errors.append(f"towers: region 1 needs 4 towers, has {len(tower_ids)}")
for t in towers.get("towers", []):
    if t["warden"] not in wardens:
        errors.append(f"towers.{t['id']}: warden '{t['warden']}' not in cast")
    if t["captain"] not in captains:
        errors.append(f"towers.{t['id']}: captain '{t['captain']}' not in cast")
    if t["divinity"] not in divs:
        errors.append(f"towers.{t['id']}: divinity '{t['divinity']}' not in divinity.json")
    if [f["n"] for f in t.get("floors", [])] != [1, 2, 3, 4, 5]:
        errors.append(f"towers.{t['id']}: floors should be 1 to 5")
    for need in t.get("requires", {}).get("towers", []):
        if need not in tower_ids:
            errors.append(f"towers.{t['id']}.requires: unknown tower '{need}'")
for w in wardens.values():
    if w["tower"] not in tower_ids or w["divinity"] not in divs:
        errors.append(f"cast.tower_wardens.{w['id']}: bad tower or divinity")
for d in divs.values():
    if d["tower"] not in tower_ids or d["warden"] not in wardens:
        errors.append(f"divinity.{d['id']}: bad tower or warden")

# tower bosses and rare Popples
boxes = {b["boss"] for b in towers.get("rules", {}).get("gear_set", {}).get("boxes", [])}
for t in towers.get("towers", []):
    for s in t.get("rare_popples", []):
        if s not in species:
            errors.append(f"towers.{t['id']}.rare_popples: unknown species '{s}'")
    boss = t.get("boss")
    if boss and boss["id"] not in boxes:
        errors.append(f"towers.{t['id']}: boss '{boss['id']}' has no set box in rules.gear_set")
for need in ("cs_boss_rumble", "cs_boss_appears", "cs_pale_keep_arrival", "cs_make_believe_crown"):
    if need not in scene_ids:
        errors.append(f"cutscenes: missing {need}")

# cutscenes referenced from the outline
for ch in outline.get("chapters", []):
    for b in ch.get("beats", []):
        for ref in (b.get("id", ""), b.get("then", "")):
            m = re.match(r"cutscene:(\w+)", ref)
            if m:
                sid = m.group(1)
                if sid.endswith("_"):
                    continue
                if sid not in scene_ids and not any(s.startswith(sid) for s in scene_ids):
                    errors.append(f"outline.{ch['id']}: cutscene '{sid}' not in cutscenes.json")
for p in paths:
    if f"cs_first_weapon_{p}" not in scene_ids:
        errors.append(f"cutscenes: missing cs_first_weapon_{p}")
for need in ("cs_first_popple", "cs_lantern_map", "cs_towers_rise", "cs_divinity_get"):
    if need not in scene_ids:
        errors.append(f"cutscenes: missing {need}")

if errors:
    print("check_hunto: FAIL")
    for e in errors:
        print("  -", e)
    sys.exit(1)

n_lines = 0


def count(node):
    global n_lines
    if isinstance(node, list) and node and all(isinstance(x, list) and len(x) == 2 and all(isinstance(y, str) for y in x) for x in node):
        n_lines += len(node)
    elif isinstance(node, dict):
        for v in node.values():
            count(v)
    elif isinstance(node, list):
        for v in node:
            count(v)


for data in (cast, roads, towers, div, cuts, outline, modes):
    count(data)
print(f"check_hunto: OK  ({len(scene_ids)} cutscenes, {len(tower_ids)} towers, "
      f"{len(divs)} Divinities, {sum(len(d['halls']) for d in roads['class_dojos'])} class halls, {n_lines} lines)")
