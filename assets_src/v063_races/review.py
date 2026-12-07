"""v063 step 5: big review material into bible/sprites/races-v063/."""
import json, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
import anims as A

HERE = os.path.dirname(os.path.abspath(__file__))
SPR = os.path.join(HERE, '..', '..', 'assets', 'sprites', 'v063')
OUT = '/mnt/project-files/popple-pets/bible/sprites/races-v063/'
BG = (112, 132, 112)
Z = 4
SETS = {'sagiri': ['bow', 'sword', 'spear'], 'rillkin': ['knife'], 'iwabe': ['staff'], 'yomayu': ['staff']}
try:
    FONT = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 22)
    FONT_S = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 16)
except Exception:
    FONT = FONT_S = ImageFont.load_default()

_cache = {}


def sheet(name):
    if name not in _cache:
        js = json.load(open(os.path.join(SPR, name + '.json')))
        _cache[name] = (js, np.array(Image.open(os.path.join(SPR, js['image'])).convert('RGBA')))
    return _cache[name]


def frames(name, key):
    js, sh = sheet(name)
    a = js['anims'][key]
    cw, ch = js['cell']
    return [sh[f['y']:f['y'] + ch, f['x']:f['x'] + cw] for f in (js['frames'][i] for i in a['frames'])], js


def fps(name, key):
    return sheet(name)[0]['anims'][key]['fps']


def crop_union(tiles, pad=2):
    """crop tiles (same cell, same anchor) to their union bbox -> list, plus anchor offset"""
    al = np.zeros(tiles[0].shape[:2], bool)
    for t in tiles:
        al |= t[..., 3] > 0
    ys, xs = np.nonzero(al)
    y0, y1 = max(0, ys.min() - pad), min(al.shape[0], ys.max() + 1 + pad)
    x0, x1 = max(0, xs.min() - pad), min(al.shape[1], xs.max() + 1 + pad)
    return [t[y0:y1, x0:x1] for t in tiles]


def row_image(label, tiles, sublabels=None, gap=6):
    """tiles are already aligned (same size). Render at Z with labels."""
    th, tw = tiles[0].shape[:2]
    lab_h = 30
    sub_h = 20 if sublabels else 0
    W = (tw * Z + gap) * len(tiles) + 10
    img = Image.new('RGB', (max(W, 400), th * Z + lab_h + sub_h), BG)
    d = ImageDraw.Draw(img)
    d.text((6, 4), label, fill=(255, 245, 200), font=FONT)
    for i, t in enumerate(tiles):
        x = 6 + i * (tw * Z + gap)
        im = Image.fromarray(t).resize((tw * Z, th * Z), Image.NEAREST)
        img.paste(im, (x, lab_h), im)
        if sublabels:
            d.text((x + 2, lab_h + th * Z + 1), sublabels[i], fill=(235, 235, 235), font=FONT_S)
    return img


def stack(rows, title=None):
    W = max(r.width for r in rows)
    H = sum(r.height for r in rows) + (44 if title else 0)
    img = Image.new('RGB', (W, H), BG)
    y = 0
    if title:
        ImageDraw.Draw(img).text((6, 8), title, fill=(255, 255, 255), font=FONT)
        y = 44
    for r in rows:
        img.paste(r, (0, y)); y += r.height
    return img


def save_pal(img, path):
    img.convert('RGB').quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).save(path, optimize=True)
    return os.path.getsize(path)


def key_idx(anim, n):
    ev = A.EVENTS.get(anim, {})
    for k in ('hit_frame', 'release_frame', 'whistle_frame'):
        if k in ev:
            return ev[k]
    if 'hold_frames' in ev:
        return ev['hold_frames'][0]
    return n - 1


def race_sheet(race):
    rows = []
    for hero in ('boy', 'girl'):
        w0 = SETS[race][0]
        base = f'{hero}-{race}-{w0}'
        idle = [frames(base, f'idle_{d}')[0][0] for d in A.DIRS]
        rows.append(row_image(f'{hero}  idle  s / se / e / ne / n', crop_union(idle), list(A.DIRS)))
        for d in ('e', 's', 'n'):
            fr, _ = frames(base, f'walk_{d}')
            rows.append(row_image(f'{hero}  walk_{d}  (6 frames)', crop_union(fr), [str(i) for i in range(len(fr))]))
        for w in SETS[race]:
            act = f'{hero}-{race}-{w}-action'
            tiles, subs = [], []
            for anim in ['draw', 'ready'] + A.ATTACKS[w]:
                for d in ('e', 's', 'n'):
                    fr, _ = frames(act, f'{anim}_{d}')
                    k = key_idx(anim, len(fr)) if anim not in ('draw', 'ready') else len(fr) - 1 if anim == 'draw' else 0
                    tiles.append(fr[k]); subs.append(f'{anim} {d}')
            tiles = crop_union(tiles)
            # wrap rows of 9
            for i in range(0, len(tiles), 9):
                rows.append(row_image(f'{hero}  {w}: key frames (hit / release / hold) in e, s, n' if i == 0 else '', tiles[i:i + 9], subs[i:i + 9]))
            fr, _ = frames(act, 'roll_e')
            fr2, _ = frames(act, 'hurt_e')
            if w == SETS[race][0]:
                rows.append(row_image(f'{hero}  roll_e (5) + hurt_e (2)', crop_union(fr + fr2), [f'roll {i}' for i in range(len(fr))] + ['hurt 0', 'hurt 1']))
    img = stack(rows, f'{race.capitalize()} v063 - cut from the concept + side pose sheets, shown at 4x (nearest)')
    p = os.path.join(OUT, f'race-{race}-sheet.png')
    s = save_pal(img, p)
    if s > 900_000:  # drop to 3x if needed
        global Z
        print('too big', s)
    print(p, img.size, s)


def compare(race):
    tiles = []
    man = json.load(open(os.path.join(SPR, 'manifest.json')))
    for hero in ('boy', 'girl'):
        base = f'{hero}-{race}-{SETS[race][0]}'
        spr_s = crop_union([frames(base, 'idle_s')[0][0]])[0]
        spr_e = crop_union([frames(base, 'idle_e')[0][0]])[0]
        spr_n = crop_union([frames(base, 'idle_n')[0][0]])[0]
        for view, spr, src in (('front', spr_s, f'cut/{race}_{hero}_front.png'), ('side', spr_e, f'cut/pose_{race}_{hero}_1.png'),
                               ('back', spr_n, f'cut/{race}_{hero}_back.png')):
            con = Image.open(os.path.join(HERE, src)).convert('RGBA')
            th = spr.shape[0] * Z
            con = con.resize((max(1, int(con.width * th / con.height)), th), Image.LANCZOS)
            tiles.append((f'{hero} {view}: concept | sprite 4x', con, Image.fromarray(spr).resize((spr.shape[1] * Z, th), Image.NEAREST)))
    H = max(t[1].height for t in tiles) + 40
    W = sum(t[1].width + t[2].width + 50 for t in tiles) + 20
    img = Image.new('RGB', (W, H), BG)
    d = ImageDraw.Draw(img)
    x = 10
    for lab, con, spr in tiles:
        y = 34 + (H - 34 - con.height)
        img.paste(con, (x, y), con); img.paste(spr, (x + con.width + 12, y), spr)
        d.text((x, 6), lab, fill=(255, 245, 200), font=FONT_S)
        x += con.width + spr.width + 50
    p = os.path.join(OUT, f'compare-{race}.png')
    print(p, img.size, save_pal(img, p))


def gif(path, seq, z=Z):
    """seq: list of (tile, duration_ms, label). tiles share cell+anchor size per group -> pad to common size."""
    # pad to common canvas (anchor bottom-centre)
    tw = max(t.shape[1] for t, _, _ in seq); th = max(t.shape[0] for t, _, _ in seq)
    allt = []
    for t, dur, lab in seq:
        c = np.zeros((th, tw, 4), np.uint8)
        y0 = th - t.shape[0]; x0 = (tw - t.shape[1]) // 2
        c[y0:, x0:x0 + t.shape[1]] = t
        allt.append(c)
    allt = crop_union(allt, 3)
    frames_ = []
    for c, (_, dur, lab) in zip(allt, seq):
        im = Image.new('RGB', (c.shape[1] * z, c.shape[0] * z + 26), BG)
        sp = Image.fromarray(c).resize((c.shape[1] * z, c.shape[0] * z), Image.NEAREST)
        im.paste(sp, (0, 26), sp)
        ImageDraw.Draw(im).text((4, 3), lab, fill=(255, 245, 200), font=FONT_S)
        frames_.append(im.quantize(colors=128, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
    frames_[0].save(path, save_all=True, append_images=frames_[1:], duration=[d for _, d, _ in seq], loop=0, optimize=True, disposal=1)
    s = os.path.getsize(path)
    print(path, s, len(seq), 'WARN >600KB' if s > 600_000 else '')
    return s


def gifs(race):
    for hero in ('boy', 'girl'):
        base = f'{hero}-{race}-{SETS[race][0]}'
        seq = []
        for d in ('s', 'e', 'n'):
            fr, js = frames(base, f'walk_{d}')
            for rep in range(2):
                seq += [(f, 1000 // fps(base, f'walk_{d}'), f'walk {d}') for f in fr]
        gif(os.path.join(OUT, f'race-{race}-{hero}-walk.gif'), seq)
        seq = []
        fr, _ = frames(base, 'walk_e')
        for rep in range(3):
            seq += [(f, 100, 'walk e') for f in fr]
        fr, _ = frames(base, 'run_e')
        for rep in range(2):
            seq += [(f, 1000 // 14, 'run e') for f in fr]
        gif(os.path.join(OUT, f'race-{race}-{hero}-walk-e.gif'), seq)
        for w in SETS[race]:
            act = f'{hero}-{race}-{w}-action'
            suffix = '' if len(SETS[race]) == 1 else f'-{w}'
            for d, tag in (('s', ''), ('e', '-e')):
                seq = []
                for anim in ['draw'] + A.ATTACKS[w] + ['ready']:
                    fr, _ = frames(act, f'{anim}_{d}')
                    dur = 1000 // fps(act, f'{anim}_{d}')
                    ev = A.EVENTS.get(anim, {})
                    for i, f in enumerate(fr):
                        hold = 3 if i in ev.get('hold_frames', []) or i == key_idx(anim, len(fr)) and anim not in ('draw', 'ready') else 1
                        seq.append((f, dur * hold, f'{w} {anim} {d}'))
                    if anim == 'ready':
                        seq += [(f, 250, f'{w} ready {d}') for f in fr] * 2
                    else:
                        seq.append((fr[-1], 160, f'{w} {anim} {d}'))
                gif(os.path.join(OUT, f'race-{race}-{hero}-attack{tag}{suffix}.gif'), seq)


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for race in (sys.argv[1:] or SETS):
        race_sheet(race)
        compare(race)
        gifs(race)
