#!/usr/bin/env python3
"""Bring the ten painted first-hour Popples (ALIGNMENT PP-S112, Icelet PP-S117) into the game's set1 sheets.

Side sheets (one drawn side, 16 frames) are already game sheets: they are copied as they are.
Froggle and the Fox Kit also have a front and back sheet: it is joined under their set1 side sheet in one picture
(rows 4-7), and the walk and idle facing you and away from you use those frames instead of the side ones.
Kindlit keeps its id in the game (dojos, bosses and tests name it) and draws Icelet's sheet.

Run: python3 tools/hd2d/import_first_hour_popples.py <first-hour-sprites/painted/sheets> <icelet-2026-12-24/sheets>
"""
import json, os, shutil, sys
from PIL import Image

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "sprites", "hd2d", "set1")
SIDE = ["koiloo", "gillbub", "nukko", "grubbo", "shellspark", "dabbit", "saildrake"]
FRONT_BACK = ["froggle", "foxkit"]


def copy_side(src_dir, name, as_name=None):
    as_name = as_name or name
    d = json.load(open(os.path.join(src_dir, name + ".json")))
    shutil.copy(os.path.join(src_dir, d["image"]), os.path.join(OUT, as_name + ".png"))
    d["image"] = as_name + ".png"
    d["imported_by"] = "tools/hd2d/import_first_hour_popples.py"
    json.dump(d, open(os.path.join(OUT, as_name + ".json"), "w"), indent=1)
    print("side", as_name, d["cell"], d["target_height"])


def join_front_back(src_dir, name):
    side_j = os.path.join(OUT, name + ".json")
    side = json.load(open(side_j))
    if side.get("front_back"):
        print("already joined", name)
        return
    fb = json.load(open(os.path.join(src_dir, name + "-front-back.json")))
    s_img = Image.open(os.path.join(OUT, side["image"])).convert("RGBA")
    f_img = Image.open(os.path.join(src_dir, fb["image"])).convert("RGBA")
    cw, ch = side["cell"]
    fw, fh = fb["cell"]
    W, H = max(cw, fw), max(ch, fh)
    ax, ay = side["anchor"]
    bx, by = fb["anchor"]
    # one cell size for both; each frame placed so its anchor (the feet) lands on one anchor point
    AX, AY = max(ax, bx), max(ay, by)
    W = max(W, AX + max(cw - ax, fw - bx))
    H = max(H, AY + max(ch - ay, fh - by))
    out = Image.new("RGBA", (W * 4, H * 8), (0, 0, 0, 0))
    for i in range(16):
        c = s_img.crop(((i % 4) * cw, (i // 4) * ch, (i % 4 + 1) * cw, (i // 4 + 1) * ch))
        out.alpha_composite(c, ((i % 4) * W + AX - ax, (i // 4) * H + AY - ay))
        c = f_img.crop(((i % 4) * fw, (i // 4) * fh, (i % 4 + 1) * fw, (i // 4 + 1) * fh))
        out.alpha_composite(c, ((i % 4) * W + AX - bx, (4 + i // 4) * H + AY - by))
    out.save(os.path.join(OUT, side["image"]))
    side["cell"] = [W, H]
    side["anchor"] = [AX, AY]
    side["rows"] = 8
    side.pop("faces", None)  # it has a front and a back now
    side["directions"] = ["e", "s", "n"]
    side["mirror"] = {"w": "e", "sw": "e", "nw": "e"}
    for k, a in fb["anims"].items():
        side["anims"][k] = dict(a, frames=[16 + f for f in a["frames"]])
    lifts = {int(f["i"]): int(f.get("lift", 0)) for f in side.get("frames", [])}
    side["frames"] = [{"i": i, "x": i % 4 * W, "y": i // 4 * H, "w": W, "h": H, "lift": lifts.get(i, 0)} for i in range(32)]
    side["front_back"] = "first-hour-sprites-2026-12-24"
    json.dump(side, open(side_j, "w"), indent=1)
    print("joined", name, side["cell"], sorted(k for k in side["anims"] if k.endswith("_s") or k.endswith("_n")))


if __name__ == "__main__":
    painted, icelet = sys.argv[1], sys.argv[2]
    for n in SIDE:
        copy_side(painted, n)
    copy_side(icelet, "icelet")
    for n in FRONT_BACK:
        join_front_back(painted, n)
