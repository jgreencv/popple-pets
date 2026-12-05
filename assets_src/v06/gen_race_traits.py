#!/usr/bin/env python3
"""Race trait overlays: the silhouette pieces that make a non-Hunfolk hero read as their race on the shared sheet.

  python3 assets_src/v06/gen_sockets.py && python3 assets_src/v06/gen_race_traits.py [preview.png]

Writes assets/sprites/v06/race_traits.png and data/visuals/race_traits.json (same layer format as class_kits.json,
keyed by race id). Pieces sit on the head and hip sockets, so they survive a new or taller hero sheet.
  sagiri : two back-swept crown plumes and an eye stripe (heron)
  rillkin: round ears, whiskers and a comma tail at the hip (otter)
  iwabe  : moss mantle on the shoulders, a moss tuft, a straw rope belt (stone and moss)
  yomayu : thin outward-curling antennae (not ear-like), a ruff, a folded wing-cloak on the back (lantern moth)
Not possible as overlays: Sagiri height, Rillkin smallness, Iwabe width. Those need their own sheets.
"""
import json, os, sys
from pix import *

RACES = ["sagiri", "rillkin", "iwabe", "yomayu"]
SLOTS = {
    "body_b": (False, "back", 4), "body_f": (True, "back", 14),
    "hip_b": (False, "hip", 3), "hip_f": (True, "hip", 13),
    "head_b": (False, "crown", 5), "head_f": (True, "crown", 32),
}


class Set:
    def __init__(self):
        self.layers = {}

    def lay(self, slot):
        if slot not in self.layers:
            f, fo, z = SLOTS[slot]
            self.layers[slot] = Layer(tier=1, front=f, held=False, follow=fo, z=z, float=False)
        return self.layers[slot]


def A(p, dx=0, dy=0):
    return (p[0] + dx, p[1] + dy)


def mid(a, b, t=0.5):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def plume(P, base, pts, r):
    """A feather along pts (relative to base), wide in the middle."""
    path = [A(base, *p) for p in pts]
    P.path(path, r[1], 3)
    P.path(path, r[2], 2)
    P.path(path[1:], r[3], 1)
    return P


def sagiri(K, S, v):
    r, dk = ramp("slate"), ramp("slate")[0]
    cr = S["crown"]
    if v == "side":
        K.lay("head_f").add(plume(Piece(), A(cr, -2, 2), [(0, 0), (-5, -5), (-12, -6), (-19, -2), (-23, 5)], r))
        K.lay("head_f").add(plume(Piece(), A(cr, -4, 5), [(0, 0), (-6, -2), (-12, 1), (-16, 7)], r))
    else:
        s = 1 if v == "front" else -1
        K.lay("head_f").add(plume(Piece(), A(cr, 2 * s, 3), [(0, 0), (3 * s, -7), (9 * s, -11), (16 * s, -9), (20 * s, -3)], r))
        K.lay("head_f").add(plume(Piece(), A(cr, -1 * s, 3), [(0, 0), (-1 * s, -7), (3 * s, -12), (9 * s, -14)], r))
    e = S.get("eye")
    if e:
        P = Piece()
        if v == "side":
            P.rect(e[0] - 9, e[1], e[0] - 3, e[1] + 1, dk)
            P.rect(e[0] - 11, e[1] - 1, e[0] - 8, e[1], dk)
        else:
            for sg in (-1, 1):
                P.rect(e[0] + sg * 6, e[1], e[0] + sg * 9, e[1] + 1, dk)
                P.rect(e[0] + sg * 9, e[1] - 1, e[0] + sg * 11, e[1], dk)
        K.lay("head_f").add(P, outline=False)


def rillkin(K, S, v):
    r, pk = ramp("teal"), ramp("pink")
    for nm in ("ear_l", "ear_r"):
        if v == "side" and nm == "ear_r":
            continue
        c = A(S[nm], 0, 1) if v != "side" else A(S["ear_l"], 1, 0)
        P = Piece()
        P.ell(c, 3, 3, r[1])
        P.ell(A(c, 0, -1), 2, 2, r[2])
        if v != "back":
            P.ell(A(c, 0, 0), 1, 2, pk[2])
        K.lay("head_f").add(P)
    e = S.get("eye")
    if e:
        P = Piece()
        w = ramp("cream")[3]
        sides = (1,) if v == "side" else (-1, 1)
        for sg in sides:
            x = e[0] + sg * (7 if v != "side" else 3)
            P.line((x, e[1] + 4), (x + sg * 6, e[1] + 2), w)
            P.line((x, e[1] + 6), (x + sg * 6, e[1] + 7), w)
        K.lay("head_f").add(P, outline=False)
    t = S["tail"]
    P = Piece()
    if v == "front":
        pts = [A(t, 6, -2), A(t, 16, 2), A(t, 22, 10), A(t, 22, 19), A(t, 17, 25), A(t, 11, 24)]
        slot = "hip_b"
    elif v == "side":
        pts = [A(t, 2, -2), A(t, -8, 2), A(t, -15, 9), A(t, -17, 18), A(t, -13, 25), A(t, -7, 24)]
        slot = "hip_b"
    else:
        pts = [A(t, 0, -4), A(t, 2, 6), A(t, 7, 14), A(t, 13, 20), A(t, 19, 20), A(t, 22, 14)]
        slot = "hip_f"
    for i in range(len(pts) - 1):
        P.line(pts[i], pts[i + 1], r[1], 8 - i)
    for i in range(len(pts) - 1):
        P.line(A(pts[i], 0, -1), A(pts[i + 1], 0, -1), r[2], max(2, 6 - i))
    P.line(A(pts[0], 0, -2), A(pts[2], 0, -2), r[3], 1)
    K.lay(slot).add(P)


def iwabe(K, S, v):
    m, st, sw = ramp("moss"), ramp("stone"), ramp("straw")
    shs = {"front": [S["sh_l"], S["sh_r"]], "back": [S["sh_l"], S["sh_r"]], "side": [mid(S["sh_l"], S["sh_r"])]}[v]
    for i, c in enumerate(shs):
        s = -1 if i == 0 else 1
        if v == "side":
            s = -1
        P = Piece()
        P.ell(A(c, s * 1, 0), 6, 3, m[0])
        P.ell(A(c, s * 2, -1), 4, 3, m[1])
        P.ell(A(c, s * 1, -2), 3, 1, m[2])
        for dx, dy in ((-3, -3), (1, -4), (4, -1), (-1, 0)):
            P.px(c[0] + dx * s, c[1] + dy, m[3])
        P.rect(c[0] + s * 4, c[1] + 3, c[0] + s * 5, c[1] + 6, m[1])  # a hanging strand
        P.rect(c[0] - s * 2, c[1] + 4, c[0] - s * 2, c[1] + 7, m[2])
        K.lay("body_f").add(P)
    cr = S["crown"]
    P = Piece()
    P.ell(A(cr, 0, 2), 6, 3, m[1])
    P.ell(A(cr, -1, 1), 4, 2, m[2])
    P.px(cr[0] - 2, cr[1], m[3]).px(cr[0] + 2, cr[1] + 1, m[3])
    P.line(A(cr, 1, 0), A(cr, 2, -5), m[2])
    P.poly([A(cr, 2, -5), A(cr, 6, -8), A(cr, 5, -4)], m[3])
    P.poly([A(cr, 2, -4), A(cr, -2, -8), A(cr, -1, -4)], m[2])
    K.lay("head_f").add(P)
    hl, hr, hp = S["hip_l"], S["hip_r"], S["hip"]
    P = Piece()
    y = hp[1] - 4
    x0, x1 = hl[0] + 1, hr[0] - 1
    P.rect(x0, y, x1, y + 2, sw[2])
    for x in range(int(x0), int(x1) + 1, 3):
        P.line((x, y + 2), (x + 2, y), sw[0])
        P.px(x + 1, y, sw[3])
    K.lay("hip_f").add(P)
    P = Piece()
    k = A(hp, (x0 - hp[0]) + 4 if v != "side" else 6, -3)
    P.ell(k, 2, 2, sw[2])
    P.line(A(k, -1, 2), A(k, -3, 10), sw[2], 2)
    P.line(A(k, 1, 2), A(k, 2, 9), sw[1], 2)
    P.px(k[0] - 3, k[1] + 11, sw[3]).px(k[0] + 2, k[1] + 10, sw[3])
    K.lay("hip_f").add(P)


def yomayu(K, S, v):
    l, c = ramp("lav"), ramp("cream")
    cr = S["crown"]
    if v == "side":
        ants = [[(0, 3), (-2, -5), (-7, -10), (-12, -9), (-13, -5), (-10, -4)], [(3, 3), (5, -5), (9, -9), (13, -7), (12, -3)]]
    else:
        ants = [[(-3, 3), (-5, -4), (-10, -9), (-15, -8), (-16, -4), (-13, -3)], [(3, 3), (5, -4), (10, -9), (15, -8), (16, -4), (13, -3)]]
    for a in ants:
        P = Piece()
        P.path([A(cr, *p) for p in a], c[3], 1)
        e = A(cr, *a[-1])
        P.rect(e[0] - 1, e[1] - 1, e[0], e[1], l[3])
        K.lay("head_f").add(P)
    nk, sl, sr = S["neck"], S["sh_l"], S["sh_r"]
    x0, x1 = (sl[0] + 5, sr[0] - 5) if v != "side" else (nk[0] - 7, nk[0] + 7)
    P = Piece()
    i = 0
    x = x0
    while x <= x1:
        P.ell((x, nk[1] + 3 + (i % 2)), 3, 3, c[3] if i % 2 else c[2])
        x += 4
        i += 1
    P.rect(x0, nk[1] + 1, x1, nk[1] + 2, c[3])
    K.lay("body_f").add(P)
    # the folded wing-cloak
    hl, hr = S["hip_l"], S["hip_r"]
    bk = S["back"]
    if v == "back":
        for sg, sh, hpx in ((-1, sl, hl), (1, sr, hr)):
            P = Piece()
            top = (bk[0] + sg * 1, nk[1] + 5)
            pts = [top, A(sh, sg * 2, 2), A(hpx, sg * 6, 2), (hpx[0] + sg * 3, -24), (bk[0] + sg * 2, -16), (bk[0] + sg * 1, -34)]
            P.poly(pts, l[1])
            P.poly([A(top, sg * 2, 3), A(sh, 0, 4), A(hpx, sg * 3, 0), (hpx[0] + sg * 1, -28), (bk[0] + sg * 4, -30)], l[2])
            P.line(A(top, sg * 3, 4), (bk[0] + sg * 6, -30), l[3])
            e = (bk[0] + sg * 9, bk[1] + 14)
            P.ell(e, 3, 3, c[3])
            P.ell(e, 1, 1, l[0])
            K.lay("body_f").add(P)
    elif v == "front":
        for sg, sh, hpx in ((-1, sl, hl), (1, sr, hr)):
            P = Piece()
            P.poly([A(sh, -sg * 2, 2), A(hpx, sg * 9, -2), (hpx[0] + sg * 10, -30), (hpx[0] + sg * 5, -20), A(hpx, sg * 2, 6)], l[1])
            P.poly([A(sh, 0, 6), A(hpx, sg * 7, 0), (hpx[0] + sg * 8, -30), (hpx[0] + sg * 5, -26)], l[2])
            P.ell((hpx[0] + sg * 7, hpx[1] + 6), 2, 2, c[3])
            K.lay("body_b").add(P)
    else:
        P = Piece()
        P.poly([A(bk, 0, -4), A(bk, -8, 6), A(bk, -13, 24), (bk[0] - 12, -22), (bk[0] - 5, -18), A(bk, 3, 18)], l[1])
        P.poly([A(bk, -2, 0), A(bk, -7, 8), A(bk, -11, 24), (bk[0] - 9, -26), A(bk, -4, 22)], l[2])
        P.ell(A(bk, -8, 18), 2, 2, c[3])
        K.lay("body_b").add(P)


DRAW = {"sagiri": sagiri, "rillkin": rillkin, "iwabe": iwabe, "yomayu": yomayu}


def build(race, hero, d, S):
    K = Set()
    DRAW[race](K, S, view(d))
    return [K.layers[k] for k in sorted(K.layers, key=lambda k: SLOTS[k][2])]


def main():
    atlas = Atlas(512)
    out = {"image": "res://assets/sprites/v06/race_traits.png", "kits": {}}
    built = {}
    for hero, cfg in heroes_cfg().items():
        socks = load_sockets(cfg)
        for race in RACES:
            for d, S in socks.items():
                layers = build(race, hero, d, S)
                built[(hero, race, d)] = layers
                out["kits"].setdefault(race, {}).setdefault(hero, {})[d] = [e for e in (atlas.put(l) for l in layers) if e]
    size = atlas.save(os.path.join(ROOT, "assets/sprites/v06/race_traits.png"))
    with open(os.path.join(ROOT, "data/visuals/race_traits.json"), "w") as fh:
        json.dump(out, fh, separators=(",", ":"))
    print("race_traits.png", size, "layers", len(atlas.items))
    if len(sys.argv) > 1:
        preview(built, sys.argv[1])


def preview(built, path, dirs=("s", "se", "e", "ne", "n"), scale=3):
    from PIL import Image
    cw, ch = 96, 124
    heroes = heroes_cfg()
    sheet = Image.new("RGBA", (len(dirs) * len(heroes) * cw, len(RACES) * ch), (58, 62, 74, 255))
    for row, race in enumerate(RACES):
        col = 0
        for hero, cfg in heroes.items():
            for d in dirs:
                body, anc = idle_frame(cfg, d)
                cell = Image.new("RGBA", (W, H), (0, 0, 0, 0))
                ls = sorted(built[(hero, race, d)], key=lambda l: l.meta["z"])
                for l in ls:
                    if not l.meta["front"]:
                        cell.alpha_composite(l.img)
                cell.alpha_composite(body, (OX - anc[0], OY - anc[1]))
                for l in ls:
                    if l.meta["front"]:
                        cell.alpha_composite(l.img)
                sheet.alpha_composite(cell.crop((OX - cw // 2, OY - ch + 6, OX + cw // 2, OY + 6)), (col * cw, row * ch))
                col += 1
    sheet = sheet.resize((sheet.width * scale, sheet.height * scale), Image.NEAREST)
    sheet.save(path)
    print("preview", path, sheet.size)


if __name__ == "__main__":
    main()
