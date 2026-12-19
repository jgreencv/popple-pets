"""v063 e-direction frames from the side-view pose sheets (figures 1-6, facing right).
Keys are used as drawn; in-betweens are whole-figure puppet moves (lean shear, bob, squash, hop) and, for the
Sagiri sword, the blade cut from figure 5 rotated about the hand."""
import os, json, math
import numpy as np
from PIL import Image
import morph as M
from rig import shear_rows, shift_layer, rotate_layer, outline, poly_mask, fill_interior, draw_weapon
from reduce import INKS

HERE = os.path.dirname(os.path.abspath(__file__))
W, H, CX, GY = 300, 220, 150, 210

SIDE = {  # small pose-figure coords
    ('sagiri', 'boy'): dict(hand1=(30, 66), arrow=((41, 58), (67, 77)),
                            sword=([(61, 67), (69, 65), (95, 89), (89, 99), (59, 76)], (61, 70))),
    ('sagiri', 'girl'): dict(hand1=(29, 64), arrow=((36, 54), (63, 76)),
                             sword=([(41, 52), (49, 51), (77, 87), (71, 96), (40, 61)], (42, 55))),
}


def load(race, hero, k):
    return np.array(Image.open(os.path.join(HERE, 'small', f'pose_{race}_{hero}_{k}.png')))


class Side:
    def __init__(self, race, hero):
        self.race, self.hero = race, hero
        self.ink = INKS[race]
        self.spec = SIDE.get((race, hero), {})
        figs = {k: load(race, hero, k) for k in range(1, 7)}
        self.h1 = figs[1].shape[0]
        # anchors
        def torso_x(a):
            h = a.shape[0]
            band = a[int(h - 0.72 * self.h1):int(h - 0.42 * self.h1), :, 3] > 0
            ys, xs = np.nonzero(band)
            return xs.mean()

        def rear_foot(a):
            xs = np.nonzero(a[-2:, :, 3].any(0))[0]
            return xs.min()
        ax = {}
        for k in (1, 2, 3):
            ax[k] = torso_x(figs[k])
        off = ax[1] - rear_foot(figs[1])
        for k in (4, 5, 6):
            ax[k] = rear_foot(figs[k]) + off
        self.ax = {k: int(round(v)) for k, v in ax.items()}
        self.raw = figs
        self.canv = {k: self.place(figs[k], self.ax[k]) for k in figs}
        self.ox = {k: CX - self.ax[k] for k in figs}
        self.oy = {k: GY - (figs[k].shape[0] - 1) for k in figs}
        # derived layers
        if 'arrow' in self.spec:
            self.canv['4na'] = self.no_arrow()
        if 'sword' in self.spec:
            poly, piv = self.spec['sword']
            c = self.canv[5]
            m = poly_mask(c.shape, poly, (self.ox[5], self.oy[5])) & (c[..., 3] > 0)
            sw = np.zeros_like(c); sw[m] = c[m]
            base = c.copy(); base[m] = 0
            fill_interior(base, m, 3)
            self.sword = sw; self.base5 = base
            self.sword_piv = (piv[0] + self.ox[5], piv[1] + self.oy[5])

    def place(self, a, ax):
        out = np.zeros((H, W, 4), np.uint8)
        h, w = a.shape[:2]
        x0, y0 = CX - ax, GY - (h - 1)
        out[y0:y0 + h, x0:x0 + w] = a
        return out

    def no_arrow(self):
        a = self.raw[4]
        (l0, l1), (r0, r1) = self.spec['arrow']
        rows = np.nonzero(a[:, r0:r1 + 1, 3].any(1))[0]
        c = self.canv[4].copy()
        ox, oy = self.ox[4], self.oy[4]
        for x0, x1 in ((l0, l1), (r0, r1)):
            for y in rows:
                c[y + oy, x0 + ox:x1 + 1 + ox] = 0
        return c

    def frame(self, p):
        g = lambda k, d=0: p.get(k, d)
        fig = p['fig']
        if fig == 5 and g('rot') and hasattr(self, 'sword'):
            fr = self.base5.copy()
            sw = rotate_layer(self.sword, self.sword_piv, g('rot'))
            m = sw[..., 3] > 0
            fr[m] = sw[m]
            # keep the fist over the blade
            hp = self.sword_piv
            yy, xx = np.mgrid[0:H, 0:W]
            near = ((xx - hp[0]) ** 2 + (yy - hp[1]) ** 2 <= 4) & (self.base5[..., 3] > 0)
            fr[near] = self.base5[near]
        else:
            fr = self.canv[fig].copy()
        if p.get('bow') is not None:
            hx, hy = self.spec['hand1']
            grip = (hx + self.ox[1], hy + self.oy[1])
            wl = draw_weapon(fr.shape, 'bow', self.race, grip, p['bow'], self.ink, ground=GY)
            m = wl[..., 3] > 0
            fr[m] = wl[m]
        if g('bob'):
            fr = self.bob(fr, g('bob'))
        sq, hop, hdx, wl_ = g('squash', 1.0), g('hop'), g('hop_dx'), g('wlean')
        if sq != 1.0:
            ys = np.arange(H)
            src = np.round(GY - (GY - ys) / sq).astype(int)
            ok = (src >= 0) & (src < H)
            o = np.zeros_like(fr); o[ok] = fr[src[ok]]; fr = o
        if wl_:
            y = np.arange(H)
            fr = shear_rows(fr, np.round(wl_ * np.clip(GY - y, 0, None) / max(1, self.h1)).astype(int))
        if hop or hdx:
            fr = shift_layer(fr, -int(hop), int(hdx))
        outline(fr, self.ink)
        return fr

    def bob(self, fr, n):
        """lower everything above the waist by n px (feet stay)."""
        wy = int(GY - 0.5 * self.h1)
        o = fr.copy()
        o[n:wy + 1] = fr[0:wy + 1 - n]
        o[:n] = 0
        return o


def seq(race, kind, anim):
    """frame param lists for the side view."""
    F = lambda fig, **kw: dict(fig=fig, **kw)
    if anim == 'idle':
        return [F(1), F(1), F(1, bob=1), F(1, bob=1)]
    if anim == 'walk':
        return [F(2), F(2, bob=1), F(3), F(2), F(2, bob=1), F(3)]
    if anim == 'run':
        return [F(2, wlean=3, bob=1), F(2, wlean=3), F(3, wlean=3, hop=2), F(2, wlean=3, bob=1), F(2, wlean=3), F(3, wlean=3, hop=2)]
    if anim == 'hurt':
        return [F(1, wlean=-4, hop_dx=-1), F(1, wlean=-2)]
    if anim == 'roll':
        if race == 'yomayu':
            return [F(1, squash=0.9, wlean=2), F(6), F(6, hop=4, hop_dx=2), F(6, hop_dx=1), F(1, squash=0.95)]
        return [F(1, squash=0.88, wlean=2), F(1, squash=0.82, wlean=6, hop_dx=1), F(1, squash=0.9, wlean=7, hop=5, hop_dx=2),
                F(1, squash=0.85, wlean=4, hop_dx=1), F(1, squash=0.95, wlean=1)]
    if kind == 'bow':
        rb = lambda **kw: F(1, bow=0, **kw)
        return {'draw': [F(1), F(1, wlean=-1), F(1, bow=-50), rb()], 'ready': [rb(), rb(bob=1)],
                'aim': [rb(), rb(wlean=-1), F(4), F(4)], 'fire': [F(4), F('4na'), F('4na', wlean=-1), rb()],
                'fire2': [rb(), F(4), F('4na'), rb()]}[anim]
    if kind == 'sword':
        return {'draw': [F(1), F(1, wlean=-1), F(5, rot=-90), F(5, rot=-55)], 'ready': [F(5, rot=-55), F(5, rot=-55, bob=1)],
                'slash1': [F(5, rot=-110, wlean=-2), F(5, rot=-70), F(5), F(5, bob=1), F(5, rot=-40)],
                'slash2': [F(5, rot=15), F(5, rot=-10, wlean=1), F(5, rot=-70), F(5, rot=-95), F(5, rot=-55)],
                'rising': [F(5, rot=10, bob=2), F(5, rot=-10), F(5, rot=-45), F(5, rot=-100, hop=2), F(5, rot=-110, hop=1), F(5, rot=-55)]}[anim]
    if kind == 'spear':
        return {'draw': [F(1), F(1, wlean=-1), F(6, wlean=-4), F(6, wlean=-2)], 'ready': [F(6, wlean=-2), F(6, wlean=-2, bob=1)],
                'thrust1': [F(6, wlean=-4), F(6, wlean=-6), F(6, wlean=1), F(6), F(6, wlean=-2)],
                'thrust2': [F(6, wlean=-3, hop_dx=-2), F(6, wlean=-5, hop_dx=-3), F(6, hop_dx=2), F(6), F(6, wlean=-2)],
                'sweep': [F(6, wlean=-6), F(6, wlean=-3, squash=0.97), F(6), F(6, wlean=2), F(6, wlean=1), F(6, wlean=-2)]}[anim]
    if kind == 'knife':
        return {'draw': [F(1), F(1, wlean=-1), F(4, wlean=-4), F(4, wlean=-2)], 'ready': [F(4, wlean=-2), F(4, wlean=-2, bob=1)],
                'stab1': [F(1, wlean=-2), F(4, wlean=-5), F(4), F(4, wlean=1), F(4, wlean=-2)],
                'stab2': [F(1, squash=0.94), F(5, wlean=-2), F(5), F(5, wlean=1), F(1)],
                'whistle': [F(1), F(6), F(6), F(6, bob=1), F(6), F(1)]}[anim]
    if kind == 'staff' and race == 'iwabe':
        return {'draw': [F(1), F(1, wlean=-1), F(6, squash=0.96), F(6)], 'ready': [F(6), F(6, bob=1)],
                'cast': [F(6), F(4, squash=0.97), F(4), F(4), F(4, bob=1), F(4)],
                'throw': [F(4, wlean=-2), F(4, wlean=-3), F(5), F(5, wlean=1), F(6, squash=0.97), F(6)]}[anim]
    if kind == 'staff':
        return {'draw': [F(1), F(1, wlean=-1), F(4, squash=0.97), F(5, wlean=-2)], 'ready': [F(5, wlean=-2), F(5, wlean=-2, bob=1)],
                'cast': [F(5, wlean=-2), F(4, squash=0.97), F(4), F(4), F(4, bob=1), F(4)],
                'throw': [F(4, wlean=-2), F(4, wlean=-3), F(5), F(5, wlean=1), F(5, wlean=-1), F(5, wlean=-2)]}[anim]
    raise KeyError((race, kind, anim))
