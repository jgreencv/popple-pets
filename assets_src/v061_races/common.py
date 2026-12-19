"""v0.6.1 race sheets: shared pipeline (load v5, frame ops, remaps, outline, sheet + sockets writers, checks).

Every race sheet is a per-frame transform of the v5 hero sheets (assets/sprites/v5). Pixels are only ever copied,
moved or painted with fixed palette colours: nothing is resampled with blending, so every v5 clothing hex stays
pixel-exact and class palette swaps keep working.

Coordinates: a frame is an HxWx4 uint8 array plus its feet anchor (ax, ay). "Feet px" (fx, fy) are relative to
the anchor, y negative going up (the same unit as data/visuals/v5_<hero>_sockets.json).
"""
import json
import os

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
V5 = os.path.join(ROOT, "assets", "sprites", "v5")
OUT = os.path.join(ROOT, "assets", "sprites", "v061")
SOCK_SRC = os.path.join(ROOT, "data", "visuals")
HEROES = ("boy", "girl")
KINDS = ("move", "action")

# Clothing hexes = CLASS (palette-swapped by class_looks.json). Never painted, never re-quantised (PLAN 2).
PARTS = {
    "boy": {
        "cape": ["#64272e", "#953c39", "#bd513f"],
        "sash": ["#33283a", "#554866"],
        "legs": ["#a46239", "#d08047", "#df9340", "#e6a960"],
        "trim": ["#f3c258", "#f2d089"],
        "metal": ["#3d484d", "#5b7673", "#93aca0"],
    },
    "girl": {
        "cape": ["#2b1929", "#4e2e48", "#7c3f59", "#a8495f"],
        "sash": ["#e36862", "#e67a8d", "#eea7b0"],
        "legs": ["#565158", "#7c5962", "#a6726e"],
        "trim": ["#c97f50", "#e9a35e", "#ecb57e"],
    },
}
PART_HEXES = {h: sorted({c for v in PARTS[h].values() for c in v}) for h in HEROES}

# Body colours of the v5 heroes (BODY = RACE, remapped per race).
SKIN = {"boy": ["#cd8366", "#ebb892"], "girl": ["#db947d", "#edc2a5", "#f5e3ce"]}
# hair source hex -> ramp index (0 dark .. 2 light); "ink" = hair outline/darkest
HAIR = {
    "boy": {"#331b1f": "ink", "#4e2c2a": 0, "#683d31": 0, "#824d2f": 1, "#8e5443": 1, "#a46239": 2, "#bd8c58": 2,
            "#d08047": 2, "#df9340": 2},
    "girl": {"#36221d": "ink", "#562d24": 0, "#733537": 0, "#874e36": 1, "#97463b": 1, "#b0573a": 2, "#d56c35": 2},
}
DARKS = {"boy": ["#130b0f", "#221624", "#331b1f", "#4e2c2a"], "girl": ["#10090b", "#221624", "#4e2632", "#36221d"]}


# ----------------------------------------------------------------------------------------------- colours
def rgb(h):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))


def rgba(h):
    return rgb(h) + (255,)


def hexof(p):
    return "#%02x%02x%02x" % (int(p[0]), int(p[1]), int(p[2]))


def color_mask(arr, hexes):
    m = np.zeros(arr.shape[:2], bool)
    a = arr[:, :, 3] > 0
    for h in hexes:
        r, g, b = rgb(h)
        m |= a & (arr[:, :, 0] == r) & (arr[:, :, 1] == g) & (arr[:, :, 2] == b)
    return m


def palette_of(arr):
    a = arr[arr[:, :, 3] > 0][:, :3]
    if not len(a):
        return []
    u = np.unique(a.reshape(-1, 3), axis=0)
    return [hexof(p) for p in u]


def paint(arr, mask, h):
    arr[mask] = rgba(h)


# ----------------------------------------------------------------------------------------------- masks
def dilate(m, n=1, diag=False):
    m = m.copy()
    for _ in range(n):
        o = m.copy()
        o[1:, :] |= m[:-1, :]
        o[:-1, :] |= m[1:, :]
        o[:, 1:] |= m[:, :-1]
        o[:, :-1] |= m[:, 1:]
        if diag:
            o[1:, 1:] |= m[:-1, :-1]
            o[:-1, :-1] |= m[1:, 1:]
            o[1:, :-1] |= m[:-1, 1:]
            o[:-1, 1:] |= m[1:, :-1]
        m = o
    return m


def erode(m, n=1):
    return ~dilate(~m, n)


def nbcount(m):
    """4-neighbour count of True per pixel."""
    c = np.zeros(m.shape, np.int8)
    c[1:, :] += m[:-1, :]
    c[:-1, :] += m[1:, :]
    c[:, 1:] += m[:, :-1]
    c[:, :-1] += m[:, 1:]
    return c


def flood(seed, allowed, diag=False):
    m = seed & allowed
    while True:
        n = dilate(m, 1, diag) & allowed
        if (n == m).all():
            return m
        m = n


def components(m):
    """list of boolean masks, 4-connected, largest first."""
    left = m.copy()
    out = []
    while left.any():
        ys, xs = np.nonzero(left)
        seed = np.zeros_like(m)
        seed[ys[0], xs[0]] = True
        c = flood(seed, left)
        out.append(c)
        left &= ~c
    out.sort(key=lambda c: -int(c.sum()))
    return out


def ring(m):
    return dilate(m) & ~m


def box(shape, x0, y0, x1, y1):
    m = np.zeros(shape, bool)
    h, w = shape
    x0, y0, x1, y1 = max(0, int(x0)), max(0, int(y0)), min(w, int(x1) + 1), min(h, int(y1) + 1)
    if x1 > x0 and y1 > y0:
        m[y0:y1, x0:x1] = True
    return m


def disc(shape, cx, cy, r):
    yy, xx = np.mgrid[0:shape[0], 0:shape[1]]
    return (xx - cx) ** 2 + (yy - cy) ** 2 <= r * r


# ----------------------------------------------------------------------------------------------- frames
class Frame:
    """One v5 frame + context, and the working array in the race cell."""

    def __init__(self, hero, kind, anim, i, count, arr, anchor, sockets, base, tumble):
        self.hero, self.kind, self.anim, self.i, self.count = hero, kind, anim, i, count
        self.base_anim, self.dir = anim.rsplit("_", 1)
        self.src = arr
        self.src_anchor = anchor
        self.s = {k: (None if v is None else (v[0], v[1])) for k, v in sockets.items()}
        self.sbase = {k: (None if v is None else (v[0], v[1])) for k, v in base.items()}
        self.tumble = tumble
        self.parity = i % 2

    def placed(self, cell, anchor):
        """v5 frame copied into a race cell (no scaling), feet on the new anchor."""
        W, H = cell
        out = np.zeros((H, W, 4), np.uint8)
        dx, dy = anchor[0] - self.src_anchor[0], anchor[1] - self.src_anchor[1]
        h, w = self.src.shape[:2]
        out[dy:dy + h, dx:dx + w] = self.src
        return out

    def ds(self, k):
        """socket motion of this frame vs its direction's base (bob / sway)."""
        a, b = self.s.get(k), self.sbase.get(k)
        if a is None or b is None:
            return (0, 0)
        return (a[0] - b[0], a[1] - b[1])


def load_v5(hero, kind):
    name = hero if kind == "move" else hero + "-action"
    js = json.load(open(os.path.join(V5, name + ".json")))
    img = np.array(Image.open(os.path.join(V5, js["image"])).convert("RGBA"))
    sk = json.load(open(os.path.join(SOCK_SRC, "v5_%s_sockets.json" % hero)))
    frames = []
    for fr in js["frames"]:
        a = sk["anims"][fr["anim"]]
        cell = img[fr["y"]:fr["y"] + fr["h"], fr["x"]:fr["x"] + fr["w"]].copy()
        d = fr["anim"].rsplit("_", 1)[1]
        frames.append(Frame(hero, kind, fr["anim"], fr["i"], js["anims"][fr["anim"]]["count"], cell,
                            tuple(js["anchor"]), a["frames"][fr["i"]], sk["base"][d], a["tumble"]))
    return js, sk, frames


def bottom_y(arr):
    ys = np.nonzero((arr[:, :, 3] > 0).any(axis=1))[0]
    return int(ys[-1]) if len(ys) else None


# ----------------------------------------------------------------------------------------------- drawing
class Canvas:
    """Hard-pixel drawing in feet px on a cell-sized RGBA layer (PIL draws without anti-aliasing)."""

    def __init__(self, shape, anchor):
        self.h, self.w = shape[:2]
        self.ax, self.ay = anchor
        self.img = Image.new("RGBA", (self.w, self.h), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def P(self, x, y):
        return (int(round(x)) + self.ax, int(round(y)) + self.ay)

    def px(self, x, y, h):
        p = self.P(x, y)
        if 0 <= p[0] < self.w and 0 <= p[1] < self.h:
            self.img.putpixel(p, rgba(h))
        return self

    def line(self, a, b, h):
        self.d.line([self.P(*a), self.P(*b)], fill=rgba(h))
        return self

    def path(self, pts, h):
        for i in range(len(pts) - 1):
            self.line(pts[i], pts[i + 1], h)
        if len(pts) == 1:
            self.px(pts[0][0], pts[0][1], h)
        return self

    def poly(self, pts, h):
        self.d.polygon([self.P(*p) for p in pts], fill=rgba(h))
        return self

    def ell(self, cx, cy, rx, ry, h):
        x, y = self.P(cx, cy)
        self.d.ellipse([x - rx, y - ry, x + rx, y + ry], fill=rgba(h))
        return self

    def arr(self):
        return np.array(self.img)


def outlined(layer, ink, only=None):
    """layer + 1 px ink ring (4-neighbour). only: restrict ring to this mask."""
    out = layer.copy()
    r = ring(layer[:, :, 3] > 0)
    if only is not None:
        r &= only
    out[r] = rgba(ink)
    return out


def over(dst, src, mask=None):
    m = src[:, :, 3] > 0
    if mask is not None:
        m &= mask
    dst[m] = src[m]
    return dst


def under(dst, src):
    m = (src[:, :, 3] > 0) & (dst[:, :, 3] == 0)
    dst[m] = src[m]
    return dst


def clean_orphans(arr, region):
    """remove single opaque pixels with no 4-neighbour inside region (stray pixels left by part edges)."""
    a = arr[:, :, 3] > 0
    orphan = a & (nbcount(a) == 0) & region
    arr[orphan] = 0
    return arr


# ----------------------------------------------------------------------------------------------- body remaps
def body_masks(f, arr, ax, ay):
    """(skin_mask, hair_mask) in arr (frame placed at anchor ax, ay)."""
    h = f.hero
    shape = arr.shape[:2]
    skin_hex = color_mask(arr, SKIN[h])
    hair_src = [c for c, v in HAIR[h].items() if v != "ink"]
    hairish = color_mask(arr, hair_src)
    darks = color_mask(arr, DARKS[h] + [c for c, v in HAIR[h].items() if v == "ink"])
    s = f.s
    if f.tumble or s.get("neck") is None:
        # tumbling roll frames: no reliable head box. Hair = big solid masses of hair hexes (thin staff and
        # small boot blobs drop out); boy skin hexes are face/hands only, girl skin stays (cloth shares it)
        pure = color_mask(arr, [c for c in hair_src if c not in PART_HEXES[h]])
        if h == "girl":
            pure |= color_mask(arr, ["#4e2632"])  # her hair shading ink
        core = dilate(erode(pure, 1), 1) & pure
        comps = components(core)
        hair = np.zeros(shape, bool)
        if comps and comps[0].sum() >= 20:
            hair = comps[0]
            near = dilate(hair, 2)
            for c in comps[1:]:
                if (c & near).any():
                    hair |= c
            hair = flood(hair & hairish, hairish & dilate(hair, 2))
        skin = (skin_hex & dilate(hair, 6)) if h == "boy" else np.zeros(shape, bool)
    else:
        cx = ax + s["crown"][0]
        neck_y = ay + s["neck"][1]
        top = ay + s["crown"][1] - 12
        face_region = box(shape, cx - 15, top, cx + 15, neck_y + (1 if h == "boy" else 0))
        skin = skin_hex & face_region
        if h == "boy":
            skin |= skin_hex
        else:
            dark_skin = color_mask(arr, SKIN[h][:1])
            mid_skin = color_mask(arr, SKIN[h][1:2])
            for k in ("hand", "off"):
                p = s.get(k)
                if p is None:
                    continue
                hx, hy = ax + p[0], ay + p[1]
                core = dark_skin & disc(shape, hx, hy, 4.5)
                skin |= core | (mid_skin & dilate(core, 1) & disc(shape, hx, hy, 4.5))
        if h == "boy":
            seed = hairish & box(shape, cx - 14, top, cx + 14, neck_y - 2)
            allowed = hairish & box(shape, cx - 21, top - 6, cx + 21, neck_y + 1)
            hair = flood(seed, allowed)
        else:
            hair = girl_hair(f, arr, ax, ay, hairish)
    hair &= ~skin
    if h == "boy":
        # the headband plate is gold trim shaded with legs hexes: keep the plate area out of the hair
        hair &= ~dilate(color_mask(arr, PARTS[h]["trim"]), 1)
        # headband plate: a solid block of legs/trim hexes inside the hair
        lg = color_mask(arr, PARTS[h]["legs"] + PARTS[h]["trim"])
        band = color_mask(arr, PARTS[h]["cape"] + PARTS[h]["trim"])
        for c in components(lg & dilate(hair, 1)):
            if c.sum() >= 5 and (dilate(c, 1) & band & ~c).any():
                hair &= ~dilate(c, 1) | ~lg
        # skin-hex speckles inside the hair (painterly highlights) belong to the hair
        if not f.tumble and s.get("eye") is not None:
            eye_y = ay + s["eye"][1]
            spk = skin & (nbcount(hair) >= 2) & box(shape, 0, 0, shape[1], eye_y - 3)
            skin &= ~spk
            hair |= spk
    # darks inside or rimming the hair take the hair ink
    dk = darks & ~skin
    for _ in range(2):
        add = dk & (nbcount(hair) >= 2)
        if not add.any():
            break
        hair |= add
    return skin, hair


def girl_hair(f, arr, ax, ay, hairish):
    """girl: hair hexes in a hair zone under the kasa brim (the hat, staff and boots share the browns)."""
    s, d = f.s, f.dir
    shape = arr.shape[:2]
    nx = ax + s["neck"][0]
    neck_y = ay + s["neck"][1]
    hip_y = ay + s["hip"][1]
    crown_y = ay + s["crown"][1]
    if d in ("s", "se"):
        zone = box(shape, nx - 17, crown_y + 3, nx + 17, neck_y + 12)
    elif d == "e":
        zone = box(shape, nx - 32, crown_y + 3, nx + 6, hip_y + 4) | box(shape, nx + 4, crown_y + 3, nx + 11, neck_y - 1)
    else:
        zone = box(shape, nx - 30, crown_y + 3, nx + 20, hip_y + 4)
    # below the brim: per column, under the lowest straw (trim) pixel of the hat + 1 row of brim shadow
    straw = color_mask(arr, PARTS["girl"]["trim"]) & box(shape, 0, 0, shape[1], neck_y + 2)
    below = np.zeros(shape, bool)
    for x in range(shape[1]):
        ys = np.nonzero(straw[:, x])[0]
        y0 = (ys[-1] + 2) if len(ys) else 0
        below[y0:, x] = True
    m = hairish & zone & below
    out = np.zeros(shape, bool)
    for c in components(m):
        ys = np.nonzero(c)[0]
        if c.sum() >= 5 and ys.max() >= crown_y + 12:
            out |= c
    return out


def remap_body(f, arr, skin, hair, skin_ramp, hair_ramp, hair_ink, skin_map=None):
    """recolour skin (by source index) and hair (by HAIR luminance index); hair rim outline -> hair_ink."""
    h = f.hero
    sm = skin_map or {c: min(i, len(skin_ramp) - 1) for i, c in enumerate(SKIN[h])}
    out = arr.copy()
    for c, idx in sm.items():
        m = skin & color_mask(arr, [c])
        out[m] = rgba(skin_ramp[idx])
    for c, idx in HAIR[h].items():
        m = hair & color_mask(arr, [c])
        out[m] = rgba(hair_ink if idx == "ink" else hair_ramp[idx])
    dk = hair & color_mask(arr, DARKS[h])
    out[dk] = rgba(hair_ink)
    out[hair & color_mask(arr, SKIN[h])] = rgba(hair_ramp[2])
    return out


# ----------------------------------------------------------------------------------------------- writers
def _atomic_png(img, path):
    tmp = path + ".tmp.png"
    img.save(tmp)
    os.replace(tmp, path)


def _atomic_json(obj, path, compact=False):
    tmp = path + ".tmp"
    with open(tmp, "w") as fh:
        if compact:
            json.dump(obj, fh, separators=(",", ":"))
        else:
            json.dump(obj, fh, indent=1)
        fh.write("\n")
    os.replace(tmp, path)


def write_sheet(race, hero, kind, src_js, arrs, cell, anchor, target_height):
    """assemble frames on the v5 grid (same columns/rows/order), write png + json atomically."""
    os.makedirs(OUT, exist_ok=True)
    W, H = cell
    cols, rows = src_js["columns"], src_js["rows"]
    sheet = np.zeros((rows * H, cols * W, 4), np.uint8)
    js = json.loads(json.dumps(src_js))
    stem = "%s-%s" % (hero, race) + ("" if kind == "move" else "-action")
    js["image"] = stem + ".png"
    js["cell"] = [W, H]
    js["anchor"] = list(anchor)
    js["target_height"] = target_height
    for fr, a in zip(js["frames"], arrs):
        r = js["anims"][fr["anim"]]["row"]
        c = fr["i"]
        fr["x"], fr["y"], fr["w"], fr["h"] = c * W, r * H, W, H
        sheet[r * H:(r + 1) * H, c * W:(c + 1) * W] = a
    sheet[sheet[:, :, 3] == 0] = 0
    js["palette"] = palette_of(sheet)
    _atomic_png(Image.fromarray(sheet), os.path.join(OUT, stem + ".png"))
    _atomic_json(js, os.path.join(OUT, stem + ".json"))
    return sheet, js


def write_sockets(race, hero, src_sk, anims_frames, base, target_height):
    d = os.path.join(OUT, "sockets")
    os.makedirs(d, exist_ok=True)
    sk = json.loads(json.dumps(src_sk))
    sk["target_height"] = target_height
    sk["race"] = race
    sk["kit_base"] = "v5_%s" % hero
    sk["base"] = base
    for name, frames in anims_frames.items():
        sk["anims"][name]["frames"] = frames
    path = os.path.join(d, "v5_%s_%s_sockets.json" % (hero, race))
    _atomic_json(sk, path, compact=True)
    return sk


def update_manifest(entries_by_id, drop_ids=()):
    path = os.path.join(OUT, "manifest.json")
    man = {"version": 1, "sets": []}
    if os.path.exists(path):
        man = json.load(open(path))
    sets = {s["id"]: s for s in man.get("sets", [])}
    for k in drop_ids:
        sets.pop(k, None)
    sets.update(entries_by_id)
    order = ["yomayu", "iwabe", "sagiri", "rillkin"]
    man["sets"] = sorted(sets.values(), key=lambda s: (order.index(s["race"]) if s["race"] in order else 9, s["hero"]))
    _atomic_json(man, path)
    return man


# ----------------------------------------------------------------------------------------------- checks
def check_sheet(race, hero, kind, src_js, js, sheet, arrs, src_frames, ramp_hexes, baseline_rule):
    errs = []
    for k in ("columns", "rows", "directions", "mirror"):
        if js[k] != src_js[k]:
            errs.append("%s differs" % k)
    if list(js["anims"].keys()) != list(src_js["anims"].keys()):
        errs.append("anim names/order differ")
    for k, a in src_js["anims"].items():
        if js["anims"][k] != a:
            errs.append("anim %s meta differs" % k)
    if [(f["anim"], f["i"]) for f in js["frames"]] != [(f["anim"], f["i"]) for f in src_js["frames"]]:
        errs.append("frame order differs")
    al = np.unique(sheet[:, :, 3])
    if not set(al.tolist()) <= {0, 255}:
        errs.append("semi-transparent alpha %s" % al.tolist())
    pal = set(js["palette"])
    for c in PART_HEXES[hero]:
        if c not in pal:
            errs.append("clothing hex %s missing" % c)
    for c in ramp_hexes:
        if c in PART_HEXES[hero]:
            errs.append("race hex %s equals a clothing hex" % c)
    if len(pal) > 48:
        errs.append("%d colours > 48" % len(pal))
    # clothing drift: no colour within distance 6 of a clothing hex unless it is that hex
    P = np.array([rgb(c) for c in PART_HEXES[hero]], int)
    for c in pal:
        if c in PART_HEXES[hero]:
            continue
        dmin = np.abs(P - np.array(rgb(c))).sum(axis=1).min()
        if dmin <= 6:
            errs.append("colour %s drifts near a clothing hex" % c)
    # feet on the anchor line
    W, H = js["cell"]
    ay = js["anchor"][1]
    for f, a in zip(src_frames, arrs):
        b = bottom_y(a)
        sb = bottom_y(f.src)
        want = baseline_rule(f, sb - f.src_anchor[1] + ay if sb is not None else None)
        if want is not None and b != want:
            errs.append("%s#%d bottom %s != %s" % (f.anim, f.i, b, want))
        # nothing touching the cell edge (clipping)
        # nothing touching a cell edge (clipping), unless the v5 frame already touched that edge
        al_ = a[:, :, 3] > 0
        sl = f.src[:, :, 3] > 0
        for name, now, was in (("top", al_[0].any(), sl[0].any()), ("left", al_[:, 0].any(), sl[:, 0].any()),
                               ("right", al_[:, -1].any(), sl[:, -1].any())):
            if now and not was:
                errs.append("%s#%d touches cell %s edge" % (f.anim, f.i, name))
    return errs
