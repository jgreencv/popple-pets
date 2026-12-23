"""Bakes NPC sheets from the 30 px hero sheet by recolouring it, so every animation carries over.

Zeke (Captain Z as a boy, 13): dark brown skin and black curls from Jerome's Captain Z sheet, a black jacket
with a red scarf accent. Uses the hero's look mask (R = hair, G = skin) from make_hero_looks.py.
Run: python3 tools/hd2d/make_npc_sheets.py
"""
import colorsys, json, os
import numpy as np
from PIL import Image

D = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "sprites", "hd2d")
NPCS = {
    "zeke-young": {
        "skin": (0x9a, 0x62, 0x42), "skin_ref": 0.7644,
        "hair": (0x26, 0x1c, 0x1c), "hair_ref": 0.3507,
        "cloth_lo": (0x0c, 0x0c, 0x11), "cloth_hi": (0x62, 0x68, 0x7c),
        "red": (0x8e, 0x2b, 0x2b),
    },
    # Taiga (Dec 19 cast sheet): your friend from home, #1 on the HUNTO server. Pale skin, blue-black hair,
    # teal Guild travel coat, a gold ranking badge where the red accent was.
    "taiga-young": {
        "skin": (0xec, 0xc9, 0xa8), "skin_ref": 0.7644,
        "hair": (0x1d, 0x22, 0x36), "hair_ref": 0.3507,
        "cloth_lo": (0x0b, 0x1f, 0x24), "cloth_hi": (0x4c, 0x9c, 0x98),
        "red": (0xe0, 0xb0, 0x4a),
    },
    # Suzu (Dec 23, first-hour demo): your real-world friend, who gives you the Fox Kit after your first trials
    # (Jerome, Dec 22). Round 2 colours: light skin, black hair, navy jacket, red apron. A stand-in until the new
    # sprite set is drawn.
    "suzu-young": {
        "skin": (0xf0, 0xcc, 0xa8), "skin_ref": 0.7644,
        "hair": (0x1c, 0x18, 0x20), "hair_ref": 0.3507,
        "cloth_lo": (0x0e, 0x14, 0x26), "cloth_hi": (0x34, 0x50, 0x7a),
        "red": (0xc2, 0x3a, 0x32),
    },
}


def lum(c):
    return (0.299 * c[..., 0] + 0.587 * c[..., 1] + 0.114 * c[..., 2]) / 255.0


def bake(name, p):
    im = np.array(Image.open(os.path.join(D, "hero-boy.png")).convert("RGBA")).astype(np.float32)
    mk = np.array(Image.open(os.path.join(D, "hero-boy-look.png")).convert("RGBA"))
    rgb = im[..., :3]
    a = im[..., 3] > 0
    L = lum(rgb)
    hair = (mk[..., 0] > 0) & a
    skin = (mk[..., 1] > 0) & a & ~hair
    out = rgb.copy()
    k = np.clip(L / p["hair_ref"], 0.2, 2.2)[..., None]
    out[hair] = (np.array(p["hair"], np.float32) * k)[hair]
    k = np.clip(L / p["skin_ref"], 0.45, 1.35)[..., None]
    out[skin] = (np.array(p["skin"], np.float32) * k)[skin]
    rest = a & ~hair & ~skin
    hsv = np.zeros(rgb.shape, np.float32)
    flat = rgb.reshape(-1, 3) / 255.0
    hs = np.array([colorsys.rgb_to_hsv(*c) for c in flat]).reshape(rgb.shape)
    red = rest & (((hs[..., 0] < 12 / 360) | (hs[..., 0] > 340 / 360)) & (hs[..., 1] > 0.4) & (hs[..., 2] > 0.35))
    cloth = rest & ~red
    t = np.clip((L - 0.03) / 0.55, 0, 1)[..., None]
    lo, hi = np.array(p["cloth_lo"], np.float32), np.array(p["cloth_hi"], np.float32)
    out[cloth] = (lo + (hi - lo) * t)[cloth]
    k = np.clip(L / 0.33, 0.45, 1.2)[..., None]
    out[red] = (np.array(p["red"], np.float32) * k)[red]
    im[..., :3] = np.clip(out, 0, 255)
    Image.fromarray(im.astype(np.uint8), "RGBA").save(os.path.join(D, name + ".png"), optimize=True)
    meta = json.load(open(os.path.join(D, "hero-boy.json")))
    meta["image"] = name + ".png"
    meta["made_by"] = "tools/hd2d/make_npc_sheets.py (recolour of hero-boy.png)"
    json.dump(meta, open(os.path.join(D, name + ".json"), "w"), indent=1)
    # normal map: same shapes, so the hero's normal map serves
    src_n = os.path.join(D, "hero-boy_n.png")
    if os.path.exists(src_n):
        Image.open(src_n).save(os.path.join(D, name + "_n.png"))
    print("baked", name)


if __name__ == "__main__":
    import sys
    for n, p in NPCS.items():
        if len(sys.argv) < 2 or n in sys.argv[1:]:
            bake(n, p)
