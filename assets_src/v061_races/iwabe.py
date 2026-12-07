"""Iwabe (stone-and-moss folk): wide low mound, small head set low, granite skin, moss hair, straw mantle.

Reshape per frame (all sockets pushed through the same map):
  1. body rows (from just above the neck down) widened +12 px: 3 duplicated columns at 4 seams
     (sh_l+2, centre-4, centre+4, sh_r-2), ramped in over 8 rows under the head so hair and capes do not kink
  2. head band (everything above the neck) lowered 3 px into the shoulders (drawn over them)
  3. 4 leg rows inserted above the boots
  4. whole figure lifted 4 px and a geta (board + two teeth) drawn under every foot blob
Parts: straw mino mantle with a moss top over both shoulders (front lobes + rope knot, one lobe in e, full
back mantle in ne/n, over the cape top only), straw rope belt with white zigzag shide (front views), crown moss
tuft with a fern sprig, boy moss beard (s/se/e), girl looped moss braids + white flowers, granite cracks.
"""
import numpy as np

import common as C
import cuts

RACE = "iwabe"
KEEP_HEXES = None  # build_sets.py (weapon sets): weapon colours kept in front of the mantle
STATUS = "final"
TARGET_HEIGHT = 96
HEIGHT_PX = 48
CELLS = {"move": ((96, 112), (48, 111)), "action": ((144, 136), (72, 132))}

GRANITE = ["#3d4350", "#5f6676", "#8b93a3", "#b4bac6"]
MOSS = ["#2f5230", "#4f7d48", "#7fae6a", "#b5d38a"]
STRAW = ["#8a6f3a", "#b89a55", "#d9be7a", "#f0e0a8"]
FLOWER = "#f6f1e4"
INK = "#2b2620"  # one dark ink for every Iwabe part (moss, straw, wood)
HAIR_INK = "#1f3522"
SKIN_MAP = {"boy": {"#cd8366": 2, "#ebb892": 3}, "girl": {"#db947d": 2, "#edc2a5": 3, "#f5e3ce": 3}}
KNEE = {"boy": -18, "girl": -15}
SEAM_K = 3
HEAD_DROP = 3
LEG_ROWS = 4
GETA = 4


def ramp_hexes(hero):
    return GRANITE + MOSS + STRAW + [FLOWER, INK, HAIR_INK]


# ------------------------------------------------------------------------------------------- geometry
def seams(f):
    s = f.s
    c = s["hip"][0]
    return [s["sh_l"][0] + 2, c - 4], [c + 4, s["sh_r"][0] - 2]


def k_at(f, y):
    """columns added per seam on body row y (feet px, v5 frame)."""
    ny = f.s["neck"][1]
    t = (y - (ny - 2)) / 8.0
    return int(round(SEAM_K * min(1.0, max(0.0, t))))


def map_pt(f, x, y):
    """v5 feet px -> Iwabe feet px (the same map the pixels go through)."""
    if f.tumble:
        return x, y
    L, R = seams(f)
    k = k_at(f, y)
    nx = x - k * sum(1 for sx in L if x < sx) + k * sum(1 for sx in R if x >= sx)
    ny = y
    if y <= f.s["neck"][1]:
        ny += HEAD_DROP
    if y <= KNEE[f.hero]:
        ny -= LEG_ROWS
    ny -= GETA
    return nx, ny


def widen(stack, f, ax, ay):
    H, W = stack.shape[:2]
    L, R = seams(f)
    out = np.zeros_like(stack)
    for y in range(H):
        k = k_at(f, y - ay)
        if k == 0:
            out[y] = stack[y]
            continue
        src = list(range(W))
        seam_x = [int(s_ + ax) for s_ in L + R]
        if y - ay > f.s["hip"][1] + 2:
            # legs: a fixed seam column crossing an angled leg edge makes a k px staircase. Put each seam in
            # the middle of the nearest opaque run instead, so the whole leg widens about its centre.
            seam_x = [run_mid(stack[y, :, 3] > 0, sx) for sx in seam_x]
        # insert duplicates (right seams first so indices stay valid)
        for sx in sorted(seam_x, reverse=True):
            src[sx:sx] = [sx] * k
        # left seams pushed content left: drop 2k from the front
        src = src[len(L) * k:len(L) * k + W]
        out[y] = stack[y, src]
    return out


def run_mid(op, sx, reach=6):
    """middle of the opaque run containing sx, or of the nearest one within reach; else sx."""
    W = len(op)
    best = None
    x = 0
    while x < W:
        if not op[x]:
            x += 1
            continue
        a = x
        while x < W and op[x]:
            x += 1
        b = x - 1
        d = 0 if a <= sx <= b else min(abs(sx - a), abs(sx - b))
        if d <= reach and (best is None or d < best[0]):
            best = (d, (a + b + 1) // 2)
    return best[1] if best else sx


def lower_head(stack, f, ay):
    """everything above the neck moves down HEAD_DROP rows, drawn over the shoulders it now overlaps."""
    ny = ay + f.s["neck"][1]
    moved = np.zeros_like(stack)
    moved[HEAD_DROP:ny + 1 + HEAD_DROP] = stack[:ny + 1]
    out = stack.copy()
    out[:ny + 1] = moved[:ny + 1]
    band = slice(ny + 1, ny + 1 + HEAD_DROP)
    mb = moved[band][:, :, 3] > 0
    sub = out[band]
    sub[mb] = moved[band][mb]
    out[band] = sub
    if KEEP_HEXES:
        # a weapon crossing the neck line does not drop with the head (it would shear in two): its pixels
        # stay where they were, over the moved rows
        wm = C.color_mask(stack[:, :, :4], KEEP_HEXES)
        stay = np.zeros_like(wm)
        for c in C.components(C.dilate(wm, 1, diag=True)):
            c = c & wm
            ys = np.nonzero(c.any(axis=1))[0]
            if len(ys) and ys.min() <= ny < ys.max() and c.sum() >= 6:
                stay |= c
        if stay.any():
            vacated = stay.copy()
            vacated[HEAD_DROP:] |= stay[:-HEAD_DROP]
            moved_w = np.zeros_like(stay)
            moved_w[HEAD_DROP:] = stay[:-HEAD_DROP] & (np.arange(stay.shape[0] - HEAD_DROP)[:, None] <= ny)
            # drop the moved copy of the weapon, then put it back at its own place
            out[moved_w & ~stay] = 0
            out[stay] = stack[stay]
    return out


def insert_leg_rows(stack, f, ay):
    ky = ay + KNEE[f.hero]
    out = np.zeros_like(stack)
    out[ky + 1:] = stack[ky + 1:]
    out[:ky + 1 - LEG_ROWS] = stack[LEG_ROWS:ky + 1]
    for i in range(LEG_ROWS):
        out[ky - i] = stack[ky]
    return out


def lift(stack, n):
    out = np.zeros_like(stack)
    out[:-n] = stack[n:]
    return out


def foot_blobs(arr, ay, top_rel):
    """foot components in the band below top_rel (feet px) -> list of masks; wide merged pairs are split."""
    shape = arr.shape[:2]
    band = C.box(shape, 0, ay + top_rel, shape[1], shape[0])
    m = (arr[:, :, 3] > 0) & band
    out = []
    for c in C.components(m):
        ys, xs = np.nonzero(c)
        w = xs.max() - xs.min() + 1
        if w < 5 or c.sum() < 12:
            continue  # staff tips, sword points
        if w >= 15:
            cols = c.sum(axis=0)
            lo, hi = xs.min() + 4, xs.max() - 4
            cut = lo + int(np.argmin(cols[lo:hi + 1]))
            a, b = c.copy(), c.copy()
            a[:, cut:] = False
            b[:, :cut] = False
            out += [a, b]
        else:
            out.append(c)
    return out


def draw_geta(arr, blobs, anchor):
    cv = C.Canvas(arr.shape[:2], anchor)
    ax, ay = anchor
    for c in blobs:
        ys, xs = np.nonzero(c)
        bot = ys.max()
        low = [x for x in range(xs.min(), xs.max() + 1) if c[:, x].any() and np.nonzero(c[:, x])[0].max() >= bot - 2]
        if not low:
            continue
        x0, x1 = min(low) - 1, max(low) + 1
        fy = bot - ay  # feet px of the boot sole
        for x in range(x0, x1 + 1):
            cv.px(x - ax, fy + 1, STRAW[2] if (x - x0) % 4 else STRAW[1])
            cv.px(x - ax, fy + 2, STRAW[1])
        for tx in (x0 + 1, x1 - 2):
            for dx in (0, 1):
                cv.px(tx + dx - ax, fy + 3, STRAW[0])
    lay = C.outlined(cv.arr(), INK, only=(arr[:, :, 3] == 0))
    m = lay[:, :, 3] > 0
    # geta under the boots: never over boot pixels except its own top board row
    put = m & ((arr[:, :, 3] == 0) | (cv.arr()[:, :, 3] > 0))
    arr[put] = lay[put]
    return arr


# ------------------------------------------------------------------------------------------- parts
def hsh(x, y=0):
    return (x * 73856093 ^ y * 19349663) & 0xffff


DEPTH = 7


def mantle(shape, anchor, f):
    """straw mino with a moss top, two fringe tiers, sloping from the neck over the shoulders; outlined layer."""
    s, d = f.s, f.dir
    P = lambda k: map_pt(f, *s[k])  # noqa: E731
    nx, ny = P("neck")
    shl, shr = P("sh_l"), P("sh_r")
    sy = min(shl[1], shr[1])
    ax, ay = anchor
    lay = np.zeros(shape + (4,), np.uint8)
    m = np.zeros(shape, bool)
    tier = np.zeros(shape, np.int8)

    def lobe(xa, xb, top_a, top_b, inner=None):
        """columns xa..xb, top edge linear top_a -> top_b; tier 1 ends ~sy+8, tier 2 ~sy+14 (ragged)."""
        lo, hi = (xa, xb) if xa < xb else (xb, xa)
        for x in range(int(round(lo)), int(round(hi)) + 1):
            t = (x - xa) / float(xb - xa) if xb != xa else 0
            top = int(round(top_a + (top_b - top_a) * t))
            h = hsh(x - int(nx))
            half = max(4.0, (shr[0] - shl[0]) / 2.0 + 6)
            u = min(1.0, abs(x - nx) / half)
            curve = (4 * (1 - u)) if d in ("ne", "n") else (3 * u)
            end2 = int(round(sy + DEPTH + curve + (h % 4) - 1 + (3 if h % 9 == 0 else 0)))
            if inner is not None:
                # front opening: the lobe's inner edge runs from the neck down and out
                xin, ytop, xout, ybot = inner
                frac = (x - xin) / float(xout - xin) if xout != xin else 1
                if frac < 0:
                    continue
                end2 = min(end2, int(ytop + (ybot - ytop) * min(1.0, frac * 1.6)) + (h % 2))
            for y in range(top, end2 + 1):
                Y, X = int(ay + y), int(ax + x)
                if 0 <= Y < shape[0] and 0 <= X < shape[1]:
                    m[Y, X] = True
                    tier[Y, X] = 1 if y <= sy + 4 + (h % 2) else 2

    global DEPTH
    if d in ("ne", "n"):
        DEPTH = 10
        lobe(shl[0] - 6, nx, sy + 4, ny, None)
        lobe(nx, shr[0] + 6, ny, sy + 4, None)
    elif d == "e":
        DEPTH = 7
        bk = P("back")
        lobe(bk[0] - 4, nx + 1, sy + 4, ny + 1, None)
        lobe(nx + 1, shr[0] + 5, ny + 1, sy + 4, None)
    else:
        DEPTH = 7
        lobe(nx - 3, shl[0] - 6, ny + 1, sy + 4, (nx - 3, ny + 2, shl[0] - 6, sy + 10))
        lobe(nx + 3, shr[0] + 6, ny + 1, sy + 4, (nx + 3, ny + 2, shr[0] + 6, sy + 10))
    ys, xs = np.nonzero(m)
    for y, x in zip(ys, xs):
        h = hsh(x - int(ax + nx))
        col = STRAW[1] if h % 3 else STRAW[2]
        if h % 11 == 0:
            col = STRAW[3]
        elif h % 4 == 1:
            col = STRAW[0] if (y + x) % 2 else STRAW[1]
        below = y + 1 < shape[0] and m[y + 1, x]
        if not below:
            col = STRAW[0]  # strand tips
        elif tier[y, x] == 2 and y > 0 and tier[y - 1, x] == 1:
            col = STRAW[0]  # shadow under the first tier
        lay[y, x] = C.rgba(col)
    # moss along the top of every column, bumpy, with tufts
    for x in np.unique(xs):
        col = np.nonzero(m[:, x])[0]
        depth = 2 + hsh(x - int(ax + nx), 7) % 2
        for i, y in enumerate(col[:depth]):
            lay[y, x] = C.rgba(MOSS[2] if i == 0 else MOSS[1])
        if hsh(x, 3) % 3 == 0 and col[0] > 0:
            lay[col[0] - 1, x] = C.rgba(MOSS[3] if hsh(x, 5) % 2 else MOSS[2])
    return C.outlined(lay, INK)


def belt(cv, f):
    d = f.dir
    hip = f.s["hip"]
    half = 8 if d in ("s", "n") else (7 if d in ("se", "ne") else 6)
    hl, hr, hp = map_pt(f, hip[0] - half, hip[1]), map_pt(f, hip[0] + half, hip[1]), map_pt(f, *hip)
    y = hp[1] - 1
    if d in ("ne", "n"):
        x0, x1 = hl[0] - 1, hr[0] + 1
    elif d == "e":
        x0, x1 = hl[0] - 1, hr[0] + 1
    else:
        x0, x1 = hl[0] - 1, hr[0] + 1
    for x in range(int(x0), int(x1) + 1):
        for r in range(3):
            col = STRAW[2] if (x + r) % 3 == 0 else (STRAW[1] if (x + r) % 3 == 1 else STRAW[0])
            cv.px(x, y + r - 1, col)
    if d in ("s", "se"):
        # knot + two zigzag shide
        kx = hp[0] + (1 if d == "se" else 0)
        cv.px(kx - 1, y - 2, STRAW[2]).px(kx, y - 2, STRAW[3]).px(kx + 1, y - 2, STRAW[2])
        for sx in (kx - 6, kx + 5):
            pts = [(sx, y + 2), (sx + 1, y + 3), (sx, y + 4), (sx + 1, y + 5), (sx, y + 6), (sx + 1, y + 7)]
            for (px_, py_) in pts:
                cv.px(px_, py_, FLOWER)


def crown_tuft(cv, f):
    cr = map_pt(f, *f.s["crown"])
    x, y = cr
    if f.hero == "girl":
        # sprig tucked into the kasa band
        x, y = x + (3 if f.dir in ("s", "se") else -3), y + 6
    pts = [(0, 0), (1, -1), (1, -2), (2, -3), (2, -4)]
    for dx, dy in pts:
        cv.px(x + dx, y + dy, MOSS[1])
    for dx, dy in ((0, -2), (1, -4), (3, -2), (3, -4)):
        cv.px(x + dx, y + dy, MOSS[2])
    cv.px(x + 3, y - 5, MOSS[3])
    for dx in range(-3, 4):
        cv.px(x + dx, y + 1, MOSS[1] if dx % 2 else MOSS[2])


def beard(arr, f, anchor, skin):
    if f.s.get("eye") is None:
        return
    ex, ey = map_pt(f, *f.s["eye"])
    nx, ny = map_pt(f, *f.s["neck"])
    ax, ay = anchor
    shape = arr.shape[:2]
    cx = ex - 1 if f.dir == "s" else ex - 2
    if f.dir == "e":
        cx = ex - 3
    region = np.zeros(shape, bool)
    for y in range(int(ey + 3), int(ny + 3)):
        w = 5 if y < ny else 4 - (y - ny)
        if f.dir == "e":
            x0, x1 = cx - 3, cx + 3
        else:
            x0, x1 = cx - w, cx + w
        region[ay + y, int(ax + x0):int(ax + x1) + 1] = True
    region &= (arr[:, :, 3] > 0)
    # keep the mouth/eyes free: beard only on skin below the eye line + 3 and on the chin rim
    region &= skin | ~C.dilate(skin, 0)
    mouth = C.box(shape, ax + cx - 1, ay + ey + 4, ax + cx + 1, ay + ey + 4)
    region &= ~mouth
    for y, x in zip(*np.nonzero(region)):
        arr[y, x] = C.rgba(MOSS[(x + y) % 3])
    r = C.ring(region) & (arr[:, :, 3] == 0)
    arr[r] = C.rgba(INK)


def braids(cv, f):
    if f.dir not in ("s", "se") or f.s.get("eye") is None:
        return
    ex, ey = map_pt(f, *f.s["eye"])
    nx, ny = map_pt(f, *f.s["neck"])
    sides = (-8, 7) if f.dir == "s" else (-6, 8)
    for sx in sides:
        x0 = ex + sx
        for i, y in enumerate(range(int(ey - 1), int(ny + 10))):
            off = 1 if (i // 2) % 2 else 0
            cv.px(x0 + off, y, MOSS[2] if i % 2 else MOSS[1])
            cv.px(x0 + off + (1 if sx > 0 else -1), y, MOSS[1] if i % 2 else MOSS[0])
        # loop end
        ly = ny + 10
        for dx, dy in ((0, 0), (1, 1), (0, 2), (-1, 1)):
            cv.px(x0 + dx, ly + dy, MOSS[1])


def flowers(arr, f, anchor):
    nx, ny = map_pt(f, *f.s["neck"])
    shl, shr = map_pt(f, *f.s["sh_l"]), map_pt(f, *f.s["sh_r"])
    pts = [(shl[0] - 2, shl[1] + 1), (shr[0] + 1, shr[1]), (nx + 4, ny + 2)]
    if f.dir == "e":
        pts = [(shr[0] + 1, shr[1]), (nx - 2, ny + 3), (nx + 1, ny + 1)]
    ax, ay = anchor
    for x, y in pts:
        X, Y = int(ax + x), int(ay + y)
        if 0 <= Y < arr.shape[0] and 0 <= X < arr.shape[1] and arr[Y, X, 3]:
            arr[Y, X] = C.rgba(FLOWER)


def cracks(arr, f, anchor, skin):
    if f.s.get("eye") is None:
        return
    ex, ey = map_pt(f, *f.s["eye"])
    ax, ay = anchor
    pat = {"s": [(-5, -4), (-6, -3), (-6, -2)], "se": [(-4, -4), (-5, -3), (-5, -2)],
           "e": [(-2, -5), (-3, -4), (-3, -3)]}.get(f.dir, [])
    for dx, dy in pat:
        X, Y = int(ax + ex + dx), int(ay + ey + dy)
        if skin[Y, X]:
            arr[Y, X] = C.rgba(GRANITE[1])


# ------------------------------------------------------------------------------------------- frame
def frame(f):
    cell, anchor = CELLS[f.kind]
    ax, ay = anchor
    arr = f.placed(cell, anchor)
    skin, hair = C.body_masks(f, arr, ax, ay)
    arr = C.remap_body(f, arr, skin, hair, GRANITE, MOSS[1:], HAIR_INK, SKIN_MAP[f.hero])
    if f.tumble:
        return arr, socks(f)
    stack = np.concatenate([arr, skin[:, :, None].astype(np.uint8), hair[:, :, None].astype(np.uint8)], axis=2)
    stack = widen(stack, f, ax, ay)
    stack = lower_head(stack, f, ay)
    stack = insert_leg_rows(stack, f, ay)
    stack = lift(stack, GETA)
    arr = np.ascontiguousarray(stack[:, :, :4])
    skin = stack[:, :, 4] > 0
    hair = stack[:, :, 5] > 0
    shape = arr.shape[:2]
    # geta under every foot blob
    blobs = foot_blobs(arr, ay, min(-14, C.bottom_y(arr) - ay - 10))
    # costume cut (mound): boy headband tails off + wide hakama (legs hexes, 3 pleats, trim hem band, hem 6 px
    # past the legs a side) to the ankle; girl kasa flattened (cone 6 rows shorter, brim 4 px wider a side) and
    # a hakama skirt (cape hexes, trim hem) to 3 px above the ground. Feet show 3 px, geta below.
    g = cuts.shim(f, socks(f))
    fb = C.bottom_y(arr) - ay  # feet px of the boots' soles (before the geta)
    if f.hero == "boy":
        if cuts.on(RACE, "boy", "tails"):
            cuts.cut_headband_tails(arr, g, anchor, hair, INK, half=16, shallow=True)
        lg = C.PARTS["boy"]["legs"]
        # mid-shin, not the ankle: an ankle-length panel is one rigid wedge that hides every stride (tried)
        hb = int(round(g.s["hip"][1] + 0.62 * (fb - g.s["hip"][1])))
        if cuts.on(RACE, "boy", "hakama"):
            cuts.robe_panel(arr, g, anchor, skin, hb, lg, [C.PARTS["boy"]["trim"][0], lg[0]], ink=INK,
                            top_inset=2, hem_pad=2, split=True, hakama=True)
    else:
        gp = C.PARTS["girl"]
        browns = ["#874e36", "#562d24", "#733537", "#36221d", "#b0573a", "#97463b", "#e59434", "#4e2632"]
        bm = C.color_mask(arr, browns)
        staff = np.zeros_like(bm)
        for c in C.components(bm):
            ys = np.nonzero(c.any(axis=1))[0]
            xs = np.nonzero(c.any(axis=0))[0]
            if ys.max() - ys.min() >= 14 and (ys.max() - ys.min()) >= 3 * (xs.max() - xs.min() + 1):
                staff |= C.dilate(c, 1)  # tall and thin: the staff (boots share its browns)
        # cone flattening (cuts.flatten_cone) tried and dropped: the curled tip cut 6 rows reads as a broken hat
        if cuts.on(RACE, "girl", "brim"):
            cuts.widen_brim(arr, g, anchor, hair, skin, 4, ink=INK)
        hb = int(round(g.s["hip"][1] + 0.78 * (fb - g.s["hip"][1])))  # calf: feet stride under it (ankle tried)
        if cuts.on(RACE, "girl", "hakama"):  # off: a flat maroon box (slice 2 review)
          cuts.robe_panel(arr, g, anchor, skin, hb, gp["cape"][1:], gp["trim"][1:], ink=INK, top_inset=0,
                        top_feet_y=g.s["hip"][1] + 2, only_over=[h for h in C.palette_of(arr) if h.lower() not in gp["sash"]],
                        hem_pad=2, protect=staff)
    arr = draw_geta(arr, blobs, anchor)
    # face / beard / cracks
    cracks(arr, f, anchor, skin)
    if f.hero == "boy" and f.dir in ("s", "se", "e"):
        beard(arr, f, anchor, skin)
    # rope belt (front and side) under the mantle
    cv = C.Canvas(shape, anchor)
    belt(cv, f)
    C.over(arr, C.outlined(cv.arr(), INK))
    # mantle over the shoulders; long hair falls over it in back views
    ml = mantle(shape, anchor, f)
    pre = arr.copy()
    if f.dir in ("ne", "n") and f.hero == "girl":
        keep = arr.copy()
        C.over(arr, ml)
        arr[hair] = keep[hair]
    else:
        # the face (and the beard on it) always stays in front of the mantle
        ny = int(ay + map_pt(f, *f.s["neck"])[1])
        face = (skin | hair | C.color_mask(arr, MOSS)) & C.box(shape, 0, 0, shape[1], ny + 1)
        keep = arr.copy()
        C.over(arr, ml)
        arr[face] = keep[face]
    if KEEP_HEXES:
        # a weapon the mantle covered stays drawn over it when it also shows outside the mantle (else a blade
        # tip floats free of the hand); weapon-coloured parts fully under the mantle stay hidden
        mm = ml[:, :, 3] > 0
        wm = C.color_mask(pre, KEEP_HEXES)
        for c in C.components(C.dilate(wm, 1, diag=True)):
            c = c & wm
            under = c & mm
            if under.any() and (c & ~mm).sum() >= 3:
                arr[under] = pre[under]
    cv = C.Canvas(shape, anchor)
    if f.hero == "girl":
        braids(cv, f)
    crown_tuft(cv, f)
    C.over(arr, C.outlined(cv.arr(), INK))
    if f.hero == "girl":
        flowers(arr, f, anchor)
    return arr, socks(f)


def socks(f):
    return {k: (None if v is None else list(map_pt(f, v[0], v[1]))) for k, v in f.s.items()}


def base_sockets(sbase, d):
    return None


def base_from_frame(f):
    """base per facing = idle frame 0's base sockets through that frame's map."""
    return {k: (None if v is None else list(map_pt(f, v[0], v[1]))) for k, v in f.sbase.items()}
