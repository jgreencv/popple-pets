#!/usr/bin/env python3
"""v0.6 lighting: bakes the light textures (numpy + Pillow only, deterministic).

Writes into assets/lighting/:
  pool.png    128x128  floor pool for lanterns/torches/spells: I/(1+(d/r0)^2) with a soft cutoff,
                       quantized to 8 bands with a light 4x4 Bayer dither at each band edge (style bible 8.5)
  spark.png    64x64   hit flash: hot core + 4-point star, 6 bands
  window.png  128x128  window cookie: a trapezoid widening toward the camera (down) with the lattice pattern
  halo.png     32x32   additive glow sprite for bulbs and flames (banded, drawn unshaded)
All maps are white RGB with the light level in alpha (PointLight2D and the additive halo use rgb * a).

Run: python3 tools/gen_light_textures.py
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets", "lighting")

BAYER4 = (np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]], dtype=np.float64) + 0.5) / 16.0


def band(v, steps, dither=0.55):
    """Quantize v (0..1) into `steps` bands; near a band edge a 4x4 Bayer pattern mixes the two bands."""
    h, w = v.shape
    th = np.tile(BAYER4, (h // 4 + 1, w // 4 + 1))[:h, :w]
    x = v * steps
    q = np.floor(x + (th - 0.5) * dither + 0.5)
    return np.clip(q / steps, 0.0, 1.0)


def radial(size):
    c = (size - 1) / 2.0
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)
    return x - c, y - c, c + 0.5


def save(name, v, rgb=None):
    v = np.clip(v, 0.0, 1.0)
    a = (v * 255.0 + 0.5).astype(np.uint8)
    w = np.full_like(a, 255) if rgb is None else rgb
    img = np.dstack([w, w, w, a])
    os.makedirs(OUT, exist_ok=True)
    p = os.path.join(OUT, name)
    Image.fromarray(img, "RGBA").save(p, optimize=True)
    return p, os.path.getsize(p)


def pool():
    x, y, r = radial(128)
    d = np.sqrt(x * x + y * y) / r  # 0 centre .. 1 edge
    i = 1.0 / (1.0 + (d / 0.5) ** 2)
    cut = np.clip(1.0 - d * d, 0.0, 1.0) ** 1.5  # soft cutoff to 0 at the texture edge
    v = i * cut
    v = v / v.max()
    return band(v, 8, 0.3)


def soft():
    """Smooth pool for lights on flat painted surfaces (walls, streets, rooms): same falloff, no visible rings."""
    x, y, r = radial(128)
    d = np.sqrt(x * x + y * y) / r
    v = (1.0 / (1.0 + (d / 0.55) ** 2)) * np.clip(1.0 - d * d, 0.0, 1.0) ** 1.8
    return band(v / v.max(), 48, 1.0)


def spark():
    x, y, r = radial(64)
    d = np.sqrt(x * x + y * y) / r
    core = 1.0 / (1.0 + (d / 0.22) ** 2)
    ax = np.abs(x) / r
    ay = np.abs(y) / r
    star = np.exp(-(np.minimum(ax, ay) / 0.05) ** 2) * np.clip(1.0 - d, 0.0, 1.0)
    v = np.maximum(core * np.clip(1.0 - d * d, 0.0, 1.0), star * 0.9)
    return band(v / v.max(), 6, 0.4)


def window():
    s = 128
    y, x = np.mgrid[0:s, 0:s].astype(np.float64)
    t = y / (s - 1)  # 0 at the window (top) .. 1 toward the camera
    half = 0.22 + 0.24 * t  # trapezoid half width (fraction of the texture)
    u = (x - (s - 1) / 2.0) / (s - 1) / half  # -1..1 across the patch
    inside = (np.abs(u) <= 1.0) & (t >= 0.04) & (t <= 0.96)
    # lattice: 3 columns x 3 rows of panes, bars about 2 texels wide, projected (columns fan out)
    col = (u + 1.0) * 1.5
    bar_c = np.abs(col - np.round(col)) * (s * half * 2 / 3.0) < 1.1
    row = (t - 0.04) / 0.92 * 3.0
    bar_r = np.abs(row - np.round(row)) * (s * 0.92 / 3.0) < 1.0
    lat = ~(bar_c | bar_r)
    fade = (1.0 - 0.55 * t) * np.clip((1.0 - np.abs(u)) * 6.0, 0.0, 1.0)
    v = np.where(inside & lat, fade, 0.0)
    v = np.where(inside & ~lat, fade * 0.18, v)
    return band(v, 10, 0.5)


def halo():
    x, y, r = radial(32)
    d = np.sqrt(x * x + y * y) / r
    v = np.clip(1.0 - d, 0.0, 1.0) ** 1.6
    return band(v, 5, 0.5)


def main():
    total = 0
    for name, fn in (("pool.png", pool), ("soft.png", soft), ("spark.png", spark), ("window.png", window), ("halo.png", halo)):
        p, n = save(name, fn())
        total += n
        print("%-12s %6d bytes" % (name, n))
    print("total %d bytes" % total)


if __name__ == "__main__":
    main()
