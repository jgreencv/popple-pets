"""v0.6.2 weapon sets: shared helpers (loading v5, hard-pixel raster, erase/fill, compose).

Built on assets_src/v061_races/common.py (imported, not copied). Every output pixel is either a copied v5 pixel or a
pixel painted with a fixed hex from the ramps below, so v5 clothing hexes stay pixel-exact.

Feet px: (fx, fy) relative to the feet anchor, y negative going up.
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "assets_src", "v061_races"))
import common as C  # noqa: E402

V5 = C.V5
OUT = os.path.join(ROOT, "assets", "sprites", "v062")
MOVE_CELL, MOVE_ANCHOR = (64, 96), (32, 95)
ACT_CELL, ACT_ANCHOR = (112, 120), (56, 116)
DIRS = ["s", "se", "e", "ne", "n"]
INK = "#130b0f"

# ------------------------------------------------------------------ weapon / gear ramps (never clothing hexes)
RAMP = {
    "wood": ["#3a2418", "#6e4a2c", "#94683e", "#bf9058"],      # ink, dark, mid, light
    "steel": ["#22222e", "#5d6479", "#a3abc0", "#e3e8f2"],
    "gold": ["#3a2a14", "#9c7330", "#d6a646", "#f6dc8c"],
    "leather": ["#2a1810", "#5b3925", "#7d5134", "#a06c45"],
    "string": ["#2a2630", "#d9d2c0"],
    "cloth": ["#2c1a12", "#3f6f73", "#5f9a92", "#9fd0bf"],     # beast tamer charm sash (teal)
    "charm": ["#2c1a12", "#b5534a", "#e98a5e", "#ffd98a"],     # charm beads / glow
    "lantern": ["#3a2418", "#c76a2a", "#f2a845", "#fff0b0"],
    "feather": ["#2a2630", "#b9b4c4", "#ece9f2"],
}
GEAR_HEXES = sorted({h for r in RAMP.values() for h in r})

SKIN = {"boy": ["#cd8366", "#ebb892"], "girl": ["#db947d", "#edc2a5", "#f5e3ce"]}
SLEEVE = {  # procedural arm ramps: (shadow, mid, light) of the v5 sleeve, forearm/cuff, hand
    "boy": {"sleeve": ["#64272e", "#953c39", "#bd513f"], "fore": ["#4e2c2a", "#683d31", "#824d2f"],
            "hand": ["#cd8366", "#ebb892"], "ink": "#130b0f"},
    "girl": {"sleeve": ["#c6a49b", "#edc2a5", "#f5e3ce"], "fore": ["#c6a49b", "#edc2a5", "#f5e3ce"],
             "hand": ["#db947d", "#edc2a5"], "ink": "#10090b"},
}


def rgba(h):
    return C.rgba(h)


# ------------------------------------------------------------------ v5 frames
_cache = {}


def v5(hero, kind):
    key = (hero, kind)
    if key not in _cache:
        js, sk, frames = C.load_v5(hero, kind)
        _cache[key] = (js, sk, {(f.anim, f.i): f for f in frames}, frames)
    return _cache[key]


def frame(hero, kind, anim, i):
    return v5(hero, kind)[2][(anim, i)]


def place(arr, src_anchor, cell, anchor, dx=0, dy=0):
    """copy arr into a new cell with its feet anchor moved to anchor (+dx, dy); clipped at cell edges."""
    W, H = cell
    out = np.zeros((H, W, 4), np.uint8)
    ox, oy = anchor[0] - src_anchor[0] + dx, anchor[1] - src_anchor[1] + dy
    h, w = arr.shape[:2]
    ys, xs = max(0, oy), max(0, ox)
    ye, xe = min(H, oy + h), min(W, ox + w)
    if ye > ys and xe > xs:
        out[ys:ye, xs:xe] = arr[ys - oy:ye - oy, xs - ox:xe - ox]
    return out


# ------------------------------------------------------------------ raster
class Layer:
    """hard-pixel layer in feet px. z buffer-free: later paints win."""

    def __init__(self, cell, anchor):
        self.W, self.H = cell
        self.ax, self.ay = anchor
        self.a = np.zeros((self.H, self.W, 4), np.uint8)

    def P(self, x, y):
        return int(round(x)) + self.ax, int(round(y)) + self.ay

    def px(self, x, y, h):
        X, Y = self.P(x, y)
        if 0 <= X < self.W and 0 <= Y < self.H:
            self.a[Y, X] = rgba(h)

    def pxi(self, X, Y, h):
        if 0 <= X < self.W and 0 <= Y < self.H:
            self.a[Y, X] = rgba(h)

    def line(self, p, q, h):
        for X, Y in bres(self.P(*p), self.P(*q)):
            self.pxi(X, Y, h)

    def thick(self, p, q, w, h):
        """line of width w (square brush, centred)."""
        r0 = -(w - 1) // 2
        for X, Y in bres(self.P(*p), self.P(*q)):
            for oy in range(r0, r0 + w):
                for ox in range(r0, r0 + w):
                    self.pxi(X + ox, Y + oy, h)

    def disc(self, c, r, h):
        X, Y = self.P(*c)
        rr = int(math.ceil(r))
        for oy in range(-rr, rr + 1):
            for ox in range(-rr, rr + 1):
                if ox * ox + oy * oy <= r * r + 0.3:
                    self.pxi(X + ox, Y + oy, h)

    def poly(self, pts, h):
        im = Image.new("L", (self.W, self.H), 0)
        ImageDraw.Draw(im).polygon([self.P(*p) for p in pts], fill=255)
        m = np.array(im) > 0
        self.a[m] = rgba(h)

    def mask(self):
        return self.a[:, :, 3] > 0

    def outline(self, ink, inner_from=None):
        """add a 1 px ink ring (4-neighbour) outside the painted pixels."""
        m = self.mask()
        r = C.ring(m)
        self.a[r] = rgba(ink)
        return self


def bres(p, q):
    x0, y0 = p
    x1, y1 = q
    dx, dy = abs(x1 - x0), -abs(y1 - y0)
    sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
    err = dx + dy
    out = []
    while True:
        out.append((x0, y0))
        if x0 == x1 and y0 == y1:
            return out
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x0 += sx
        if e2 <= dx:
            err += dx
            y0 += sy


def over(dst, src):
    m = src[:, :, 3] > 0
    dst[m] = src[m]
    return dst


# ------------------------------------------------------------------ erase + fill
def erase(arr, clear, fill=None, ink=INK, protect=None, hfirst=True):
    """clear: pixels made transparent. fill: pixels repainted from the nearest kept body pixel (colour
    propagation, horizontal first). Newly exposed silhouette edges are re-inked."""
    a = arr.copy()
    al0 = a[:, :, 3] > 0
    clear = clear & al0
    if protect is not None:
        clear &= ~protect
    a[clear] = 0
    if fill is not None:
        fill = fill & al0 & ~clear
        if protect is not None:
            fill &= ~protect
        todo = fill.copy()
        a[todo] = 0
        known = (a[:, :, 3] > 0) & (a[:, :, :3].astype(int).sum(axis=2) > 110)
        for _ in range(40):
            if not todo.any():
                break
            new = a.copy()
            got = np.zeros_like(todo)
            dirs = ((0, 1), (0, -1)) if (hfirst and _ < 20) else ((0, 1), (0, -1), (1, 0), (-1, 0))
            for dy, dx in dirs:
                src = np.roll(np.roll(a, dy, 0), dx, 1)
                ks = np.roll(np.roll(known, dy, 0), dx, 1)
                take = todo & ks & ~got
                new[take] = src[take]
                got |= take
            a = new
            known |= got
            todo &= ~got
    # re-ink: kept opaque pixels that now touch a cleared pixel
    al = a[:, :, 3] > 0
    edge = al & C.dilate(clear)
    a[edge] = rgba(ink)
    return a


def reink_orphans(a, ink=INK):
    """remove 1 px opaque specks and ink lone pixels on the silhouette."""
    al = a[:, :, 3] > 0
    orphan = al & (C.nbcount(al) == 0)
    a[orphan] = 0
    return a


# ------------------------------------------------------------------ geometry
def norm(v):
    l = math.hypot(*v) or 1.0
    return (v[0] / l, v[1] / l)


def add(p, v, k=1.0):
    return (p[0] + v[0] * k, p[1] + v[1] * k)


def lerp(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(len(a)))


def ik(sh, hand, l1, l2, bend):
    """2-bone IK: elbow for shoulder sh -> hand; bend = +1/-1 picks the side (screen space)."""
    dx, dy = hand[0] - sh[0], hand[1] - sh[1]
    d = math.hypot(dx, dy)
    d = max(1e-3, min(d, l1 + l2 - 0.01))
    a = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
    h = math.sqrt(max(0.0, l1 * l1 - a * a))
    ux, uy = dx / max(1e-3, math.hypot(dx, dy)), dy / max(1e-3, math.hypot(dx, dy))
    mx, my = sh[0] + ux * a, sh[1] + uy * a
    return (mx - uy * h * bend, my + ux * h * bend)


def dist_ok(hexes, forbid, tol=6):
    P = np.array([C.rgb(c) for c in forbid], int)
    bad = []
    for c in hexes:
        if c in forbid:
            bad.append(c)
            continue
        if np.abs(P - np.array(C.rgb(c))).sum(axis=1).min() <= tol:
            bad.append(c)
    return bad


def atomic_png(arr_or_img, path):
    img = arr_or_img if isinstance(arr_or_img, Image.Image) else Image.fromarray(arr_or_img)
    tmp = path + ".tmp.png"
    img.save(tmp)
    os.replace(tmp, path)


def atomic_json(obj, path, indent=1):
    tmp = path + ".tmp"
    with open(tmp, "w") as fh:
        json.dump(obj, fh, indent=indent)
        fh.write("\n")
    os.replace(tmp, path)
