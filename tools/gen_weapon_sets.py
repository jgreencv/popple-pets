#!/usr/bin/env python3
"""v0.6.2 class weapons: turn the weapon sprite sets into SpriteSets the game resolves (HeroVisual.resolve).

    python3 tools/gen_weapon_sets.py                 # real sets only (assets/sprites/v062/manifest.json)
    python3 tools/gen_weapon_sets.py --placeholder   # real sets, plus fixture sets for every hero x weapon that
                                                     # has no real set yet (tests/fixtures/v062, from the v5 sheets)
    python3 tools/gen_weapon_sets.py --clean         # delete tests/fixtures/v062, then the real-only pass

v0.6.3 race sprites: assets/sprites/v063/manifest.json (the race x weapon sets cut from the concept art) is read
FIRST, so for a (hero, race, weapon) it has, its set wins over a v062 race draft. A v063 set is final art:
  * SpriteSet.art_final = true: HeroVisual draws it as is (no class palette swap, no race tint, no look-tier
    variant) and HeroLook adds no ClassKit / RaceTrait overlay, so no sockets file and no class_looks entry;
  * cells / anchors per sheet from its json (Sagiri 68x140 + 256x160 ...), pixel_scale 0.5 (native pixels: the
    art is 1.25x the Hunfolk scale on purpose, it is not scaled down), height_px = target_height x 44 / 78
    (the v5 Hunfolk ratio, so name / HP / FX offsets keep their place on the taller and smaller bodies);
  * no v5 action sheet fallback (a missing anim falls back to the set's own rows in Hero._anim);
  * class_weapons.json "race_weapons" {race: {weapons, default}}: the weapons a race has v063 sets for, and the
    one a class with no set of the race's maps to (HeroVisual.resolve, WeaponSets.race_weapon).

Reads <src>/manifest.json ({"sets": [{hero, weapon, sheet, action, status, anims, weapon_baked, race?}]}; sheet /
action are file names in <src>, each with a .json beside it in the v5 shape). For every listed set whose files exist
and whose action sheet has the contract's rows:
  * data/visuals/v5_<hero>_w_<weapon>.tres (v5_<hero>_<race>_w_<weapon>.tres for a race variant)  SpriteSet:
    generation "v5", sheets [move, action] (+ the v5 action sheet as a fallback when the action sheet has none of
    the rows the dojo battle plays: attack / slash1 / throw), anims (gameplay name -> sheet rows), weapon, status
  * data/visuals/<that id>_sockets.json   the v5 hero's sockets with the new rows aliased to their nearest v5 row
    ("kit_base": "v5_<hero>"), unless the manifest entry names its own sockets file
  * class_looks.json sets[<that id>] = a copy of the v5_<hero> parts / skin (clothing hexes are kept pixel-exact)
  * data/visuals/class_weapons.json   class id -> weapon key (ClassData.weapon, then BRANCH), weapon -> kit key,
    the ClassKit layers that are the carried weapon, and what was built
Idempotent. Weapon sets that are no longer listed (or whose files are missing) are removed again, so the game falls
back to today's look (v5 sheet + palette swap + ClassKit overlay) and today's attack for them.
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
WEAPONS_JSON = os.path.join(VIS, "class_weapons.json")
FIX = os.path.join(ROOT, "tests", "fixtures", "v062")
HEROES = ["boy", "girl"]
WEAPONS = ["sword", "spear", "bow", "staff", "knife"]
WSET = re.compile(r"^v5_(boy|girl)(_[a-z]+)?_w_(sword|spear|bow|staff|knife)$")
V063 = os.path.join(ROOT, "assets", "sprites", "v063")
# v0.6.3 race sprites: the weapon a class with no v063 set of the race maps to (sagiri: sword unless bow / spear)
RACE_DEFAULT = {"sagiri": "sword", "rillkin": "knife", "iwabe": "staff", "yomayu": "staff"}
HUNFOLK_FIGURE = 78.0  # v5 Hunfolk figure height (px) ...
HUNFOLK_HEIGHT_PX = 44  # ... and its SpriteSet.height_px

# ClassData.weapon -> weapon key
FIELD = {"sword": "sword", "spear": "spear", "bow": "bow", "light": "staff", "knife": "knife"}
# branch / advanced classes with no weapon field (or one that is not a weapon set): fall back by weapon
BRANCH = {"swordsman": "sword", "wave_duelist": "sword", "blade_master": "sword", "banner_knight": "spear",
          "reedlancer": "spear", "archer": "bow", "wizard": "staff", "ink_sage": "staff", "storm_caller": "staff",
          "lantern_warden": "staff", "tender": "knife"}
KITS = {"sword": "sword_master_sword", "spear": "sword_master_spear", "bow": "sword_master_bow",
        "staff": "light_bearer", "knife": "beast_tamer"}
# ClassKit (class_kits.json) layers that ARE the carried weapon: hidden when a weapon set draws it
KIT_WEAPON_LAYERS = {
    "sm_sword": {"girl": [{"tier": 1, "follow": "hip"}]},          # the hip scabbard (the boy's is baked in his sheet)
    "sm_spear": {"any": [{"held": True}]},                         # the floating spear in the hand
    "sm_bow": {"any": [{"held": True}]},                           # the bow at the side (the quiver stays)
    "light_bearer": {"any": [{"held": True}]},                     # the boy's lantern staff
    "beast_tamer": {"any": [{"tier": 1}]},  # the knife at the hip
    "blade_master": {"any": [{"tier": 1, "follow": "hip"}]},       # the long scabbard
}
# rows each weapon's action sheet must have (contract); draw / ready are wanted but optional (no draw = arm at once)
NEED = {"sword": ["slash1", "slash2", "rising"], "spear": ["thrust1", "thrust2", "sweep"], "bow": ["aim", "fire", "fire2"],
        "staff": ["cast", "throw"], "knife": ["stab1", "stab2", "whistle"]}
COMMON = ["roll", "hurt"]
WANT = ["draw", "ready"]
# gameplay animation -> sheet rows (SpriteSet.anims; hero.gd asks for "attack" = slash / orb, skills pose on it)
ANIMS = {
    "sword": {"slash": ["slash1"], "combo2": ["slash2"], "combo3": ["rising"], "orb": ["rising"], "cast": ["rising"]},
    "spear": {"slash": ["thrust1"], "combo2": ["thrust2"], "combo3": ["sweep"], "orb": ["thrust1"], "cast": ["sweep"]},
    "bow": {"slash": ["fire"], "combo2": ["fire2"], "combo3": ["fire"], "orb": ["fire"], "cast": ["aim", "fire"]},
    "staff": {"slash": ["throw"], "combo2": ["throw"], "combo3": ["throw"], "orb": ["throw"], "cast": ["cast", "throw"]},
    "knife": {"slash": ["stab1"], "combo2": ["stab2"], "combo3": ["whistle"], "orb": ["stab1"], "cast": ["whistle"]},
}
# a new row's sockets copy the nearest v5 row's (overlays: mantle, sash, pauldron ...)
SOCKET_ALIAS = {"draw": "idle", "ready": "idle", "thrust1": "slash1", "thrust2": "slash2", "sweep": "rising",
                "aim": "slash1", "fire": "slash2", "fire2": "slash1", "cast": "rising", "throw": "slash2",
                "stab1": "slash1", "stab2": "slash2", "whistle": "rising", "slash1": "slash1", "slash2": "slash2",
                "rising": "rising"}
GIRL_SOCKET_ALIAS = {"slash1": "idle", "slash2": "idle", "rising": "idle"}  # the girl's v5 sheet has no slash rows
DIRS = ["s", "se", "e", "ne", "n"]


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


def write_if_changed(path, text):
    if os.path.exists(path) and open(path).read() == text:
        return False
    open(path, "w").write(text)
    return True


def read_sets():
    looks = json.load(open(LOOKS))
    return looks["sets"]


def write_sets(sets):
    """Rewrite only the "sets" block of class_looks.json (the rest keeps its hand formatting)."""
    src = open(LOOKS).read()
    a = src.index('\n  "sets": {')
    b = src.index('\n  "tier_defaults"', a)
    out = src[:a] + '\n  "sets": ' + fmt(sets, 1) + "," + src[b:]
    json.loads(out)
    return write_if_changed(LOOKS, out)


def class_weapons():
    out = {}
    cdir = os.path.join(ROOT, "data", "classes")
    for fn in sorted(os.listdir(cdir)):
        if not fn.endswith(".tres"):
            continue
        cid = fn[:-5]
        w = ""
        for line in open(os.path.join(cdir, fn)):
            m = re.match(r'^weapon = "(.*)"', line)
            if m:
                w = FIELD.get(m.group(1), "")
        if not w:
            w = BRANCH.get(cid, "")
        if w:
            out[cid] = w
    return out


def sheet_meta(path):
    return json.load(open(os.path.splitext(path)[0] + ".json"))


def has_row(meta, name):
    return f"{name}_s" in meta.get("anims", {})


def norm(e, src):
    """The manifest may name a sheet by its .png or its .json: use the PNG (the json's "image", else same stem)."""
    for k in ("sheet", "action"):
        f = e.get(k, "")
        if f.endswith(".json"):
            img = os.path.splitext(f)[0] + ".png"
            try:
                im = json.load(open(os.path.join(src, f))).get("image", "")
                if im:
                    img = os.path.join(os.path.dirname(f), im)
            except (ValueError, OSError):
                pass
            e[k] = img
    return e


def check_set(e, src):
    """[] if the set can be used, else what is missing."""
    norm(e, src)
    miss = []
    for k in ("sheet", "action"):
        f = e.get(k, "")
        p = os.path.join(src, f)
        if not f or not os.path.isfile(p) or not os.path.isfile(os.path.splitext(p)[0] + ".json"):
            miss.append(f"{k} {f or '?'}")
    if miss:
        return miss
    try:
        mv = sheet_meta(os.path.join(src, e["sheet"]))
        ac = sheet_meta(os.path.join(src, e["action"]))
    except (ValueError, OSError) as ex:
        return [f"bad json ({ex})"]
    for r in ("idle", "walk", "run"):
        if not has_row(mv, r):
            miss.append(f"move row {r}")
    for r in COMMON + NEED.get(e["weapon"], []):
        if not has_row(ac, r):
            miss.append(f"action row {r}")
    return miss


def v5_sockets(hero, race):
    sid = f"v5_{hero}" if race == "hunfolk" else f"v5_{hero}_{race}"
    p = os.path.join(VIS, sid + "_sockets.json")
    if not os.path.isfile(p):
        p = os.path.join(VIS, f"v5_{hero}_sockets.json")
    return json.load(open(p))


def sockets_for(e, src, hero, race, meta_rows):
    if e.get("sockets") and os.path.isfile(os.path.join(src, e["sockets"])):
        sk = json.load(open(os.path.join(src, e["sockets"])))
    else:
        sk = v5_sockets(hero, race)
        anims = sk["anims"]
        for row in meta_rows:
            base = row.rsplit("_", 1)[0]
            d = row.rsplit("_", 1)[1]
            if row in anims:
                continue
            al = SOCKET_ALIAS.get(base, "idle")
            if hero == "girl":
                al = GIRL_SOCKET_ALIAS.get(al, al)
            src_row = f"{al}_{d}"
            anims[row] = json.loads(json.dumps(anims.get(src_row, anims.get(f"idle_{d}", {"frames": []}))))
    sk["kit_base"] = f"v5_{hero}"
    return sk


def tres_text(sid, e, src, hero, race, sheets, cells, height_px, traits_baked, art_final=False):
    anims = dict(ANIMS[e["weapon"]])
    anims.update({"hurt": ["hurt"], "roll": ["roll"]})
    if art_final:  # v0.6.3: every gameplay name ends on a row the set has (no v5 fallback sheet behind it)
        anims = {k: v + ["ready", "idle"] for k, v in anims.items()}
    sh = ", ".join('"res://%s"' % rel(s) for s in sheets)
    ce = ", ".join("Vector2i(%d, %d)" % (c[0], c[1]) for c in cells)
    an = "{" + ", ".join('"%s": [%s]' % (k, ", ".join('"%s"' % x for x in v)) for k, v in anims.items()) + "}"
    return "\n".join([
        '[gd_resource type="Resource" script_class="SpriteSet" format=3]',
        "",
        '[ext_resource type="Script" path="res://scripts/core/sprite_set.gd" id="1_ss"]',
        "",
        "[resource]",
        'script = ExtResource("1_ss")',
        f'id = &"{sid}"',
        'generation = "v5"',
        f'hero = "{hero}"',
        f'race = "{race}"',
        f"sheets = PackedStringArray({sh})",
        f"cells = Array[Vector2i]([{ce}])",
        f"height_px = {int(height_px)}",
        "pixel_scale = 0.5",
        f"anims = {an}",
        "traits_baked = %s" % ("true" if traits_baked else "false"),
        f'weapon = "{e["weapon"]}"',
        f'weapon_status = "{e.get("status", "draft")}"',
    ] + (["art_final = true", f'art_version = "{e.get("_version", "")}"'] if art_final else []) + [""])


def race_height(hero, race):
    p = os.path.join(VIS, f"v5_{hero}_{race}.tres")
    if race != "hunfolk" and os.path.isfile(p):
        for line in open(p):
            if line.startswith("height_px = "):
                return int(line.split("=")[1])
    return 44


def build(sources):
    """sources = [(src dir, manifest sets)], earlier sources win per (hero, race, weapon)."""
    sets = read_sets()
    built = {}
    report = {}
    keep = set()
    changed = False
    for src, entries in sources:
        for e in entries:
            hero, weapon = e.get("hero"), e.get("weapon")
            race = e.get("race", "hunfolk") or "hunfolk"
            if hero not in HEROES or weapon not in WEAPONS:
                print(f"  skip {hero}/{weapon}: unknown hero or weapon")
                continue
            sid = f"v5_{hero}_w_{weapon}" if race == "hunfolk" else f"v5_{hero}_{race}_w_{weapon}"
            if sid in keep:
                continue
            miss = check_set(e, src)
            if miss:
                print(f"  skip {sid} ({rel(src)}): missing {', '.join(miss)}")
                continue
            mv_p = os.path.join(src, e["sheet"])
            ac_p = os.path.join(src, e["action"])
            mv, ac = sheet_meta(mv_p), sheet_meta(ac_p)
            sheets = [mv_p, ac_p]
            cells = [mv["cell"], ac["cell"]]
            final = bool(e.get("_final")) and race != "hunfolk"
            if final:  # v0.6.3 race sprites: final art, drawn as is (see the module doc)
                hpx = int(round(float(mv.get("target_height", HUNFOLK_FIGURE)) * HUNFOLK_HEIGHT_PX / HUNFOLK_FIGURE))
                changed |= write_if_changed(os.path.join(VIS, sid + ".tres"),
                                            tres_text(sid, e, src, hero, race, sheets, cells, hpx, True, True))
                keep.add(sid)
                sets.pop(sid, None)
                report.setdefault(hero, {})[f"{race}:{weapon}"] = {"status": e.get("status", "review"), "source": rel(src),
                                                                    "id": sid, "no_rows": [r for r in WANT if not has_row(ac, r)],
                                                                    "art_final": True}
                print(f"  {sid}: final art ({e.get('status', 'review')}) from {rel(src)}, height_px {hpx}")
                continue
            if not any(has_row(ac, r) for r in ("attack", "slash1", "throw")):
                fb = os.path.join(ROOT, "assets", "sprites", "v5", f"{hero}-action.png")
                sheets.append(fb)
                cells.append(sheet_meta(fb)["cell"])
            rows = list(mv["anims"].keys()) + list(ac["anims"].keys())
            sk = sockets_for(e, src, hero, race, rows)
            changed |= write_if_changed(os.path.join(VIS, sid + "_sockets.json"), json.dumps(sk, separators=(",", ":")))
            changed |= write_if_changed(os.path.join(VIS, sid + ".tres"),
                                        tres_text(sid, e, src, hero, race, sheets, cells, race_height(hero, race), race != "hunfolk"))
            base = f"v5_{hero}" if race == "hunfolk" else f"v5_{hero}_{race}"
            sets[sid] = json.loads(json.dumps(sets.get(base, sets[f"v5_{hero}"])))
            keep.add(sid)
            missing_want = [r for r in WANT if not has_row(ac, r)]
            st = e.get("status", "draft")
            report.setdefault(hero, {})[weapon if race == "hunfolk" else f"{race}:{weapon}"] = {
                "status": st, "source": rel(src), "id": sid, "no_rows": missing_want}
            print(f"  {sid}: {st} from {rel(src)}" + (f" (no {', '.join(missing_want)} rows)" if missing_want else ""))
    # remove weapon sets that are no longer built
    finals = {r["id"] for h in report.values() for r in h.values() if r.get("art_final")}
    for fn in sorted(os.listdir(VIS)):
        stem = fn[:-5] if fn.endswith(".tres") else (fn[:-13] if fn.endswith("_sockets.json") else "")
        if stem and WSET.match(stem) and (stem not in keep or (stem in finals and fn.endswith("_sockets.json"))):
            os.remove(os.path.join(VIS, fn))
            print(f"  removed {fn}")
            changed = True
    for sid in [k for k in sets if WSET.match(k) and k not in keep]:
        del sets[sid]
    changed |= write_sets(sets)
    cw = {
        "_doc": "v0.6.2 class weapons (scripts/core/weapon_sets.gd). Written by tools/gen_weapon_sets.py: do not edit "
                "by hand. classes = class id -> weapon key (ClassData.weapon, then the tool's BRANCH table; a class not "
                "listed keeps today's look and attack). kits = weapon -> data/action_kits.json key. kit_weapon_layers = "
                "the ClassKit layers that are the carried weapon (hidden when a weapon set draws it). sets = what the "
                "last run built (status final | draft | stand-in from the art manifest, placeholder from fixtures).",
        "classes": class_weapons(),
        "kits": KITS,
        "kit_weapon_layers": KIT_WEAPON_LAYERS,
        "race_weapons": race_weapons(report),
        "sets": report,
    }
    changed |= write_if_changed(WEAPONS_JSON, json.dumps(cw, indent=1) + "\n")
    print(f"weapon sets: {len(keep)} built{' (files changed)' if changed else ''}")
    return report


def race_weapons(report):
    """v0.6.3 race sprites: {race: {weapons: [...], default: w}} over the final (v063) sets built for BOTH heroes."""
    per = {}
    for hero, rows in report.items():
        for key, r in rows.items():
            if r.get("art_final") and ":" in key:
                race, w = key.split(":")
                per.setdefault(race, {}).setdefault(w, set()).add(hero)
    out = {}
    for race in sorted(per):
        ws = [w for w in WEAPONS if per[race].get(w) == set(HEROES)]
        if ws:
            d = RACE_DEFAULT.get(race, ws[0])
            out[race] = {"weapons": ws, "default": d if d in ws else ws[0]}
    return out


# ---------------------------------------------------------------- placeholder fixtures (v5 sheets, renamed rows)
# action rows for a fixture set: new row -> (v5 action row, frame indices or None = all, events)
PH_ROWS = {
    "boy": {
        "sword": {"slash1": ("slash1", None, None), "slash2": ("slash2", None, None), "rising": ("rising", None, None)},
        "spear": {"thrust1": ("slash1", None, None), "thrust2": ("slash2", None, None), "sweep": ("rising", None, None)},
        "bow": {"aim": ("slash1", [0, 1, 1, 1], {"hold_frames": [2, 3]}), "fire": ("slash2", [1, 2, 3, 4], {"release_frame": 1}),
                "fire2": ("slash1", [1, 2, 3, 4], {"release_frame": 1})},
        "staff": {"cast": ("rising", None, {"hold_frames": [3, 4]}), "throw": ("slash2", [0, 1, 2, 3, 4, 4], {"release_frame": 2})},
        "knife": {"stab1": ("slash1", None, None), "stab2": ("slash2", None, None), "whistle": ("rising", [0, 1, 1, 1, 0], {"hit_frame": 2})},
    },
    "girl": {
        "sword": {"slash1": ("throw", None, {"hit_frame": 2}), "slash2": ("throw", None, {"hit_frame": 2}), "rising": ("cast", None, {"hit_frame": 3})},
        "spear": {"thrust1": ("throw", None, {"hit_frame": 2}), "thrust2": ("throw", None, {"hit_frame": 2}), "sweep": ("cast", None, {"hit_frame": 3})},
        "bow": {"aim": ("cast", [0, 1, 2, 3, 4], {"hold_frames": [3, 4]}), "fire": ("throw", [1, 2, 3, 4], {"release_frame": 1}),
                "fire2": ("throw", [1, 2, 3, 4], {"release_frame": 1})},
        "staff": {"cast": ("cast", None, None), "throw": ("throw", None, None)},
        "knife": {"stab1": ("throw", None, {"hit_frame": 2}), "stab2": ("throw", None, {"hit_frame": 2}), "whistle": ("cast", [0, 1, 2, 2, 1], {"hit_frame": 2})},
    },
}


def placeholder(out_dir, skip):
    """Fixture weapon sets from the v5 sheets: the move sheet as is, the action sheet re-laid with the contract's
    row names (draw = the first swing frames, ready = the idle frames padded into the action cell)."""
    from PIL import Image
    os.makedirs(out_dir, exist_ok=True)
    v5 = os.path.join(ROOT, "assets", "sprites", "v5")
    entries = []
    for hero in HEROES:
        mv_meta = json.load(open(os.path.join(v5, f"{hero}.json")))
        ac_meta = json.load(open(os.path.join(v5, f"{hero}-action.json")))
        mv_img = Image.open(os.path.join(v5, f"{hero}.png")).convert("RGBA")
        ac_img = Image.open(os.path.join(v5, f"{hero}-action.png")).convert("RGBA")
        cw, ch = ac_meta["cell"]
        ax, ay = ac_meta["anchor"]
        mw, mh = mv_meta["cell"]
        mx, my = mv_meta["anchor"]
        for weapon in WEAPONS:
            if (hero, weapon) in skip:
                continue
            first_swing = "slash1" if hero == "boy" else "throw"
            rows = {"roll": ("roll", None, None), "hurt": ("hurt", None, None),
                    "draw": (first_swing, [0, 1, 1, 0], {}), "ready": ("@idle", None, {})}
            rows.update(PH_ROWS[hero][weapon])
            cells = []  # (anim, src image, rect, dest)
            anims = {}
            frames = []
            r = 0
            for name, (srcname, pick, ev) in rows.items():
                for d in DIRS:
                    if srcname == "@idle":
                        a = mv_meta["anims"][f"idle_{d}"]
                        idx = a["frames"]
                        src_frames = [(mv_img, mv_meta["frames"][i], (ax - mx, ay - my)) for i in idx]
                        fps, loop = a["fps"], True
                        events = {}
                    else:
                        a = ac_meta["anims"][f"{srcname}_{d}"]
                        idx = [a["frames"][i] for i in (pick if pick is not None else range(len(a["frames"])))]
                        src_frames = [(ac_img, ac_meta["frames"][i], (0, 0)) for i in idx]
                        fps, loop = a["fps"], a.get("loop", False)
                        events = dict(a.get("events", {}))
                        if name == "draw":
                            fps, events = 18, {}
                        if ev:
                            events.update(ev)
                        for k in ("vfx", "note", "spawn_offset_note"):
                            events.pop(k, None)
                    fl = []
                    for c, (img, fr, off) in enumerate(src_frames):
                        fi = len(frames)
                        frames.append({"anim": f"{name}_{d}", "i": c, "x": c * cw, "y": r * ch, "w": cw, "h": ch})
                        cells.append((img, fr, off, c * cw, r * ch))
                        fl.append(fi)
                    an = {"row": r, "frames": fl, "grid_frames": [r * 6 + i for i in range(len(fl))], "count": len(fl),
                          "fps": fps, "loop": loop, "mode": "loop" if loop else "once"}
                    if events:
                        an["events"] = events
                    anims[f"{name}_{d}"] = an
                    r += 1
            sheet = Image.new("RGBA", (6 * cw, r * ch), (0, 0, 0, 0))
            for img, fr, off, dx, dy in cells:
                crop = img.crop((fr["x"], fr["y"], fr["x"] + fr["w"], fr["y"] + fr["h"]))
                sheet.alpha_composite(crop, (dx + off[0], dy + off[1]))
            stem = f"{hero}-{weapon}"
            sheet.save(os.path.join(out_dir, f"{stem}-action.png"))
            meta = {k: v for k, v in ac_meta.items() if k not in ("anims", "frames", "image", "rows")}
            meta.update({"image": f"{stem}-action.png", "rows": r, "columns": 6, "anims": anims, "frames": frames,
                         "placeholder": "tools/gen_weapon_sets.py --placeholder (v5 rows renamed; not art)"})
            json.dump(meta, open(os.path.join(out_dir, f"{stem}-action.json"), "w"), separators=(",", ":"))
            shutil.copy(os.path.join(v5, f"{hero}.png"), os.path.join(out_dir, f"{stem}.png"))
            m2 = dict(mv_meta)
            m2["image"] = f"{stem}.png"
            json.dump(m2, open(os.path.join(out_dir, f"{stem}.json"), "w"), separators=(",", ":"))
            entries.append({"hero": hero, "weapon": weapon, "sheet": f"{stem}.png", "action": f"{stem}-action.png",
                            "status": "placeholder", "anims": sorted({k.rsplit("_", 1)[0] for k in anims}), "weapon_baked": False})
    json.dump({"sets": entries}, open(os.path.join(out_dir, "manifest.json"), "w"), indent=1)
    print(f"placeholder: {len(entries)} fixture sets in {rel(out_dir)}")
    return entries


def read_manifest(src):
    p = os.path.join(src, "manifest.json")
    if not os.path.isfile(p):
        print(f"no manifest at {rel(p)}")
        return []
    try:
        return json.load(open(p)).get("sets", [])
    except ValueError as ex:
        print(f"manifest {rel(p)} unreadable ({ex}); treated as empty")
        return []


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="assets/sprites/v062")
    ap.add_argument("--placeholder", action="store_true", help="add fixture sets for every hero x weapon with no real set")
    ap.add_argument("--clean", action="store_true", help="delete the fixtures (tests/fixtures/v062) first")
    a = ap.parse_args()
    src = os.path.join(ROOT, a.src)
    real = read_manifest(src)
    if a.clean and os.path.isdir(FIX):
        shutil.rmtree(FIX)
        print(f"removed {rel(FIX)}")
    sources = [(src, real)]
    # v0.6.3 race sprites: the v063 race sets first (they win over a v062 race draft of the same hero/race/weapon)
    if os.path.isdir(V063) and os.path.abspath(src) != V063:
        sources.insert(0, (V063, [dict(e, _final=True, _version="v063") for e in read_manifest(V063)]))
    if a.placeholder:
        ok = {(e.get("hero"), e.get("weapon")) for e in real if not e.get("race") and not check_set(e, src)}
        if os.path.isdir(FIX):
            shutil.rmtree(FIX)
        sources.append((FIX, placeholder(FIX, ok)))
    build(sources)


if __name__ == "__main__":
    sys.exit(main())
