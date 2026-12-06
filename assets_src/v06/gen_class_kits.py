#!/usr/bin/env python3
"""Class kit overlays: the path weapon and hero piece each class wears over the hero sheet.

  python3 assets_src/v06/gen_sockets.py && python3 assets_src/v06/gen_class_kits.py [preview.png]

Writes assets/sprites/v06/kits.png and data/visuals/class_kits.json. Every piece is placed from the body sockets
(data/visuals/<gen>_<hero>_sockets.json), never from fixed pixels, so a new or taller hero sheet only needs the
sockets re-run. Pieces are grouped by look tier (1 clean-up, 2 adventure refit, 3 hero-forward): the game shows
every piece whose tier is <= the hero's tier.

Layer fields: tier, front (over the body or behind it), held (hidden while attack / cast / roll frames play),
follow (the socket whose per-frame motion the layer copies), z (stack order), rect (atlas), off (from the feet).
"baked" (per hero, sockets_base.json has none: see BAKED) lists gear the sheet already draws, which is skipped.
"""
import json, os, sys
from pix import *

BAKED = {"boy": ["sword"], "girl": ["staff"]}  # gear already drawn into the v5 sheets
KITS = ["sm_sword", "sm_spear", "sm_bow", "light_bearer", "lumen_lancer", "beast_tamer", "blade_master"]
MANTLE = {"sm_sword": ("red", "gold"), "sm_spear": ("white", "steel"), "sm_bow": ("olive", "straw"),
          "light_bearer": ("cream", "light"), "lumen_lancer": ("white", "light"), "beast_tamer": ("green", "cord"),
          "blade_master": ("white", "blue")}
SLOTS = {  # slot -> (front, held, follow, z)
    "mantle_b": (False, False, "back", 0), "mantle_f": (True, False, "back", 0),
    "behind": (False, False, "back", 10), "front": (True, False, "back", 10),
    "hip_b": (False, False, "hip", 8), "hip_f": (True, False, "hip", 12),
    "held_b": (False, True, "hip", 20), "held_f": (True, True, "hip", 20),
    "float_b": (False, False, "back", 9), "float_f": (True, False, "back", 31),
    "head": (True, False, "crown", 30), "head_b": (False, False, "crown", 30),
}


class Kit:
    def __init__(self):
        self.layers = {}

    def lay(self, tier, slot):
        k = (tier, slot)
        if k not in self.layers:
            f, h, fo, z = SLOTS[slot]
            self.layers[k] = Layer(tier=tier, front=f, held=h, follow=fo, z=z, float=slot.startswith("float"))
        return self.layers[k]


def A(p, dx=0, dy=0):
    return (p[0] + dx, p[1] + dy)


def mid(a, b, t=0.5):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def side_of(S):
    """-1 if the carrying hand is on the viewer's left of the hips, else +1."""
    return -1 if S["hand"][0] < S["hip"][0] else 1


# ---- weapons -------------------------------------------------------------------------------------------------

def shaft(P, a, b, rname="wood", w=2):
    r = ramp(rname)
    P.line(a, b, r[1], w)
    P.line(a, b, r[2], 1)
    return P


def blade_tip(P, base, tip, rname="steel", half=3):
    """A leaf spear head from base to tip."""
    r = ramp(rname)
    dx, dy = tip[0] - base[0], tip[1] - base[1]
    n = max((dx * dx + dy * dy) ** 0.5, 1.0)
    px, py = -dy / n * half, dx / n * half
    m = mid(base, tip, 0.4)
    P.poly([base, (m[0] + px, m[1] + py), tip, (m[0] - px, m[1] - py)], r[2])
    P.poly([base, (m[0] + px, m[1] + py), tip], r[3])
    P.line(base, tip, r[1])
    return P


def spear(P, a, b, pennant=None, head="steel", wood="wood", head_len=11):
    dx, dy = b[0] - a[0], b[1] - a[1]
    n = max((dx * dx + dy * dy) ** 0.5, 1.0)
    base = (b[0] - dx / n * head_len, b[1] - dy / n * head_len)
    shaft(P, a, base, wood)
    g = ramp("gold")
    P.line(mid(a, base, 0.97), base, g[2], 2)
    P.line(mid(a, base, 0.06), mid(a, base, 0.1), g[1], 2)
    blade_tip(P, base, b, head)
    if pennant:
        r = ramp(pennant)
        q = (base[0] - dx / n * 3, base[1] - dy / n * 3)
        s = 1 if dx >= 0 else -1
        P.poly([q, A(q, -6 * s, 3), A(q, -4 * s, 8), A(q, -8 * s, 13), A(q, -2 * s, 12), A(q, 0, 6)], r[2])
        P.line(A(q, -1 * s, 2), A(q, -3 * s, 9), r[3])
    return P


def bow(P, top, bottom, bulge):
    w, g, c = ramp("wood"), ramp("gold"), ramp("cream")
    pts = []
    for i in range(13):
        t = i / 12.0
        x = top[0] + (bottom[0] - top[0]) * t + bulge * (1 - (2 * t - 1) ** 2)
        # recurve: the tips flick back toward the string
        x -= bulge * 0.25 * (abs(2 * t - 1) ** 6)
        pts.append((x, top[1] + (bottom[1] - top[1]) * t))
    P.line(top, bottom, c[2])
    P.path(pts, w[1], 3)
    P.path(pts, w[2], 2)
    P.path(pts[2:11], w[3], 1)
    for i in (0, 12):
        P.rect(pts[i][0], pts[i][1], pts[i][0] + 1, pts[i][1] + 1, g[2])
    m = pts[6]
    P.rect(m[0] - 0, m[1] - 3, m[0] + 1, m[1] + 3, ramp("olive")[2])
    return P


def scabbard(P, hilt, tip, body="leather", grip="cream", w=3, grip_len=7):
    b, g, k = ramp(body), ramp("gold"), ramp(grip)
    dx, dy = tip[0] - hilt[0], tip[1] - hilt[1]
    n = max((dx * dx + dy * dy) ** 0.5, 1.0)
    ux, uy = dx / n, dy / n
    P.line(hilt, tip, b[1], w)
    P.line(A(hilt, ux * 2, uy * 2), A(tip, -ux * 2, -uy * 2), b[2], 1)
    P.line(mid(hilt, tip, 0.55), mid(hilt, tip, 0.62), g[2], w)
    P.line(A(tip, -ux, -uy), tip, g[1], w)
    end = (hilt[0] - ux * grip_len, hilt[1] - uy * grip_len)
    P.line(hilt, end, k[1], 2)
    P.line(A(hilt, -ux * 2, -uy * 2), A(hilt, -ux * 3, -uy * 3), k[3], 2)
    P.line(A(hilt, -ux * 5, -uy * 5), end, k[3], 2)
    P.line((hilt[0] - uy * 3, hilt[1] + ux * 3), (hilt[0] + uy * 3, hilt[1] - ux * 3), g[2], 2)
    return P


def lantern_staff(P, x, y0, y1, s):
    """A crook staff from the ground y0 up to y1, the crook curling toward s, a paper lantern hanging from it."""
    w, g, l = ramp("wood"), ramp("gold"), ramp("light")
    shaft(P, (x, y0), (x, y1 + 6))
    P.path([(x, y1 + 6), (x + s, y1 + 1), (x + 3 * s, y1 - 2), (x + 7 * s, y1 - 2), (x + 9 * s, y1 + 1), (x + 8 * s, y1 + 4)], w[2], 2)
    c = (x + 8 * s, y1 + 11)
    P.line((x + 8 * s, y1 + 5), (x + 8 * s, y1 + 7), g[1])
    P.ell(c, 4, 4, l[1])
    P.ell(A(c, 0, 0), 3, 3, l[2])
    P.rect(c[0] - 1, c[1] - 1, c[0] + 1, c[1] + 1, l[3])
    P.rect(c[0] - 2, c[1] - 5, c[0] + 2, c[1] - 4, ramp("red")[1])
    P.rect(c[0] - 1, c[1] + 5, c[0] + 1, c[1] + 5, ramp("red")[1])
    P.line((c[0], c[1] + 6), (c[0], c[1] + 8), ramp("red")[2])
    P.line((x, mid((0, y0), (0, y1), 0.45)[1]), (x, mid((0, y0), (0, y1), 0.5)[1]), ramp("pink")[2], 2)
    return P


def light_spear(P, a, b):
    l = ramp("light")
    dx, dy = b[0] - a[0], b[1] - a[1]
    n = max((dx * dx + dy * dy) ** 0.5, 1.0)
    base = (b[0] - dx / n * 14, b[1] - dy / n * 14)
    P.line(a, base, l[2], 2)
    P.line(a, base, l[3], 1)
    px, py = -dy / n * 3, dx / n * 3
    m = mid(base, b, 0.3)
    P.poly([base, (m[0] + px, m[1] + py), b, (m[0] - px, m[1] - py)], l[2])
    P.line(base, b, l[3], 1)
    # half-solid: every third pixel of the shaft is left open further down
    k = int(n * 0.45)
    for i in range(0, k, 3):
        x, y = a[0] + dx / n * i, a[1] + dy / n * i
        P.d.rectangle([P._p((x, y))[0] - 1, P._p((x, y))[1] - 1, P._p((x, y))[0] + 1, P._p((x, y))[1] + 1], fill=(0, 0, 0, 0))
    return P


# ---- gear -----------------------------------------------------------------------------------------------------

def back_line(S, v, s=1, length=1.0):
    """Two points of something slung across the back (butt, tip)."""
    b = S["back"]
    if v == "side":
        return A(b, 2, 22 * length), A(b, -9 - 3 * s, -38 * length)
    return A(b, -15 * s, 22 * length), A(b, 17 * s, -36 * length)


def back_slot(v):
    return "front" if v == "back" else "behind"


def mantle(K, S, v, kit):
    rn, tn = MANTLE[kit]
    r, t, g = ramp(rn), ramp(tn), ramp("gold")
    sl, sr, nk, hl, hr = S["sh_l"], S["sh_r"], S["neck"], S["hip_l"], S["hip_r"]
    hem = -20
    if v == "front":
        P = Piece()
        P.poly([A(sl, -3, -2), A(hl, -9, 6), (hl[0] - 10, hem - 6), (hl[0] - 4, hem), (hr[0] + 4, hem), (hr[0] + 10, hem - 6), A(hr, 9, 6), A(sr, 3, -2)], r[1])
        P.poly([A(sl, -3, 0), A(hl, -8, 6), (hl[0] - 9, hem - 6), (hl[0] - 6, hem - 3), A(hl, -5, 4)], r[2])
        P.poly([A(sr, 3, 0), A(hr, 8, 6), (hr[0] + 9, hem - 6), (hr[0] + 6, hem - 3), A(hr, 5, 4)], r[2])
        P.path([(hl[0] - 10, hem - 6), (hl[0] - 4, hem), (hr[0] + 4, hem), (hr[0] + 10, hem - 6)], t[2], 2)
        K.lay(3, "mantle_b").add(P)
        P = Piece()  # raised collar and clasp
        P.poly([A(sl, 1, -3), A(nk, -5, 1), A(nk, -3, 5), A(sl, 2, 2)], r[2])
        P.poly([A(sr, -1, -3), A(nk, 5, 1), A(nk, 3, 5), A(sr, -2, 2)], r[2])
        P.line(A(sl, 2, 2), A(nk, -3, 5), t[2])
        P.line(A(sr, -2, 2), A(nk, 3, 5), t[2])
        P.rect(nk[0] - 1, nk[1] + 4, nk[0] + 1, nk[1] + 6, g[2])
        P.px(nk[0], nk[1] + 5, g[3])
        K.lay(3, "front").add(P)
    elif v == "side":
        b = S["back"]
        P = Piece()
        P.poly([A(nk, -2, 2), A(b, -6, 2), A(b, -14, 22), (b[0] - 17, hem - 8), (b[0] - 10, hem), (b[0] + 2, hem - 4), A(S["hip"], -4, 0), A(nk, 2, 6)], r[1])
        P.poly([A(b, -6, 4), A(b, -13, 22), (b[0] - 15, hem - 8), (b[0] - 11, hem - 4), A(b, -8, 20)], r[2])
        P.path([(b[0] - 17, hem - 8), (b[0] - 10, hem), (b[0] + 2, hem - 4)], t[2], 2)
        K.lay(3, "mantle_b").add(P)
        P = Piece()
        m = mid(sl, sr)
        P.poly([A(m, -8, -3), A(m, 5, -3), A(m, 7, 2), A(m, -9, 3)], r[2])
        P.line(A(m, -9, 3), A(m, 7, 2), t[2])
        P.rect(m[0] + 5, m[1] - 1, m[0] + 7, m[1] + 1, g[2])
        K.lay(3, "front").add(P)
    else:
        P = Piece()
        P.poly([A(sl, -2, -3), A(nk, -4, 0), A(nk, 4, 0), A(sr, 2, -3), A(hr, 8, 4), (hr[0] + 9, hem - 6), (hr[0] + 3, hem), (hl[0] - 3, hem), (hl[0] - 9, hem - 6), A(hl, -8, 4)], r[1])
        c = mid(sl, sr)
        P.poly([A(sl, 0, -1), A(nk, -3, 2), A(nk, 3, 2), A(sr, 0, -1), A(hr, 5, 4), (hr[0] + 6, hem - 5), (hl[0] - 6, hem - 5), A(hl, -5, 4)], r[2])
        for fx in (-12, -6, 0, 6, 12):
            P.line((c[0] + fx, c[1] + 8 + abs(fx) // 3), (c[0] + fx * 1.25, hem - 4), r[1])
            P.line((c[0] + fx + 1, c[1] + 12), (c[0] + fx * 1.25 + 1, hem - 8), r[3])
        P.line((c[0] - 4, c[1] + 4), (c[0] - 5, hem - 8), r[3])
        P.path([(hl[0] - 9, hem - 6), (hl[0] - 3, hem), (hr[0] + 3, hem), (hr[0] + 9, hem - 6)], t[2], 2)
        e = (c[0], c[1] + 14)
        P.poly([A(e, 0, -5), A(e, 4, 0), A(e, 0, 5), A(e, -4, 0)], t[2])
        P.px(e[0], e[1], t[3])
        P.line(A(sl, -1, -2), A(nk, -4, 1), t[2])
        P.line(A(sr, 1, -2), A(nk, 4, 1), t[2])
        K.lay(3, "mantle_f").add(P)


def pauldron(K, S, v, metal="steel"):
    m, g = ramp(metal), ramp("gold")
    c = {"front": A(S["sh_l"], 2, -1), "side": A(mid(S["sh_l"], S["sh_r"]), -1, -1), "back": A(S["sh_r"], -2, -1)}[v]
    P = Piece()
    P.ell(c, 5, 4, m[0])
    P.ell(A(c, 0, -1), 4, 3, m[1])
    P.rect(c[0] - 2, c[1] - 3, c[0] - 1, c[1] - 3, m[2])
    P.rect(c[0] - 5, c[1] + 3, c[0] + 5, c[1] + 3, g[2])
    P.px(c[0], c[1] + 3, g[3])
    K.lay(3, "front").add(P)


def pouch(K, S, v, tier=2):
    l, g = ramp("leather"), ramp("gold")
    s = side_of(S)
    c = {"front": A(S["hip"], s * 8, 3), "side": A(S["hip"], -3, 3), "back": A(S["hip"], s * 8, 3)}[v]
    P = Piece()
    P.rect(c[0] - 3, c[1] - 3, c[0] + 3, c[1] + 4, l[2])
    P.rect(c[0] - 3, c[1] - 3, c[0] + 3, c[1] - 1, l[3])
    P.rect(c[0] - 3, c[1] + 3, c[0] + 3, c[1] + 4, l[1])
    P.px(c[0], c[1], g[2])
    K.lay(tier, "hip_f").add(P)


def quiver(K, S, v, tier, tips):
    """Over-the-shoulder quiver: white fletchings or steel javelin tips above the shoulder."""
    l, g = ramp("leather"), ramp("gold")
    s = -side_of(S)
    a, b = back_line(S, v, s, 0.62)
    P = Piece()
    P.line(a, b, l[2], 5)
    P.line(A(a, 1, 0), A(b, 1, 0), l[3], 1)
    P.line(mid(a, b, 0.92), b, g[2], 5)
    P.line(mid(a, b, 0.3), mid(a, b, 0.36), g[1], 5)
    K.lay(tier, back_slot(v)).add(P)
    dx, dy = b[0] - a[0], b[1] - a[1]
    n = (dx * dx + dy * dy) ** 0.5
    ux, uy = dx / n, dy / n
    for i, o in enumerate((-2, 0, 2)):
        q = (b[0] - uy * o, b[1] + ux * o)
        e = (q[0] + ux * (9 + (i % 2) * 2), q[1] + uy * (9 + (i % 2) * 2))
        P = Piece()
        if tips == "fletch":
            c = ramp("cream")
            P.line(q, e, ramp("wood")[2])
            P.line(mid(q, e, 0.45), e, c[3], 2)
            P.line(mid(q, e, 0.7), e, ramp("cord")[2], 1)
        else:
            P.line(q, mid(q, e, 0.4), ramp("wood")[2])
            blade_tip(P, mid(q, e, 0.4), A(e, ux * 3, uy * 3), "steel", 2)
        K.lay(tier, back_slot(v)).add(P)


def hip_sword(K, S, v, tier, body, grip, long=False):
    hp = S["hip"]
    s = -side_of(S)
    ln = 30 if long else 22
    if v == "side":
        hilt, tip = A(hp, 8, -5), A(hp, 8 - ln * 0.85, -5 + ln * 0.5)
        slot = "hip_b"
    else:
        hilt, tip = A(hp, s * 10, -6), A(hp, s * (10 + ln * 0.45), -6 + ln * 0.9)
        slot = "hip_f"
    P = Piece()
    scabbard(P, hilt, tip, body, grip, 3, 9 if long else 7)
    K.lay(tier, slot).add(P)


def round_shield(K, S, v, tier):
    r, g = ramp("red"), ramp("gold")
    P = Piece()
    if v == "side":
        c = A(S["back"], -3, 8)
        P.ell(c, 4, 9, g[1])
        P.ell(c, 3, 8, r[1])
        P.ell(A(c, -1, -1), 2, 6, r[2])
        K.lay(tier, "behind").add(P)
        return
    c = A(S["hand"], 0, -9) if v == "front" else A(S["back"], 0, 9)
    rx, ry = (7, 9) if v == "front" else (9, 9)
    P.ell(c, rx, ry, g[2])
    P.ell(c, rx - 1, ry - 1, g[1])
    P.ell(c, rx - 2, ry - 2, r[1])
    P.ell(A(c, -1, -1), rx - 3, ry - 3, r[2])
    P.ell(c, 2, 2, g[2])
    P.px(c[0] - 1, c[1] - 1, g[3])
    K.lay(tier, "hip_f" if v == "front" else "front").add(P)


def head_plume(K, S, v, tier, rname="white"):
    r = ramp(rname)
    cr = S["crown"]
    s = {"front": 1, "side": -1, "back": -1}[v]
    base = A(cr, 7 * s if v != "side" else -3, 8)
    P = Piece()
    pts = [base, A(base, 2 * s, -6), A(base, 5 * s, -12), A(base, 10 * s, -16), A(base, 13 * s, -15), A(base, 9 * s, -9), A(base, 5 * s, -3)]
    P.poly(pts, r[2])
    P.path([A(base, 1 * s, -2), A(base, 4 * s, -9), A(base, 10 * s, -14)], r[3], 1)
    P.line(A(base, 5 * s, -4), A(base, 8 * s, -9), r[1])
    P.rect(base[0] - 1, base[1] - 1, base[0] + 1, base[1] + 1, ramp("gold")[2])
    K.lay(tier, "head").add(P)


def crest(K, S, v, tier):
    if v == "back":
        return
    g = ramp("gold")
    cr = S["crown"]
    c = (mid(S["ear_l"], S["ear_r"])[0] + (4 if v == "side" else 0), cr[1] + 9)
    P = Piece()
    if v == "front":
        P.poly([A(c, -1, 0), A(c, -5, -3), A(c, -8, -10), A(c, -4, -6), A(c, 0, -3), A(c, 4, -6), A(c, 8, -10), A(c, 5, -3), A(c, 1, 0)], g[2])
        P.line(A(c, -6, -6), A(c, -3, -3), g[3])
        P.rect(c[0] - 1, c[1] - 2, c[0] + 1, c[1], ramp("lacq")[2])
    else:
        P.poly([A(c, 0, 0), A(c, 2, -4), A(c, 0, -11), A(c, 5, -6), A(c, 5, 0)], g[2])
        P.line(A(c, 2, -6), A(c, 3, -2), g[3])
    K.lay(tier, "head").add(P)


def sode(K, S, v, tier):
    """Layered lacquer shoulder plates."""
    l, w, b = ramp("lacq"), ramp("white"), ramp("blue")
    cs = {"front": [(S["sh_l"], -1), (S["sh_r"], 1)], "side": [(mid(S["sh_l"], S["sh_r"]), 0)], "back": [(S["sh_l"], -1), (S["sh_r"], 1)]}[v]
    for c, s in cs:
        P = Piece()
        for i in range(3):
            y = c[1] - 3 + i * 4
            x = c[0] + s * i - (1 if s == 0 else 0)
            P.rect(x - 5, y, x + 5, y + 3, l[1] if i % 2 else l[2])
            P.rect(x - 5, y, x + 5, y, l[3])
            P.rect(x - 5, y + 3, x + 5, y + 3, w[2] if i < 2 else b[2])
        for dx in (-3, 0, 3):
            P.px(c[0] + s + dx, c[1] + 1, b[2])
        K.lay(tier, "front").add(P)


def banner(K, S, v, tier):
    """A back banner on a pole, rising over the head (Blade Master, tier 3)."""
    l, w, b = ramp("lacq"), ramp("white"), ramp("blue")
    bk, cr = S["back"], S["crown"]
    x = bk[0] + {"front": 11, "side": -5, "back": -11}[v]
    top = cr[1] - 26
    P = Piece()
    shaft(P, (x, bk[1] + 10), (x, top), "leather")
    P.rect(x - 1, top - 1, x + 1, top, ramp("gold")[2])
    s = -1 if v == "side" else 1
    x0, x1 = (x + 2, x + 13) if s > 0 else (x - 13, x - 2)
    P.rect(x0, top + 2, x1, top + 23, w[2])
    P.rect(x0, top + 2, x1, top + 6, l[2])
    P.rect(x0, top + 19, x1, top + 23, b[1])
    e = ((x0 + x1) // 2, top + 12)
    P.poly([A(e, 0, -4), A(e, 3, 0), A(e, 0, 4), A(e, -3, 0)], ramp("gold")[2])
    P.rect(x0, top + 2, x0, top + 23, w[3] if s > 0 else w[1])
    K.lay(tier, back_slot(v)).add(P)


def charm_cord(K, S, v, tier):
    c, g = ramp("cord"), ramp("gold")
    if v == "side":
        a, b = A(S["sh_r"], -3, 3), A(S["hip"], -7, -3)
    elif v == "front":
        a, b = A(S["sh_r"], -4, 2), A(S["hip_l"], 4, -3)
    else:
        a, b = A(S["sh_l"], 4, 2), A(S["hip_r"], -4, -3)
    P = Piece()
    P.line(a, b, c[1], 2)
    P.line(a, b, c[2], 1)
    K.lay(tier, "front").add(P, outline=False)
    for t in (0.35, 0.7):
        q = mid(a, b, t)
        P = Piece()
        P.rect(q[0] - 1, q[1] + 1, q[0] + 1, q[1] + 5, g[2])
        P.rect(q[0], q[1] + 2, q[0], q[1] + 3, c[2])
        P.px(q[0], q[1] + 5, g[3])
        K.lay(tier, "front").add(P)
    P = Piece()
    P.ell(A(b, 0, 3), 2, 2, g[2])
    P.px(b[0] - 1, b[1] + 2, g[3])
    K.lay(tier, "front").add(P)


def scarf(K, S, v, tier, rname="green"):
    """Kunoichi wrap: a scarf round the neck with a long tail."""
    r = ramp(rname)
    nk, sl, sr = S["neck"], S["sh_l"], S["sh_r"]
    P = Piece()
    if v == "front":
        P.poly([A(sl, 5, -4), A(nk, 0, -1), A(sr, -5, -4), A(sr, -6, 0), A(nk, 0, 5), A(sl, 6, 0)], r[2])
        P.line(A(sl, 6, -1), A(nk, 0, 3), r[3])
        P.line(A(nk, 0, 4), A(sr, -6, 0), r[1])
        K.lay(tier, "front").add(P)
        P = Piece()
        t0 = A(sl, 4, -2)
        P.poly([t0, A(t0, -6, 2), A(t0, -11, 9), A(t0, -9, 18), A(t0, -6, 12), A(t0, -4, 20), A(t0, -2, 8)], r[2])
        P.line(A(t0, -4, 3), A(t0, -8, 12), r[3])
        K.lay(tier, "behind").add(P)
    elif v == "side":
        P.poly([A(nk, -6, -2), A(nk, 6, -1), A(nk, 7, 4), A(nk, -6, 5)], r[2])
        P.line(A(nk, -5, 0), A(nk, 5, 1), r[3])
        K.lay(tier, "front").add(P)
        P = Piece()
        t0 = A(nk, -6, 1)
        P.poly([t0, A(t0, -7, 3), A(t0, -13, 12), A(t0, -11, 22), A(t0, -8, 14), A(t0, -5, 22), A(t0, -2, 8)], r[2])
        P.line(A(t0, -4, 4), A(t0, -9, 13), r[3])
        K.lay(tier, "behind").add(P)
    else:
        P.poly([A(sl, 5, -4), A(sr, -5, -4), A(sr, -5, 1), A(sl, 5, 1)], r[2])
        P.line(A(sl, 6, -3), A(sr, -6, -3), r[3])
        t0 = A(nk, 3, 1)
        P.poly([A(t0, -3, 0), A(t0, 3, 0), A(t0, 7, 12), A(t0, 5, 26), A(t0, 2, 16), A(t0, -1, 28), A(t0, -4, 12)], r[2])
        P.line(A(t0, 0, 3), A(t0, 2, 14), r[3])
        P.line(A(t0, -3, 6), A(t0, -3, 14), r[1])
        K.lay(tier, "front").add(P)


def knife(K, S, v, tier):
    l, st, c = ramp("leather"), ramp("steel"), ramp("cord")
    P = Piece()
    if v == "back":
        t = S["tail"]
        a, b = A(t, -9, -6), A(t, 6, -8)
        P.line(a, b, l[2], 3)
        P.line(a, A(a, 2, 0), ramp("gold")[1], 3)
        P.line(b, A(b, 6, -1), c[2], 2)
        P.rect(b[0] + 6, b[1] - 3, b[0] + 7, b[1] + 1, st[2])
        P.ell(A(b, 9, -1), 1, 1, st[3])
        K.lay(tier, "hip_f").add(P)
    else:
        s = -side_of(S)
        a = A(S["hip"], s * 9, 5) if v == "front" else A(S["hip"], 2, 5)
        P.line(a, A(a, s * 2 if v == "front" else -3, 10), l[2], 3)
        P.line(A(a, 0, -1), A(a, -s if v == "front" else 1, -6), c[2], 2)
        P.rect(a[0] - 2, a[1] - 1, a[0] + 2, a[1], st[2])
        P.px(a[0] - (s if v == "front" else -1), a[1] - 7, st[3])
        K.lay(tier, "hip_f").add(P)


def satchel(K, S, v, tier):
    l, g, gr = ramp("leather"), ramp("gold"), ramp("olive")
    s = side_of(S)
    c = A(S["hip"], s * 9, 5) if v != "side" else A(S["hip"], -5, 5)
    P = Piece()
    P.rect(c[0] - 5, c[1] - 4, c[0] + 5, c[1] + 5, l[2])
    P.rect(c[0] - 5, c[1] - 4, c[0] + 5, c[1], gr[2])
    P.rect(c[0] - 5, c[1], c[0] + 5, c[1], gr[1])
    P.rect(c[0] - 5, c[1] + 4, c[0] + 5, c[1] + 5, l[1])
    P.rect(c[0] - 1, c[1] - 1, c[0] + 1, c[1] + 1, g[2])
    K.lay(tier, "hip_f").add(P)
    P = Piece()  # a small bell under it
    b = A(c, -s * 6 if v != "side" else 7, 7)
    P.ell(b, 2, 2, g[2])
    P.px(b[0] - 1, b[1] - 1, g[3])
    P.px(b[0], b[1] + 2, g[1])
    K.lay(tier, "hip_f").add(P)


def tassels(K, S, v, tier, book=True):
    g, p = ramp("gold"), ramp("plum")
    hp = S["hip"]
    s = -side_of(S)
    for dx in ((-5, 4) if v != "side" else (1,)):
        P = Piece()
        P.line(A(hp, dx, 1), A(hp, dx, 5), g[1])
        P.rect(hp[0] + dx - 1, hp[1] + 5, hp[0] + dx + 1, hp[1] + 10, g[2])
        P.rect(hp[0] + dx - 1, hp[1] + 5, hp[0] + dx + 1, hp[1] + 6, g[3])
        K.lay(tier, "hip_f").add(P)
    if book:
        c = A(hp, s * 10, 6) if v != "side" else A(hp, -6, 6)
        P = Piece()
        P.rect(c[0] - 3, c[1] - 4, c[0] + 3, c[1] + 4, p[2])
        P.rect(c[0] - 3, c[1] - 4, c[0] - 3, c[1] + 4, ramp("cream")[3])
        P.px(c[0] + 3, c[1] - 4, g[2]).px(c[0] + 3, c[1] + 4, g[2])
        P.rect(c[0] - 1, c[1] - 1, c[0] + 1, c[1] + 1, g[2])
        K.lay(tier, "hip_f").add(P)


def circlet(K, S, v, tier):
    if v == "back":
        return
    g, b = ramp("light"), ramp("blue")
    y = S["crown"][1] + 9
    x0, x1 = (S["ear_l"][0] + 2, S["ear_r"][0] - 2) if v == "front" else (S["ear_l"][0] + 2, S["ear_r"][0] + 7)
    P = Piece()
    P.rect(x0, y, x1, y + 1, g[1])
    P.rect(x0, y, x1, y, g[2])
    c = (x0 + x1) // 2 if v == "front" else x1 - 1
    P.poly([(c, y - 4), (c + 2, y), (c, y + 2), (c - 2, y)], b[2])
    P.px(c, y - 1, b[3])
    K.lay(tier, "head").add(P)


# ---- kits -----------------------------------------------------------------------------------------------------

def build(kit, hero, d, S):
    v = view(d)
    K = Kit()
    baked = BAKED.get(hero, [])
    hand = S["hand"]
    s = side_of(S)
    held = "held_f"
    top = S["crown"][1]
    if kit == "sm_sword":
        if "sword" not in baked:
            hip_sword(K, S, v, 1, "leather", "cream")
        round_shield(K, S, v, 1)
        a, b = back_line(S, v, 1)  # tier 2: the tool harness (javelin and folded lance)
        K.lay(2, back_slot(v)).add(spear(Piece(), a, b, None, "steel", "wood", 9))
        a, b = back_line(S, v, -1, 0.7)
        P = Piece()
        shaft(P, a, b, "leather", 3)
        P.line(mid(a, b, 0.45), mid(a, b, 0.55), ramp("gold")[2], 3)
        blade_tip(P, b, A(b, (b[0] - a[0]) * 0.18, (b[1] - a[1]) * 0.18), "steel", 2)
        K.lay(2, back_slot(v)).add(P)
        pouch(K, S, v)
    elif kit == "sm_spear":
        x = hand[0] + s * 3
        K.lay(1, held).add(spear(Piece(), (x, -1), (x, top - 20), "white"))
        head_plume(K, S, v, 1)
        quiver(K, S, v, 2, "javelin")
        pouch(K, S, v)
    elif kit == "sm_bow":
        x = hand[0] + s * 2
        K.lay(1, held).add(bow(Piece(), (x, top + 22), (x, -10), s * 8 if v != "side" else 8))
        quiver(K, S, v, 1, "fletch")
        pouch(K, S, v)
        P = Piece()  # tier 2: a hunter's feather in the hair or hat
        cr = S["crown"]
        f = ramp("olive")
        q = A(cr, {"front": -8, "side": -4, "back": 8}[v], 9)
        P.poly([q, A(q, -2, -7), A(q, -6, -12), A(q, -5, -5)], f[2])
        P.line(q, A(q, -4, -9), f[3])
        K.lay(2, "head").add(P)
    elif kit == "light_bearer":
        if "staff" not in baked:
            x = hand[0] + s * 3
            K.lay(1, held).add(lantern_staff(Piece(), x, -1, top - 6, -s))
        tassels(K, S, v, 2)
    elif kit == "lumen_lancer":
        if v == "side":
            pairs = [((S["back"][0] - 9, -34), (S["back"][0] - 13, top - 16), "float_b"), ((S["sh_r"][0] + 9, -30), (S["sh_r"][0] + 13, top - 12), "float_f")]
        else:
            pairs = [((S["sh_l"][0] - 8, -32), (S["sh_l"][0] - 13, top - 14), "float_b"), ((S["sh_r"][0] + 8, -32), (S["sh_r"][0] + 13, top - 14), "float_b")]
        for a, b, slot in pairs:
            K.lay(1, slot).add(light_spear(Piece(), a, b), col=ramp("light")[0])
        tassels(K, S, v, 2, False)
        circlet(K, S, v, 2)
    elif kit == "beast_tamer":
        scarf(K, S, v, 1)
        charm_cord(K, S, v, 1)
        knife(K, S, v, 1)
        satchel(K, S, v, 2)
    elif kit == "blade_master":
        hip_sword(K, S, v, 1, "lacq", "white", True)
        crest(K, S, v, 1)
        sode(K, S, v, 2)
        banner(K, S, v, 3)
    mantle(K, S, v, kit)
    if kit not in ("blade_master",):
        pauldron(K, S, v, "light" if kit in ("light_bearer", "lumen_lancer") else "steel")
    return [K.layers[k] for k in sorted(K.layers, key=lambda k: (k[0], SLOTS[k[1]][3]))]


def main():
    atlas = Atlas(1024)
    out = {"image": "res://assets/sprites/v06/kits.png", "baked": BAKED, "tiers": [1, 2, 3], "kits": {}}
    built = {}
    for hero, cfg in heroes_cfg().items():
        socks = load_sockets(cfg)
        for kit in KITS:
            for d, S in socks.items():
                layers = build(kit, hero, d, S)
                built[(hero, kit, d)] = layers
                ents = [e for e in (atlas.put(l) for l in layers) if e]
                out["kits"].setdefault(kit, {}).setdefault(hero, {})[d] = ents
    size = atlas.save(os.path.join(ROOT, "assets/sprites/v06/kits.png"))
    with open(os.path.join(ROOT, "data/visuals/class_kits.json"), "w") as fh:
        json.dump(out, fh, separators=(",", ":"))
    print("kits.png", size, "layers", len(atlas.items))
    if len(sys.argv) > 1:
        preview(built, sys.argv[1])


def preview(built, path, tiers=(1, 2, 3), dirs=("s", "e", "n"), scale=3):
    """PIL check: every kit on idle frame 0, per hero, tier and facing."""
    from PIL import Image
    cw, ch = 110, 132
    heroes = heroes_cfg()
    cols = len(dirs) * len(tiers)
    sheet = Image.new("RGBA", (cols * cw, len(KITS) * len(heroes) * ch), (58, 62, 74, 255))
    row = 0
    for kit in KITS:
        for hero, cfg in heroes.items():
            col = 0
            for tier in tiers:
                for d in dirs:
                    body, anc = idle_frame(cfg, d)
                    cell = Image.new("RGBA", (W, H), (0, 0, 0, 0))
                    ls = [l for l in built[(hero, kit, d)] if l.meta["tier"] <= tier]
                    for l in sorted(ls, key=lambda l: l.meta["z"]):
                        if not l.meta["front"]:
                            cell.alpha_composite(l.img)
                    cell.alpha_composite(body, (OX - anc[0], OY - anc[1]))
                    for l in sorted(ls, key=lambda l: l.meta["z"]):
                        if l.meta["front"]:
                            cell.alpha_composite(l.img)
                    sheet.alpha_composite(cell.crop((OX - cw // 2, OY - ch + 8, OX + cw // 2, OY + 8)), (col * cw, row * ch))
                    col += 1
            row += 1
    sheet = sheet.resize((sheet.width * scale, sheet.height * scale), Image.NEAREST)
    sheet.save(path)
    print("preview", path, sheet.size)


if __name__ == "__main__":
    main()
