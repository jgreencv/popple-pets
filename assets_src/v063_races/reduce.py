"""v063 step 2: reduce a hi-res cut to game pixels: premultiplied box filter, light unsharp, snap to a k-means
palette taken from the concept itself (no dither), binary alpha, clean 1 px dark outline."""
import numpy as np, os, json
from PIL import Image, ImageFilter
import morph as M

HERE = os.path.dirname(os.path.abspath(__file__))
HUNFOLK_FIG = 78          # px figure height of the 96 px Hunfolk cell
REL = {'sagiri': 1.30, 'iwabe': 1.05, 'yomayu': 1.00, 'rillkin': 0.72}
FACTOR = 1.25             # global upscale for readability (Hunfolk would render at the same factor)
ALPHA_T = 0.38


def kmeans(px, k, it=18, seed=1):
    rng = np.random.default_rng(seed)
    px = px.astype(np.float32)
    # init: k-means++ lite
    c = [px[rng.integers(len(px))]]
    for _ in range(k - 1):
        d = np.min(((px[:, None, :] - np.array(c)[None]) ** 2).sum(2), axis=1)
        c.append(px[rng.choice(len(px), p=d / d.sum())])
    c = np.array(c)
    for _ in range(it):
        lab = np.argmin(((px[:, None, :] - c[None]) ** 2).sum(2), axis=1)
        for j in range(k):
            m = lab == j
            if m.any():
                c[j] = px[m].mean(0)
    return c


def weights():
    return np.array([0.30, 0.59, 0.11]) ** 0.5 * 1.7


def nearest(img, pal):
    w = weights()
    a = img.reshape(-1, 3).astype(np.float32) * w
    p = pal.astype(np.float32) * w
    idx = np.empty(len(a), np.int32)
    for s in range(0, len(a), 20000):
        idx[s:s + 20000] = np.argmin(((a[s:s + 20000, None] - p[None]) ** 2).sum(2), axis=1)
    return idx.reshape(img.shape[:2])


def palette_for(hires_list, k=40):
    px = np.concatenate([h[h[..., 3] > 0][:, :3] for h in hires_list])
    rng = np.random.default_rng(3)
    px = px[rng.choice(len(px), min(len(px), 12000), replace=False)]
    pal = kmeans(px, k)
    return np.clip(np.round(pal), 0, 255).astype(np.uint8)


def reduce(hires, scale, pal, ink):
    """hires RGBA uint8 -> small RGBA uint8 (binary alpha). scale = small/hires."""
    h, w = hires.shape[:2]
    # pad so the box filter grid starts at the feet line (bottom) and centre
    ow, oh = max(1, int(round(w * scale))), max(1, int(round(h * scale)))
    a = hires[..., 3:4].astype(np.float32) / 255
    pre = np.concatenate([hires[..., :3] * a, a * 255], 2).astype(np.float32)
    chans = [np.array(Image.fromarray(pre[..., i]).resize((ow, oh), Image.BOX)) for i in range(4)]
    al = chans[3] / 255
    rgb = np.stack(chans[:3], 2) / np.maximum(al, 1e-3)[..., None]
    rgb = np.clip(rgb, 0, 255)
    # light unsharp so detail survives the snap
    blur = np.array(Image.fromarray(rgb.astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))).astype(np.float32)
    rgb = np.clip(rgb + 0.55 * (rgb - blur), 0, 255)
    mask = al >= ALPHA_T
    # drop specks
    lab, n = M.label(mask)
    sz = M.sizes(lab, n)
    mask &= np.isin(lab, [i for i in range(1, n + 1) if sz[i] >= 6])
    idx = nearest(rgb, pal)
    out = np.zeros((oh, ow, 4), np.uint8)
    out[..., :3] = pal[idx]
    out[..., 3] = mask * 255
    outline(out, ink)
    return out


def outline(arr, ink):
    op = arr[..., 3] > 0
    edge = op & ~M.erode(op, 1, diag=False)
    lum = arr[..., :3].astype(int) @ np.array([30, 59, 11]) / 100
    arr[edge & (lum > 70)] = list(ink) + [255]
    # single orphan opaque pixels -> remove
    nb = M.shift(op, 1, 0) | M.shift(op, -1, 0) | M.shift(op, 0, 1) | M.shift(op, 0, -1)
    arr[op & ~nb] = 0


INKS = {'sagiri': (38, 26, 40), 'rillkin': (40, 22, 18), 'iwabe': (44, 26, 22), 'yomayu': (36, 26, 44)}


def build(race, factor=FACTOR):
    cuts = json.load(open(os.path.join(HERE, 'cut', 'cuts.json')))[race]
    names = ['boy_front', 'boy_back', 'girl_front', 'girl_back']
    def ld(n):
        p = os.path.join(HERE, 'cut', f'{race}_{n}_clean.png')
        return np.array(Image.open(p if os.path.exists(p) else os.path.join(HERE, 'cut', f'{race}_{n}.png')))
    hi = {n: ld(n) for n in names}
    raw = {n: np.array(Image.open(os.path.join(HERE, 'cut', f'{race}_{n}.png'))) for n in names}
    target = HUNFOLK_FIG * REL[race] * factor
    scale = target / cuts['boy_front']['h']
    out = {}
    for hero in ('boy', 'girl'):
        pose_hi = []
        pj = os.path.join(HERE, 'cut', 'poses.json')
        pmeta = json.load(open(pj)).get(f'{race}_{hero}') if os.path.exists(pj) else None
        if pmeta:
            for k in range(6):
                a = np.array(Image.open(os.path.join(HERE, 'cut', f'pose_{race}_{hero}_{k + 1}.png')))
                pad = pmeta[k]['ground'] + 1 - pmeta[k]['box'][3]
                if pad > 0:
                    a = np.concatenate([a, np.zeros((pad,) + a.shape[1:], np.uint8)], 0)
                pose_hi.append(a)
        pal = palette_for([raw[f'{hero}_front'], raw[f'{hero}_back']] + pose_hi[:1] + pose_hi[3:], 44)
        pal = np.vstack([pal, np.array(INKS[race], np.uint8)[None]])
        for v in ('front', 'back'):
            sm = reduce(hi[f'{hero}_{v}'], scale, pal, INKS[race])
            out[f'{hero}_{v}'] = sm
            os.makedirs(os.path.join(HERE, 'small'), exist_ok=True)
            Image.fromarray(sm).save(os.path.join(HERE, 'small', f'{race}_{hero}_{v}.png'))
        for item in ('lantern', 'gourd'):
            p = os.path.join(HERE, 'cut', f'{race}_{hero}_{item}.png')
            if os.path.exists(p):
                it = reduce(np.array(Image.open(p)), scale, pal, INKS[race])
                Image.fromarray(it).save(os.path.join(HERE, 'small', f'{race}_{hero}_{item}.png'))
        if pose_hi:
            fh = out[f'{hero}_front'].shape[0]
            ps = fh / float(pose_hi[0].shape[0])
            for k, a in enumerate(pose_hi):
                sm = reduce(a, ps, pal, INKS[race])
                # keep the ground row at the bottom (reduce rounds the height)
                Image.fromarray(sm).save(os.path.join(HERE, 'small', f'pose_{race}_{hero}_{k + 1}.png'))
            json.dump({'scale': ps}, open(os.path.join(HERE, 'small', f'pose_{race}_{hero}.json'), 'w'))
        # raw front (with prop) for reference
        sm = reduce(raw[f'{hero}_front'], scale, pal, INKS[race])
        Image.fromarray(sm).save(os.path.join(HERE, 'small', f'{race}_{hero}_front_raw.png'))
    json.dump({'scale': scale, 'factor': factor}, open(os.path.join(HERE, 'small', f'{race}_scale.json'), 'w'))
    return out, scale


if __name__ == '__main__':
    import sys
    for r in (sys.argv[1:] or list(REL)):
        o, s = build(r)
        print(r, 'scale', round(s, 4), {k: v.shape[:2] for k, v in o.items()})
