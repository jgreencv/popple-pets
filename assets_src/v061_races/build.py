#!/usr/bin/env python3
"""Build v0.6.1 race sheets from the v5 hero sheets.

usage: python3 assets_src/v061_races/build.py [race ...] [--hero boy|girl]
  races: yomayu iwabe sagiri rillkin (default: all). Writes assets/sprites/v061/<hero>-<race>[-action].png/.json,
  sockets/v5_<hero>_<race>_sockets.json and manifest.json (a race is listed only when both heroes are built
  and pass the checks). Exits non-zero if any check fails.
"""
import importlib
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import common as C  # noqa: E402
import roll  # noqa: E402

ORDER = ["yomayu", "iwabe", "sagiri", "rillkin"]


def build(race, hero):
    mod = importlib.import_module(race)
    errs = []
    sock_frames = {}
    base = None
    for kind in C.KINDS:
        src_js, src_sk, frames = C.load_v5(hero, kind)
        cell, anchor = mod.CELLS[kind]
        arrs = []
        for f in frames:
            a, s = roll.frame(mod, f) if f.anim.startswith("roll_") else mod.frame(f)
            assert a.shape[:2] == (cell[1], cell[0]), (race, f.anim, a.shape)
            a[a[:, :, 3] < 255] = 0
            arrs.append(a)
            sock_frames.setdefault(f.anim, []).append(s)
            if kind == "move" and f.base_anim == "idle" and f.i == 0:
                base = base or {}
                base[f.dir] = mod.base_sockets(f.sbase, f.dir) if not hasattr(mod, "base_from_frame") \
                    else mod.base_from_frame(f)
        sheet, js = C.write_sheet(race, hero, kind, src_js, arrs, cell, anchor, mod.TARGET_HEIGHT)
        rule = getattr(mod, "baseline", lambda f, want: want)
        e = C.check_sheet(race, hero, kind, src_js, js, sheet, arrs, frames, mod.ramp_hexes(hero), rule)
        errs += ["%s %s %s: %s" % (race, hero, kind, x) for x in e]
        print("  %s-%s %s: %d frames, %d colours, %dx%d" % (hero, race, kind, len(arrs), len(js["palette"]),
                                                           sheet.shape[1], sheet.shape[0]))
    for name, fr in sock_frames.items():
        if len(fr) != len(src_sk["anims"][name]["frames"]):
            errs.append("%s %s sockets %s count" % (race, hero, name))
    missing = set(src_sk["anims"]) - set(sock_frames)
    if missing:
        errs.append("%s %s sockets missing %s" % (race, hero, sorted(missing)))
    C.write_sockets(race, hero, src_sk, sock_frames, base, mod.TARGET_HEIGHT)
    return errs


def manifest_entry(race, hero):
    mod = importlib.import_module(race)
    sid = "v5_%s_%s" % (hero, race)
    return sid, {
        "id": sid, "hero": hero, "race": race,
        "sheets": ["%s-%s.png" % (hero, race), "%s-%s-action.png" % (hero, race)],
        "cells": [list(mod.CELLS["move"][0]), list(mod.CELLS["action"][0])],
        "anchors": [list(mod.CELLS["move"][1]), list(mod.CELLS["action"][1])],
        "target_height": mod.TARGET_HEIGHT, "height_px": mod.HEIGHT_PX,
        "sockets": "sockets/v5_%s_%s_sockets.json" % (hero, race),
        "traits_baked": True, "status": mod.STATUS,
    }


def complete(race, hero):
    stems = ["%s-%s" % (hero, race), "%s-%s-action" % (hero, race)]
    files = [os.path.join(C.OUT, s + e) for s in stems for e in (".png", ".json")]
    files.append(os.path.join(C.OUT, "sockets", "v5_%s_%s_sockets.json" % (hero, race)))
    return all(os.path.exists(p) for p in files)


def main(argv):
    heroes = list(C.HEROES)
    races = []
    i = 0
    while i < len(argv):
        if argv[i] == "--hero":
            heroes = [argv[i + 1]]
            i += 2
            continue
        races.append(argv[i])
        i += 1
    races = races or ORDER
    all_errs = []
    entries, drops = {}, []
    for race in races:
        errs = []
        for hero in heroes:
            print("%s / %s" % (race, hero))
            errs += build(race, hero)
        all_errs += errs
        if not errs and all(complete(race, h) for h in C.HEROES):
            for h in C.HEROES:
                sid, e = manifest_entry(race, h)
                entries[sid] = e
        elif errs:
            drops += ["v5_%s_%s" % (h, race) for h in C.HEROES]
    C.update_manifest(entries, drops)
    for e in all_errs:
        print("CHECK FAIL:", e)
    print("ok" if not all_errs else "%d check failures" % len(all_errs))
    return 1 if all_errs else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
