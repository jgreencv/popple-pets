"""Tiny numpy-only replacements for the scipy.ndimage calls used by the v063 pipeline."""
import numpy as np


def shift(m, dy, dx, fill=False):
    out = np.full_like(m, fill)
    H, W = m.shape[:2]
    ys, yd = (slice(0, H - dy), slice(dy, H)) if dy >= 0 else (slice(-dy, H), slice(0, H + dy))
    xs, xd = (slice(0, W - dx), slice(dx, W)) if dx >= 0 else (slice(-dx, W), slice(0, W + dx))
    out[yd, xd] = m[ys, xs]
    return out


def dilate(m, n=1, diag=True):
    for _ in range(n):
        o = m.copy()
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)) + (((1, 1), (1, -1), (-1, 1), (-1, -1)) if diag else ()):
            o |= shift(m, dy, dx)
        m = o
    return m


def erode(m, n=1, diag=True):
    return ~dilate(~m, n, diag)


def opening(m, n=1):
    return dilate(erode(m, n), n)


def closing(m, n=1):
    return erode(dilate(m, n), n)


def label(m):
    """4-connected components via run-length union-find. Returns (labels, count)."""
    H, W = m.shape
    parent = []

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    runs_prev = []
    allruns = []
    for y in range(H):
        row = m[y]
        if row.any():
            d = np.diff(np.concatenate([[0], row.astype(np.int8), [0]]))
            st = np.nonzero(d == 1)[0]; en = np.nonzero(d == -1)[0]
        else:
            st = en = []
        cur = []
        j = 0
        for a, b in zip(st, en):
            idx = len(parent); parent.append(idx)
            while j < len(runs_prev) and runs_prev[j][1] <= a:
                j += 1
            k = j
            while k < len(runs_prev) and runs_prev[k][0] < b:
                ra, rb = find(runs_prev[k][2]), find(idx)
                if ra != rb:
                    parent[max(ra, rb)] = min(ra, rb)
                k += 1
            cur.append((a, b, idx))
            allruns.append((y, a, b, idx))
        runs_prev = cur
    lab = np.zeros((H, W), np.int32)
    roots = {}
    for y, a, b, idx in allruns:
        r = find(idx)
        if r not in roots:
            roots[r] = len(roots) + 1
        lab[y, a:b] = roots[r]
    return lab, len(roots)


def sizes(lab, n):
    return np.bincount(lab.ravel(), minlength=n + 1)


def fill_holes(m):
    lab, n = label(~m)
    border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    return ~np.isin(lab, list(border))
