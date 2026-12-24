#!/usr/bin/env python3
"""School-clothes talking portraits (ALIGNMENT PP-S137), painted Dec 24 for 3.75 credits.

Source: popple-pets/classes/school-raw/<who>-portraits.png, a 4 by 2 grid on white: calm mouth closed, half, open,
blink; smiling closed, half, open, blink. Each becomes 480x480 busts framed like the Hunto busts (head top at 41,
chest to the bottom edge) as assets/anime/busts/<key>_school_<frame>.webp. The white ground is keyed from the top
and sides only, so a white shirt that runs off the bottom edge stays. Every frame is lined up on the calm closed
frame and only its face is laid over that frame, so hair and shoulders never jump while a line is spoken.
The expression moods point at the nearest talking frame (no separate expression sheet was painted).

Run: python3 tools/hd2d/cut_school_busts.py /mnt/project-files/popple-pets/classes/school-raw
"""
import os
import sys
from collections import deque

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "anime", "busts")
KEYS = {"sora": "sora", "mika": "girl", "suzu": "suzu", "taiga": "taiga", "ren": "ren"}
FRAMES = ["m_closed", "m_half", "m_open", "m_blink", "s_closed", "s_half", "s_open", "s_blink"]
MOODS = {"neutral": "m_closed", "smile": "s_closed", "laugh": "s_open", "surprised": "m_open",
         "serious": "m_closed", "worried": "m_closed", "determined": "m_closed", "sad": "m_closed"}


# the Hunto busts fade out in a soft oval at the bottom; the school busts take the same edge
_yy, _xx = np.mgrid[0:480, 0:480]
VIG = np.clip((1.0 - (((_xx - 240) / 232.0) ** 2 + ((_yy - 190) / 292.0) ** 2)) * 14.0, 0.0, 1.0)


def key_out(rgb):
    h, w, _ = rgb.shape
    white = rgb.min(2) >= 238
    bg = np.zeros((h, w), bool)
    q = deque()
    for x in range(w):
        if white[0, x]:
            bg[0, x] = True
            q.append((0, x))
    for y in range(h):
        for x in (0, w - 1):
            if white[y, x] and not bg[y, x]:
                bg[y, x] = True
                q.append((y, x))
    while q:
        y, x = q.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            yy, xx = y + dy, x + dx
            if 0 <= yy < h and 0 <= xx < w and white[yy, xx] and not bg[yy, xx]:
                bg[yy, xx] = True
                q.append((yy, xx))
    # below the chin a white shirt can open onto the ground through a gap in its outline: there, every pixel between
    # the first and last drawn pixel of the row is kept
    drawn = ~white
    for y in range(int(h * 0.55), h):
        xs = np.nonzero(drawn[y])[0]
        if len(xs) > 1:
            bg[y, xs[0]:xs[-1] + 1] = False
    a = (~bg).astype(np.uint8) * 255
    a = np.asarray(Image.fromarray(a).filter(ImageFilter.GaussianBlur(0.8)))
    return np.dstack([rgb, a]).astype(np.uint8)


def shift(im, dx, dy):
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    out.alpha_composite(im, (0, 0)) if dx == 0 and dy == 0 else out.paste(im, (dx, dy), im)
    return out


def lum(im):
    a = np.asarray(im, float)
    return a[:, :, :3].mean(2) * a[:, :, 3] / 255.0


def align(base, im, box):
    x0, y0, x1, y1 = box
    lb = lum(base)[y0:y1, x0:x1]
    L = np.pad(lum(im), 12)
    best = (1e18, 0, 0)
    for dy in range(-12, 13):
        for dx in range(-12, 13):
            w = L[12 + y0 - dy:12 + y1 - dy, 12 + x0 - dx:12 + x1 - dx]
            e = ((w - lb) ** 2).mean()
            if e < best[0]:
                best = (e, dx, dy)
    return best[1], best[2]


def main():
    src = sys.argv[1]
    for who, key in KEYS.items():
        sheet = np.asarray(Image.open(os.path.join(src, who + "-portraits.png")).convert("RGB"))
        H, W, _ = sheet.shape
        cw, ch = W // 4, H // 2
        cells = []
        for r in range(2):
            for c in range(4):
                cells.append(Image.fromarray(key_out(sheet[r * ch:(r + 1) * ch, c * cw:(c + 1) * cw])))
        # framing from the calm closed frame: head top to 41, bottom of the cell to 480, centred on the head
        a0 = np.asarray(cells[0])[:, :, 3] > 40
        ys, xs = np.nonzero(a0)
        top = ys.min()
        head = a0[top: top + int((ch - top) * 0.35)]
        hx = np.nonzero(head.any(0))[0]
        cx = (hx.min() + hx.max()) / 2.0
        s = (480 - 41) / float(ch - top)
        framed = []
        for im in cells:
            big = im.resize((int(round(cw * s)), int(round(ch * s))), Image.LANCZOS)
            can = Image.new("RGBA", (480, 480), (0, 0, 0, 0))
            can.paste(big, (int(round(240 - cx * s)), int(round(41 - top * s))), big)
            framed.append(can)
        base = framed[0]
        face = (150, 120, 330, 330)
        fm = Image.new("L", (480, 480), 0)
        fm.paste(255, (face[0] + 14, face[1] + 14, face[2] - 14, face[3] - 14))
        fm = fm.filter(ImageFilter.GaussianBlur(9))
        for name, im in zip(FRAMES, framed):
            if im is not base:
                dx, dy = align(base, im, face)
                im = shift(im, dx, dy)
                out = base.copy()
                out.paste(im, (0, 0), Image.composite(im.getchannel("A"), Image.new("L", (480, 480), 0), fm))
                im = out
            im.putalpha(Image.fromarray((np.asarray(im.getchannel("A"), float) * VIG).astype(np.uint8)))
            im.save(os.path.join(OUT, "%s_school_%s.webp" % (key, name)), lossless=True)
        for mood, fr in MOODS.items():
            Image.open(os.path.join(OUT, "%s_school_%s.webp" % (key, fr))).save(
                os.path.join(OUT, "%s_school_%s.webp" % (key, mood)), lossless=True)
        print(key, "scale %.3f" % s)


if __name__ == "__main__":
    main()
