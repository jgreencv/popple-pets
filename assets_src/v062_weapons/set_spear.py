"""Spear set (boy first): spear slung on the back, draw, ready, thrust1, thrust2, sweep.

Angles are screen degrees (0 = right, 90 = down). All geometry in feet px; the same feet coords hold in the
locomotion cell and the action cell (both anchored on the feet).
"""
import math

import rig as R
import wcommon as W

WEAPON = "spear"
BACK, FWD = 16, 46  # spear length 62 px: grip-to-butt, grip-to-tip

# slung on the back: (butt, tip, z) per dir, on idle frame 0. z < 0 = behind the body.
MOUNT = {
    "boy": {
        "s": ((-20, -26), (24, -70), -1),
        "se": ((-16, -27), (22, -73), -1),
        "e": ((-4, -22), (-21, -82), -1),
        "ne": ((17, -26), (-25, -69), 1),
        "n": ((20, -26), (-24, -70), 1),
    },
}
# chest strap (front views only): from shoulder to hip
STRAP = {"boy": {"s": ((11, -55), (-9, -36)), "se": ((10, -55), (-8, -36))}}

# rest hands (arm hanging) per dir: (L, R)
REST = {"boy": {"s": ((-16, -32), (15, -32)), "se": ((-14, -32), (13, -33)), "e": ((-5, -37), (0, -35)),
                "ne": ((-17, -33), (12, -33)), "n": ((-15, -32), (15, -32))}}
# which hand pulls the spear off the back (the one under the top end)
GRAB = {"s": "R", "se": "R", "e": "R", "ne": "L", "n": "L"}

# per dir: ready grip, ready angle, thrust angle, lunge x, layer of the held spear, arm layers
DIRCFG = {
    "e": dict(G=(-8, -42), ready=-16, thrust=-4, lunge=3, z=0.5, rear="R", front="L",
              rz=(1.0, 1.05), fz=(-0.5, 0.6), rb="down", fb="down"),
    "se": dict(G=(-3, -37), ready=-38, thrust=26, lunge=2, z=0.5, rear="L", front="R",
               rz=(1.0, 1.05), fz=(1.0, 1.05), rb="out", fb="down"),
    "s": dict(G=(-7, -36), Gt=(-2, -46), Gs=(-4, -40), ready=-40, thrust=48, lunge=0, z=0.5, rear="L", front="R",
              rz=(1.0, 1.05), fz=(1.0, 1.05), rb="out", fb="out"),
    "ne": dict(G=(0, -40), ready=-58, thrust=-34, lunge=2, z=-1, rear="L", front="R",
               rz=(-0.5, -0.45), fz=(-0.5, -0.45), rb="out", fb="out"),
    "n": dict(G=(7, -48), Gt=(8, -54), ready=-72, thrust=-70, lunge=0, z=-1, rear="L", front="R",
              rz=(-0.5, -0.45), fz=(-0.5, -0.45), rb="out", fb="out"),
}

NOTES = {"*": "procedural re-pose of v5 idle/slash bodies; roll is the v5 roll (spear not drawn while tumbling); "
               "the v5 hip sword is still baked into the locomotion, roll and hurt frames"}

ANIMS = [  # name, count, fps, loop, events
    ("draw", 5, 16, False, {"note": "weapon leaves the back into the hands; play reversed to sheathe",
                            "armed_frame": 4}),
    ("ready", 4, 6, True, {}),
    ("thrust1", 5, 14, False, {"hit_frame": 2, "reach_px": 50}),
    ("thrust2", 5, 16, False, {"hit_frame": 2, "reach_px": 50}),
    ("sweep", 6, 14, False, {"hit_frame": 3, "arc_deg": 130}),
]
BOB = [0, -1, -1, 0]

# the girl wears the same rig (her v5 lantern staff is erased, both arms re-posed)
MOUNT["girl"] = MOUNT["boy"]
STRAP["girl"] = STRAP["boy"]
REST["girl"] = {"s": ((-13, -33), (15, -33)), "se": ((-12, -33), (13, -33)), "e": ((-5, -36), (0, -35)),
                "ne": ((-15, -33), (11, -33)), "n": ((-14, -33), (13, -33))}
NOTES["girl"] = ("procedural re-pose of the v5 girl (lantern staff erased procedurally, leftover specks possible, "
                 "both arms re-posed); run rows reuse the walk cycle; roll is the v5 roll with the staff")


def mount_geom(hero, d):
    p0, p1, z = MOUNT[hero][d]
    return p0, p1, z


def back_layers(hero, d, cell, anchor, dx=0, dy=0):
    """weapon (and strap) as worn on the back, shifted by (dx, dy). returns [(z, arr)]."""
    p0, p1, z = mount_geom(hero, d)
    out = [(z, R.spear(cell, anchor, (p0[0] + dx, p0[1] + dy), (p1[0] + dx, p1[1] + dy)))]
    st = STRAP.get(hero, {}).get(d)
    if st:
        a, b = st
        out.append((0.3, R.strap(cell, anchor, (a[0] + dx, a[1] + dy), (b[0] + dx, b[1] + dy))))
    return out


EXT_K = {"e": 0.6, "se": 0.8, "ne": 0.6, "s": 0.8, "n": 0.8}


def fore_of(d, ang):
    """foreshortening for the toward / away facings: length shrinks as the shaft points at the camera."""
    if d not in ("s", "n"):
        return 1.0
    c = abs(math.cos(math.radians(ang)))
    return (0.55 if d == "s" else 0.8) + (0.45 if d == "s" else 0.2) * c


def _held(hero, d, G, ang, rear_along=0, front_along=13, off=(0, 0), z=None):
    c = DIRCFG[d]
    hands = {c["rear"]: (rear_along, c["rb"], c["rz"][0], c["rz"][1]),
             c["front"]: (front_along, c["fb"], c["fz"][0], c["fz"][1])}
    return R.held(hero, d, G, ang, BACK, FWD, hands, z=c["z"] if z is None else z, off=off,
                  fore=fore_of(d, ang), rear=c["rear"])


def _pose(hero, d, frag, shift=(0, 0), torso=(0, 0), strap=True, extra=None):
    p = dict(frag)
    p["shift"] = shift
    p["torso"] = torso
    ex = list(extra or [])
    st = STRAP.get(hero, {}).get(d)
    if strap and st:
        ex.append((0.3, R.strap(W.ACT_CELL, W.ACT_ANCHOR, st[0], st[1])))
    p["extra"] = ex
    return p


def _plus(p, v):
    return (p[0] + v[0], p[1] + v[1])


def ready(hero, d, i):
    c = DIRCFG[d]
    b = BOB[i % 4]
    frag = _held(hero, d, _plus(c["G"], (0, b)), c["ready"], off=(0, b))
    return _pose(hero, d, frag, torso=(0, b))


def draw(hero, d, i):
    """0 reach to the top end over the shoulder, 1 pull up, 2 swing over, 3 second hand joins, 4 ready."""
    c = DIRCFG[d]
    p0, p1, mz = mount_geom(hero, d)
    L = BACK + FWD
    u = W.norm((p1[0] - p0[0], p1[1] - p0[1]))
    mang = math.degrees(math.atan2(u[1], u[0]))
    g = GRAB[d]
    shL, shR = R.SHOULDER[hero][d]
    sh = shL if g == "L" else shR
    # grab point: the point of the slung shaft nearest the grabbing shoulder, a little above it
    best = min(range(0, L + 1), key=lambda k: math.hypot(*(W.add(p0, u, k)[j] - (sh[0], sh[1] - 8)[j]
                                                          for j in range(2))))
    Gm = W.add(p0, u, best)
    restL, restR = REST[hero][d]
    other = "R" if g == "L" else "L"
    rest = restR if other == "R" else restL

    def mounted(G, ang, along_from_G):
        uu = (math.cos(math.radians(ang)), math.sin(math.radians(ang)))
        b, f = R.clamp_seg(G, uu, along_from_G, L - along_from_G)
        return {"kind": "spear", "p0": W.add(G, uu, -b), "p1": W.add(G, uu, f)}

    if i == 0:
        w = mounted(Gm, mang, best)
        w["z"] = mz
        frag = {"weapon": w, g: {"hand": Gm, "bend": "out", "z": 1.0 if mz < 0 or d in ("ne", "n") else 1.0,
                                 "hz": mz + 0.05 if mz > 0 else 1.05},
                other: {"hand": rest, "bend": "down", "z": 1.0 if d != "e" else -0.5}}
        return _pose(hero, d, frag)
    if i == 1:
        G1 = W.add(Gm, u, 9)
        while math.hypot(G1[0] - sh[0], G1[1] - sh[1]) > 18 and math.hypot(G1[0] - Gm[0], G1[1] - Gm[1]) > 1:
            G1 = W.add(G1, u, -1)
        w = mounted(G1, mang, best)
        w["z"] = mz
        frag = {"weapon": w, g: {"hand": G1, "bend": "out", "z": 1.0, "hz": 1.05},
                other: {"hand": rest, "bend": "down", "z": 1.0 if d != "e" else -0.5}}
        return _pose(hero, d, frag)
    # 2, 3: rotate from the pulled-up mount to ready around the grabbing hand
    G1 = W.add(Gm, u, 9)
    while math.hypot(G1[0] - sh[0], G1[1] - sh[1]) > 18 and math.hypot(G1[0] - Gm[0], G1[1] - Gm[1]) > 1:
        G1 = W.add(G1, u, -1)
    t = {2: 0.45, 3: 0.8}.get(i, 1.0)
    if i == 4:
        return ready(hero, d, 0)
    # grab hand travels from G1 to the ready grip of that hand
    rf = _held(hero, d, c["G"], c["ready"])
    tgt = rf[g]["hand"]
    Gh = W.lerp(G1, tgt, t)
    a0, a1 = mang, c["ready"]
    da = (a1 - a0 + 180) % 360 - 180
    ang = a0 + da * t
    # keep the grabbing hand at the same shaft position as in ready
    rw = rf["weapon"]
    along = math.hypot(tgt[0] - rw["p0"][0], tgt[1] - rw["p0"][1])
    w = mounted(Gh, ang, along)
    w["z"] = c["z"] if i == 3 or c["z"] > 0 else -1
    if d in ("s", "se") and i == 2:
        w["z"] = 0.5
    frag = {"weapon": w, g: {"hand": Gh, "bend": "out", "z": rf[g]["z"], "hz": rf[g]["hz"]}}
    if i == 3:
        frag[other] = dict(rf[other])
    else:
        frag[other] = {"hand": rest, "bend": "down", "z": 1.0 if d != "e" else -0.5}
    return _pose(hero, d, frag)


def thrust(hero, d, i, second=False):
    c = DIRCFG[d]
    ang = c["thrust"] + (-10 if second and d in ("e", "se", "ne") else 0)
    if second and d in ("s", "n"):
        ang += 8
    ext = [-7, 6, 14, 10, 2] if not second else [-3, 9, 15, 9, 1]
    lun = [-1, 1, 1, 1, 0]
    a_ang = [c["ready"] * 0.5 + ang * 0.5, ang, ang, ang, c["ready"] * 0.6 + ang * 0.4]
    e = ext[i] * EXT_K[d]
    u = (math.cos(math.radians(ang)), math.sin(math.radians(ang)))
    ux = 1 if u[0] > 0.2 else (-1 if u[0] < -0.2 else 0)
    sx = c["lunge"] * lun[i] * ux
    tx = (2 if i in (1, 2, 3) else (-1 if i == 0 else 0)) * ux
    G = W.add(_plus(c.get("Gt", c["G"]), (sx + tx, 0)), u, e)
    # long poke: on the hit frames the rear hand slides up the shaft to meet the front hand
    rear_along = {2: 4, 3: 3}.get(i, 0)
    frag = _held(hero, d, G, a_ang[i], rear_along=rear_along, front_along=14 if d != "s" else 8,
                 off=(sx + tx, 0))
    return _pose(hero, d, frag, shift=(sx, 0), torso=(tx, 0))


def sweep(hero, d, i):
    c = DIRCFG[d]
    base = c["thrust"]
    # wide two-handed arc: from high on the far side, through forward, to low
    span = [-95, -80, -35, 10, 40, 20]
    ang = base + span[i] * (1 if d in ("e", "se", "s") else -1)
    if d in ("s", "n"):  # sweep across the front: tip travels screen-left -> toward camera -> screen-right
        ang = {"s": [200, 185, 140, 95, 40, 20], "n": [-200, -185, -140, -95, -40, -20]}[d][i]
    u = (math.cos(math.radians(c["thrust"])), math.sin(math.radians(c["thrust"])))
    ux = 1 if u[0] > 0.2 else 0
    tx = [0, 1, 2, 3, 2, 1][i] * ux
    G = _plus(c.get("Gs", c["G"]), (tx, [0, -2, -2, 0, 1, 0][i]))
    frag = _held(hero, d, G, ang, rear_along=0, front_along=12 if d not in ("s", "se") else 6, off=(tx, 0))
    return _pose(hero, d, frag, torso=(tx, 0))


def poses(hero, name, d):
    out = _poses(hero, name, d)
    if hero == "girl":
        for p in out:
            p["erase_off"] = True
    return out


def _poses(hero, name, d):
    n = dict((a[0], a[1]) for a in ANIMS)[name]
    if name == "draw":
        return [draw(hero, d, i) for i in range(n)]
    if name == "ready":
        return [ready(hero, d, i) for i in range(n)]
    if name == "thrust1":
        return [thrust(hero, d, i) for i in range(n)]
    if name == "thrust2":
        return [thrust(hero, d, i, True) for i in range(n)]
    if name == "sweep":
        return [sweep(hero, d, i) for i in range(n)]
    raise KeyError(name)
