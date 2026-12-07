"""v063 step 1: cut the four hero figures out of each approved race concept sheet (hi-res RGBA, no bg, no shadow)."""
import numpy as np, json, os
from PIL import Image
import morph as M

SRC = '/mnt/project-files/popple-pets/bible/character/art/races/'
OUT = os.path.join(os.path.dirname(__file__), 'cut')
K = 2688 / 2000.0  # boxes below are in 2000-wide display coords
SHEETS = {
    'sagiri': ('r02-sagiri.png', 795, {
        'boy_front': ((205, 5, 585, 812), []), 'boy_back': ((598, 8, 952, 812), [(858, 715, 960, 815)]),
        'girl_front': ((1135, 8, 1488, 812), []), 'girl_back': ((1535, 8, 1895, 812), [])}),
    'rillkin': ('r03-rillkin.png', 748, {
        'boy_front': ((55, 130, 495, 765), []), 'boy_back': ((505, 130, 850, 765), [(838, 655, 955, 765)]),
        'girl_front': ((1145, 135, 1535, 765), []), 'girl_back': ((1585, 135, 1935, 765), [])}),
    'iwabe': ('r04-iwabe.png', 692, {
        'boy_front': ((20, 8, 530, 705), []), 'boy_back': ((535, 8, 950, 705), [(878, 585, 1005, 705)]),
        'girl_front': ((1145, 8, 1525, 705), []), 'girl_back': ((1575, 30, 1955, 705), [])}),
    # v2 (owner: more whimsical / elfish): empty hands, lantern staff strapped on the back, tiptoe stance
    'yomayu': ('r05-yomayu-v2.png', 757, {
        'boy_front': ((12, 2, 445, 768), []), 'boy_back': ((450, 2, 885, 768), [(845, 680, 950, 770)]),
        'girl_front': ((1130, 2, 1535, 768), []), 'girl_back': ((1550, 2, 1995, 768), [])}),
}


def cut(race):
    fn, ground_d, figs = SHEETS[race]
    im = np.array(Image.open(SRC + fn).convert('RGB')).astype(int)
    H, W, _ = im.shape
    bgc = np.median(np.concatenate([im[0], im[-1], im[:, 0], im[:, -1]]), axis=0)
    dist = np.abs(im - bgc).sum(2)
    meta = {}
    for name, (box, excl) in figs.items():
        x0, y0, x1, y1 = [int(round(v * K)) for v in box]
        x1 = min(x1, W); y1 = min(y1, H)
        sub = im[y0:y1, x0:x1]
        d = dist[y0:y1, x0:x1]
        fg = d > 36
        # flood bg from the box border through near-bg pixels: anything enclosed survives
        bgm = ~fg
        filled = M.fill_holes(fg)
        holes = filled & ~fg
        lab, n = M.label(holes)
        sz = M.sizes(lab, n)
        dsum = np.bincount(lab.ravel(), weights=d.ravel(), minlength=n + 1)
        bad = [i for i in range(1, n + 1) if sz[i] > 120 and dsum[i] / sz[i] < 16]
        fg = filled & ~np.isin(lab, bad)
        for ex in excl:
            ex0, ey0, ex1, ey1 = [int(round(v * K)) for v in ex]
            fg[max(0, ey0 - y0):max(0, ey1 - y0), max(0, ex0 - x0):max(0, ex1 - x0)] = False
        # shadow: purple-grey pixels in a band around the ground line
        gy = int(round(ground_d * K)) - y0
        r, g, b = sub[..., 0], sub[..., 1], sub[..., 2]
        purple = (b - g > 12) & (r - g > 20) & (np.abs(r - b) < 45) & (r > 110)
        band = np.zeros_like(fg); band[max(0, gy - 26):, :] = True
        fg &= ~(purple & band)
        # also drop pale pinkish dither of the shadow edge in the band
        fg &= ~(band & (d < 110) & (b - g > 4))
        # shadow remnants: in the band keep only columns the figure occupies just above it
        above = fg[max(0, gy - 44):max(1, gy - 26)].any(0)
        cols = M.dilate(above[None, :], 6)[0]
        fg[max(0, gy - 26):, ~cols] = False
        # thin guide lines: opening, but keep whatever opening removes inside the closed body
        op = M.opening(fg, 1)
        lab, n = M.label(op)
        sz = M.sizes(lab, n)
        keep = np.isin(lab, [i for i in range(1, n + 1) if sz[i] >= 350])
        body = M.fill_holes(M.closing(keep, 2))
        fg = keep | (fg & M.dilate(keep, 2) & body)
        ys, xs = np.nonzero(fg)
        by0, by1, bx0, bx1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
        rgba = np.zeros((by1 - by0, bx1 - bx0, 4), np.uint8)
        rgba[..., :3] = sub[by0:by1, bx0:bx1]
        rgba[..., 3] = fg[by0:by1, bx0:bx1] * 255
        Image.fromarray(rgba).save(os.path.join(OUT, f'{race}_{name}.png'))
        meta[name] = dict(src_box=[int(x0 + bx0), int(y0 + by0), int(x0 + bx1), int(y0 + by1)], h=int(by1 - by0), w=int(bx1 - bx0))
        print(race, name, meta[name])
    return meta


if __name__ == '__main__':
    import sys
    p = os.path.join(OUT, 'cuts.json')
    allm = json.load(open(p)) if os.path.exists(p) else {}
    for r in (sys.argv[1:] or SHEETS):
        allm[r] = cut(r)
    json.dump(allm, open(p, 'w'), indent=1)
