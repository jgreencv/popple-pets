"""Bow set: bow + quiver on the back, draw, ready (bow low), aim (nock and draw to the cheek), fire, fire2.

Screen angles / vectors in feet px. The bow is held in the hero's left hand: screen-right arm in the front
views (s, se) and in ne / n, the far (screen-left, behind the torso) arm in e.
"""
import math

import rig as R
import wcommon as W

WEAPON = "bow"
H, DEPTH = 19, 6  # bow half length, limb curve

# worn: bow grip, bow axis tilt (the "f" vector of the strung bow, perpendicular to the limbs), quiver
MOUNT = {
    "boy": {
        "s": dict(G=(11, -60), f=(0.8, 0.6), z=-1, q=((-8, -44), (-15, -70)), qz=-1.1),
        "se": dict(G=(10, -60), f=(0.8, 0.6), z=-1, q=((-7, -44), (-14, -70)), qz=-1.1),
        "e": dict(G=(-15, -52), f=(0.97, -0.2), z=-1, q=((-6, -42), (-14, -68)), qz=-1.1),
        "ne": dict(G=(-2, -56), f=(0.75, 0.66), z=1, q=((6, -42), (13, -68)), qz=1.1),
        "n": dict(G=(-2, -56), f=(0.75, 0.66), z=1, q=((7, -42), (14, -68)), qz=1.1),
    },
}
STRAP = {"boy": {"s": ((-12, -55), (10, -34)), "se": ((-11, -55), (10, -35))}}
REST = {"boy": {"s": ((-16, -32), (15, -32)), "se": ((-14, -32), (13, -33)), "e": ((-5, -37), (0, -35)),
                "ne": ((-17, -33), (12, -33)), "n": ((-15, -32), (15, -32))}}

# per dir: bow arm side, aim vector, cheek point (string hand at full draw), layers, elbow preferences
DIRCFG = {
    "e": dict(bow="L", f=(1, -0.04), cheek=(6, -61), bz=0.5, baz=(-0.5, 0.6), saz=(1.0, 1.05),
              selbow=(-9, -56), bend="down"),
    "se": dict(bow="R", f=(1, 0.45), cheek=(1, -59), bz=0.5, baz=(1.0, 1.05), saz=(1.0, 1.05),
               selbow=(-16, -56), bend="down"),
    "s": dict(bow="R", f=(0.55, 1), cheek=(-2, -59), bz=0.5, baz=(1.0, 1.05), saz=(1.0, 1.05),
              selbow=(-18, -54), bend="down"),
    "ne": dict(bow="R", f=(1, -0.55), cheek=(-3, -60), bz=-1, baz=(-0.5, -0.4), saz=(1.0, 1.05),
               selbow=(-20, -52), bend="down"),
    "n": dict(bow="R", f=(0.2, -1), cheek=(-1, -62), bz=-1, baz=(-0.5, -0.4), saz=(-0.5, -0.45),
              selbow=(-20, -56), bend="out"),
}
# the girl's hat brim and face sit lower: draw to the chin in the front views so the arm stays under the face
CHEEK = {"girl": {"s": (1, -55), "se": (3, -55)}}
GRAB = {"s": "R", "se": "R", "e": "R", "ne": "R", "n": "R"}

NOTES = {"*": "procedural re-pose of v5 idle/slash bodies; roll is the v5 roll (bow not drawn while tumbling); "
              "the v5 hip sword is still baked into the locomotion, roll and hurt frames"}
ANIMS = [
    ("draw", 5, 16, False, {"note": "bow leaves the back into the left hand; play reversed to sheathe",
                            "armed_frame": 4}),
    ("ready", 4, 6, True, {}),
    ("aim", 5, 12, False, {"hold_frames": [3, 4], "note": "nock and draw; loop 3-4 while aiming, then fire"}),
    ("fire", 4, 14, False, {"release_frame": 0, "vfx": "arrow", "spawn_note": "arrow leaves the bow grip"}),
    ("fire2", 5, 18, False, {"release_frame": 2, "vfx": "arrow", "note": "quick second shot"}),
]
BOB = [0, -1, -1, 0]

# the girl wears the same rig (her v5 lantern staff is erased, both arms re-posed)
MOUNT["girl"] = MOUNT["boy"]
STRAP["girl"] = STRAP["boy"]
REST["girl"] = {"s": ((-13, -33), (15, -33)), "se": ((-12, -33), (13, -33)), "e": ((-5, -36), (0, -35)),
                "ne": ((-15, -33), (11, -33)), "n": ((-14, -33), (13, -33))}
NOTES["girl"] = ("procedural re-pose of the v5 girl (lantern staff erased procedurally, leftover specks possible, "
                 "both arms re-posed); run rows reuse the walk cycle; roll is the v5 roll with the staff")


def _rot(v, deg):
    a = math.radians(deg)
    return (v[0] * math.cos(a) - v[1] * math.sin(a), v[0] * math.sin(a) + v[1] * math.cos(a))


def back_layers(hero, d, cell, anchor, dx=0, dy=0):
    m = MOUNT[hero][d]
    G = (m["G"][0] + dx, m["G"][1] + dy)
    out = [(m["z"], R.bow(cell, anchor, {"G": G, "f": m["f"], "h": H, "depth": DEPTH}))]
    q0, q1 = m["q"]
    out.append((m["qz"], R.quiver(cell, anchor, {"p0": (q0[0] + dx, q0[1] + dy), "p1": (q1[0] + dx, q1[1] + dy)})))
    st = STRAP.get(hero, {}).get(d)
    if st:
        out.append((0.3, R.strap(cell, anchor, (st[0][0] + dx, st[0][1] + dy), (st[1][0] + dx, st[1][1] + dy))))
    return out


def _quiver_only(hero, d, cell=W.ACT_CELL, anchor=W.ACT_ANCHOR):
    m = MOUNT[hero][d]
    out = [(m["qz"], R.quiver(cell, anchor, {"p0": m["q"][0], "p1": m["q"][1]}))]
    st = STRAP.get(hero, {}).get(d)
    if st:
        out.append((0.3, R.strap(cell, anchor, st[0], st[1])))
    return out


def _shoulder(hero, d, side, off=(0, 0)):
    L, Rr = R.SHOULDER[hero][d]
    s = L if side == "L" else Rr
    return (s[0] + off[0], s[1] + off[1])


def _reach(sh, p, lim=18.5):
    dx, dy = p[0] - sh[0], p[1] - sh[1]
    dd = math.hypot(dx, dy)
    if dd <= lim:
        return p
    return (sh[0] + dx / dd * lim, sh[1] + dy / dd * lim)


def held_pose(hero, d, raise_t, draw_t, arrow=True, open_hand=False, tilt=0.0, bob=0, extra_pull=0.0):
    """raise_t: 0 = bow low (ready) .. 1 = bow arm straight at the target. draw_t: 0 = string hand at the
    nock .. 1 = at the cheek. Returns a pose."""
    c = DIRCFG[d]
    off = (0, bob)
    fa = W.norm(c["f"])
    fl = W.norm(_rot(fa, 40 if fa[0] >= 0 else -40))  # lowered aim
    f = W.norm(W.lerp(fl, fa, raise_t))
    f = W.norm(_rot(f, tilt))
    side = c["bow"]
    other = "L" if side == "R" else "R"
    shb = _shoulder(hero, d, side, off)
    B = _reach(shb, W.add(shb, f, 13 + 5 * raise_t))
    v = (-f[1], f[0])
    nock = W.add(B, f, -DEPTH * 0.9)
    ch = CHEEK.get(hero, {}).get(d, c["cheek"])
    cheek = (ch[0], ch[1] + bob)
    pull = W.lerp(nock, cheek, draw_t)
    pull = W.add(pull, f, -extra_pull)
    shs = _shoulder(hero, d, other, off)
    S = _reach(shs, pull)
    wp = {"kind": "bow", "G": B, "f": f, "h": H, "depth": DEPTH, "z": c["bz"],
          "pull": S if draw_t > 0.05 else None, "arrow": arrow, "tip": 7}
    pose = {"weapons": [wp], "torso": (0, bob),
            side: {"hand": B, "bend": c["bend"], "z": c["baz"][0], "hz": c["baz"][1]},
            other: {"hand": S, "bend": c["selbow"] if draw_t > 0.3 else "down", "z": c["saz"][0],
                    "hz": c["saz"][1]}}
    pose["extra"] = _quiver_only(hero, d)
    return pose


def ready(hero, d, i):
    return held_pose(hero, d, 0.0, 0.0, arrow=False, bob=BOB[i % 4])


def aim(hero, d, i):
    raise_t = [0.6, 1, 1, 1, 1][i]
    draw_t = [0.0, 0.35, 0.75, 1.0, 1.0][i]
    tilt = [0, 0, 0, 0, 1.5][i]
    return held_pose(hero, d, raise_t, draw_t, arrow=True, tilt=tilt)


def fire(hero, d, i):
    if i == 0:
        p = held_pose(hero, d, 1.0, 1.0, arrow=False, extra_pull=3)
        p["weapons"][0]["pull"] = None  # string snaps straight
        return p
    if i == 1:
        p = held_pose(hero, d, 1.0, 1.0, arrow=False, tilt=-6, extra_pull=4)
        p["weapons"][0]["pull"] = None
        return p
    if i == 2:
        return held_pose(hero, d, 0.6, 0.0, arrow=False)
    return held_pose(hero, d, 0.0, 0.0, arrow=False)


def fire2(hero, d, i):
    if i == 0:
        return held_pose(hero, d, 0.8, 0.1, arrow=True)
    if i == 1:
        return held_pose(hero, d, 1.0, 0.8, arrow=True)
    if i == 2:
        p = held_pose(hero, d, 1.0, 0.8, arrow=False, extra_pull=3)
        p["weapons"][0]["pull"] = None
        return p
    if i == 3:
        p = held_pose(hero, d, 1.0, 0.0, arrow=False, tilt=-5)
        return p
    return held_pose(hero, d, 0.4, 0.0, arrow=False)


def draw(hero, d, i):
    """0 reach the bow on the back, 1 lift it off, 2 swing it round, 3 bow in front, 4 ready."""
    m = MOUNT[hero][d]
    c = DIRCFG[d]
    side = c["bow"]
    other = "L" if side == "R" else "R"
    restL, restR = REST[hero][d]
    rest = restL if other == "L" else restR
    if i == 4:
        return ready(hero, d, 0)
    shb = _shoulder(hero, d, side)
    G0 = _reach(shb, m["G"])
    tgt = held_pose(hero, d, 0.0, 0.0, arrow=False)
    Bt = tgt[side]["hand"]
    ft = tgt["weapons"][0]["f"]
    t = [0.0, 0.15, 0.5, 0.85][i]
    G = W.lerp(G0, Bt, t)
    if i == 1:
        G = (G0[0], G0[1] - 4)
        G = _reach(shb, G)
    f = W.norm(W.lerp(m["f"], ft, t))
    z = m["z"] if i < 2 else c["bz"]
    if d in ("s", "se") and i == 2:
        z = 0.5
    wp = {"kind": "bow", "G": G, "f": f, "h": H, "depth": DEPTH, "z": z}
    pose = {"weapons": [wp], side: {"hand": G, "bend": "out", "z": 1.0 if d != "e" else c["baz"][0],
                                    "hz": (z + 0.05) if (z > 0 or d in ("ne", "n")) else 1.05},
            other: {"hand": rest, "bend": "down", "z": 1.0 if d != "e" else 1.0}}
    if d == "e":
        pose[side]["z"] = -0.5
        pose[side]["hz"] = -0.4 if i < 2 else 0.6
    pose["extra"] = _quiver_only(hero, d)
    return pose


def poses(hero, name, d):
    out = _poses(hero, name, d)
    if hero == "girl":
        for p in out:
            p["erase_off"] = True
    return out


def _poses(hero, name, d):
    n = dict((a[0], a[1]) for a in ANIMS)[name]
    fn = {"draw": draw, "ready": ready, "aim": aim, "fire": fire, "fire2": fire2}[name]
    return [fn(hero, d, i) for i in range(n)]
