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


def reduce(hires, scale, pal, ink, dark=False, sharp=0.55):
    """hires RGBA uint8 -> small RGBA uint8 (binary alpha). scale = small/hires.
    dark=True keeps thin dark lines (lashes, pupils, mouth) that a box filter would average away (faces)."""
    h, w = hires.shape[:2]
    # pad so the box filter grid starts at the feet line (bottom) and centre
    ow, oh = max(1, int(round(w * scale))), max(1, int(round(h * scale)))
    a = hires[..., 3:4].astype(np.float32) / 255
    pre = np.concatenate([hires[..., :3] * a, a * 255], 2).astype(np.float32)
    chans = [np.array(Image.fromarray(pre[..., i]).resize((ow, oh), Image.BOX)) for i in range(4)]
    al = chans[3] / 255
    rgb = np.stack(chans[:3], 2) / np.maximum(al, 1e-3)[..., None]
    rgb = np.clip(rgb, 0, 255)
    if dark:
        lumh = (hires[..., :3].astype(np.float32) @ np.array([0.3, 0.59, 0.11], np.float32))
        dk = ((lumh < 80) & (hires[..., 3] > 127)).astype(np.float32)
        dfrac = np.array(Image.fromarray(dk * 255).resize((ow, oh), Image.BOX)) / 255
        drgb = np.stack([np.array(Image.fromarray(hires[..., i].astype(np.float32) * dk).resize((ow, oh), Image.BOX))
                         for i in range(3)], 2) / np.maximum(dfrac, 1e-3)[..., None]
        sel = (dfrac > 0.28) & (al > 0.5)
        rgb[sel] = drgb[sel]
    # light unsharp so detail survives the snap
    blur = np.array(Image.fromarray(rgb.astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))).astype(np.float32)
    rgb = np.clip(rgb + sharp * (rgb - blur), 0, 255)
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


# Yomayu v2 (owner: whimsical, elfish faces): the head gets a larger share. Rects are in the plain reduction's
# pixels: (x0, y0, x1, y1 = neck line, neck x). The head crop is re-reduced from the hi-res art at HEAD_K x the
# figure scale with dark lines kept, then pasted over the old head, bottom-centred on the neck point.
HEAD_K = 1.3
HEADS = {
    ('yomayu', 'boy'): {'front': (8, 0, 50, 22, 29), 'back': (8, 0, 48, 21, 28),
                        1: (6, 0, 42, 25, 30), 2: (8, 0, 46, 25, 32), 3: (8, 0, 42, 24, 30),
                        4: (4, 0, 35, 32, 26), 5: (18, 0, 50, 28, 40), 6: (40, 0, 68, 25, 57)},
    ('yomayu', 'girl'): {'front': (5, 0, 48, 26, 26), 'back': (5, 0, 52, 26, 28),
                         1: (3, 0, 34, 25, 24), 2: (10, 0, 46, 25, 32), 3: (10, 0, 40, 24, 30),
                         4: (6, 0, 38, 30, 28), 5: (18, 0, 57, 26, 48), 6: (32, 0, 70, 26, 58)},
}


# hand-placed face features in the hi-res front cuts (eye centres, mouth): at ~12 px a face needs drawn eyes
FACES = {('yomayu', 'boy'): dict(eyes=[(331, 159), (381, 159)], mouth=(367, 187)),
         ('yomayu', 'girl'): dict(eyes=[(200, 197), (245, 186)], mouth=(220, 224))}
EYE_LASH, EYE_IRIS, EYE_PUPIL, MOUTH = (58, 30, 34), (240, 168, 48), (92, 48, 26), (168, 74, 70)


def stamp_face(out, feats, blink=False):
    """2x2 eyes (lash row over iris + pupil) and a 2 px smile; blink=True draws closed eyes (one lash row)."""
    cx = sum(e[0] for e in feats['eyes']) / 2.0
    for ex, ey in feats['eyes']:
        ex, ey = int(round(ex)), int(round(ey))
        inner = 1 if ex < cx else 0  # pupil on the side nearer the nose
        if blink:
            skin = out[ey + 1, ex].copy() if out[ey + 1, ex, 3] else out[ey, ex]
            out[ey, ex:ex + 2] = skin
            out[ey + 1, ex:ex + 2] = list(EYE_LASH) + [255]
            continue
        out[ey, ex:ex + 2] = list(EYE_LASH) + [255]
        out[ey + 1, ex:ex + 2] = list(EYE_IRIS) + [255]
        out[ey + 1, ex + inner] = list(EYE_PUPIL) + [255]
    mx, my = [int(round(v)) for v in feats['mouth']]
    out[my, mx:mx + 2] = list(MOUTH) + [255]


def stamp_side(out, feats):
    """profile eye facing right: trimmed brim row (skin), lash row, iris + pupil in front; 1 px smile."""
    (ex, ey), = feats['eyes']
    skin = out[ey + 3, ex].copy()
    if not skin[3]:
        skin = np.array([236, 184, 150, 255], np.uint8)
    out[ey - 1, ex:ex + 2] = skin
    out[ey, ex:ex + 2] = list(EYE_LASH) + [255]
    out[ey + 1, ex] = list(EYE_IRIS) + [255]
    out[ey + 1, ex + 1] = list(EYE_PUPIL) + [255]
    mx, my = feats['mouth']
    out[my, mx] = list(MOUTH) + [255]


def head_pass(sm, hires, scale, pal, ink, rect, face=None, src=None, rot=0):
    """enlarge the head of a reduced figure: returns a new small image (taller by the head growth).
    src=(hires2, rect2): take the head from another figure (the clean idle head) instead of this one's;
    rot: degrees (counter-clockwise) about the neck point, applied to the hi-res head before reduction."""
    x0, y0, x1, y1, nx = rect
    shi, (sx0, sy0, sx1, sy1, snx) = (src if src else (hires, rect))
    hy0, hy1 = int(round(sy0 / scale)), int(round(sy1 / scale))
    hx0, hx1 = int(round(sx0 / scale)), int(round(sx1 / scale))
    crop = shi[max(0, hy0):hy1, max(0, hx0):hx1].copy()
    nxc, nyc = snx / scale - max(0, hx0), crop.shape[0]  # neck point in crop pixels
    if rot:
        P = crop.shape[0] // 2
        crop = np.pad(crop, ((P, P), (P, P), (0, 0)))
        crop = np.array(Image.fromarray(crop).rotate(rot, resample=Image.BICUBIC, center=(nxc + P, nyc + P)))
        nxc, nyc = nxc + P, nyc + P
    k = scale * HEAD_K
    big = reduce(crop, k, pal, ink, dark=True, sharp=0.8)
    ys, xs = np.nonzero(big[..., 3])
    cy0, cx0 = (ys.min(), xs.min()) if len(ys) else (0, 0)
    big = big[cy0:, cx0:]
    bh, bw = big.shape[:2]
    # paste position: the neck point lands on (nx, y1)
    px = int(round(nx - nxc * k)) + cx0
    py = int(round(y1 - nyc * k)) + cy0
    top = max(0, -py); left = max(0, -px); right = max(0, px + bw - sm.shape[1])
    out = np.zeros((sm.shape[0] + top, sm.shape[1] + left + right, 4), np.uint8)
    out[top:, left:left + sm.shape[1]] = sm
    out[top + y0:top + y1, left + x0:left + x1] = 0
    py += top; px += left
    reg = out[py:py + bh, px:px + bw]
    m = big[..., 3] > 0
    reg[m] = big[m]
    # re-outline the seam where the old neck meets the new head
    outline(out, ink)
    feats = None
    if face:  # map hi-res feature points through the head re-reduction; eye point = top-left of the 2x2 eye
        import math
        P0 = (crop.shape[0] - (hy1 - max(0, hy0))) // 2 if rot else 0
        def mp(X, Y):
            xc, yc = X - max(0, hx0) + P0, Y - max(0, hy0) + P0
            if rot:
                a = math.radians(rot); dx, dy = xc - nxc, yc - nyc
                xc, yc = nxc + math.cos(a) * dx + math.sin(a) * dy, nyc - math.sin(a) * dx + math.cos(a) * dy
            return (px - cx0 + xc * k, py - cy0 + yc * k)
        feats = dict(eyes=[(lambda q: (q[0] - 1, q[1] - 1))(mp(*e)) for e in face['eyes']], mouth=(lambda q: (q[0] - 1, q[1]))(mp(*face['mouth'])))
        feats = dict(eyes=[(int(round(x)), int(round(y))) for x, y in feats['eyes']],
                     mouth=tuple(int(round(v)) for v in feats['mouth']))
        (stamp_side if len(feats['eyes']) == 1 else stamp_face)(out, feats)
    return out, left, top, feats


# noisy heads (lunge, crouch): reuse the clean idle head (pose 1), rotated (deg, counter-clockwise) about the neck
HEAD_FROM_IDLE = {('yomayu', 'boy'): {5: 6, 6: -10}, ('yomayu', 'girl'): {5: 6, 6: -10}}

# hi-res face edits so the girl's face clears her hat and hair (cut-image pixels):
#   ('lift', y_top, y_cut, dy, x0, x1): rows [y_top, y_cut) move up dy (the brim tilts back over the crown);
#                                         the opened rows repeat row y_cut (forehead / hair)
#   ('pull', y0, y1, x_hair, dx): rows [y0, y1) left of x_hair move left dx (hair and ear off the cheek);
#                                  the opened columns repeat column x_hair (cheek)
FACE_EDITS = {('yomayu', 'girl'): {
    'front': [('lift', 100, 170, 20, 140, 360)],
    1: [('pull', 120, 205, 205, 12)], 2: [('pull', 120, 205, 245, 12)],
    3: [('pull', 120, 205, 185, 12)], 4: [('pull', 115, 200, 195, 12)]}}
# side-view eye + mouth (pose cut pixels): the brim edge sits on the eye at game size, so the eye is drawn and the
# row above it is trimmed to skin. Heads reused from pose 1 take pose 1's points.
SIDE_FACES = {('yomayu', 'girl'): {1: dict(eyes=[(232, 142)], mouth=(245, 165)), 2: dict(eyes=[(295, 147)], mouth=(302, 170)),
                                   3: dict(eyes=[(237, 150)], mouth=(255, 170)), 4: dict(eyes=[(235, 160)], mouth=(247, 182))}}


def face_edit(a, edits):
    a = a.copy()
    for e in edits:
        if e[0] == 'lift':
            _, yt, yc, dy, x0, x1 = e
            x1 = min(x1, a.shape[1])
            blk = a[yt:yc, x0:x1].copy()
            dst = a[yt - dy:yc - dy, x0:x1]
            m = blk[..., 3] > 0
            dst[m] = blk[m]
            row = a[yc:yc + 1, x0:x1]
            a[yc - dy:yc, x0:x1] = np.where(row[..., 3:4] > 0, row, a[yc - dy:yc, x0:x1])
        else:
            _, y0, y1, xh, dx = e
            seg = a[y0:y1, dx:xh].copy()
            a[y0:y1, 0:xh - dx] = seg
            col = a[y0:y1, xh:xh + 1]
            a[y0:y1, xh - dx:xh] = np.repeat(col, dx, 1)
    return a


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
        edits = FACE_EDITS.get((race, hero), {})
        for k in range(len(pose_hi)):
            if k + 1 in edits:
                pose_hi[k] = face_edit(pose_hi[k], edits[k + 1])
        if 'front' in edits:
            hi[f'{hero}_front'] = face_edit(hi[f'{hero}_front'], edits['front'])
        pal = palette_for([raw[f'{hero}_front'], raw[f'{hero}_back']] + pose_hi[:1] + pose_hi[3:], 44)
        heads = HEADS.get((race, hero))
        if heads:  # face colours (iris amber, lash brown, cheek) get their own palette slots
            r = heads['front']
            fc = raw[f'{hero}_front'][int(r[1] / scale):int(r[3] / scale), int(r[0] / scale):int(r[2] / scale)]
            pal = np.vstack([pal, palette_for([fc], 14)])
        pal = np.vstack([pal, np.array(INKS[race], np.uint8)[None]])
        for v in ('front', 'back'):
            sm = reduce(hi[f'{hero}_{v}'], scale, pal, INKS[race])
            if heads:
                face = FACES.get((race, hero)) if v == 'front' else None
                sm, _, _, feats = head_pass(sm, hi[f'{hero}_{v}'], scale, pal, INKS[race], heads[v], face)
                if feats:
                    json.dump(feats, open(os.path.join(HERE, 'small', f'{race}_{hero}_face.json'), 'w'))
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
            if heads:  # pose scale from the plain body height (the head pass adds height on top)
                fh = int(round(raw[f'{hero}_front'].shape[0] * scale))
            ps = fh / float(pose_hi[0].shape[0])
            for k, a in enumerate(pose_hi):
                sm = reduce(a, ps, pal, INKS[race])
                if heads:
                    reuse = HEAD_FROM_IDLE.get((race, hero), {})
                    sf = SIDE_FACES.get((race, hero), {})
                    if k + 1 in reuse:
                        sm, _, _, _ = head_pass(sm, a, ps, pal, INKS[race], heads[k + 1], face=sf.get(1),
                                                src=(pose_hi[0], heads[1]), rot=reuse[k + 1])
                    else:
                        sm, _, _, _ = head_pass(sm, a, ps, pal, INKS[race], heads[k + 1], face=sf.get(k + 1))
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
