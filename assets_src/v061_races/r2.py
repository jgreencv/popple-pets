"""Race redesign r2 (Dec 7): the v0.6.1 body transforms stay (height, width, scale, sockets), and on top each
race gets the big costume shapes and palette of its concept sheet (bible/character/art/races/r0*.png), drawn per
direction from the frame's sockets so they move with the body:

  sagiri   feather wing-cloak shoulders -> knees (shoulder caps over the arms, back panel behind / over the back
           in n), slate-blue coat, cream trousers, ochre sash, single-tooth stilt sandals (+STILT px, bigger cell)
  yomayu   bell wing-cloak shoulders -> shins (boy night-blue straight hem with gold band, girl lavender with a
           scalloped peach hem), crescent on the back, fur ruff, moon-cream robe, feather (boy) / curled (girl)
           antennae
  iwabe    big straw mantle with a lumpy moss top over both shoulders, rust hakama, dark kimono (boy) /
           cream kimono (girl), flowers on the girl's moss
  rillkin  teal oilcloth jacket, persimmon trousers, brown tool belt, brass goggles

Cloth sways with the walk/run cycle and trails the body (plumes and cloak hems lag the hips by a frame).
Weapon pixels (KEEP) and the head always stay in front of the costume caps.
"""
import math

import numpy as np

import common as C

KEEP = []  # weapon colours, set by build_sets.py
FACE = {"s": 0, "se": 1, "e": 1, "ne": 1, "n": 0}


# --------------------------------------------------------------------------------------------- helpers
def phase(f, lag_frames=0):
    if f.base_anim in ("walk", "run"):
        return 2 * math.pi * (f.i - lag_frames) / f.count
    return None


def trail(f, amp, lag_frames=1):
    """x offset (feet px) of a hanging cloth hem: trails behind the facing, swings with the cycle."""
    fx = FACE[f.dir]
    ph = phase(f, lag_frames)
    if ph is not None:
        k = 1.6 if f.base_anim == "run" else 1.0
        return max(-2.2 * amp, min(2.2 * amp, -fx * amp * k * (0.7 + 0.5 * math.sin(ph)) + (0 if fx else 1.2 * math.sin(ph))))
    dsx = f.ds("hip")[0] if f.s.get("hip") is not None else 0
    if f.base_anim == "idle":
        return -fx * 0.5 * amp * (f.i % 2)
    return -fx * 0.6 * amp - 0.6 * dsx


def recolor(arr, mp, region):
    out = arr.copy()
    for src, dst in mp.items():
        m = C.color_mask(arr, [src]) & region
        out[m] = C.rgba(dst)
    return out


def rows_below(shape, anchor, y):
    m = np.zeros(shape[:2], bool)
    m[max(0, int(anchor[1] + y)):] = True
    return m


def sk(s, k, d=None):
    v = s.get(k)
    return d if v is None else (float(v[0]), float(v[1]))


def zig(x0, x1, y, depth, step=3, up=False):
    """jagged edge points from x0 to x1 at y (feather / straw tips)."""
    pts = []
    n = max(1, int(abs(x1 - x0) / step))
    for i in range(n + 1):
        x = x0 + (x1 - x0) * i / n
        pts.append((x, y + (0 if i % 2 else (-depth if up else depth))))
    return pts


def layer(shape, anchor, draw):
    cv = C.Canvas(shape, anchor)
    draw(cv)
    return cv.arr()


def shade_rows(a, step, hexes, y0, anchor):
    """horizontal feather / scallop rows: every `step` rows from y0 a darker line inside the layer."""
    al = a[:, :, 3] > 0
    H = a.shape[0]
    for k, y in enumerate(range(int(anchor[1] + y0), H, step)):
        row = al[y] & al[min(H - 1, y + 1)]
        a[y, row] = C.rgba(hexes[k % len(hexes)])
    return a


def feather_tex(a, y0, anchor, ramp, fh=8, fw=5):
    """overlapping rows of downward feather tips inside the layer: light quill tops, dark scalloped tip edges,
    rows darker toward the hem. ramp = [dark, shade, mid, light]."""
    al = a[:, :, 3] > 0
    ys, xs = np.nonzero(al)
    if not len(ys):
        return a
    top = int(anchor[1] + y0)
    nrows = max(1, (ys.max() - top) // fh + 1)
    for y, x in zip(ys, xs):
        r, v = divmod(y - top, fh)
        if r < 0:
            r, v = 0, 0
        u = (x + r * (fw // 2)) % fw
        edge_v = (fh - 1 if 0 < u < fw - 1 else fh - 2) - ((x * 7 + r * 3) % 3 == 0)
        dark = r >= nrows * 0.55
        if v >= edge_v:
            c = ramp[0]
        elif u == 0 and v >= 1:
            c = ramp[1]
        elif u == fw // 2 and 1 <= v < edge_v - 1:  # quill
            c = ramp[1] if not dark else ramp[0]
        elif v <= 1:
            c = ramp[2] if dark else ramp[3]
        else:
            c = ramp[1] if dark else ramp[2]
        a[y, x] = C.rgba(c)
    return a


def vstripes(a, step, hexes, x_off=0):
    al = a[:, :, 3] > 0
    for k, x in enumerate(range(x_off % step, a.shape[1], step)):
        a[al[:, x], x] = C.rgba(hexes[k % len(hexes)])
    return a


def edge_shade(a, hexe, n=2):
    """darken the outer n px of a layer (rim shadow before the outline)."""
    al = a[:, :, 3] > 0
    rim = al & C.dilate(~al, n)
    a[rim] = C.rgba(hexe)
    return a


def finish(a, ink):
    return C.outlined(a, ink)


def put_over(arr, lay, protect):
    keep = arr.copy()
    C.over(arr, lay)
    arr[protect] = keep[protect]
    return arr


def head_mask(arr, anchor, s, extra=0):
    ny = sk(s, "neck")[1]
    m = np.zeros(arr.shape[:2], bool)
    m[:max(0, int(anchor[1] + ny + extra))] = True
    return m & (arr[:, :, 3] > 0)


def hand_mask(shape, anchor, s, r=3):
    m = np.zeros(shape[:2], bool)
    for k in ("hand", "off"):
        p = sk(s, k)
        if p:
            m |= C.disc(shape, anchor[0] + p[0], anchor[1] + p[1], r)
    return m


def weapon_mask(arr):
    return C.color_mask(arr, KEEP) if KEEP else np.zeros(arr.shape[:2], bool)


def pad(arr, s, old_anchor, cell, anchor):
    """copy into a bigger cell, feet anchor kept on the new anchor."""
    W, H = cell
    out = np.zeros((H, W, 4), np.uint8)
    dx, dy = anchor[0] - old_anchor[0], anchor[1] - old_anchor[1]
    assert dx >= 0 and dy >= 0
    h, w = arr.shape[:2]
    out[dy:dy + h, dx:dx + w] = arr[:H - dy, :W - dx]
    return out


def foot_blobs(arr, anchor):
    al = arr[:, :, 3] > 0
    rows = np.nonzero(al.any(axis=1))[0]
    if not len(rows):
        return []
    b = rows.max()
    band = al.copy()
    band[:b - 4] = False
    out = []
    for c in C.components(band):
        xs = np.nonzero(c.any(axis=0))[0]
        ys = np.nonzero(c.any(axis=1))[0]
        if c.sum() >= 4:
            out.append((xs.min(), xs.max(), ys.max()))
    # merged pair (feet together): split in two
    if len(out) == 1 and out[0][1] - out[0][0] >= 10:
        x0, x1, y = out[0]
        m = (x0 + x1) // 2
        out = [(x0, m - 1, y), (m + 1, x1, y)]
    return out[:2]


# --------------------------------------------------------------------------------------------- sagiri
SAG_FEATHER = ["#7a7688", "#a7a3b4", "#d2cfd9", "#f4f2ec"]
SAG_INK = "#2a2a36"
SAG_SLATE = ["#33405a", "#4c5c7c", "#5f7190", "#8191b0"]
SAG_CREAM = ["#b7a98c", "#d8ccb0", "#efe6d2"]
SAG_OCHRE = ["#9c7330", "#e3b54a", "#f2d27a"]
SAG_WOOD = ["#6e4a22", "#b88a40", "#e0b45c"]
STILT = 12


def sagiri_palette(hero):
    p = C.PARTS[hero]
    if hero == "boy":
        mp = dict(zip(p["cape"], SAG_SLATE[1:]))
        mp.update(zip(p["legs"], [SAG_CREAM[0], SAG_CREAM[1], SAG_CREAM[1], SAG_CREAM[2]]))
        mp.update(zip(p["sash"], [SAG_OCHRE[0], SAG_OCHRE[1]]))
        mp.update(zip(p["trim"], [SAG_OCHRE[1], SAG_OCHRE[2]]))
        mp.update(zip(p["metal"], SAG_SLATE[:3]))
    else:
        mp = dict(zip(p["cape"], SAG_SLATE))
        mp.update(zip(p["sash"], SAG_OCHRE))
        mp.update(zip(p["legs"], SAG_CREAM))
        mp.update(zip(p["trim"], SAG_OCHRE))
    return mp


def sagiri(f, arr, s, anchor):
    shape = arr.shape
    ax, ay = anchor
    ny = sk(s, "neck")[1]
    pre = arr.copy()
    arr = recolor(arr, sagiri_palette(f.hero), rows_below(shape, anchor, ny + 2))
    if f.tumble:
        return arr, s
    sl, sr, hp = sk(s, "sh_l"), sk(s, "sh_r"), sk(s, "hip")
    if not (sl and sr and hp):
        return arr, s
    shy = min(sl[1], sr[1])
    cx = (sl[0] + sr[0]) / 2.0
    half = max(abs(sr[0] - sl[0]) / 2.0, 7)
    feet = C.bottom_y(arr) - ay
    kb = hp[1] + 0.62 * (feet - hp[1])  # knees
    lg = trail(f, 3)
    d = f.dir
    prot = head_mask(arr, anchor, s, 1) | weapon_mask(pre)
    if d in ("s", "se", "n", "ne"):
        sq = 0.6 if d in ("se", "ne") else 1.0
        l, r = cx - half - 1, cx + half + 1
        fl = 9 * sq + 3
        back = [(l - 3, shy + 3), (l + 1, shy - 4), (r - 1, shy - 4), (r + 3, shy + 3),
                (r + fl + lg * 0.5, kb - 4)] + zig(r + fl + lg, l - fl + lg, kb, 5, 3) + [(l - fl + lg * 0.5, kb - 4)]
        lay = layer(shape, anchor, lambda cv: cv.poly(back, SAG_FEATHER[2]))
        feather_tex(lay, shy - 4, anchor, SAG_FEATHER)
        lay = finish(lay, SAG_INK)
        if d in ("n", "ne"):
            arr = put_over(arr, lay, prot)
        else:
            C.under(arr, lay)

        def caps(cv):
            for side in (-1, 1):
                if d == "se" and side == 1:
                    w0 = half + 2
                else:
                    w0 = half + 4
                x_in = cx + side * 3
                cap = [(x_in, ny + 1), (cx + side * w0, shy - 2), (cx + side * (w0 + 2), shy + 6),
                       (cx + side * (w0 + 1), shy + 12)] + \
                    zig(cx + side * (w0 + 1), cx + side * 5, shy + 13, 3, 3) + [(cx + side * 5, shy + 6)]
                cv.poly(cap, SAG_FEATHER[3])
        cl = layer(shape, anchor, caps)
        feather_tex(cl, ny + 1, anchor, SAG_FEATHER, 5, 4)
        cl = finish(cl, SAG_INK)
        if d in ("s", "se"):
            arr = put_over(arr, cl, prot | hand_mask(shape, anchor, s))
        else:
            arr = put_over(arr, cl, prot)
    else:  # e: the folded wing hangs behind the back, a cap over the near shoulder
        xm = cx
        back = [(xm - 3, shy - 4), (xm + 3, shy - 2), (xm + 4, shy + 8), (xm + 1, kb - 2)] + \
            zig(xm + 1 + lg * 0.3, xm - 14 + lg, kb, 5, 3) + [(xm - 13 + lg * 0.7, shy + 10), (xm - 9, shy - 1)]
        lay = layer(shape, anchor, lambda cv: cv.poly(back, SAG_FEATHER[2]))
        feather_tex(lay, shy - 4, anchor, SAG_FEATHER)
        C.under(arr, finish(lay, SAG_INK))
        cap = [(xm - 6, ny + 1), (xm + 3, ny + 2), (xm + 6, shy + 6)] + zig(xm + 6, xm - 9, shy + 12, 3, 3) + \
            [(xm - 9, shy + 2)]
        cl = layer(shape, anchor, lambda cv: cv.poly(cap, SAG_FEATHER[3]))
        feather_tex(cl, ny + 1, anchor, SAG_FEATHER, 5, 4)
        arr = put_over(arr, finish(cl, SAG_INK), prot | hand_mask(shape, anchor, s))
    cr = sk(s, "crown")
    if cr:
        lgp = trail(f, 3, 2)
        side = -1 if d in ("e", "se", "ne") else 1

        def plumes(cv):
            n = 2 if f.hero == "girl" else 1
            for k in range(n):
                L = (30 if f.hero == "girl" else 10) - 7 * k
                bx, by = cr[0] + side * (2 + 2 * k), cr[1] + (3 if f.hero == "girl" else 2)
                pts = []
                for t in np.linspace(0, 1, 12):
                    x = bx + side * (L * 0.55 * t * t) + lgp * t + side * 3 * k * t
                    y = by - L * t + (L * 0.25) * t * t * (1 + k)
                    pts.append((x, y))
                col = SAG_INK if f.hero == "girl" else SAG_FEATHER[3]
                for o in (0, 1, 2) if f.hero == "girl" else (0, 1):
                    cv.path([(x + o, y) for x, y in pts[:12 - 3 * o]], col if o < 2 else "#4a4c60")
        pl = layer(shape, anchor, plumes)
        if f.hero == "boy":
            pl = finish(pl, SAG_INK)
        if d in ("n", "ne"):
            arr = put_over(arr, pl, weapon_mask(pre))
        else:
            C.under(arr, pl)
    return arr, s


def stilts(f, arr, s, anchor):
    """everything rises STILT px; a sandal plank under each foot and one wooden tooth down to the old sole row."""
    if f.tumble:
        return arr, s
    blobs = foot_blobs(arr, anchor)
    out = np.zeros_like(arr)
    out[:-STILT] = arr[STILT:]
    cv = C.Canvas(arr.shape, anchor)
    ax, ay = anchor
    for x0, x1, yb in blobs:
        y = yb - STILT - ay  # sole row after the lift (feet px)
        w = min(7, max(4, x1 - x0 + 1))
        cx = (x0 + x1) / 2.0 - ax
        cv.poly([(cx - w / 2.0 - 0.5, y + 1), (cx + w / 2.0, y + 1), (cx + w / 2.0, y + 2),
                 (cx - w / 2.0 - 0.5, y + 2)], SAG_WOOD[2])
        ci = int(round(cx))
        cv.poly([(ci - 1, y + 3), (ci + 1, y + 3), (ci + 1, y + STILT - 1), (ci - 1, y + STILT - 1)], SAG_WOOD[1])
        cv.line((ci - 1, y + 3), (ci - 1, y + STILT - 1), SAG_WOOD[2])
    lay = finish(cv.arr(), SAG_INK)
    C.under(out, lay)
    s2 = {k: (None if v is None else [v[0], v[1] - STILT]) for k, v in s.items()}
    return out, s2


# --------------------------------------------------------------------------------------------- yomayu
YO_CREAM = ["#a8977a", "#d6c8aa", "#f6efdc"]
YO_BOY = ["#262c4e", "#3e4a7a", "#5b6aa0", "#8f9cc8"]
YO_GIRL = ["#7a5f9c", "#a58bc6", "#c9b4e2", "#f3b79a"]
YO_GOLD = ["#b8862e", "#ffc85a"]
YO_RUFF = ["#c9bfa8", "#efe7d6", "#fbf7ee"]
YO_INK = "#221624"
YO_BELT = ["#6a2a26", "#a8432f"]


def yomayu_palette(hero):
    p = C.PARTS[hero]
    if hero == "boy":
        mp = dict(zip(p["cape"], YO_CREAM))
        mp.update(zip(p["legs"], [YO_CREAM[0], YO_CREAM[1], YO_CREAM[1], YO_CREAM[2]]))
        mp.update(zip(p["sash"], YO_BELT))
        mp.update(zip(p["metal"], YO_CREAM))
    else:
        mp = dict(zip(p["cape"], [YO_GIRL[0], YO_CREAM[0], YO_CREAM[1], YO_CREAM[2]]))
        mp.update(zip(p["legs"], YO_CREAM))
        mp.update(zip(p["sash"], YO_GIRL[:3]))
    return mp


def yomayu(f, arr, s, anchor):
    shape = arr.shape
    ny = sk(s, "neck")[1]
    pre = arr.copy()
    arr = recolor(arr, yomayu_palette(f.hero), rows_below(shape, anchor, ny + 2))
    if f.hero == "boy":  # ash hair (sheet), not the lilac stand-in
        import yomayu as Y
        arr = recolor(arr, dict(zip(Y.HAIR_R, ["#a89c8c", "#d8d0c2", "#f2ede4"])), np.ones(shape[:2], bool))
    if f.tumble:
        return arr, s
    sl, sr, hp, cr = sk(s, "sh_l"), sk(s, "sh_r"), sk(s, "hip"), sk(s, "crown")
    if not (sl and sr and hp):
        return arr, s
    ax, ay = anchor
    shy = min(sl[1], sr[1])
    cx = (sl[0] + sr[0]) / 2.0
    half = max(abs(sr[0] - sl[0]) / 2.0, 7)
    feet = C.bottom_y(arr) - ay
    hem = feet - 9 if f.hero == "boy" else feet - 11
    ramp = YO_BOY if f.hero == "boy" else YO_GIRL
    lg = trail(f, 3)
    d = f.dir
    prot = head_mask(arr, anchor, s, 1) | weapon_mask(pre)

    def bell(cv, x_l, x_r, top, fl_l, fl_r):
        pts = [(x_l, top), (x_r, top), (x_r + fl_r + lg, hem)]
        if f.hero == "girl":
            n = 5
            for i in range(n + 1):
                x = x_r + fl_r + lg + (x_l - fl_l - x_r - fl_r) * i / n
                pts.append((x, hem + (2 if i % 2 else 0)))
        else:
            pts.append((x_l - fl_l + lg, hem))
        cv.poly(pts, ramp[2])

    if d in ("s", "se", "n", "ne"):
        fl = 13 if d in ("s", "n") else 10
        lay = layer(shape, anchor, lambda cv: bell(cv, cx - half - 1, cx + half + 1, shy - 2, fl, fl))
        vstripes(lay, 4, [ramp[1]], int(ax + cx))
        al = lay[:, :, 3] > 0
        mid = al & rows_below(shape, anchor, (shy + hem) / 2.0 + 3) & (lay[:, :, :3] == C.rgb(ramp[2])).all(axis=2)
        lay[mid] = C.rgba(ramp[3] if f.hero == "boy" else YO_GIRL[3])
        lower = al & rows_below(shape, anchor, hem - 3)
        lay[lower] = C.rgba(YO_GOLD[1] if f.hero == "boy" else YO_GIRL[3])
        edge_shade(lay, ramp[0], 1)
        if d in ("n", "ne"):  # crescent on the back
            cy = shy + 14
            ccx = cx + (2 if d == "ne" else 0)
            moon = layer(shape, anchor, lambda cv: cv.ell(ccx, cy, 6, 6, YO_GOLD[1]))
            cut = layer(shape, anchor, lambda cv: cv.ell(ccx + 3, cy - 2, 6, 6, YO_GOLD[1]))
            mm = (moon[:, :, 3] > 0) & ~(cut[:, :, 3] > 0) & al
            lay[mm] = C.rgba(YO_GOLD[1])
        lay = finish(lay, YO_INK)
        if d in ("n", "ne"):
            arr = put_over(arr, lay, prot)
        else:
            C.under(arr, lay)
            # open front: the drapes fall over the arms on both sides, the robe shows down the middle

            def drapes(cv):
                for side in (-1, 1):
                    if d == "se" and side == -1:
                        continue
                    xo = cx + side * (half + 2)
                    xi = cx + side * (4 if d == "s" else 5)
                    cv.poly([(xi, shy + 1), (xo, shy - 1), (xo + side * fl + lg, hem),
                             (xi + side * 4 + lg * 0.5, hem)], ramp[2])
            dl = layer(shape, anchor, drapes)
            vstripes(dl, 4, [ramp[1]], int(ax + cx))
            dal = dl[:, :, 3] > 0
            dl[dal & rows_below(shape, anchor, hem - 3)] = C.rgba(YO_GOLD[1] if f.hero == "boy" else YO_GIRL[3])
            edge_shade(dl, ramp[0], 1)
            arr = put_over(arr, finish(dl, YO_INK), prot | hand_mask(shape, anchor, s, 4))
    else:
        xm = cx
        pts = [(xm - 3, shy - 2), (xm + 4, shy - 1), (xm + 7, hem), (xm - 14 + lg, hem), (xm - 9 + lg * 0.5, shy + 8)]
        lay = layer(shape, anchor, lambda cv: cv.poly(pts, ramp[2]))
        vstripes(lay, 4, [ramp[1]], int(ax + cx))
        al = lay[:, :, 3] > 0
        lay[al & rows_below(shape, anchor, hem - 3)] = C.rgba(YO_GOLD[1] if f.hero == "boy" else YO_GIRL[3])
        edge_shade(lay, ramp[0], 1)
        lay = finish(lay, YO_INK)
        C.under(arr, lay)
        front = [(xm - 1, shy), (xm + 5, shy), (xm + 8, hem), (xm + 2 + lg * 0.3, hem)]
        dl = layer(shape, anchor, lambda cv: cv.poly(front, ramp[2]))
        dl[(dl[:, :, 3] > 0) & rows_below(shape, anchor, hem - 3)] = C.rgba(
            YO_GOLD[1] if f.hero == "boy" else YO_GIRL[3])
        edge_shade(dl, ramp[0], 1)
        arr = put_over(arr, finish(dl, YO_INK), prot | hand_mask(shape, anchor, s, 4))
    # ruff over the shoulders
    rw = half + 3 if d in ("s", "n") else half + 1

    def ruff(cv):
        rx = cx + (2 if d == "e" else 0)
        cv.ell(rx, ny + 3, int(rw), 4, YO_RUFF[1])
        for k in range(-int(rw), int(rw) + 1, 3):
            cv.ell(rx + k, ny + 6, 1, 1, YO_RUFF[1])
    rl = layer(shape, anchor, ruff)
    rl[(rl[:, :, 3] > 0) & ~rows_below(shape, anchor, ny + 3)] = C.rgba(YO_RUFF[2])
    edge_shade(rl, YO_RUFF[0], 1)
    arr = put_over(arr, finish(rl, YO_INK), head_mask(arr, anchor, s, 0) | weapon_mask(pre))
    # antennae (drawn before the head? no: they rise above it, behind the hat brim)
    if cr:
        lgp = trail(f, 2, 2)

        def ant(cv):
            for side in (-1, 1):
                if d == "e" and side == -1:
                    continue
                bx = cr[0] + side * (3 if d in ("s", "n") else 2)
                by = cr[1] + (4 if f.hero == "boy" else 2)
                tx = bx + side * 6 + lgp
                ty = cr[1] - 12
                if f.hero == "boy":  # broad flat feather
                    cv.poly([(bx, by), (tx - side * 2, ty + 4), (tx + side * 1, ty - 1), (tx + side * 3, ty + 2),
                             (bx + side * 2, by)], "#efe6d2")
                    cv.line((bx, by), (tx, ty + 1), "#b49a6a")
                else:  # long curled stalk
                    cv.line((bx, by), (tx, ty), "#b0623e")
                    cv.ell(tx + side * 2, ty - 1, 2, 2, "#b0623e")
                    cv.px(tx + side * 2, ty - 1, "#f3b79a")
        al = layer(shape, anchor, ant)
        al = finish(al, YO_INK) if f.hero == "boy" else al
        C.under(arr, al)
    return arr, s


# --------------------------------------------------------------------------------------------- iwabe
IW_STRAW = ["#7a5a28", "#b48c48", "#d9be7a", "#efd99a"]
IW_MOSS = ["#2f5230", "#4f7d48", "#7fae6a", "#b5d38a"]
IW_RUST = ["#6a2620", "#933a2c", "#b5523b", "#d0704e"]
IW_KIMONO_B = ["#20261c", "#323c2a", "#46533a"]
IW_KIMONO_G = ["#b98c84", "#e3c3b4", "#f6e6da"]
IW_INK = "#2b2620"


def iwabe_palette(hero):
    p = C.PARTS[hero]
    if hero == "boy":
        mp = dict(zip(p["cape"], IW_KIMONO_B))
        mp.update(zip(p["legs"], [IW_RUST[0], IW_RUST[1], IW_RUST[2], IW_RUST[3]]))
        mp.update(zip(p["sash"], [IW_STRAW[1], IW_STRAW[2]]))
        mp.update(zip(p["metal"], IW_KIMONO_B))
    else:
        mp = dict(zip(p["cape"], IW_RUST))
        mp.update(zip(p["legs"], IW_RUST[:3]))
        mp.update(zip(p["sash"], IW_KIMONO_G))
    return mp


def iwabe(f, arr, s, anchor):
    shape = arr.shape
    ny = sk(s, "neck")[1]
    pre = arr.copy()
    arr = recolor(arr, iwabe_palette(f.hero), rows_below(shape, anchor, ny + 2))
    if f.tumble:
        return arr, s
    sl, sr, hp = sk(s, "sh_l"), sk(s, "sh_r"), sk(s, "hip")
    if not (sl and sr and hp):
        return arr, s
    ax, ay = anchor
    shy = min(sl[1], sr[1])
    cx = (sl[0] + sr[0]) / 2.0
    half = max(abs(sr[0] - sl[0]) / 2.0, 9)
    d = f.dir
    lg = trail(f, 1.5)
    feet = C.bottom_y(arr) - ay
    prot = head_mask(arr, anchor, s, 2) | weapon_mask(pre)
    hands = hand_mask(shape, anchor, s, 3)
    side_k = 0.55 if d == "e" else (0.85 if d in ("se", "ne") else 1.0)
    hx = hp[0]
    # wide rust hakama: hip -> ankle, ballooning, gathered above the geta
    import iwabe as IW
    stone = C.color_mask(pre, IW.GRANITE + IW.MOSS) & ~head_mask(pre, anchor, s, 2)
    if True:
        hb = feet - 4
        hw = max(abs(sk(s, "hip_r", hp)[0] - sk(s, "hip_l", hp)[0]) / 2.0 - 1, 7) * (0.8 if d == "e" else 1.0)
        hw0 = hw
        blobs = foot_blobs(arr, anchor)
        fxs = sorted((b[0] + b[1]) / 2.0 - ax for b in blobs) or [hx - 4, hx + 4]
        if len(fxs) == 1:
            fxs = [fxs[0] - 3, fxs[0] + 3]
        crotch = hp[1] + 0.45 * (hb - hp[1])
        bw = 5 if d != "e" else 4

        def hak(cv):
            cv.poly([(hx - hw, hp[1] - 2), (hx + hw, hp[1] - 2), (hx + hw + 2, crotch), (hx - hw - 2, crotch)],
                    IW_RUST[2])
            for fxx in fxs:
                out_side = -1 if fxx < hx else 1
                mid = crotch + 0.6 * (hb - crotch)
                cv.poly([(fxx - bw + (hx - fxx) * 0.3, crotch - 1), (fxx + bw + (hx - fxx) * 0.3, crotch - 1),
                         (fxx + bw + 2 + (out_side > 0) * 2, mid), (fxx + bw - 1, hb), (fxx - bw + 1, hb),
                         (fxx - bw - 2 - (out_side < 0) * 2, mid)], IW_RUST[2])
        hl = layer(shape, anchor, hak)
        vstripes(hl, 3, [IW_RUST[1]], int(ax + hx))
        hal = hl[:, :, 3] > 0
        band = hal & rows_below(shape, anchor, hb - 4) & ~rows_below(shape, anchor, hb - 2)
        hl[band] = C.rgba(IW_STRAW[2])
        edge_shade(hl, IW_RUST[0], 1)
        hl = finish(hl, IW_INK)
        xx = np.arange(shape[1])[None, :] - ax - hx
        sleeves = C.color_mask(arr, IW_KIMONO_B + [IW_INK]) & (np.abs(xx) > hw - 3) & \
            ~rows_below(shape, anchor, crotch)
        arr = put_over(arr, hl, prot | hands | stone | sleeves)
        if f.kind == "move" and f.base_anim in ("idle", "walk", "run"):
            # big granite arms hanging at the sides (wrapped forearms, stone fists), over the hakama
            def arms(cv):
                for hk in ("hand", "off"):
                    hpnt = sk(s, hk)
                    if not hpnt:
                        continue
                    shp = min((sl, sr), key=lambda q: abs(q[0] - hpnt[0]))
                    if d == "e" and hk == "hand":
                        continue
                    a0 = (shp[0] + (2 if shp[0] > cx else -2), shy + 6)
                    a1 = (hpnt[0], hpnt[1] - 2)
                    for o in range(-2, 3):
                        cv.line((a0[0] + o, a0[1]), (a1[0] + o, a1[1]), IW.GRANITE[2])
                    mx, my = (a0[0] + 2 * a1[0]) / 3.0, (a0[1] + 2 * a1[1]) / 3.0
                    for o in range(-2, 3):
                        cv.line((mx - 3, my + o), (mx + 3, my + o), "#efe6d2")
                    cv.ell(a1[0], a1[1] + 1, 3, 3, IW.GRANITE[1])
                    cv.px(a1[0] - 1, a1[1], IW.GRANITE[3])
            al = layer(shape, anchor, arms)
            edge_shade(al, IW.GRANITE[0], 1)
            arr = put_over(arr, finish(al, IW_INK), prot)

        def rope(cv):
            for k in range(-int(hw0) - 1, int(hw0) + 2):
                cv.px(hx + k, hp[1] - 3, IW_STRAW[2 + (k % 2)])
                cv.px(hx + k, hp[1] - 2, IW_STRAW[1 + (k % 2)])
                cv.px(hx + k, hp[1] - 1, IW_STRAW[2])
            if d in ("s", "se"):
                cv.ell(hx + 2, hp[1] + 2, 2, 2, IW_STRAW[2])
                cv.line((hx + 2, hp[1] + 3), (hx + 2, hp[1] + 9), IW_STRAW[1])
                cv.line((hx + 3, hp[1] + 3), (hx + 3, hp[1] + 8), IW_STRAW[3])
        arr = put_over(arr, finish(layer(shape, anchor, rope), IW_INK), prot | hands)
    # straw mantle: a mound from the neck over both shoulders, two fringe tiers, lumpy moss on top
    w1, w2, w3 = (half + 4) * side_k, (half + 6) * side_k, (half + 8) * side_k
    ox = 2 if d == "e" else 0
    t1, t2 = shy + 6, shy + 12

    def mantle(cv):
        pts = [(cx + ox - 4, ny - 1), (cx + ox + 4, ny - 1), (cx + ox + w1, shy), (cx + ox + w3 + lg * 0.3, t2 - 2)]
        pts += zig(cx + ox + w3 + lg * 0.3, cx + ox - w3 + lg * 0.3, t2, 2, 2)
        pts += [(cx + ox - w3 + lg * 0.3, t2 - 2), (cx + ox - w1, shy)]
        cv.poly(pts, IW_STRAW[2])
    lay = layer(shape, anchor, mantle)
    vstripes(lay, 2, [IW_STRAW[1], IW_STRAW[3]], int(ax + cx))
    lal = lay[:, :, 3] > 0
    tier = lal & rows_below(shape, anchor, t1) & ~rows_below(shape, anchor, t1 + 1)
    lay[tier] = C.rgba(IW_STRAW[0])
    edge_shade(lay, IW_STRAW[0], 1)

    def moss(cv):
        n = 7
        for i in range(n + 1):
            t = i / n
            x = cx + ox - w1 - 1 + (2 * w1 + 2) * t
            y = ny + 1 + (shy + 3 - ny - 1) * (abs(t - 0.5) * 2) ** 0.8
            cv.ell(x, y, 3, 3, IW_MOSS[2])
        cv.ell(cx + ox, ny + 1, 6, 3, IW_MOSS[2])
    ml = layer(shape, anchor, moss)
    mal = ml[:, :, 3] > 0
    ml[mal & np.roll(~mal, 2, axis=0)] = C.rgba(IW_MOSS[3])
    ml[mal & np.roll(~mal, -1, axis=0)] = C.rgba(IW_MOSS[1])
    if f.hero == "girl":  # small white flowers in the moss
        ys, xs = np.nonzero(mal)
        for k in range(len(xs)):
            if (xs[k] * 5 + ys[k] * 3) % 23 == 0:
                ml[ys[k], xs[k]] = C.rgba("#fbf7ee")
    C.over(lay, ml)
    lay = finish(lay, IW_INK)
    arr = put_over(arr, lay, prot | (hands if d in ("s", "se", "e") else False))
    return arr, s


# --------------------------------------------------------------------------------------------- rillkin
RK_TEAL = ["#1d4744", "#2f7570", "#3f9a90", "#6cc0b2"]
RK_PERS = ["#8a3c1c", "#c8642e", "#ef8a4a", "#f6ae78"]
RK_BELT = ["#4a2e1c", "#7d5134"]
RK_BRASS = ["#8a6420", "#d6a548", "#f2d690"]
RK_INK = "#221624"


def rillkin_palette(hero):
    p = C.PARTS[hero]
    if hero == "boy":
        mp = dict(zip(p["cape"], RK_TEAL[1:]))
        mp.update(zip(p["legs"], RK_PERS))
        mp.update(zip(p["sash"], RK_BELT))
        mp.update(zip(p["trim"], RK_BRASS[1:]))
        mp.update(zip(p["metal"], RK_TEAL[:3]))
    else:
        mp = dict(zip(p["cape"], RK_TEAL))
        mp.update(zip(p["legs"], RK_PERS[1:]))
        mp.update(zip(p["sash"], ["#e9dcc4", "#f4ead8", "#fbf5ea"]))  # pocket apron
        mp.update(zip(p["trim"], RK_BRASS))
    return mp


def rillkin(f, arr, s, anchor):
    import rillkin as RK
    shape = arr.shape
    ax, ay = anchor
    ny = sk(s, "neck")[1]
    pre = arr.copy()
    arr = recolor(arr, rillkin_palette(f.hero), rows_below(shape, anchor, ny + 1))
    if f.tumble:
        return arr, s
    d = f.dir
    cr, nk, hp, tl = sk(s, "crown"), sk(s, "neck"), sk(s, "hip"), sk(s, "tail")
    prot = head_mask(arr, anchor, s, 0) | weapon_mask(pre) | hand_mask(shape, anchor, s, 2)
    feet = C.bottom_y(arr) - ay
    blobs = foot_blobs(arr, anchor)  # before the tail reaches the ground
    # big comma tail (sheet: the tail is as long as the legs), trailing and swinging
    if tl and hp:
        lgt = trail(f, 2, 1)
        side = -1 if d in ("e", "se", "ne") else (1 if f.hero == "boy" else -1)
        L = 20 if f.hero == "boy" else 17

        def tail(cv):
            for k in range(18):
                t = k / 17.0
                x = tl[0] + side * (3 + L * t) + lgt * t
                y = tl[1] + 2 + (feet - tl[1] - 4) * math.sin(math.pi * 0.5 * min(1, t * 1.6)) - 18 * max(0, t - 0.65) ** 1.5
                r = (3.6 if f.hero == "boy" else 3.0) * (1 - 0.65 * t) + 0.5
                x = max(-ax + 2 + r, min(shape[1] - ax - 3 - r, x))
                cv.ell(x, y, int(round(r)), int(round(r)), RK.TAIL[1])
        tlay = layer(shape, anchor, tail)
        tal = tlay[:, :, 3] > 0
        tlay[tal & np.roll(~tal, 1, axis=0)] = C.rgba(RK.TAIL[2])
        tlay[tal & np.roll(~tal, -1, axis=0)] = C.rgba(RK.TAIL[0])
        tlay = finish(tlay, RK_INK)
        if d in ("n", "ne"):
            arr = put_over(arr, tlay, weapon_mask(pre))
        else:
            C.under(arr, tlay)
    # pear: puffy persimmon trousers hip -> below the knee with cream fur cuffs
    if hp and f.base_anim in ("idle", "walk", "run", "draw", "ready", "stab1", "stab2", "whistle", "hurt"):
        hw = max(abs(sk(s, "hip_r", hp)[0] - sk(s, "hip_l", hp)[0]) / 2.0, 5) * (0.8 if d == "e" else 1.0)
        kb = feet - 4
        fxs = sorted((b[0] + b[1]) / 2.0 - ax for b in blobs) or [hp[0] - 3, hp[0] + 3]
        if len(fxs) == 1:
            fxs = [fxs[0] - 2, fxs[0] + 2]
        bw = 3 if d != "e" else 2

        def trou(cv):
            cv.poly([(hp[0] - hw, hp[1] - 1), (hp[0] + hw, hp[1] - 1), (hp[0] + hw + 1, hp[1] + 4),
                     (hp[0] - hw - 1, hp[1] + 4)], RK_PERS[2])
            for fx in fxs:
                cv.ell(fx + (hp[0] - fx) * 0.25, (hp[1] + 4 + kb) / 2.0, bw + 1, int((kb - hp[1] - 4) / 2) + 1,
                       RK_PERS[2])
                cv.line((fx + (hp[0] - fx) * 0.25 + 1, hp[1] + 5), (fx + 1, kb - 3), RK_PERS[1])
            if len(fxs) == 2 and d in ("s", "n", "se", "ne"):
                mx_ = (fxs[0] + fxs[1]) / 2.0
                cv.line((mx_, hp[1] + 6), (mx_, kb + 1), RK_PERS[0])
                cv.line((mx_ - 1, hp[1] + 8), (mx_ - 1, kb), RK_PERS[1])
                cv.poly([(fx - bw, kb - 1), (fx + bw, kb - 1), (fx + bw, kb + 1), (fx - bw, kb + 1)], "#efe2c8")
        tr = layer(shape, anchor, trou)
        trl = tr[:, :, 3] > 0
        orange = (tr[:, :, :3] == C.rgb(RK_PERS[2])).all(axis=2)
        tr[trl & np.roll(~trl, 1, axis=0) & orange] = C.rgba(RK_PERS[3])
        edge_shade(tr, RK_PERS[0], 1)
        arr = put_over(arr, finish(tr, RK_INK), prot | (C.color_mask(arr, RK_TEAL) & ~rows_below(shape, anchor, hp[1])))
    if cr and nk:
        # otter head over the scaled hero head: round brown skull, small round ears, cream muzzle, nose, eyes;
        # the hero marks stay (boy: red headband across the brow; girl: the hat is kept in front)
        hcx = cr[0] + {"s": 0, "se": 1, "e": 2, "ne": 0, "n": 0}[d]
        hcy = cr[1] + 0.52 * (nk[1] - cr[1])
        rx, ry = 6, 6

        def head(cv):
            for ex in ((-5, 5) if d in ("s", "n") else ((-3, 5) if d in ("se", "ne") else (-3,))):
                cv.ell(hcx + ex, hcy - ry + 1, 2, 2, RK.FUR[1])
            cv.ell(hcx, hcy, rx, ry, RK.FUR[1])
            if d != "n":
                mxo = {"s": 0, "se": 2, "e": 4, "ne": -1}[d]
                if d != "ne":
                    cv.ell(hcx + mxo, hcy + 3, 3 if d == "s" else 3, 2, "#efe2c8")
                    cv.px(hcx + mxo + (2 if d == "e" else 0), hcy + 1, RK_INK)
                    cv.px(hcx + mxo + (2 if d == "e" else 0) + (1 if d == "s" else 0), hcy + 1, RK_INK)
                    eyes = {"s": (-3, 2), "se": (-1, 4), "e": (3,)}[d]
                    for ex in eyes:
                        cv.px(hcx + ex, hcy - 1, RK_INK)
                        cv.px(hcx + ex, hcy - 2, RK_INK)
            if f.hero == "boy":
                for xx in range(-rx, rx + 1):
                    cv.px(hcx + xx, hcy - 3, "#bd513f")
                    cv.px(hcx + xx, hcy - 4, "#953c39")
        hl = layer(shape, anchor, head)
        hal = hl[:, :, 3] > 0
        hl[hal & np.roll(~hal, 1, axis=0) & (hl[:, :, :3] == C.rgb(RK.FUR[1])).all(axis=2)] = C.rgba(RK.FUR[2])
        hl = finish(hl, RK_INK)
        hat = C.color_mask(arr, C.PARTS["girl"]["trim"] + C.PARTS["girl"]["sash"] + ["#e9a35e", "#c97f50"]) \
            if f.hero == "girl" else np.zeros(shape[:2], bool)
        arr = put_over(arr, hl, weapon_mask(pre) | hat)
    if False and cr and nk and d != "n":
        fy = cr[1] + 0.62 * (nk[1] - cr[1])  # muzzle row
        gy = cr[1] + 0.18 * (nk[1] - cr[1])  # goggles up on the brow / cap
        mx = {"s": 0, "se": 2, "e": 4, "ne": None}[d]
        cv = C.Canvas(shape, anchor)
        if mx is not None:
            cv.ell(cr[0] + mx, fy + 1, 3 if d != "e" else 2, 2, "#efe2c8")
            cv.px(cr[0] + mx + (1 if d == "e" else 0), fy, RK_INK)
        xs = {"s": (-3, 3), "se": (-1, 4), "e": (3,), "ne": (-3,)}[d]
        for x in xs:
            cv.ell(cr[0] + x, gy, 1, 1, RK_BRASS[1])
        lay = cv.arr()
        for x in xs:
            px_ = int(round(ax + cr[0] + x))
            py_ = int(round(ay + gy))
            if 0 <= py_ < shape[0] and 0 <= px_ < shape[1]:
                lay[py_, px_] = C.rgba(RK_BRASS[2])
        lay = C.outlined(lay, RK_INK)
        C.over(arr, lay)
    return arr, s


DECOR = {"sagiri": sagiri, "yomayu": yomayu, "iwabe": iwabe, "rillkin": rillkin}
# r2 cells (feet anchor on the bottom row); sagiri grows for the stilts and the wing-cloak
CELLS = {
    "sagiri": {"move": ((80, 148), (40, 147)), "action": ((128, 172), (64, 168))},
    "rillkin": {"move": ((80, 96), (40, 95)), "action": ((128, 120), (64, 116))},
}
TARGET = {"sagiri": 106 + STILT}


def frame(race, mod, f, roll):
    """r2 frame: (arr in the r2 cell, sockets feet px)."""
    if f.anim.startswith("roll_"):
        a, s = roll.frame(mod, f)
    else:
        a, s = mod.frame(f)
    a[a[:, :, 3] < 255] = 0
    old_cell, old_anchor = mod.CELLS[f.kind]
    cell, anchor = CELLS.get(race, mod.CELLS)[f.kind]
    if (cell, anchor) != (old_cell, old_anchor):
        a = pad(a, s, old_anchor, cell, anchor)
    a, s = DECOR[race](f, a, s, anchor)
    if race == "sagiri" and not f.anim.startswith("roll_"):
        a, s = stilts(f, a, s, anchor)
    a[a[:, :, 3] < 255] = 0
    return a, s
