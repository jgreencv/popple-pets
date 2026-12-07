"""Rillkin (river-otter folk): the whole v5 hero at 0.72 scale about the feet anchor, otter fur, round ears,
a thick comma tail.

The scale is a palette-index majority downsample (no new colours, no blending; ties go to the darker colour so
1 px outlines survive), so proportions stay v5 (about 4 heads), never a big head. Skin and hair become fur
(face skin becomes a cream mask); round 4x4 ears on the v5 ear sockets; a nose on the muzzle; the tail sits
behind the body in s/se/e and over the cape hem in ne/n, with a 2-frame sway.
"""
import numpy as np

import common as C
import cuts

RACE = "rillkin"
STATUS = "final"
TARGET_HEIGHT = 63
HEIGHT_PX = 32
CELLS = {"move": ((64, 96), (32, 95)), "action": ((112, 120), (56, 116))}
S = 0.72

FUR = ["#4a2f22", "#7a5238", "#a3744f"]
CREAM = ["#c9b08c", "#f1dfc0"]
NOSE = "#2a1a1a"
TAIL = ["#3a1f1a", "#6a3426", "#9a5636"]  # darker, redder than the fur so it parts from the trousers
EAR_IN = "#d98a7a"
STRAW = ["#8a6a3a", "#c9a05a", "#e8cf8a"]  # basket pack / net bag (race piece)
INK = "#221624"  # v5 plum ink (in both palettes)


def ramp_hexes(hero):
    return FUR + CREAM + [NOSE, EAR_IN] + TAIL + STRAW


# ------------------------------------------------------------------------------------------- downsample
def _axis(n_dst, a_dst, a_src, n_src):
    """for each dst index: the src indices whose centres fall inside its footprint (1 or 2)."""
    out = []
    for X in range(n_dst):
        x = X - a_dst
        lo = int(np.ceil(x / S - 0.5))
        hi = int(np.ceil((x + 1) / S - 0.5)) - 1
        out.append([i + a_src for i in range(lo, hi + 1) if 0 <= i + a_src < n_src])
    return out


_AX = {}
THIN = False  # build_sets.py (weapon sets): keep thin protrusions (blades, shafts) the majority vote drops
_CREAM = {tuple(C.rgb(c)) for c in CREAM}


def downsample(src, src_anchor, cell, anchor):
    W, H = cell
    key = (src.shape, tuple(src_anchor), cell, tuple(anchor))
    if key not in _AX:
        _AX[key] = (_axis(W, anchor[0], src_anchor[0], src.shape[1]), _axis(H, anchor[1], src_anchor[1], src.shape[0]))
    xs, ys = _AX[key]
    out = np.zeros((H, W, 4), np.uint8)
    op = src[:, :, 3] > 0
    lum = src[:, :, 0].astype(int) * 3 + src[:, :, 1].astype(int) * 6 + src[:, :, 2].astype(int)
    rows_any = op.any(axis=1)
    for Y in range(H):
        yy = ys[Y]
        if not yy or not rows_any[yy].any():
            continue
        for X in range(W):
            xx = xs[X]
            if not xx:
                continue
            cand = [(y, x) for y in yy for x in xx]
            o = [(y, x) for y, x in cand if op[y, x]]
            if not o or 2 * len(o) < len(cand):
                continue
            counts = {}
            for y, x in o:
                k = tuple(src[y, x, :3])
                c = counts.get(k)
                counts[k] = (c[0] + 1, lum[y, x]) if c else (1, lum[y, x])
            # ties: the cream face wins (keeps the face open under the bangs), then the darker colour
            best = max(counts.items(), key=lambda kv: (kv[1][0], kv[0] in _CREAM, -kv[1][1]))[0]
            out[Y, X, :3] = best
            out[Y, X, 3] = 255
    if THIN:
        body = C.dilate(out[:, :, 3] > 0, 2, diag=True)
        for Y in range(H):
            yy = ys[Y]
            if not yy:
                continue
            for X in range(W):
                xx = xs[X]
                if not xx or body[Y, X]:
                    continue
                o = [(y, x) for y in yy for x in xx if op[y, x]]
                if not o:
                    continue
                # a pixel the vote dropped, away from the body: a thin weapon line; darkest-majority colour
                counts = {}
                for y, x in o:
                    k = tuple(src[y, x, :3])
                    counts[k] = counts.get(k, 0) + 1
                best = max(counts.items(), key=lambda kv: (kv[1], -(kv[0][0] * 3 + kv[0][1] * 6 + kv[0][2])))[0]
                out[Y, X, :3] = best
                out[Y, X, 3] = 255
    return out


def sc(p):
    return None if p is None else (p[0] * S, p[1] * S)


def ipt(p):
    return None if p is None else [int(round(p[0])), int(round(p[1]))]


# ------------------------------------------------------------------------------------------- recolour
def fur_remap(f, arr, skin, hair, ax, ay):
    """hair -> fur ramp, face skin -> cream, hand skin -> fur (paws). Done at v5 size, before the scale."""
    h = f.hero
    out = arr.copy()
    face = np.zeros(skin.shape, bool)
    s = f.s
    if s.get("neck") is not None and s.get("crown") is not None:
        face = skin & C.box(skin.shape, ax + s["crown"][0] - 15, 0, ax + s["crown"][0] + 16, ay + s["neck"][1] + 1)
    paws = skin & ~face
    sk = C.SKIN[h]
    for i, c in enumerate(sk):
        m = C.color_mask(arr, [c])
        out[face & m] = C.rgba(CREAM[0] if i == 0 else CREAM[1])
        out[paws & m] = C.rgba(FUR[1] if i == 0 else FUR[2])
    for c, idx in C.HAIR[h].items():
        m = hair & C.color_mask(arr, [c])
        out[m] = C.rgba(NOSE if idx == "ink" else FUR[idx])
    out[hair & C.color_mask(arr, C.DARKS[h])] = C.rgba(NOSE)
    out[hair & C.color_mask(arr, sk)] = C.rgba(FUR[2])
    return out


# ------------------------------------------------------------------------------------------- parts
EAR = [".##.", "####", "####", ".##."]


def ears(cv, f, arr, anchor):
    """ears only where they sit on fur (the head top); slid down up to 3 px to touch it, else skipped
    (the girl's kasa hides hers)."""
    d = f.dir
    girl_ears = []
    furm = C.color_mask(arr, FUR + [NOSE])
    ax, ay = anchor
    for key, side in (("ear_l", -1), ("ear_r", 1)):
        p = sc(f.s.get(key))
        if p is None:
            continue
        # sit the ear on the head top-side (the v5 ear socket is mid-head)
        x0 = int(round(p[0])) - (2 if side < 0 else 1)
        y0 = int(round(p[1])) - 3
        if f.hero == "girl" and f.dir not in ("s", "se"):
            continue
        if f.hero == "girl":
            # poke up through the kasa: bottom 2 rows sit on the first hat surface met from above
            op = arr[:, :, 3] > 0
            xs_ = [ax + x0 + c for c in range(4) if 0 <= ax + x0 + c < op.shape[1]]
            hit = None
            for Y in range(max(0, ay + y0 - 6), ay + y0 + 6):
                if sum(op[Y, X] for X in xs_) >= 3:
                    hit = Y
                    break
            if hit is None:
                continue
            y0 = hit - ay - 2
            if f.dir not in ("s", "se"):
                continue  # side/back views: the ears would land on the hat cone, not the brim
            girl_ears.append((x0, y0, side))
            continue
        for drop in range(0, 4):
            Y = ay + y0 + drop + 3
            xs_ = [ax + x0 + c for c in range(4)]
            if 0 <= Y < furm.shape[0] and sum(furm[Y, X] for X in xs_ if 0 <= X < furm.shape[1]) >= 2:
                break
        else:
            continue
        y0 += drop
        front = d in ("s", "se", "e") and not (d == "e" and side < 0) and not (d == "se" and side < 0)
        for r, row in enumerate(EAR):
            for c, ch in enumerate(row):
                if ch == "#":
                    col = FUR[1]
                    if front and 1 <= r <= 2 and 1 <= c <= 2:
                        col = EAR_IN
                    elif r == 0 or c == (0 if side < 0 else 3):
                        col = FUR[2] if r == 0 else FUR[1]
                    cv.px(x0 + c, y0 + r, col)
    return girl_ears


def draw_ear(cv, x0, y0, side, front):
    for r, row in enumerate(EAR):
        for c, ch in enumerate(row):
            if ch == "#":
                col = FUR[1]
                if front and 1 <= r <= 2 and 1 <= c <= 2:
                    col = EAR_IN
                elif r == 0:
                    col = FUR[2]
                cv.px(x0 + c, y0 + r, col)


def tail(cv, f):
    p = sc(f.s.get("tail") or f.s.get("hip"))
    if p is None:
        return
    d = f.dir
    side = {"s": 1, "se": -1, "e": -1, "ne": -1, "n": 1}[d]
    sway = 1 if (f.base_anim in ("idle", "walk", "run") and f.parity) else 0
    bx, by = p[0], p[1] - 1
    if d in ("s", "n"):
        bx += side * 7  # out from behind the legs so the tail reads in straight views
    if d in ("ne", "n"):
        by += 2  # hangs from the hip in front of the cape hem
    # comma: thick base going down/out, tip curling up and in
    pts = []
    for k in range(13):
        t = k / 12.0
        x = bx + side * (8.5 * t - 2.0 * t * t) + side * sway * t
        y = by + 5.5 * np.sin(np.pi * t * 0.9) - 6.0 * t * t
        r = 2.6 - 1.6 * t
        pts.append((x, y, r))
    for x, y, r in pts:
        cv.ell(x, y, int(round(r)), int(round(r)), TAIL[1])
    # underside shade and a highlight ridge
    for x, y, r in pts[:9]:
        cv.px(x, y + int(round(r)), TAIL[0])
    for x, y, r in pts[2:10]:
        cv.px(x - side * 0.0, y - int(round(r)) + 1, TAIL[2])


def fur_dome(arr, f, anchor):
    """boy: headband gone. Tails cut (cuts.cut_headband_tails); the band across the head (cape hexes, plate in
    trim/metal) recoloured to the fur ramp by brightness, so the crown reads as one fur dome."""
    if f.s.get("neck") is None or f.s.get("crown") is None:
        return
    g = cuts.shim(f, socks(f))
    ax, ay = anchor
    H, W = arr.shape[:2]
    hair = C.color_mask(arr, FUR)
    cuts.cut_headband_tails(arr, g, anchor, hair, INK, half=9)
    cx = int(ax + g.s["crown"][0])
    ny = int(ay + g.s["neck"][1])
    p = C.PARTS["boy"]
    band_hex = p["cape"] + p["trim"] + p.get("metal", [])
    zone = C.box((H, W), cx - 10, 0, cx + 11, ny - 1)
    m = C.color_mask(arr, band_hex) & zone
    if not m.any():
        return
    lum = arr[:, :, 0].astype(int) * 3 + arr[:, :, 1].astype(int) * 6 + arr[:, :, 2].astype(int)
    lv = lum[m]
    lo, hi = np.percentile(lv, 33), np.percentile(lv, 75)
    for y, x in zip(*np.nonzero(m)):
        v = lum[y, x]
        arr[y, x] = C.rgba(FUR[0] if v <= lo else (FUR[1] if v <= hi else FUR[2]))


def _weave(cv, cx, cy, rx, ry):
    """a round woven basket: light rim ring, alternating rows of light/mid weave, dark lower edge."""
    cv.ell(cx, cy, rx, ry, STRAW[1])
    for yy in range(-ry + 1, ry):
        for xx in range(-rx + 1, rx):
            if (xx / max(1.0, rx)) ** 2 + (yy / max(1.0, ry)) ** 2 > 0.75:
                continue
            if (yy + (xx // 2)) % 2 == 0:
                cv.px(cx + xx, cy + yy, STRAW[2])
    for xx in range(-rx + 1, rx):
        cv.px(cx + xx, cy + ry - 1, STRAW[0])
    for xx in range(-rx + 2, rx - 1):
        cv.px(cx + xx, cy - ry + 1, STRAW[2])


def gear(arr, f, anchor):
    """race gear: boy round basket pack on `back` (back views full, side half behind the shoulder, front a
    rim each side); girl net bag hanging from the `off` hand (front/side only)."""
    d = f.dir
    if f.hero == "boy":
        bk = sc(f.s.get("back")) if f.s.get("back") else None
        if bk is None:
            return
        cv = C.Canvas(arr.shape, anchor)
        bx, by = bk[0], bk[1] + 4
        if d == "e":
            bx -= 4
        elif d == "se":
            bx -= 2
        _weave(cv, bx, by, 5, 5)
        lay = C.outlined(cv.arr(), INK)
        if d in ("n", "ne"):
            C.over(arr, lay)
        else:
            C.under(arr, lay)
    else:
        if d not in ("s", "se", "e") or not f.s.get("off"):
            return
        o = sc(f.s["off"])
        cv = C.Canvas(arr.shape, anchor)
        bx, by = o[0], o[1] + 5
        cv.ell(bx, by, 3, 4, STRAW[1])
        for yy in range(-3, 4):
            for xx in range(-2, 3):
                if (xx + yy) % 2 == 0:
                    cv.px(bx + xx, by + yy, STRAW[0])
        cv.px(bx, by - 4, STRAW[2])
        cv.px(bx, by - 5, STRAW[2])
        C.over(arr, C.outlined(cv.arr(), INK))


def eyes(arr, f, anchor):
    """re-stamp the face: the scale merges the eyes into the bangs. Open the cream face 2 rows up under the
    fur fringe, then two 1x2 dark eyes on that row (one in e)."""
    if f.hero != "boy" or f.dir not in ("s", "se", "e") or f.s.get("neck") is None:
        return  # the girl's face survives the scale under her kasa; only the boy's bangs swallow it
    ax, ay = anchor
    cr, nk = sc(f.s["crown"]), sc(f.s["neck"])
    cm = C.color_mask(arr, CREAM) & C.box(arr.shape[:2], int(ax + cr[0] - 10), int(ay + cr[1]), int(ax + cr[0] + 11),
                                         int(ay + nk[1] + 1))
    if cm.sum() < 6:
        return
    ys, xs = np.nonzero(cm)
    top = ys.min()
    row = xs[ys <= top + 1]
    x0, x1 = row.min(), row.max()
    if f.dir == "s":
        x0, x1 = x0 + 1, x1 - 1
    elif f.dir == "se":
        x0 = x0 + 1
    else:
        x0 = max(x0, x1 - 3)
    for y in (top - 2, top - 1):
        for x in range(x0, x1 + 1):
            if arr[y, x, 3]:
                arr[y, x] = C.rgba(CREAM[1])
    cx = (x0 + x1) / 2.0
    eye_x = {"s": (cx - 2, cx + 2), "se": (cx - 1, cx + 2.5), "e": (x1 - 1,)}[f.dir]
    for ex in eye_x:
        X = int(round(ex))
        for y in (top - 2, top - 1):
            if x0 <= X <= x1:
                arr[y, X] = C.rgba(NOSE)


def nose(arr, f, anchor):
    e = sc(f.s.get("eye"))
    if e is None or f.dir not in ("s", "se", "e"):
        return
    ax, ay = anchor
    dx = {"s": 0, "se": 1.5, "e": 3.0}[f.dir]
    x, y = int(round(ax + e[0] + dx)), int(round(ay + e[1] + 1.5))
    if 0 <= y < arr.shape[0] and 0 <= x < arr.shape[1] and arr[y, x, 3]:
        arr[y, x] = C.rgba(NOSE)
        if f.dir == "s" and arr[y, x + 1, 3]:
            arr[y, x + 1] = C.rgba(NOSE)


# ------------------------------------------------------------------------------------------- frame
def frame(f):
    cell, anchor = CELLS[f.kind]
    ax, ay = anchor
    src = f.src
    sax, say = f.src_anchor
    skin, hair = C.body_masks(f, src, sax, say)
    src = fur_remap(f, src, skin, hair, sax, say)
    arr = downsample(src, f.src_anchor, cell, anchor)
    _BL[id(f)] = C.bottom_y(arr)  # the recolour never changes alpha: same as the scaled v5 silhouette
    if f.tumble:
        return arr, socks(f)
    if f.hero == "boy":
        fur_dome(arr, f, anchor)
    eyes(arr, f, anchor)
    nose(arr, f, anchor)
    back = C.Canvas(arr.shape, anchor)
    ge = ears(back, f, arr, anchor)
    lay = C.outlined(back.arr(), INK)
    C.under(arr, lay)
    if ge:
        fr = C.Canvas(arr.shape, anchor)
        for x0, y0, side in ge:
            draw_ear(fr, x0, y0, side, f.dir in ("s", "se", "e"))
        C.over(arr, C.outlined(fr.arr(), INK))
    gear(arr, f, anchor)
    tl = C.Canvas(arr.shape, anchor)
    tail(tl, f)
    tlay = C.outlined(tl.arr(), INK)
    if f.dir in ("ne", "n"):
        C.over(arr, tlay)
    else:
        C.under(arr, tlay)
    return arr, socks(f)


def socks(f):
    return {k: ipt(sc(v)) for k, v in f.s.items()}


def base_sockets(sbase, d):
    return {k: ipt(sc(v)) for k, v in sbase.items()}


_BL = {}


def baseline(f, want):
    """feet row = bottom of the scaled v5 silhouette (the scale moves the sole row)."""
    if want is None:
        return None
    cell, anchor = CELLS[f.kind]
    key = id(f)
    if key not in _BL:
        a = downsample(f.src, f.src_anchor, cell, anchor)
        _BL[key] = C.bottom_y(a)
    return _BL[key]
