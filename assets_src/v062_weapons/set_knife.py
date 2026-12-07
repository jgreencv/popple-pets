"""Knife set (Beast Tamer): teal charm sash across the body with a cord of charms at the hip, the knife sheathed
on the sash (on the chest in the front / side views, on the back strap in the back views); draw, ready
(reverse grip, blade along the forearm, off hand forward), stab1 (overhead reverse-grip stab), stab2
(backhand cut), whistle (off hand at the mouth, knife held low).

Poses are written in an e-view frame (x = forward, y = down, px from the knife shoulder) and projected per
facing like the staff set.
"""
import math

import rig as R
import wcommon as W

WEAPON = "knife"
POMMEL, BLADE = 2, 13  # reverse grip: pommel stub above the fist, blade below it

FWD = {"e": (1.0, 0.0), "se": (0.75, 0.35), "ne": (0.75, -0.3), "s": (0.15, 0.5), "n": (-0.15, -0.45)}
HAND, OFF = "R", "L"
SASH = {  # shoulder end, hip end (feet px)
    "boy": {"s": ((12, -56), (-11, -36)), "se": ((11, -56), (-10, -36)), "e": ((-3, -57), (6, -37)),
            "ne": ((-14, -55), (9, -36)), "n": ((-13, -56), (11, -36))},
    "girl": {"s": ((11, -55), (-10, -37)), "se": ((10, -55), (-9, -37)), "e": ((-3, -56), (5, -38)),
             "ne": ((-12, -54), (8, -37)), "n": ((-12, -55), (10, -37))},
}
SHEATH = {  # sheathed knife pommel, tip
    "boy": {"s": ((3, -50), (-3, -38)), "se": ((3, -50), (-2, -38)), "e": ((3, -52), (7, -40)),
            "ne": ((-6, -52), (0, -41)), "n": ((-5, -52), (1, -41))},
    "girl": {"s": ((3, -49), (-3, -37)), "se": ((3, -49), (-2, -37)), "e": ((3, -51), (7, -40)),
             "ne": ((-5, -51), (0, -40)), "n": ((-4, -51), (1, -40))},
}
MOUTH = {"boy": {"s": (0, -61), "se": (3, -62), "e": (8, -62), "ne": (-10, -62), "n": (-9, -61)},
         "girl": {"s": (0, -60), "se": (3, -61), "e": (8, -61), "ne": (-10, -61), "n": (-9, -60)}}
REST = {"boy": {"s": ((-16, -32), (15, -32)), "se": ((-14, -32), (13, -33)), "e": ((-5, -37), (0, -35)),
                "ne": ((-17, -33), (12, -33)), "n": ((-15, -32), (15, -32))},
        "girl": {"s": ((-13, -33), (15, -33)), "se": ((-12, -33), (13, -33)), "e": ((-5, -36), (0, -35)),
                 "ne": ((-15, -33), (11, -33)), "n": ((-14, -33), (13, -33))}}
Z_OFF = {"e": (-0.5, -0.45), "se": (1.0, 1.05), "s": (1.0, 1.05), "ne": (-0.5, -0.45), "n": (-0.5, -0.45)}
NOTES = {"boy": "Beast Tamer look: teal charm sash + charm cord, reverse-grip knife; procedural re-pose of v5 "
                "idle/slash bodies; roll is the v5 roll; the v5 hip sword is still baked into locomotion, roll, hurt",
         "girl": "Beast Tamer look on the girl: lantern staff erased procedurally (leftover specks possible), "
                 "run rows reuse the walk cycle, roll is the v5 roll with the staff"}
ANIMS = [
    ("draw", 5, 16, False, {"note": "knife leaves the sash sheath into a reverse grip; play reversed to sheathe",
                            "armed_frame": 4}),
    ("ready", 4, 6, True, {}),
    ("stab1", 5, 16, False, {"hit_frame": 2, "note": "overhead reverse-grip stab"}),
    ("stab2", 5, 16, False, {"hit_frame": 2, "note": "backhand cut"}),
    ("whistle", 6, 10, False, {"whistle_frame": 2, "hold_frames": [2, 3],
                               "note": "off hand at the mouth; command / call the beast"}),
]
BOB = [0, -1, -1, 0]

# (hand dx, dy from the knife shoulder, blade angle e-view deg (90 = down, 180 = back))
READY = (9, 9, 125)
READY_OFF = (10, 6)
STAB1 = [(7, -13, 60), (11, -9, 70), (15, 6, 80), (12, 11, 95), (9, 9, 125)]
STAB2 = [(1, 4, 185), (8, 4, 160), (15, 4, 25), (13, 7, 55), (9, 9, 120)]
WH_KNIFE = [(7, 12, 110), (5, 15, 100), (5, 15, 100), (5, 15, 100), (6, 13, 108), (9, 9, 125)]
WH_T = [0.35, 0.8, 1.0, 1.0, 0.6, None]  # off hand: fraction of the way to the mouth (None = ready guard)


def _proj(d, v):
    f = FWD[d]
    return (v[0] * f[0], v[0] * f[1] + v[1])


def _reach(sh, p, lim=18.5):
    dx, dy = p[0] - sh[0], p[1] - sh[1]
    dd = math.hypot(dx, dy)
    return p if dd <= lim else (sh[0] + dx / dd * lim, sh[1] + dy / dd * lim)


def _sh(hero, d, side, off=(0, 0)):
    L, Rr = R.SHOULDER[hero][d]
    s = L if side == "L" else Rr
    return (s[0] + off[0], s[1] + off[1])


def sash_layers(hero, d, cell, anchor, dx=0, dy=0, sheathed=True):
    """teal sash, charm cord at the hip end, the sheath (with the knife in it when sheathed)."""
    a, b = SASH[hero][d]
    a, b = (a[0] + dx, a[1] + dy), (b[0] + dx, b[1] + dy)
    u = W.norm((b[0] - a[0], b[1] - a[1]))
    n = (-u[1], u[0])
    lay = W.Layer(cell, anchor)
    lay.thick(a, b, 3, W.RAMP["cloth"][2])
    lay.line(W.add(a, n, -1), W.add(b, n, -1), W.RAMP["cloth"][3])
    lay.line(W.add(a, n, 1), W.add(b, n, 1), W.RAMP["cloth"][1])
    # knot at the hip end
    lay.disc(b, 2.2, W.RAMP["cloth"][2])
    lay.px(b[0] - 1, b[1] - 1, W.RAMP["cloth"][3])
    lay.outline(W.RAMP["cloth"][0])
    cord = W.Layer(cell, anchor)
    c0 = (b[0] + (1 if b[0] >= 0 else -1), b[1] + 2)
    c1 = (c0[0], c0[1] + 6)
    cord.line(c0, c1, W.RAMP["string"][0])
    # charms: a fang (light) halfway, a round charm bead at the end
    cord.px(c0[0] + 1, c0[1] + 3, W.RAMP["charm"][3])
    cord.px(c0[0] + 1, c0[1] + 4, W.RAMP["charm"][3])
    cord.disc(c1, 1.6, W.RAMP["charm"][1])
    cord.px(c1[0], c1[1], W.RAMP["charm"][2])
    cord.px(c1[0] - 1, c1[1] - 1, W.RAMP["charm"][3])
    cord.outline(W.RAMP["charm"][0])
    out = [(0.4, lay.a), (0.41, cord.a)]
    p0, p1 = SHEATH[hero][d]
    p0, p1 = (p0[0] + dx, p0[1] + dy), (p1[0] + dx, p1[1] + dy)
    back = d in ("ne", "n")
    zs = 0.42
    if sheathed:
        out.append((zs, R.knife(cell, anchor, {"p0": p0, "p1": p1, "sheathed": True})))
    else:  # empty sheath
        uu = W.norm((p1[0] - p0[0], p1[1] - p0[1]))
        sl = W.Layer(cell, anchor)
        sl.thick(W.add(p0, uu, 4), p1, 3, W.RAMP["leather"][1])
        sl.line(W.add(p0, uu, 4), p1, W.RAMP["leather"][3])
        sl.outline(W.RAMP["leather"][0])
        out.append((zs, sl.a))
    del back
    return out


def back_layers(hero, d, cell, anchor, dx=0, dy=0):
    return sash_layers(hero, d, cell, anchor, dx, dy, sheathed=True)


def _knife_wp(hand, d, ang_e):
    ue = (math.cos(math.radians(ang_e)), math.sin(math.radians(ang_e)))
    v = _proj(d, ue)
    k = max(0.6, math.hypot(*v))
    b = W.norm(v)
    p0 = W.add(hand, b, -POMMEL)
    p1 = W.add(hand, b, BLADE * k)
    bb, ff = R.clamp_seg(hand, b, POMMEL, BLADE * k)
    return {"kind": "knife", "p0": W.add(hand, b, -bb), "p1": W.add(hand, b, ff)} if ff > 4 else \
        {"kind": "knife", "p0": p0, "p1": p1}


def _pose(hero, d, key, off_hand=None, bob=0, torso=(0, 0), off_abs=None):
    hx, hy, ang = key
    sh = _sh(hero, d, HAND, (torso[0], bob + torso[1]))
    hand = _reach(sh, W.add(sh, _proj(d, (hx, hy))))
    wp = _knife_wp(hand, d, ang)
    wp["z"] = 1.02 if d not in ("n", "ne") else 0.9
    pose = {"weapons": [wp], "torso": (torso[0], bob + torso[1]),
            HAND: {"hand": hand, "bend": "down" if d not in ("n", "ne") else "out", "z": 1.0, "hz": 1.05},
            "extra": sash_layers(hero, d, W.ACT_CELL, W.ACT_ANCHOR, torso[0], bob + torso[1], sheathed=False)}
    so = _sh(hero, d, OFF, (torso[0], bob + torso[1]))
    zo = Z_OFF[d]
    if off_abs is not None:
        oh = _reach(so, off_abs)
        z = (1.1, 1.15) if d == "e" else zo  # whistle: the far hand comes up in front of the face
        pose[OFF] = {"hand": oh, "bend": "down", "z": z[0], "hz": z[1]}
    elif off_hand is None:
        rest = REST[hero][d][0]
        pose[OFF] = {"hand": (rest[0] + torso[0], rest[1] + bob + torso[1]), "bend": "down", "z": zo[0],
                     "hz": zo[1]}
    else:
        oh = _reach(so, W.add(so, _proj(d, off_hand)))
        pose[OFF] = {"hand": oh, "bend": "out", "z": zo[0], "hz": zo[1]}
    return pose


def ready(hero, d, i):
    return _pose(hero, d, READY, off_hand=READY_OFF, bob=BOB[i % 4])


def stab(hero, d, i, second=False):
    keys = STAB2 if second else STAB1
    lean = [-1, 1, 2, 2, 0][i]
    tx = round(lean * FWD[d][0])
    off = [(6, 8), (9, 7), (4, 10), (6, 8), READY_OFF][i]
    return _pose(hero, d, keys[i], off_hand=off, torso=(tx, 0))


def whistle(hero, d, i):
    t = WH_T[i]
    if t is None:
        return ready(hero, d, 0)
    so = _sh(hero, d, OFF)
    m = MOUTH[hero][d]
    rest = REST[hero][d][0]
    start = W.add(so, _proj(d, READY_OFF))
    del rest
    oh = W.lerp(start, m, t)
    return _pose(hero, d, WH_KNIFE[i], off_abs=oh)


def draw(hero, d, i):
    """0 hand on the hilt, 1 knife half out, 2 knife out and turning, 3 nearly in guard, 4 ready."""
    if i == 4:
        return ready(hero, d, 0)
    p0, p1 = SHEATH[hero][d]
    u = W.norm((p1[0] - p0[0], p1[1] - p0[1]))
    sh = _sh(hero, d, HAND)
    so = _sh(hero, d, OFF)
    rest = REST[hero][d][0]
    zo = Z_OFF[d]
    offp = {"hand": rest, "bend": "down", "z": zo[0], "hz": zo[1]}
    extra = sash_layers(hero, d, W.ACT_CELL, W.ACT_ANCHOR, sheathed=False)
    hz = 1.05 if d not in ("n", "ne") else 0.95
    if i in (0, 1):
        pull = [0, 7][i]
        hand = _reach(sh, W.add(W.add(p0, u, 1.5), u, -pull))
        # knife along the sheath axis, blade still (partly) inside it
        wp = {"kind": "knife", "p0": W.add(hand, u, -POMMEL), "p1": W.add(hand, u, 4 + BLADE - 2),
              "z": 0.43 if i == 0 else 0.43}
        if i == 0:
            extra = sash_layers(hero, d, W.ACT_CELL, W.ACT_ANCHOR, sheathed=True)
            wp = None
        pose = {"weapons": [wp] if wp else [], HAND: {"hand": hand, "bend": "out", "z": 1.0, "hz": hz},
                OFF: offp, "extra": extra}
        return pose
    t = {2: 0.45, 3: 0.8}[i]
    h0 = _reach(sh, W.add(W.add(p0, u, 1.5), u, -7))
    rh = _reach(sh, W.add(sh, _proj(d, READY[:2])))
    hand = W.lerp(h0, rh, t)
    a0 = math.degrees(math.atan2(u[1], u[0]))
    rv = _proj(d, (math.cos(math.radians(READY[2])), math.sin(math.radians(READY[2]))))
    a1 = math.degrees(math.atan2(rv[1], rv[0]))
    da = (a1 - a0 + 180) % 360 - 180
    a = math.radians(a0 + da * t)
    b = (math.cos(a), math.sin(a))
    wp = {"kind": "knife", "p0": W.add(hand, b, -POMMEL), "p1": W.add(hand, b, BLADE * 0.9),
          "z": 1.02 if d not in ("n", "ne") else 0.9}
    if t > 0.7:
        oh = W.lerp(rest, _reach(so, W.add(so, _proj(d, READY_OFF))), 0.7)
        offp = {"hand": oh, "bend": "out", "z": zo[0], "hz": zo[1]}
    return {"weapons": [wp], HAND: {"hand": hand, "bend": "out", "z": 1.0, "hz": hz}, OFF: offp, "extra": extra}


def poses(hero, name, d):
    out = _poses(hero, name, d)
    if hero == "girl":  # re-pose both arms (her other arm held the lantern staff)
        for p in out:
            p["erase_off"] = True
    return out


def _poses(hero, name, d):
    n = dict((a[0], a[1]) for a in ANIMS)[name]
    if name == "draw":
        return [draw(hero, d, i) for i in range(n)]
    if name == "ready":
        return [ready(hero, d, i) for i in range(n)]
    if name == "stab1":
        return [stab(hero, d, i) for i in range(n)]
    if name == "stab2":
        return [stab(hero, d, i, True) for i in range(n)]
    if name == "whistle":
        return [whistle(hero, d, i) for i in range(n)]
    raise KeyError(name)
