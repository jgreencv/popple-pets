"""v063 pose tables. Each anim returns a list of (pose, weapon) per frame for a direction context `c`:
c.a = attack angle (deg, composition space), c.f = horizontal forward sign (-1/0/1, composition space),
c.fs = forward scale (0.3 for s/n, 1 for e, 0.7 diagonals), c.kind = weapon kind, c.pup = Puppet."""
import math

DIRS = {  # final-space attack angle, forward sign, forward scale, art
    's': (55, 1, 0.35, 'front'), 'se': (32, 1, 0.75, 'front'), 'e': (0, 1, 1.0, 'front'),
    'ne': (-32, 1, 0.75, 'back'), 'n': (-75, 1, 0.35, 'back')}
LOCO = ['idle', 'walk', 'run']
FPS = {'idle': 5, 'walk': 10, 'run': 14, 'roll': 14, 'hurt': 10, 'draw': 14, 'ready': 4,
       'slash1': 14, 'slash2': 14, 'rising': 14, 'thrust1': 14, 'thrust2': 16, 'sweep': 14,
       'aim': 10, 'fire': 12, 'fire2': 14, 'cast': 10, 'throw': 14, 'stab1': 16, 'stab2': 16, 'whistle': 8}
LOOP = {'idle', 'walk', 'run', 'ready'}
ATTACKS = {'bow': ['aim', 'fire', 'fire2'], 'sword': ['slash1', 'slash2', 'rising'],
           'spear': ['thrust1', 'thrust2', 'sweep'], 'staff': ['cast', 'throw'], 'knife': ['stab1', 'stab2', 'whistle']}
EVENTS = {
    'roll': {'iframes': [1, 2, 3], 'vfx': 'dust (spawn at frames 0 and 3)'},
    'draw': {'note': 'weapon leaves the back (hip for the knife) into the hand; play reversed to sheathe', 'armed_frame': 3},
    'slash1': {'hit_frame': 2}, 'slash2': {'hit_frame': 2}, 'rising': {'hit_frame': 3},
    'thrust1': {'hit_frame': 2, 'reach_px': 0}, 'thrust2': {'hit_frame': 2, 'reach_px': 0},
    'sweep': {'hit_frame': 3, 'arc_deg': 150},
    'aim': {'hold_frames': [3], 'note': 'loop frame 3 while aiming, then play fire'},
    'fire': {'release_frame': 1, 'vfx': 'arrow', 'spawn_note': 'arrow leaves the bow grip'}, 'fire2': {'release_frame': 2, 'vfx': 'arrow', 'note': 'quick second shot'},
    'cast': {'hold_frames': [3, 4]}, 'throw': {'release_frame': 2, 'note': 'spawn the orb at the staff head (lantern / gourd) in the facing direction'},
    'stab1': {'hit_frame': 2}, 'stab2': {'hit_frame': 2},
    'whistle': {'whistle_frame': 2, 'hold_frames': [3], 'note': 'paw to mouth, head tilts back; knife stays on the hip'},
}


def sheathed(c):
    return {'kind': c.kind, 'state': 'back'}


def held(c, ang, **kw):
    d = {'kind': c.kind, 'state': 'hand', 'ang': ang}
    d.update(kw)
    return d


def idle(c):
    bob = [0, 0, 1, 1]; sw = [0, 1, 1, 0]
    blink = [0, 0, 0, 1]  # only drawn where the view has stamped eyes (Yomayu v2 front)
    return [(dict(body_dy=bob[i], sway=sw[i] * c.f, tail=sw[i] * c.f, blink=blink[i]), sheathed(c)) for i in range(4)]


def walk(c):
    f = c.f if c.fs > 0.5 else 0
    lL = [0, -2, -1, 0, 0, 0]; lR = [0, 0, 0, 0, -2, -1]
    dxL = [f, f, 0, -f, -f, 0]
    bob = [1, 0, 0, 1, 0, 0]
    sw = [0, -1, -1, 0, 1, 1]
    arm = [8, 4, -4, -8, -4, 4]
    out = []
    for i in range(6):
        p = dict(body_dy=bob[i], legL=(dxL[i], lL[i]), legR=(-dxL[i], lR[i]), sway=sw[i] * (c.f or 1),
                 tail=sw[(i + 5) % 6] * (c.f or 1), lean=round(1 * c.f * c.fs), arm=arm[i])
        out.append((p, sheathed(c)))
    return out


def run(c):
    f = c.f if c.fs > 0.5 else 0
    lL = [0, -4, -2, 0, 0, 0]; lR = [0, 0, 0, 0, -4, -2]
    dxL = [2 * f, 2 * f, 0, -2 * f, -2 * f, 0]
    bob = [2, 0, 1, 2, 0, 1]
    sw = [-1, -2, -2, -1, -2, -2]
    arm = [16, 8, -8, -16, -8, 8]
    out = []
    for i in range(6):
        p = dict(body_dy=bob[i], legL=(dxL[i], lL[i]), legR=(-dxL[i], lR[i]),
                 sway=sw[i] * (c.f if c.fs > 0.5 else (1 if i % 3 else -1)), tail=sw[(i + 5) % 6] * (c.f or 1),
                 lean=round(3 * c.f * c.fs), arm=arm[i])
        out.append((p, sheathed(c)))
    return out


def roll(c):
    f = c.f * c.fs
    seq = [dict(squash=0.88, wlean=round(2 * f), body_dy=1),
           dict(squash=0.82, wlean=round(6 * f), hop_dx=round(1 * f), body_dy=2, legL=(0, -1), legR=(0, -1)),
           dict(squash=0.9, wlean=round(7 * f), hop=5, hop_dx=round(2 * f), legL=(0, -3), legR=(0, -3), sway=-2 * (c.f or 1)),
           dict(squash=0.85, wlean=round(4 * f), hop_dx=round(1 * f), body_dy=2, sway=-1 * (c.f or 1)),
           dict(squash=0.95, wlean=round(1 * f), body_dy=1)]
    return [(p, sheathed(c)) for p in seq]


def hurt(c):
    b = -(c.f or 1)
    return [(dict(lean=3 * b, head=(b, 0), body_dy=1, sway=-b, hop_dx=b), sheathed(c)),
            (dict(lean=2 * b, head=(b, 0), body_dy=1), sheathed(c))]


# ------------------------------------------------------------------------------------------------ weapons
def ready_pose(c):
    a = c.a
    if c.kind == 'sword':
        return dict(arm_to=a + 40), held(c, a - 55)
    if c.kind == 'spear':
        return dict(arm_to=a + 50), held(c, a - 20)
    if c.kind == 'bow':
        return dict(), held(c, a, draw=0)          # concept pose: bow in the hanging hand
    if c.kind == 'staff':
        return dict(arm_to=a + 60), held(c, -84 if c.f >= 0 else -96)
    if c.kind == 'knife':
        return dict(arm_to=a + 45), held(c, a - 25)


def mount_angle_to(c):
    pup = c.pup
    if c.kind == 'knife':
        tgt = pup.pt['hip']
    elif c.kind == 'sword':
        tgt = pup.pt['shoulder']
    else:
        tgt = pup.pt['chest']
    if hasattr(pup, 'arm_piv') and 'arm' in pup.layers:
        return math.degrees(math.atan2(tgt[1] - pup.arm_piv[1], tgt[0] - pup.arm_piv[0]))
    return None


def draw(c):
    rp, rw = ready_pose(c)
    m_ang = pup_mount_ang(c)
    reach = mount_angle_to(c)
    mid_arm = None if reach is None else (reach + (rp.get('arm_to', reach) if rp.get('arm_to') is not None else reach)) / 2
    f0 = (dict(arm_to=reach), sheathed(c))
    f1 = (dict(arm_to=reach, lean=-(c.f or 0)), held(c, m_ang))
    f2 = (dict(arm_to=mid_arm), held(c, (m_ang + rw['ang']) / 2 if abs(m_ang - rw['ang']) < 180 else rw['ang']))
    f3 = (rp, rw)
    return [f0, f1, f2, f3]


def pup_mount_ang(c):
    return c.pup.mount(c.kind)[1]


def ready(c):
    rp, rw = ready_pose(c)
    p2 = dict(rp); p2['body_dy'] = 1
    return [(rp, rw), (p2, rw)]


def _seq(c, rows):
    """rows: (arm_to offset or None, weapon angle offset, lean, extra pose dict)"""
    out = []
    for arm, wa, ln, ex in rows:
        p = dict(lean=round(ln * (c.f or 0) * max(c.fs, 0.5)))
        if arm is not None:
            p['arm_to'] = c.a + arm
        p.update(ex or {})
        out.append((p, held(c, c.a + wa)))
    return out


def slash1(c):
    return _seq(c, [(-100, -150, -1, None), (-60, -105, 0, None), (0, -5, 2, None), (40, 55, 2, None), (30, 30, 1, None)])


def slash2(c):
    return _seq(c, [(110, 150, -1, None), (70, 100, 0, None), (0, 5, 2, None), (-40, -55, 2, None), (-20, -30, 1, None)])


def rising(c):
    return _seq(c, [(70, 120, -1, dict(body_dy=2)), (50, 80, 0, dict(body_dy=1)), (10, 20, 1, None),
                    (-50, -60, 2, dict(hop=2)), (-80, -100, 1, dict(hop=1)), (-30, -50, 0, None)])


def thrust1(c):
    return _seq(c, [(150, 0, -1, None), (165, 0, -2, None), (0, 0, 3, None), (10, 0, 2, None), (60, -10, 0, None)])


def thrust2(c):
    return _seq(c, [(140, -15, -1, None), (160, -15, -2, None), (-10, -15, 3, None), (40, -15, 1, None), (60, -20, 0, None)])


def sweep(c):
    return _seq(c, [(-120, -110, -1, None), (-90, -70, 0, None), (-40, -25, 1, None), (10, 20, 2, None),
                    (50, 60, 2, None), (40, 30, 0, None)])


def aim(c):
    out = []
    for arm, dr, ar in [(60, 0, False), (10, 2, True), (-25, 5, True), (-30, 7, True)]:
        out.append((dict(arm_to=c.a + arm, lean=round(-1 * (c.f or 0) * c.fs) if dr > 4 else 0), held(c, c.a, draw=dr, arrow=ar)))
    return out


def fire(c):
    return [(dict(arm_to=c.a - 30), held(c, c.a, draw=7, arrow=True)),
            (dict(arm_to=c.a - 30, lean=round(1 * (c.f or 0))), held(c, c.a, draw=0)),
            (dict(arm_to=c.a - 20, lean=round(-1 * (c.f or 0))), held(c, c.a, draw=0)),
            (dict(arm_to=c.a + 30), held(c, c.a, draw=0))]


def fire2(c):
    return [(dict(arm_to=c.a + 10), held(c, c.a, draw=2, arrow=True)),
            (dict(arm_to=c.a - 30), held(c, c.a, draw=7, arrow=True)),
            (dict(arm_to=c.a - 30, lean=round(1 * (c.f or 0))), held(c, c.a, draw=0)),
            (dict(arm_to=c.a + 30), held(c, c.a, draw=0))]


def cast(c):
    up = -84 if c.f >= 0 else -96
    rows = [(c.a + 40, up, 0), (c.a - 30, up, 0), (-90, up - 2, 0), (-95, up - 2, 0), (-90, up - 2, 0), (c.a + 20, up + 10, 0)]
    out = []
    for i, (arm, wa, _) in enumerate(rows):
        p = dict(arm_to=arm, body_dy=1 if i in (0, 5) else 0)
        if i in (3, 4):
            p['head'] = (0, 0)
        out.append((p, held(c, wa)))
    return out


def throw(c):
    up = -95 if c.f >= 0 else -85
    rows = [(-100, up - 10, -1), (-70, up + 15, 0), (c.a - 15, c.a - 25, 2), (c.a, c.a - 5, 2), (c.a + 30, c.a - 30, 1), (c.a + 50, -70 if c.f >= 0 else -110, 0)]
    return [(dict(arm_to=arm, lean=round(ln * (c.f or 0) * max(c.fs, 0.5))), held(c, wa)) for arm, wa, ln in rows]


def stab1(c):
    return _seq(c, [(150, 0, -1, None), (160, 0, -1, None), (0, 0, 2, None), (10, 0, 1, None), (50, -20, 0, None)])


def stab2(c):
    return _seq(c, [(-110, -100, -1, None), (-90, -110, 0, None), (-15, 35, 2, None), (10, 50, 1, None), (45, -20, 0, None)])


def whistle(c):
    pup = c.pup
    hp = pup.head_piv
    if 'arm' in pup.layers:
        tgt = (hp[0] + 4 * (1 if pup.sp['faces'] == 'r' else -1), hp[1] - 1)
        to = math.degrees(math.atan2(tgt[1] - pup.arm_piv[1], tgt[0] - pup.arm_piv[0]))
        mid = (to + pup.rest_ang) / 2
    else:
        to = mid = None
    back = -(c.f or 1)
    w = {'kind': 'knife', 'state': 'back'}
    return [(dict(arm_to=mid), w), (dict(arm_to=to), w), (dict(arm_to=to, head=(back, -1), body_dy=0), w),
            (dict(arm_to=to, head=(back, -1)), w), (dict(arm_to=to, head=(0, 0)), w), (dict(arm_to=mid, body_dy=1), w)]


FUNCS = {k: v for k, v in globals().items() if callable(v) and k in FPS}
