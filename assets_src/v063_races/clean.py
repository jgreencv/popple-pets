"""v063 step 1b: hi-res removal of carried props from the front cuts (Sagiri bow, Yomayu lantern, Iwabe gourd).
Removed props that are reused (lantern, gourd) are saved as their own layers; holes inside the silhouette are
filled by extending neighbouring colours. Coordinates are cut-image pixels (see cut/*.png)."""
import numpy as np, os
from PIL import Image, ImageDraw
import morph as M

HERE = os.path.dirname(os.path.abspath(__file__))

SPEC = {
    'sagiri_boy_front': dict(
        lines=[([(28, 250), (20, 300), (15, 380), (22, 450), (38, 510), (60, 590), (95, 670), (125, 740), (140, 790), (140, 840)], 36),
               ([(42, 262), (142, 775)], 9)],
        boxes=[(116, 768, 162, 895)],
        protect=[(10, 465), (100, 450), (100, 520), (70, 545), (10, 545)], item=None),
    'sagiri_girl_front': dict(
        lines=[([(50, 170), (40, 230), (25, 320), (15, 420), (20, 520), (30, 620), (45, 720), (50, 780)], 40),
               ([(62, 178), (62, 745)], 9)],
        boxes=[(28, 755, 78, 852)],
        protect=[(0, 420), (105, 405), (105, 470), (0, 478)], item=None),
    # Yomayu v2: hands are empty in front; the lantern staff is strapped across the back. Take it off the back
    # views (the rig draws the staff itself) and keep the lantern as the item that hangs from the staff tip.
    'yomayu_boy_back': dict(lines=[([(388, 226), (206, 532)], 42), ([(330, 300), (348, 345)], 16)], boxes=[], protect=None,
        item='lantern', fill='clone',
        poly=[(318, 290), (345, 290), (366, 345), (366, 460), (348, 470), (346, 502), (316, 502), (314, 470), (294, 460), (294, 350)]),
    'yomayu_girl_back': dict(lines=[([(382, 268), (210, 548)], 50), ([(335, 330), (352, 360)], 16)], boxes=[], protect=None,
        item='lantern', fill='clone',
        poly=[(328, 330), (350, 330), (378, 362), (378, 470), (362, 482), (362, 532), (322, 532), (320, 482), (298, 470), (298, 365)]),
    'iwabe_boy_front': dict(lines=[], boxes=[], protect=None, item='gourd', fill='up',
        poly=[(300, 494), (356, 494), (366, 540), (383, 580), (381, 640), (351, 673), (299, 673), (271, 640),
              (267, 590), (284, 545), (294, 520)]),
}


def fill_from_neighbours(rgba, todo, order=((0, 1), (0, -1), (1, 0), (-1, 0))):
    fill_first = len(order) > 4
    order = tuple(order[:4]) if len(order) > 4 else order
    rgba = rgba.copy()
    known = (rgba[..., 3] > 0) & ~todo
    todo = todo.copy()
    while todo.any():
        progressed = False
        for dy, dx in order:
            if progressed and (dy, dx) != order[0] and fill_first:
                break
            src_known = M.shift(known, dy, dx)
            take = todo & src_known
            if take.any():
                shifted = np.stack([M.shift(rgba[..., c], dy, dx, 0) for c in range(4)], 2)
                rgba[take] = shifted[take]
                known |= take; todo &= ~take; progressed = True
        if not progressed:
            break
    return rgba


def mean_fill(rgba, todo):
    rgba = rgba.astype(np.float32).copy()
    known = (rgba[..., 3] > 0) & ~todo
    todo = todo.copy()
    nbs = [(dy, dx) for dy in (-1, 0, 1) for dx in (-1, 0, 1) if dy or dx]
    while todo.any():
        acc = np.zeros(rgba.shape[:2] + (3,), np.float32); cnt = np.zeros(rgba.shape[:2], np.float32)
        for dy, dx in nbs:
            k = M.shift(known, dy, dx)
            acc += np.stack([M.shift(rgba[..., c] * known, dy, dx, 0) for c in range(3)], 2)
            cnt += k
        take = todo & (cnt > 0)
        if not take.any():
            break
        rgba[take, :3] = acc[take] / cnt[take][:, None]
        rgba[take, 3] = 255
        known |= take; todo &= ~take
    return np.clip(rgba, 0, 255).astype(np.uint8)


def clone_fill(rgba, todo, offs=(44, -44, 70, -70, 96, -96, 130, -130)):
    """clone-stamp: each hole pixel takes the cloth pixel a fixed horizontal step away (keeps the cloak texture)."""
    rgba = rgba.copy()
    known = (rgba[..., 3] > 0) & ~todo
    todo = todo.copy()
    for dx in offs:
        take = todo & M.shift(known, 0, dx)
        if take.any():
            sh = np.stack([M.shift(rgba[..., c], 0, dx, 0) for c in range(4)], 2)
            rgba[take] = sh[take]
            todo &= ~take
    if todo.any():
        rgba = mean_fill(rgba, todo)
    return rgba


def interior(remaining, removed, reach=150):
    """removed pixels sandwiched left+right by the remaining silhouette within `reach` px."""
    H, W = remaining.shape
    left = np.zeros_like(remaining); right = np.zeros_like(remaining)
    # distance-limited sandwich via cumulative search
    acc = np.zeros_like(remaining)
    for d in range(1, reach + 1, 3):
        left |= M.shift(remaining, 0, d)
        right |= M.shift(remaining, 0, -d)
    return removed & left & right


def clean(name):
    sp = SPEC[name]
    arr = np.array(Image.open(os.path.join(HERE, 'cut', name + '.png')))
    H, W = arr.shape[:2]
    m = Image.new('L', (W, H), 0); d = ImageDraw.Draw(m)
    for pts, w in sp['lines']:
        d.line(pts, fill=255, width=w, joint='curve')
    for b in sp['boxes']:
        d.rectangle(b, fill=255)
    if sp.get('poly'):
        d.polygon(sp['poly'], fill=255)
    rem = (np.array(m) > 0) & (arr[..., 3] > 0)
    if sp['protect']:
        pm = Image.new('L', (W, H), 0); ImageDraw.Draw(pm).polygon(sp['protect'], fill=255)
        rgb = arr[..., :3].astype(int)
        mx, mn = rgb.max(2), rgb.min(2)
        sat = (mx - mn) / np.maximum(mx, 1)
        skin = (mx > 150) & (sat < 0.30)
        rem &= ~((np.array(pm) > 0) & skin)
    item = None
    if sp['item']:
        im_m = rem
        if sp.get('poly') and sp.get('fill') == 'clone':  # item = the polygon part only (not the staff line)
            ip = Image.new('L', (W, H), 0); ImageDraw.Draw(ip).polygon(sp['poly'], fill=255)
            im_m = rem & (np.array(ip) > 0)
            rgb = arr[..., :3].astype(int)
            im_m &= (rgb[..., 0] - rgb[..., 2] > 40) & (rgb[..., 1] > rgb[..., 2] + 30)  # brass and glow only, not the cloak around it
            lab, n = M.label(im_m); sz = M.sizes(lab, n)
            big = int(np.argmax(sz[1:])) + 1
            gx = np.nonzero((lab == big).any(0))[0]
            keep = []
            for i in range(1, n + 1):
                xs_i = np.nonzero((lab == i).any(0))[0]
                if sz[i] >= 40 and gx.min() + 8 <= (xs_i.min() + xs_i.max()) / 2 <= gx.max() - 8:
                    keep.append(i)
            im_m &= np.isin(lab, keep)
            im_m = M.fill_holes(M.closing(im_m, 2)) & rem
        item = np.zeros_like(arr); item[im_m] = arr[im_m]
        if sp.get('fill') == 'clone':
            ys, xs = np.nonzero(im_m)
            item = item[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
        Image.fromarray(item).save(os.path.join(HERE, 'cut', name.replace('_front', '').replace('_back', '') + '_' + sp['item'] + '.png'))
    remaining = (arr[..., 3] > 0) & ~rem
    fillm = interior(remaining, rem)
    out = arr.copy(); out[rem] = 0
    order = {'up': ((-1, 0), (0, 1), (0, -1), (1, 0), 'strict'), 'side': ((0, 1), (0, -1), (1, 0), (-1, 0))}.get(sp.get('fill', 'side'))
    if sp.get('clip'):
        cm = Image.new('L', (W, H), 0); ImageDraw.Draw(cm).polygon(sp['clip'], fill=255)
        fillm &= np.array(cm) > 0
    if sp.get('fill') == 'up':
        out = mean_fill(out, fillm)
    elif sp.get('fill') == 'clone':
        fillm = rem.copy()  # a strap across the back: everything it covered was inside the figure
        out = clone_fill(out, fillm)
    else:
        out = fill_from_neighbours(out, fillm, order)
    # stray bits of the removed prop left outside the body: drop components lying mostly in the prop zone
    zone = M.dilate(np.array(m) > 0, 12)
    lab, n = M.label(out[..., 3] > 0)
    sz = M.sizes(lab, n)
    inz = np.bincount(lab.ravel(), weights=zone.ravel(), minlength=n + 1)
    out[np.isin(lab, [i for i in range(1, n + 1) if sz[i] < 300 or (sz[i] < 6000 and inz[i] > 0.3 * sz[i])])] = 0
    Image.fromarray(out).save(os.path.join(HERE, 'cut', name + '_clean.png'))
    print(name, 'removed', int(rem.sum()), 'filled', int(fillm.sum()))


if __name__ == '__main__':
    import sys
    for k in SPEC:
        if not sys.argv[1:] or any(k.startswith(a) for a in sys.argv[1:]):
            clean(k)
    if not sys.argv[1:] or 'yomayu' in sys.argv[1:]:
        # v2 fronts carry nothing: the clean front is the cut itself (keeps reduce.py's lookup simple)
        for h in ('boy', 'girl'):
            Image.open(os.path.join(HERE, 'cut', f'yomayu_{h}_front.png')).save(os.path.join(HERE, 'cut', f'yomayu_{h}_front_clean.png'))
