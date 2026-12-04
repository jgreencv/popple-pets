#!/usr/bin/env python3
"""Popple Pets v4 sprite pipeline: grid-style AI sheets (one image per animation, one row per direction)
-> one aligned, downscaled pixel-art sheet + JSON per character.

usage: python3 slice4.py RAWDIR OUTDIR [--only name] [--sharp 70] [--target boy=44,girl=44]
RAWDIR holds <char>-<anim>.png. Config below (CHARS) lists rows/dirs/frames/fps per animation.

Per character:
 1. rows by alpha projection, frames by connected components clustered on x (small FX bits merged to nearest)
 2. idle image: one scale for the whole image so the SOUTH idle rest pose = target height (tall standing pose)
 3. every other row: scaled so its median frame height matches the idle row of the same direction x a pose
    factor (walk 1.0, run ~0.97...). 'image' rows (roll / attack fx) instead reuse the median scale of the
    image's measurable rows or of the character's standing rows (balls / lunges can't be measured).
 4. anchor = (body centroid x, foot/shadow baseline y); uniform symmetric cell; premultiplied box downscale,
    unsharp, binary alpha, shared palette quantize.
"""
import json, sys, os
import numpy as np
from PIL import Image, ImageFilter, ImageDraw
from scipy import ndimage

A_THR = 110   # some generations carry a light semi-transparent haze (alpha <= ~130); real pixels and drawn shadows are ~240+
CUT = 80      # alpha below this is dropped from crops (haze), then binary alpha after downscale
SHARP = 70
HERO_DIRS = ['s', 'se', 'e', 'ne', 'n']
POP_DIRS = ['s', 'e', 'n']
HERO_MIRROR = {'sw': 'se', 'w': 'e', 'nw': 'ne'}
POP_MIRROR = {'w': 'e'}

def hero(target):
    return dict(target=target, dirs=HERO_DIRS, mirror=HERO_MIRROR, colors=64, anims=[
        # name, frames, fps, loop, norm ('idle' | ('pose', factor) | 'image')
        ('idle', 4, 5, True, 'idle'),
        ('walk', 8, 10, True, ('pose', 1.0)),
        ('run', 8, 14, True, ('pose', 1.0)),
        ('roll', 6, 14, False, ('frames', [0, 5], 0.86)),  # first/last = crouch-ready stance
        # v0.2 (Godot): 8-direction attack rows (boy slash / girl orb cast), Higgsfield gpt_image_2_6, 5 rows x 6 frames
        ('attack', 6, 14, False, ('frames', [0, 5], 0.92)),
    ])

def popple(target, move):
    return dict(target=target, dirs=POP_DIRS, mirror=POP_MIRROR, colors=40, anims=[
        ('idle', 4, 5, True, 'idle'),
        (move, 6, 10, True, ('frames', [0, 5], 1.0) if move == 'hop' else ('pose', 1.0)),
        ('attack', 6, 12, False, ('frames', [0, 5], 1.0)),
        ('hurt', 4, 10, False, ('frames', [3], 1.0)),
    ])

# v3 hero was 64px; Jerome asked for ~10% smaller -> 58px. Popples keep their v3 pixel sizes.
CHARS = {
    'boy': hero(58),
    'girl': hero(58),
    'foxkit': popple(25, 'trot'),
    'froggle': popple(15, 'hop'),
}
def popple25(slug, target, move, colors=40):
    c = popple(target, move)
    c['colors'] = colors
    c['anims'] = [('idle', 6, 6, True, 'idle'),
                  (move, 6, 10, True, ('pose', 1.0)),
                  ('attack', 6, 12, False, ('frames', [0, 5], 1.0)),
                  ('hurt', 6, 10, False, ('frames', [0, 5], 1.0))]
    c['files'] = {'idle': (f'{slug}-a.png', 0, 6), move: (f'{slug}-a.png', 3, 6),
                  'attack': (f'{slug}-b.png', 0, 6), 'hurt': (f'{slug}-b.png', 3, 6)}
    return c

# popples-25 #1-#6 (baby stage). target = south idle height in px at 480x270 native
CHARS.update({
    'p01-froggle': popple25('p01-froggle', 15, 'hop'),
    'p02-ripplet': popple25('p02-ripplet', 15, 'lope'),
    'p03-dipdot': popple25('p03-dipdot', 15, 'hop'),
    'p04-koiloo': popple25('p04-koiloo', 15, 'swim'),
    'p05-gillbub': popple25('p05-gillbub', 11, 'crawl'),
    'p06-kindlit': popple25('p06-kindlit', 24, 'trot'),
})
# rows drawn facing the wrong way by the generator: (char, anim, dir) -> mirror horizontally
FLIP = set()
# rows to replace by another row of the same image when the generator botched them: (char, anim, dir) -> dir
REPLACE = {}


def runs(on, min_gap):
    out, i, n = [], 0, len(on)
    while i < n:
        if on[i]:
            j = i
            while j < n and on[j]:
                j += 1
            out.append([i, j]); i = j
        else:
            i += 1
    merged = []
    for r in out:
        if merged and r[0] - merged[-1][1] < min_gap:
            merged[-1][1] = r[1]
        else:
            merged.append(r)
    return merged


def find_rows(m, n_exp, strict=False):
    prof = m.sum(1)
    for gap in (12, 20, 30, 6, 3):
        rws = [r for r in runs(prof > 2, gap) if r[1] - r[0] > 25]
        if len(rws) == n_exp:
            return rws
    if strict:
        return None
    # fall back: split at the n_exp-1 deepest minima of the profile between evenly spaced guesses
    H = len(prof); rws = []
    ys = np.nonzero(prof > 2)[0]; y0, y1 = ys.min(), ys.max() + 1
    cuts = [y0]
    for k in range(1, n_exp):
        g = y0 + (y1 - y0) * k // n_exp; w = (y1 - y0) // (n_exp * 3)
        seg = prof[g - w:g + w]; cuts.append(g - w + int(np.argmin(seg)))
    cuts.append(y1)
    return [[cuts[k], cuts[k + 1]] for k in range(n_exp)]


def frames_in_band(im, m, y0, y1, n_exp, log, tag):
    band = m[y0:y1]
    lab, n = ndimage.label(band, structure=np.ones((3, 3)))
    objs = ndimage.find_objects(lab)
    areas = ndimage.sum(band, lab, range(1, n + 1))
    comps = [dict(id=i + 1, x0=s[1].start, x1=s[1].stop, y0=s[0].start, y1=s[0].stop, area=float(areas[i]))
             for i, s in enumerate(objs) if areas[i] >= 12]
    big = max(c['area'] for c in comps)
    main = sorted([c for c in comps if c['area'] >= 0.12 * big], key=lambda c: c['x0'])
    small = [c for c in comps if c['area'] < 0.12 * big]
    clusters = []
    for c in main:
        if clusters and c['x0'] - clusters[-1]['x1'] < 14:
            cl = clusters[-1]; cl['ids'].append(c['id']); cl['x1'] = max(cl['x1'], c['x1'])
            if c['area'] > cl['main_area']:
                cl['main'] = c['id']; cl['main_area'] = c['area']
        else:
            clusters.append(dict(ids=[c['id']], x0=c['x0'], x1=c['x1'], main=c['id'], main_area=c['area']))
    for c in small:
        def dist(cl):
            if c['x1'] >= cl['x0'] and c['x0'] <= cl['x1']:
                return 0
            return min(abs(c['x0'] - cl['x1']), abs(cl['x0'] - c['x1']))
        best = min(clusters, key=dist)
        if dist(best) > 60 or (c['y1'] < 0.08 * (y1 - y0) and dist(best) > 0):
            continue  # stray haze / speck far from every frame
        best['ids'].append(c['id']); best['x0'] = min(best['x0'], c['x0']); best['x1'] = max(best['x1'], c['x1'])
    note = ''
    while len(clusters) > n_exp:
        gaps = [clusters[i + 1]['x0'] - clusters[i]['x1'] for i in range(len(clusters) - 1)]
        i = int(np.argmin(gaps)); A, B = clusters[i], clusters[i + 1]
        A['ids'] += B['ids']; A['x1'] = B['x1']
        if B['main_area'] > A['main_area']:
            A['main'], A['main_area'] = B['main'], B['main_area']
        del clusters[i + 1]; note += f' merged pair (gap {gaps[i]}px);'
    if len(clusters) < n_exp:
        note += f' ONLY {len(clusters)} frames (expected {n_exp});'
    log.append(f'  {tag}: y{y0}-{y1}, {len(main)} main + {len(small)} small comps -> {len(clusters)} frames.{note}')
    fl = []
    for cl in clusters:
        sel = np.isin(lab, cl['ids'])
        ys, xs = np.nonzero(sel)
        bx0, bx1, by0, by1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
        near = ndimage.binary_dilation(sel, iterations=3)
        crop = im[y0 + by0 - 3:y0 + by1 + 3, bx0 - 3:bx1 + 3].copy()
        nm = np.pad(near, ((3, 3), (0, 0)))[by0:by1 + 6, bx0 - 3:bx1 + 3]
        crop[:, :, 3] = np.where(nm & (crop[:, :, 3] >= CUT), crop[:, :, 3], 0)
        mys, mxs = np.nonzero(lab == cl['main'])
        fl.append(dict(img=crop, ax=mxs.mean() - (bx0 - 3), ay=(by1 - 1) - (by0 - 3), h=by1 - by0, w=bx1 - bx0))
    return fl


def dehalo(im, thr):
    """Remove a white glow halo: cut alpha below thr, then peel near-neutral bright pixels that are connected to
    the transparent background (the halo rim). Cream fur / bellies are warmer than neutral and survive."""
    im = im.copy(); a = im[:, :, 3]
    a[a <= thr] = 0
    rgb = im[:, :, :3].astype(int)
    halo = (rgb.min(2) > 200) & ((rgb.max(2) - rgb.min(2)) < 30) & (a > 0)
    reach = halo | (a == 0)
    lab, _ = ndimage.label(reach)
    outside = np.unique(lab[a == 0])
    kill = halo & np.isin(lab, outside[outside > 0])
    a[kill] = 0
    im[:, :, 3] = a
    return im


def load_anim(path, dirs, n_exp, log, char, anim, row_off=0, total_rows=None):
    im = np.pad(np.array(Image.open(path).convert('RGBA')), ((8, 8), (8, 8), (0, 0)))
    # some generations wrap every frame in a soft white glow that bridges rows: raise the threshold until rows separate
    for thr in (A_THR, 170, 220, 245):
        m = ndimage.binary_opening(im[:, :, 3] > thr, iterations=1)
        rws = find_rows(m, total_rows or len(dirs), strict=True)
        if rws:
            break
    if thr != A_THR:
        log.append(f'  ({os.path.basename(path)}: glow halo, alpha threshold raised to {thr})')
        im = dehalo(im, thr)
    if not rws:
        rws = find_rows(m, total_rows or len(dirs))
    rws = rws[row_off:row_off + len(dirs)]
    log.append(f'{char}/{anim}: {os.path.basename(path)} rows {rws}')
    out = {}
    for (y0, y1), d in zip(rws, dirs):
        fl = frames_in_band(im, m, y0, y1, n_exp, log, f'{anim}_{d}')
        if (char, anim, d) in FLIP:
            for f in fl:
                f['img'] = f['img'][:, ::-1].copy(); f['ax'] = f['img'].shape[1] - f['ax']
            log.append(f'    {anim}_{d}: mirrored (generator drew it facing the other way)')
        out[d] = fl
    for (c, a, d), src in REPLACE.items():
        if c == char and a == anim:
            out[d] = out[src]; log.append(f'    {anim}_{d}: replaced by {anim}_{src}')
    return out


def downscale(img, s):
    f = img.astype(np.float64) / 255.0
    pm = np.dstack([f[:, :, :3] * f[:, :, 3:4], f[:, :, 3:4]])
    H, W = img.shape[:2]
    w, h = max(1, round(W * s)), max(1, round(H * s))
    chans = [np.array(Image.fromarray(pm[:, :, k].astype(np.float32), 'F').resize((w, h), Image.BOX)) for k in range(4)]
    al = np.clip(chans[3], 0, 1)
    rgb = np.dstack(chans[:3]) / np.maximum(al[:, :, None], 1e-6)
    rgb8 = Image.fromarray((np.clip(rgb, 0, 1) * 255).round().astype(np.uint8), 'RGB')
    if SHARP:
        rgb8 = rgb8.filter(ImageFilter.UnsharpMask(radius=1.0, percent=SHARP, threshold=2))
    out = np.dstack([np.array(rgb8), np.where(al >= 0.5, 255, 0)]).astype(np.uint8)
    out[out[:, :, 3] == 0, :3] = 0
    return out


def build(char, cfg, rawdir, outdir, log):
    T = cfg['target']; dirs = cfg['dirs']
    data = {}
    for anim, n, fps, loop, norm in cfg['anims']:
        if 'files' in cfg:  # two animations per generated image (popples-25 sheets)
            fname, off, tot = cfg['files'][anim]
            data[anim] = load_anim(os.path.join(rawdir, fname), dirs, n, log, char, anim, off, tot)
        else:
            data[anim] = load_anim(os.path.join(rawdir, f'{char}-{anim}.png'), dirs, n, log, char, anim)
    med = lambda fl: float(np.median([f['h'] for f in fl]))
    # idle: one image scale from the south rest pose
    s_idle = T / med(data['idle']['s'])
    ref_h = {d: med(data['idle'][d]) * s_idle for d in dirs}  # target px height per direction
    scales = {}
    for d in dirs:
        scales[('idle', d)] = s_idle
    for anim, n, fps, loop, norm in cfg['anims'][1:]:
        row = {}
        for d in dirs:
            fl = data[anim][d]
            if norm[0] == 'pose':
                h = med(fl)
            else:
                idx = [i for i in norm[1] if i < len(fl)] or [0]
                h = float(np.mean([fl[i]['h'] for i in idx]))
            row[d] = ref_h[d] * norm[1 if norm[0] == 'pose' else 2] / h
        m = float(np.median(list(row.values())))
        for d in dirs:  # per-row normalisation, clamped to +-8% of the image median so one odd row can't explode
            scales[(anim, d)] = float(np.clip(row[d], m * 0.92, m * 1.08))
            if abs(row[d] / m - 1) > 0.08:
                log.append(f'  WARN {anim}_{d}: row scale {row[d]:.4f} is {100 * (row[d] / m - 1):+.0f}% off the image median, clamped')
    # drift report
    for (anim, d), s in scales.items():
        h = med(data[anim][d]) * s
        log.append(f'  {anim}_{d}: scale {s:.4f}, median frame height {h:.1f}px (idle_{d} {ref_h[d]:.1f}px)')
    smalls = {}
    for anim, n, fps, loop, norm in cfg['anims']:
        for d in dirs:
            s = scales[(anim, d)]; lst = []
            for f in data[anim][d]:
                img = f['img']
                px = (np.ceil(f['ax'] * s) / s) - f['ax']
                py = (np.ceil((f['ay'] + 1) * s) / s) - (f['ay'] + 1)
                pl, pt = int(round(px)), int(round(py))
                img = np.pad(img, ((pt, 0), (pl, 0), (0, 0)))
                sm = downscale(img, s)
                if not sm[:, :, 3].any():
                    continue
                ys, xs = np.nonzero(sm[:, :, 3])  # trim to the opaque bbox so placement never goes negative
                y0_, x0_ = ys.min(), xs.min()
                sm = sm[y0_:ys.max() + 1, x0_:xs.max() + 1]
                lst.append(dict(img=sm, ax=int(round((f['ax'] + pl) * s)) - x0_, ay=int(round((f['ay'] + 1 + pt) * s)) - y0_))
            smalls[f'{anim}_{d}'] = (lst, fps, loop)
    L = R = U = D = 0
    for lst, _, _ in smalls.values():
        for f in lst:
            ys, xs = np.nonzero(f['img'][:, :, 3])
            L = max(L, f['ax'] - xs.min()); R = max(R, xs.max() + 1 - f['ax'])
            U = max(U, f['ay'] - ys.min()); D = max(D, ys.max() + 1 - f['ay'])
    L = R = int(max(L, R)) + 1; U = int(U) + 1; D = int(max(D, 0)) + 1
    cw, ch = L + R, U + D
    order = list(smalls.keys())
    ncol = max(len(v[0]) for v in smalls.values())
    sheet = np.zeros((ch * len(order), cw * ncol, 4), np.uint8)
    meta = dict(image=f'{char}.png', cell=[cw, ch], anchor=[L, U], target_height=T, native_resolution=[480, 270],
                directions=dirs, mirror=cfg['mirror'], anims={}, frames=[])
    for r, key in enumerate(order):
        lst, fps, loop = smalls[key]; ids = []
        for c, f in enumerate(lst):
            img = f['img']; ox = c * cw + L - f['ax']; oy = r * ch + U - f['ay']
            h, w = img.shape[:2]
            region = sheet[oy:oy + h, ox:ox + w]; msk = img[:, :, 3] > 0; region[msk] = img[msk]
            ids.append(len(meta['frames']))
            meta['frames'].append(dict(anim=key, i=c, x=c * cw, y=r * ch, w=cw, h=ch, grid_index=r * ncol + c))
        meta['anims'][key] = dict(row=r, frames=ids, grid_frames=[r * ncol + c for c in range(len(ids))],
                                  count=len(ids), fps=fps, loop=loop)
    meta['columns'] = ncol
    meta['ids_note'] = ('anims[].frames index into the frames[] list; anims[].grid_frames are row*columns+col indices, '
                        'which is what Phaser load.spritesheet / Godot hframes-vframes number the cells.')
    rgba = Image.fromarray(sheet, 'RGBA')
    q = rgba.convert('RGB').quantize(colors=cfg['colors'], method=Image.MEDIANCUT, dither=Image.NONE).convert('RGB')
    out = np.dstack([np.array(q), sheet[:, :, 3]]); out[out[:, :, 3] == 0, :3] = 0
    Image.fromarray(out, 'RGBA').save(os.path.join(outdir, f'{char}.png'), optimize=True)
    meta['palette_colors'] = cfg['colors']
    meta['anchor_note'] = ('anchor = [x, y] inside every cell: x = body centre, y = foot/shadow baseline. Draw a frame at '
                           '(worldX - anchor[0], worldY - anchor[1]). Missing directions in "mirror" = flipX of the listed row.')
    json.dump(meta, open(os.path.join(outdir, f'{char}.json'), 'w'), indent=1)
    log.append(f'  => cell {cw}x{ch}, anchor {L},{U}, sheet {sheet.shape[1]}x{sheet.shape[0]}, {len(order)} rows')
    previews(char, out, meta, outdir)


BG = (62, 52, 84)
def previews(char, sheet, meta, outdir, Z=4):
    im = Image.fromarray(sheet, 'RGBA'); cw, ch = meta['cell']; ax, ay = meta['anchor']
    # 4x static preview with row labels and baseline marks
    lab_w = 70
    pv = Image.new('RGBA', (im.width * Z + lab_w, im.height * Z), BG + (255,))
    dr = ImageDraw.Draw(pv)
    for key, a in meta['anims'].items():
        y = a['row'] * ch * Z
        if a['row'] % 2:
            dr.rectangle([lab_w, y, pv.width, y + ch * Z - 1], fill=(70, 60, 94, 255))
        dr.line([(lab_w, y + ay * Z), (pv.width, y + ay * Z)], fill=(90, 78, 116, 255))
        dr.text((4, y + ch * Z // 2 - 6), key, fill=(255, 240, 210, 255))
    pv.alpha_composite(im.resize((im.width * Z, im.height * Z), Image.NEAREST), (lab_w, 0))
    pv.convert('RGB').save(os.path.join(outdir, f'{char}-preview-4x.png'))
    # one GIF per animation: all directions side by side
    os.makedirs(os.path.join(outdir, 'gif'), exist_ok=True)
    groups = {}
    for key in meta['anims']:
        anim, d = key.rsplit('_', 1); groups.setdefault(anim, []).append(key)
    for anim, keys in groups.items():
        n = max(meta['anims'][k]['count'] for k in keys); fps = meta['anims'][keys[0]]['fps']
        frames = []
        for t in range(n * 2):
            c = Image.new('RGBA', (cw * len(keys), ch + 3), BG + (255,))
            ImageDraw.Draw(c).line([(0, ay), (c.width, ay)], fill=(80, 68, 104, 255))
            for j, k in enumerate(keys):
                ids = meta['anims'][k]['frames']; f = meta['frames'][ids[t % len(ids)]]
                c.alpha_composite(im.crop((f['x'], f['y'], f['x'] + cw, f['y'] + ch)), (j * cw, 0))
            c = c.resize((c.width * Z, c.height * Z), Image.NEAREST)
            frames.append(c.convert('RGB').quantize(colors=255, dither=Image.NONE))
        frames[0].save(os.path.join(outdir, 'gif', f'{char}-{anim}.gif'), save_all=True, append_images=frames[1:],
                       duration=int(1000 / fps), loop=0, disposal=1)


if __name__ == '__main__':
    rawdir, outdir = sys.argv[1], sys.argv[2]
    if '--sharp' in sys.argv:
        SHARP = int(sys.argv[sys.argv.index('--sharp') + 1])
    only = sys.argv[sys.argv.index('--only') + 1].split(',') if '--only' in sys.argv else list(CHARS)
    if '--target' in sys.argv:  # e.g. --target boy=44,girl=44 (v4.1 hero test: Jerome found 58 px too big)
        for kv in sys.argv[sys.argv.index('--target') + 1].split(','):
            k, v = kv.split('='); CHARS[k]['target'] = int(v)
    flips = os.path.join(rawdir, 'fixes.json')
    if os.path.exists(flips):
        fx = json.load(open(flips))
        FLIP |= {tuple(x) for x in fx.get('flip', [])}
        REPLACE.update({tuple(k.split('/')): v for k, v in fx.get('replace', {}).items()})
    os.makedirs(outdir, exist_ok=True)
    for char in only:
        log = []
        build(char, CHARS[char], rawdir, outdir, log)
        open(os.path.join(outdir, f'slice-log-{char}.txt'), 'w').write('\n'.join(log) + '\n')
        print('\n'.join(log))
