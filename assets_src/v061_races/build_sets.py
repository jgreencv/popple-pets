#!/usr/bin/env python3
"""Race variants of the v0.6.2 weapon sets: the same race transforms as build.py, fed with a weapon set
(assets/sprites/v062/<hero>-<weapon>[-action].png/.json + sockets/<hero>-<weapon>_sockets.json) instead of the
plain v5 sheets. Weapon pixels are part of the frame and go through the body transform with it.

usage: python3 assets_src/v061_races/build_sets.py [hero-weapon ...] [--race r ...]
  default: every set in assets/sprites/v062/manifest.json x yomayu sagiri iwabe rillkin.
  Writes assets/sprites/v062/<hero>-<weapon>-<race>[-action].png/.json and
  sockets/<hero>-<weapon>-<race>_sockets.json, then adds the passing combinations to v062/manifest.json
  ("race": id); failing ones are removed from it and listed.
"""
import copy
import importlib
import json
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import common as C  # noqa: E402
import roll  # noqa: E402

SETS_DIR = os.path.join(C.ROOT, "assets", "sprites", "v062")
RACES = ["yomayu", "sagiri", "iwabe", "rillkin"]
LOCK = {"sagiri": {"sword", "spear", "bow"}, "rillkin": {"knife"}, "iwabe": {"staff"}, "yomayu": {"staff"}}
MAX_COLOURS = 80  # weapon ramps + race ramps on top of the 32-colour v5 hero palettes


def load_set(hero, weapon, kind):
    stem = "%s-%s" % (hero, weapon) + ("" if kind == "move" else "-action")
    js = json.load(open(os.path.join(SETS_DIR, stem + ".json")))
    img = np.array(Image.open(os.path.join(SETS_DIR, js["image"])).convert("RGBA"))
    sk = json.load(open(os.path.join(SETS_DIR, "sockets", "%s-%s_sockets.json" % (hero, weapon))))
    frames = []
    for fr in js["frames"]:
        a = sk["anims"][fr["anim"]]
        cell = img[fr["y"]:fr["y"] + fr["h"], fr["x"]:fr["x"] + fr["w"]].copy()
        d = fr["anim"].rsplit("_", 1)[1]
        frames.append(C.Frame(hero, kind, fr["anim"], fr["i"], js["anims"][fr["anim"]]["count"], cell,
                              tuple(js["anchor"]), a["frames"][fr["i"]], sk["base"][d], a["tumble"]))
    return js, sk, frames


def write_sheet(stem, src_js, arrs, cell, anchor, target_height, race):
    W, H = cell
    cols, rows = src_js["columns"], src_js["rows"]
    sheet = np.zeros((rows * H, cols * W, 4), np.uint8)
    js = json.loads(json.dumps(src_js))
    js["image"] = stem + ".png"
    js["cell"] = [W, H]
    js["anchor"] = list(anchor)
    js["target_height"] = target_height
    js["race"] = race
    for fr, a in zip(js["frames"], arrs):
        r = js["anims"][fr["anim"]]["row"]
        c = fr["i"]
        fr["x"], fr["y"], fr["w"], fr["h"] = c * W, r * H, W, H
        sheet[r * H:(r + 1) * H, c * W:(c + 1) * W] = a
    sheet[sheet[:, :, 3] == 0] = 0
    js["palette"] = C.palette_of(sheet)
    C._atomic_png(Image.fromarray(sheet), os.path.join(SETS_DIR, stem + ".png"))
    C._atomic_json(js, os.path.join(SETS_DIR, stem + ".json"))
    return sheet, js


sys.path.insert(0, os.path.join(C.ROOT, "assets_src", "v062_weapons"))
import wcommon as W  # noqa: E402

SABER_HEXES = ["#ebe4d9", "#f4e0b6", "#e6a960", "#f2d089"]  # the boy's v5 sword (rig.saber)


def check_r2(js, arrs, frames, anchor):
    """grid, hard alpha, grounded idle/walk/run feet on the anchor row, nothing touching a cell edge."""
    e = []
    ay = anchor[1]
    for a, f in zip(arrs, frames):
        al = a[:, :, 3]
        if ((al > 0) & (al < 255)).any():
            e.append("%s#%d semi-transparent" % (f.anim, f.i))
        op = al > 0
        if not op.any():
            e.append("%s#%d empty" % (f.anim, f.i))
            continue
        if op[0].any() or op[:, 0].any() or op[:, -1].any():
            e.append("%s#%d touches cell edge" % (f.anim, f.i))
        grounded = C.bottom_y(f.src) == f.src_anchor[1]
        if f.base_anim in ("idle", "walk", "run") and grounded and C.bottom_y(a) != ay:
            e.append("%s#%d feet row %d != %d" % (f.anim, f.i, C.bottom_y(a), ay))
    return e


def build(race, hero, weapon):
    mod = importlib.import_module(race)
    # weapon-aware transform hooks (off for the plain v0.6.1 race sheets)
    if hasattr(mod, "THIN"):
        mod.THIN = True
    import cuts
    cuts.PROTECT = list(W.GEAR_HEXES) + (SABER_HEXES if (hero, weapon) == ("boy", "sword") else [])
    if hasattr(mod, "KEEP_HEXES"):
        mod.KEEP_HEXES = list(W.GEAR_HEXES) + (SABER_HEXES if (hero, weapon) == ("boy", "sword") else [])
    import r2
    r2.KEEP = list(W.GEAR_HEXES) + (SABER_HEXES if (hero, weapon) == ("boy", "sword") else [])
    target = r2.TARGET.get(race, mod.TARGET_HEIGHT)
    errs = []
    sock_frames = {}
    base = {}
    src_sk = None
    for kind in C.KINDS:
        src_js, src_sk, frames = load_set(hero, weapon, kind)
        cell, anchor = r2.CELLS.get(race, mod.CELLS)[kind]
        arrs = []
        for f in frames:
            a, s = r2.frame(race, mod, copy.copy(f) if f.tumble else f, roll)
            assert a.shape[:2] == (cell[1], cell[0]), (race, f.anim, a.shape)
            arrs.append(a)
            sock_frames.setdefault(f.anim, []).append(s)
            if kind == "move" and f.base_anim == "idle" and f.i == 0:
                base[f.dir] = s
        stem = "%s-%s-%s" % (hero, weapon, race) + ("" if kind == "move" else "-action")
        sheet, js = write_sheet(stem, src_js, arrs, cell, anchor, target, race)
        e = check_r2(js, arrs, frames, anchor)
        if len(js["palette"]) > MAX_COLOURS:
            e.append("%d colours > %d" % (len(js["palette"]), MAX_COLOURS))
        errs += ["%s-%s-%s %s: %s" % (hero, weapon, race, kind, x) for x in e]
        print("  %s %s: %d frames, %d colours, %dx%d" % (stem, kind, len(arrs), len(js["palette"]),
                                                       sheet.shape[1], sheet.shape[0]))
    sk = json.loads(json.dumps(src_sk))
    sk["target_height"] = target
    sk["race"] = race
    sk["base"] = base
    for name, fr in sock_frames.items():
        sk["anims"][name]["frames"] = fr
    os.makedirs(os.path.join(SETS_DIR, "sockets"), exist_ok=True)
    C._atomic_json(sk, os.path.join(SETS_DIR, "sockets", "%s-%s-%s_sockets.json" % (hero, weapon, race)),
                   compact=True)
    return errs


def update_manifest(results):
    path = os.path.join(SETS_DIR, "manifest.json")
    man = json.load(open(path))
    base = {(s["hero"], s["weapon"]): s for s in man["sets"] if not s.get("race")}
    keep = [s for s in man["sets"] if not (s.get("race") and (s["hero"], s["weapon"], s["race"]) in results)]
    for (hero, weapon, race), (ok, errs) in results.items():
        if not ok:
            continue
        mod = importlib.import_module(race)
        import r2
        cl = r2.CELLS.get(race, mod.CELLS)
        b = base[(hero, weapon)]
        stem = "%s-%s-%s" % (hero, weapon, race)
        status = "draft" if b["status"] in ("final", "draft") else b["status"]
        keep.append({"hero": hero, "weapon": weapon, "race": race, "sheet": stem + ".json",
                     "action": stem + "-action.json", "sockets": "sockets/%s_sockets.json" % stem,
                     "status": status, "anims": b["anims"], "weapon_baked": True,
                     "cells": [list(cl["move"][0]), list(cl["action"][0])],
                     "anchors": [list(cl["move"][1]), list(cl["action"][1])],
                     "target_height": r2.TARGET.get(race, mod.TARGET_HEIGHT),
                     "notes": "r2 %s race redesign (v0.6.1 body transform + concept-sheet costume) over the %s-%s weapon set" % (race, hero, weapon)})
    order = {r: i for i, r in enumerate([None] + RACES)}
    keep.sort(key=lambda s: (order.get(s.get("race"), 9), s["hero"], s["weapon"]))
    man["sets"] = keep
    C._atomic_json(man, path)


def main(argv):
    want, races = [], []
    i = 0
    while i < len(argv):
        if argv[i] == "--race":
            races.append(argv[i + 1])
            i += 2
            continue
        want.append(argv[i])
        i += 1
    man = json.load(open(os.path.join(SETS_DIR, "manifest.json")))
    sets = [(s["hero"], s["weapon"]) for s in man["sets"] if not s.get("race")]
    sets.sort(key=lambda t: (t[0] != "boy", t[1]))
    if want:
        sets = [t for t in sets if "%s-%s" % t in want]
    races = races or RACES
    results = {}
    for race in races:
        for hero, weapon in sets:
            if weapon not in LOCK[race]:
                continue
            print("%s-%s / %s" % (hero, weapon, race))
            try:
                errs = build(race, hero, weapon)
            except Exception as ex:  # a transform that cannot handle a frame: leave the combination out
                errs = ["exception %r" % (ex,)]
            for e in errs:
                print("  CHECK FAIL:", e)
            results[(hero, weapon, race)] = (not errs, errs)
    update_manifest(results)
    bad = [k for k, v in results.items() if not v[0]]
    print("left out:", ["%s-%s-%s" % k for k in bad])
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
