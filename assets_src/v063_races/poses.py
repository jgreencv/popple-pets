"""v063 step 1c: cut the six side-view (facing right) figures out of each pose sheet
bible/character/art/races/poses/p0x-<race>-<hero>.png and erase loose effects (orbs, trails)."""
import numpy as np, os, json, sys
from PIL import Image
import morph as M

SRC = '/mnt/project-files/popple-pets/bible/character/art/races/poses/'
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, 'cut')
FILES = {'sagiri': 'p02', 'rillkin': 'p03', 'iwabe': 'p04', 'yomayu': 'p05'}
VARIANT = {'yomayu': '-v2'}  # Yomayu v2 sheets (owner: more whimsical / elfish), staff on the back, no loose orbs
K = 2688 / 2000.0
# effect erasers in 2000-wide display coords: ('circle', cx, cy, r, mode) / ('box', x0, y0, x1, y1, mode)
# mode 'all' = every pixel, 'fx' = pale / bluish / glow pixels only (keeps wood, skin, cloth)
ERASE = {
    ('iwabe', 'boy'): {4: [('circle', 1158, 370, 40, 'fx')], 5: [('box', 1482, 450, 1630, 560, 'fx'), ('circle', 1592, 498, 34, 'all')]},
    ('iwabe', 'girl'): {4: [('circle', 1181, 338, 26, 'fx')], 5: [('box', 1545, 400, 1650, 490, 'all')]},
}


def fx_pixels(rgb):
    r, g, b = [rgb[..., i].astype(int) for i in range(3)]
    mx = np.maximum(np.maximum(r, g), b); mn = np.minimum(np.minimum(r, g), b)
    sat = (mx - mn) / np.maximum(mx, 1)
    lumv = (r * 30 + g * 59 + b * 11) // 100
    bluish = (b >= r - 8) & (b > g - 30)
    glow = (lumv > 200) & (sat < 0.45)
    return bluish | glow


def cut(race, hero):
    im = np.array(Image.open(f'{SRC}{FILES[race]}-{race}{VARIANT.get(race, "")}-{hero}.png').convert('RGB')).astype(int)
    H, W, _ = im.shape
    bgc = np.median(np.concatenate([im[0], im[-1], im[:, 0], im[:, -1]]), axis=0)
    d = np.abs(im - bgc).sum(2)
    fg = d > 36
    # thin baseline rule under the figures (v2 sheets): rows that run nearly the full sheet width; boots stop on it
    rule = fg.mean(1) > 0.85
    if rule.any():
        fg[M.dilate(rule[:, None], 1, diag=False)[:, 0]] = False
    filled = M.fill_holes(fg)
    holes = filled & ~fg
    lab, n = M.label(holes)
    sz = M.sizes(lab, n)
    dsum = np.bincount(lab.ravel(), weights=d.ravel(), minlength=n + 1)
    fg = filled & ~np.isin(lab, [i for i in range(1, n + 1) if sz[i] > (1500 if race in VARIANT else 80) and dsum[i] / sz[i] < 16])
    # effects
    yy, xx = np.mgrid[0:H, 0:W]
    lab, n = M.label(fg)
    sz = M.sizes(lab, n)
    fg &= np.isin(lab, [i for i in range(1, n + 1) if sz[i] >= 40])
    ys, xs = np.nonzero(fg)
    ground = int(np.percentile(ys, 99.9))
    top = ys.min()
    lab, n = M.label(fg)
    sz = M.sizes(lab, n)
    meta = []
    order = sorted(range(1, n + 1), key=lambda i: -sz[i])
    bodies = sorted(order[:6], key=lambda i: np.nonzero((lab == i).any(0))[0].min())
    figs = [lab == i for i in bodies]
    rng = np.random.default_rng(0)
    samp = []
    for f in figs:
        yb, xb = np.nonzero(f)
        k = rng.choice(len(yb), min(4000, len(yb)), replace=False)
        samp.append(np.stack([yb[k], xb[k]], 1).astype(float))
    for i in order[6:]:
        yc, xc = np.nonzero(lab == i)
        k = rng.choice(len(yc), min(300, len(yc)), replace=False)
        pts = np.stack([yc[k], xc[k]], 1).astype(float)
        dists = [np.min(((pts[:, None] - s_[None]) ** 2).sum(2)) for s_ in samp]
        figs[int(np.argmin(dists))] |= lab == i
    for k in range(6):
        m = figs[k]
        for e in ERASE.get((race, hero), {}).get(k + 1, []):
            if e[0] == 'circle':
                cx, cy, r = e[1] * K, e[2] * K, e[3] * K
                z = (xx - cx) ** 2 + (yy - cy) ** 2 <= r * r
            else:
                z = np.zeros_like(m); z[int(e[2] * K):int(e[4] * K), int(e[1] * K):int(e[3] * K)] = True
            if e[-1] == 'fx':
                z &= fx_pixels(im)
                z = M.dilate(z, 2) & (M.dilate(z, 2) & (d < 400))  # take the effect's outline ring too
                z &= ~(~fx_pixels(im) & (np.abs(im[..., 0] - im[..., 2]) > 60))  # keep warm wood
            m &= ~z
        # drop crumbs left by erasing
        l2, n2 = M.label(m)
        s2 = M.sizes(l2, n2)
        m &= np.isin(l2, [i for i in range(1, n2 + 1) if s2[i] >= 150])
        ys, xs = np.nonzero(m)
        y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
        rgba = np.zeros((y1 - y0, x1 - x0, 4), np.uint8)
        rgba[..., :3] = im[y0:y1, x0:x1]
        rgba[..., 3] = m[y0:y1, x0:x1] * 255
        Image.fromarray(rgba).save(os.path.join(OUT, f'pose_{race}_{hero}_{k + 1}.png'))
        meta.append(dict(box=[int(x0), int(y0), int(x1), int(y1)], ground=ground))
    return meta


if __name__ == '__main__':
    allm = {}
    for race in (sys.argv[1:] or FILES):
        for hero in ('boy', 'girl'):
            allm[f'{race}_{hero}'] = cut(race, hero)
            print(race, hero, [m['box'] for m in allm[f'{race}_{hero}']])
    p = os.path.join(OUT, 'poses.json')
    old = json.load(open(p)) if os.path.exists(p) else {}
    old.update(allm)
    json.dump(old, open(p, 'w'), indent=1)
