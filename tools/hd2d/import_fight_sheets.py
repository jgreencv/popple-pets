#!/usr/bin/env python3
"""Bring the Dec 23 sprite set (ALIGNMENT PP-S61) into the HD-2D fights as game sheets.

Source: the project folder popple-pets/sprite-set-2026-12-23 (raw/ = the 2048 px sheets as painted, sheets/ = the
approved true-pixel sheets). Colours come only from the approved sheet and the scale is the approved one, so each
sprite is the approved drawing. What a fight needs on top of that:
  - the painted ground shadow comes off: the game casts its own, and a painted one would fly up with a jump
  - every frame stands on the same ground line and the same centre (measured from the painted shadow, so a sword or
    a flame that hangs lower than the feet does not push the body around), and a pose drawn in the air stays in the air
  - a game sheet json with the anim names the fights ask for. The set has one drawn side (3/4, facing right) and
    16 frames, so "faces" is "side": left is the mirror, and up/down keep the side last shown (PixelSprite3D)

Anims made from the 16 frames: idle 0-3, walk 4-7, attack 8-11, hurt 12-13, victory 14-15. The moves with no drawing
of their own (second slash, rising slash, jump, fall, climb, hang) borrow frames and are listed under "borrowed".

Run: python3 tools/hd2d/import_fight_sheets.py /path/to/sprite-set-2026-12-23
     python3 tools/hd2d/import_fight_sheets.py /path/to/combat-sprites-2026-12-23/gusther gusther
"""
import importlib.util
import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "sprites", "hd2d", "set1")
NRM = os.path.join(ROOT, "assets", "lighting", "normals", "sprites", "hd2d", "set1")
OUTLINE = (0x24, 0x1C, 0x2B)
PEOPLE = ["boy", "girl", "suzu", "taiga", "ren", "zeke", "lyra", "keeper"]
POPPLES = ["froggle", "foxkit", "ripplet", "mudlet", "akarima"]
NAMES = PEOPLE + POPPLES                       # raw/<index * 2>.png is the picked first try
HEIGHT = {**{n: 44 for n in PEOPLE}, **{n: 28 for n in POPPLES}, "akarima": 52, "gusther": 74}
BOSSES = {"gusther": "raw/gusther-try2.png"}   # painted later (Dec 23 evening), in combat-sprites-2026-12-23/gusther
BODY_FROM = {}
if os.environ.get("GUSTHER_FILM"):              # Dec 24 film look (PP-S99): same source folder as before (gusther/)
    BOSSES = {"gusther": "../gusther-film-look-2026-12-24/raw/gusther-film-try2.png"}
    BODY_FROM = {"gusther": "raw/gusther-try2.png"}


def load_module(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def runs(mask, least):
    """Pixels of `mask` that sit in a horizontal run of at least `least`."""
    out = np.zeros_like(mask)
    for y in np.nonzero(mask.any(1))[0]:
        row = np.concatenate([[0], mask[y].astype(np.int8), [0]])
        d = np.diff(row)
        for a, b in zip(np.nonzero(d == 1)[0], np.nonzero(d == -1)[0]):
            if b - a >= least:
                out[y, a:b] = True
    return out


def shadow_of(rgb, on, colour, px):
    """The painted ground shadow: one flat colour, in wide runs, in the lowest band of the frame."""
    h = on.shape[0]
    near = on & (np.abs(rgb.astype(int) - colour).sum(2) < 48)
    near[: int(h * 0.55)] = False
    wide = runs(near, int(px * 4.5))
    ys = np.nonzero(wide.any(1))[0]
    if not len(ys):
        return wide
    # the shadow is the lowest solid block of wide rows
    top = ys[-1]
    while top - 1 in ys or top - 2 in ys:
        top -= 1
    band = near.copy()
    band[:top] = False
    grown = wide.copy()
    grown[:top] = False
    for _ in range(int(px * 3)):              # the slivers between the feet that belong to it
        g = grown.copy()
        g[:, 1:] |= grown[:, :-1]
        g[:, :-1] |= grown[:, 1:]
        g[1:] |= grown[:-1]
        g &= band
        if (g == grown).all():
            break
        grown = g
    return grown


def mend_feet(on, q, top):
    """At game size: close the 1 or 2 px gaps the shadow left inside a boot, and drop what is left of its rim."""
    h, w = on.shape
    was = on.copy()
    for x in range(w):
        ys = np.nonzero(on[top - 2:, x])[0] + top - 2
        for a, b in zip(ys[:-1], ys[1:]):
            if 1 < b - a <= 3:
                on[a + 1: b, x] = True
    q[on & ~was] = OUTLINE
    dark = (q @ np.array([0.299, 0.587, 0.114])) < 62
    for _ in range(2):
        up = np.zeros_like(on)
        up[1:] = on[:-1]
        rim = runs(on & dark & ~up, 3)
        rim[:top - 1] = False
        on &= ~rim
    return on


def shadow_colour(frames):
    """The commonest colour of the bottom rows of the four idle frames."""
    px = []
    for f in frames[:4]:
        a = np.asarray(f)
        ys = np.nonzero(a[:, :, 3].any(1))[0]
        band = a[ys[-1] - 10: ys[-1] - 3]
        px.append(band[band[:, :, 3] > 0][:, :3])
    return np.median(np.concatenate(px), axis=0)


def loose(on, least):
    """Pixels of `on` in pieces smaller than `least` that do not touch the body."""
    out = np.zeros_like(on)
    h, w = on.shape
    seen = np.zeros_like(on)
    for y0, x0 in zip(*np.nonzero(on)):
        if seen[y0, x0]:
            continue
        stack, comp = [(y0, x0)], []
        seen[y0, x0] = True
        while stack:
            y, x = stack.pop()
            comp.append((y, x))
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    v, u = y + dy, x + dx
                    if 0 <= v < h and 0 <= u < w and on[v, u] and not seen[v, u]:
                        seen[v, u] = True
                        stack.append((v, u))
        if len(comp) < least:
            for y, x in comp:
                out[y, x] = True
    return out


def scraps(on, q, foot, dust):
    """What the big painted shadow leaves under a boss: slivers one or two pixels high in the lowest rows, and crumbs."""
    out = np.zeros_like(on)
    lum = q @ np.array([0.299, 0.587, 0.114])
    for _ in range(3):
        left = on & ~out
        for x in range(on.shape[1]):
            ys = np.nonzero(left[foot - 16:, x])[0] + foot - 16
            if not len(ys):
                continue
            for part in np.split(ys, np.nonzero(np.diff(ys) > 1)[0] + 1):
                thin = len(part) <= 2 and part[0] > foot - 16
                if thin and (lum[part, x].max() < 62 or len(part) == 1):
                    out[part, x] = True
    crumbs = loose(on & ~out, 30)
    crumbs[: foot - 16] = False
    pale = (lum > 150) & dust             # the dust of the slam stays
    return (out & ~(pale & loose(on, 400))) | (crumbs & ~pale)


def convert(src, name, snap):
    if name in BOSSES:
        frames = snap.frames(os.path.join(src, BOSSES[name]), 40)
        px = np.concatenate([np.asarray(f)[np.asarray(f)[:, :, 3] > 0][:, :3][::97] for f in frames])
        q = Image.fromarray(px[None], "RGB").quantize(18, Image.MEDIANCUT, dither=Image.NONE)
        pal = np.array(q.getpalette()[:54]).reshape(-1, 3)
        pal = np.vstack([pal, [[0xF7, 0xEE, 0xA8], [0xB2, 0x4A, 0x44]]])   # the eyes and the open mouth: too few pixels to win a colour
    else:
        frames = snap.frames(os.path.join(src, "raw", "%d.png" % (NAMES.index(name) * 2)), 40)
        approved = np.asarray(Image.open(os.path.join(src, "sheets", name + "-a.png")).convert("RGBA"))
        pal = np.unique(approved[approved[:, :, 3] > 0][:, :3], axis=0)
    pal = np.array([p for p in pal if tuple(p) not in ((0x14, 0x10, 0x1A),)])
    hs = [f.getbbox()[3] - f.getbbox()[1] for f in frames[:4]]
    scale = HEIGHT[name] / float(np.median(hs))
    if name in BODY_FROM:  # a redraw with a taller crest: keep the body the size of the sheet before (same width)
        was = snap.frames(os.path.join(src, BODY_FROM[name]), 40)
        w_was = np.median([f.getbbox()[2] - f.getbbox()[0] for f in was[:4]])
        h_was = np.median([f.getbbox()[3] - f.getbbox()[1] for f in was[:4]])
        w_now = np.median([f.getbbox()[2] - f.getbbox()[0] for f in frames[:4]])
        scale = (HEIGHT[name] / h_was) * (w_was / w_now)
    px = 1.0 / scale
    colour = shadow_colour(frames)
    small = []
    for f in frames:
        a = np.asarray(f).copy()
        on = a[:, :, 3] > 0
        sh = shadow_of(a[:, :, :3], on, colour, px)
        sy, sx = np.nonzero(sh)
        a[sh] = 0
        # one grid for all frames: the whole cell shrinks, so nothing drifts by a rounding
        im = np.dstack([a[:, :, :3] * (a[:, :, 3:] / 255.0), a[:, :, 3]]).astype(np.uint8)
        n = max(1, int(round(im.shape[0] * scale)))
        s = np.asarray(Image.fromarray(im, "RGBA").resize((n, n), Image.BOX)).astype(float)
        al = s[:, :, 3]
        mask = al > 110
        mask &= ~loose(mask, 3)          # painting noise
        rgb = np.where(al[..., None] > 0, s[:, :, :3] / np.maximum(al[..., None], 1) * 255, 0)
        q = pal[((rgb[:, :, None, :] - pal[None, None]) ** 2).sum(3).argmin(2)].astype(np.uint8)
        if len(sy):
            mask = mend_feet(mask, q, int(sy.min() * scale))
            low = loose(mask, 9)
            low[: int(sy.min() * scale) - 1] = False
            mask &= ~low
        if name in BOSSES:
            mask &= ~scraps(mask, q, int(np.nonzero(mask.any(1))[0].max()), len(small) == 11)
        ground = (sy.max() + 1) * scale if len(sy) else None
        cx = (sx.min() + sx.max() + 1) / 2.0 * scale if len(sx) else None
        small.append({"q": q, "on": mask, "ground": ground, "cx": cx, "foot": int(np.nonzero(mask.any(1))[0].max()) + 1})
    # where the feet stand on the painted shadow in the idle frames
    d0 = float(np.median([s["ground"] - s["foot"] for s in small[:4]]))
    lifts = []
    for s in small:
        line = s["ground"] - d0
        s["line"] = float(s["foot"]) if abs(s["foot"] - line) <= 1.5 else line
        lifts.append(int(round(s["line"] - s["foot"])))
    left = right = up = down = 0
    for s in small:
        ys, xs = np.nonzero(s["on"])
        s["ox"], s["oy"] = int(round(s["cx"])), int(round(s["line"]))
        left = max(left, s["ox"] - xs.min())
        right = max(right, xs.max() + 1 - s["ox"])
        up = max(up, s["oy"] - ys.min())
        down = max(down, ys.max() + 1 - s["oy"])
    half = int(np.ceil((max(left, right) + 2) / 4.0) * 4)
    cw, ch = half * 2, int(np.ceil((up + down + 4) / 4.0) * 4)
    ax, ay = half, ch - down - 2
    sheet = Image.new("RGBA", (cw * 4, ch * 4), (0, 0, 0, 0))
    for k, s in enumerate(small):
        on = s["on"]
        nb = np.pad(on, 1)
        edge = on & ~(nb[2:, 1:-1] & nb[:-2, 1:-1] & nb[1:-1, 2:] & nb[1:-1, :-2])
        out = np.zeros(on.shape + (4,), np.uint8)
        out[on, :3] = s["q"][on]
        out[on, 3] = 255
        # the set's plum outline as in the approved sheet; loose sparks keep their own light colour
        out[edge & ~loose(on, 14), :3] = OUTLINE
        r, c = divmod(k, 4)
        sheet.alpha_composite(Image.fromarray(out, "RGBA").crop((s["ox"] - ax, s["oy"] - ay, s["ox"] - ax + cw, s["oy"] - ay + ch)), (c * cw, r * ch))
    tall = int(np.median([s["foot"] - np.nonzero(s["on"].any(1))[0].min() for s in small[:4]]))
    wide = int(np.median([np.ptp(np.nonzero(s["on"].any(0))[0]) + 1 for s in small[:4]]))
    return sheet, (int(cw), int(ch)), (int(ax), int(ay)), tall, wide, lifts


def anims_for(name):
    person = name in PEOPLE
    a = {
        "idle": ([0, 1, 2, 3], 5, True),
        "hurt": ([12, 13], 9, False),
        "victory": ([14, 15], 3, True),
    }
    borrowed = []
    if person:
        a["walk"] = ([4, 5, 6, 7], 7, True)
        a["run"] = ([4, 5, 6, 7], 11, True)
        # same length and same beat as the sheets before (5 frames at 16, 6 at 14): the blade is out when the hit lands
        a["slash1"] = ([8, 9, 10, 10, 11], 16, False)
        a["slash2"] = ([9, 10, 10, 11, 11], 16, False)
        a["rising"] = ([8, 9, 10, 10, 10, 11], 14, False)
        a["jump"] = ([4], 10, False)
        a["fall"] = ([6], 6, False)
        a["climb"] = ([4, 5, 6, 7], 8, True)
        a["hang"] = ([5], 1, False)
        a["attack"] = a["slash1"]              # a person as a foe in the action fights
        borrowed = ["run", "slash2", "rising", "jump", "fall", "climb", "hang"]
    else:
        move = {"froggle": "hop", "foxkit": "trot", "ripplet": "lope", "mudlet": "trot", "akarima": "trot", "gusther": "walk"}[name]
        a[move] = ([4, 5, 6, 7], 8, True)
        a["attack"] = ([8, 9, 9, 10, 10, 11], 12, False)
        if name == "gusther":                  # his second and third idle frames have paint smudges
            a["idle"] = ([0, 0, 3, 3], 5, True)
            a["walk"] = ([4, 5, 6, 7], 6, True)
            a["attack"] = ([8, 9, 9, 10, 11, 11], 12, False)
    return a, borrowed


def main():
    src = sys.argv[1]
    own = os.path.join(src, "snap.py")
    snap = load_module(own if os.path.exists(own) else os.path.join(src, "..", "..", "sprite-set-2026-12-23", "snap.py"), "snap_set")
    nrm = load_module(os.path.join(ROOT, "tools", "gen_normal_maps.py"), "gen_normal_maps")
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(NRM, exist_ok=True)
    for name in (sys.argv[2:] or NAMES):
        sheet, (cw, ch), (ax, ay), tall, wide, lifts = convert(src, name, snap)
        png = os.path.join(OUT, name + ".png")
        sheet.save(png)
        anims, borrowed = anims_for(name)
        d = {"image": name + ".png", "cell": [cw, ch], "anchor": [ax, ay], "columns": 4, "rows": 4,
             "directions": ["e"], "mirror": {"w": "e", "sw": "e", "nw": "e"}, "faces": "side",
             "native_resolution": [480, 270], "target_height": tall, "body_width": wide,
             "set": "combat-sprites-2026-12-23" if name in BOSSES else "sprite-set-2026-12-23", "made_by": "tools/hd2d/import_fight_sheets.py", "borrowed": borrowed,
             "frames": [{"i": i, "x": i % 4 * cw, "y": i // 4 * ch, "w": cw, "h": ch, "lift": lifts[i]} for i in range(16)],
             "anims": {}}
        for base, (fr, fps, loop) in anims.items():
            for dr in ("e", "s", "n"):
                d["anims"]["%s_%s" % (base, dr)] = {"frames": fr, "count": len(fr), "fps": fps, "loop": loop}
        json.dump(d, open(os.path.join(OUT, name + ".json"), "w"), indent=1)
        nrm.make(png, dict(nrm.DEFAULT)).save(os.path.join(NRM, name + ".png"), optimize=True)
        print(name, "cell", (cw, ch), "anchor", (ax, ay), "tall", tall, "wide", wide, "lifts", lifts)


if __name__ == "__main__":
    main()
