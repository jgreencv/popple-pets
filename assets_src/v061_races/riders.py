"""Race riders on the three mounts: assets/sprites/v6/<mount>-ride-<hero>.png/.json ->
assets/sprites/v061/mounts/<mount>-ride-<hero>-<race>.png/.json.

The v6 ridden sheets are a requantized composite (mount + v5 hero in one palette; the plain mount sheet is
drawn differently, so a diff against it finds nothing), so the rider is found by place, not by colour:

  rider mask = a column band round the rider anchor (x +- 14, from the top of the cell down to the seat,
  rider_anchor y + 4); per-sheet/facing overrides in rider_masks.json {mount: {dir: [dx0, dx1, dy0, dy1]}}.

Inside it, ADDITIVE race ops only (nothing is moved, no hole is cut into the mount):
  - head found from the face (topmost skin-like cluster near the rider x; hair-like centroid in back views);
  - skin-like and hair-like pixels in the head box recoloured to the race ramps by brightness;
  - race parts drawn at the crown / neck / shoulders: Sagiri plumes, Rillkin ears, Iwabe moss tuft + straw
    mantle, Yomayu antennae + ruff. A part pixel only lands on a transparent pixel or inside the rider mask.
The cell is padded at the TOP only when a part would clip (cell h += pad, anchor y += pad; rider_anchor is
anchor-relative and stays). Not done (see report): Sagiri neck +4, Iwabe torso widening, tails / wing cloaks
draped over the rump (they would cover mount pixels), Rillkin scale.

usage: python3 riders.py [mount ...]   (default: all three)
"""
import copy
import json
import os
import sys

import numpy as np
from PIL import Image

import common as C
import iwabe
import rillkin
import sagiri
import yomayu

V6 = os.path.join(C.ROOT, "assets", "sprites", "v6")
OUTM = os.path.join(C.OUT, "mounts")
MOUNTS = ["akarima", "whalesy", "kazetsuru"]
RACES = ["sagiri", "rillkin", "iwabe", "yomayu"]
HEROES = ["boy", "girl"]
PAD = 16
BAND = 14
MASKS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "rider_masks.json")

RAMPS = {
    "sagiri": dict(skin=sagiri.SKIN_R, hair=sagiri.HAIR_R, ink=sagiri.INK),
    "rillkin": dict(skin=rillkin.CREAM, hair=rillkin.FUR, ink=rillkin.INK),
    "iwabe": dict(skin=iwabe.GRANITE[1:], hair=iwabe.MOSS, ink=iwabe.INK),
    "yomayu": dict(skin=yomayu.SKIN_R, hair=yomayu.HAIR_R, ink=yomayu.INK),
}


def overrides():
    if os.path.exists(MASKS):
        return json.load(open(MASKS))
    return {}


# ------------------------------------------------------------------------------------------ classify
def _rgb(a):
    return a[:, :, 0].astype(int), a[:, :, 1].astype(int), a[:, :, 2].astype(int)


def skin_like(a):
    r, g, b = _rgb(a)
    op = a[:, :, 3] > 0
    return op & (r >= 195) & (r > g) & (g > b) & (g >= 135) & ((r - b) >= 35) & ((r - b) * 100 <= 48 * r) & \
        ((g - b) * 100 >= 25 * np.maximum(1, r - b)) & ((g - b) * 100 <= 45 * np.maximum(1, r - b))


def hair_like(a):
    r, g, b = _rgb(a)
    op = a[:, :, 3] > 0
    lum = (r * 3 + g * 6 + b) // 10
    rb = np.maximum(1, r - b)
    return op & (r > g) & (g >= b) & (r - b >= 25) & (lum >= 45) & (lum < 140) & ((g - b) * 100 >= 28 * rb) & \
        ((g - b) * 100 <= 80 * rb)


def by_lum(a, m, ramp):
    """recolour mask m to ramp by brightness rank (darkest third -> ramp[0] ...)."""
    if not m.any():
        return
    r, g, b = _rgb(a)
    lum = r * 3 + g * 6 + b
    v = lum[m]
    n = len(ramp)
    qs = [np.percentile(v, 100.0 * (k + 1) / n) for k in range(n - 1)]
    for y, x in zip(*np.nonzero(m)):
        k = sum(1 for q in qs if lum[y, x] > q)
        a[y, x] = C.rgba(ramp[k])


# ------------------------------------------------------------------------------------------ head
def find_head(a, px, py, top_lim, d, hero="boy"):
    """face centre (cx, cy), crown row. px, py = rider seat point (cell px)."""
    H, W = a.shape[:2]
    op = a[:, :, 3] > 0
    x0, x1 = max(0, px - 10), min(W, px + 11)
    cols = op[:py, x0:x1]
    rows = np.nonzero(cols.any(axis=1))[0]
    if not len(rows):
        return None
    top = max(int(rows.min()), top_lim)
    zone = C.box((H, W), px - 13, top + 12, px + 14, min(py, top + 36))
    sk = skin_like(a) & zone
    face = None
    if d != "n":
        comps = [c for c in C.components(sk) if c.sum() >= 6]
        if comps:
            # the face: the skin cluster nearest the expected face row (hands sit lower, the hat higher)
            exp = top + (22 if hero == "boy" else 28)
            comps.sort(key=lambda c: abs(np.nonzero(c)[0].mean() - exp) - 0.05 * c.sum())
            face = comps[0]
    if face is not None:
        ys, xs = np.nonzero(face)
        cx, cy = int(round(xs.mean())), int(round(ys.mean()))
    else:
        hr = hair_like(a) & C.box((H, W), px - 12, top, px + 13, min(py, top + 24))
        if hr.sum() >= 6:
            ys, xs = np.nonzero(hr)
            cx, cy = int(round(xs.mean())), int(round(np.percentile(ys, 60)))
        else:
            cx, cy = px, top + (20 if hero == "boy" else 26)
    crown_cols = op[:cy, max(0, cx - 5):cx + 6]
    cr = np.nonzero(crown_cols.any(axis=1))[0]
    crown = int(cr.min()) if len(cr) else cy - 12
    lo, hi = (16, 26) if hero == "boy" else (22, 36)
    if not lo <= cy - crown <= hi:  # wrong cluster (hands, wing, hat): the face sits a head under the crown
        crown = top
        xs = np.nonzero(op[top:top + 4, max(0, px - 10):px + 11].any(axis=0))[0]
        cx = int(round(px - 10 + xs.mean())) if len(xs) else px
        cy = crown + (21 if hero == "boy" else 30)
    return cx, cy, crown, top


# ------------------------------------------------------------------------------------------ parts
def parts(race, hero, d, cx, cy, crown, shape):
    """the race part layer (outlined) for one rider head. Coordinates are cell px."""
    cv = C.Canvas(shape, (0, 0))
    ink = RAMPS[race]["ink"]
    back = {"e": -1, "s": 0, "n": 0}[d]
    hat = hero == "girl"
    # the girl's crown is the hat tip: parts come out of the hat band instead
    hy = cy - 11 if hat else crown + 2
    if race == "sagiri":
        P = sagiri.PLUME
        if hat and d != "n":  # out of the hat's back edge, sweeping back
            fan = [(-9, -6), (-10, -2), (-8, 2)]
            ox = cx - 9
            hy = cy - 8
        elif back:
            fan = [(-9, -6), (-10, -2), (-8, 2)]
            ox = cx + 2
        else:
            fan = [(-6, -9), (0, -11), (6, -9)]
            ox = cx
        for dx, dy in fan:
            x0, y0 = ox, hy
            x1, y1 = ox + dx, hy + dy
            cv.line((x0, y0), (x1, y1), P[1])
            cv.line((x0 + (1 if dx < 0 else -1 if dx > 0 else 0), y0), ((x0 + x1) / 2.0, (y0 + y1) / 2.0), P[2])
    elif race == "rillkin":
        F = rillkin.FUR
        ears = ([(-6, 0), (6, 0)] if not hat else [(-11, 0), (11, 0)]) if not back else [(1, 0)]
        ey = (cy - 12) if hat else crown + 2
        for dx, dy in ears:
            cv.ell(cx + dx, ey + dy, 2, 2, F[1])
            if d != "n":
                cv.px(cx + dx, ey + dy, rillkin.EAR_IN)
    elif race == "iwabe":
        M = iwabe.MOSS
        S = iwabe.STRAW
        ty = (cy - 12) if hat else crown + 1
        cv.ell(cx + (2 * back), ty, 3, 2, M[1])
        cv.px(cx + (2 * back), ty - 1, M[2])
        cv.px(cx + (2 * back) + 1, ty - 2, iwabe.FLOWER)
        # straw mantle fringe across the shoulders
        sy = cy + (11 if hat else 9)
        for y in range(sy, sy + 6):
            w = 12 + (y - sy) * 1.0
            for x in range(int(cx - w), int(cx + w) + 1):
                if y == sy + 5 and x % 2:
                    continue  # ragged straw ends
                col = S[1] if (x % 2 == 0) else S[2]
                if y <= sy + 1:
                    col = M[1] if (x + y) % 3 else M[2]
                if y >= sy + 4:
                    col = S[0] if x % 2 == 0 else S[1]
                cv.px(x, y, col)
    elif race == "yomayu":
        A = yomayu.ANT
        ay_ = (cy - 12) if hat else crown + 1
        if hat and d != "n":
            ay_ = cy - 9
            pairs = [(cx - 9, -6, -8)] if back else [(cx - 9, -6, -8), (cx + 9, 6, -8)]
        elif back:
            pairs = [(cx + 1, -7, -8)]
        else:
            pairs = [(cx - 2, -5, -8), (cx + 2, 5, -8)]
        for x0, dx, dy in pairs:
            pts = [(x0, ay_), (x0 + dx * 0.4, ay_ + dy * 0.6), (x0 + dx, ay_ + dy)]
            cv.path(pts, A[0])
            cv.px(x0 + dx, ay_ + dy, A[1])
        R = yomayu.RUFF
        ry = cy + (9 if hat else 7)
        cv.ell(cx, ry, 7, 1, R[1])
        for x in range(cx - 6, cx + 7, 2):
            cv.px(x, ry + 1, R[0])
    return C.outlined(cv.arr(), ink)


# ------------------------------------------------------------------------------------------ sheet
def build(mount, hero, race, ov):
    rj = json.load(open(os.path.join(V6, "%s-ride-%s.json" % (mount, hero))))
    img = np.array(Image.open(os.path.join(V6, rj["image"])).convert("RGBA"))
    w, h = rj["cell"]
    ax, ay = rj["anchor"]
    out_frames = []
    masks = []
    # one head position per facing, found on that facing's first frame and carried along with the rider anchor
    # (no per-frame detection: parts would jitter); overrides: rider_masks.json "head" {mount: {hero: {dir:
    # [cx, cy, crown] relative to the rider anchor}}}
    heads, heads0 = {}, {}
    for an in rj["anims"]:
        d = an.rsplit("_", 1)[1]
        k = rj["anims"][an]["frames"][0]
        fr = rj["frames"][k]
        a = img[fr["y"]:fr["y"] + fr["h"], fr["x"]:fr["x"] + fr["w"]]
        rx, ry = rj["rider_anchor"][an][0]
        pa = np.zeros((h + PAD, w, 4), np.uint8)
        pa[PAD:] = a
        hh = ov.get("head", {}).get(mount, {}).get(hero, {})
        hov = hh.get(an) or hh.get(d)
        heads[an] = find_head(pa, ax + rx, PAD + ay + ry, PAD, d, hero)
        if hov and heads[an]:  # [dx from the rider anchor, face rows under the crown]
            cr = heads[an][2]
            heads[an] = (ax + rx + hov[0], cr + hov[1], cr, heads[an][3])
        heads0[an] = (rx, ry)
    # back view: no face to find; the head centre sits as far under the crown as in the front view
    for an in list(heads):
        d = an.rsplit("_", 1)
        if d[1] != "n" or ov.get("head", {}).get(mount, {}).get(hero, {}).get("n"):
            continue
        fs = heads.get(d[0] + "_s")
        cn = heads[an]
        if fs and cn:
            heads[an] = (cn[0], cn[2] + (fs[1] - fs[2]), cn[2], cn[3])
    for fr in rj["frames"]:
        a = img[fr["y"]:fr["y"] + fr["h"], fr["x"]:fr["x"] + fr["w"]].copy()
        an, i = fr["anim"], fr["i"]
        d = an.rsplit("_", 1)[1]
        rx, ry = rj["rider_anchor"][an][i]
        px, py = ax + rx, ay + ry
        bw = BAND + (4 if hero == "girl" else 0)  # her hair falls wider
        o = ov.get(mount, {}).get(d, [-bw, bw, -999, 4])
        pa = np.zeros((h + PAD, w, 4), np.uint8)
        pa[PAD:] = a
        band = C.box(pa.shape[:2], px + o[0], max(0, PAD + py + o[2]), px + o[1] + 1, PAD + py + o[3] + 1)
        hd = heads[an]
        if hd is not None:
            dx_, dy_ = rx - heads0[an][0], ry - heads0[an][1]
            hd = (hd[0] + dx_, hd[1] + dy_, hd[2] + dy_, hd[3] + dy_)
            # snap to this frame's actual crown (the rider anchor does not follow every head bob)
            opc = pa[:, max(0, hd[0] - 4):hd[0] + 5, 3] > 0
            lo, hi = max(0, hd[2] - 5), min(pa.shape[0], hd[2] + 6)
            rows_ = np.nonzero(opc[lo:hi].any(axis=1))[0]
            if len(rows_):
                sh = int(rows_.min()) + lo - hd[2]
                hd = (hd[0], hd[1] + sh, hd[2] + sh, hd[3] + sh)
        res = pa.copy()
        if hd is not None:
            cx, cy, crown, top = hd
            R = RAMPS[race]
            sk = skin_like(pa) & C.box(pa.shape[:2], cx - 11, cy - 8, cx + 12, cy + 7) & band
            r_, g_, b_ = _rgb(pa)
            lum = (r_ * 3 + g_ * 6 + b_) // 10
            red = (r_ - g_) * 100 > 55 * np.maximum(1, r_)
            pink = (b_ > g_) & (r_ > b_)
            loose = (pa[:, :, 3] > 0) & (lum >= 40) & (lum < 140) & ~red & ~pink & ~skin_like(pa)
            if hero == "boy":  # hair: above the face every mid-tone that is not band (red) or plate (gold)
                hb = C.box(pa.shape[:2], cx - 13, crown, cx + 14, cy + (6 if d == "n" else -3))
                hr_top = loose & hb & band
                hb = C.box(pa.shape[:2], cx - 13, cy - 3, cx + 14, cy + 4)
            else:  # under the hat: the locks beside and below the face (the straw hat shares hair browns)
                # only the locks framing the face (s/e): lower down the requantized hair, cape and dress share
                # colours and a recolour came out as streaks (tried); the back view keeps v6 hair
                hb = C.box(pa.shape[:2], cx - 12, cy - 4, cx + 13, cy + 8) if d != "n" else np.zeros(pa.shape[:2], bool)
                hr_top = loose & hb & band & ~C.box(pa.shape[:2], cx - 6, cy - 3, cx + 7, cy + 7)
            hr = hair_like(pa) & hb & band & ~sk
            hr |= hr_top
            for c in C.components(hr):
                if c.sum() < 6:
                    hr &= ~c  # lone specks in the clothes are not hair
            by_lum(res, hr, R["hair"])
            by_lum(res, sk, R["skin"])
            lay = parts(race, hero, d, cx, cy, crown, pa.shape)
            ok = (pa[:, :, 3] == 0) | band
            if hero == "girl":  # anywhere in the band but the face
                ok = (pa[:, :, 3] == 0) | (band & ~C.box(pa.shape[:2], cx - 6, cy - 5, cx + 7, cy + 6))
            m = (lay[:, :, 3] > 0) & ok
            res[m] = lay[m]
            if os.environ.get("RIDERS_MARK"):
                res[cy, cx] = (255, 0, 255, 255)
                res[crown, cx] = (0, 255, 255, 255)
        # contract: nothing outside the rider band changes, except parts on transparent pixels
        outside = ~band & (pa[:, :, 3] > 0)
        assert (res[outside] == pa[outside]).all(), (mount, hero, race, an, i)
        out_frames.append(res)
        masks.append(band)
    need = 0
    for r in out_frames:
        rows = np.nonzero((r[:, :, 3] > 0).any(axis=1))[0]
        if len(rows):
            need = max(need, PAD - int(rows.min()))
    need = max(0, need) + (1 if need > 0 else 0)
    cut = PAD - need
    nh = h + need
    sheet = np.zeros((rj["rows"] * nh, rj["columns"] * w, 4), np.uint8)
    js = copy.deepcopy(rj)
    for k, (fr, r) in enumerate(zip(rj["frames"], out_frames)):
        col, row = fr["x"] // w, fr["y"] // h
        sheet[row * nh:(row + 1) * nh, col * w:(col + 1) * w] = r[cut:]
        js["frames"][k]["y"] = row * nh
        js["frames"][k]["h"] = nh
    stem = "%s-ride-%s-%s" % (mount, hero, race)
    js["image"] = stem + ".png"
    js["cell"] = [w, nh]
    js["anchor"] = [ax, ay + need]
    js["race"] = race
    js["top_pad"] = need
    js["source_sheet"] = "sprites/v6/%s-ride-%s.png" % (mount, hero)
    js["palette"] = C.palette_of(sheet)
    js["title"] = rj.get("title", "") + " / " + race
    js["note"] = ("race rider: additive race ops inside the rider band only (riders.py); cell padded at the top by "
                  "top_pad px, anchor y += top_pad, rider_anchor unchanged (anchor-relative).")
    # checks
    assert list(js["anims"].keys()) == list(rj["anims"].keys())
    assert len(js["frames"]) == len(rj["frames"])
    assert ((sheet[:, :, 3] == 0) | (sheet[:, :, 3] == 255)).all()
    os.makedirs(OUTM, exist_ok=True)
    tmp = os.path.join(OUTM, "." + stem + ".tmp.png")
    Image.fromarray(sheet).save(tmp)
    os.replace(tmp, os.path.join(OUTM, stem + ".png"))
    tmpj = os.path.join(OUTM, "." + stem + ".tmp.json")
    with open(tmpj, "w") as fh:
        json.dump(js, fh, indent=1)
    os.replace(tmpj, os.path.join(OUTM, stem + ".json"))
    return js, out_frames, masks, need


def update_manifest(rows):
    path = os.path.join(C.OUT, "manifest.json")
    man = json.load(open(path))
    cur = {(r["mount"], r["hero"], r["race"]): r for r in man.get("riders", [])}
    for r in rows:
        cur[(r["mount"], r["hero"], r["race"])] = r
    man["riders"] = sorted(cur.values(), key=lambda r: (MOUNTS.index(r["mount"]), r["hero"], RACES.index(r["race"])))
    tmp = path + ".tmp"
    with open(tmp, "w") as fh:
        json.dump(man, fh, indent=1)
    os.replace(tmp, path)


def contact(mount, results, out):
    """riders-<mount>.png: per hero row, s/e/n frame 0 of the v6 original, then each race (mask tinted on
    the first race only), 2x."""
    tiles = []
    for hero in HEROES:
        rj = json.load(open(os.path.join(V6, "%s-ride-%s.json" % (mount, hero))))
        img = np.array(Image.open(os.path.join(V6, rj["image"])).convert("RGBA"))
        row = []
        for d in "sen":
            an = [k for k in rj["anims"] if k.endswith("_" + d)][0]
            k = rj["anims"][an]["frames"][0]
            fr = rj["frames"][k]
            a = img[fr["y"]:fr["y"] + fr["h"], fr["x"]:fr["x"] + fr["w"]]
            a = np.concatenate([np.zeros((PAD, a.shape[1], 4), np.uint8), a], 0)
            ov = a.copy()
            js, frames, masks, need = results[(hero, RACES[0])]
            mk = masks[k]
            ov[mk & (ov[:, :, 3] > 0)] = (ov[mk & (ov[:, :, 3] > 0)] // 2 + np.array([127, 0, 127, 127])).astype(np.uint8)
            cells = [a, ov]
            for race in RACES:
                js, frames, masks, need = results[(hero, race)]
                cells.append(frames[k])
            row.append(np.concatenate(cells, 1))
        tiles.append(np.concatenate(row, 1))
    a = np.concatenate(tiles, 0)
    im = Image.fromarray(a)
    bg = Image.new("RGBA", im.size, (118, 116, 128, 255))
    bg.alpha_composite(im)
    bg = bg.resize((im.size[0] * 2, im.size[1] * 2), Image.NEAREST)
    bg.save(out)


def main(argv):
    mounts = [m for m in argv if m in MOUNTS] or MOUNTS
    ov = overrides()
    scratch = os.environ.get("RIDERS_CONTACT")
    rows = []
    for mount in mounts:
        results = {}
        for hero in HEROES:
            for race in RACES:
                js, frames, masks, need = build(mount, hero, race, ov)
                results[(hero, race)] = (js, frames, masks, need)
                rows.append({"mount": mount, "hero": hero, "race": race,
                             "sheet": "mounts/%s-ride-%s-%s.png" % (mount, hero, race), "status": "stand-in"
                             if race == "rillkin" else "draft"})
                print("  %s %s %s: cell %s pad %d" % (mount, hero, race, js["cell"], need))
        if scratch:
            contact(mount, results, os.path.join(scratch, "riders-%s.png" % mount))
    update_manifest(rows)
    print("ok")


if __name__ == "__main__":
    main(sys.argv[1:])
