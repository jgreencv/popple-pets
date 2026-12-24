#!/usr/bin/env python3
"""The class sets for Sora and Mika (ALIGNMENT PP-S123), painted Dec 24 from the Dec 23 hero sheets.

Source: popple-pets/classes/raw/<hero>-<class>-move.png and -skills.png (2048 px, 4 by 4, light grey ground, painted
shadow, facing right). Both pictures of one class become ONE game sheet of 32 frames (4 columns, 8 rows), cut the way
import_fight_sheets.py cuts the hero sheets: the painted shadow comes off, every frame stands on one ground line,
colours snap to the hero's approved palette plus the few the weapon brings (gold light, vine green, water blue),
and the body is drawn the same height as the hero's own sheet (44 px idle, measured without the weapon).

Frames: 0-3 idle, 4-7 walk, 8-11 run, 12-15 jump (crouch, up, fall, land), 16-19 strike, 20-23 the second skill,
24-27 the third, 28-31 the fourth. Anims sk_<skill id> are played by the action fights when the sheet has them.
It also writes <sheet>-head-make_believe_crown.png: the crown seated on the head of each frame (found as the first
wide row above the body, so a staff, a raised sword or a whip over the head is not taken for it).

Run: python3 tools/hd2d/import_class_sheets.py /mnt/project-files/popple-pets/classes
"""
import importlib.util
import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("ifs", os.path.join(HERE, "import_fight_sheets.py"))
F = importlib.util.module_from_spec(spec)
spec.loader.exec_module(F)

HEROES = {"boy": "sora", "girl": "mika"}
CLASSES = {"warrior": "warrior", "light_bearer": "light_bearer", "beast_tamer": "beast_tamer"}
SKILLS = {"warrior": ["strike", "leap", "cleave", "call"],
          "light_bearer": ["strike", "lumen_bolt", "propulse", "light_ward"],
          "beast_tamer": ["strike", "sic", "call", "bond_roar"]}
SETS = "/mnt/project-files/popple-pets/sprite-set-2026-12-23"
BODY = 44


def body_top(on, cx, least):
    """First row from the top whose run through the body's centre column is at least `least` wide, and stays so."""
    h, w = on.shape
    for y in range(h):
        row = on[y]
        if not row[max(0, cx - 2): cx + 3].any():
            continue
        x = cx if row[cx] else max(range(max(0, cx - 2), min(w, cx + 3)), key=lambda u: row[u])
        a = b = x
        while a > 0 and row[a - 1]:
            a -= 1
        while b < w - 1 and row[b + 1]:
            b += 1
        if b - a + 1 >= least and on[min(h - 1, y + 3), max(0, cx - least // 2): cx + least // 2 + 1].sum() >= least - 1:
            return y
    return None


def centre(on, foot, tall):
    rows = on[max(0, foot - int(tall * 0.62)): max(1, foot - int(tall * 0.3))]
    xs = np.nonzero(rows)[1]
    return int(np.median(xs)) if len(xs) else on.shape[1] // 2


def convert(frames, hero):
    approved = np.asarray(Image.open(os.path.join(SETS, "sheets", hero + "-a.png")).convert("RGBA"))
    pal = np.unique(approved[approved[:, :, 3] > 0][:, :3], axis=0)
    pal = np.array([p for p in pal if tuple(p) not in ((0x14, 0x10, 0x1A),)])
    # the colours the weapon brings: pixels far from every approved colour, quantized to 8
    px = np.concatenate([np.asarray(f)[np.asarray(f)[:, :, 3] > 0][:, :3][::53] for f in frames]).astype(int)
    far = px[((px[:, None, :] - pal[None]) ** 2).sum(2).min(1) > 40 ** 2]
    if len(far) > 50:
        q = Image.fromarray(far[None].astype(np.uint8), "RGB").quantize(8, Image.MEDIANCUT, dither=Image.NONE)
        pal = np.vstack([pal, np.array(q.getpalette()[:24]).reshape(-1, 3)])
    # the body's height in the idle frames, from the painted shadow up to the head (not the staff above it)
    hs = []
    for f in frames[:4]:
        on = np.asarray(f)[:, :, 3] > 0
        ys = np.nonzero(on.any(1))[0]
        foot = ys[-1]
        cx = centre(on, foot, foot - ys[0])
        top = body_top(on, cx, 40)
        hs.append(foot - (top if top is not None else ys[0]))
    scale = BODY / float(np.median(hs))
    px1 = 1.0 / scale
    colour = F.shadow_colour(frames)
    small = []
    for f in frames:
        a = np.asarray(f).copy()
        on = a[:, :, 3] > 0
        sh = F.shadow_of(a[:, :, :3], on, colour, px1)
        sy, sx = np.nonzero(sh)
        a[sh] = 0
        im = np.dstack([a[:, :, :3] * (a[:, :, 3:] / 255.0), a[:, :, 3]]).astype(np.uint8)
        n = max(1, int(round(im.shape[0] * scale)))
        s = np.asarray(Image.fromarray(im, "RGBA").resize((n, n), Image.BOX)).astype(float)
        al = s[:, :, 3]
        mask = al > 110
        mask &= ~F.loose(mask, 3)
        rgb = np.where(al[..., None] > 0, s[:, :, :3] / np.maximum(al[..., None], 1) * 255, 0)
        q = pal[((rgb[:, :, None, :] - pal[None, None]) ** 2).sum(3).argmin(2)].astype(np.uint8)
        if len(sy):
            mask = F.mend_feet(mask, q, int(sy.min() * scale))
            low = F.loose(mask, 9)
            low[: int(sy.min() * scale) - 1] = False
            mask &= ~low
        ground = (sy.max() + 1) * scale if len(sy) else None
        cx = (sx.min() + sx.max() + 1) / 2.0 * scale if len(sx) else None
        small.append({"q": q, "on": mask, "ground": ground, "cx": cx, "foot": int(np.nonzero(mask.any(1))[0].max()) + 1})
    # a frame whose shadow could not be found takes the ground and centre of the frame before it
    for k, s in enumerate(small):
        if s["ground"] is None or s["cx"] is None:
            p = small[k - 1] if k else small[1]
            s["ground"], s["cx"] = p["ground"], p["cx"]
    # still none (no shadow found near the start): the feet are the ground, the body's middle the centre
    for s in small:
        if s["ground"] is None or s["cx"] is None:
            xs = np.nonzero(s["on"].any(0))[0]
            s["ground"] = float(s["foot"])
            s["cx"] = (xs.min() + xs.max() + 1) / 2.0 if len(xs) else s["on"].shape[1] / 2.0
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
    rows = (len(small) + 3) // 4
    sheet = Image.new("RGBA", (cw * 4, ch * rows), (0, 0, 0, 0))
    for k, s in enumerate(small):
        on = s["on"]
        nb = np.pad(on, 1)
        edge = on & ~(nb[2:, 1:-1] & nb[:-2, 1:-1] & nb[1:-1, 2:] & nb[1:-1, :-2])
        out = np.zeros(on.shape + (4,), np.uint8)
        out[on, :3] = s["q"][on]
        out[on, 3] = 255
        out[edge & ~F.loose(on, 14), :3] = F.OUTLINE
        r, c = divmod(k, 4)
        sheet.alpha_composite(Image.fromarray(out, "RGBA").crop((s["ox"] - ax, s["oy"] - ay, s["ox"] - ax + cw, s["oy"] - ay + ch)), (c * cw, r * ch))
    tall = int(np.median([s["foot"] - (body_top(s["on"], centre(s["on"], s["foot"], 44), 5) or 0) for s in small[:4]]))
    wide = int(np.median([np.ptp(np.nonzero(s["on"][s["foot"] - 30: s["foot"] - 8].any(0))[0]) + 1 for s in small[:4]]))
    return sheet, (int(cw), int(ch)), (int(ax), int(ay)), int(tall), int(wide), [int(v) for v in lifts], int(rows)


def crown(sheet, cw, ch, rows, tall):
    """The crown overlay: the set's crown pattern seated three rows into the hair of each frame."""
    spec2 = importlib.util.spec_from_file_location("crown", os.path.join(HERE, "make_set_crown.py"))
    C = importlib.util.module_from_spec(spec2)
    spec2.loader.exec_module(C)
    im = np.asarray(sheet)
    out = np.zeros_like(im)
    tops = []
    for k in range(rows * 4):
        r, c = divmod(k, 4)
        a = im[r * ch:(r + 1) * ch, c * cw:(c + 1) * cw, 3] > 128
        ys = np.nonzero(a.any(1))[0]
        if not len(ys):
            tops.append(None)
            continue
        foot = ys[-1] + 1
        cx = centre(a, foot, tall)
        top = body_top(a, cx, 5)
        if top is None or not (tall * 0.55 <= foot - top <= tall * 1.2):
            tops.append(None)
            continue
        band = a[top:top + 4]
        cols = np.nonzero(band[:, max(0, cx - 7): cx + 8].any(0))[0] + max(0, cx - 7)
        hx = int(round((cols[0] + cols[-1]) / 2)) if len(cols) else cx
        C.stamp(out, C.FRONT, c * cw + hx - len(C.FRONT[0]) // 2, r * ch + top - len(C.FRONT) + 3)
        tops.append(int(top))
    return Image.fromarray(out, "RGBA"), tops


def anims_for(cls):
    a = {"idle": ([0, 1, 2, 3], 5, True), "walk": ([4, 5, 6, 7], 7, True), "run": ([8, 9, 10, 11], 11, True),
         "jump": ([13], 10, False), "fall": ([14], 6, False), "land": ([15, 12], 12, False),
         "climb": ([4, 5, 6, 7], 8, True), "hang": ([5], 1, False),
         "hurt": ([15, 12], 9, False), "victory": ([28, 29], 3, True)}
    sk = SKILLS[cls]
    rows = {sk[0]: 16, sk[1]: 20, sk[2]: 24, sk[3]: 28}
    for sid, f0 in rows.items():
        a["sk_" + sid] = ([f0, f0 + 1, f0 + 2, f0 + 2, f0 + 3], 16 if sid in ("strike", "cleave", "sic") else 14, False)
    a["slash1"] = a["sk_strike"]
    a["attack"] = a["sk_strike"]
    a["slash2"] = a["sk_" + sk[2]] if cls == "warrior" else a["sk_" + sk[1]]
    a["rising"] = a["sk_" + sk[1]] if cls == "warrior" else a["sk_" + sk[3]]
    borrowed = ["climb", "hang", "hurt", "victory", "slash2", "rising", "attack"]
    return a, borrowed


def main():
    src = sys.argv[1]
    snap = F.load_module(os.path.join(SETS, "snap.py"), "snap_set")
    nrm = F.load_module(os.path.join(ROOT, "tools", "gen_normal_maps.py"), "gen_normal_maps")
    for hero, who in HEROES.items():
        for cls in CLASSES:
            name = "%s-%s" % (hero, cls)
            frames = snap.frames(os.path.join(src, "raw", "%s-%s-move.png" % (who, cls)), 40) + \
                snap.frames(os.path.join(src, "raw", "%s-%s-skills.png" % (who, cls)), 40)
            sheet, (cw, ch), (ax, ay), tall, wide, lifts, rows = convert(frames, hero)
            png = os.path.join(F.OUT, name + ".png")
            sheet.save(png)
            head, tops = crown(sheet, cw, ch, rows, tall)
            head.save(os.path.join(F.OUT, name + "-head-make_believe_crown.png"))
            anims, borrowed = anims_for(cls)
            d = {"image": name + ".png", "cell": [cw, ch], "anchor": [ax, ay], "columns": 4, "rows": rows,
                 "directions": ["e"], "mirror": {"w": "e", "sw": "e", "nw": "e"}, "faces": "side",
                 "native_resolution": [480, 270], "target_height": tall, "body_width": wide,
                 "set": "classes-2026-12-24", "hero": who, "class": cls, "made_by": "tools/hd2d/import_class_sheets.py",
                 "borrowed": borrowed, "skills": SKILLS[cls],
                 "frames": [{"i": i, "x": i % 4 * cw, "y": i // 4 * ch, "w": cw, "h": ch, "lift": lifts[i]} for i in range(rows * 4)],
                 "anims": {}}
            for base, (fr, fps, loop) in anims.items():
                for dr in ("e", "s", "n"):
                    d["anims"]["%s_%s" % (base, dr)] = {"frames": fr, "count": len(fr), "fps": fps, "loop": loop}
            json.dump(d, open(os.path.join(F.OUT, name + ".json"), "w"), indent=1)
            nrm.make(png, dict(nrm.DEFAULT)).save(os.path.join(F.NRM, name + ".png"), optimize=True)
            print(name, "cell", (cw, ch), "tall", tall, "wide", wide, "no crown on", [i for i, t in enumerate(tops) if t is None])


if __name__ == "__main__":
    main()
