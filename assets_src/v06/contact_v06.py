#!/usr/bin/env python3
"""Contact sheets from the shots_v06.gd screenshots (crops round the hero, 3x nearest).

  python3 assets_src/v06/contact_v06.py look SHOTS/look SHOTS/contact-look.png
  python3 assets_src/v06/contact_v06.py fx   SHOTS/fx   SHOTS/contact-fx.png
"""
import json, os, sys
from PIL import Image, ImageDraw

CLASSES = ["sword_master_sword", "sword_master_spear", "sword_master_bow", "light_bearer", "beast_tamer", "blade_master", "lumen_lancer"]
RACES = ["hunfolk", "sagiri", "rillkin", "iwabe", "yomayu"]
DIRS = ["s", "e", "n"]
Z = 3


def crop(folder, index, name, w, h, up, dx=0):
    p = os.path.join(folder, name + ".png")
    if not os.path.exists(p) or name not in index:
        return Image.new("RGB", (w * Z, h * Z), (40, 20, 20))
    im = Image.open(p).convert("RGB")
    x, y = index[name]
    x0, y0 = int(round(x)) - w // 2 + dx, int(round(y)) - up
    return im.crop((x0, y0, x0 + w, y0 + h)).resize((w * Z, h * Z), Image.NEAREST)


def look(folder, out):
    index = json.load(open(os.path.join(folder, "look-index.json")))
    w, h, up = 104, 132, 116
    cols = [(r, 1) for r in RACES] + [("hunfolk", 2), ("hunfolk", 3)]
    rows = [(hero, c) for c in CLASSES for hero in ("boy", "girl")]
    lab = 14
    sheet = Image.new("RGB", (len(cols) * 3 * w * Z, len(rows) * (h * Z + lab) + lab), (24, 24, 30))
    d = ImageDraw.Draw(sheet)
    for ci, (race, tier) in enumerate(cols):
        d.text((ci * 3 * w * Z + 4, 1), "%s  tier %d   (s, e, n)" % (race, tier), fill=(255, 230, 140))
    for ri, (hero, cls) in enumerate(rows):
        y = lab + ri * (h * Z + lab)
        d.text((4, y + h * Z + 1), "%s / %s" % (hero, cls), fill=(200, 220, 255))
        for ci, (race, tier) in enumerate(cols):
            for di, dr in enumerate(DIRS):
                name = "look-%s-%s-%s-t%d-%s" % (hero, race, cls, tier, dr)
                sheet.paste(crop(folder, index, name, w, h, up), ((ci * 3 + di) * w * Z, y))
    sheet.save(out)
    print(out, sheet.size)


def fx(folder, out):
    index = json.load(open(os.path.join(folder, "fx-index.json")))
    names = sorted(index, key=lambda n: list(index).index(n))
    w, h, up = 300, 130, 100
    per = 4
    lab = 14
    rows = (len(names) + per - 1) // per
    sheet = Image.new("RGB", (per * w * Z, rows * (h * Z + lab)), (24, 24, 30))
    d = ImageDraw.Draw(sheet)
    for i, n in enumerate(names):
        x, y = (i % per) * w * Z, (i // per) * (h * Z + lab)
        sheet.paste(crop(folder, index, n, w, h, up, 70), (x, y))
        d.text((x + 4, y + h * Z + 1), n, fill=(255, 230, 140))
    sheet.save(out)
    print(out, sheet.size)


if __name__ == "__main__":
    {"look": look, "fx": fx}[sys.argv[1]](sys.argv[2], sys.argv[3])
