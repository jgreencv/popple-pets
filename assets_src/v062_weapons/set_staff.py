"""Staff set (Light Bearer lantern staff): staff slung on the back, draw, ready (staff upright in the right
hand), cast (raise the lantern, off hand open forward; hold frames charge), throw (wind back over the
shoulder, swing the lantern forward, release, recover). Motion follows the v5 girl cast / throw rows.

Poses are written in an e-view frame (x = forward, y = down, feet px relative to the staff shoulder) and
projected per facing: x -> FWD[d] (vertical stays vertical), which foreshortens the toward / away views.
"""
import math

import rig as R
import wcommon as W

WEAPON = "staff"
LEN = 46  # butt to top
GRIP_UP = 30  # grip to top (the rest hangs below the hand)

# forward axis per facing (screen vector of one e-view px forward)
FWD = {"e": (1.0, 0.0), "se": (0.75, 0.35), "ne": (0.75, -0.3), "s": (0.15, 0.5), "n": (-0.15, -0.45)}
HAND = "R"  # staff hand (screen-right shoulder in s / n, near arm in e)
OFF = "L"
# slung on the back: butt, top, z (same lines as the spear mount, shorter)
MOUNT = {
    "boy": {
        "s": ((-16, -30), (17, -61), -1),
        "se": ((-13, -31), (16, -64), -1),
        "e": ((-6, -28), (-17, -72), -1),
        "ne": ((14, -30), (-19, -62), 1),
        "n": ((16, -30), (-18, -62), 1),
    },
}
STRAP = {"boy": {"s": ((11, -55), (-9, -36)), "se": ((10, -55), (-8, -36))}}
REST = {"boy": {"s": ((-16, -32), (15, -32)), "se": ((-14, -32), (13, -33)), "e": ((-5, -37), (0, -35)),
                "ne": ((-17, -33), (12, -33)), "n": ((-15, -32), (15, -32))}}
# layers: staff, staff arm, off arm
Z = {"e": (0.9, (1.0, 1.05), (-0.5, -0.45)), "se": (0.9, (1.0, 1.05), (1.0, 1.05)),
     "s": (0.9, (1.0, 1.05), (1.0, 1.05)), "ne": (0.9, (1.0, 1.05), (-0.5, -0.45)),
     "n": (0.9, (1.0, 1.05), (-0.5, -0.45))}
NOTES = {"*": "Light Bearer lantern staff (original design, own ramps); procedural re-pose of v5 idle/slash "
              "bodies; roll is the v5 roll (staff not drawn while tumbling); the v5 hip sword is still baked "
              "into the locomotion, roll and hurt frames"}
ANIMS = [
    ("draw", 5, 16, False, {"note": "staff leaves the back into the right hand; play reversed to sheathe",
                            "armed_frame": 4}),
    ("ready", 4, 6, True, {}),
    ("cast", 6, 10, False, {"hold_frames": [3, 4], "note": "loop frames 3-4 while charging, then play throw"}),
    ("throw", 6, 14, False, {"release_frame": 2, "vfx": "orb",
                             "spawn_note": "spawn the orb at the lantern, ~40 px above the feet, facing direction"}),
]
BOB = [0, -1, -1, 0]

# e-view keyframes: (hand dx, hand dy from the staff shoulder, staff angle deg (0 = forward, -90 = up), glow)
READY = (4, 17, -84, 0)
CAST = [(4, 17, -84, 0), (6, 11, -82, 0), (8, 5, -78, 1), (9, 1, -74, 2), (9, 0, -74, 2), (11, 2, -48, 2)]
CAST_OFF = [None, (4, 12), (9, 7), (12, 3), (12, 2), (13, 4)]  # off hand (open palm) from its shoulder
THROW = [(-3, -3, -125, 2), (9, -3, -40, 2), (14, 3, -4, 0), (13, 9, 22, 0), (8, 13, -55, 0), (4, 17, -84, 0)]


def _proj(d, v):
    f = FWD[d]
    return (v[0] * f[0], v[0] * f[1] + v[1])


def back_layers(hero, d, cell, anchor, dx=0, dy=0):
    p0, p1, z = MOUNT[hero][d]
    out = [(z, R.staff(cell, anchor, {"p0": (p0[0] + dx, p0[1] + dy), "p1": (p1[0] + dx, p1[1] + dy),
                                      "side": 1 if p1[0] > p0[0] else -1}))]
    st = STRAP.get(hero, {}).get(d)
    if st:
        out.append((0.3, R.strap(cell, anchor, (st[0][0] + dx, st[0][1] + dy), (st[1][0] + dx, st[1][1] + dy))))
    return out


def _strap_extra(hero, d):
    st = STRAP.get(hero, {}).get(d)
    return [(0.3, R.strap(W.ACT_CELL, W.ACT_ANCHOR, st[0], st[1]))] if st else []


def _reach(sh, p, lim=18.5):
    dx, dy = p[0] - sh[0], p[1] - sh[1]
    dd = math.hypot(dx, dy)
    return p if dd <= lim else (sh[0] + dx / dd * lim, sh[1] + dy / dd * lim)


def _staff_wp(d, hand, ang_e, glow, flicker=0):
    """staff gripped at hand; ang_e in the e-view frame, projected to the facing."""
    ue = (math.cos(math.radians(ang_e)), math.sin(math.radians(ang_e)))
    v = _proj(d, ue)
    k = max(0.55, math.hypot(*v))
    u = W.norm(v)
    up = GRIP_UP * k
    down = (LEN - GRIP_UP) * k
    b, f = R.clamp_seg(hand, u, down, up)
    side = 1 if FWD[d][0] >= 0 else -1
    return {"kind": "staff", "p0": W.add(hand, u, -b), "p1": W.add(hand, u, f), "glow": glow, "side": side,
            "flicker": flicker}


def _pose(hero, d, key, off_hand=None, bob=0, flicker=0, torso=(0, 0)):
    hx, hy, ang, glow = key
    shs = dict(zip(("L", "R"), R.SHOULDER[hero][d]))
    sh = shs[HAND]
    sh = (sh[0] + torso[0], sh[1] + bob + torso[1])
    hand = _reach(sh, W.add(sh, _proj(d, (hx, hy))))
    zs, za, zo = Z[d]
    wp = _staff_wp(d, hand, ang, glow, flicker)
    wp["z"] = zs
    pose = {"weapons": [wp], "torso": (torso[0], bob + torso[1]),
            HAND: {"hand": hand, "bend": "down" if d not in ("n", "ne") else "out", "z": za[0], "hz": za[1]},
            "extra": _strap_extra(hero, d)}
    so = shs[OFF]
    so = (so[0] + torso[0], so[1] + bob + torso[1])
    if off_hand is None:
        rest = REST[hero][d][0 if OFF == "L" else 1]
        pose[OFF] = {"hand": (rest[0] + torso[0], rest[1] + bob + torso[1]), "bend": "down",
                     "z": 1.0 if d in ("s", "se") else zo[0], "hz": 1.05 if d in ("s", "se") else zo[1]}
    else:
        oh = _reach(so, W.add(so, _proj(d, off_hand)))
        if d in ("s", "n"):  # open hand comes up in front of the chest, toward the middle
            oh = (oh[0] + (3 if d == "s" else -3) * (1 if so[0] < 0 else -1), oh[1])
        pose[OFF] = {"hand": oh, "bend": "out", "z": 1.0 if d in ("s", "se") else zo[0],
                     "hz": 1.05 if d in ("s", "se") else zo[1]}
    return pose


def ready(hero, d, i):
    return _pose(hero, d, READY, bob=BOB[i % 4])


def cast(hero, d, i):
    return _pose(hero, d, CAST[i], off_hand=CAST_OFF[i], flicker=i % 2)


def throw(hero, d, i):
    lean = [(-1, 0), (1, 0), (2, 0), (2, 0), (1, 0), (0, 0)][i]
    tx = round(lean[0] * FWD[d][0])
    return _pose(hero, d, THROW[i], torso=(tx, 0), flicker=i % 2)


def draw(hero, d, i):
    """0 reach to the staff over the shoulder, 1 lift it, 2 swing it round, 3 nearly upright, 4 ready."""
    if i == 4:
        return ready(hero, d, 0)
    p0, p1, mz = MOUNT[hero][d]
    u = W.norm((p1[0] - p0[0], p1[1] - p0[1]))
    shs = dict(zip(("L", "R"), R.SHOULDER[hero][d]))
    sh = shs[HAND]
    # grab the slung shaft at the point nearest a little above the shoulder
    k = min(range(0, LEN - 6), key=lambda kk: math.hypot(*(W.add(p0, u, kk)[j] - (sh[0], sh[1] - 6)[j]
                                                          for j in range(2))))
    grab = _reach(sh, W.add(p0, u, k))
    side = 1 if p1[0] > p0[0] else -1
    rest = REST[hero][d][0 if OFF == "L" else 1]
    zs, za, zo = Z[d]
    offp = {"hand": rest, "bend": "down", "z": 1.0 if d in ("s", "se") else zo[0],
            "hz": 1.05 if d in ("s", "se") else zo[1]}
    if i in (0, 1):
        lift = [0, 7][i]
        hand = _reach(sh, W.add(grab, u, lift))
        q0 = W.add(hand, u, -k)
        b, f = R.clamp_seg(hand, u, k, LEN - k)
        wp = {"kind": "staff", "p0": W.add(hand, u, -b), "p1": W.add(hand, u, f), "side": side, "z": mz}
        return {"weapons": [wp], HAND: {"hand": hand, "bend": "out", "z": 1.0, "hz": (mz + 0.05) if mz > 0 else 1.05},
                OFF: offp, "extra": _strap_extra(hero, d)}
    # 2, 3: blend hand and angle toward ready
    t = {2: 0.45, 3: 0.8}[i]
    h0 = _reach(sh, W.add(grab, u, 7))
    rp = ready(hero, d, 0)
    h1 = rp[HAND]["hand"]
    hand = W.lerp(h0, h1, t)
    a0 = math.degrees(math.atan2(u[1], u[0]))
    rw = rp["weapons"][0]
    ru = W.norm((rw["p1"][0] - rw["p0"][0], rw["p1"][1] - rw["p0"][1]))
    a1 = math.degrees(math.atan2(ru[1], ru[0]))
    da = (a1 - a0 + 180) % 360 - 180
    a = math.radians(a0 + da * t)
    uu = (math.cos(a), math.sin(a))
    L_up = GRIP_UP + (LEN - k - GRIP_UP) * (1 - t)
    b, f = R.clamp_seg(hand, uu, LEN - L_up, L_up)
    z = mz if (i == 2 and mz < 0 and d not in ("s", "se")) else zs
    wp = {"kind": "staff", "p0": W.add(hand, uu, -b), "p1": W.add(hand, uu, f), "side": rw["side"], "z": z}
    return {"weapons": [wp], HAND: {"hand": hand, "bend": "out", "z": 1.0, "hz": 1.05}, OFF: offp,
            "extra": _strap_extra(hero, d)}


def poses(hero, name, d):
    n = dict((a[0], a[1]) for a in ANIMS)[name]
    fn = {"draw": draw, "ready": ready, "cast": cast, "throw": throw}[name]
    return [fn(hero, d, i) for i in range(n)]
