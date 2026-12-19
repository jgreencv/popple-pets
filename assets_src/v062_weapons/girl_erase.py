"""Erase the girl's baked lantern staff from a v5 frame (locomotion, hurt) by line detection.

1. candidate pixels = staff wood hexes; a brute-force line search (+-35 deg off vertical) finds the straight
   shaft as the band with the most rows holding wood pixels;
2. the shaft extent is the longest run of such rows (gaps <= 7 for the hand);
3. the band (+-2 px) is cleared where it sits outside the body and repainted from the neighbours (along the
   band normal) where body pixels are on both sides;
4. the hook + lantern = pixels of the wood / lantern / ink sets connected to the shaft top, inside a disc,
   on the hook side; cleared.
Then silhouette edges touching cleared pixels are re-inked.
"""
import math

import numpy as np

import wcommon as W
from wcommon import C

WOOD = ["#562d24", "#874e36", "#36221d", "#b0573a", "#c97f50", "#725e4d", "#a9835b"]
LANTERN = ["#f6dd9f", "#f5c859", "#e36862", "#e67a8d", "#f5e3ce", "#ecb57e", "#e59434", "#e9a35e", "#eea7b0",
           "#d56c35", "#97463b", "#733537", "#4e2632"]
INKS = ["#10090b", "#221624", "#2b1929"]
# x range (feet px) of the shaft at 45 px above the feet, per facing
XRANGE = {"s": (-30, -8), "se": (-30, -8), "e": (4, 30), "ne": (6, 30), "n": (6, 30)}
HOOK_SIDE = {"s": -1, "se": -1, "e": 1, "ne": 1, "n": 1}


def _thin_wood(a):
    al = a[:, :, 3] > 0
    wood = C.color_mask(a, WOOD)
    tr = ~al
    near_t = np.zeros_like(al)
    for k in range(1, 4):
        near_t[:, k:] |= tr[:, :-k]
        near_t[:, :-k] |= tr[:, k:]
    return wood & near_t


def find_shaft(a, d, anchor, hand, part, oxr=12):
    """best line x = hx + t (y - hy) near the staff hand, for the part above (part=-1) or below (+1) the hand.
    returns (score, deg, x_at_hand, hy, y_end)."""
    tw = _thin_wood(a) if part < 0 else C.color_mask(a, WOOD)
    H, Wd = tw.shape
    hx, hy = hand
    best = None
    for deg in np.arange(-30, 30.1, 1.5):
        t = math.tan(math.radians(deg))
        for ox in range(-oxr, oxr + 1):
            xs = np.round(hx + ox + t * (np.arange(H) - hy)).astype(int)
            rows = np.zeros(H, bool)
            ok = (xs >= 1) & (xs < Wd - 1)
            yy = np.arange(H)[ok]
            xx = xs[ok]
            rows[yy] = tw[yy, xx] | tw[yy, xx - 1] | tw[yy, xx + 1]
            rows[max(0, hy - 4):hy + 5] = False
            y, gap, last = hy, 0, hy
            while 0 <= y + part < H and gap <= 9:
                y += part
                if rows[y]:
                    last, gap = y, 0
                else:
                    gap += 1
            lo, hi = min(hy, last), max(hy, last)
            score = int(rows[lo:hi + 1].sum()) - 0.15 * abs(ox)
            if best is None or score > best[0]:
                best = (score, deg, hx + ox, hy, last)
    return best


def find_line(a, hand, oxr=12):
    """the staff is straight: best single line through the staff hand, scored on wood rows above + below."""
    wm = C.color_mask(a, WOOD)
    H, Wd = wm.shape
    hx, hy = hand
    best = None
    for deg in np.arange(-32, 32.1, 1.5):
        t = math.tan(math.radians(deg))
        for ox in range(-oxr, oxr + 1):
            xs = np.round(hx + ox + t * (np.arange(H) - hy)).astype(int)
            rows = np.zeros(H, bool)
            ok = (xs >= 1) & (xs < Wd - 1)
            yy = np.arange(H)[ok]
            xx = xs[ok]
            rows[yy] = wm[yy, xx] & (wm[yy, xx - 1] | wm[yy, xx + 1])
            rows[max(0, hy - 4):hy + 5] = False
            ends = []
            for part in (-1, 1):
                y, gap, last = hy, 0, hy
                while 0 <= y + part < H and gap <= 9:
                    y += part
                    if rows[y]:
                        last, gap = y, 0
                    else:
                        gap += 1
                ends.append(last)
            score = int(rows[ends[0]:ends[1] + 1].sum()) - 0.2 * abs(ox)
            if best is None or score > best[0]:
                best = (score, deg, hx + ox, hy, ends[0], ends[1])
    return best


# hand-placed clear boxes (src cell px, inclusive) for frames the line search cannot read
MANUAL_CLEAR = {
    ("action", "hurt_n", 1): [(76, 0, 111, 45)],
    ("action", "hurt_n", 2): [(73, 0, 111, 56), (75, 57, 85, 110)],
}


def manual_clear(a, boxes, ink="#10090b"):
    clear = np.zeros(a.shape[:2], bool)
    for x0, y0, x1, y1 in boxes:
        clear[y0:y1 + 1, x0:x1 + 1] = True
    clear &= a[:, :, 3] > 0
    out = a.copy()
    out[clear] = 0
    al = out[:, :, 3] > 0
    edge = al & C.dilate(clear, 1) & ~C.color_mask(out, INKS)
    out[edge] = W.rgba(ink)
    return out


def erase_staff(a, d, anchor, hand, ink="#10090b", info=False):
    """hand: staff hand (cell px). Clears shaft, hook and lantern outside the body; parts over the body stay."""
    ln = find_line(a, hand)
    up = find_shaft(a, d, anchor, hand, -1)
    dn = find_shaft(a, d, anchor, hand, 1)
    if ln and (ln[0] >= 30 or (ln[0] >= 14 and (up is None or up[0] < 10))):
        up = (max(10, ln[0]), ln[1], ln[2], ln[3], ln[4])
        dn = (ln[0], ln[1], ln[2], ln[3], ln[5])
    if (up is None or up[0] < 10) and dn and dn[0] >= 18:
        # short / lantern-covered top: extend the lower shaft line upward and measure the top there
        _, degd0, hxd0, hy0, _ = dn
        t0 = math.tan(math.radians(degd0))
        allw = C.color_mask(a, WOOD + LANTERN)
        Hh, Ww = allw.shape
        y, gap, last = hy0, 0, hy0
        while y > 0 and gap <= 9:
            y -= 1
            x = int(round(hxd0 + t0 * (y - hy0)))
            if 1 <= x < Ww - 1 and allw[y, x - 1:x + 2].any():
                last, gap = y, 0
            else:
                gap += 1
        up = (10, degd0, hxd0, hy0, last)
    if up is None or up[0] < 10:
        return (a, None) if info else a
    H, Wd = a.shape[:2]
    _, degu, hxu, hy, yt = up
    _, degd, hxd, _, yb = dn if dn and dn[0] >= 6 else (0, degu, hxu, hy, hy)
    # extend both ends along the line while staff-coloured pixels continue (small gaps allowed)
    sm = C.color_mask(a, WOOD + INKS + LANTERN)
    for part in (-1, 1):
        tt, hh = (math.tan(math.radians(degu)), hxu) if part < 0 else (math.tan(math.radians(degd)), hxd)
        y, gap, last = (yt if part < 0 else yb), 0, (yt if part < 0 else yb)
        while 0 <= y + part < H and gap <= 3:
            y += part
            x = int(round(hh + tt * (y - hy)))
            if 1 <= x < Wd - 1 and sm[y, x - 1:x + 2].any():
                last, gap = y, 0
            else:
                gap += 1
        if part < 0:
            yt = last
        else:
            yb = last
    tu, td = math.tan(math.radians(degu)), math.tan(math.radians(degd))
    t, hx = tu, hxu
    best = (up, dn)
    al = a[:, :, 3] > 0
    staffish = C.color_mask(a, WOOD + INKS)
    band = np.zeros((H, Wd), bool)
    for y in range(max(0, yt - 1), min(H, yb + 2)):
        if abs(y - hy) <= 1:
            continue
        xc = (hxu + tu * (y - hy)) if y < hy else (hxd + td * (y - hy))
        for x in range(int(math.floor(xc - 3)), int(math.ceil(xc + 3)) + 1):
            if 0 <= x < Wd and abs(x - xc) <= 2.6:
                band[y, x] = True
    band &= al & staffish
    body = al & ~band
    clear = np.zeros_like(band)
    fill = np.zeros_like(band)
    for y, x in zip(*np.nonzero(band)):
        l = body[y, max(0, x - 4):x].any()
        r = body[y, x + 1:x + 5].any()
        if not (l and r):
            clear[y, x] = True
        else:
            fill[y, x] = True
    # hook + lantern above the shaft top
    xt = hx + t * (yt - hy)
    hs = HOOK_SIDE[d]
    yy, xx = np.mgrid[0:H, 0:Wd]
    disc = (xx - xt) ** 2 + (yy - yt - 4) ** 2 <= 18 ** 2
    sidem = (xx - xt) * hs >= -7
    orn_set = C.color_mask(a, WOOD + LANTERN + INKS)
    allowed = orn_set & disc & sidem & (yy <= yt + 24)
    seed = band & (yy <= yt + 10)
    orn = C.flood(seed, allowed | seed, diag=False)
    clear |= orn
    out = W.erase(a, clear, fill & ~clear, ink=ink)
    out = W.reink_orphans(out)
    # staff zone: everything the shaft, hook and lantern could have touched
    zone = C.dilate(band | orn | (disc & sidem), 3)
    al2 = out[:, :, 3] > 0
    comps = C.components(al2)
    for comp in comps[1:]:
        if (comp & zone).any():
            out[comp] = 0
    # prune dangling 1-2 px wide strokes (hook tips, shaft stubs) inside the zone
    for _ in range(8):
        al2 = out[:, :, 3] > 0
        nb = C.nbcount(al2)
        tip = al2 & zone & (nb <= 1)
        # thin: no 2x2 block contains the pixel
        blk = np.zeros_like(al2)
        q = al2[:-1, :-1] & al2[1:, :-1] & al2[:-1, 1:] & al2[1:, 1:]
        blk[:-1, :-1] |= q
        blk[1:, :-1] |= q
        blk[:-1, 1:] |= q
        blk[1:, 1:] |= q
        thin = al2 & zone & ~blk
        kill = tip | (thin & (nb <= 2))
        if not kill.any():
            break
        out[kill] = 0
    al2 = out[:, :, 3] > 0
    edge = al2 & C.dilate(~al2) & zone & ~C.color_mask(out, INKS)
    out[edge] = W.rgba(ink)
    al2 = out[:, :, 3] > 0
    near = C.dilate(clear, 2)
    for comp in C.components(al2 & near):
        if comp.sum() <= 6 and not (C.dilate(comp) & al2 & ~comp & ~near).any():
            out[comp] = 0
    if info:
        return out, best
    return out
