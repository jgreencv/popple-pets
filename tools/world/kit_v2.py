"""v0.6 environment LOOK pass: upgrades the stand-in shapes in data/world/prop_kit.json and adds the street dressing
kit. Idempotent (sets values, never appends twice). Shapes are painted by scripts/world/prop_factory.gd.

    python3 tools/world/kit_v2.py
"""
import json
import os
import re

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
PATH = os.path.join(ROOT, "data/world/prop_kit.json")

# existing kits: new shape / kind keys merged into their standin
UPGRADE = {
    "house_stilt": {"stilts": True},
    "banyan_colossal": {"kind": "banyan"},
    "willow_big": {"kind": "willow"},
    "dead_tree": {"kind": "dead"},
    "pine_snow": {"kind": "snow"},
    "maple": {"kind": "broad"},
    "bamboo_clump": {"shape": "bamboo"},
    "grove_cedar": {"shape": "grove", "kind": "conifer"},
    "grove_pine": {"shape": "grove", "kind": "conifer"},
    "grove_bamboo": {"shape": "grove", "kind": "bamboo"},
    "grove_maple": {"shape": "grove", "kind": "broad"},
    "grove_willow": {"shape": "grove", "kind": "willow"},
    "reeds_tall": {"shape": "reeds", "colors": ["#9aa860", "#5f7442", "#d4d690"]},
    "thicket_reed": {"shape": "reeds", "colors": ["#9aa860", "#5f7442", "#d4d690"]},
    "grass_tall": {"shape": "reeds", "colors": ["#7aa45a", "#4f7a44", "#b4d07e"]},
    "tea_bushes": {"shape": "bush"},
    "flowers": {"shape": "flowers"},
    "well": {"shape": "well"},
    "barrel_stack": {"shape": "barrels"},
    "waterfall_colossal": {"shape": "falls"},
    "dragon_kiln": {"shape": "kiln"},
    "stairs_stone": {"flat": True},
    "lantern_float": {"flat": True},
    "fish_weir": {"flat": True},
}

NEW = {
    "crate_stack": {"standin": {"shape": "crates", "size": [48, 40], "colors": ["#b08a5a", "#6a4a30", "#d8c8a0"]}, "foot": [40, 14], "solid": True, "group": "clutter"},
    "barrels": {"standin": {"shape": "barrels", "size": [44, 44], "colors": ["#8a5a3a", "#4a3020", "#c8a070"]}, "foot": [36, 14], "solid": True, "group": "clutter"},
    "planter": {"standin": {"shape": "planter", "size": [28, 28], "colors": ["#4f8a4a", "#8a5a3a", "#e8a0c0"]}, "foot": [22, 10], "solid": True, "tint": "leaf", "group": "clutter"},
    "planter_tree": {"standin": {"shape": "planter", "size": [36, 64], "colors": ["#4f8a4a", "#7a6a60", "#f0c0d0"]}, "foot": [26, 12], "solid": True, "tint": "leaf", "group": "clutter"},
    "stone_lantern_deco": {"standin": {"shape": "stone_lantern", "size": [28, 52], "colors": ["#b0a8b4", "#5e586a", "#ffcf8a"]}, "foot": [18, 10], "solid": True, "tint": "stone", "group": "clutter", "_note": "unlit: dressing, not a light"},
    "laundry_line": {"standin": {"shape": "laundry", "size": [80, 44], "colors": ["#6a4a32", "#ece4d4", "#8aa8c8"]}, "foot": [72, 6], "solid": True, "group": "clutter"},
    "bench": {"standin": {"shape": "bench", "size": [44, 18], "colors": ["#8a6040"]}, "foot": [40, 8], "solid": True, "group": "clutter"},
    "fence_wood": {"standin": {"shape": "fence", "size": [64, 24], "colors": ["#8a6040"]}, "foot": [64, 8], "solid": True, "group": "wall"},
    "bush": {"standin": {"shape": "bush", "size": [40, 28], "colors": ["#4f8a52", "#2f6a48", "#9ac87a"]}, "foot": [0, 0], "solid": False, "tint": "leaf", "group": "deco"},
    "bush_flower": {"standin": {"shape": "bush", "size": [36, 24], "colors": ["#5a8a52", "#356a48", "#f0a8c8"]}, "foot": [0, 0], "solid": False, "group": "deco"},
    "hedge": {"standin": {"shape": "bush", "size": [96, 28], "colors": ["#4a7a4a", "#2a5a3e", "#8ab878"]}, "foot": [88, 12], "solid": True, "tint": "leaf", "group": "wall"},
    "cattails": {"standin": {"shape": "reeds", "size": [40, 52], "colors": ["#8aa060", "#5a7040", "#c8d090"]}, "foot": [0, 0], "solid": False, "group": "deco"},
    "tree_round": {"standin": {"shape": "tree", "size": [72, 96], "colors": ["#4f8a5a", "#2f5a48", "#6a4a34"]}, "foot": [14, 8], "solid": True, "tint": "leaf", "group": "tree"},
    "tree_round_big": {"standin": {"shape": "tree", "size": [112, 144], "colors": ["#4a8058", "#2a5040", "#6a4a34"]}, "foot": [20, 10], "solid": True, "tint": "leaf", "group": "tree"},
    "grove_round": {"standin": {"shape": "grove", "kind": "broad", "size": [176, 176], "colors": ["#4a8058", "#2a5040", "#6a4a34"]}, "foot": [48, 16], "solid": True, "tint": "leaf", "group": "grove"},
    "field_lantern": {"standin": {"shape": "stone_lantern", "size": [24, 36], "colors": ["#b0a8b4", "#5e586a", "#ffcf8a"]}, "foot": [0, 0], "solid": False, "tint": "stone", "group": "light",
                      "light": {"at": [0, -18], "energy": 0.95, "scale": 1.0, "color": "#ffc070"}, "_note": "low lit lantern with no collider: light for fight fields (arenas)"},
    "stilt_hut": {"standin": {"shape": "house", "stilts": True, "size": [96, 112], "colors": ["#8a9a6a", "#e0d8c0", "#4a3428"]}, "foot": [72, 20], "solid": True, "tint": "roof", "group": "house"},
}


def dumps(obj, ind=0):
    """Like the hand-kept file: one kit per block, small dicts and lists inline."""
    flat = json.dumps(obj, separators=(", ", ": "))
    if ind >= 4 and len(flat) <= 110 or not isinstance(obj, (dict, list)):
        return flat
    pad = " " * (ind + 2)
    if isinstance(obj, list):
        return "[\n" + ",\n".join(pad + dumps(v, ind + 2) for v in obj) + "\n" + " " * ind + "]"
    return "{\n" + ",\n".join(pad + json.dumps(k) + ": " + dumps(v, ind + 2) for k, v in obj.items()) + "\n" + " " * ind + "}"


def main():
    with open(PATH, encoding="utf-8") as f:
        data = json.load(f)
    props = data["props"]
    for k, up in UPGRADE.items():
        if k in props and isinstance(props[k].get("standin"), dict):
            props[k]["standin"].update(up)
    for k, v in NEW.items():
        props[k] = v
    with open(PATH, "w", encoding="utf-8") as f:
        f.write(dumps(data) + "\n")
    print("kit_v2: %d kits (%d upgraded, %d dressing kits)" % (len(props), len(UPGRADE), len(NEW)))


if __name__ == "__main__":
    main()
