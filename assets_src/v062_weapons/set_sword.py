"""Sword set.

boy:  re-export of v5 (locomotion with the hip sword, v5 roll / hurt / slash1 / slash2 / rising) plus procedural
      draw (from the hip) and ready rows.
girl: lantern staff erased (girl_erase), sword sheathed on the back; draw, ready, slash1, slash2, rising are
      procedural one-handed arcs of the re-posed weapon arm (the boy's slash timing: wind-up, cut on frame 2,
      follow-through, recover).
Angles are screen degrees (0 = right, 90 = down).
"""
import math

import rig as R
import wcommon as W

WEAPON = "sword"
GRIP, BLADE = 6, 26
BAKED = {"boy": True}  # boy locomotion keeps the v5 hip sword (that is his sword)

# sheathed sword: pommel, scabbard tip, z
MOUNT = {
    "girl": {
        "s": ((19, -60), (-5, -36), -1),
        "se": ((19, -60), (-4, -36), -1),
        "e": ((-8, -64), (-27, -38), -1),
        "ne": ((-17, -60), (9, -34), 1),
        "n": ((-18, -60), (8, -34), 1),
    },
    # boy: the hip scabbard of v5 (only the grab point matters: the v5 frames draw the scabbard)
    "boy": {
        "s": ((5, -45), (18, -20), 1),
        "se": ((9, -45), (20, -22), 1),
        "e": ((8, -46), (12, -22), 1),
        "ne": ((-12, -40), (-4, -20), -1),
        "n": ((-9, -38), (-3, -18), -1),
    },
}
STRAP = {"girl": {"s": ((15, -54), (-8, -36)), "se": ((14, -53), (-7, -36))}}
ARM = {"s": "R", "se": "R", "e": "R", "ne": "R", "n": "R"}
ARM_Z = {"s": 1.0, "se": 1.0, "e": 1.0, "ne": 1.0, "n": 1.0}
# sword layer (relative to the body) per dir
SWZ = {"s": 0.9, "se": 0.9, "e": 0.9, "ne": 0.9, "n": -1}

# per dir: rotation applied to the e-view arcs, mirror for the back views, foreshortening axis
DIRCFG = {
    "e": dict(rot=0, fore=None),
    "se": dict(rot=30, fore=None),
    "ne": dict(rot=-30, fore=None),
    "s": dict(rot=None, fore="s"),
    "n": dict(rot=None, fore="n"),
}

# e-view arcs: (arm angle b, sword angle a, reach r) per frame
ARCS = {
    "ready": [(35, -35, 13)],
    "slash1": [(-125, -150, 14), (-75, -95, 16), (5, 0, 17), (45, 55, 16), (25, 10, 14)],
    "slash2": [(60, 80, 15), (40, 45, 16), (-15, -20, 17), (-60, -75, 16), (-5, -25, 14)],
    "rising": [(75, 105, 14), (65, 80, 15), (25, 10, 17), (-45, -70, 17), (-85, -100, 16), (10, -30, 14)],
}
# s / n views: horizontal swings across the front (screen-left .. toward camera .. screen-right)
ARCS_S = {
    "ready": [(70, -55, 12)],
    "slash1": [(-30, -60, 14), (0, -10, 15), (95, 100, 15), (150, 165, 15), (90, 40, 12)],
    "slash2": [(150, 170, 13), (120, 135, 15), (60, 50, 16), (5, -10, 15), (60, 10, 12)],
    "rising": [(100, 110, 13), (90, 95, 14), (40, 20, 16), (-40, -60, 16), (-80, -95, 15), (60, -40, 12)],
}
ARCS_N = {
    "ready": [(-60, -80, 12)],
    "slash1": [(-10, -20, 14), (-50, -70, 15), (-110, -140, 16), (-160, -175, 15), (-80, -90, 12)],
    "slash2": [(-170, -175, 14), (-140, -150, 15), (-70, -60, 16), (-20, -10, 15), (-70, -80, 12)],
    "rising": [(-20, 10, 13), (-30, -20, 14), (-60, -70, 16), (-95, -100, 16), (-110, -120, 15), (-70, -85, 12)],
}
EVENTS = {"slash1": {"hit_frame": 2, "vfx": "slash1"}, "slash2": {"hit_frame": 2, "vfx": "slash2"},
          "rising": {"hit_frame": 3, "vfx": "rising"}}
NOTES = {"boy": "v5 boy re-export (hip sword, v5 slash rows) + procedural draw / ready",
         "girl": "lantern staff erased procedurally (leftover specks possible), re-posed sword arm; "
                 "roll is the v5 roll with the staff still drawn (tumble frames are not erased)"}
BOB = [0, -1, -1, 0]


def ANIMS(hero):
    a = [("draw", 5, 16, False, {"note": "sword leaves the sheath into the hand; play reversed to sheathe",
                                 "armed_frame": 4}),
         ("ready", 4, 6, True, {})]
    if hero == "boy":
        return a + [("slash1", 5, 14, False, {}, "v5"), ("slash2", 5, 14, False, {}, "v5"),
                    ("rising", 6, 14, False, {}, "v5")]
    return a + [("slash1", 5, 14, False, EVENTS["slash1"]), ("slash2", 5, 14, False, EVENTS["slash2"]),
                ("rising", 6, 14, False, EVENTS["rising"])]


def back_layers(hero, d, cell, anchor, dx=0, dy=0):
    if hero == "boy":
        return []
    p0, p1, z = MOUNT[hero][d]
    out = [(z, R.sword(cell, anchor, {"p0": (p0[0] + dx, p0[1] + dy), "p1": (p1[0] + dx, p1[1] + dy),
                                      "sheathed": True}))]
    st = STRAP.get(hero, {}).get(d)
    if st:
        out.append((0.3, R.strap(cell, anchor, (st[0][0] + dx, st[0][1] + dy), (st[1][0] + dx, st[1][1] + dy))))
    return out


def _fore(d, a):
    if d not in ("s", "n"):
        return 1.0
    return 0.6 + 0.4 * abs(math.cos(math.radians(a)))


def _frame(hero, d, b, a, r, bob=0, sheath_extra=True, z=None):
    sh = R.SHOULDER[hero][d][1 if ARM[d] == "R" else 0]
    sh = (sh[0], sh[1] + bob)
    hand = (sh[0] + r * math.cos(math.radians(b)), sh[1] + r * math.sin(math.radians(b)))
    u = (math.cos(math.radians(a)), math.sin(math.radians(a)))
    k = _fore(d, a)
    back, fwd = R.clamp_seg(hand, u, 3, (BLADE + GRIP - 3) * k)
    p0, p1 = W.add(hand, u, -back), W.add(hand, u, fwd)
    pose = {"weapons": [{"kind": "sword", "p0": p0, "p1": p1, "z": SWZ[d] if z is None else z}],
            ARM[d]: {"hand": hand, "bend": "down" if d not in ("n", "ne") else "out", "z": ARM_Z[d],
                     "hz": ARM_Z[d] + 0.05},
            "torso": (0, bob), "extra": _worn_extra(hero, d)}
    return pose


def _worn_extra(hero, d, cell=W.ACT_CELL, anchor=W.ACT_ANCHOR):
    """the empty scabbard stays on the back while the sword is out (girl); strap in front views."""
    if hero == "boy":
        return []
    p0, p1, z = MOUNT[hero][d]
    u = W.norm((p1[0] - p0[0], p1[1] - p0[1]))
    out = [(z, R.sword(cell, anchor, {"p0": W.add(p0, u, GRIP - 1), "p1": p1, "sheathed": True}))]
    st = STRAP.get(hero, {}).get(d)
    if st:
        out.append((0.3, R.strap(cell, anchor, st[0], st[1])))
    return out


def arc(d, name):
    if d == "s":
        return ARCS_S[name]
    if d == "n":
        return ARCS_N[name]
    rot = DIRCFG[d]["rot"]
    return [(b + rot, a + rot, r) for b, a, r in ARCS[name]]


def ready(hero, d, i):
    b, a, r = arc(d, "ready")[0]
    return _frame(hero, d, b, a, r, bob=BOB[i % 4])


def attack(hero, d, name, i):
    b, a, r = arc(d, name)[i]
    return _frame(hero, d, b, a, r)


def draw(hero, d, i):
    """0 hand on the hilt, 1 blade half out, 2 blade clear, 3 swing to guard, 4 ready."""
    if i == 4:
        return ready(hero, d, 0)
    p0, p1, mz = MOUNT[hero][d]
    u = W.norm((p1[0] - p0[0], p1[1] - p0[1]))
    sh = R.SHOULDER[hero][d][1 if ARM[d] == "R" else 0]
    grip = W.add(p0, u, 2)
    # keep the grip within reach
    dd = math.hypot(grip[0] - sh[0], grip[1] - sh[1])
    if dd > 18:
        grip = (sh[0] + (grip[0] - sh[0]) * 18 / dd, sh[1] + (grip[1] - sh[1]) * 18 / dd)
    L = GRIP + BLADE
    if i in (0, 1):
        pull = [0, 12][i]
        hand = W.add(grip, u, -pull)
        dd = math.hypot(hand[0] - sh[0], hand[1] - sh[1])
        if dd > 18.5:
            hand = (sh[0] + (hand[0] - sh[0]) * 18.5 / dd, sh[1] + (hand[1] - sh[1]) * 18.5 / dd)
        p0w = W.add(hand, u, -2)
        p1w = W.add(p0w, u, L) if i == 0 else W.add(p0w, u, L)
        if i == 0:  # still sheathed: only the hilt shows over the scabbard
            p1w = W.add(p0w, u, GRIP + 1)
        b0, f0 = R.clamp_seg(hand, u, 2, math.hypot(p1w[0] - hand[0], p1w[1] - hand[1]))
        z = mz if mz < 0 or hero == "girl" else 0.9
        pose = {"weapons": [{"kind": "sword", "p0": W.add(hand, u, -b0), "p1": W.add(hand, u, f0), "z": z}],
                ARM[d]: {"hand": hand, "bend": "out", "z": ARM_Z[d], "hz": ARM_Z[d] + 0.05}, "torso": (0, 0),
                "extra": _worn_extra(hero, d)}
        return pose
    # 2, 3: blend from the pulled-out pose to ready
    rb, ra, rr = arc(d, "ready")[0]
    t = {2: 0.35, 3: 0.75}[i]
    hand0 = W.add(grip, u, -12)
    readyhand = (sh[0] + rr * math.cos(math.radians(rb)), sh[1] + rr * math.sin(math.radians(rb)))
    hand = W.lerp(hand0, readyhand, t)
    a0 = math.degrees(math.atan2(-u[1], -u[0]))  # blade points away from the scabbard mouth
    da = (ra - a0 + 180) % 360 - 180
    a = a0 + da * t
    b = math.degrees(math.atan2(hand[1] - sh[1], hand[0] - sh[0]))
    r = min(17.0, math.hypot(hand[0] - sh[0], hand[1] - sh[1]))
    return _frame(hero, d, b, a, r)


def poses(hero, name, d):
    out = _poses(hero, name, d)
    if hero == "boy":  # his own v5 curved sword, so draw / ready match the v5 slash rows
        for p in out:
            for wp in p.get("weapons", []):
                wp["style"] = "saber"
    return out


def _poses(hero, name, d):
    if name == "draw":
        return [draw(hero, d, i) for i in range(5)]
    if name == "ready":
        return [ready(hero, d, i) for i in range(4)]
    n = {"slash1": 5, "slash2": 5, "rising": 6}[name]
    return [attack(hero, d, name, i) for i in range(n)]
