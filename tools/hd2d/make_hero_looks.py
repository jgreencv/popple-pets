#!/usr/bin/env python3
"""HD-2D character creator art for the 30 px hero sheet (assets/sprites/hd2d/hero-boy.png).

Writes, next to the sheet:
  hero-boy-look.png      a mask in the sheet's layout: R = hair, G = skin. The sprite shader recolours those pixels
                         to the chosen hair and skin colours, keeping their light and shade.
  hero-boy-hair-N.png    one overlay per hairstyle (N = 1..7; style 0 is the drawn hair), in the sheet's layout,
                         in grey levels that the shader tints with the hair colour.
  hero-boy-head-ID.png   head gear drawn in its own colours (the Make Believe crown, from the brand's crown still),
                         placed on the head of every frame.
  hero-looks.json        the style names and the reference lightness of the drawn hair and skin.

Each overlay is drawn from one front template per style. The side, back and three-quarter views are derived from
it (the back fills the face, the side fills the back of the head), and every frame places it at that frame's head:
the top opaque row and the centre of the next five rows. Re-run after the sheet changes.

    python3 tools/hd2d/make_hero_looks.py
"""
import json
import os
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SP = os.path.join(ROOT, "assets", "sprites", "hd2d")
SHEET = os.path.join(SP, "hero-boy.json")

HAIR = {"683d31", "824d2f", "a46239", "8e5443", "4e2c2a", "e6a960", "452827", "d08047"}
SKIN = {"ebb892", "e7c6ac", "b78c76"}
HEAD_ROWS = 9  # rows from the head's top where drawn hair can be

LEVEL = {"o": 46, "d": 107, "m": 158, "l": 217}  # grey levels; the shader maps m (158) to the hair colour

# Front templates, 13 wide (column 6 is the head's centre). Row 0 is two rows above the head's top.
STYLES = [
    ("Tousled", None),
    ("Spiky", [
        "...o..o..o...",
        "..omoomlomo..",
        ".omlmmmlmmmo.",
        ".ommlmmmmlmo.",
        "ommmmmmmmmmmo",
        ".odmmdmdmmdo.",
        ".od.d...d.do.",
        ".o.........o.",
    ]),
    ("Short crop", [
        ".............",
        ".............",
        "...ooooooo...",
        "..omllmmmmo..",
        ".ommmmmmmmmo.",
        ".odmmmmmmmdo.",
        ".od.......do.",
    ]),
    ("Ponytail", [
        ".............",
        "....ooooo....",
        "..oommlmmoo..",
        ".omlmmmmmmmo.",
        ".ommmmmmmmmo.",
        ".odmmmmmmmdoo",
        ".od.......dmo",
        ".o.........mo",
        "...........mo",
        "...........do",
        "............o",
    ]),
    ("Long", [
        ".............",
        "....ooooo....",
        "..oomlmmmoo..",
        ".omlmmmmmmmo.",
        "ommmmmmmmmmmo",
        "ommdmmmmmdmmo",
        "omd.d...d.dmo",
        "omd.......dmo",
        "omd.......dmo",
        "omm.......mmo",
        "omm.......mmo",
        "odm.......mdo",
        ".od.......do.",
        ".o.........o.",
    ]),
    ("Twin buns", [
        ".ooo.....ooo.",
        "omlmo...omlmo",
        "ommmoooooommo",
        ".oomlmmmlmoo.",
        ".ommmmmmmmmo.",
        ".odmmmmmmmdo.",
        ".od.d...d.do.",
        ".o.........o.",
    ]),
    ("Bob", [
        ".............",
        "....ooooo....",
        "..oomlmmmoo..",
        ".omlmmmmmmmo.",
        ".ommmmmmmmmo.",
        ".ommmmmmmmmo.",
        ".omdddddddmo.",
        ".om.......mo.",
        ".om.......mo.",
        ".omm.....mmo.",
        ".oddo...oddo.",
        "..oo.....oo..",
    ]),
    ("Swept fringe", [
        ".............",
        "...oooooo....",
        "..omllmmmoo..",
        ".omlmmmmmmmo.",
        ".ommmmmmmmmmo",
        ".odmmmmmmmmmo",
        ".od...dmmmmo.",
        ".o.....ddmo..",
        ".........o...",
    ]),
]

# Head gear, drawn in its own colours. The Make Believe crown is the brand crown
# (make-believe/star-to-crown/MB_crown-for-head_still) rasterised to 9 x 5 with its black outline.
HEADGEAR = {
    "make_believe_crown": {
        "rows": [
            "...oo.oo...",
            ".ooccoccoo.",
            "ococcoccoco",
            ".occccccco.",
            ".oddddddddo",
            "..ooooooo..",
        ],
        "colors": {"o": (12, 11, 10), "c": (249, 240, 198), "d": (227, 211, 154)},
        "sit": 1,  # the crown's bottom row lands this many rows below the head's top
    },
}

W = 13
CX = 6
TOP_PAD = 2
FACE_ROWS = (6, 12)  # template rows that can show the face in front views


def _fill_rows(t, cols_ok):
    """Fill transparent cells that sit between hair on the same row, where cols_ok(col) allows it."""
    out = []
    for r, row in enumerate(t):
        cells = list(row)
        filled = [i for i, ch in enumerate(cells) if ch != "."]
        if len(filled) >= 2:
            a, b = filled[0], filled[-1]
            for i in range(a + 1, b):
                if cells[i] == "." and cols_ok(i) and r >= 2:
                    cells[i] = "d" if r >= FACE_ROWS[0] else "m"
        out.append("".join(cells))
    return out


def views(front):
    """front, three-quarter, side, back views of a style (s, se, e, ne, n), all W wide, facing east on the side."""
    back = _fill_rows(front, lambda i: True)
    side = _fill_rows(front, lambda i: i <= CX)
    q = _fill_rows(front, lambda i: i <= CX - 2)
    shift = lambda t, k: [("." * k + row)[:W] if k > 0 else row for row in t]
    return {"s": front, "se": shift(q, 1), "e": shift(side, 1), "ne": shift(back, 1), "n": back}


def head_of(frame):
    w, h = frame.size
    px = frame.load()
    rows = [y for y in range(h) if any(px[x, y][3] > 0 for x in range(w))]
    if not rows:
        return None
    top = rows[0]
    xs = [x for y in range(top + 1, min(h, top + 6)) for x in range(w) if px[x, y][3] > 0]
    if not xs:
        return None
    return top, round(sum(xs) / len(xs))


def main():
    meta = json.load(open(SHEET))
    img = Image.open(os.path.join(SP, meta["image"])).convert("RGBA")
    cw, ch = meta["cell"]
    frames = meta["frames"]
    dir_of = {}
    for name, a in meta["anims"].items():
        d = name.rsplit("_", 1)[1]
        for fi in a["frames"]:
            dir_of[fi] = d
    mask = Image.new("RGBA", img.size, (0, 0, 0, 0))
    mp = mask.load()
    ip = img.load()
    heads = {}
    for i, f in enumerate(frames):
        x0, y0 = f["x"], f["y"]
        fr = img.crop((x0, y0, x0 + cw, y0 + ch))
        hd = head_of(fr)
        heads[i] = hd
        for y in range(ch):
            for x in range(cw):
                p = ip[x0 + x, y0 + y]
                if p[3] == 0:
                    continue
                hexc = "%02x%02x%02x" % p[:3]
                r = g = 0
                if hexc in SKIN:
                    g = 255
                elif hexc in HAIR and hd and y - hd[0] < HEAD_ROWS:
                    r = 255
                if r or g:
                    mp[x0 + x, y0 + y] = (r, g, 0, 255)
    mask.save(os.path.join(SP, "hero-boy-look.png"))
    out_styles = []
    for si, (name, front) in enumerate(STYLES):
        out_styles.append({"id": si, "name": name, "texture": "" if front is None else "hero-boy-hair-%d.png" % si})
        if front is None:
            continue
        assert all(len(r) == W for r in front), name
        v = views(front)
        ov = Image.new("RGBA", img.size, (0, 0, 0, 0))
        op = ov.load()
        for i, f in enumerate(frames):
            hd = heads.get(i)
            if not hd:
                continue
            t = v.get(dir_of.get(i, "s"), front)
            top, cx = hd
            for r, row in enumerate(t):
                for c, chh in enumerate(row):
                    if chh == ".":
                        continue
                    x = cx + (c - CX)
                    y = top - TOP_PAD + r
                    if 0 <= x < cw and 0 <= y < ch:
                        lv = LEVEL[chh]
                        op[f["x"] + x, f["y"] + y] = (lv, lv, lv, 255)
        ov.save(os.path.join(SP, "hero-boy-hair-%d.png" % si))
    gear = []
    for gid, g in HEADGEAR.items():
        rows = g["rows"]
        gw = len(rows[0])
        hv = Image.new("RGBA", img.size, (0, 0, 0, 0))
        hp = hv.load()
        for i, f in enumerate(frames):
            hd = heads.get(i)
            if not hd:
                continue
            top, cx = hd
            y0 = top + g["sit"] - (len(rows) - 1)
            for r, row in enumerate(rows):
                for c, chh in enumerate(row):
                    if chh == ".":
                        continue
                    x = cx + c - gw // 2
                    y = y0 + r
                    if 0 <= x < cw and 0 <= y < ch:
                        hp[f["x"] + x, f["y"] + y] = g["colors"][chh] + (255,)
        hv.save(os.path.join(SP, "hero-boy-head-%s.png" % gid))
        gear.append({"id": gid, "texture": "hero-boy-head-%s.png" % gid})
    lum = lambda h: (0.299 * int(h[0:2], 16) + 0.587 * int(h[2:4], 16) + 0.114 * int(h[4:6], 16)) / 255.0
    json.dump({"styles": out_styles, "headgear": gear, "hair_ref": round(lum("824d2f"), 4), "skin_ref": round(lum("ebb892"), 4),
               "hair_level_mid": LEVEL["m"] / 255.0, "made_by": "tools/hd2d/make_hero_looks.py"},
              open(os.path.join(SP, "hero-looks.json"), "w"), indent=1)
    print("looks: mask + %d hairstyles" % (len(STYLES) - 1))


if __name__ == "__main__":
    main()
