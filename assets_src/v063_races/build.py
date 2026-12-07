"""v063 step 4: render every set (race x hero x weapon) into game sheets + JSON + manifest.
Run: python3 build.py [race ...]   (after extract.py, clean.py, reduce.py)"""
import json, os, sys, math
import numpy as np
from PIL import Image
import anims as A
from rig import Puppet

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
OUT = os.path.join(ROOT, 'assets', 'sprites', 'v063')
DIRS = ['s', 'se', 'e', 'ne', 'n']
SETS = {'sagiri': ['bow', 'sword', 'spear'], 'rillkin': ['knife'], 'iwabe': ['staff'], 'yomayu': ['staff']}
HEROES = ['boy', 'girl']
ACTION_BASE = ['roll', 'hurt', 'draw', 'ready']


class Ctx:
    pass


_pups = {}
_sides = {}
SIDE_DIRS = ('e', 'se')


def side(race, hero):
    if (race, hero) not in _sides:
        from side import Side
        _sides[(race, hero)] = Side(race, hero)
    return _sides[(race, hero)]


def pup(race, hero, view):
    k = (race, hero, view)
    if k not in _pups:
        _pups[k] = Puppet(race, hero, view)
    return _pups[k]


def render_anim(race, hero, kind, anim, d):
    if d in SIDE_DIRS:
        import side as SD
        sd = side(race, hero)
        return [(sd.frame(p), SD.CX, SD.GY) for p in SD.seq(race, kind, anim)]
    a_fin, f_fin, fs, art = A.DIRS[d]
    p = pup(race, hero, art)
    faces = p.sp['faces']
    if art == 'front':
        mirror = faces == 'l'
    else:
        mirror = (faces == 'l') if d == 'ne' else False
    c = Ctx()
    c.pup, c.kind, c.fs = p, kind, fs
    c.a = ((180 - a_fin) if mirror else a_fin)
    c.a = (c.a + 180) % 360 - 180
    c.f = -f_fin if mirror else f_fin
    frames = []
    for pose, w in A.FUNCS[anim](c):
        fr, hand = p.compose(pose, w)
        ax, ay = int(math.floor(p.feet_x)), p.ground
        if mirror:
            fr = fr[:, ::-1].copy()
            ax = fr.shape[1] - 1 - ax
        frames.append((fr, ax, ay))
    return frames


def anim_list(kind, sheet):
    return A.LOCO if sheet == 'loco' else ACTION_BASE + A.ATTACKS[kind]


def extents(frames):
    l = r = t = 0
    for fr, ax, ay in frames:
        ys, xs = np.nonzero(fr[..., 3])
        if not len(ys):
            continue
        l = max(l, ax - xs.min()); r = max(r, xs.max() - ax); t = max(t, ay - ys.min())
        assert ys.max() <= ay, 'below ground'
    return l, r, t


MARGIN = {'yomayu': 3}  # punch.py grows the outline 1 px: rebuilt sets keep >= 2 px of empty margin after it


def cell_for(ext, race=None):
    l, r, t = ext
    m = MARGIN.get(race, 2)
    half = max(l, r) + m
    cw = int(math.ceil(2 * half / 4.0) * 4)
    ch = int(math.ceil((t + 2 * m) / 4.0) * 4)
    return [cw, ch], [cw // 2, ch - m]


def to_cell(fr, ax, ay, cell, anchor, m=2):
    cw, ch = cell
    out = np.zeros((ch, cw, 4), np.uint8)
    x0, y0 = ax - anchor[0], ay - anchor[1]
    H, W = fr.shape[:2]
    sx0, sy0 = max(0, x0), max(0, y0)
    sx1, sy1 = min(W, x0 + cw), min(H, y0 + ch)
    out[sy0 - y0:sy1 - y0, sx0 - x0:sx1 - x0] = fr[sy0:sy1, sx0:sx1]
    # nothing may be cut: compare opaque counts
    assert (fr[..., 3] > 0).sum() == (out[..., 3] > 0).sum(), 'frame cut by cell'
    a = out[..., 3] > 0
    assert not (a[0].any() or a[-1].any() or a[:, 0].any() or a[:, -1].any()), 'opaque pixel on cell border'
    if m > 2:
        assert not (a[:m - 1].any() or a[1 - m:].any() or a[:, :m - 1].any() or a[:, 1 - m:].any()), 'margin under %d px' % (m - 1)
    return out


def write_sheet(name, rows, cell, anchor, kind, race, hero, target_h, note):
    cols = max(len(fr) for _, fr in rows)
    cw, ch = cell
    sheet = np.zeros((ch * len(rows), cw * cols, 4), np.uint8)
    meta_anims, frames_meta = {}, []
    for r, (key, frs) in enumerate(rows):
        ids, grid = [], []
        for i, fr in enumerate(frs):
            sheet[r * ch:(r + 1) * ch, i * cw:(i + 1) * cw] = fr
            ids.append(len(frames_meta)); grid.append(r * cols + i)
            frames_meta.append({'anim': key, 'i': i, 'x': i * cw, 'y': r * ch, 'w': cw, 'h': ch})
        base = key.rsplit('_', 1)[0]
        e = {'row': r, 'frames': ids, 'grid_frames': grid, 'count': len(frs), 'fps': A.FPS[base],
             'loop': base in A.LOOP, 'mode': 'loop' if base in A.LOOP else 'once'}
        if base in A.EVENTS:
            ev = dict(A.EVENTS[base])
            e['events'] = ev
        meta_anims[key] = e
    op = sheet[..., 3] > 0
    pal = sorted({'#%02x%02x%02x' % tuple(c) for c in sheet[op][:, :3]})
    Image.fromarray(sheet).save(os.path.join(OUT, name + '.png'), optimize=True)
    js = {'image': name + '.png', 'cell': cell, 'anchor': anchor, 'columns': cols, 'rows': len(rows),
          'target_height': target_h, 'directions': DIRS, 'mirror': {'sw': 'se', 'w': 'e', 'nw': 'ne'},
          'anims': meta_anims, 'frames': frames_meta, 'palette': pal,
          'anchor_note': 'anchor = [x, y] in every cell = the feet centre on the ground. In Godot set AnimatedSprite2D.centered = false and offset = -anchor; the node position is then the feet. Directions missing from the list = play the "mirror" row with flip_h = true.',
          'ids_note': 'anims[k].frames index the frames[] rect list (use for AtlasTexture regions); anims[k].grid_frames are row*columns+col (use for hframes/vframes).',
          'weapon': kind, 'race': race, 'hero': hero, 'note': note}
    with open(os.path.join(OUT, name + '.json'), 'w') as f:
        json.dump(js, f, indent=1)
    return js, sheet


def build_race(race):
    renders = {}
    for hero in HEROES:
        for kind in SETS[race]:
            for sheet in ('loco', 'action'):
                for anim in anim_list(kind, sheet):
                    for d in DIRS:
                        renders[(hero, kind, sheet, anim, d)] = render_anim(race, hero, kind, anim, d)
    cells = {}
    for sheet in ('loco', 'action'):
        allf = [f for k, v in renders.items() if k[2] == sheet for f in v]
        cells[sheet] = cell_for(extents(allf), race)
    scale = json.load(open(os.path.join(HERE, 'small', f'{race}_scale.json')))
    entries = []
    for hero in HEROES:
        for kind in SETS[race]:
            names = {}
            info = {}
            for sheet in ('loco', 'action'):
                cell, anchor = cells[sheet]
                rows = []
                for anim in anim_list(kind, sheet):
                    for d in DIRS:
                        frs = [to_cell(fr, ax, ay, cell, anchor, MARGIN.get(race, 2)) for fr, ax, ay in renders[(hero, kind, sheet, anim, d)]]
                        rows.append((f'{anim}_{d}', frs))
                name = f'{hero}-{race}-{kind}' + ('' if sheet == 'loco' else '-action')
                th = pup(race, hero, 'front').h
                note = ('v0.6.3 race set cut from the approved concept art. e and se: side-view pose sheet key frames '
                        '(poses/p0x-*.png); s: 3/4 front concept puppet; n and ne: back concept puppet (ne mirrored to face right where needed).')
                js, _ = write_sheet(name, rows, cell, anchor, kind, race, hero, th, note)
                names[sheet] = name
                info[sheet] = js
            entries.append({
                'id': f'{hero}-{race}-{kind}', 'hero': hero, 'race': race, 'weapon': kind,
                'sheet': names['loco'] + '.json', 'action': names['action'] + '.json',
                'cell': cells['loco'][0], 'anchor': cells['loco'][1],
                'action_cell': cells['action'][0], 'action_anchor': cells['action'][1],
                'figure_height_px': pup(race, hero, 'front').h,
                'anims': sorted({k.rsplit('_', 1)[0] for k in info['loco']['anims']}) + sorted({k.rsplit('_', 1)[0] for k in info['action']['anims']}, key=lambda x: (ACTION_BASE + A.ATTACKS[kind]).index(x)),
                'scale_factor': scale['factor'],
                'scale_note': f"figure = {scale['factor']}x the race height relative to a 78 px Hunfolk figure; render Hunfolk at {scale['factor']}x to match"
                              + ("; v2 art: head drawn 1.3x larger than the body scale (elfish face reads), eyes hand-placed, s idle blinks"
                                 if race == 'yomayu' else ''),
                'status': 'review',
            })
    return entries, cells


def main(races):
    os.makedirs(OUT, exist_ok=True)
    mpath = os.path.join(OUT, 'manifest.json')
    man = json.load(open(mpath)) if os.path.exists(mpath) else {'version': 'v063', 'sets': []}
    for race in races:
        entries, cells = build_race(race)
        man['sets'] = [s for s in man['sets'] if s['race'] != race] + entries
        if man.get('punched'):  # the other races stay punched; punch.py <race> finishes these sheets
            fresh = sorted({e['sheet'][:-5] + '.png' for e in entries} | {e['action'][:-5] + '.png' for e in entries})
            man['unpunched'] = sorted(set(man.get('unpunched', [])) | set(fresh))
        print(race, 'cells', cells)
    man['sets'].sort(key=lambda s: (s['race'], s['weapon'], s['hero']))
    man['directions'] = DIRS
    man['mirror'] = {'sw': 'se', 'w': 'e', 'nw': 'ne'}
    man['method'] = ('Figures cut from bible/character/art/races/r0x-*.png, box-filtered to game size, snapped to a 40-colour '
                     'palette from the concept, 1 px outline, animated as cut-out puppets (legs/head/arm/tail layers) with '
                     'procedural weapons. Source: assets_src/v063_races/.')
    man['limits'] = ('se reuses the e (side view) rows; ne reuses the n back art (mirrored where it faces left); '
                     's and n attacks are puppet-made from the concept front/back art; e attacks use the pose-sheet keys.')
    with open(mpath, 'w') as f:
        json.dump(man, f, indent=1)


if __name__ == '__main__':
    main(sys.argv[1:] or list(SETS))
