"""v0.6 environment LOOK pass: rewrites the terrain block of every town and road palette in data/world/palettes.json.

Why: pass 1 gave every town the same mid green grass and a grey stone, so with the dusk ambient on top every town read
as one dark colour. Here each town gets pastel, lighter ground that leans to its own hue:
  grass  green pulled 10-45 degrees toward the town hue (straw-gold grass in Ashibe, mint in Kirimori, olive in Hanyao)
  stone  the town hue at low saturation in warm towns (ochre pavers in Hanyao, chalk mauve in Ishikiri); cool towns
         (Kirimori, Kanaoka, Nagawa, Tomoshibi) get warm stone, so their hue lives in roofs, water and leaves and
         the dusk light does not turn the whole screen one blue
  dirt / field / rock / cliff  warm earth, bright crop green, town-tinted rock
Each terrain is [base, shade, light]: shade steps darker and cooler (toward blue), light steps lighter and warmer (toward
gold), so the ground carries warm/cool accents instead of one tint. Roads blend the two towns they join. Roof slots are
eased to pastel. Suiren (scene-backed, hand-made art) is left alone. Deterministic: re-running gives the same file.

    python3 tools/world/palette_v2.py
"""
import colorsys
import json
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
PATH = os.path.join(ROOT, "data/world/palettes.json")

ORDER = ["suiren", "town_2", "kirimori", "town_4", "town_5", "town_6", "hanyao", "town_8", "town_9", "town_10"]

# per town: grass hue (deg), grass sat, stone hue, stone sat, value lift
TOWN = {
    "suiren":   (140, 0.38, 268, 0.10, 0.00),
    "town_2":   (78, 0.46, 44, 0.20, 0.03),    # Ashibe: straw gold
    "kirimori": (150, 0.36, 38, 0.1, 0.04),    # Kirimori: frost mint (warm pale stone against the mint)
    "town_4":   (88, 0.44, 22, 0.22, 0.02),    # Sugimine: sunset orange
    "town_5":   (140, 0.34, 32, 0.14, 0.00),   # Kanaoka: slate indigo roofs over warm sandstone
    "town_6":   (138, 0.40, 40, 0.13, 0.03),   # Nagawa: river blue water and roofs, warm quay stone
    "hanyao":   (82, 0.42, 26, 0.30, 0.02),    # Hanyao: ochre walls, vermilion
    "town_8":   (112, 0.32, 325, 0.10, 0.06),  # Ishikiri: chalk mauve
    "town_9":   (96, 0.34, 90, 0.12, 0.03),    # Sagihara: sage
    "town_10":  (140, 0.44, 30, 0.12, 0.02),   # Tomoshibi: jade roofs and leaves, warm lantern-lit stone
}


def hx(h, s, v):
    r, g, b = colorsys.hsv_to_rgb((h % 360) / 360.0, max(0, min(1, s)), max(0, min(1, v)))
    return "#%02x%02x%02x" % (round(r * 255), round(g * 255), round(b * 255))


def toward(h, target, amt):
    d = ((target - h + 180) % 360) - 180
    return h + max(-amt, min(amt, d))


def tri(h, s, v):
    """[base, shade, light]: shade darker and cooler, light lighter and warmer."""
    return [hx(h, s, v), hx(toward(h, 235, 14), s + 0.06, v - 0.13), hx(toward(h, 50, 10), s - 0.04, v + 0.1)]


def terrain(gh, gs, sh, ss, lift):
    return {
        "g": tri(gh, gs, 0.64 + lift),
        "s": tri(sh, ss, 0.76 + lift),
        "d": tri(28, 0.34, 0.66 + lift),
        "f": tri(88, 0.5, 0.64 + lift),
        "r": tri(sh, ss * 0.7 + 0.04, 0.58 + lift),
        "c": tri(sh, ss * 0.6 + 0.08, 0.44 + lift),
    }


def dumps(obj):
    """indent 2 like the original file, with lists of plain values kept on one line."""
    import re
    txt = json.dumps(obj, indent=2)
    return re.sub(r"\[\s*([^\[\]{}]*?)\s*\]", lambda m: "[" + re.sub(r"\s*\n\s*", " ", m.group(1)) + "]", txt)


def mix_h(a, b):
    d = ((b - a + 180) % 360) - 180
    return a + d / 2.0


def main():
    with open(PATH, encoding="utf-8") as f:
        pal = json.load(f)
    for tid, (gh, gs, sh, ss, lift) in TOWN.items():
        if tid == "suiren" or tid not in pal:
            continue
        pal[tid]["terrain"] = terrain(gh, gs, sh, ss, lift)
        slots = pal[tid].get("slots", {})
        if "roof" in slots:
            r, g, b = (int(slots["roof"][i:i + 2], 16) / 255.0 for i in (1, 3, 5))
            h, s, v = colorsys.rgb_to_hsv(r, g, b)
            slots["roof"] = hx(h * 360, min(s, 0.58), max(v, 0.74))
    for k in pal:
        if not k.startswith("road_"):
            continue
        a, b = (int(x) for x in k.split("_")[1:3])
        ta, tb = TOWN[ORDER[a - 1]], TOWN[ORDER[b - 1]]
        pal[k]["terrain"] = terrain(mix_h(ta[0], tb[0]), (ta[1] + tb[1]) / 2, mix_h(ta[2], tb[2]), (ta[3] + tb[3]) / 2,
                                    (ta[4] + tb[4]) / 2)
    with open(PATH, "w", encoding="utf-8") as f:
        f.write(dumps(pal) + "\n")
    print("palette_v2: terrain rewritten for", sum(1 for k in pal if k in TOWN or k.startswith("road_")) - 1, "palettes")


if __name__ == "__main__":
    main()
