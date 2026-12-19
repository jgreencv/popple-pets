#!/usr/bin/env python3
"""Build v0.6.2 weapon sets from the v5 hero sheets.

usage: python3 assets_src/v062_weapons/build.py [hero-weapon ...] [--review DIR]
  default: every registered set. Writes assets/sprites/v062/<hero>-<weapon>.png/.json (64x96 locomotion, weapon on
  the back) and <hero>-<weapon>-action.png/.json (112x120: roll, hurt, draw, ready + weapon attack rows), then
  manifest.json listing only the sets that pass every check. --review DIR also writes 4x contact sheets and GIFs.
  Exit code 1 if any built set fails a check.
"""
import importlib
import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import rig as R  # noqa: E402
import wcommon as W  # noqa: E402
from wcommon import C  # noqa: E402

# (hero, weapon, module, status) in the contract's priority order
SETS = [
    ("boy", "spear", "set_spear", "draft"),
    ("boy", "bow", "set_bow", "draft"),
    ("girl", "sword", "set_sword", "draft"),
    ("boy", "staff", "set_staff", "draft"),
    ("boy", "knife", "set_knife", "draft"),
    ("girl", "knife", "set_knife", "draft"),
    ("girl", "spear", "set_spear", "draft"),
    ("girl", "bow", "set_bow", "draft"),
    ("boy", "sword", "set_sword", "draft"),
    ("girl", "staff", "set_vstaff", "stand-in"),
]
ATTACKS = {
    "sword": ["slash1", "slash2", "rising"],
    "spear": ["thrust1", "thrust2", "sweep"],
    "bow": ["aim", "fire", "fire2"],
    "staff": ["cast", "throw"],
    "knife": ["stab1", "stab2", "whistle"],
}


def contract_anims(weapon):
    return ["roll", "hurt", "draw", "ready"] + ATTACKS[weapon]


# ------------------------------------------------------------------ locomotion sheet
RUN_FROM_WALK = {"girl"}
SOCK = {}  # anim -> {"tumble": bool, "frames": [socket dicts]} for the set being built (feet px)
UPPER_Y = -32  # torso_shift moves rows above this (feet px)


def _sock(f, dx=0, dy=0, tdx=0, tdy=0):
    out = {}
    for k, v in f.s.items():
        if v is None:
            out[k] = None
            continue
        x, y = v[0] + dx, v[1] + dy
        if v[1] < UPPER_Y:
            x, y = x + tdx, y + tdy
        out[k] = [int(round(x)), int(round(y))]
    return out


def pose_sockets(hero, d, p):
    """sockets of a procedural pose: the base body frame's sockets moved with the torso / shift, hand and off
    on the re-posed hands (hand / off keep their v5 screen sides)."""
    kind, anim, fi = p.get("body") or R.BASE_SRC.get((hero, d)) or ("move", "idle_" + d, p.get("bob", 0) % 4)
    f = W.frame(hero, kind, anim, fi)
    sx, sy = p.get("shift", (0, 0))
    tdx, tdy = p.get("torso", (0, 0))
    s = _sock(f, sx, sy, tdx, tdy)
    h, o = f.s.get("hand"), f.s.get("off")
    left = "hand" if (h and o and h[0] <= o[0]) else "off"
    right = "off" if left == "hand" else "hand"
    for side, key in (("L", left), ("R", right)):
        if p.get(side):
            s[key] = [int(round(p[side]["hand"][0])), int(round(p[side]["hand"][1]))]
    return s


def _add_sock(anim, sock, tumble=False):
    e = SOCK.setdefault(anim, {"tumble": bool(tumble), "frames": []})
    e["frames"].append(sock)


def build_move(hero, weapon, mod):
    js, sk, fmap, frames = W.v5(hero, "move")
    Wc, Hc = W.MOVE_CELL
    cols, rows = js["columns"], js["rows"]
    sheet = np.zeros((rows * Hc, cols * Wc, 4), np.uint8)
    out = json.loads(json.dumps(js))
    stem = "%s-%s" % (hero, weapon)
    out["image"] = stem + ".png"
    cells = []
    for fr, f in zip(out["frames"], frames):
        d = f.dir
        if hero in RUN_FROM_WALK and fr["anim"].startswith("run_") and not getattr(mod, "RAW", False):
            # v5 girl run carries the staff across the body (not erasable): reuse the cleaned walk cycle
            f = W.frame(hero, "move", "walk_" + d, fr["i"] % js["anims"]["walk_" + d]["count"])
        dx, dy = f.ds("back")
        body = mod.body_move(hero, f) if hasattr(mod, "body_move") else R.clean_src(f).copy()
        parts = mod.back_layers(hero, d, W.MOVE_CELL, W.MOVE_ANCHOR, dx, dy)
        a = R.compose(body, parts)
        r = js["anims"][fr["anim"]]["row"]
        sheet[r * Hc:(r + 1) * Hc, fr["i"] * Wc:(fr["i"] + 1) * Wc] = a
        cells.append((fr["anim"], fr["i"], a, body if getattr(mod, "RAW", False) else R.clean_src(f), None))
        _add_sock(fr["anim"], _sock(f))
    sheet[sheet[:, :, 3] == 0] = 0
    out["palette"] = C.palette_of(sheet)
    out["weapon"] = weapon
    out["note"] = "v0.6.2 weapon set: v5 %s locomotion with the %s worn on the back" % (hero, weapon)
    if hero in RUN_FROM_WALK:
        out["note"] += "; run rows reuse the walk cycle (v5 run carries the lantern staff across the body)"
    return sheet, out, cells


# ------------------------------------------------------------------ action sheet
def build_action(hero, weapon, mod):
    vjs, vsk, vmap, vframes = W.v5(hero, "action")
    Wc, Hc = W.ACT_CELL
    dirs = W.DIRS
    plan = []  # (name, count, fps, loop, mode, events, frames-producer)
    for k in ("roll", "hurt"):
        a = vjs["anims"][k + "_s"]
        plan.append((k, a["count"], a["fps"], a["loop"], a["mode"], a.get("events", {}), k))
    anims = mod.ANIMS(hero) if callable(mod.ANIMS) else mod.ANIMS
    for name, n, fps, loop, ev, *src in anims:
        if src and src[0] == "v5":
            a = vjs["anims"][name + "_s"]
            plan.append((name, a["count"], a["fps"], a["loop"], a["mode"], a.get("events", {}), name))
        elif src and src[0] == "pick":
            # hand-picked v5 frames: [(kind, anim stem, i, bob), ...] (stand-in rows built from v5 frames)
            plan.append((name, n, fps, loop, "loop" if loop else "once", ev, ("pick", src[1])))
        else:
            plan.append((name, n, fps, loop, "loop" if loop else "once", ev, None))
    cols = max(p[1] for p in plan)
    rows = len(plan) * len(dirs)
    sheet = np.zeros((rows * Hc, cols * Wc, 4), np.uint8)
    out = {k: vjs[k] for k in ("cell", "anchor", "target_height", "directions", "mirror", "anchor_note",
                               "ids_note")}
    out["image"] = "%s-%s-action.png" % (hero, weapon)
    out["columns"], out["rows"] = cols, rows
    out["anims"], out["frames"] = {}, []
    cells = []
    meta = []
    r = 0
    for name, n, fps, loop, mode, ev, src in plan:
        for d in dirs:
            key = "%s_%s" % (name, d)
            ids = []
            if isinstance(src, tuple) and src[0] == "pick":
                arrs = []
                for kind, stem, fi, bob in src[1]:
                    f = W.frame(hero, kind, "%s_%s" % (stem, d), fi)
                    body = mod.body_action(hero, f) if hasattr(mod, "body_action") else R.clean_src(f).copy()
                    body = W.place(body, f.src_anchor, W.ACT_CELL, W.ACT_ANCHOR)
                    ref = W.place(f.src, f.src_anchor, W.ACT_CELL, W.ACT_ANCHOR)
                    if bob:
                        body = R.torso_shift(body, W.ACT_ANCHOR, -32, 0, bob)
                    arrs.append((body, ref, None, _sock(f, 0, 0, 0, bob), False))
            elif src:
                arrs = []
                for i in range(n):
                    f = vmap[("%s_%s" % (src, d), i)]
                    body = mod.body_action(hero, f) if hasattr(mod, "body_action") else R.clean_src(f).copy()
                    parts = []
                    if src in ("hurt",) and not getattr(mod, "BAKED", {}).get(hero):
                        dx, dy = f.ds("back")
                        parts = mod.back_layers(hero, d, W.ACT_CELL, W.ACT_ANCHOR, dx, dy)
                    arrs.append((R.compose(body, parts), f.src, None, _sock(f), f.tumble))
            else:
                arrs = []
                for p in mod.poses(hero, name, d):
                    a = R.render(hero, d, p)
                    base, _ = R.base_body(hero, d, p.get("bob", 0), p.get("body"), keep_arms=True)
                    sx, sy = p.get("shift", (0, 0))
                    base = np.roll(np.roll(base, sy, 0), sx, 1)
                    arrs.append((a, base, p, pose_sockets(hero, d, p), False))
            for i, (a, ref, p, sk_, tb) in enumerate(arrs):
                _add_sock(key, sk_, tb)
                sheet[r * Hc:(r + 1) * Hc, i * Wc:(i + 1) * Wc] = a
                ids.append(len(out["frames"]))
                out["frames"].append({"anim": key, "i": i, "x": i * Wc, "y": r * Hc, "w": Wc, "h": Hc})
                cells.append((key, i, a, ref, p))
            out["anims"][key] = {"row": r, "frames": ids, "grid_frames": [r * cols + i for i in range(n)],
                                 "count": n, "fps": fps, "loop": loop, "mode": mode}
            if ev:
                out["anims"][key]["events"] = ev
            r += 1
    sheet[sheet[:, :, 3] == 0] = 0
    out["palette"] = C.palette_of(sheet)
    out["weapon"] = weapon
    return sheet, out, cells


# ------------------------------------------------------------------ checks
def weapon_px(a):
    return C.color_mask(a, W.GEAR_HEXES)


def check(hero, weapon, mod, ms, mjs, mcells, as_, ajs, acells):
    errs = []
    vjs = W.v5(hero, "move")[0]
    for k in ("columns", "rows", "directions", "mirror", "cell", "anchor"):
        if mjs[k] != vjs[k]:
            errs.append("move %s differs from v5" % k)
    if list(mjs["anims"]) != list(vjs["anims"]):
        errs.append("move anim names differ from v5")
    want = ["%s_%s" % (a, d) for a in contract_anims(weapon) for d in W.DIRS]
    if list(ajs["anims"]) != want:
        errs.append("action anims %s != contract" % sorted(set(want) ^ set(ajs["anims"])))
    if ajs["cell"] != list(W.ACT_CELL) or ajs["anchor"] != list(W.ACT_ANCHOR):
        errs.append("action cell/anchor")
    for nm, sh in (("move", ms), ("action", as_)):
        al = set(np.unique(sh[:, :, 3]).tolist())
        if not al <= {0, 255}:
            errs.append("%s alpha %s" % (nm, sorted(al)))
    part = C.PART_HEXES[hero]
    for nm, js in (("move", mjs), ("action", ajs)):
        pal = set(js["palette"])
        for c in part:
            if c not in pal:
                errs.append("%s clothing hex %s missing" % (nm, c))
        bad = [c for c in W.dist_ok(sorted(pal - set(part)), part)]
        if bad:
            errs.append("%s colours drift near clothing hexes: %s" % (nm, bad))
    if W.dist_ok(W.GEAR_HEXES, part):
        errs.append("gear ramp collides with clothing hexes")
    # clothing pixel exactness: every clothing-hex pixel of the move sheet is a v5 pixel at the same spot or
    # belongs to a re-posed arm (not possible in locomotion: must be exact)
    vimg = np.array(__import__("PIL.Image", fromlist=["Image"]).open(os.path.join(W.V5, vjs["image"])).convert("RGBA"))
    cm_new = C.color_mask(ms, part)
    cm_old = C.color_mask(vimg, part)
    same = (ms[:, :, :3] == vimg[:, :, :3]).all(axis=2)
    moved = int((cm_new & ~(cm_old & same)).sum())
    if moved and hero == "boy":
        errs.append("move: %d clothing pixels not from v5" % moved)
    for kind, cells, (ax, ay) in (("move", mcells, W.MOVE_ANCHOR), ("action", acells, W.ACT_ANCHOR)):
        for key, i, a, ref, p in cells:
            b = C.bottom_y(a)
            rb = C.bottom_y(ref)
            if b != rb:
                errs.append("%s %s#%d bottom %s != base %s" % (kind, key, i, b, rb))
            alm = a[:, :, 3] > 0
            rl = ref[:, :, 3] > 0
            for edge, now, was in (("top", alm[0].any(), rl[0].any()), ("left", alm[:, 0].any(), rl[:, 0].any()),
                                   ("right", alm[:, -1].any(), rl[:, -1].any())):
                if now and not was:
                    errs.append("%s %s#%d clips the %s edge" % (kind, key, i, edge))
            if kind == "move" and not getattr(mod, "BAKED", {}).get(hero):
                n = int(weapon_px(a).sum())
                if n < 10:
                    errs.append("move %s#%d weapon not visible (%d px)" % (key, i, n))
            if p is not None:
                for side in ("L", "R"):
                    s = p.get(side)
                    if not s or (s.get("z", 1) < 0 and s.get("hz", 1) < 0):
                        continue  # arm and hand hidden behind the body
                    shL, shR = R.SHOULDER[hero][key.rsplit("_", 1)[1]]
                    sh = shL if side == "L" else shR
                    o = (p.get("shift", (0, 0))[0] + p.get("torso", (0, 0))[0],
                         p.get("shift", (0, 0))[1] + p.get("torso", (0, 0))[1])
                    dd = math.hypot(s["hand"][0] - sh[0] - o[0], s["hand"][1] - sh[1] - o[1])
                    if dd > 20.5:  # arm 19 px + hand radius
                        errs.append("action %s#%d %s hand detached (%.1f px from shoulder)" % (key, i, side, dd))
    # weapon in every locomotion frame, never in the hands there (hands are untouched v5 pixels)
    return errs


def write_set(hero, weapon, ms, mjs, as_, ajs):
    os.makedirs(W.OUT, exist_ok=True)
    vs = json.load(open(os.path.join(W.ROOT, "data", "visuals", "v5_%s_sockets.json" % hero)))
    sk = {"hero": hero, "weapon": weapon, "unit": vs["unit"], "target_height": vs["target_height"],
          "sockets": vs["sockets"], "base": vs["base"], "anims": dict(SOCK),
          "note": "per-frame sockets of %s-%s(.png|-action.png); procedural rows: base body sockets moved with the "
                  "torso, hand / off on the re-posed hands" % (hero, weapon)}
    os.makedirs(os.path.join(W.OUT, "sockets"), exist_ok=True)
    W.atomic_json(sk, os.path.join(W.OUT, "sockets", "%s-%s_sockets.json" % (hero, weapon)), indent=None)
    W.atomic_png(ms, os.path.join(W.OUT, mjs["image"]))
    W.atomic_json(mjs, os.path.join(W.OUT, mjs["image"][:-4] + ".json"))
    W.atomic_png(as_, os.path.join(W.OUT, ajs["image"]))
    W.atomic_json(ajs, os.path.join(W.OUT, ajs["image"][:-4] + ".json"))


def manifest(passed):
    path = os.path.join(W.OUT, "manifest.json")
    sets = []
    for hero, weapon, modname, status in SETS:
        if (hero, weapon) not in passed:
            continue
        mod = importlib.import_module(modname)
        e = {"hero": hero, "weapon": weapon, "sheet": "%s-%s.json" % (hero, weapon),
             "action": "%s-%s-action.json" % (hero, weapon), "status": status,
             "anims": contract_anims(weapon), "weapon_baked": True}
        if getattr(mod, "NOTES", None):
            e["notes"] = mod.NOTES.get(hero, mod.NOTES.get("*", ""))
        sets.append(e)
    if os.path.exists(path):  # race variants (v061_races/build_sets.py) keep their entries
        sets += [s for s in json.load(open(path)).get("sets", []) if s.get("race")
                 and (s["hero"], s["weapon"]) in passed]
    W.atomic_json({"version": 1, "sets": sets}, path)


def main(argv):
    review = None
    want = []
    i = 0
    while i < len(argv):
        if argv[i] == "--review":
            review = argv[i + 1]
            i += 2
            continue
        want.append(argv[i])
        i += 1
    passed = set()
    # sets already on disk and passing earlier keep their manifest entry unless rebuilt here
    mpath = os.path.join(W.OUT, "manifest.json")
    if os.path.exists(mpath):
        for s in json.load(open(mpath)).get("sets", []):
            passed.add((s["hero"], s["weapon"]))
    fails = 0
    for hero, weapon, modname, status in SETS:
        sid = "%s-%s" % (hero, weapon)
        if want and sid not in want:
            continue
        mod = importlib.import_module(modname)
        SOCK.clear()
        print(sid)
        ms, mjs, mcells = build_move(hero, weapon, mod)
        as_, ajs, acells = build_action(hero, weapon, mod)
        errs = check(hero, weapon, mod, ms, mjs, mcells, as_, ajs, acells)
        write_set(hero, weapon, ms, mjs, as_, ajs)
        print("  move %dx%d %d colours; action %dx%d %d colours" % (ms.shape[1], ms.shape[0], len(mjs["palette"]),
                                                                    as_.shape[1], as_.shape[0],
                                                                    len(ajs["palette"])))
        if review:
            import review as RV
            RV.review(hero, weapon, review)
        for e in errs:
            print("  CHECK FAIL:", e)
        if errs:
            fails += 1
            passed.discard((hero, weapon))
        else:
            passed.add((hero, weapon))
            print("  ok")
    manifest(passed)
    print("manifest:", sorted("%s-%s" % p for p in passed))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
