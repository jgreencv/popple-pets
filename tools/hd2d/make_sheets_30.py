#!/usr/bin/env python3
"""HD-2D Step 1b: the 30 px character sheets for the 480x270 grid (Jerome, Dec 17: "30 pixels with new sheets").

Derives new sheets from the existing art (no new drawing): every frame is shrunk with an area filter on
premultiplied alpha, its alpha snapped to hard edges, its colours snapped to the source sheet's own palette, and
its silhouette edge darkened to an inner outline so the small sprite still reads. Feet land on the new anchor.

  hero:    sprites/v5/boy.png (88 px tall) -> sprites/hd2d/hero-boy.png, 32x40 cells, about 30 px tall
           new anims assembled from existing poses until drawn ones exist: jump (crouch, rise), fall, climb, hang
  Popples: sprites/v6/p01-froggle.png -> sprites/hd2d/froggle.png (14 px), foxkit -> sprites/hd2d/foxkit.png (18 px)

Normal maps for the new sheets are written with tools/gen_normal_maps.make (same algorithm as v0.6 lighting).
Run: python3 tools/hd2d/make_sheets_30.py
"""
import importlib.util
import json
import os

import numpy as np
from PIL import Image

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SP = os.path.join(ROOT, "assets", "sprites")
OUT = os.path.join(SP, "hd2d")
NRM = os.path.join(ROOT, "assets", "lighting", "normals", "sprites", "hd2d")


def load(path):
    return np.asarray(Image.open(path).convert("RGBA"), dtype=np.float64) / 255.0


def palette_of(img, n=40):
    opaque = img[img[:, :, 3] > 0.5][:, :3]
    pim = Image.fromarray((opaque.reshape(1, -1, 3) * 255).astype(np.uint8), "RGB")
    q = pim.quantize(colors=n, method=Image.Quantize.MEDIANCUT)
    pal = np.array(q.getpalette()[: n * 3], dtype=np.float64).reshape(-1, 3) / 255.0
    return pal


def shrink(frame, k, pal):
    """frame: HxWx4 float; k: scale. Returns RGBA uint8 image of the shrunk, snapped, outlined frame."""
    h, w = frame.shape[:2]
    nw, nh = max(1, int(round(w * k))), max(1, int(round(h * k)))
    a = frame[:, :, 3:4]
    pre = np.concatenate([frame[:, :, :3] * a, a], axis=2)
    im = Image.fromarray((pre * 255).astype(np.uint8), "RGBA").resize((nw, nh), Image.Resampling.BOX)
    arr = np.asarray(im, dtype=np.float64) / 255.0
    alpha = arr[:, :, 3]
    mask = alpha > 0.42
    rgb = np.where(alpha[:, :, None] > 1e-4, arr[:, :, :3] / np.maximum(alpha[:, :, None], 1e-4), 0)
    # snap to the source palette
    d = ((rgb[:, :, None, :] - pal[None, None, :, :]) ** 2).sum(axis=3)
    rgb = pal[np.argmin(d, axis=2)]
    # inner outline: silhouette pixels take the darkest nearby palette tone
    pad = np.pad(mask, 1)
    edge = mask & ~(pad[:-2, 1:-1] & pad[2:, 1:-1] & pad[1:-1, :-2] & pad[1:-1, 2:])
    lum = pal @ np.array([0.299, 0.587, 0.114])
    dark = pal[np.argsort(lum)[:3]].mean(axis=0) * 0.85
    rgb = np.where(edge[:, :, None], rgb * 0.35 + dark * 0.65, rgb)
    out = np.dstack([rgb, mask.astype(np.float64)])
    return Image.fromarray(np.clip(out * 255 + 0.5, 0, 255).astype(np.uint8), "RGBA")


def cut(img, cell, row, col):
    cw, ch = cell
    return img[row * ch:(row + 1) * ch, col * cw:(col + 1) * cw]


def build(name, rows, cell_out, anchor_out, dirs, mirror, fps, target, k_src_h):
    """rows: list of (anim_name, [ (src_img, src_cell, src_anchor, row, col, dy) ... ]) in output row order."""
    cols = max(len(fr) for _n, fr in rows)
    cw, ch = cell_out
    sheet = Image.new("RGBA", (cols * cw, len(rows) * ch), (0, 0, 0, 0))
    anims = {}
    frames = []
    for r, (anim, frs) in enumerate(rows):
        idx = []
        for c, (src, scell, sanchor, srow, scol, dy, k, pal) in enumerate(frs):
            small = shrink(cut(src, scell, srow, scol), k, pal)
            ox = int(round(anchor_out[0] - sanchor[0] * k))
            oy = int(round(anchor_out[1] - sanchor[1] * k)) + dy
            tile = Image.new("RGBA", cell_out, (0, 0, 0, 0))
            tile.alpha_composite(small, (ox, oy)) if ox >= 0 and oy >= 0 else tile.paste(small, (ox, oy), small)
            sheet.alpha_composite(tile, (c * cw, r * ch))
            idx.append(len(frames))
            frames.append({"anim": anim, "i": c, "x": c * cw, "y": r * ch, "w": cw, "h": ch})
        base = anim.rsplit("_", 1)[0]
        anims[anim] = {"row": r, "frames": idx, "count": len(idx), "fps": fps.get(base, 8),
                       "loop": base not in ("jump", "fall", "hang", "slash1", "slash2", "rising", "attack")}
    png = os.path.join(OUT, name + ".png")
    sheet.save(png, optimize=True)
    meta = {"image": name + ".png", "cell": list(cell_out), "anchor": list(anchor_out), "columns": cols,
            "rows": len(rows), "directions": dirs, "mirror": mirror, "native_resolution": [480, 270],
            "target_height": target, "source_visible_height": k_src_h, "anims": anims, "frames": frames,
            "made_by": "tools/hd2d/make_sheets_30.py"}
    with open(os.path.join(OUT, name + ".json"), "w") as f:
        json.dump(meta, f, indent=1)
    return png


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(NRM, exist_ok=True)
    spec = importlib.util.spec_from_file_location("gen_normal_maps", os.path.join(ROOT, "tools", "gen_normal_maps.py"))
    gnm = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(gnm)
    made = []

    # --- hero: v5 boy (88 px visible) to 30 px -----------------------------------------------------------------
    boy = load(os.path.join(SP, "v5", "boy.png"))
    act = load(os.path.join(SP, "v5", "boy-action.png"))
    pal = palette_of(boy)
    k = 30.0 / 88.0
    B = (boy, (64, 96), (32, 95))
    A = (act, (112, 120), (56, 116))
    dirs = ["s", "se", "e", "ne", "n"]
    rows = []
    def f(src, row, col, dy=0):
        return (src[0], src[1], src[2], row, col, dy, k, pal)
    for base, start, count in (("idle", 0, 4), ("walk", 5, 8), ("run", 10, 8)):
        for i, d in enumerate(dirs):
            rows.append(("%s_%s" % (base, d), [f(B, start + i, c) for c in range(count)]))
    for i, d in enumerate(dirs):
        # jump: crouch (roll frame 0), then the run stride lifted 1 px; fall: the other stride
        rows.append(("jump_%s" % d, [f(A, 0 + i, 0, 1), f(B, 10 + i, 2, -1)]))
        rows.append(("fall_%s" % d, [f(B, 10 + i, 6, -1)]))
    # climb and hang face the wall (back view): walk_n steps with an alternating 1 px reach
    rows.append(("climb_n", [f(B, 9, c, -1 if c % 2 else 0) for c in (1, 3, 5, 7)]))
    rows.append(("hang_n", [f(B, 9, 0, -2)]))
    # strikes for the chain fights: slash1 / slash2 / the rising slash, 5 directions each
    for base, start, count in (("slash1", 10, 5), ("slash2", 15, 5), ("rising", 20, 6)):
        for i, d in enumerate(dirs):
            rows.append(("%s_%s" % (base, d), [f(A, start + i, c) for c in range(count)]))
    made.append(build("hero-boy", rows, (44, 44), (22, 42), dirs, {"sw": "se", "w": "e", "nw": "ne"},
                      {"idle": 5, "walk": 10, "run": 14, "jump": 10, "fall": 6, "climb": 8, "hang": 1,
                       "slash1": 16, "slash2": 16, "rising": 14}, 30, 88))

    # --- Popples: v6 to a small tier ------------------------------------------------------------------------------
    # party Popples, then the wild cast for the first Popple interactions (same small tier)
    for src, out, visible, target in (("p01-froggle", "froggle", 22.0, 14), ("foxkit", "foxkit", 36.0, 18),
                                      ("p02-ripplet", "ripplet", 0.0, 15), ("p04-koiloo", "koiloo", 0.0, 16),
                                      ("p06-kindlit", "kindlit", 0.0, 15), ("p05-gillbub", "gillbub", 0.0, 15)):
        meta = json.load(open(os.path.join(SP, "v6", src + ".json")))
        img = load(os.path.join(SP, "v6", src + ".png"))
        ppal = palette_of(img, 24)
        if visible <= 0.0:  # measure the drawn height of the first idle frame
            cw, ch = meta["cell"]
            a0 = img[0:ch, 0:cw, 3] > 0.5
            ys = np.nonzero(a0.any(axis=1))[0]
            visible = float(ys.max() - ys.min() + 1)
        pk = target / visible
        S = (img, tuple(meta["cell"]), tuple(meta["anchor"]))
        prow = []
        for anim, a in meta["anims"].items():
            prow.append((anim, [(S[0], S[1], S[2], a["row"], c, 0, pk, ppal) for c in range(a["count"])]))
        fps = {k2.rsplit("_", 1)[0]: v["fps"] for k2, v in meta["anims"].items()}
        made.append(build(out, prow, (32, 32), (16, 30), meta["directions"], meta["mirror"], fps, target, visible))

    for png in made:
        rel = os.path.basename(png)
        gnm.make(png, dict(gnm.DEFAULT)).save(os.path.join(NRM, rel), optimize=True)
        print("wrote", os.path.relpath(png, ROOT), "and its normal map")


if __name__ == "__main__":
    main()
