#!/usr/bin/env python3
"""Popple Pets sprite pre-scale step (Godot project). Adapted from sprites/v3/tools/slice.py.

usage (from the repo root): python3 tools/prescale_sprites.py
Writes assets/sprites/{boy,girl,foxkit,froggle}.png + .json at game size:
hero 52 px, fox kit 25 px, Froggle 15 px (Jerome, Dec 3 9:53 PM: scale the hero down, keep Popple sizes).
All scaling happens here, offline. The game never scales sprites at runtime (nearest filter, 1:1).

Original v3 notes: Popple Pets v3 sprite pipeline: slice loose-row AI sheets -> aligned, downscaled pixel-art sheets.

usage: python3 slice.py OUTDIR [--hero 52|64]
Steps per character:
 1. rows by alpha projection (alpha>40), runs merged across gaps < 12px
 2. frames by connected components inside each row band; components clustered by x with a gap
    threshold; small detached bits (fx, droplets, flames, shadows) merged into the nearest main frame;
    count checked against the expected list and fixed (merge closest pair / report)
 3. each frame cut, anchored on (main-body centroid x, lowest opaque y = foot/shadow baseline),
    padded into one uniform cell per character
 4. premultiplied box-average downscale to game size, binary alpha (>=50%), light shared-palette quantize
"""
import json, sys, os
import numpy as np
from PIL import Image, ImageFilter
SHARP = 70
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, 'assets_src', 'sprites-hf') + os.sep
A_THR = 40

# The AI sheets draw each row at a different scale (side rows ~15% smaller than front rows, Froggle's
# hop rows ~30% smaller than idle, foxkit fire-breath ~35% larger than trot). Each row is normalised on
# its rest pose: ('median' = median frame height | 'f0' = first frame height) -> target * factor.
HERO_NORM = {'walk-down': ('median', 1.0), 'walk-left': ('median', 1.0), 'walk-right': ('median', 1.0),
             'walk-up': ('median', 0.98), 'attack': ('f0', 1.0)}
CHARS = {
    'froggle': dict(rows=[('idle', 6, 6), ('hop-right', 8, 12), ('hop-down', 8, 12), ('hop-up', 8, 12), ('cheer-spit', 6, 9)],
                    measure='idle', target=15, mirror={'hop-left': 'hop-right'},
                    norm={'idle': ('median', 1.0), 'hop-right': ('f0', 1.0), 'hop-down': ('f0', 1.0), 'hop-up': ('f0', 1.0), 'cheer-spit': ('f0', 1.0)}),
    'boy': dict(rows=[('walk-down', 8, 10), ('walk-left', 8, 10), ('walk-right', 8, 10), ('walk-up', 8, 10), ('attack', 6, 14)],
                measure='walk-down', target=52, norm=dict(HERO_NORM)),
    'girl': dict(rows=[('walk-down', 8, 10), ('walk-left', 8, 10), ('walk-right', 8, 10), ('walk-up', 8, 10), ('attack', 6, 12)],
                 measure='walk-down', target=52, norm=dict(HERO_NORM)),
    'foxkit': dict(rows=[('idle', 6, 6), ('trot-left', 8, 12), ('trot-right', 8, 12), ('trot-down', 8, 12), ('trot-up', 8, 12), ('fire-breath', 6, 12)],
                   measure='trot-left', target=25,
                   norm={'idle': ('median', 1.15), 'trot-left': ('median', 1.0), 'trot-right': ('median', 1.0), 'trot-down': ('median', 1.25),
                         'trot-up': ('median', 1.1), 'fire-breath': ('f0', 1.0)}),
}
RATIO = {'hero': 52, 'foxkit': 20, 'froggle': 12}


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


def slice_char(name, cfg, log):
    im = np.pad(np.array(Image.open(SRC + name + '-raw.png').convert('RGBA')), ((8, 8), (8, 8), (0, 0)))
    a = im[:, :, 3]
    m = a > A_THR
    m = ndimage.binary_opening(m, iterations=1)  # drop matting speckle
    prof = m.sum(1)
    rws = [r for r in runs(prof > 2, 12) if r[1] - r[0] > 30]
    exp = cfg['rows']
    log.append(f'{name}: {len(rws)} rows detected (expected {len(exp)}): {rws}')
    assert len(rws) == len(exp), (name, rws)
    frames = {}
    for (y0, y1), (anim, n_exp, fps) in zip(rws, exp):
        band = m[y0:y1]
        lab, n = ndimage.label(band, structure=np.ones((3, 3)))
        objs = ndimage.find_objects(lab)
        areas = ndimage.sum(band, lab, range(1, n + 1))
        comps = [dict(id=i + 1, x0=s[1].start, x1=s[1].stop, y0=s[0].start, y1=s[0].stop, area=float(areas[i]))
                 for i, s in enumerate(objs) if areas[i] >= 12]
        big = max(c['area'] for c in comps)
        main = sorted([c for c in comps if c['area'] >= 0.12 * big], key=lambda c: c['x0'])
        small = [c for c in comps if c['area'] < 0.12 * big]
        # cluster main comps by x-gap threshold (a sprite split into body + detached shadow / limb)
        GAP = 14
        clusters = []
        for c in main:
            if clusters and c['x0'] - clusters[-1]['x1'] < GAP:
                cl = clusters[-1]; cl['ids'].append(c['id']); cl['x1'] = max(cl['x1'], c['x1']); cl['area'] += c['area']
                if c['area'] > cl['main_area']:
                    cl['main'] = c['id']; cl['main_area'] = c['area']
            else:
                clusters.append(dict(ids=[c['id']], x0=c['x0'], x1=c['x1'], area=c['area'], main=c['id'], main_area=c['area']))
        # small bits -> nearest cluster by horizontal distance (0 if overlapping)
        for c in small:
            cx = (c['x0'] + c['x1']) / 2
            def dist(cl):
                if c['x1'] >= cl['x0'] and c['x0'] <= cl['x1']:
                    return 0
                return min(abs(c['x0'] - cl['x1']), abs(cl['x0'] - c['x1']))
            best = min(clusters, key=dist)
            best['ids'].append(c['id']); best['x0'] = min(best['x0'], c['x0']); best['x1'] = max(best['x1'], c['x1'])
        note = ''
        while len(clusters) > n_exp:  # merge the closest neighbouring pair
            gaps = [clusters[i + 1]['x0'] - clusters[i]['x1'] for i in range(len(clusters) - 1)]
            i = int(np.argmin(gaps)); A, B = clusters[i], clusters[i + 1]
            A['ids'] += B['ids']; A['x1'] = B['x1']
            if B['main_area'] > A['main_area']:
                A['main'], A['main_area'] = B['main'], B['main_area']
            del clusters[i + 1]; note += f' merged pair at gap {gaps[i]}px;'
        if len(clusters) < n_exp:
            note += f' only {len(clusters)} frames present (expected {n_exp}) - kept as a {len(clusters)}-frame cycle;'
        log.append(f'  {anim}: rows y{y0}-{y1}, {len(main)} main + {len(small)} small comps -> {len(clusters)} frames (expected {n_exp}).{note}')
        fl = []
        for cl in clusters:
            sel = np.isin(lab, cl['ids'])
            ys, xs = np.nonzero(sel)
            bx0, bx1, by0, by1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
            # soft alpha mask: keep original alpha for pixels near the selected comps
            near = ndimage.binary_dilation(sel, iterations=3)
            crop = im[y0 + by0 - 3:y0 + by1 + 3, bx0 - 3:bx1 + 3].copy()
            nearp = np.pad(near, ((3, 3), (0, 0)))
            nm = nearp[by0:by1 + 6, bx0 - 3:bx1 + 3]
            crop[:, :, 3] = np.where(nm, crop[:, :, 3], 0)
            mm = lab == cl['main']
            mys, mxs = np.nonzero(mm)
            # anchor: x = centroid of the main body, y = lowest opaque row (foot / shadow baseline)
            ax = mxs.mean() - (bx0 - 3)
            ay = (by1 - 1) - (by0 - 3)
            fl.append(dict(img=crop, ax=ax, ay=ay, h=by1 - by0, raw=[int(bx0), int(y0 + by0), int(bx1 - bx0), int(by1 - by0)]))
        frames[anim] = dict(frames=fl, fps=fps)
    return frames


def downscale(img, s):
    """premultiplied box average by scale s, then binary alpha."""
    f = img.astype(np.float64) / 255.0
    pm = np.dstack([f[:, :, :3] * f[:, :, 3:4], f[:, :, 3:4]])
    H, W = img.shape[:2]
    w, h = max(1, round(W * s)), max(1, round(H * s))
    chans = [np.array(Image.fromarray(pm[:, :, k].astype(np.float32), 'F').resize((w, h), Image.BOX)) for k in range(4)]
    al = np.clip(chans[3], 0, 1)
    rgb = np.dstack(chans[:3]) / np.maximum(al[:, :, None], 1e-6)
    rgb8 = Image.fromarray((np.clip(rgb, 0, 1) * 255).round().astype(np.uint8), 'RGB')
    if SHARP:  # light post-downscale unsharp (radius 1) to restore edge contrast lost to box averaging
        rgb8 = rgb8.filter(ImageFilter.UnsharpMask(radius=1.0, percent=SHARP, threshold=2))
    out = np.dstack([np.array(rgb8), np.where(al >= 0.5, 255, 0)]).astype(np.uint8)
    out[out[:, :, 3] == 0, :3] = 0
    return out


def build(name, cfg, frames, target, outdir, log):
    # scale from the measure row's median frame height (frame bbox incl. contact shadow)
    scales = {}
    for anim, d in frames.items():
        ref, fac = cfg['norm'][anim]
        hs = [f['h'] for f in d['frames']]
        rh = float(np.median(hs)) if ref == 'median' else float(hs[0])
        scales[anim] = target * fac / rh
        log.append(f'  {anim}: scale {scales[anim]:.4f} ({ref} raw height {rh:.0f}px -> {target * fac:.1f}px)')
    s = scales[cfg['measure']]
    # build per-frame small images on a supersampled grid aligned to anchor -> integer placement
    smalls = {}
    for anim, d in frames.items():
        lst = []
        s = scales[anim]
        for f in d['frames']:
            img = f['img']
            # shift so the anchor lands exactly on a scaled pixel boundary: pad left/top to make ax*s, ay*s integral
            px = (np.ceil(f['ax'] * s) / s) - f['ax']
            py = (np.ceil((f['ay'] + 1) * s) / s) - (f['ay'] + 1)
            pl, pt = int(round(px)), int(round(py))
            img = np.pad(img, ((pt, 0), (pl, 0), (0, 0)))
            sm = downscale(img, s)
            ax = int(round((f['ax'] + pl) * s)); ay = int(round((f['ay'] + 1 + pt) * s))  # ay = foot line (exclusive)
            ys, xs = np.nonzero(sm[:, :, 3])
            if len(ys) == 0:
                continue
            lst.append(dict(img=sm, ax=ax, ay=ay))
        smalls[anim] = lst
    for dst, srcn in cfg.get('mirror', {}).items():
        smalls[dst] = [dict(img=f['img'][:, ::-1].copy(), ax=f['img'].shape[1] - f['ax'], ay=f['ay']) for f in smalls[srcn]]
        frames[dst] = dict(fps=frames[srcn]['fps'])
    # uniform cell: max extents around anchor
    L = R = U = D = 0
    for lst in smalls.values():
        for f in lst:
            a = f['img'][:, :, 3] > 0
            ys, xs = np.nonzero(a)
            L = max(L, f['ax'] - xs.min()); R = max(R, xs.max() + 1 - f['ax'])
            U = max(U, f['ay'] - ys.min()); D = max(D, ys.max() + 1 - f['ay'])
    pad = 1
    L += pad; R += pad; U += pad; D = max(D, 0) + pad
    L = R = int(max(L, R)); U = int(U); D = int(D)  # symmetric so anchor is centered (mirroring safe)
    cw, ch = L + R, U + D
    order = [r[0] for r in cfg['rows']] + list(cfg.get('mirror', {}).keys())
    ncol = max(len(smalls[a]) for a in order)
    sheet = np.zeros((ch * len(order), cw * ncol, 4), np.uint8)
    meta = dict(image=f'{name}.png', cell=[cw, ch], anchor=[L, U], scale={k: round(v, 5) for k, v in scales.items()}, target_height=target, anims={}, frames=[])
    for r, anim in enumerate(order):
        ids = []
        for c, f in enumerate(smalls[anim]):
            img = f['img']
            tys, txs = np.nonzero(img[:, :, 3])  # trim to the opaque bbox so offsets never go negative
            img = img[tys.min():tys.max() + 1, txs.min():txs.max() + 1]
            ox = c * cw + L - (f['ax'] - txs.min()); oy = r * ch + U - (f['ay'] - tys.min())
            h, w = img.shape[:2]
            region = sheet[oy:oy + h, ox:ox + w]
            msk = img[:, :, 3] > 0
            region[msk] = img[msk]
            ids.append(len(meta['frames']))
            meta['frames'].append(dict(anim=anim, i=c, x=c * cw, y=r * ch, w=cw, h=ch))
        loop = not (anim in ('attack', 'cheer-spit', 'fire-breath'))
        fps = frames[anim]['fps']
        if anim.startswith('walk') and len(ids) == 7:
            fps = round(fps * 7 / 8, 2)
        meta['anims'][anim] = dict(row=r, frames=ids, count=len(ids), fps=fps, loop=loop)
    # light shared-palette quantize (no dither), alpha stays binary
    rgba = Image.fromarray(sheet, 'RGBA')
    ncolors = 64 if target >= 40 else 40
    q = rgba.convert('RGB').quantize(colors=ncolors, method=Image.MEDIANCUT, dither=Image.NONE).convert('RGB')
    out = np.dstack([np.array(q), sheet[:, :, 3]])
    out[out[:, :, 3] == 0, :3] = 0
    Image.fromarray(out, 'RGBA').save(os.path.join(outdir, f'{name}.png'), optimize=True)
    meta['palette_colors'] = ncolors
    meta['anchor_note'] = 'anchor = [x, y] inside each cell: x = body centre, y = foot/shadow baseline (row below the lowest opaque pixel). Draw a frame at (worldX - anchor[0], worldY - anchor[1]).'
    json.dump(meta, open(os.path.join(outdir, f'{name}.json'), 'w'), indent=1)
    log.append(f'  cell {cw}x{ch}, anchor {L},{U}, sheet {sheet.shape[1]}x{sheet.shape[0]}, {ncolors} colours')
    return out, meta


if __name__ == '__main__':
    # Default: the heroes' ATTACK rows only, at the v4 hero height (58 px), into assets/sprites/attack/.
    # Movement sheets (idle / walk / run / roll) are the production v4 sheets in assets/sprites/v4/,
    # which have no attack row yet. Same raw art (sprites-hf), same 58 px scale, so they line up.
    #   --all [--hero 52]  rebuild every v3-style sheet (walk + attack for heroes, fox kit, Froggle) into OUTDIR
    SHARP = int(sys.argv[sys.argv.index('--sharp') + 1]) if '--sharp' in sys.argv else SHARP
    if '--all' in sys.argv:
        outdir = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith('--') else os.path.join(ROOT, 'assets_src', 'v3-rebuild')
        hero = int(sys.argv[sys.argv.index('--hero') + 1]) if '--hero' in sys.argv else 52
        k = hero / 52.0
        os.makedirs(outdir, exist_ok=True)
        log = [f'hero target {hero}px (world factor {k:.3f})']
        for name, cfg in CHARS.items():
            fr = slice_char(name, cfg, log)
            build(name, cfg, fr, round(cfg['target'] * k) if name not in ('boy', 'girl') else hero, outdir, log)
    else:
        outdir = os.path.join(ROOT, 'assets', 'sprites', 'attack')
        os.makedirs(outdir, exist_ok=True)
        hero = int(sys.argv[sys.argv.index('--hero') + 1]) if '--hero' in sys.argv else 58
        log = [f'hero attack rows at {hero}px']
        for name in ('boy', 'girl'):
            cfg = dict(CHARS[name])
            fr = slice_char(name, cfg, log)
            fr = {'attack': fr['attack']}
            cfg['rows'] = [r for r in cfg['rows'] if r[0] == 'attack']
            cfg['measure'] = 'attack'
            out, meta = build(name + '-attack', cfg, fr, hero, outdir, log)
    open(os.path.join(outdir, 'slice-log.txt'), 'w').write('\n'.join(log) + '\n')
    print('\n'.join(log))
