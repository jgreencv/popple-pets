"""Gusther for the action fights, made from his reference drawing with no new painting: the figure is cut out, posed
by moving its parts (16 frames in the set's layout), then snapped to the set's pixels and plum outline. It stands in
until a painted sheet is imported with import_fight_sheets.py; both write assets/sprites/hd2d/set1/gusther.*.
Usage: python3 tools/hd2d/make_gusther_standin.py <reference drawing>
"""
import json, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from import_fight_sheets import OUT, NRM, ROOT, OUTLINE, load_module, loose

TALL = 74          # drawn height in game pixels: about 1.7 heroes
CELL = (168, 100)
ANCHOR = (84, 96)


def cutout(path):
    im = Image.open(path).convert("RGB")
    w, h = im.size
    a = np.asarray(im).astype(int)
    near = Image.fromarray(((np.abs(a - 250).max(2) < 14) * 255).astype(np.uint8))
    pad = Image.new("L", (w + 2, h + 2), 255)
    pad.paste(near, (1, 1))
    ImageDraw.floodfill(pad, (0, 0), 128)
    on = np.asarray(pad)[1:-1, 1:-1] != 128
    # the drawing's wind streaks turn into black scraps at this size: off, except where they lie on the body
    wind = on & (a[:, :, 2] > a[:, :, 0] - 12) & (a.sum(2) > 330)
    grow = np.asarray(Image.fromarray((wind * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(9))) > 0
    keep = Image.fromarray(((on & ~grow) * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(13)).filter(ImageFilter.MaxFilter(15))
    solid = np.pad(np.asarray(keep), 1)
    hole = Image.fromarray(solid).copy()
    ImageDraw.floodfill(hole, (0, 0), 128)
    on = on & (np.asarray(hole)[1:-1, 1:-1] != 128)
    rgba = np.dstack([a.astype(np.uint8), (on * 255).astype(np.uint8)])
    return np.asarray(Image.fromarray(rgba, "RGBA").transpose(Image.FLIP_LEFT_RIGHT))


def body_box(a):
    """The beast without its wind: rows and columns where dark hide or gold plate is thick."""
    solid = (a[:, :, 3] > 0) & (a[:, :, 2].astype(int) < 150)
    ys = np.nonzero(solid.sum(1) > 8)[0]
    xs = np.nonzero(solid.sum(0) > 4)[0]
    return xs[0], ys[0], xs[-1] + 1, ys[-1] + 1


def warp(a, box, f):
    """Inverse map: f(u, v) -> (du, dv) in body units; u 0 tail to 1 nose, v 0 ground to 1 top of the back."""
    h, w = a.shape[:2]
    x0, y0, x1, y1 = box
    W, H = x1 - x0, y1 - y0
    m = 140
    yy, xx = np.mgrid[0:h + m, 0:w + 2 * m].astype(float)
    xx -= m
    yy -= m
    u, v = (xx - x0) / W, (y1 - yy) / H
    du, dv = f(u, v)
    sx, sy = np.rint(xx - du * W).astype(int), np.rint(yy + dv * H).astype(int)
    ok = (sx >= 0) & (sx < w) & (sy >= 0) & (sy < h)
    out = np.zeros((h + m, w + 2 * m, 4), np.uint8)
    out[ok] = a[sy[ok], sx[ok]]
    return out, (x0 + x1) / 2.0 + m, y1 + m


def ramp(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def legs(u, v, swing, lift):
    """A bounding step: the fore pair reaches while the hind pair pushes, then they gather."""
    low = 1 - ramp(v, 0.08, 0.45)
    fore, hind = ramp(u, 0.5, 0.65), 1 - ramp(u, 0.35, 0.5)
    return low * swing * (fore - hind), low * (max(0.0, lift) * fore + max(0.0, -lift) * hind)


def poses():
    def idle(b):
        return lambda u, v: (0 * u, b * ramp(v, 0.15, 0.8))
    def walk(sw, li, b):
        def f(u, v):
            du, dv = legs(u, v, sw, li)
            return du, dv + b * ramp(v, 0.2, 0.7)
        return f
    def crouch(u, v):
        return -0.05 * ramp(v, 0.1, 0.6), -0.10 * ramp(v, 0.1, 0.9)
    def leap(fw, up, claw):
        def f(u, v):
            fore = ramp(u, 0.55, 0.85)
            low = 1 - ramp(v, 0.1, 0.5)
            return fw * (0.3 + 0.7 * ramp(u, 0.1, 0.9)), up * ramp(u, 0.35, 0.95) + claw * fore * low
        return f
    def recoil(k):
        return lambda u, v: (-k * ramp(v, 0.0, 0.9), 0.35 * k * ramp(u, 0.5, 1.0) - 0.3 * k * ramp(v, 0.3, 1.0))
    def roar(k):
        return lambda u, v: (-0.4 * k * ramp(u, 0.6, 1.0) * ramp(v, 0.25, 0.6), k * ramp(u, 0.55, 1.0) * ramp(v, 0.2, 0.5))
    return [idle(0), idle(0.012), idle(0.025), idle(0.012),
            walk(0.04, 0.05, 0.0), walk(0.0, 0.02, 0.03), walk(-0.055, -0.05, 0.03), walk(-0.02, -0.03, 0.01),
            crouch, leap(0.10, 0.10, 0.06), leap(0.14, 0.02, 0.0), leap(0.05, 0.0, 0.0),
            recoil(0.07), recoil(0.11), roar(0.05), roar(0.09)]


def main():
    a = cutout(sys.argv[1])
    box = body_box(a)
    scale = TALL / float(box[3] - box[1])
    small = []
    for f in poses():
        big, cx, gy = warp(a, box, f)
        # lay the frame so the body centre and the ground fall on whole game pixels
        ox, oy = int(round(cx - ANCHOR[0] / scale)), int(round(gy - ANCHOR[1] / scale))
        W, H = int(round(CELL[0] / scale)), int(round(CELL[1] / scale))
        im = Image.fromarray(big, "RGBA").crop((ox, oy, ox + W, oy + H))
        p = np.asarray(im).astype(float)
        p[:, :, :3] *= p[:, :, 3:] / 255.0
        s = np.asarray(Image.fromarray(p.astype(np.uint8), "RGBA").resize(CELL, Image.BOX)).astype(float)
        on = s[:, :, 3] > 118
        rgb = np.where(s[:, :, 3:] > 0, s[:, :, :3] / np.maximum(s[:, :, 3:], 1) * 255, 0).clip(0, 255)
        small.append((rgb, on & ~loose(on, 3)))
    # 14 colours for the whole sheet, with a little more contrast so the plates and the eye read at this size
    px = np.concatenate([r[o] for r, o in small])
    mid = px.mean(0)
    lift = lambda c: ((c - mid) * 1.16 + mid + 4).clip(0, 255)
    strip = Image.fromarray(lift(px).astype(np.uint8)[None], "RGB").quantize(14, Image.MEDIANCUT, dither=Image.NONE)
    pal = np.array(strip.getpalette()[:42]).reshape(-1, 3)
    pal = np.vstack([pal, [[0xF6, 0xEE, 0xB4]]])
    cw, ch = CELL
    sheet = Image.new("RGBA", (cw * 4, ch * 4), (0, 0, 0, 0))
    for k, (rgb, on) in enumerate(small):
        q = pal[((lift(rgb)[:, :, None, :] - pal[None, None]) ** 2).sum(3).argmin(2)].astype(np.uint8)
        nb = np.pad(on, 1)
        edge = on & ~(nb[2:, 1:-1] & nb[:-2, 1:-1] & nb[1:-1, 2:] & nb[1:-1, :-2])
        out = np.zeros((ch, cw, 4), np.uint8)
        out[on, :3], out[on, 3] = q[on], 255
        wind = (q[:, :, 2].astype(int) > q[:, :, 0].astype(int) + 4) & (q.sum(2) > 380)
        out[edge & ~wind & ~loose(on, 40), :3] = OUTLINE
        sheet.paste(Image.fromarray(out, "RGBA"), (k % 4 * cw, k // 4 * ch))
    png = os.path.join(OUT, "gusther.png")
    sheet.save(png)
    anims = {"idle": ([0, 1, 2, 3], 4, True), "trot": ([4, 5, 6, 7], 7, True), "attack": ([8, 9, 9, 10, 10, 11], 12, False),
             "hurt": ([12, 13], 9, False), "victory": ([14, 15], 3, True)}
    d = {"image": "gusther.png", "cell": [cw, ch], "anchor": list(ANCHOR), "columns": 4, "rows": 4,
         "directions": ["e"], "mirror": {"w": "e", "sw": "e", "nw": "e"}, "faces": "side",
         "native_resolution": [480, 270], "target_height": TALL, "body_width": int((box[2] - box[0]) * scale),
         "set": "stand-in", "made_by": "tools/hd2d/make_gusther_standin.py", "borrowed": [],
         "frames": [{"i": i, "x": i % 4 * cw, "y": i // 4 * ch, "w": cw, "h": ch, "lift": 0} for i in range(16)], "anims": {}}
    for base, (fr, fps, loop) in anims.items():
        for dr in ("e", "s", "n"):
            d["anims"]["%s_%s" % (base, dr)] = {"frames": fr, "count": len(fr), "fps": fps, "loop": loop}
    json.dump(d, open(os.path.join(OUT, "gusther.json"), "w"), indent=1)
    nrm = load_module(os.path.join(ROOT, "tools", "gen_normal_maps.py"), "gen_normal_maps")
    nrm.make(png, dict(nrm.DEFAULT)).save(os.path.join(NRM, "gusther.png"), optimize=True)
    print("gusther", CELL, "tall", TALL, "wide", d["body_width"], "box", box)


if __name__ == "__main__":
    main()
