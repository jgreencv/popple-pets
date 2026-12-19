"""Procedural rig: arm-less v5 body bases, IK arms, weapon sprites, per-frame composition.

A pose frame is a dict:
  base:   (kind, anim, i)          v5 source frame of the body (default: idle_<dir> frame i % 4)
  shift:  (dx, dy)                 whole body offset (lunge)
  lean:   dx                       extra shift of the rows above the waist (torso lean)
  arms:   {"near": {...}, "far": {...}}   each {hand: (x, y), bend: +-1, z: "front"|"back"} or None = keep v5 arm
  weapon: {kind, p0, p1, z, ...}   weapon geometry in feet px (p0 = butt/grip end, p1 = tip/head end)
  extra:  list of (z, layer-array)
All coordinates are feet px in the target cell.
"""
import math

import numpy as np
from PIL import Image, ImageDraw

import wcommon as W
from wcommon import C, RAMP

# ------------------------------------------------------------------ arm-erase masks per hero / dir, on idle frame 0
# (mode, polygon in feet px). "clear" = cut away (outside the torso), "fill" = repaint from neighbouring body pixels.
ARM_MASKS = {
    "boy": {
        "s": [("clear", [(-25, -51), (-11, -51), (-11, -27), (-25, -27)]),
              ("clear", [(10, -51), (24, -51), (24, -26), (10, -26)]),
              ("clear", [(15, -27), (22, -27), (22, -16), (17, -16)]),
              ("fill", [(2, -47), (9, -47), (9, -37), (2, -37)])],
        "se": [("clear", [(-23, -50), (-10, -50), (-10, -27), (-23, -27)]),
               ("clear", [(9, -50), (21, -50), (21, -28), (9, -28)]),
               ("clear", [(14, -29), (24, -29), (24, -19), (16, -19)]),
               ("fill", [(4, -47), (10, -47), (10, -32), (4, -32)])],
        # e uses slash1_e frame 2 as its body (arm held out in front, torso clear): cut the arm + sword away
        "e": [("clear", [(9, -61), (56, -61), (56, -45), (9, -45)]),
              ("clear", [(-21, -37), (-13, -37), (-13, -28), (-21, -28)])],
        "ne": [("clear", [(-22, -48), (-10, -48), (-10, -27), (-22, -27)]),
               ("clear", [(8, -48), (19, -48), (19, -27), (8, -27)]),
               ("fill", [(-10, -40), (-4, -40), (-1, -20), (-8, -20)])],
        "n": [("clear", [(-24, -50), (-11, -50), (-11, -27), (-24, -27)]),
              ("clear", [(11, -50), (24, -50), (24, -27), (11, -27)]),
              ("fill", [(-11, -40), (-5, -40), (-1, -19), (-7, -19)])],
    },
    # girl: only the weapon arm (screen-right in s/se/ne/n, the near arm in e) is re-posed; its bell sleeve
    # is repainted from the robe around it
    "girl": {
        "s": [("clear", [(9, -47), (21, -47), (21, -25), (9, -25)]),
              ("flat", [(9, -47), (13, -47), (19, -25), (9, -25)])],
        "se": [("clear", [(5, -40), (19, -40), (19, -25), (5, -25)]),
               ("flat", [(5, -40), (11, -40), (16, -25), (5, -25)])],
        "e": [("clear", [(0, -48), (13, -48), (13, -27), (0, -27)]),
              ("flat", [(0, -48), (7, -48), (10, -27), (0, -27)]),
              ("clear", [(13, -48), (22, -48), (22, -38), (13, -38)])],
        "ne": [("clear", [(5, -46), (15, -46), (15, -28), (5, -28)]),
               ("flat", [(5, -46), (10, -46), (13, -28), (5, -28)]),
               ("clear", [(9, -53), (16, -53), (16, -46), (9, -46)])],
        "n": [("clear", [(9, -50), (22, -50), (22, -27), (9, -27)]),
              ("flat", [(9, -50), (14, -50), (20, -27), (9, -27)])],
    },
}

ROBE = {"girl": ("#4e2e48", "#7c3f59")}  # her cape hexes (clothing-exact) for the robe under a re-posed arm

# the girl's other arm (the lantern-staff arm, screen-left in s / se) for sets that re-pose both arms
ARM_MASKS_OFF = {
    "girl": {
        "s": [("clear", [(-26, -47), (-19, -47), (-19, -40), (-26, -40)]),
              ("flat", [(-19, -48), (-9, -48), (-9, -30), (-21, -30)])],
        "se": [("clear", [(-26, -48), (-19, -48), (-19, -40), (-26, -40)]),
               ("flat", [(-19, -48), (-9, -48), (-9, -32), (-21, -32)])],
    },
}

# shoulders (screen-left / screen-right) and which one is "near" (camera side) per dir, from v5 sockets base
BASE_SRC = {("boy", "e"): ("action", "slash1_e", 2)}
NEAR_SIDE = {"s": "R", "se": "R", "e": "R", "ne": "L", "n": "L"}  # hero's weapon arm on screen


_clean = {}


def clean_src(f):
    """v5 frame with the baked weapon removed where we can: the girl's lantern staff (girl_erase)."""
    if f.hero != "girl":
        return f.src
    key = (f.kind, f.anim, f.i)
    if key not in _clean:
        import girl_erase
        o = f.s.get("off")
        if key in girl_erase.MANUAL_CLEAR:
            _clean[key] = girl_erase.manual_clear(f.src, girl_erase.MANUAL_CLEAR[key])
        elif o is None or f.tumble:
            _clean[key] = f.src
        else:
            hand = (f.src_anchor[0] + o[0], f.src_anchor[1] + o[1])
            _clean[key] = despeck(girl_erase.erase_staff(f.src, f.dir, f.src_anchor, hand))
    return _clean[key]


def poly_mask(cell, anchor, pts, dx=0, dy=0):
    im = Image.new("L", cell, 0)
    ImageDraw.Draw(im).polygon([(p[0] + anchor[0] + dx, p[1] + anchor[1] + dy) for p in pts], fill=255)
    return np.array(im) > 0


def base_body(hero, d, i=0, src=None, cell=W.ACT_CELL, anchor=W.ACT_ANCHOR, keep_arms=False, erase_off=False):
    """v5 frame (default idle_<d> frame i) placed in cell, arms (and baked hip sword) erased."""
    kind, anim, fi = src or BASE_SRC.get((hero, d)) or ("move", "idle_" + d, i % 4)
    f = W.frame(hero, kind, anim, fi)
    arr = W.place(clean_src(f), f.src_anchor, cell, anchor)
    if keep_arms:
        return arr, f
    ds = f.ds("neck") if anim.startswith("idle") else (0, 0)
    clear = np.zeros(arr.shape[:2], bool)
    fill = np.zeros(arr.shape[:2], bool)
    masks = list(ARM_MASKS[hero].get(d, []))
    if erase_off:
        masks += ARM_MASKS_OFF.get(hero, {}).get(d, [])
    for mode, pts in masks:
        m = poly_mask(cell, anchor, pts, ds[0], ds[1])
        if mode == "clear":
            clear |= m
        elif mode == "fill":
            fill |= m
    flat = np.zeros(arr.shape[:2], bool)
    for mode, pts in masks:
        if mode == "flat":
            flat |= poly_mask(cell, anchor, pts, ds[0], ds[1])
    out = W.erase(arr, clear, fill | flat)
    if flat.any():
        out = _flatten(out, flat & (arr[:, :, 3] > 0), robe=ROBE.get(hero))
    out = W.reink_orphans(out)
    return out, f


def _flatten(a, region, ink=W.INK, robe=None):
    """repaint region with the dominant colour of the body pixels around it (the robe in the arm's shadow);
    silhouette edges inked."""
    out = a.copy()
    for comp in C.components(region):
        ring = C.dilate(comp, 2) & ~region & (a[:, :, 3] > 0)
        cols = a[ring][:, :3]
        keep = cols.astype(int).sum(axis=1) > 110
        cols = cols[keep] if keep.any() else cols
        if len(cols) == 0:
            continue
        vals, counts = np.unique(cols, axis=0, return_counts=True)
        out[comp, :3] = vals[counts.argmax()]
        out[comp, 3] = 255
        if robe:  # girl: the robe under the arm in her cape purples, darker toward the silhouette
            out[comp] = W.rgba(robe[1])
            al = (out[:, :, 3] > 0) & ~comp | comp
            near = comp & C.dilate(~al, 1)  # 1 px: a 2 px band read as a dark patch on the narrow s/se panels
            out[near] = W.rgba(robe[0])
            out[comp & (C.dilate(~(comp | (a[:, :, 3] > 0)), 1))] = W.rgba(ink)
    al = out[:, :, 3] > 0
    edge = region & C.dilate(~al)
    out[edge] = W.rgba(ink)
    return out


# arm roots (screen-left, screen-right) on the base body of each dir, feet px. "back" = which root sits behind
# the torso (drawn under the body) in that view.
SHOULDER = {
    "boy": {"s": ((-14, -50), (14, -50)), "se": ((-13, -50), (12, -50)), "e": ((-4, -54), (3, -54)),
            "ne": ((-14, -48), (11, -48)), "n": ((-15, -50), (15, -50))},
    "girl": {"s": ((-9, -50), (13, -49)), "se": ((-8, -50), (12, -48)), "e": ((-4, -52), (4, -52)),
             "ne": ((-13, -48), (8, -48)), "n": ((-13, -50), (12, -50))},
}
BACK_ARM = {"s": None, "se": None, "e": "L", "ne": None, "n": None}


def torso_shift(arr, anchor, waist_fy, dx, dy):
    """move rows above the waist by (dx, dy); legs stay (lunge lean, breathing bob)."""
    if not dx and not dy:
        return arr
    y = anchor[1] + waist_fy
    top = np.zeros_like(arr)
    top[:y] = arr[:y]
    top = np.roll(np.roll(top, dy, 0), dx, 1)
    out = arr.copy()
    if dx:
        out[:y] = 0
    m = top[:, :, 3] > 0
    out[m] = top[m]
    return out


# ------------------------------------------------------------------ arm painter
def elbow(sh, hand, l1, l2, pref):
    """pref: 'down' | 'up' | 'out' (away from x=0) | 'in' | (x, y) point the elbow should lean to."""
    a, b = W.ik(sh, hand, l1, l2, 1), W.ik(sh, hand, l1, l2, -1)
    if isinstance(pref, tuple):
        key = lambda e: (e[0] - pref[0]) ** 2 + (e[1] - pref[1]) ** 2
    elif pref == "down":
        key = lambda e: -e[1]
    elif pref == "up":
        key = lambda e: e[1]
    elif pref == "out":
        key = lambda e: -abs(e[0])
    else:
        key = lambda e: abs(e[0])
    return min((a, b), key=key)


def arm(hero, sh, hand, bend, cell, anchor, l1=10, l2=9, fist=True):
    """returns (arm_layer, hand_layer, elbow). Upper sleeve, forearm, hand, each 1 px inked."""
    S = W.SLEEVE[hero]
    el = elbow(sh, hand, l1, l2, bend)
    up = W.Layer(cell, anchor)
    up.thick(sh, el, 5, S["sleeve"][1])
    up.disc(sh, 3, S["sleeve"][1])
    # light along the top edge of the sleeve
    up.line((sh[0], sh[1] - 2), (el[0], el[1] - 2), S["sleeve"][2])
    up.line((sh[0], sh[1] + 2), (el[0], el[1] + 2), S["sleeve"][0])
    fo = W.Layer(cell, anchor)
    fo.thick(el, hand, 4, S["fore"][1])
    fo.line((el[0], el[1] - 1), (hand[0], hand[1] - 1), S["fore"][2])
    hl = W.Layer(cell, anchor)
    hl.disc(hand, 2.2 if fist else 1.6, S["hand"][1])
    hl.px(hand[0] - 1, hand[1] + 1, S["hand"][0])
    hl.px(hand[0] + 1, hand[1] + 1, S["hand"][0])
    a = up.a.copy()
    W.over(a, fo.a)
    lay = W.Layer(cell, anchor)
    lay.a = a
    lay.outline(S["ink"])
    hl.outline(S["ink"])
    return lay.a, hl.a, el


# ------------------------------------------------------------------ weapons
def shaft(lay, p, q, ramp, w=2):
    u = W.norm((q[0] - p[0], q[1] - p[1]))
    n = (-u[1], u[0])
    lay.line(p, q, ramp[2])
    if w >= 2:
        side = n if n[1] >= 0 else (-n[0], -n[1])  # dark side faces down
        lay.line(W.add(p, side), W.add(q, side), ramp[1])
        lay.line(p, q, ramp[2])
        if w >= 3:
            lay.line(W.add(p, side, -1), W.add(q, side, -1), ramp[3])


def spear(cell, anchor, p0, p1, length=None):
    """p0 = butt, p1 = tip. Wood shaft, steel leaf head, gold collar, short ribbon."""
    u = W.norm((p1[0] - p0[0], p1[1] - p0[1]))
    n = (-u[1], u[0])
    hb = W.add(p1, u, -9)  # head base
    sh = W.Layer(cell, anchor)
    shaft(sh, p0, W.add(hb, u, 1), RAMP["wood"], 2)
    sh.outline(RAMP["wood"][0])
    hd = W.Layer(cell, anchor)
    hd.poly([W.add(hb, n, 2.2), W.add(W.add(hb, u, 3), n, 2.6), p1, W.add(W.add(hb, u, 3), n, -2.6),
             W.add(hb, n, -2.2)], RAMP["steel"][2])
    hd.line(W.add(hb, u, 1), W.add(p1, u, -1), RAMP["steel"][3])
    hd.line(W.add(W.add(hb, u, 2), n, -1.6), W.add(p1, u, -2), RAMP["steel"][1])
    hd.outline(RAMP["steel"][0])
    col = W.Layer(cell, anchor)
    col.thick(W.add(hb, u, -1), W.add(hb, u, 0), 3, RAMP["gold"][2])
    col.px(*W.add(hb, u, -1), RAMP["gold"][3])
    col.thick(p0, W.add(p0, u, 1), 3, RAMP["gold"][1])
    col.outline(RAMP["gold"][0])
    out = sh.a.copy()
    W.over(out, col.a)
    W.over(out, hd.a)
    return out


def bow_points(G, f, h, depth):
    """limb polyline of a braced recurve: grip G, f = unit toward the target, h = half length."""
    v = (-f[1], f[0])
    pts = []
    for k in range(-10, 11):
        t = k / 10.0
        back = depth * (t * t) - (0.9 * depth * (abs(t) ** 6))  # tips flick forward a little (recurve)
        pts.append((G[0] + v[0] * h * t - f[0] * back, G[1] + v[1] * h * t - f[1] * back))
    return pts


def bow(cell, anchor, wp):
    """wp: G grip, f aim unit, h half length, depth limb curve, pull: string nock point or None (braced),
    arrow: True to draw a nocked arrow from the nock point (or the string middle) through the grip."""
    G, f, h, depth = wp["G"], W.norm(wp["f"]), wp.get("h", 17), wp.get("depth", 6)
    pts = bow_points(G, f, h, depth)
    top, bot = pts[-1], pts[0]
    nock = wp.get("pull") or W.lerp(top, bot, 0.5)
    st = W.Layer(cell, anchor)
    st.line(top, nock, RAMP["string"][1])
    st.line(nock, bot, RAMP["string"][1])
    lb = W.Layer(cell, anchor)
    for a, b in zip(pts[:-1], pts[1:]):
        lb.thick(a, b, 2, RAMP["wood"][2])
    for a, b in zip(pts[:-1], pts[1:]):
        lb.line(W.add(a, f, 0.6), W.add(b, f, 0.6), RAMP["wood"][3])
    lb.thick(W.add(G, (-f[1], f[0]), -2), W.add(G, (-f[1], f[0]), 2), 3, RAMP["leather"][2])  # grip wrap
    lb.px(*top, RAMP["gold"][2])
    lb.px(*bot, RAMP["gold"][2])
    lb.outline(RAMP["wood"][0])
    out = st.a.copy()
    W.over(out, lb.a)
    if wp.get("arrow"):
        W.over(out, arrow(cell, anchor, {"p0": nock, "p1": W.add(G, f, wp.get("tip", 7))}))
    return out


def arrow(cell, anchor, wp):
    p0, p1 = wp["p0"], wp["p1"]
    u = W.norm((p1[0] - p0[0], p1[1] - p0[1]))
    n = (-u[1], u[0])
    sh = W.Layer(cell, anchor)
    sh.line(p0, p1, RAMP["wood"][3])
    sh.line(W.add(p0, n, 1), W.add(W.add(p0, u, 4), n, 1), RAMP["feather"][2])
    sh.line(W.add(p0, n, -1), W.add(W.add(p0, u, 4), n, -1), RAMP["feather"][1])
    sh.outline(RAMP["wood"][0])
    hd = W.Layer(cell, anchor)
    hb = W.add(p1, u, -3)
    hd.poly([W.add(hb, n, 1.6), p1, W.add(hb, n, -1.6)], RAMP["steel"][2])
    hd.px(*W.add(p1, u, -1), RAMP["steel"][3])
    hd.outline(RAMP["steel"][0])
    out = sh.a.copy()
    W.over(out, hd.a)
    return out


def quiver(cell, anchor, wp):
    """leather tube from p0 (bottom) to p1 (mouth) with three fletched arrow ends poking out."""
    p0, p1 = wp["p0"], wp["p1"]
    u = W.norm((p1[0] - p0[0], p1[1] - p0[1]))
    n = (-u[1], u[0])
    fl = W.Layer(cell, anchor)
    for k, (o, c) in enumerate(((-1.5, 2), (0.5, 1), (2.0, 2))):
        a = W.add(W.add(p1, n, o), u, -1)
        b = W.add(a, u, 5 + (k % 2))
        fl.thick(a, b, 2, RAMP["feather"][c])
    fl.outline(RAMP["feather"][0])
    q = W.Layer(cell, anchor)
    q.thick(p0, p1, 4, RAMP["leather"][2])
    q.line(W.add(p0, n, -1), W.add(p1, n, -1), RAMP["leather"][3])
    q.line(W.add(p0, n, 2), W.add(p1, n, 2), RAMP["leather"][1])
    q.thick(W.add(p1, u, -1), W.add(p1, u, -2), 4, RAMP["gold"][2])
    q.outline(RAMP["leather"][0])
    out = fl.a.copy()
    W.over(out, q.a)
    return out


SABER = {"edge": "#ebe4d9", "body": "#f4e0b6", "spine": "#e6a960", "gold": "#f2d089", "grip": "#554866",
         "ink": "#33283a"}  # the v5 boy's curved sword, from his v5 slash frames


def saber(cell, anchor, wp):
    """the boy's v5 curved sword re-drawn for procedural poses: p0 pommel, p1 tip; the blade bows toward
    -n (tip lifts when the blade points forward)."""
    p0, p1 = wp["p0"], wp["p1"]
    u = W.norm((p1[0] - p0[0], p1[1] - p0[1]))
    n = (-u[1], u[0])
    if n[1] > 0:
        n = (-n[0], -n[1])  # bow upward on screen
    L = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
    g = min(6.0, L * 0.3)
    guard = W.add(p0, u, g)
    bl = W.Layer(cell, anchor)
    pts = []
    steps = max(2, int(L - g))
    for k in range(steps + 1):
        t = k / steps
        c = W.add(W.add(guard, u, (L - g) * t), n, 2.5 * t * t)
        pts.append(c)
    for a, b in zip(pts[:-1], pts[1:]):
        bl.line(a, b, SABER["body"])
        bl.line(W.add(a, n, -1), W.add(b, n, -1), SABER["edge"])
    for a, b in zip(pts[:-3], pts[1:-2]):
        bl.line(W.add(a, n, 1), W.add(b, n, 1), SABER["spine"])
    bl.outline(SABER["ink"])
    gr = W.Layer(cell, anchor)
    gr.line(p0, guard, SABER["grip"])
    gr.px(*p0, SABER["gold"])
    gr.line(W.add(guard, n, -2.2), W.add(guard, n, 2.2), SABER["gold"])
    gr.px(*guard, SABER["spine"])
    gr.outline(SABER["ink"])
    out = bl.a.copy()
    W.over(out, gr.a)
    return out


def sword(cell, anchor, wp):
    """wp: p0 pommel, p1 tip (or G grip centre + ang + length). grip 6 px, gold guard, steel blade.
    sheathed=True draws a leather scabbard over the blade."""
    if wp.get("style") == "saber" and not wp.get("sheathed"):
        return saber(cell, anchor, wp)
    p0, p1 = wp["p0"], wp["p1"]
    u = W.norm((p1[0] - p0[0], p1[1] - p0[1]))
    n = (-u[1], u[0])
    L = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
    g = min(6.0, L * 0.3)
    guard = W.add(p0, u, g)
    bl = W.Layer(cell, anchor)
    if wp.get("sheathed"):
        bl.thick(W.add(guard, u, 1), W.add(p1, u, 1), 3, RAMP["leather"][2])
        bl.line(W.add(W.add(guard, u, 1), n, -1), W.add(p1, n, -1), RAMP["leather"][3])
        bl.thick(W.add(p1, u, -1), W.add(p1, u, 1), 3, RAMP["gold"][2])
        bl.outline(RAMP["leather"][0])
    else:
        side = n if n[1] >= 0 else (-n[0], -n[1])
        bl.line(W.add(guard, u, 1), p1, RAMP["steel"][3])
        bl.line(W.add(W.add(guard, u, 1), side, 1), W.add(W.add(p1, u, -2), side, 1), RAMP["steel"][2])
        bl.outline(RAMP["steel"][0])
    gr = W.Layer(cell, anchor)
    gr.line(p0, guard, RAMP["leather"][2])
    gr.px(*p0, RAMP["gold"][2])
    gr.line(W.add(guard, n, -2.4), W.add(guard, n, 2.4), RAMP["gold"][2])
    gr.px(*guard, RAMP["gold"][3])
    gr.outline(RAMP["gold"][0])
    out = bl.a.copy()
    W.over(out, gr.a)
    return out


def knife(cell, anchor, wp):
    """short knife: p0 pommel, p1 tip; grip 4, small guard, 8-10 px blade."""
    p0, p1 = wp["p0"], wp["p1"]
    u = W.norm((p1[0] - p0[0], p1[1] - p0[1]))
    n = (-u[1], u[0])
    guard = W.add(p0, u, 4)
    bl = W.Layer(cell, anchor)
    if wp.get("sheathed"):
        bl.thick(W.add(guard, u, 1), p1, 3, RAMP["leather"][1])
        bl.line(W.add(guard, u, 1), p1, RAMP["leather"][3])
        bl.outline(RAMP["leather"][0])
    else:
        bl.poly([W.add(W.add(guard, u, 1), n, 1.4), p1, W.add(W.add(guard, u, 1), n, -1.4)], RAMP["steel"][2])
        bl.line(W.add(guard, u, 1), W.add(p1, u, -1), RAMP["steel"][3])
        bl.outline(RAMP["steel"][0])
    gr = W.Layer(cell, anchor)
    gr.line(p0, guard, RAMP["cloth"][2])
    gr.px(*p0, RAMP["charm"][2])
    gr.line(W.add(guard, n, -1.6), W.add(guard, n, 1.6), RAMP["gold"][2])
    gr.outline(RAMP["cloth"][0])
    out = bl.a.copy()
    W.over(out, gr.a)
    return out


def staff(cell, anchor, wp):
    """Light Bearer staff: p0 butt, p1 top. Wood shaft, gold ferrule and collar, a hook curling to `side`
    (+1 / -1 screen x, default away from the shaft lean), a lantern hanging plumb from the hook.
    glow 0 = lit, 1 = bright, 2 = bright + sparkle ring (cast charge)."""
    p0, p1 = wp["p0"], wp["p1"]
    u = W.norm((p1[0] - p0[0], p1[1] - p0[1]))
    n = (-u[1], u[0])
    side = wp.get("side") or (1 if u[0] >= 0 else -1)
    if n[0] * side < 0:
        n = (-n[0], -n[1])
    glow = wp.get("glow", 0)
    sh = W.Layer(cell, anchor)
    shaft(sh, p0, p1, RAMP["wood"], 2)
    # hook: up past the top, over to the side, and a short drop
    h1 = W.add(p1, u, 2)
    h2 = W.add(W.add(p1, u, 3), n, 2)
    h3 = W.add(W.add(p1, u, 2), n, 4)
    h4 = W.add(W.add(p1, u, 0), n, 5)
    for a, b in ((p1, h1), (h1, h2), (h2, h3), (h3, h4)):
        sh.line(a, b, RAMP["wood"][2])
    sh.px(*h2, RAMP["wood"][3])
    sh.outline(RAMP["wood"][0])
    col = W.Layer(cell, anchor)
    col.thick(W.add(p1, u, -4), W.add(p1, u, -3), 3, RAMP["gold"][2])
    col.px(*W.add(p1, u, -4), RAMP["gold"][3])
    col.thick(p0, W.add(p0, u, 1), 3, RAMP["gold"][1])
    col.outline(RAMP["gold"][0])
    # lantern hangs plumb from the hook end
    hx, hy = round(h4[0]), round(h4[1])
    ln = W.Layer(cell, anchor)
    ln.px(hx, hy + 1, RAMP["gold"][1])  # bail
    top, bot = hy + 3, hy + 9
    for x in range(hx - 2, hx + 3):  # cap
        ln.px(x, hy + 2, RAMP["gold"][2])
    ln.px(hx, hy + 2, RAMP["gold"][3])
    for y in range(top, bot + 1):
        for x in range(hx - 2, hx + 3):
            edge = y == bot or x in (hx - 2, hx + 2)
            c = RAMP["gold"][1] if edge else (RAMP["lantern"][3] if glow else RAMP["lantern"][2])
            ln.px(x, y, c)
    ln.px(hx, bot, RAMP["gold"][2])
    ln.px(hx - 1, top + 1, RAMP["lantern"][3])
    ln.px(hx, top + 2, RAMP["lantern"][3])
    if not glow:
        ln.px(hx + 1, top + 4, RAMP["lantern"][1])
        ln.px(hx - 1, top + 4, RAMP["lantern"][1])
    ln.outline(RAMP["lantern"][0])
    out = sh.a.copy()
    W.over(out, col.a)
    W.over(out, ln.a)
    if glow >= 2:
        sp = W.Layer(cell, anchor)
        cx, cy = hx, (top + bot) / 2
        k = wp.get("flicker", 0)
        for j in range(12):
            a = math.radians(j * 30 + 15 * k)
            r = 6.5 if (j + k) % 2 else 8
            sp.px(cx + r * math.cos(a), cy + r * math.sin(a), RAMP["lantern"][3] if j % 3 else RAMP["lantern"][2])
        sp.a[out[:, :, 3] > 0] = 0
        W.over(out, sp.a)
    return out


def strap(cell, anchor, p, q, w=2):
    lay = W.Layer(cell, anchor)
    lay.thick(p, q, w, RAMP["leather"][2])
    lay.line(p, q, RAMP["leather"][3])
    lay.outline(RAMP["leather"][0])
    return lay.a


def despeck(a, maxpx=4):
    """drop small detached specks (erase leftovers): opaque 4-connected bits of <= maxpx pixels that carry no
    weapon / gear colour."""
    al = a[:, :, 3] > 0
    gear = C.color_mask(a, W.GEAR_HEXES)
    out = a.copy()
    for comp in C.components(al)[1:]:
        if comp.sum() <= maxpx and not (comp & gear).any():
            out[comp] = 0
    return out


def compose(body, parts):
    """parts: list of (z, rgba array); body has z 0. Higher z paints later."""
    out = np.zeros_like(body)
    items = sorted(parts + [(0.0, body)], key=lambda t: t[0])
    for z, a in items:
        W.over(out, a)
    out[out[:, :, 3] < 255] = 0
    return out


def lean_rows(arr, anchor, waist_fy, dx):
    """shift every row above waist_fy (feet px) by dx (torso lean), keep legs."""
    if not dx:
        return arr
    y = anchor[1] + waist_fy
    out = arr.copy()
    top = out[:y].copy()
    top = np.roll(top, dx, axis=1)
    if dx > 0:
        top[:, :dx] = 0
    else:
        top[:, dx:] = 0
    out[:y] = 0
    # keep legs pixels, then paste torso over
    out[y:] = arr[y:]
    m = top[:, :, 3] > 0
    out[:y][m] = top[m]
    return out


# ------------------------------------------------------------------ pose renderer
WEAPONS = {"spear": spear, "bow": bow, "arrow": arrow, "quiver": quiver, "sword": sword, "knife": knife, "staff": staff}


def render(hero, d, pose, cell=W.ACT_CELL, anchor=W.ACT_ANCHOR):
    """pose keys: body (kind, anim, i) | bob i, shift (dx, dy), torso (dx, dy), L / R arm dicts
    {hand, bend, z, hz}, weapon {kind, p0, p1, z}, extra [(z, arr)]."""
    body, f = base_body(hero, d, pose.get("bob", 0), pose.get("body"), cell, anchor,
                        keep_arms=pose.get("keep_arms", False), erase_off=pose.get("erase_off", False))
    tdx, tdy = pose.get("torso", (0, 0))
    body = torso_shift(body, anchor, -32, tdx, tdy)
    sx, sy = pose.get("shift", (0, 0))
    if sx or sy:
        body = np.roll(np.roll(body, sy, 0), sx, 1)
    parts = list(pose.get("extra", []))
    shL, shR = SHOULDER[hero][d]
    off = (sx + tdx, sy + tdy)
    for side, sh in (("L", shL), ("R", shR)):
        spec = pose.get(side)
        if not spec:
            continue
        sh = (sh[0] + off[0], sh[1] + off[1])
        al, hl, _ = arm(hero, sh, spec["hand"], spec.get("bend", "down"), cell, anchor)
        z = spec.get("z", 1.0)
        parts.append((z, al))
        parts.append((spec.get("hz", z + 0.05), hl))
    wps = ([pose["weapon"]] if pose.get("weapon") else []) + list(pose.get("weapons", []))
    for wp in wps:
        if wp["kind"] == "spear":
            parts.append((wp.get("z", 0.5), spear(cell, anchor, wp["p0"], wp["p1"])))
        else:
            parts.append((wp.get("z", 0.5), WEAPONS[wp["kind"]](cell, anchor, wp)))
    out = compose(body, parts)
    return despeck(out) if hero == "girl" else out


# ------------------------------------------------------------------ long-weapon helper
def reach_on_shaft(sh, p0, p1, t_want, lim, t_range=(0.0, 1.0)):
    """param t on segment p0->p1 nearest t_want whose point is within lim of the shoulder."""
    best = None
    steps = 80
    for k in range(steps + 1):
        t = t_range[0] + (t_range[1] - t_range[0]) * k / steps
        p = W.lerp(p0, p1, t)
        if math.hypot(p[0] - sh[0], p[1] - sh[1]) <= lim:
            if best is None or abs(t - t_want) < abs(best - t_want):
                best = t
    return best


def clamp_seg(G, u, back, fwd, cell=W.ACT_CELL, anchor=W.ACT_ANCHOR, ground=-3, margin=2):
    """shorten either end so the weapon stays above the ground line and inside the cell (reads as foreshortening)."""
    xmin, xmax = -anchor[0] + margin, cell[0] - anchor[0] - 1 - margin
    ymin = -anchor[1] + margin

    def lim(k, sgn):
        best = k
        for kk in range(int(k), -1, -1):
            p = W.add(G, u, sgn * kk)
            if p[1] <= ground and xmin <= p[0] <= xmax and p[1] >= ymin:
                return kk
            best = kk
        return 0
    return lim(back, -1), lim(fwd, 1)


def held(hero, d, G, ang, back, fwd, hands, kind="spear", z=0.5, off=(0, 0), arm_z=None, lim=18.5, fore=1.0,
         cell=W.ACT_CELL, anchor=W.ACT_ANCHOR, rear=None):
    """Weapon gripped at G (feet px) pointing at screen angle ang (deg, 0 = right, 90 = down).
    hands: {"L": (along_px, bend, z, hz) , "R": ...} along_px = grip distance from G along the shaft
    (clamped to arm reach). fore scales the length (foreshortening). rear: the side whose hand is at G; the
    weapon slides toward that shoulder until the hand reaches. Returns pose fragment {weapon, L, R}."""
    u = (math.cos(math.radians(ang)), math.sin(math.radians(ang)))
    back, fwd = back * fore, fwd * fore
    shL, shR = SHOULDER[hero][d]
    shs = {"L": (shL[0] + off[0], shL[1] + off[1]), "R": (shR[0] + off[0], shR[1] + off[1])}
    if rear is None:
        rear = min(hands, key=lambda k: hands[k][0]) if hands else None
    G = tuple(G)
    if rear:
        for _ in range(40):
            sh = shs[rear]
            if math.hypot(G[0] - sh[0], G[1] - sh[1]) <= lim - 0.5:
                break
            v = W.norm((sh[0] - G[0], sh[1] - G[1]))
            G = (G[0] + v[0], G[1] + v[1])
    b2, f2 = clamp_seg(G, u, back, fwd, cell, anchor)
    p0, p1 = W.add(G, u, -b2), W.add(G, u, f2)
    out = {"weapon": {"kind": kind, "p0": p0, "p1": p1, "z": z}}
    Ltot = b2 + f2
    for side in ("L", "R"):
        if side not in hands or hands[side] is None:
            continue
        along, bend, az, hz = hands[side]
        sh2 = shs[side]
        t_want = (b2 + along * fore) / max(1e-3, Ltot)
        t = reach_on_shaft(sh2, p0, p1, t_want, lim, (0.02, 0.85))
        if t is None:
            # nearest shaft point, hand pulled to the reach limit (only happens for hands hidden by the body)
            t = min((k / 80 for k in range(81)), key=lambda tt: math.hypot(*(W.lerp(p0, p1, tt)[j] - sh2[j]
                                                                              for j in range(2))))
        out[side] = {"hand": W.lerp(p0, p1, t), "bend": bend, "z": az, "hz": hz}
    return out
