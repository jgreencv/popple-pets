#!/usr/bin/env python3
"""v0.6.1 races: turn Worker A's race sheets into SpriteSets the game resolves (HeroVisual.resolve).

    python3 tools/gen_race_sets.py [--src assets/sprites/v061]
    python3 tools/gen_race_sets.py --placeholder        # fixture races from the v5 sheets, then the sets for them

Reads <src>/manifest.json ({"version": 1, "sets": [{id, hero, race, sheets, cells, anchors, target_height,
height_px, sockets, traits_baked, status}]}). For every listed race + hero whose 4 sheet files (+ sockets) exist:
  * data/visuals/v5_<hero>_<race>.tres   SpriteSet: generation "v5", race, sheets [move, action], cells,
                                          height_px, pixel_scale 0.5, anims copied from v5_<hero>.tres, traits_baked
  * data/visuals/v5_<hero>_<race>_sockets.json   the sheet sockets (+ "kit_base": "v5_<hero>")
  * class_looks.json sets["v5_<hero>_<race>"] = {parts: <copy of the v5_<hero> parts>, skin: []}
Idempotent. Race sets that are no longer listed (or whose files are missing) are removed again (.tres, sockets
json, class_looks entry), so the game falls back to v5_<hero> + race tint + RaceTrait overlay for them.

--placeholder writes tests/fixtures/v061/ (sheets padded into the PLAN-races section 2 cells, scaled per race
with nearest-neighbour so heights / widths / sockets move like the real ones, skin hexes moved to the race ramp,
clothing hexes untouched) and then runs the normal pass with --src tests/fixtures/v061.

v0.6.1 slice 2: also writes data/visuals/race_riders.json from the manifest "riders" list (race ridden sheets
under <src>/mounts/; HeroVisual.rider_sheet). --placeholder-riders keeps the race sets from --src and takes the
riders from fixture copies of the v6 Hunfolk ridden sheets (tests/fixtures/v061/mounts; delete them afterwards).
"""
import argparse
import json
import os
import re
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VIS = os.path.join(ROOT, "data", "visuals")
LOOKS = os.path.join(VIS, "class_looks.json")
HEROES = ["boy", "girl"]
RACES = ["sagiri", "rillkin", "iwabe", "yomayu"]
RACE_SET = re.compile(r"^v5_(boy|girl)_(sagiri|rillkin|iwabe|yomayu)$")

# PLAN-races section 2: cells / anchors (move, action), target height, height_px; fixture scale (sx, sy)
CELLS = {
    "sagiri": ([64, 128], [32, 127], [112, 152], [56, 148], 114, 57, (1.0, 1.3)),
    "rillkin": ([64, 96], [32, 95], [112, 120], [56, 116], 63, 32, (0.72, 0.72)),
    "iwabe": ([96, 112], [48, 111], [144, 136], [72, 132], 96, 48, (1.35, 1.1)),
    "yomayu": ([80, 112], [40, 111], [128, 136], [64, 132], 88, 44, (1.0, 1.0)),
}
SKIN_RAMP = {
    "sagiri": ["#8f8a98", "#cfc9cf", "#f1ede6"],
    "rillkin": ["#4a2f22", "#7a5238", "#a3744f"],
    "iwabe": ["#5f6676", "#8b93a3", "#b4bac6"],
    "yomayu": ["#c9a9a0", "#ead2c0", "#f6efdc"],
}


def rel(p):
    return os.path.relpath(p, ROOT).replace(os.sep, "/")


def fmt(o, ind=0):
    """class_looks.json style: dicts one key per line, flat lists inline."""
    p = "  " * ind
    if isinstance(o, dict):
        if not o:
            return "{}"
        return "{\n" + ",\n".join(f"{p}  {json.dumps(k)}: {fmt(v, ind + 1)}" for k, v in o.items()) + "\n" + p + "}"
    if isinstance(o, list) and all(not isinstance(x, (dict, list)) for x in o):
        return "[" + ", ".join(json.dumps(x) for x in o) + "]"
    if isinstance(o, list):
        return "[\n" + ",\n".join(p + "  " + fmt(x, ind + 1) for x in o) + "\n" + p + "]"
    return json.dumps(o)


def write_sets(sets):
    """Rewrite only the "sets" block of class_looks.json (the rest keeps its hand formatting)."""
    src = open(LOOKS).read()
    a = src.index('\n  "sets": {')
    b = src.index('\n  "tier_defaults"', a)
    block = '\n  "sets": ' + fmt(sets, 1) + ","
    out = src[:a] + block + src[b:]
    json.loads(out)
    if out != src:
        open(LOOKS, "w").write(out)
        return True
    return False


def v5_anims_line(hero):
    for line in open(os.path.join(VIS, f"v5_{hero}.tres")):
        if line.startswith("anims = "):
            return line.rstrip("\n")
    raise SystemExit(f"no anims line in v5_{hero}.tres")


def tres_text(e, src_dir):
    sid = e["id"]
    sheets = ", ".join('"res://%s/%s"' % (rel(src_dir), s) for s in e["sheets"])
    cells = ", ".join("Vector2i(%d, %d)" % (c[0], c[1]) for c in e["cells"])
    return "\n".join([
        '[gd_resource type="Resource" script_class="SpriteSet" format=3]',
        "",
        '[ext_resource type="Script" path="res://scripts/core/sprite_set.gd" id="1_ss"]',
        "",
        "[resource]",
        'script = ExtResource("1_ss")',
        f'id = &"{sid}"',
        'generation = "v5"',
        f'hero = "{e["hero"]}"',
        f'race = "{e["race"]}"',
        f"sheets = PackedStringArray({sheets})",
        f"cells = Array[Vector2i]([{cells}])",
        f'height_px = {int(e["height_px"])}',
        "pixel_scale = 0.5",
        v5_anims_line(e["hero"]),
        "traits_baked = %s" % ("true" if e.get("traits_baked", True) else "false"),
        "",
    ])


def write_if_changed(path, text):
    if os.path.exists(path) and open(path).read() == text:
        return False
    open(path, "w").write(text)
    return True


def complete(e, src_dir):
    need = []
    for s in e.get("sheets", []):
        need += [os.path.join(src_dir, s), os.path.join(src_dir, os.path.splitext(s)[0] + ".json")]
    need.append(os.path.join(src_dir, e.get("sockets", "")))
    missing = [rel(p) for p in need if not os.path.isfile(p)]
    if len(e.get("sheets", [])) != 2:
        missing.append("2 sheets")
    return missing


def build_sets(src_dir):
    man_path = os.path.join(src_dir, "manifest.json")
    entries = []
    if os.path.isfile(man_path):
        entries = json.load(open(man_path)).get("sets", [])
    else:
        print(f"no manifest at {rel(man_path)}: every race falls back to the tinted v5 sheet")
    looks = json.load(open(LOOKS))
    sets = looks["sets"]
    keep = set()
    for e in entries:
        sid = e.get("id", "")
        if not RACE_SET.match(sid) or sid != f"v5_{e.get('hero')}_{e.get('race')}":
            print(f"skip {sid}: id must be v5_<hero>_<race>")
            continue
        miss = complete(e, src_dir)
        if miss:
            print(f"skip {sid}: missing {', '.join(miss)}")
            continue
        keep.add(sid)
        changed = write_if_changed(os.path.join(VIS, sid + ".tres"), tres_text(e, src_dir))
        sk = json.load(open(os.path.join(src_dir, e["sockets"])))
        sk.setdefault("kit_base", f"v5_{e['hero']}")
        changed |= write_if_changed(os.path.join(VIS, sid + "_sockets.json"), json.dumps(sk, separators=(",", ":")))
        sets[sid] = {"parts": json.loads(json.dumps(sets[f"v5_{e['hero']}"]["parts"])), "skin": []}
        print(f"{'wrote' if changed else 'same '} {sid}  ({e.get('status', '?')}, {rel(src_dir)})")
    for sid in list(sets.keys()):
        if RACE_SET.match(sid) and sid not in keep:
            del sets[sid]
            print(f"removed class_looks set {sid}")
    for fn in sorted(os.listdir(VIS)):
        stem = fn[:-5] if fn.endswith(".tres") else (fn[:-13] if fn.endswith("_sockets.json") else "")
        if stem and RACE_SET.match(stem) and stem not in keep:
            os.remove(os.path.join(VIS, fn))
            print(f"removed {rel(os.path.join(VIS, fn))}")
    if write_sets(sets):
        print("class_looks.json sets updated")
    print("race sets:", ", ".join(sorted(keep)) or "none")
    return sorted(keep)


# ---------------------------------------------------------------- race riders (PLAN-races-2 section 3)

MOUNTS = ["akarima", "whalesy", "kazetsuru"]
RIDERS = os.path.join(VIS, "race_riders.json")


def build_riders(src_dir):
    """data/visuals/race_riders.json = {mount: {hero: {race: res path}}} for every manifest rider whose png + json
    exist (HeroVisual.rider_sheet falls back to the Hunfolk rider for anything not listed). Always written."""
    man_path = os.path.join(src_dir, "manifest.json")
    entries = json.load(open(man_path)).get("riders", []) if os.path.isfile(man_path) else []
    out = {}
    for e in entries:
        m, h, r, sheet = e.get("mount"), e.get("hero"), e.get("race"), e.get("sheet", "")
        if m not in MOUNTS or h not in HEROES or r not in RACES:
            print(f"skip rider {e}: unknown mount / hero / race")
            continue
        png = os.path.join(src_dir, sheet)
        if not (os.path.isfile(png) and os.path.isfile(os.path.splitext(png)[0] + ".json")):
            print(f"skip rider {m}/{h}/{r}: missing {rel(png)} or its json")
            continue
        out.setdefault(m, {}).setdefault(h, {})[r] = "res://" + rel(png)
    text = json.dumps(out, indent=1, sort_keys=True) + "\n"
    changed = write_if_changed(RIDERS, text)
    n = sum(len(x) for hs in out.values() for x in hs.values())
    print(f"{'wrote' if changed else 'same '} race_riders.json: {n} rider sheets ({rel(src_dir)})")
    return out


def placeholder_riders(out_dir):
    """Fixture riders: the v6 Hunfolk ridden sheets copied under race names with the rider's skin hexes moved to
    the race ramp (so a race rider is visibly different), json copied with image/palette updated."""
    import numpy as np
    from PIL import Image
    v6 = os.path.join(ROOT, "assets", "sprites", "v6")
    os.makedirs(os.path.join(out_dir, "mounts"), exist_ok=True)
    skins = {h: json.load(open(LOOKS))["sets"][f"v5_{h}"]["skin"] for h in HEROES}
    man_path = os.path.join(out_dir, "manifest.json")
    man = json.load(open(man_path)) if os.path.isfile(man_path) else {"version": 1, "sets": []}
    man["riders"] = []
    for m in MOUNTS:
        for h in HEROES:
            meta = json.load(open(os.path.join(v6, f"{m}-ride-{h}.json")))
            img = np.array(Image.open(os.path.join(v6, f"{m}-ride-{h}.png")).convert("RGBA"))
            for r in RACES:
                out = img.copy()
                ramp = SKIN_RAMP[r]
                for i, hx in enumerate(skins[h]):
                    a = tuple(int(hx[k:k + 2], 16) for k in (1, 3, 5))
                    b = tuple(int(ramp[i + len(ramp) - len(skins[h])][k:k + 2], 16) for k in (1, 3, 5))
                    mk = (out[:, :, 0] == a[0]) & (out[:, :, 1] == a[1]) & (out[:, :, 2] == a[2]) & (out[:, :, 3] > 0)
                    out[mk, 0:3] = b
                name = f"mounts/{m}-ride-{h}-{r}"
                Image.fromarray(out).save(os.path.join(out_dir, name + ".png"))
                mm = dict(meta)
                mm["image"] = os.path.basename(name) + ".png"
                mm["placeholder"] = "gen_race_sets.py --placeholder-riders"
                json.dump(mm, open(os.path.join(out_dir, name + ".json"), "w"), indent=1)
                man["riders"].append({"mount": m, "hero": h, "race": r, "sheet": name + ".png", "status": "placeholder"})
    json.dump(man, open(man_path, "w"), indent=1)
    print(f"placeholder riders: {rel(out_dir)}/mounts ({len(man['riders'])} sheets)")


# ---------------------------------------------------------------- placeholder fixtures

def _hex(c):
    return "#%02x%02x%02x" % (c[0], c[1], c[2])


def placeholder(out_dir):
    import numpy as np
    from PIL import Image
    v5 = os.path.join(ROOT, "assets", "sprites", "v5")
    os.makedirs(os.path.join(out_dir, "sockets"), exist_ok=True)
    skins = {h: json.load(open(LOOKS))["sets"][f"v5_{h}"]["skin"] for h in HEROES}
    manifest = {"version": 1, "placeholder": True, "sets": []}
    for race in RACES:
        mc, ma, ac, aa, th, hpx, (sx, sy) = CELLS[race]
        for hero in HEROES:
            ramp = SKIN_RAMP[race]
            skin = skins[hero]
            remap = {}
            for i, h in enumerate(skin):
                j = i + (len(ramp) - len(skin))
                remap[tuple(int(h[k:k + 2], 16) for k in (1, 3, 5))] = tuple(int(ramp[j][k:k + 2], 16) for k in (1, 3, 5))
            names = []
            for kind, cell, anc in (("", mc, ma), ("-action", ac, aa)):
                meta = json.load(open(os.path.join(v5, f"{hero}{kind}.json")))
                img = np.array(Image.open(os.path.join(v5, f"{hero}{kind}.png")).convert("RGBA"))
                ow, oh = meta["cell"]
                ox, oy = meta["anchor"]
                cols, rows = meta["columns"], meta["rows"]
                out = np.zeros((rows * cell[1], cols * cell[0], 4), np.uint8)
                # nearest map: destination cell px -> source cell px, about the feet anchor
                ys = np.arange(cell[1]) - anc[1]
                xs = np.arange(cell[0]) - anc[0]
                srcy = np.floor((ys + 0.5) / sy).astype(int) + oy
                srcx = np.floor((xs + 0.5) / sx).astype(int) + ox
                vy = (srcy >= 0) & (srcy < oh)
                vx = (srcx >= 0) & (srcx < ow)
                for f in meta["frames"]:
                    fx, fy = f["x"], f["y"]
                    col, row = fx // ow, fy // oh
                    src = img[fy:fy + oh, fx:fx + ow]
                    tile = np.zeros((cell[1], cell[0], 4), np.uint8)
                    sub = src[np.clip(srcy, 0, oh - 1)][:, np.clip(srcx, 0, ow - 1)]
                    mask = vy[:, None] & vx[None, :]
                    tile[mask] = sub[mask]
                    out[row * cell[1]:(row + 1) * cell[1], col * cell[0]:(col + 1) * cell[0]] = tile
                    f["x"], f["y"], f["w"], f["h"] = col * cell[0], row * cell[1], cell[0], cell[1]
                for a, b in remap.items():
                    m = (out[:, :, 0] == a[0]) & (out[:, :, 1] == a[1]) & (out[:, :, 2] == a[2]) & (out[:, :, 3] > 0)
                    out[m, 0:3] = b
                out[:, :, 3] = np.where(out[:, :, 3] > 0, 255, 0)
                name = f"{hero}-{race}{kind}"
                Image.fromarray(out).save(os.path.join(out_dir, name + ".png"))
                pal = np.unique(out[out[:, :, 3] > 0][:, :3], axis=0)
                meta.update({"image": name + ".png", "cell": cell, "anchor": anc, "target_height": th,
                             "palette": [_hex(c) for c in pal], "placeholder": "gen_race_sets.py --placeholder"})
                json.dump(meta, open(os.path.join(out_dir, name + ".json"), "w"), indent=1)
                names.append(name + ".png")
            sk = json.load(open(os.path.join(VIS, f"v5_{hero}_sockets.json")))

            def tr(v):
                return [int(round(v[0] * sx)), int(round(v[1] * sy))] if isinstance(v, list) else v
            sk["base"] = {d: {s: tr(v) for s, v in b.items()} for d, b in sk["base"].items()}
            for an in sk["anims"].values():
                an["frames"] = [{s: tr(v) for s, v in fr.items()} for fr in an["frames"]]
            sk["target_height"] = th
            sk["kit_base"] = f"v5_{hero}"
            sid = f"v5_{hero}_{race}"
            json.dump(sk, open(os.path.join(out_dir, "sockets", sid + "_sockets.json"), "w"), separators=(",", ":"))
            manifest["sets"].append({"id": sid, "hero": hero, "race": race, "sheets": names, "cells": [mc, ac],
                                     "anchors": [ma, aa], "target_height": th, "height_px": hpx,
                                     "sockets": f"sockets/{sid}_sockets.json", "traits_baked": True, "status": "placeholder"})
    json.dump(manifest, open(os.path.join(out_dir, "manifest.json"), "w"), indent=1)
    print(f"placeholder fixtures: {rel(out_dir)} ({len(manifest['sets'])} sets)")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="assets/sprites/v061")
    ap.add_argument("--placeholder", action="store_true")
    ap.add_argument("--placeholder-riders", action="store_true",
                    help="race sets from --src, riders from fixture copies of the v6 ridden sheets (tests/fixtures/v061)")
    a = ap.parse_args()
    src = os.path.join(ROOT, a.src)
    rider_src = src
    if a.placeholder:
        src = os.path.join(ROOT, "tests", "fixtures", "v061")
        placeholder(src)
        rider_src = src
    if a.placeholder_riders:
        rider_src = os.path.join(ROOT, "tests", "fixtures", "v061")
        placeholder_riders(rider_src)
    build_sets(src)
    build_riders(rider_src)


if __name__ == "__main__":
    sys.exit(main())
