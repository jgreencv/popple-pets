"""Yomayu (silk-moth folk): Hunfolk body unchanged; baked antennae, fur ruff, bell wing cloak, moth skin/hair.

Lantern silhouette: thin low feathery antennae (1 px stem, comb teeth on the outer side, tips curling outward,
never upright ears), a white ruff at the neck, a bell-shaped wing cloak behind the body (over the back below the
class cape in ne/n) with one amber eyespot per visible wing. Boy: broad flat antennae, straight hem, night-blue
wings. Girl: long curled antennae through the kasa, scalloped hem, lavender wings with a peach hem band.
"""
import numpy as np

import common as C
import cuts

RACE = "yomayu"
STATUS = "final"
TARGET_HEIGHT = 88
HEIGHT_PX = 44
CELLS = {"move": ((80, 112), (40, 111)), "action": ((128, 136), (64, 132))}

SKIN_R = ["#c9a9a0", "#ead2c0", "#f6efdc"]
HAIR_R = ["#9a86b8", "#cdbfe2", "#efe8f6"]
HAIR_INK = "#4b3d66"
WING = {"girl": ["#6a5a96", "#b8a2d8", "#dccdf0"], "boy": ["#2a3358", "#3e4a7a", "#7f8fc4"]}
PEACH = "#f3b79a"
EYE = "#ffc85a"
RUFF = ["#bdb6c8", "#f4f0ea"]
ANT = ["#8a6a3a", "#d9b070"]
INK = "#221624"  # v5 plum ink (already in both palettes)


def ramp_hexes(hero):
    return SKIN_R + HAIR_R + [HAIR_INK] + WING[hero] + [PEACH, EYE] + RUFF + ANT


# ------------------------------------------------------------------------------------------- antennae
# per hero/facing: list of (base dx, base dy from crown, side, length, kind). side +1 = toward +x.
# Bases sit on the head top; stems run out and up at ~35 deg; tips curl outward and down.
ANTENNAE = {
    "boy": {
        "s": [(-4, 3, -1, 9, "near"), (4, 3, 1, 9, "near")],
        "se": [(-3, 3, -1, 7, "far"), (6, 3, 1, 9, "near")],
        "e": [(-2, 3, -1, 10, "near"), (2, 2, 1, 4, "hint")],
        "ne": [(-6, 3, -1, 9, "near"), (3, 3, 1, 7, "far")],
        "n": [(-4, 3, -1, 9, "near"), (4, 3, 1, 9, "near")],
    },
    # girl: bases on the kasa cone (antenna slits) above the brim, long and curled; the side the hat tip
    # curls to gets a flatter stem so the two never cross
    "girl": {
        "s": [(-4, 1, -1, 12, "near", 0.7), (5, 3, 1, 12, "near", 0.35)],
        "se": [(-3, 1, -1, 10, "far", 0.7), (5, 3, 1, 12, "near", 0.35)],
        "e": [(-1, 2, -1, 12, "near", 0.45), (4, 1, 1, 5, "hint", 0.7)],
        "ne": [(-4, 2, -1, 12, "near", 0.45), (3, 1, 1, 10, "far", 0.7)],
        "n": [(-4, 2, -1, 12, "near", 0.45), (4, 1, 1, 12, "near", 0.7)],
    },
}


def antenna_pts(bx, by, side, L, curl_len, slope=0.7):
    pts = []
    for k in range(L + 1):
        pts.append((bx + side * k, by - int(round(k * slope))))
    ex, ey = pts[-1]
    curl = [(ex + side, ey - 1), (ex + 2 * side, ey - 1), (ex + 3 * side, ey), (ex + 3 * side, ey + 1)]
    if curl_len > 4:
        curl += [(ex + 2 * side, ey + 2)]
    return pts, curl


def draw_antennae(cv, f, hero):
    crown = f.s["crown"]
    if crown is None:
        return
    for spec in ANTENNAE[hero][f.dir]:
        dx, dy, side, L, kind = spec[:5]
        slope = spec[5] if len(spec) > 5 else 0.7
        bx, by = crown[0] + dx, crown[1] + dy
        if kind == "hint":
            pts, curl = antenna_pts(bx, by - 2, side, L, 4, slope)
            stem = pts[1:]
        else:
            if kind == "far":
                L = L - 1
            pts, curl = antenna_pts(bx, by, side, L, 6 if hero == "girl" else 4, slope)
            stem = pts + curl
        for (x, y) in stem:
            cv.px(x, y, ANT[0])
        # comb teeth: outer (upper) side only, every other stem pixel from the 3rd on
        teeth_len = 2 if hero == "boy" else 1
        for k, (x, y) in enumerate(pts):
            if k < 3 or k % 2 == 0 or kind == "hint":
                continue
            for t in range(1, teeth_len + 1):
                cv.px(x + side * (t - 1), y - t, ANT[1])


# ------------------------------------------------------------------------------------------- ruff
def draw_ruff(cv, f):
    nk = f.s["neck"]
    if nk is None:
        return
    nx, ny = nk
    d = f.dir
    if d in ("s", "n"):
        cx, hw = nx, 8
    elif d in ("se", "ne"):
        cx, hw = nx + (1 if d == "se" else -1), 8
    else:
        cx, hw = nx - 1, 6
    rows = 6
    back = d in ("ne", "n")
    for r in range(rows):
        y = ny - 1 + r
        w = hw + (1 if 1 <= r <= 3 else 0) - (1 if r == rows - 1 else 0)
        if not back and r == 0:
            # front: neck opening, only the sides show on the top row
            for x in list(range(cx - w, cx - w + 3)) + list(range(cx + w - 2, cx + w + 1)):
                cv.px(x, y, RUFF[1])
            continue
        for x in range(cx - w, cx + w + 1):
            col = RUFF[1]
            if r == rows - 1 or (r == rows - 2 and (x + y) % 3 == 0):
                col = RUFF[0]
            if r == rows - 1 and (x - cx) % 2 == 1:
                continue  # fluffy scalloped lower edge
            cv.px(x, y, col)
    if not back and d != "e":
        cv.px(cx, ny + 1, RUFF[0])  # throat shadow


# ------------------------------------------------------------------------------------------- wings
def bell(t):
    """wing half-width profile 0..1: slow start at the shoulders, full flare low, hem corners rounded in."""
    v = np.sin(min(t / 0.86, 1.0) * np.pi / 2) ** 1.25
    if t > 0.86:
        v -= ((t - 0.86) / 0.14) ** 2 * 0.12
    return v


def wing_layer(shape, anchor, f, hero):
    """bell wing cloak, filled and patterned; returns RGBA layer (no outline)."""
    s = f.s
    shl, shr, hip = s["sh_l"], s["sh_r"], s["hip"]
    if shl is None or shr is None or hip is None:
        return None
    d = f.dir
    back = d in ("ne", "n")
    rw = WING[hero]
    ax, ay = anchor
    y0 = int(min(shl[1], shr[1])) + 3
    sb = C.bottom_y(f.src) - f.src_anchor[1]
    y1 = min(int(hip[1]) + (25 if back else 30), sb - (9 if back else 4), -5)
    flap = f.parity if f.base_anim in ("walk", "run", "idle") else 0
    cx_top = (shl[0] + shr[0]) / 2.0
    cx_bot = hip[0]
    hw_top = max(9, (shr[0] - shl[0]) / 2.0 - 2)
    hw_bot = 25 + flap
    if hero == "girl":
        hw_top += 2
        hw_bot += 3
    lob = {"s": (1.0, 1.0), "n": (1.0, 1.0), "se": (1.05, 0.7), "ne": (0.7, 1.05), "e": (1.0, 0.0)}[d]
    if d == "e":
        bk = s["back"]
        cx_top = cx_bot = bk[0] + 4
        hw_top, hw_bot = 4, 18 + flap
    n = int(y1 - y0)
    lay = np.zeros(shape + (4,), np.uint8)
    rows = []
    for k in range(n + 1):
        t = k / float(n)
        y = ay + y0 + k
        cx = ax + cx_top + (cx_bot - cx_top) * t
        hw = hw_top + (hw_bot - hw_top) * bell(t)
        xl = int(round(cx - hw * lob[0]))
        xr = int(round(cx + max(2, hw * lob[1])))
        rows.append((k, t, y, cx, hw, xl, xr))
        for x in range(max(0, xl), min(shape[1], xr + 1)):
            side = lob[0] if x < cx else lob[1]
            u = abs(x - cx) / max(1.0, hw * max(side, 0.3))
            col = rw[1]
            if back and abs(x - cx) < 0.75:
                col = rw[0]  # seam where the folded wings meet
            elif back and abs(x - cx) < 2.5 and k % 2:
                col = rw[0]
            elif not back and u < 0.4:
                col = rw[0]
            elif t < 0.18:
                col = rw[0] if (x + k) % 2 else rw[1]  # shoulder shade
            elif 0.70 <= u < 0.80:
                col = rw[0] if k % 2 == 0 else rw[1]  # submarginal line
            elif u >= 0.93 or x in (xl, xr):
                col = rw[2]
            lay[y, x] = C.rgba(col)
    # hem band
    hb = ay + y1
    hem_col = PEACH if hero == "girl" else rw[2]
    m = lay[:, :, 3] > 0
    for y in (hb - 1, hb):
        lay[y][m[y]] = C.rgba(hem_col)
    if hero == "girl":
        lay[hb - 2][m[hb - 2]] = C.rgba(rw[2])
        for x in np.nonzero(m[hb])[0]:
            if (x - int(ax + cx_bot)) % 4 == 2:
                lay[hb][x] = 0  # scalloped hem
    else:
        lay[hb - 2][m[hb - 2]] = C.rgba(rw[0])
    # eyespots: dark ring, amber disc, dark pupil, light catch
    te = 0.64
    _, _, _, cxe, hwe, _, _ = rows[int(round(n * te))]
    ye = ay + y0 + int(round(n * te))
    m = lay[:, :, 3] > 0
    for sgn, lw in ((-1, lob[0]), (1, lob[1])):
        if lw < 0.6:
            continue
        if back:
            ex = int(round(cxe + sgn * hwe * lw * 0.52))
        else:
            ex = int(round(cxe + sgn * (hwe * lw - 3.5)))
        for dy in range(-3, 4):
            for dx in range(-3, 4):
                r2 = dx * dx + dy * dy
                if r2 > 10 or not m[ye + dy, ex + dx]:
                    continue
                lay[ye + dy, ex + dx] = C.rgba(rw[0] if r2 > 5 else EYE)
        lay[ye, ex] = C.rgba(rw[0])
        lay[ye - 1, ex - sgn] = C.rgba(rw[2])
    return lay


# ------------------------------------------------------------------------------------------- frame
def frame(f):
    cell, anchor = CELLS[f.kind]
    arr = f.placed(cell, anchor)
    ax, ay = anchor
    skin, hair = C.body_masks(f, arr, ax, ay)
    arr = C.remap_body(f, arr, skin, hair, SKIN_R, HAIR_R, HAIR_INK)
    if f.tumble:
        return arr, socks(f)
    shape = arr.shape[:2]
    # costume cut (lantern): boy headband tails off + ankle under-robe; girl brim -3 px a side, robe hem down to
    # 4 px above the ground with a small bell flare; both capelets (the wing covers the back below back+6)
    sb = C.bottom_y(f.src) - f.src_anchor[1]  # feet px of the lowest v5 pixel (airborne frames: above -1)
    if f.hero == "boy":
        if cuts.on(RACE, "boy", "tails"):
            cuts.cut_headband_tails(arr, f, anchor, hair, INK)
        if cuts.on(RACE, "boy", "robe"):  # off: a flat rectangle hiding the legs (slice 2 review)
            cuts.legs_robe(arr, f, anchor, skin, sb - 4, stripe=True, ink=INK)
    else:
        if cuts.on(RACE, "girl", "brim"):
            cuts.narrow_brim(arr, f, anchor, hair, skin, 3)
        # robe hem: a new robe panel (cape hexes, trim-hex hem) from the hip down to 4 px above the ground,
        # flaring wider than the hips; staff, hands and sash stay on top
        g = C.PARTS["girl"]
        if cuts.on(RACE, "girl", "robe"):  # off: a flat rectangle hiding the legs (slice 2 review)
          cuts.robe_panel(arr, f, anchor, skin, sb - 4, g["cape"][1:], g["trim"][1:], ink=INK, top_inset=1,
                        top_feet_y=f.s["hip"][1] + 4, only_over=g["cape"] + g["legs"] + g["trim"] + C.SKIN["girl"])
    body = arr[:, :, 3] > 0
    # wing cloak
    wl = wing_layer(shape, anchor, f, f.hero)
    if wl is not None:
        wl = C.outlined(wl, INK)
        if f.dir in ("s", "se", "e"):
            C.under(arr, wl)
        elif f.hero == "girl":
            # capelet: the wing covers the long robe below back+6; hair, hands and the staff stay on top
            C.under(arr, wl)
            cover = C.box(shape, int(ax + f.s["hip_l"][0]) - 2, int(ay + f.s["back"][1]) + 7,
                          int(ax + f.s["hip_r"][0]) + 3, shape[0])
            cover &= ~(hair | skin)
            C.over(arr, wl, cover)
        else:
            # back views: lobes behind the silhouette, and over the back only below the class cape hem and
            # inside the hips (arms, staff and sword outside stay on top)
            C.under(arr, wl)
            cape = C.color_mask(arr, C.PARTS[f.hero]["cape"] + C.PARTS[f.hero].get("trim", []))
            cape &= C.box(shape, 0, 0, shape[1], ay + int(f.s["hip"][1]) + 4)
            comps = C.components(C.dilate(cape, 1) & body)
            cape = (comps[0] & cape) if comps else cape
            hem = np.full(shape[1], -1)
            for x in range(shape[1]):
                ys = np.nonzero(cape[:, x])[0]
                if len(ys):
                    hem[x] = ys[-1]
            xs = np.nonzero(hem >= 0)[0]
            x0 = int(ax + f.s["hip_l"][0]) + 3
            x1 = int(ax + f.s["hip_r"][0]) - 3
            cover = np.zeros(shape, bool)
            if len(xs):
                for x in range(max(0, x0), min(shape[1], x1 + 1)):
                    near = xs[np.argmin(np.abs(xs - x))]
                    win = [hem[xs[np.argmin(np.abs(xs - q))]] for q in range(x - 3, x + 4)]
                    hy = int(np.median(win))
                    # the class cape is painted in more than the clothing hexes on some rows: never start
                    # the wing panel above the cape's usual depth below the neck
                    hy = max(hy, ay + int(f.s["neck"][1]) + (16 if f.hero == "boy" else 20))
                    cover[hy + 1:, x] = True
            cover &= ~(hair | C.erode(C.dilate(cape, 1), 1))
            C.over(arr, wl, cover)
    # ruff
    cv = C.Canvas(shape, anchor)
    draw_ruff(cv, f)
    rl = C.outlined(cv.arr(), INK)
    if f.dir in ("ne", "n") and f.hero == "girl":
        # long hair falls over the ruff from behind
        keep = arr.copy()
        C.over(arr, rl)
        arr[hair] = keep[hair]
    else:
        C.over(arr, rl)
    # antennae on top
    cv = C.Canvas(shape, anchor)
    draw_antennae(cv, f, f.hero)
    C.over(arr, cv.arr())
    return arr, socks(f)


def socks(f):
    """Yomayu keeps the v5 body: sockets are unchanged in feet px."""
    return {k: (None if v is None else [v[0], v[1]]) for k, v in f.s.items()}


def base_sockets(sbase, d):
    return {k: (None if v is None else [v[0], v[1]]) for k, v in sbase.items()}
