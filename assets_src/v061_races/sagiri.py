"""Sagiri (heron-kin): about 1.2x Hunfolk height grown as anatomy, a slim torso, black plumes, wrapped shins.

Reshape per upright frame (sockets pushed through the same row map):
  1. torso band (neck..hip) narrowed: 2 columns dropped each side at sh_l+3 / sh_r-3 (ramped in/out)
  2. +4 px torso: the waist/sash row that best repeats its neighbour is duplicated 4x (clothing hexes exact)
  3. +6 px thigh: an upper-thigh row is duplicated 6x (boy trousers taper 1 px per side below it; the girl's
     robe skirt just grows above its hem trim)
  4. +8 px shin: the v5 boots stay on the ground where v5 put them; everything else rises 8 px and a wrapped
     shin (4-5 px inside a 1 px ink outline, lit and shaded side, diagonal wraps) joins each trouser hem to its
     boot, so knee bend follows the v5 foot positions; a foot v5 hides under the robe in walk/run gets a raised
     mirrored foot + shin. Thin things crossing the boot cut (staff) are stretched back to the ground.
Parts: heron eye stripes (s/se/e), plumes (boy: 3 back-swept feathers above and behind the crown, clear of the
headband ribbons; girl: two long), heron grey skin, white hair.
"""
import numpy as np

import common as C
import cuts

RACE = "sagiri"
STATUS = "final"
TARGET_HEIGHT = 106
HEIGHT_PX = 53
CELLS = {"move": ((64, 128), (32, 127)), "action": ((112, 152), (56, 148))}

SKIN_R = ["#8f8a98", "#cfc9cf", "#f1ede6"]
HAIR_R = ["#7c8698", "#b9c2cf", "#f4f2ec"]
HAIR_INK = "#3f4c66"  # = WRAP[0]
PLUME = ["#16161f", "#2a2a36", "#4a4c60"]
WRAP = ["#3f4c66", "#5f7190", "#9aa7b8"]
EYE = "#e3b54a"
INK = "#16161f"  # = PLUME[0]
SKIN_MAP = {"boy": {"#cd8366": 1, "#ebb892": 2}, "girl": {"#db947d": 0, "#edc2a5": 1, "#f5e3ce": 2}}
CUT = {"boy": -16, "girl": -13}  # boot-top row (feet px)
TORSO, THIGH, SHIN = 4, 6, 8
NARROW = 2


def ramp_hexes(hero):
    return SKIN_R + HAIR_R + [HAIR_INK] + PLUME + WRAP + [EYE, INK]


# ------------------------------------------------------------------------------------------- geometry
_ROWS = {}  # id(frame) -> (r_t, r_k) feet rows chosen for the torso / thigh bands


def k_at(f, y):
    ny, hy = f.s["neck"][1], f.s["hip"][1]
    if y < ny + 1 or y > hy:
        return 0
    t = min((y - ny) / 3.0, (hy - y) / 3.0, 1.0)
    return int(round(NARROW * t))


def shift(f, y):
    """how far a v5 feet row y rises (non-boot layer)."""
    r_t, r_k = _ROWS[id(f)]
    if y >= r_k:
        return SHIN
    if y >= r_t:
        return SHIN + THIGH
    return SHIN + THIGH + TORSO


def map_pt(f, x, y):
    if f.tumble or id(f) not in _ROWS:
        return x, y
    k = k_at(f, y)
    if k:
        if x < f.s["sh_l"][0] + 3:
            x += k
        elif x >= f.s["sh_r"][0] - 3:
            x -= k
    return x, y - shift(f, y)


def narrow(stack, f, ax, ay):
    H, W = stack.shape[:2]
    out = stack.copy()
    xl = int(ax + f.s["sh_l"][0] + 3)
    xr = int(ax + f.s["sh_r"][0] - 3)
    for y in range(H):
        k = k_at(f, y - ay)
        if not k:
            continue
        row = stack[y]
        new = np.zeros_like(row)
        new[k:xl + k] = row[0:xl]
        new[xl + k:xr - k] = row[xl + k:xr - k]
        new[xr - k:W - k] = row[xr:W]
        out[y] = new
    return out


def boot_blobs(arr, ay, cut):
    shape = arr.shape[:2]
    band = C.box(shape, 0, ay + cut, shape[1], shape[0])
    m = (arr[:, :, 3] > 0) & band
    boots, thin = [], np.zeros(shape, bool)
    for c in C.components(m):
        ys, xs = np.nonzero(c)
        w = xs.max() - xs.min() + 1
        if w < 7 or c.sum() < 14:
            # staff foot, sword tip, coat tips: rise with the body; things that continue above the cut and
            # reach down (a staff) get stretched back down
            if ys.min() <= ay + cut and ys.max() >= ay + cut + 4:
                thin |= c
            continue
        if w >= 15:
            cols = c.sum(axis=0)
            lo, hi = xs.min() + 4, xs.max() - 4
            cut_x = lo + int(np.argmin(cols[lo:hi + 1]))
            a, b = c.copy(), c.copy()
            a[:, cut_x:] = False
            b[:, :cut_x] = False
            boots += [a, b]
        else:
            boots.append(c)
    return boots, thin


def only_boot(b, arr, hero):
    """keep only the boot itself: cloth hexes (a crouched cape hem touching the ground), skin (a hand on the
    ground) and ink not touching boot leather rise with the body instead of staying behind."""
    # the boy's boots are shaded with cape hexes, so only skin (a hand) is excluded for him
    keys = ("cape", "sash", "trim") if hero == "girl" else ()
    cloth = C.color_mask(arr, sum((C.PARTS[hero][k] for k in keys), [])) | C.color_mask(arr, SKIN_R)
    lum = arr[:, :, :3].astype(int).sum(axis=2)
    dark = lum < 120
    core = b & ~cloth & ~dark
    return core | (b & dark & C.dilate(core, 2, diag=True))


def pick_row(stack, ay, lo, hi, target):
    """feet row in [lo, hi] whose content best repeats the row below (vertical structure only)."""
    best = None
    for r in range(lo, hi + 1):
        a, b = stack[ay + r, :, :4], stack[ay + r + 1, :, :4]
        if not a[:, 3].any():
            continue
        diff = int((a != b).any(axis=1).sum())
        lum = a[:, :3].astype(int).sum(axis=1)
        inner_dark = int(((lum < 180) & (a[:, 3] > 0)).sum())  # ink inside the row turns into dark bars
        key = (diff + 2.0 * inner_dark, abs(r - target))
        if best is None or key < best[0]:
            best = (key, r)
    return best[1] if best else target


def taper_row(row, k):
    """move each opaque run's edge pixels k px inward (runs under 7 px, like a staff, are left alone)."""
    if k <= 0:
        return row
    out = row.copy()
    op = row[:, 3] > 0
    W = len(op)
    x = 0
    while x < W:
        if not op[x]:
            x += 1
            continue
        a = x
        while x < W and op[x]:
            x += 1
        b = x - 1
        if b - a + 1 < 7:
            continue
        out[a:a + k] = 0
        out[b - k + 1:b + 1] = 0
        out[a + k] = row[a]
        out[b - k] = row[b]
    return out


def reshape(stack, f, ay, boots_mask):
    """row map on the non-boot layer: bands inserted, everything above the boots raised SHIN."""
    H = stack.shape[0]
    r_t, r_k = _ROWS[id(f)]
    src = stack.copy()
    src[boots_mask] = 0
    out = np.zeros_like(stack)
    taper = f.hero == "boy"
    cut = CUT[f.hero]
    for ys in range(H):
        y = ys - ay
        yn = ys - shift(f, y)
        if 0 <= yn < H:
            row = src[ys]
            if taper and r_k <= y < cut:
                row = taper_row(row, 1)
            out[yn] = row
    for i in range(1, THIGH + 1):
        yn = ay + r_k - SHIN - i
        row = src[ay + r_k]
        if taper and i <= THIGH // 2:
            row = taper_row(row, 1)
        if 0 <= yn < H:
            out[yn] = row
    for i in range(1, TORSO + 1):
        yn = ay + r_t - SHIN - THIGH - i
        if 0 <= yn < H:
            out[yn] = src[ay + r_t]
    return out


def stretch_thin(arr, thin_raised):
    """thin bits (staff foot) rose with the body: repeat a shaft row down SHIN px, tip back at the end."""
    if not thin_raised.any():
        return arr
    for c in C.components(thin_raised):
        ys, xs = np.nonzero(c)
        y0 = ys.max()
        r = max(ys.min(), y0 - 3)
        row_x = xs[ys == r]
        tip = {x: arr[y0, x].copy() for x in xs[ys == y0]}
        end = min(arr.shape[0] - 1, y0 + SHIN)
        for x in row_x:
            px = arr[r, x].copy()
            for y in range(r + 1, end + 1):
                if arr[y, x, 3] == 0 or c[y, x]:
                    arr[y, x] = px
        for x, px in tip.items():
            arr[end, x] = px
    return arr


def ghost_boot(f, boots, src_arr, anchor):
    """walk/run frames where v5 hides the raised foot under the robe: the visible boot mirrored about the
    hip and raised 5 px (pixels and mask)."""
    if len(boots) != 1 or f.base_anim not in ("walk", "run") or f.dir == "e":
        return None
    b = boots[0]
    ys, xs = np.nonzero(b)
    hx = anchor[0] + f.s["hip"][0]
    mx = xs.mean()
    if abs(hx - mx) < 3:
        nxs = xs + (6 if mx < hx else -6)
    else:
        cx = 2 * hx - mx
        nxs = np.round(cx + (mx - xs)).astype(int)  # mirrored about its own new centre
    nys = ys - 5
    ok = (nxs >= 0) & (nxs < b.shape[1]) & (nys >= 0)
    lay = np.zeros(src_arr.shape, np.uint8)
    m = np.zeros(b.shape, bool)
    lay[nys[ok], nxs[ok]] = src_arr[ys[ok], xs[ok]]
    m[nys[ok], nxs[ok]] = True
    return lay, m


def hem_x(src_arr, ay, cut, bx):
    """centre of the trouser/robe run just above the cut nearest the boot's top centre."""
    row = src_arr[ay + cut - 1, :, 3] > 0
    xs = np.nonzero(row)[0]
    if not len(xs):
        return bx
    runs, a = [], xs[0]
    for i in range(1, len(xs) + 1):
        if i == len(xs) or xs[i] != xs[i - 1] + 1:
            runs.append((a, xs[i - 1]))
            if i < len(xs):
                a = xs[i]
    best = min(runs, key=lambda r: 0 if r[0] <= bx <= r[1] else min(abs(bx - r[0]), abs(bx - r[1])))
    if best[1] - best[0] > 14:  # both legs in one run: stay over the boot
        return bx
    return (best[0] + best[1]) / 2.0 * 0.5 + bx * 0.5


def draw_shins(arr, f, anchor, boot_masks, src_arr):
    """wrapped shin from the raised hem to each boot top: 5 px wide at the knee tapering to 4, ink outline,
    lit (-x) and shaded (+x) sides, diagonal wraps."""
    ax, ay = anchor
    cv = C.Canvas(arr.shape[:2], anchor)
    cut = CUT[f.hero]
    for b in boot_masks:
        ys, xs = np.nonzero(b)
        top = ys.min()
        btx = xs[ys <= top + 1].mean()
        hx = hem_x(src_arr, ay, cut, btx)
        hx = btx + max(-3.0, min(3.0, hx - btx))  # a shin never leans more than 3 px over its 8-11 rows
        y_top = (cut - SHIN - 3)  # starts inside the raised hem (drawn under the body)
        y_bot = min(top + 2, ys.max() - 1) - ay  # ends inside the boot top, never below the boot
        n = max(1, y_bot - y_top)
        for i in range(n + 1):
            y = y_top + i
            t = i / float(n)
            x = hx + (btx - hx) * t - ax
            w = 5 if t < 0.45 else 4
            x0 = int(round(x - w / 2.0))
            for j in range(w):
                if j == 0:
                    col = WRAP[2]
                elif j == w - 1:
                    col = WRAP[0]
                else:
                    col = WRAP[1]
                if (y + j) % 4 == 0 and 0 < j < w - 1:
                    col = WRAP[0]  # wrap band
                cv.px(x0 + j, y, col)
    lay = C.outlined(cv.arr(), INK)
    C.under(arr, lay)
    return arr


# ------------------------------------------------------------------------------------------- parts
def plume_path(bx, by, L, dirx, droop, rise=2.0):
    pts = []
    for i in range(L + 1):
        t = i / float(L)
        x = bx + dirx * L * t
        y = by - rise * np.sin(np.pi * t * 0.8) + droop * t * t
        pts.append((int(round(x)), int(round(y))))
    return pts


def plumes(shape, anchor, f, back_layer):
    """returns RGBA layer of the plumes (outlined)."""
    cr = map_pt(f, *f.s["crown"])
    cv = C.Canvas(shape, anchor)
    d = f.dir
    girl = f.hero == "girl"
    specs = []
    if not girl:
        # ribbons trail to +x in s/se/n/ne and to -x in e: feathers rise from the crown on the other side
        side = {"s": -1, "se": -1, "e": -1, "ne": -1, "n": -1}[d]
        bx, by = cr[0] + side * 1, cr[1] + 2
        if d == "e":
            specs = [(bx + 1, by - 1, 15, -1, 1, 7.0), (bx + 2, by + 1, 13, -1, 3, 5.0), (bx + 2, by + 3, 10, -1, 4, 3.0)]
        else:
            specs = [(bx, by - 1, 13, side, 0, 8.0), (bx + 1, by, 11, side, 2, 6.0), (bx + 1, by + 2, 9, side, 3, 4.0)]
    elif d == "e":
        bx, by = cr[0] - 3, cr[1] + (12 if girl else 8)
        specs = [(bx, by, 17, -1, 9, 2.5), (bx + 1, by + 2, 14, -1, 11, 1.5)] if girl else [(cr[0] - 2, cr[1] + 3, 14, -1, 8, 4.0)]
    elif d in ("s", "se"):
        bx, by = cr[0] + 3, cr[1] + (12 if girl else 8)
        specs = [(bx, by, 14, 1, 10, 3.0), (bx, by + 2, 11, 1, 11, 2.0)] if girl else [(cr[0] + 2, cr[1] + 3, 13, 1, 8, 4.0)]
    else:
        # hanging down the back over the hair
        bx, by = cr[0] + (-1 if d == "ne" else 0), cr[1] + (14 if girl else 10)
        if girl:
            specs = [("v", bx - 2, by, 18), ("v", bx + 2, by, 16)]
        else:
            specs = [("v", bx, by, 14)]
    for sp in specs:
        if sp[0] == "v":
            _, x0, y0, L = sp
            pts = [(x0 + int(round(np.sin(i / 5.0) * 1.0)), y0 + i) for i in range(L + 1)]
        else:
            x0, y0, L, dx, droop, rise = sp
            pts = plume_path(x0, y0, L, dx, droop, rise)
        for i, (x, y) in enumerate(pts):
            t = i / float(len(pts) - 1)
            cv.px(x, y, PLUME[1] if t > 0.15 else PLUME[0])
            if t < 0.6:
                cv.px(x, y + 1, PLUME[0])  # 2 px thick near the base
            if 0.2 < t < 0.5 and i % 3 == 0:
                cv.px(x, y - 1 if sp[0] != "v" else y, PLUME[2])
    lay = cv.arr()
    lay[:, :2] = 0
    lay[:, -2:] = 0  # keep the outlined plume off the cell edges
    lay[:2] = 0
    return C.outlined(lay, INK)


def eye_stripes(arr, f, anchor, skin):
    if f.s.get("eye") is None or f.dir not in ("s", "se", "e"):
        return
    ax, ay = anchor
    ex, ey = map_pt(f, *f.s["eye"])
    ex, ey = int(ax + ex), int(ay + ey)
    shape = arr.shape[:2]
    darks = C.color_mask(arr, C.DARKS[f.hero]) & ~skin
    near = C.dilate(skin, 1)
    region = C.box(shape, ex - 8, ey - 5, ex + 9, ey)
    eyes = darks & near & region
    if not eyes.any():
        return
    ys, xs = np.nonzero(eyes)
    mid = ex + (1 if f.hero == "boy" else 2)
    groups = [(xs < mid), (xs >= mid)] if f.dir != "e" else [np.ones(len(xs), bool)]
    for gi, g in enumerate(groups):
        if not g.any():
            continue
        gx, gy = xs[g], ys[g]
        left = (gi == 0 and f.dir != "e") or f.dir == "e"
        if f.dir == "e":
            xo = gx.min()  # stripe runs back toward the ear
            sgn = -1
        else:
            xo = gx.min() if left else gx.max()
            sgn = -1 if left else 1
        yo = int(gy.max())
        # ochre eye: the lowest dark pixel of the cluster nearest the centre
        cen = gx.max() if sgn < 0 else gx.min()
        ys_c = gy[gx == cen]
        arr[int(ys_c.max()), int(cen)] = C.rgba(EYE)
        for k, (dx, dy) in enumerate(((1, 1), (2, 1), (3, 2))):
            X, Y = int(xo + sgn * dx), int(yo + dy)
            if 0 <= X < shape[1] and skin[Y, X]:
                arr[Y, X] = C.rgba(PLUME[0] if k < 2 else PLUME[1])


# ------------------------------------------------------------------------------------------- frame
def frame(f):
    cell, anchor = CELLS[f.kind]
    ax, ay = anchor
    arr = f.placed(cell, anchor)
    skin, hair = C.body_masks(f, arr, ax, ay)
    arr = C.remap_body(f, arr, skin, hair, SKIN_R, HAIR_R, HAIR_INK, SKIN_MAP[f.hero])
    if f.tumble:
        return arr, socks(f)
    stack = np.concatenate([arr, skin[:, :, None].astype(np.uint8), hair[:, :, None].astype(np.uint8)], axis=2)
    stack = narrow(stack, f, ax, ay)
    cut = CUT[f.hero]
    hy = int(f.s["hip"][1])
    r_t = pick_row(stack, ay, hy - 6, hy - 1, hy - 3)
    r_k = pick_row(stack, ay, min(hy + 4, cut - 4), min(hy + 10, cut - 3), min(hy + 6, cut - 3))
    r_k = max(r_k, r_t + 2)
    _ROWS[id(f)] = (r_t, r_k)
    src_arr = stack[:, :, :4].copy()
    boots, thin = boot_blobs(src_arr, ay, cut)
    boots = sorted(boots, key=lambda b: -int(b.sum()))[:2]
    if f.anim.startswith("roll_"):  # crouched roll frames: the cape hem and hands touch the ground too
        boots = [b for b in (only_boot(b, src_arr, f.hero) for b in boots) if b.sum() >= 8]
    bm = np.zeros(stack.shape[:2], bool)
    for b in boots:
        bm |= b
    body = reshape(stack, f, ay, bm)
    thin_r = np.zeros_like(thin)
    thin_r[:-SHIN] = thin[SHIN:]
    arr = np.ascontiguousarray(body[:, :, :4])
    skin = body[:, :, 4] > 0
    arr = stretch_thin(arr, thin_r & (arr[:, :, 3] > 0))
    # boots back on the ground where v5 had them (under the raised body)
    boot_lay = np.zeros_like(arr)
    boot_lay[bm] = src_arr[bm]
    masks = list(boots)
    g = ghost_boot(f, boots, src_arr, anchor)
    if g is not None:
        C.under(boot_lay, g[0])
        masks.append(g[1])
    C.under(arr, boot_lay)
    arr = draw_shins(arr, f, anchor, masks, src_arr)
    if not f.anim.startswith("roll_"):
        costume(arr, f, anchor, skin, body[:, :, 5] > 0)
    eye_stripes(arr, f, anchor, skin)
    pl = plumes(arr.shape[:2], anchor, f, None)
    if f.dir in ("ne", "n") or f.hero == "boy":
        C.over(arr, pl)
    else:
        C.under(arr, pl)
    return arr, socks(f)


def costume(arr, f, anchor, skin, hair):
    """costume cut (closed wing): boy headband tails off, obi (4 rows, knot left hip), trim hem where the
    trousers meet the shin wraps; girl kasa brim narrowed, obi (5 rows), trim hem where the robe meets the
    wraps. Cape reshaping from the plan is not done (see report)."""
    g = cuts.shim(f, socks(f))
    ax, ay = anchor
    p = C.PARTS[f.hero]
    hy = int(ay + g.s["hip"][1])
    if f.hero == "boy":
        cuts.cut_headband_tails(arr, g, anchor, hair, INK)
        cuts.obi(arr, g, anchor, skin, p["sash"], 4)
        cuts.hem_over(arr, WRAP, p["trim"][0], hy + 2, ay - 8, exclude=skin, darks=C.DARKS["boy"] + [INK])
    else:
        # brim narrowing (cuts.narrow_brim_wide, 5 px) tried and dropped: it left a stepped, broken brim edge in ne/n
        # girl obi (5 rows at `hip`) tried and dropped: her hip socket sits mid-skirt, the band cut it in two
        cuts.hem_over(arr, WRAP, p["trim"][1], hy + 2, ay - 8, exclude=skin, darks=C.DARKS["girl"] + [INK])


def socks(f):
    return {k: (None if v is None else list(map_pt(f, v[0], v[1]))) for k, v in f.s.items()}


def base_sockets(sbase, d):
    return None


def base_from_frame(f):
    return {k: (None if v is None else list(map_pt(f, v[0], v[1]))) for k, v in f.sbase.items()}
