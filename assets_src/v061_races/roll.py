"""Real roll frames for the v0.6.1 race sheets (v5 rows roll_s..roll_n, 6 frames).

f0 / f5 (upright crouch / recovery) and f1 / f4 (dive lean / landing) go through the race's normal upright
reshape with the v5 roll sockets (they are posed; only `tumble` is set), so height matches idle and nothing
pops. f2 / f3 (the ball) keep the v5 recolour, are scaled about the ball's bottom centre (Sagiri x1.10,
Iwabe x1.15 wide, Rillkin already 0.72) by palette-index majority, and get race parts placed on the pose
(roll_pose.json: head / hip / feet per hero, dir, frame; auto-seeded from the hair, legs and outer masses,
then corrected by hand where the seed was wrong):
  Sagiri plumes trail opposite the travel; Rillkin tail arcs round the outside of the ball, lagging;
  Iwabe straw/moss crescent on the shoulder side + 2 moss flecks; Yomayu wing fan round the trailing half,
  antennae swept back from the head, ruff ring between head and hip.
s / n rows are not rotated: ball parts are squashed to 60 % height (in front for s, behind for n).
Sockets keep `tumble: true` (kits stay hidden during the roll).
"""
import copy
import json
import math
import os

import numpy as np

import common as C

HERE = os.path.dirname(os.path.abspath(__file__))
POSE_PATH = os.path.join(HERE, "roll_pose.json")
UPRIGHT = (0, 1, 4, 5)
BALL_SCALE = {"sagiri": (1.10, 1.10), "iwabe": (1.15, 1.0), "yomayu": (1.0, 1.0), "rillkin": (1.0, 1.0)}
TRAVEL = {"s": (0, 1), "se": (0.7, 0.7), "e": (1, 0), "ne": (0.7, -0.7), "n": (0, -1)}

_POSE = None


def poses():
    global _POSE
    if _POSE is None:
        _POSE = json.load(open(POSE_PATH)) if os.path.exists(POSE_PATH) else {}
    return _POSE


def seed_pose(f):
    """head = hair-mass centroid, hip = legs-hex centroid, feet = outer mass along head->hip (feet px)."""
    ax, ay = f.src_anchor
    skin, hair = C.body_masks(f, f.src, ax, ay)
    op = f.src[:, :, 3] > 0
    legs = C.color_mask(f.src, C.PARTS[f.hero]["legs"]) & op
    ys, xs = np.nonzero(hair) if hair.any() else np.nonzero(op)
    head = (xs.mean() - ax, ys.mean() - ay)
    ys, xs = np.nonzero(legs) if legs.any() else np.nonzero(op)
    hip = (xs.mean() - ax, ys.mean() - ay)
    ys, xs = np.nonzero(op)
    vx, vy = hip[0] - head[0], hip[1] - head[1]
    n = math.hypot(vx, vy) or 1.0
    proj = ((xs - ax) - head[0]) * vx / n + ((ys - ay) - head[1]) * vy / n
    far = proj >= np.percentile(proj, 88)
    feet = ((xs[far] - ax).mean(), (ys[far] - ay).mean())
    r = lambda p: [int(round(p[0])), int(round(p[1]))]
    return {"head": r(head), "hip": r(hip), "feet": r(feet)}


def pose_of(f):
    p = poses().get(f.hero, {}).get(f.dir, {})
    if str(f.i) in p:
        return p[str(f.i)]
    return seed_pose(f)


def write_seed():
    """(re)write roll_pose.json from the seeds, keeping entries marked "fixed": true."""
    old = poses()
    out = {}
    for hero in C.HEROES:
        _, _, frames = C.load_v5(hero, "action")
        out[hero] = {}
        for f in frames:
            if not f.anim.startswith("roll_"):
                continue
            prev = old.get(hero, {}).get(f.dir, {}).get(str(f.i))
            out[hero].setdefault(f.dir, {})[str(f.i)] = prev if prev and prev.get("fixed") else seed_pose(f)
    C._atomic_json(out, POSE_PATH)


# ------------------------------------------------------------------------------------------- ball helpers
def resample(arr, cx, by, sx, sy):
    """palette-index majority scale of arr about (cx, by) (bottom centre stays), no new colours."""
    if sx == 1.0 and sy == 1.0:
        return arr
    H, W = arr.shape[:2]
    out = np.zeros_like(arr)
    op = arr[:, :, 3] > 0
    lum = arr[:, :, :3].astype(int).sum(axis=2)
    for Y in range(H):
        y0 = by + (Y - by) / sy
        y1 = by + (Y + 1 - by) / sy
        yy = [y for y in range(int(math.floor(y0)), int(math.ceil(y1))) if 0 <= y < H and y + 0.5 >= y0 and y + 0.5 < y1]
        if not yy:
            yy = [int(round(y0))] if 0 <= int(round(y0)) < H else []
        for X in range(W):
            x0 = cx + (X - cx) / sx
            x1 = cx + (X + 1 - cx) / sx
            xx = [x for x in range(int(math.floor(x0)), int(math.ceil(x1))) if 0 <= x < W and x + 0.5 >= x0 and x + 0.5 < x1]
            if not xx:
                xx = [int(round(x0))] if 0 <= int(round(x0)) < W else []
            cand = [(y, x) for y in yy for x in xx]
            o = [(y, x) for y, x in cand if op[y, x]]
            if not o or 2 * len(o) < len(cand):
                continue
            cnt = {}
            for y, x in o:
                k = tuple(arr[y, x, :3])
                c = cnt.get(k)
                cnt[k] = (c[0] + 1, lum[y, x]) if c else (1, lum[y, x])
            best = max(cnt.items(), key=lambda kv: (kv[1][0], -kv[1][1]))[0]
            out[Y, X, :3] = best
            out[Y, X, 3] = 255
    return out


def ball_geom(arr):
    ys, xs = np.nonzero(arr[:, :, 3] > 0)
    cx, cy = (xs.min() + xs.max()) / 2.0, (ys.min() + ys.max()) / 2.0
    R = max(xs.max() - xs.min(), ys.max() - ys.min()) / 2.0
    return cx, cy, R, ys.max()


_RIM = None
NA = 144


def set_ball(op, cx, cy):
    """silhouette radius per angle, smoothed (max over 7, then mean over 5) so parts follow a calm rim."""
    global _RIM
    H, W = op.shape
    rs = []
    for k in range(NA):
        a = 2 * math.pi * k / NA
        last, r = 0.0, 0.0
        while r < 60:
            x, y = int(round(cx + math.cos(a) * r)), int(round(cy + math.sin(a) * r))
            if not (0 <= x < W and 0 <= y < H):
                break
            if op[y, x]:
                last = r
            r += 0.5
        rs.append(last)
    rs = np.array(rs)
    mx = np.array([rs[[(k + j) % NA for j in range(-3, 4)]].max() for k in range(NA)])
    _RIM = np.array([mx[[(k + j) % NA for j in range(-2, 3)]].mean() for k in range(NA)])


def rim(a, cx, cy, off=0.0):
    """point on the (smoothed) ball rim along angle a, pushed out by off."""
    k = (a % (2 * math.pi)) / (2 * math.pi) * NA
    k0 = int(k) % NA
    t = k - int(k)
    r = _RIM[k0] * (1 - t) + _RIM[(k0 + 1) % NA] * t
    return cx + math.cos(a) * (r + off), cy + math.sin(a) * (r + off)


def rim_pts(cx, cy, a0, a1, off=0.0, n=24):
    return [rim(a0 + (a1 - a0) * k / (n - 1), cx, cy, off) for k in range(n)]


def arc_pts(cx, cy, rx, ry, a0, a1, n=24):
    return [(cx + rx * math.cos(a0 + (a1 - a0) * k / (n - 1)), cy + ry * math.sin(a0 + (a1 - a0) * k / (n - 1)))
            for k in range(n)]


# ------------------------------------------------------------------------------------------- race ball parts
def ball_parts(race, f, arr, anchor, pose, geom, s_scale):
    """returns (layer_over, layer_under) RGBA layers of race parts for a ball frame (cell px)."""
    H, W = arr.shape[:2]
    ax, ay = anchor
    cx, cy, R, _ = geom
    set_ball(arr[:, :, 3] > 0, cx, cy)
    sq = 0.6 if f.dir in ("s", "n") else 1.0
    tx, ty = TRAVEL[f.dir]
    trail = math.atan2(-ty * sq, -tx) if (tx or ty) else math.pi / 2
    hx, hy = ax + pose["head"][0] * s_scale[0], ay + pose["head"][1] * s_scale[1]
    px_, py_ = ax + pose["hip"][0] * s_scale[0], ay + pose["hip"][1] * s_scale[1]
    a_head = math.atan2(hy - cy, hx - cx)
    a_hip = math.atan2(py_ - cy, px_ - cx)
    over = C.Canvas((H, W), (0, 0))
    under = C.Canvas((H, W), (0, 0))
    if race == "sagiri":
        import sagiri as M
        # two plumes from the head, trailing opposite the travel
        dx, dy = math.cos(trail), math.sin(trail)
        hx, hy = rim(a_head, cx, cy, -2.0)
        for k, L in enumerate((12, 9)):
            for t in range(L):
                x = hx + dx * t + (-dy) * (k * 2 - 1) * (t / float(L)) * 2
                y = hy + dy * t * sq + dx * (k * 2 - 1) * (t / float(L)) * 2
                over.px(x, y, M.PLUME[1] if t > 2 else M.PLUME[0])
                if t < L * 0.6:
                    over.px(x, y + 1, M.PLUME[0])
        return over.arr(), under.arr()
    if race == "rillkin":
        import rillkin as M
        # tail arcs round the outside of the ball from the hip, lagging ~70 deg
        side = 1 if math.sin(trail - a_hip) >= 0 else -1
        pts = rim_pts(cx, cy, a_hip, a_hip + side * math.radians(80), 0.5, 14)
        for k, (x, y) in enumerate(pts):
            r = int(round(2.4 - 1.4 * k / 13.0))
            (over if f.dir == "s" else under).ell(x, y, r, max(1, int(round(r * sq))), M.TAIL[1])
        for k, (x, y) in enumerate(pts[:10]):
            (over if f.dir == "s" else under).px(x, y, M.TAIL[2])
        return over.arr(), under.arr()
    if race == "iwabe":
        import iwabe as M
        # straw crescent with a moss top on the shoulder side (towards the head), over the ball rim
        for k, (x, y) in enumerate(rim_pts(cx, cy, a_head - 0.9, a_head + 0.9, 0.0, 30)):
            ux, uy = math.cos(a_head), math.sin(a_head)
            for d in range(4):
                X, Y = x - (math.cos(math.atan2(y - cy, x - cx))) * d, y - (math.sin(math.atan2(y - cy, x - cx))) * d * sq
                col = M.MOSS[1] if d == 0 else (M.STRAW[2] if (k + d) % 3 else M.STRAW[1])
                over.px(X, Y, col)
        for k in (0, 1):
            a = a_hip + (k - 0.5) * 0.8
            over.px(cx + math.cos(a) * R * 0.5, cy + math.sin(a) * R * 0.5 * sq, M.MOSS[2])
        return over.arr(), under.arr()
    if race == "yomayu":
        import yomayu as M
        wing = M.WING[f.hero]
        # fan round the trailing half: solid band (polygon) from just inside the rim to 4 px out, a lighter
        # outer edge row, rib lines every ~25 deg
        inner = rim_pts(cx, cy, trail - 1.4, trail + 1.4, -1.0, 28)
        outer = rim_pts(cx, cy, trail - 1.4, trail + 1.4, 3.5, 28)
        under.poly(inner + outer[::-1], wing[1])
        for k in range(len(outer) - 1):
            under.line(outer[k], outer[k + 1], wing[2])
        for k in range(2, 26, 6):
            under.line(inner[k], outer[k], wing[0])
        ex, ey = rim(trail, cx, cy, 2.0)
        under.px(ex, ey, M.EYE)
        under.px(ex + 1, ey, M.EYE)
        # antennae swept back from the head (away from the travel)
        for side in (-1, 1):
            a = trail + side * 0.35
            for t in range(9):
                over.px(hx + math.cos(a) * t, hy + math.sin(a) * t * sq, M.ANT[0])
            over.px(hx + math.cos(a) * 9 + math.cos(a + side * 1.5), hy + (math.sin(a) * 9 + math.sin(a + side * 1.5)) * sq,
                    M.ANT[1])
        # ruff ring between head and hip
        mx, my = (hx * 2 + px_) / 3.0, (hy * 2 + py_) / 3.0
        for k, (x, y) in enumerate(arc_pts(mx, my, 3, 2, 0, 2 * math.pi, 14)):
            over.px(x, y, M.RUFF[1] if k % 3 else M.RUFF[0])
        return over.arr(), under.arr()
    return over.arr(), under.arr()


# ------------------------------------------------------------------------------------------- entry
def frame(mod, f):
    race = mod.RACE
    cell, anchor = mod.CELLS[f.kind]
    upright = (5,) if race == "sagiri" else UPRIGHT  # Sagiri crouch f0-f4: long shins under a crouch read wrong
    if f.i in upright:
        pf = copy.copy(f)
        pf.tumble = False
        a, s = mod.frame(pf)
        if hasattr(mod, "_BL") and id(pf) in mod._BL:
            mod._BL[id(f)] = mod._BL[id(pf)]
        return a, s
    a, s = mod.frame(f)  # tumble path: recoloured (and, for Rillkin, scaled) ball
    pose = pose_of(f)
    sx, sy = BALL_SCALE[race]
    rs = (0.72, 0.72) if race == "rillkin" else (1.0, 1.0)
    cx0, cy0, R0, bot = ball_geom(a)
    a = resample(a, cx0, bot, sx, sy)
    geom = ball_geom(a)
    ax, ay = anchor
    # pose in the scaled cell: head/hip scaled about the same bottom centre
    def tr(p):
        X = ax + p[0] * rs[0]
        Y = ay + p[1] * rs[1]
        return [(cx0 + (X - cx0) * sx) - ax, (bot + (Y - bot) * sy) - ay]
    sp = {k: tr(v) for k, v in pose.items() if k in ("head", "hip", "feet")}
    over, under = ball_parts(race, f, a, anchor, sp, geom, (1.0, 1.0))
    # parts never reach below the ball's bottom (the feet line rule) nor the cell border: clip, then outline
    bot2 = geom[3]
    for lay in (over, under):
        lay[bot2:] = 0
        lay[:, :2] = 0
        lay[:, -2:] = 0
        lay[:2] = 0
    over, under = C.outlined(over, mod.INK), C.outlined(under, mod.INK)
    if f.dir == "n":  # seen from behind: every part sits behind the ball
        C.under(a, C.under(over.copy(), under))
    else:
        C.under(a, under)
        C.over(a, over)
    # keep everything inside the cell (an outline ring may reach the border)
    a[:, :1] = 0
    a[:, -1:] = 0
    a[:1] = 0
    if hasattr(mod, "_BL"):
        mod._BL[id(f)] = C.bottom_y(a)
    return a, s
