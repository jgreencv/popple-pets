"""v063 step 3: cut-out puppet of a reduced concept figure + procedural weapons; composes one frame from pose params."""
import math, os
import json
import numpy as np
from PIL import Image, ImageDraw
import morph as M
from specs import SPECS
from reduce import INKS

HERE = os.path.dirname(os.path.abspath(__file__))
PADX, PADT, PADB = 70, 70, 3
BAND = 6  # leg overlap band hidden under the body


def lum(a):
    return a[..., :3].astype(int) @ np.array([30, 59, 11]) // 100


def poly_mask(shape, pts, off):
    m = Image.new('L', (shape[1], shape[0]), 0)
    ImageDraw.Draw(m).polygon([(x + off[0], y + off[1]) for x, y in pts], fill=255)
    m = np.array(m) > 0
    return m


def fill_interior(arr, removed, reach=5):
    """fill removed pixels that are enclosed (left+right or up+down) by remaining pixels within `reach`."""
    op = arr[..., 3] > 0
    L = np.zeros_like(op); R = L.copy(); U = L.copy(); D = L.copy()
    for d in range(1, reach + 1):
        L |= M.shift(op, 0, d); R |= M.shift(op, 0, -d); U |= M.shift(op, d, 0); D |= M.shift(op, -d, 0)
    todo = removed & ~op & ((L & R) | (U & D))
    known = op.copy()
    while todo.any():
        prog = False
        for dy, dx in ((1, 0), (0, 1), (0, -1), (-1, 0)):
            take = todo & M.shift(known, dy, dx)
            if take.any():
                for c in range(4):
                    ch = M.shift(arr[..., c], dy, dx, 0)
                    arr[..., c][take] = ch[take]
                known |= take; todo &= ~take; prog = True
        if not prog:
            break


def grow_into(arr, removed, n=3):
    """extend remaining pixels into `removed` by up to n px (nearest neighbour), so a swung arm leaves no see-through gap."""
    for _ in range(n):
        op = arr[..., 3] > 0
        todo = removed & ~op
        if not todo.any():
            return
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            take = todo & M.shift(op, dy, dx)
            if take.any():
                for c in range(4):
                    ch = M.shift(arr[..., c], dy, dx, 0)
                    arr[..., c][take] = ch[take]
                op = arr[..., 3] > 0; todo &= ~take


def shift_layer(a, dy, dx):
    if not dy and not dx:
        return a
    return np.stack([M.shift(a[..., c], dy, dx, 0) for c in range(4)], 2)


def shear_rows(a, dxs):
    """dxs: per-row integer shift (len H)."""
    out = np.zeros_like(a)
    W = a.shape[1]
    for y in np.nonzero(a[..., 3].any(1))[0]:
        d = int(dxs[y])
        if d == 0:
            out[y] = a[y]
        elif d > 0:
            out[y, d:] = a[y, :W - d]
        else:
            out[y, :W + d] = a[y, -d:]
    return out


def rotate_layer(a, piv, deg):
    """nearest-neighbour rotation about piv (x, y), positive deg = clockwise on screen."""
    if abs(deg) < 0.5:
        return a
    H, W = a.shape[:2]
    ys, xs = np.nonzero(a[..., 3])
    if not len(ys):
        return a
    r = math.radians(deg)
    c, s = math.cos(r), math.sin(r)
    # bounding of destination
    R = int(np.hypot(xs - piv[0], ys - piv[1]).max()) + 2
    x0, x1 = max(0, int(piv[0]) - R), min(W, int(piv[0]) + R + 1)
    y0, y1 = max(0, int(piv[1]) - R), min(H, int(piv[1]) + R + 1)
    gy, gx = np.mgrid[y0:y1, x0:x1]
    dx, dy = gx - piv[0], gy - piv[1]
    sx = np.round(piv[0] + c * dx + s * dy).astype(int)
    sy = np.round(piv[1] - s * dx + c * dy).astype(int)
    ok = (sx >= 0) & (sx < W) & (sy >= 0) & (sy < H)
    out = np.zeros_like(a)
    sub = np.zeros((y1 - y0, x1 - x0, 4), a.dtype)
    sub[ok] = a[sy[ok], sx[ok]]
    out[y0:y1, x0:x1] = sub
    return out


def rot_pt(p, piv, deg):
    r = math.radians(deg)
    dx, dy = p[0] - piv[0], p[1] - piv[1]
    return (piv[0] + dx * math.cos(r) - dy * math.sin(r), piv[1] + dx * math.sin(r) + dy * math.cos(r))


def over(dst, src):
    m = src[..., 3] > 0
    dst[m] = src[m]


def outline(arr, ink):
    op = arr[..., 3] > 0
    edge = op & ~M.erode(op, 1, diag=False)
    arr[edge & (lum(arr) > 70)] = list(ink) + [255]


# ------------------------------------------------------------------------------------------------ weapons
STEEL = [(236, 238, 244), (176, 184, 200), (110, 116, 138)]
WOOD = [(196, 142, 84), (150, 98, 52), (98, 62, 34)]
GOLD = (230, 182, 70)
LEATHER = (112, 64, 40)


class Pen:
    def __init__(self, shape):
        self.img = Image.new('RGBA', (shape[1], shape[0]), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def line(self, a, b, col, w=1):
        self.d.line([tuple(map(round, a)), tuple(map(round, b))], fill=tuple(col) + (255,), width=w)

    def px(self, p, col):
        self.d.point([tuple(map(round, p))], fill=tuple(col) + (255,))

    def poly(self, pts, col):
        self.d.polygon([tuple(map(round, p)) for p in pts], fill=tuple(col) + (255,))

    def arr(self, ink):
        a = np.array(self.img)
        op = a[..., 3] > 0
        ring = M.dilate(op, 1, diag=False) & ~op
        a[ring] = list(ink) + [255]
        return a


def V(a):
    r = math.radians(a)
    return math.cos(r), math.sin(r)


def P(g, d, t, n=(0, 0), s=0):
    return (g[0] + d[0] * t + n[0] * s, g[1] + d[1] * t + n[1] * s)


WSIZE = {  # per race: lengths in game px
    'sagiri': dict(sword=(28, 7), spear=(46, 18), bow=42, staff=(40, 20), knife=(6, 3)),
    'rillkin': dict(knife=(6, 3), sword=(14, 4), spear=(26, 10), bow=24, staff=(24, 10)),
    'iwabe': dict(staff=(40, 22), sword=(20, 5), spear=(40, 16), bow=32, knife=(6, 3)),
    'yomayu': dict(staff=(38, 20), sword=(20, 5), spear=(38, 16), bow=32, knife=(6, 3)),
}


def draw_weapon(shape, kind, race, grip, ang, ink, sheathed=False, draw=0, arrow=False, ground=None, item=None):
    pen = Pen(shape)
    d = V(ang); n = (-d[1], d[0])
    L = WSIZE[race][kind]
    if kind == 'sword':
        lb, lh = L
        pen.line(P(grip, d, -lh), P(grip, d, 0), LEATHER)
        pen.px(P(grip, d, -lh - 1), GOLD)
        if sheathed:
            pen.line(P(grip, d, 2), P(grip, d, lb + 1), (70, 52, 70), 2)
            pen.line(P(grip, d, 2), P(grip, d, lb), (120, 92, 110))
        else:
            pen.line(P(grip, d, 2), P(grip, d, lb), STEEL[1], 2)
            pen.line(P(grip, d, 2), P(grip, d, lb - 1), STEEL[0])
            pen.px(P(grip, d, lb + 1), STEEL[1])
        pen.line(P(grip, d, 1, n, -3), P(grip, d, 1, n, 3), GOLD)
    elif kind in ('spear', 'staff'):
        lf, lbk = L
        if ground is not None:  # keep the butt above the ground line
            for _ in range(40):
                e = P(grip, d, -lbk)
                if e[1] <= ground - 4 or lbk <= 2:
                    break
                lbk -= 1
        a, b = P(grip, d, -lbk), P(grip, d, lf)
        if kind == 'spear':
            pen.line(a, b, WOOD[1])
            tip = P(grip, d, lf + 7)
            pen.poly([P(grip, d, lf, n, -2), tip, P(grip, d, lf, n, 2)], STEEL[1])
            pen.line(P(grip, d, lf + 1), P(grip, d, lf + 5), STEEL[0])
            pen.line(P(grip, d, lf, n, -2), P(grip, d, lf, n, 2), GOLD)
        else:
            pen.line(a, b, WOOD[1], 2)
            pen.line(a, b, WOOD[0])
            pen.px(b, WOOD[2]); pen.px(P(grip, d, lf + 1), WOOD[2])
    elif kind == 'knife':
        lb, lh = L
        pen.line(P(grip, d, -lh), P(grip, d, 0), LEATHER)
        if sheathed:
            pen.line(P(grip, d, 1), P(grip, d, lb + 1), (120, 72, 44), 2)
        else:
            pen.line(P(grip, d, 1), P(grip, d, lb), STEEL[0])
            pen.px(P(grip, d, lb + 1), STEEL[1])
        pen.line(P(grip, d, 1, n, -1), P(grip, d, 1, n, 1), GOLD)
    elif kind == 'bow':
        half = L / 2; c = 5
        pts = [P(grip, n, t * half, d, -c * t * t + 2 * (1 - t * t)) for t in np.linspace(-1, 1, 15)]
        pull = P(grip, d, -(c - 2) - draw) if draw else None
        t1, t2 = pts[0], pts[-1]
        sc = (226, 214, 196)
        if pull:
            pen.line(t1, pull, sc); pen.line(pull, t2, sc)
        else:
            pen.line(t1, t2, sc)
        for a_, b_ in zip(pts[:-1], pts[1:]):
            pen.line(a_, b_, WOOD[1], 2)
        for a_, b_ in zip(pts[:-1], pts[1:]):
            pen.line(a_, b_, WOOD[0])
        pen.px(grip, LEATHER)
        if arrow:
            back = pull or P(grip, d, -(c - 2))
            pen.line(back, P(grip, d, 8), (214, 186, 140))
            pen.line(P(grip, d, 8), P(grip, d, 10), STEEL[1])
            pen.px(P(back, d, 1, n, 1), (250, 250, 250)); pen.px(P(back, d, 1, n, -1), (250, 250, 250))
    a = pen.arr(ink)
    if item is not None and kind == 'staff':
        it, top = item
        tip = P(grip, d, L[0] + 1)
        hx, hy = int(round(tip[0] - top[0])), int(round(tip[1] - top[1]))
        h, w = it.shape[:2]
        H, W = a.shape[:2]
        if ground is not None and hy + h > ground:
            hy = ground - h
        if 0 <= hx and hx + w <= W and 0 <= hy and hy + h <= H:
            sub = a[hy:hy + h, hx:hx + w]
            m = it[..., 3] > 0
            sub[m] = it[m]
    return a


# ------------------------------------------------------------------------------------------------ puppet
class Puppet:
    def __init__(self, race, hero, view):
        self.race, self.hero, self.view = race, hero, view
        self.sp = sp = SPECS[race][hero][view]
        self.ink = INKS[race]
        src = np.array(Image.open(os.path.join(HERE, 'small', f'{race}_{hero}_{view}.png')))
        h, w = src.shape[:2]
        self.h, self.w = h, w
        H, W = h + PADT + PADB, w + 2 * PADX
        canvas = np.zeros((H, W, 4), np.uint8)
        canvas[PADT:PADT + h, PADX:PADX + w] = src
        self.off = (PADX, PADT)
        o = self.off
        fp = os.path.join(HERE, 'small', f'{race}_{hero}_face.json')
        self.face = None
        if view == 'front' and os.path.exists(fp):  # drawn eyes (reduce.py): lets idle blink
            f = json.load(open(fp))
            self.face = dict(eyes=[(x + o[0], y + o[1]) for x, y in f['eyes']], mouth=(f['mouth'][0] + o[0], f['mouth'][1] + o[1]))
        self.ground = PADT + h - 1
        op = canvas[..., 3] > 0
        base = canvas.copy()
        self.layers = {}
        # tail
        if 'tail' in sp:
            m = poly_mask(canvas.shape, sp['tail'][0], o) & op
            t = np.zeros_like(canvas); t[m] = canvas[m]
            self.layers['tail'] = t; base[m] = 0
            fill_interior(base, m, 4)
            self.tail_piv = (sp['tail'][1][0] + o[0], sp['tail'][1][1] + o[1])
        # legs
        yt, Lb, Rb = sp['legs']
        for k, (x0, x1) in (('legL', Lb), ('legR', Rb)):
            lay = np.zeros_like(canvas)
            r0 = PADT + yt
            src_rows = canvas[r0 - BAND:, PADX + x0:PADX + x1 + 1].copy()
            if 'tail' in self.layers:
                tm = self.layers['tail'][r0 - BAND:, PADX + x0:PADX + x1 + 1, 3] > 0
                src_rows[tm] = 0
            lay[r0 - BAND:, PADX + x0:PADX + x1 + 1] = src_rows
            self.layers[k] = lay
            base[r0:, PADX + x0:PADX + x1 + 1] = 0
        self.feet_x = PADX + (Lb[0] + Rb[1]) / 2.0
        # arm
        if 'arm' in sp:
            m = poly_mask(canvas.shape, sp['arm'][0], o) & (base[..., 3] > 0)
            a = np.zeros_like(canvas); a[m] = base[m]
            self.layers['arm'] = a; base[m] = 0
            fill_interior(base, m, 6)
            grow_into(base, m, 3)  # close the torso side the arm used to cover
            self.arm_piv = (sp['arm'][1][0] + o[0], sp['arm'][1][1] + o[1])
            self.hand0 = (sp['arm'][2][0] + o[0], sp['arm'][2][1] + o[1])
        else:
            self.hand0 = (sp['hand'][0] + o[0], sp['hand'][1] + o[1])
        # head
        m = poly_mask(canvas.shape, sp['head'][0], o) & (base[..., 3] > 0)
        hd = np.zeros_like(canvas); hd[m] = base[m]
        self.layers['head'] = hd; base[m] = 0
        fill_interior(base, m, 4)
        self.head_piv = (sp['head'][1][0] + o[0], sp['head'][1][1] + o[1])
        self.layers['base'] = base
        self.pt = {k: (sp[k][0] + o[0], sp[k][1] + o[1]) for k in ('chest', 'hip', 'shoulder')}
        self.waist = sp['waist'] + PADT
        self.hem = sp['hem'] + PADT
        self.top = PADT
        self.items = {}
        for it in ('lantern', 'gourd'):
            hero_src = hero if os.path.exists(os.path.join(HERE, 'small', f'{race}_{hero}_{it}.png')) else 'boy'
            p = os.path.join(HERE, 'small', f'{race}_{hero_src}_{it}.png')
            if os.path.exists(p):
                a = np.array(Image.open(p))
                ys, xs = np.nonzero(a[..., 3])
                a = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
                top_row = np.nonzero(a[0, :, 3])[0]
                self.items[it] = (a, (int(top_row.mean()), 0))
        self.arm_len = math.hypot(self.hand0[0] - self.arm_piv[0], self.hand0[1] - self.arm_piv[1]) if 'arm' in sp else 0
        self.rest_ang = math.degrees(math.atan2(self.hand0[1] - self.arm_piv[1], self.hand0[0] - self.arm_piv[0])) if 'arm' in sp else 0

    def lean_dx(self, lean):
        H = self.layers['base'].shape[0]
        y = np.arange(H)
        span = max(1, self.waist - self.top)
        return np.where(y < self.waist, np.round(lean * (self.waist - y) / span), 0).astype(int)

    def compose(self, p, weapon=None):
        """p: dict(body_dy, lean, sway, head=(dx,dy), legL=(dx,dy), legR=(dx,dy), arm=deg or None (rotation),
        arm_to=angle (desired hand direction), tail, squash, hop, hop_dx, wlean)
        weapon: dict(kind, state in back|hand|hip|none, ang, draw, arrow)"""
        g = lambda k, d=0: p.get(k, d)
        L = self.layers
        H, W = L['base'].shape[:2]
        body_dy = g('body_dy'); lean = g('lean'); sway = g('sway')
        ldx = self.lean_dx(lean)
        frame = np.zeros_like(L['base'])
        back_view = self.view == 'back'
        # arm rotation
        arm_rot = 0
        if 'arm' in L:
            if p.get('arm_to') is not None:
                arm_rot = p['arm_to'] - self.rest_ang
                arm_rot = (arm_rot + 180) % 360 - 180
            arm_rot += g('arm', 0)
        if 'arm' in L:
            hand = rot_pt(self.hand0, self.arm_piv, arm_rot)
        else:
            hand = self.hand0
            if p.get('arm_to') is not None:
                reach = min(1.0, max(0.0, 0.5 - 0.5 * math.sin(math.radians(p['arm_to']))))
                sh, ch = self.pt['shoulder'], self.pt['chest']
                side = 1 if sh[0] >= ch[0] else -1
                tgt = (sh[0] + 5 * side, sh[1] - 1)
                hand = (hand[0] + reach * (tgt[0] - hand[0]), hand[1] + reach * (tgt[1] - hand[1]))
        hand = (hand[0] + ldx[int(round(min(max(hand[1], 0), H - 1)))], hand[1] + body_dy)

        def body_layer(a, extra_dy=0, extra_dx=0):
            a = shear_rows(a, ldx)
            return shift_layer(a, body_dy + extra_dy, extra_dx)

        # weapon layer
        wl = None; wfront = True
        if weapon and weapon['state'] != 'none':
            kind = weapon['kind']; st = weapon['state']
            item = None
            if kind == 'staff' and self.items:
                item = list(self.items.values())[0]
            if st == 'hand':
                grip = hand; ang = weapon['ang']
                wfront = not back_view
                wl = draw_weapon(L['base'].shape, kind, self.race, grip, ang, self.ink, draw=weapon.get('draw', 0),
                                 arrow=weapon.get('arrow', False), ground=self.ground, item=item)
                if wfront and 'arm' in L:  # fist over the grip
                    yy, xx = np.mgrid[0:H, 0:W]
                    wl[(xx - grip[0]) ** 2 + (yy - grip[1]) ** 2 <= 2.3] = 0
            else:
                grip, ang, sheathed, wfront = self.mount(kind)
                grip = (grip[0] + ldx[int(grip[1])], grip[1] + body_dy)
                wl = draw_weapon(L['base'].shape, kind, self.race, grip, ang, self.ink, sheathed=True,
                                 ground=self.ground, item=item)
        if wl is not None and not wfront:
            over(frame, wl)
        # tail (front: behind legs/body)
        if 'tail' in L:
            tl = L['tail']
            if g('tail'):
                y = np.arange(H); span = max(1, self.ground - self.tail_piv[1])
                tl = shear_rows(tl, np.round(g('tail') * np.abs(y - self.tail_piv[1]) / span).astype(int))
            if not back_view:
                over(frame, tl)
        for k in ('legL', 'legR'):
            dx, dy = p.get(k, (0, 0))
            over(frame, shift_layer(L[k], dy, dx))
        base = L['base']
        if sway:
            y = np.arange(H); span = max(1, self.ground - self.hem)
            base = shear_rows(base, np.where(y > self.hem, np.round(sway * (y - self.hem) / span), 0).astype(int))
        over(frame, body_layer(base))
        if 'tail' in L and back_view:
            over(frame, tl)
        hdx, hdy = p.get('head', (0, 0))
        hl = L['head']
        if p.get('blink') and self.face:
            from reduce import stamp_face
            hl = hl.copy(); stamp_face(hl, self.face, blink=True)
        if p.get('head_rot'):
            hl = rotate_layer(hl, self.head_piv, p['head_rot'])
        over(frame, body_layer(hl, hdy, hdx))
        if 'arm' in L:
            al = rotate_layer(L['arm'], self.arm_piv, arm_rot)
            over(frame, body_layer(al))
        if wl is not None and wfront:
            over(frame, wl)
        # whole-figure squash / hop / roll lean
        if g('squash', 1.0) != 1.0 or g('hop') or g('hop_dx') or g('wlean'):
            frame = self.whole(frame, g('squash', 1.0), g('hop'), g('hop_dx'), g('wlean'))
        outline(frame, self.ink)
        return frame, hand

    def mount(self, kind):
        sp = self.pt
        right_sh = self.pt['shoulder'][0] > self.pt['chest'][0]
        back_view = self.view == 'back'
        on_top = back_view
        if kind == 'sword':
            g = (sp['shoulder'][0], sp['shoulder'][1] - 5)
            return g, (118 if right_sh else 62), True, on_top
        if kind in ('spear', 'staff'):
            ang = -62 if right_sh else -118
            if kind == 'staff':
                ang = -70 if right_sh else -110
            return sp['chest'], ang, True, on_top
        if kind == 'bow':
            return sp['chest'], (-135 if right_sh else -45), True, on_top
        if kind == 'knife':
            return sp['hip'], 100, True, True
        raise ValueError(kind)

    def whole(self, fr, squash, hop, hop_dx, wlean):
        H, W = fr.shape[:2]
        gy = self.ground
        out = fr
        if squash != 1.0:
            ys = np.arange(H)
            src = np.round(gy - (gy - ys) / squash).astype(int)
            ok = (src >= 0) & (src < H)
            out = np.zeros_like(fr)
            out[ok] = fr[src[ok]]
        if wlean:
            y = np.arange(H)
            out = shear_rows(out, np.round(wlean * np.clip(gy - y, 0, None) / max(1, self.h)).astype(int))
        if hop or hop_dx:
            out = shift_layer(out, -int(hop), int(hop_dx))
        return out
