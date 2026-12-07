"""Per-race costume cuts (PLAN-races-2 section 1), shared helpers.

Method limits: garments are found by hex mask (the hero's cape / sash / legs / trim hexes) inside the race
frame and rebuilt from the (mapped) sockets. Edits ADD cloth or TRIM the outer silhouette; cloth that covers
the body is never deleted deeper than 3 px - a new piece covers it instead. Class-swappable cloth is drawn
ONLY with that hero's v5 cape / sash / legs / trim hexes (so class swaps, kits and tiers keep working); race
pieces use race ramps. Hats, sword and staff are reshaped, never removed. All coordinates are cell px unless a
name says feet px.
"""
import numpy as np

import common as C

PROTECT = []  # weapon colours (build_sets.py weapon sets): never part of a cut tail or a swept speck


def P(hero, part):
    return C.PARTS[hero][part]


def runs(row_mask):
    xs = np.nonzero(row_mask)[0]
    out = []
    if not len(xs):
        return out
    a = xs[0]
    for i in range(1, len(xs) + 1):
        if i == len(xs) or xs[i] != xs[i - 1] + 1:
            out.append((a, xs[i - 1]))
            if i < len(xs):
                a = xs[i]
    return out


def drop_orphan_ink(arr, region, hero, passes=2):
    """dark outline pixels left without any non-dark opaque 4-neighbour (inside region) are removed."""
    darks = C.color_mask(arr, C.DARKS[hero])
    for _ in range(passes):
        op = arr[:, :, 3] > 0
        solid = op & ~darks
        nb = np.zeros_like(op)
        nb[1:] |= solid[:-1]
        nb[:-1] |= solid[1:]
        nb[:, 1:] |= solid[:, :-1]
        nb[:, :-1] |= solid[:, 1:]
        kill = darks & op & ~nb & region
        arr[kill] = 0
        darks &= ~kill


def reink_edge(arr, region, ink):
    """1 px outline on the silhouette edge inside region (opaque pixels with a transparent 4-neighbour)."""
    op = arr[:, :, 3] > 0
    edge = op & ~C.erode(op, 1) & region
    lum = arr[:, :, :3].astype(int).sum(axis=2)
    arr[edge & (lum > 200)] = C.rgba(ink)


# ------------------------------------------------------------------------------------------- headband
def cut_headband_tails(arr, f, anchor, hair, ink, half=13, shallow=False):
    """boy: the flying headband tails go; the band across the head stays. Tails = everything opaque above the
    neck (+2) outside the skull span (crown x +- half) that connects to a cape-hex pixel there; then loose
    specks left in the head zone are swept."""
    if f.hero != "boy" or f.s.get("neck") is None or f.s.get("crown") is None:
        return
    ax, ay = anchor
    ny = int(ay + f.s["neck"][1])
    cx = int(ax + f.s["crown"][0])
    H, W = arr.shape[:2]
    op = arr[:, :, 3] > 0
    zone = C.box((H, W), 0, 0, W, ny + 3)
    deep = C.box((H, W), 0, 0, W, ny + 11)
    outside = np.ones((H, W), bool)
    outside[:, max(0, cx - half):cx + half + 1] = False
    seeds = C.color_mask(arr, P("boy", "cape")) & op & zone & outside
    if not seeds.any():
        return
    kill = np.zeros((H, W), bool)
    seeds &= ~hair
    if shallow:  # only cloth + its ink above the neck: the tails touch a shoulder piece drawn later
        reach = op & zone & outside & ~hair & C.color_mask(arr, P("boy", "cape") + C.DARKS["boy"])
    else:
        reach = op & deep & outside & ~hair
    prot = C.color_mask(arr, PROTECT) if PROTECT else np.zeros((H, W), bool)
    reach &= ~prot
    for c in C.components(C.flood(seeds, reach, diag=True)):
        if not shallow and c[ny + 10].any():
            continue  # it carries on down past the shoulders: the cape fluttering up, not a tail
        kill |= c if not shallow else (c & zone)
    arr[kill] = 0
    drop_orphan_ink(arr, C.dilate(kill, 2, diag=True), "boy")
    # sweep specks: small pieces in the head zone no longer joined to the body
    op = arr[:, :, 3] > 0
    comps = C.components(op)
    for c in comps[1:]:
        if c.sum() < 30 and (c & C.box((H, W), 0, 0, W, ny + 8)).any() and (c & prot).sum() < 3:
            arr[c] = 0
    reink_edge(arr, C.dilate(kill, 1, diag=True), ink)


# ------------------------------------------------------------------------------------------- cape
def trim_cape_flaps(arr, f, anchor, below_feet_y):
    """cape pixels below below_feet_y that stick out past the shoulders (side flaps behind the body)."""
    ax, ay = anchor
    s = f.s
    H, W = arr.shape[:2]
    cape = C.color_mask(arr, P(f.hero, "cape") + P(f.hero, "trim"))
    x0 = int(ax + min(s["sh_l"][0], s["hip_l"][0]))
    x1 = int(ax + max(s["sh_r"][0], s["hip_r"][0]))
    out = np.ones((H, W), bool)
    out[:, max(0, x0):x1 + 1] = False
    zone = C.box((H, W), 0, int(ay + below_feet_y), W, H)
    kill = cape & out & zone
    arr[kill] = 0
    drop_orphan_ink(arr, C.dilate(kill, 2, diag=True), f.hero)


# ------------------------------------------------------------------------------------------- robes
def protect_mask(arr, hero, extra=()):
    """pixels a new cloth piece must not paint over: skin-ish (hands), metal (sword), sash, trim, cape."""
    keys = ["sash", "trim", "cape"] + list(extra)
    if "metal" in C.PARTS[hero]:
        keys.append("metal")
    m = C.color_mask(arr, sum((P(hero, k) for k in keys), []))
    return m


# cut switches: CUTS[race][hero][name] -> on/off, so a dropped cut can be revisited without code changes
CUTS = {
    "yomayu": {"boy": {"tails": True, "robe": False}, "girl": {"brim": True, "robe": False}},
    "iwabe": {"boy": {"tails": True, "hakama": False}, "girl": {"brim": True, "hakama": False}},
}


def on(race, hero, name):
    return CUTS.get(race, {}).get(hero, {}).get(name, True)


def robe_panel(arr, f, anchor, skin, bottom_feet_y, ramp, hem, stripe=None, ink="#221624", top_inset=3,
               top_feet_y=None, only_over=None, hem_pad=None, split=False, protect=None, hakama=False):
    """a new robe panel from the hip (or top_feet_y) to bottom_feet_y: narrow at the top (hips inset by
    top_inset), as wide as the legs/stride at the bottom; ramp = 3-4 cloth hexes dark -> light (folds in the
    darkest, lit left edge), hem = 2 hexes for a 2-row hem band; stripe = 2 hexes for a centre stripe (front
    facings). Never paints hands, sash, trim, sword or cape (or, with only_over, anything but those hexes /
    transparent / outline)."""
    hero = f.hero
    ax, ay = anchor
    s = f.s
    H, W = arr.shape[:2]
    top = int(ay + (s["hip"][1] if top_feet_y is None else top_feet_y)) + 1
    bot = int(ay + bottom_feet_y)
    if bot - top < 6:
        return
    op = arr[:, :, 3] > 0
    band = op[bot - 8:bot + 1]
    cols = np.nonzero(band.any(axis=0))[0]
    if not len(cols):
        return
    lx0, lx1 = ax + s["hip_l"][0] + top_inset, ax + s["hip_r"][0] - top_inset
    if hem_pad is None:
        bx0 = max(ax + s["hip_l"][0] - 3, cols.min() + 1)
        bx1 = min(ax + s["hip_r"][0] + 3, cols.max() - 1)
    else:  # hakama: the hem flares hem_pad px past the legs' own extent
        bx0 = max(1, cols.min() - hem_pad)
        bx1 = min(W - 2, cols.max() + hem_pad)
    if only_over is not None:
        ok = ~op | C.color_mask(arr, only_over + C.DARKS[hero])
        keep = ~ok | skin
    else:
        keep = protect_mask(arr, hero) | skin
    if protect is not None:
        keep = keep | protect
    lay = np.zeros_like(arr)
    n = bot - top
    front = f.dir in ("s", "se")
    front_or_back = f.dir in ("s", "n", "se", "ne")
    dk, mid, lt = ramp[0], ramp[len(ramp) // 2], ramp[-1]
    belt = (ax + s["hip_l"][0], ax + s["hip_r"][0])
    for i in range(n + 1):
        y = top + i
        t = (i / float(n)) ** 0.8
        xa = int(round(lx0 + (bx0 - lx0) * t))
        xb = int(round(lx1 + (bx1 - lx1) * t))
        if hakama and i < 3:  # waist: the top rows taper in to the belt width
            k = (3 - i) / 3.0
            xa = int(round(xa + (max(xa, belt[0]) - xa) * k))
            xb = int(round(xb - (xb - min(xb, belt[1])) * k))
        if hakama and i >= n - 1:  # hem: a 1 px inward step at both outer corners
            xa, xb = xa + 1, xb - 1
        cx = (xa + xb) / 2.0
        for x in range(xa, xb + 1):
            u = (x - xa) / max(1.0, xb - xa)
            col = mid
            if u < 0.15:
                col = lt
            elif u > 0.85:
                col = dk
            elif i > 2:
                # folds fan out from the waist: a dark line with a lit pixel beside it
                k = (x - cx) / max(1.0, (xb - xa) / 2.0)
                for fk in (-0.55, 0.0, 0.55):
                    fx = cx + fk * (xb - xa) / 2.0
                    if abs(x - round(fx)) < 0.5:
                        col = dk
                    elif abs(x - round(fx) - 1) < 0.5:
                        col = lt
            if stripe and front and abs(x - cx) <= 1.0:
                col = stripe[0] if x <= cx else stripe[1]
            sw = 0.6 + (1.0 * (i - n * 0.55) / max(1.0, n * 0.45) if hakama else 0.0)  # split widens 2 px
            if split and front_or_back and i > n * 0.55 and abs(x - cx) < sw:
                col = ink  # divided hakama: the leg split shows in the lower part
            elif split and front_or_back and i > n * 0.55 and abs(x - cx - sw - 0.4) < 0.6:
                col = dk
            if i >= n - 1:
                col = hem[0] if i == n else hem[-1]
            lay[y, x] = C.rgba(col)
    lay = C.outlined(lay, ink)
    m = (lay[:, :, 3] > 0) & ~keep
    arr[m] = lay[m]


def legs_robe(arr, f, anchor, skin, bottom_feet_y=-4, stripe=True, ink="#221624"):
    """boy under-robe of legs hexes (see robe_panel), trim stripe down the front."""
    lg = P(f.hero, "legs")
    robe_panel(arr, f, anchor, skin, bottom_feet_y, lg, [lg[0], lg[1]],
               stripe=P(f.hero, "trim") if stripe else None, ink=ink)


def extend_skirt(arr, f, anchor, to_feet_y, cloth_hexes, flare=0):
    """lengthen a skirt/robe down to to_feet_y: per column the hem rows (lowest 3 cloth rows + ink) move down
    and the row above them is repeated in the gap; the hem trim stays at the bottom. flare: extra px per side
    added over the extension (edge columns repeated outward)."""
    ax, ay = anchor
    s = f.s
    H, W = arr.shape[:2]
    cloth = C.color_mask(arr, cloth_hexes)
    hip = int(ay + s["hip"][1])
    target = int(ay + to_feet_y)
    zone = C.box((H, W), 0, hip + 4, W, H)
    cl = cloth & zone
    if not cl.any():
        return
    src = arr.copy()
    xs = np.nonzero(cl.any(axis=0))[0]
    xl, xr = xs.min(), xs.max()
    hems = {}
    for x in range(xl, xr + 1):
        ys = np.nonzero(cl[:, x])[0]
        if not len(ys):
            continue
        yb = ys.max()
        # include the outline pixel under the cloth
        if yb + 1 < H and src[yb + 1, x, 3] and not cloth[yb + 1, x]:
            yb_ink = yb + 1
        else:
            yb_ink = yb
        hems[x] = (yb, yb_ink)
    if not hems:
        return
    base = int(np.median([v[0] for v in hems.values()]))
    shift = target - base
    if shift <= 0:
        return
    for x, (yb, yb_ink) in hems.items():
        if yb < base - 6:
            continue  # a raised flap: leave it
        seg = src[max(0, yb - 2):yb_ink + 1, x].copy()
        fill = src[max(0, yb - 3), x].copy()
        if not fill[3]:
            continue
        sh = min(shift, target - (yb - 2) - 2) if yb > base else shift  # deeper columns stop at the target
        if sh <= 0:
            continue
        for y in range(yb - 2, min(H - 1, yb - 2 + sh)):
            arr[y, x] = fill
        y0 = yb - 2 + sh
        n = max(0, min(len(seg), H - 1 - y0))
        arr[y0:y0 + n, x] = seg[:n]
    if flare > 0:
        y_top = base - 2
        for k in range(1, flare + 1):
            for y in range(y_top + shift // 2, min(H - 1, base + shift + 2)):
                t = (y - (y_top + shift // 2)) / max(1.0, (base + shift + 2) - (y_top + shift // 2))
                if t * flare < k - 0.5:
                    continue
                row = arr[y]
                op = row[:, 3] > 0
                rr = runs(op)
                if not rr:
                    continue
                a, b = rr[0][0], rr[-1][1]
                if a - 1 >= 0 and cloth[min(H - 1, y), a + 1] or True:
                    if a - 1 >= 0:
                        arr[y, a - 1] = arr[y, a]
                        arr[y, a] = arr[y, a + 1]
                    if b + 1 < W:
                        arr[y, b + 1] = arr[y, b]
                        arr[y, b] = arr[y, b - 1]


# ------------------------------------------------------------------------------------------- hats
def hat_mask(arr, f, anchor, hair, skin):
    """the girl's kasa: straw (trim hexes) + its ink, above the eye row, outside hair/skin."""
    ax, ay = anchor
    s = f.s
    H, W = arr.shape[:2]
    ey = s.get("eye") or s.get("neck")
    lim = int(ay + ey[1]) - (2 if s.get("eye") else 6)
    straw = C.color_mask(arr, P(f.hero, "trim")) & C.box((H, W), 0, 0, W, lim) & ~hair & ~skin
    if not straw.any():
        return straw, lim
    comps = C.components(straw)
    hat = comps[0]
    for c in comps[1:]:
        if (C.dilate(hat, 2) & c).any():
            hat |= c
    region = C.dilate(hat, 1, diag=True)
    darks = C.color_mask(arr, C.DARKS[f.hero])
    return hat | (region & darks), lim


def narrow_brim(arr, f, anchor, hair, skin, k):
    """brim k px narrower per side: on hat rows wider than the head, the run's edge pixels move k px in."""
    hat, lim = hat_mask(arr, f, anchor, hair, skin)
    if not hat.any():
        return
    head = hair | skin
    hx = np.nonzero(head.any(axis=0))[0]
    if not len(hx):
        return
    hw = hx.max() - hx.min() + 1
    for y in np.nonzero(hat.any(axis=1))[0]:
        rr = runs(arr[y, :, 3] > 0)
        for a, b in rr:
            if not hat[y, a:b + 1].any() or (b - a + 1) <= hw + 2 * k + 2:
                continue
            if not (hat[y, a] or hat[y, b]):
                continue
            row = arr[y].copy()
            if hat[y, a]:
                arr[y, a:a + k] = 0
                arr[y, a + k] = row[a]
            if hat[y, b]:
                arr[y, b - k + 1:b + 1] = 0
                arr[y, b - k] = row[b]


def shim(f, sockets):
    """a view of frame f whose sockets are the race-mapped ones (for cuts after a reshape)."""
    import copy
    g = copy.copy(f)
    g.s = {k: (None if v is None else (v[0], v[1])) for k, v in sockets.items()}
    return g


def brim_rows(hat, arr, head_w, k):
    """hat rows that belong to the brim: the hat's widest rows (>= 75% of its widest), as (y, a, b) runs."""
    ys = np.nonzero(hat.any(axis=1))[0]
    if not len(ys):
        return []
    wid = {y: np.nonzero(hat[y])[0] for y in ys}
    span = {y: (wid[y].max() - wid[y].min() + 1) for y in ys}
    wmax = max(span.values())
    out = []
    for y in ys:
        if span[y] >= 0.75 * wmax:
            out.append((y, int(wid[y].min()), int(wid[y].max())))
    return out


def widen_brim(arr, f, anchor, hair, skin, k, ink=None):
    """brim k px wider per side: the run's edge pixel moves out k px, the gap filled with the pixel inside it."""
    hat, lim = hat_mask(arr, f, anchor, hair, skin)
    if not hat.any():
        return
    hx = np.nonzero((hair | skin).any(axis=0))[0]
    if not len(hx):
        return
    W = arr.shape[1]
    before = arr[:, :, 3] > 0
    for y, a, b in brim_rows(hat, arr, hx.max() - hx.min() + 1, k):
        row = arr[y].copy()
        if a - k >= 0:
            arr[y, a - k] = row[a]
            for x in range(a - k + 1, a + 1):
                arr[y, x] = row[a + 1]
        if b + k < W:
            arr[y, b + k] = row[b]
            for x in range(b, b + k):
                arr[y, x] = row[b - 1]
    new = (arr[:, :, 3] > 0) & ~before
    if new.any():
        ring = C.dilate(new, 1) & (arr[:, :, 3] == 0)
        arr[ring] = C.rgba(ink) if ink else arr[ring]


def flatten_cone(arr, f, anchor, hair, skin, rows, protect=None):
    """kasa cone `rows` shorter: above the brim, the cone's lowest 3 rows stay, the `rows` rows above them are
    dropped and everything higher (cone tip, with whatever sits on it) moves down. Works on all opaque pixels
    in the cone's column span (minus `protect`, e.g. the staff)."""
    hat, lim = hat_mask(arr, f, anchor, hair, skin)
    if not hat.any():
        return
    br = brim_rows(hat, arr, 0, 0)
    if not br:
        return
    brim_top = min(y for y, a, b in br)
    cut_hi = brim_top - 2
    above = hat.copy()
    above[cut_hi:] = False
    xs = np.nonzero(above.any(axis=0))[0]
    if not len(xs):
        return
    H, W = arr.shape[:2]
    x0, x1 = max(0, xs.min() - 2), min(W, xs.max() + 3)
    m = np.zeros((H, W), bool)
    m[:cut_hi, x0:x1] = arr[:cut_hi, x0:x1, 3] > 0
    if protect is not None:
        m &= ~protect
    ys = np.nonzero(m.any(axis=1))[0]
    if not len(ys) or cut_hi - rows <= ys.min() + 2:
        return
    src = arr.copy()
    arr[m] = 0
    for y in range(ys.min(), cut_hi - rows):
        r = m[y]
        arr[y + rows][r] = src[y][r]
    # the seam row: where the moved row is narrower than the kept row under it, ink closes the gap


def hem_over(arr, below_hexes, trim_hex, y_lo, y_hi, exclude=None, darks=()):
    """1 px trim hem: in each column, the lowest cloth pixel sitting on a `below_hexes` pixel (directly or over
    one ink pixel) inside rows [y_lo, y_hi] turns trim_hex. Cloth = opaque, not ink, not below_hexes, not
    exclude."""
    H, W = arr.shape[:2]
    under = C.color_mask(arr, below_hexes)
    dk = C.color_mask(arr, list(darks)) if darks else np.zeros((H, W), bool)
    op = arr[:, :, 3] > 0
    cloth = op & ~under & ~dk
    if exclude is not None:
        cloth &= ~exclude
    hem = np.zeros((H, W), bool)
    for x in range(W):
        for y in range(max(1, y_lo), min(H - 1, y_hi + 1)):
            if under[y, x] and not under[y - 1, x]:
                yc = y - 1
                for _ in range(2):
                    if dk[yc, x] and yc - 1 >= 0:
                        yc -= 1
                if cloth[yc, x]:
                    hem[yc, x] = True
    # the hem runs on along the cuff's bottom row: cloth pixels with nothing cloth under them
    tr = ~op | dk | under
    for y in np.nonzero(hem.any(axis=1))[0]:
        if y + 1 >= H:
            continue
        for x0 in np.nonzero(hem[y])[0]:
            for step in (-1, 1):
                x = x0 + step
                while 0 <= x < W and cloth[y, x] and tr[y + 1, x] and not hem[y, x]:
                    hem[y, x] = True
                    x += step
    # only runs of 2+ px (a lone hem pixel reads as noise)
    for y in np.nonzero(hem.any(axis=1))[0]:
        for a, b in runs(hem[y]):
            if b == a:
                hem[y, a] = False
    arr[hem] = C.rgba(trim_hex)
    return hem


def obi(arr, f, anchor, skin, sash, rows, knot=True, ink="#221624"):
    """sash -> a rows-tall obi band at the hip: every cloth pixel (not hands, not ink) between the hip sockets
    on those rows becomes sash (light top row, dark bottom row); front views get a knot on the left hip."""
    ax, ay = anchor
    s = f.s
    if s.get("hip") is None or s.get("hip_l") is None:
        return
    H, W = arr.shape[:2]
    hy = int(ay + s["hip"][1])
    y0 = hy - rows // 2 - 1
    x0, x1 = int(ax + s["hip_l"][0]) - 1, int(ax + s["hip_r"][0]) + 1
    dk = C.color_mask(arr, C.DARKS[f.hero])
    op = arr[:, :, 3] > 0
    for i in range(rows):
        y = y0 + i
        if not 0 <= y < H:
            continue
        col = sash[-1] if i == 0 else (sash[0] if i == rows - 1 else sash[len(sash) // 2])
        for x in range(max(0, x0), min(W, x1 + 1)):
            if op[y, x] and not dk[y, x] and not skin[y, x]:
                arr[y, x] = C.rgba(col)
    if knot and f.dir in ("s", "se", "sw"):
        kx = int(ax + s["hip_l"][0]) + 2
        ky = y0 + rows // 2
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                y, x = ky + dy, kx + dx
                if 0 <= y < H and 0 <= x < W and op[y, x] and not skin[y, x]:
                    arr[y, x] = C.rgba(sash[0] if (dx, dy) == (0, 0) else sash[-1])


def narrow_brim_wide(arr, f, anchor, hair, skin, k, ink=None):
    """brim k px narrower per side on the hat's widest rows (brim_rows); the cut ends are re-inked."""
    hat, lim = hat_mask(arr, f, anchor, hair, skin)
    if not hat.any():
        return
    for y, a, b in brim_rows(hat, arr, 0, 0):
        if b - a + 1 <= 2 * k + 8:
            continue
        ea, eb = arr[y, a].copy(), arr[y, b].copy()
        arr[y, a:a + k] = 0
        arr[y, b - k + 1:b + 1] = 0
        arr[y, a + k] = ea
        arr[y, b - k] = eb
    if ink:
        op = arr[:, :, 3] > 0
        # rows above/below the brim whose ends now overhang get closed with ink at the new ends
        reink_edge(arr, C.dilate(hat, 1) & op, ink)
