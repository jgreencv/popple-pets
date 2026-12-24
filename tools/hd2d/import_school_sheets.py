#!/usr/bin/env python3
"""School clothes for Sora, Mika, Suzu, Ren and Taiga (ALIGNMENT PP-S132), painted Dec 24 for 3.75 credits.

Source: popple-pets/classes/school-raw/<name>-school.png (2048 px, 4 by 4, light grey ground, painted shadow,
facing right). Each becomes one 16-frame game sheet, cut the same way as the class sets (import_class_sheets.convert):
shadow off, one ground line, colours snapped to the character's approved palette plus what the uniform brings, and
the body at the height of that character's own game sheet, so nobody changes size at the crossing.

Heroes (boy, girl): 0-3 idle, 4-7 walk, 8-11 run, 12 at the desk, 13 on the handheld, 14-15 asleep over the desk.
Friends (suzu, ren, taiga): 0-3 idle, 4-7 walk, 8-11 talk, 12-15 wave.
Worn until the crossing; the Pale Keep puts the adventure sheets back on.

Run: python3 tools/hd2d/import_school_sheets.py /mnt/project-files/popple-pets/classes
"""
import importlib.util
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("ics", os.path.join(HERE, "import_class_sheets.py"))
C = importlib.util.module_from_spec(spec)
spec.loader.exec_module(C)
F = C.F

WHO = {"boy": "sora", "girl": "mika", "suzu": "suzu", "ren": "ren", "taiga": "taiga"}
HERO = {"idle": ([0, 1, 2, 3], 5, True), "walk": ([4, 5, 6, 7], 7, True), "run": ([8, 9, 10, 11], 11, True),
        "sit": ([12], 1, False), "handheld": ([13], 1, False), "sleep": ([14, 15], 1, True),
        "hurt": ([0], 1, False), "victory": ([0, 1], 3, True), "jump": ([9], 1, False), "fall": ([10], 1, False),
        "land": ([8, 0], 12, False), "climb": ([4, 5, 6, 7], 8, True), "hang": ([5], 1, False)}
FRIEND = {"idle": ([0, 1, 2, 3], 5, True), "walk": ([4, 5, 6, 7], 7, True), "run": ([4, 5, 6, 7], 11, True),
          "talk": ([8, 9, 10, 11], 6, True), "wave": ([12, 13, 14, 15], 6, True),
          "hurt": ([0], 1, False), "victory": ([12, 13, 14, 15], 6, True)}


def main():
    src = sys.argv[1]
    snap = F.load_module(os.path.join(C.SETS, "snap.py"), "snap_set")
    nrm = F.load_module(os.path.join(C.ROOT, "tools", "gen_normal_maps.py"), "gen_normal_maps")
    for key, who in WHO.items():
        own = json.load(open(os.path.join(F.OUT, key + ".json")))
        C.BODY = int(own.get("target_height", 44))
        name = key + "-school"
        frames = snap.frames(os.path.join(src, "school-raw", name + ".png"), 40)
        sheet, (cw, ch), (ax, ay), tall, wide, lifts, rows = C.convert(frames, key)
        png = os.path.join(F.OUT, name + ".png")
        sheet.save(png)
        table = HERO if key in ("boy", "girl") else FRIEND
        d = {"image": name + ".png", "cell": [cw, ch], "anchor": [ax, ay], "columns": 4, "rows": rows,
             "directions": ["e"], "mirror": {"w": "e", "sw": "e", "nw": "e"}, "faces": "side",
             "native_resolution": [480, 270], "target_height": tall, "body_width": wide,
             "set": "school-2026-12-24", "who": who, "made_by": "tools/hd2d/import_school_sheets.py",
             "frames": [{"i": i, "x": i % 4 * cw, "y": i // 4 * ch, "w": cw, "h": ch, "lift": lifts[i]} for i in range(rows * 4)],
             "anims": {}}
        for base, (fr, fps, loop) in table.items():
            for dr in ("e", "s", "n"):
                d["anims"]["%s_%s" % (base, dr)] = {"frames": fr, "count": len(fr), "fps": fps, "loop": loop}
        json.dump(d, open(os.path.join(F.OUT, name + ".json"), "w"), indent=1)
        settle(name)
        nrm.make(png, dict(nrm.DEFAULT)).save(os.path.join(F.NRM, name + ".png"), optimize=True)
        print(name, "cell", (cw, ch), "tall", tall, "own", C.BODY, "wide", wide)



def settle(name):
    """No one leaves the ground in school clothes: each frame's lowest pixel goes on the anchor line, lift 0."""
    import numpy as np
    from PIL import Image
    d = json.load(open(os.path.join(F.OUT, name + ".json")))
    cw, ch = d["cell"]
    ax, ay = d["anchor"]
    im = Image.open(os.path.join(F.OUT, name + ".png")).convert("RGBA")
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    for fr in d["frames"]:
        cell = im.crop((fr["x"], fr["y"], fr["x"] + cw, fr["y"] + ch))
        a = np.asarray(cell)[:, :, 3] > 0
        ys = np.nonzero(a.any(1))[0]
        dy = (ay - 1 - ys[-1]) if len(ys) else 0
        out.alpha_composite(cell, (fr["x"], fr["y"] + int(dy)))
        fr["lift"] = 0
    out.save(os.path.join(F.OUT, name + ".png"))
    json.dump(d, open(os.path.join(F.OUT, name + ".json"), "w"), indent=1)


if __name__ == "__main__":
    main()
