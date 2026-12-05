#!/usr/bin/env python3
"""Generates the v0.6 Hunto world data (DESIGN lane):
  data/world/prop_kit.json, data/world/palettes.json, data/world/hunto.json, data/world/areas/*.json

The JSON files are the deliverable and may be hand-tuned, but re-running this script overwrites them.
Run: python3 tools/world/gen_world.py && python3 tools/world/validate_world.py -v
"""
from __future__ import annotations

import colorsys
import json
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import worldlib as W  # noqa: E402

ATLAS = "res://assets/tiles/hunto-town1-tiles-32.png"


# ====================================================================== prop kit

def atlas(rect, foot, solid=True, **kw):
    d = {"src": {"atlas": ATLAS, "rect": rect}, "foot": foot, "solid": solid and foot != [0, 0]}
    d.update(kw)
    return d


def stand(shape, size, colors, foot, solid=True, **kw):
    d = {"standin": {"shape": shape, "size": size, "colors": colors}, "foot": foot, "solid": solid and foot != [0, 0]}
    d.update(kw)
    return d


LAMP = "#ffb466"


def light(at, energy=1.0, scale=0.9, color=LAMP):
    return {"at": at, "energy": energy, "scale": scale, "color": color}


def build_kit():
    k = {}
    # --- the 14 Suiren atlas props (rects from assets/tiles/hunto-town1-tiles-32.json, feet from tools/build_world.gd)
    k["house_teal"] = atlas([128, 96, 128, 128], [104, 40], group="house")
    k["house_red"] = atlas([256, 96, 128, 128], [104, 40], group="house")
    k["house_stilt_teal"] = atlas([0, 96, 128, 144], [104, 40], group="house")
    k["tree_cherry"] = atlas([384, 96, 64, 96], [14, 8], group="tree")
    k["tree_willow"] = atlas([448, 96, 64, 96], [14, 8], group="tree")
    k["lantern_post"] = atlas([0, 240, 32, 64], [8, 6], group="light", light=light([4, -50], 1.15, 0.9))
    k["stone_lantern"] = atlas([32, 240, 32, 64], [12, 8], group="light", light=light([0, -36], 0.9, 0.9))
    k["red_lantern"] = atlas([160, 64, 32, 32], [0, 0], solid=False, group="light", light=light([0, -16], 0.6, 0.7, "#ff8a5a"))
    k["bamboo"] = atlas([64, 240, 32, 64], [10, 6], group="tree")
    k["crate"] = atlas([64, 64, 32, 32], [28, 14], group="clutter")
    k["fence"] = atlas([96, 64, 32, 32], [32, 8], group="wall")
    k["fence_end"] = atlas([128, 64, 32, 32], [32, 8], group="wall")
    k["boat"] = atlas([288, 64, 64, 32], [0, 0], solid=False, group="boat", light=light([22, -22], 0.45, 0.5))
    k["bridge_arch"] = atlas([96, 240, 160, 64], [0, 0], solid=False, group="bridge", z=-1,
                             _note="deck is walkable; actors always draw over it (z -1)")
    # atlas deco (non-solid, not in the 14)
    k["lily_pad"] = atlas([480, 32, 32, 32], [0, 0], solid=False, group="deco", z=-1)
    k["lily_lotus"] = atlas([0, 64, 32, 32], [0, 0], solid=False, group="deco", z=-1)
    k["reeds"] = atlas([32, 64, 32, 32], [0, 0], solid=False, group="deco")

    # --- stand-ins (code-drawn until the art team's object files land; swap by setting "src": {"file": ...})
    R, WL, LF, ST, WD, CL = "roof", "wall", "leaf", "stone", "wood", "cloth"
    # houses
    k["house_small"] = stand("house", [96, 96], ["#c85a4a", "#e8d8c0", "#5a3a30"], [80, 32], tint=R, group="house")
    k["house_mid"] = stand("house", [128, 128], ["#c85a4a", "#e8d8c0", "#5a3a30"], [104, 40], tint=R, group="house")
    k["house_wide"] = stand("house", [192, 128], ["#c85a4a", "#e8d8c0", "#5a3a30"], [168, 44], tint=R, group="house")
    k["house_tall"] = stand("house", [128, 192], ["#c85a4a", "#e8d8c0", "#5a3a30"], [104, 44], tint=R, group="house",
                            _note="two storeys with a balcony")
    k["longhouse"] = stand("house", [256, 112], ["#8a5a4a", "#d8c8b0", "#4a3028"], [232, 44], tint=R, group="house",
                           _note="warehouse, granary, miners' barracks")
    k["house_stilt"] = stand("house", [128, 160], ["#4a8a8a", "#e8d8c0", "#3a2a24"], [96, 28], tint=R, group="house",
                             _note="on posts; stands on pier or shallow bank")
    k["teahouse"] = stand("house", [224, 176], ["#5a8a6a", "#efe2c8", "#4a3028"], [196, 48], tint=R, group="house")
    k["shrine_small"] = stand("house", [80, 96], ["#c8503a", "#efe2c8", "#3a2420"], [56, 28], tint=R, group="house")
    k["dojo_hall"] = stand("house", [288, 224], ["#c8503a", "#efe2c8", "#3a2420"], [256, 56], tint=R, group="house",
                           _note="dojo building; the door point sits in front of its centre")
    k["bell_tower"] = stand("tower", [112, 224], ["#c8503a", "#d8c8b0", "#3a2420"], [88, 36], tint=R, group="house")
    k["stall_market"] = stand("stall", [96, 80], ["#d86a4a", "#e8d8c0", "#5a3a30"], [88, 28], tint=CL, group="clutter")
    k["stall_food"] = stand("stall", [80, 72], ["#e8a04a", "#e8d8c0", "#5a3a30"], [72, 24], tint=CL, group="clutter")
    # landmarks (colossal: 5-14 tiles tall, the frame crops them)
    k["pagoda_colossal"] = stand("tower", [192, 448], ["#c8503a", "#3a2a30", "#e8c070"], [150, 60], tint=R, cls=1)
    k["granary_colossal"] = stand("house", [256, 352], ["#b8904a", "#e8d8b0", "#4a3428"], [224, 60], tint=R, cls=1,
                                  _note="the Sky Granary: stacked straw roofs on tall posts")
    k["waterwheel_colossal"] = stand("wheel", [224, 288], ["#7a5a3a", "#4a3428", "#a8d8e8"], [180, 40], cls=1)
    k["cedar_giant"] = stand("tree", [128, 352], ["#2f5a4a", "#1f3d38", "#6a4030"], [36, 16], tint=LF, cls=1)
    k["cedar_grandfather"] = stand("tree", [224, 512], ["#2f5a4a", "#1f3d38", "#6a4030"], [64, 24], tint=LF, cls=1)
    k["banyan_colossal"] = stand("tree", [352, 384], ["#3f6a4a", "#2a4a38", "#7a5a40"], [120, 40], tint=LF, cls=1)
    k["headframe_colossal"] = stand("tower", [160, 448], ["#5a4a52", "#2a1a1a", "#ffb060"], [128, 48], cls=1,
                                    light=light([0, -300], 1.1, 1.2, "#ffa040"), _note="mine headframe over the lamp shafts")
    k["kiln_stack_colossal"] = stand("tower", [112, 480], ["#8a4a3a", "#3a2420", "#ff8a4a"], [88, 40], cls=1,
                                     light=light([0, -420], 0.9, 1.0, "#ff7a3a"), _note="dragon-kiln chimney, ember glow at the top")
    k["monolith_colossal"] = stand("rock", [160, 480], ["#d8ccd0", "#a89aa8", "#f0e8e8"], [128, 48], tint=ST, cls=1,
                                   _note="uncut stone pillar left standing in the quarry")
    k["cliff_spire_colossal"] = stand("rock", [192, 512], ["#6a6478", "#4a4458", "#8a84a0"], [150, 60], tint=ST, cls=1)
    k["waterfall_colossal"] = stand("wall", [160, 416], ["#a8d8f0", "#6a98c8", "#ffffff"], [0, 0], solid=False, cls=1,
                                    _note="placed against a cliff band; spray at the base")
    k["statue_colossal"] = stand("tower", [192, 448], ["#8a9aa0", "#5a6a70", "#c8d8d8"], [140, 52], tint=ST, cls=1,
                                 _note="the Stone Warden: a robed river guardian holding a lantern")
    k["bridge_tower_colossal"] = stand("tower", [128, 448], ["#a87a5a", "#4a3428", "#e8c070"], [96, 40], tint=R, cls=1)
    k["heron_tower_colossal"] = stand("tower", [128, 480], ["#8a7a5a", "#4a3a28", "#e8e8d8"], [96, 40], cls=1,
                                      _note="stilted watchtower with heron nests on every ledge")
    k["crane_derrick_colossal"] = stand("tower", [192, 480], ["#7a5a3a", "#3a2a20", "#c8b8a0"], [64, 40], cls=1,
                                        _note="timber quarry crane with a hanging stone block")
    k["skyship_mast_colossal"] = stand("tower", [96, 512], ["#6a4a3a", "#2a1a1a", "#e8c070"], [64, 32], cls=1,
                                       _note="skyship mooring mast (the ship to Hoshirai comes later)")
    k["city_gate_colossal"] = stand("citygate", [288, 256], ["#c8503a", "#d8b070", "#3a2420"], [0, 0], solid=False, tint=R, cls=1,
                                    _note="walk-through gatehouse; place on a city wall gap")
    k["rootbound_gate_colossal"] = stand("arch", [320, 384], ["#6a5a48", "#3f6a4a", "#a89a80"], [0, 0], solid=False, cls=1,
                                         _note="old stone gate swallowed by banyan roots; walk-through")
    k["aqueduct_colossal"] = stand("aqueduct", [384, 288], ["#a89a8a", "#6a5a50", "#88b8d8"], [0, 0], solid=False, cls=1,
                                   _note="overhead stone aqueduct span; walk under it")
    k["paifang_colossal"] = stand("gate", [288, 320], ["#c8503a", "#3a2a30", "#e8c070"], [0, 0], solid=False, tint=R, cls=1,
                                  _note="towering memorial archway; walk-through")
    # gates and walls
    k["paifang"] = stand("gate", [224, 176], ["#c8503a", "#3a2a30", "#e8c070"], [0, 0], solid=False, tint=R)
    k["road_gate"] = stand("gate", [160, 144], ["#8a5a3a", "#3a2a20", "#e8c070"], [0, 0], solid=False, tint=R,
                           _note="exit marker; walk-through")
    k["shrine_gate"] = stand("gate", [128, 128], ["#c8503a", "#3a2420", "#e8c070"], [0, 0], solid=False, tint=R)
    k["wall_city"] = stand("wall", [128, 112], ["#c8a070", "#8a6a48", "#c8503a"], [128, 40], tint=WL)
    k["wall_low"] = stand("wall", [64, 40], ["#b8a890", "#8a7a68", "#d8c8b0"], [64, 16], tint=WL)
    k["ruins_wall"] = stand("wall", [128, 80], ["#8a8278", "#5a5450", "#3f6a4a"], [120, 24], tint=ST)
    k["cliff_face"] = stand("wall", [192, 192], ["#6a6478", "#4a4458", "#8a84a0"], [192, 48], tint=ST,
                            _note="rock face dressing at the foot of a cliff band")
    k["stairs_stone"] = stand("deck", [96, 64], ["#a8a0a8", "#7a7280", "#c8c0c8"], [0, 0], solid=False, z=-1)
    # bridges, water
    k["bridge_long"] = stand("deck", [224, 64], ["#a8603a", "#5a3020", "#e8c070"], [0, 0], solid=False, tint=R, z=-1)
    k["bridge_moon"] = stand("deck", [128, 80], ["#c8503a", "#5a3020", "#e8c070"], [0, 0], solid=False, tint=R, z=-1)
    k["waterwheel"] = stand("wheel", [128, 144], ["#7a5a3a", "#4a3428", "#a8d8e8"], [96, 24])
    k["barge"] = stand("boat", [192, 64], ["#6a4a3a", "#3a2a20", "#d8c8a0"], [0, 0], solid=False)
    k["sampan"] = stand("boat", [96, 40], ["#7a5a3a", "#3a2a20", "#d8c8a0"], [0, 0], solid=False)
    k["lantern_float"] = stand("pile", [24, 20], ["#ffb070", "#c85a4a", "#fff0c0"], [0, 0], solid=False,
                               light=light([0, -8], 0.55, 0.5, "#ffb070"), _note="floating river lantern (lit)")
    k["dock_post"] = stand("post", [24, 48], ["#7a5a3a", "#3a2a20", "#c8b8a0"], [0, 0], solid=False, interact="dock")
    k["launch_deck"] = stand("deck", [128, 96], ["#8a5a3a", "#6a4030", "#9fe0d8"], [0, 0], solid=False, interact="launch",
                             _note="Kazetsuru lookout: plank deck with a wind-ribbon pole")
    # trees and plants
    k["cedar"] = stand("tree", [64, 160], ["#2f5a4a", "#1f3d38", "#6a4030"], [16, 10], tint=LF, group="tree")
    k["pine"] = stand("tree", [64, 128], ["#3a5a48", "#24403a", "#6a4a38"], [14, 10], tint=LF, group="tree")
    k["pine_snow"] = stand("tree", [64, 128], ["#3a5a58", "#e8f0f0", "#6a4a38"], [14, 10], group="tree")
    k["maple"] = stand("tree", [80, 112], ["#c8503a", "#8a3028", "#5a3a28"], [14, 8], group="tree")
    k["willow_big"] = stand("tree", [112, 144], ["#6a9a5a", "#4a7048", "#5a4030"], [18, 10], tint=LF, group="tree")
    k["bamboo_clump"] = stand("tree", [64, 144], ["#6a9a4a", "#4a7038", "#a8c870"], [20, 10], group="tree")
    k["dead_tree"] = stand("tree", [96, 192], ["#6a6058", "#4a4038", "#8a8070"], [16, 10], group="tree")
    k["grove_cedar"] = stand("tree", [160, 224], ["#2f5a4a", "#1f3d38", "#6a4030"], [40, 16], tint=LF, group="grove",
                             _note="a clump of trees as one prop: cheap dense edges")
    k["grove_pine"] = stand("tree", [160, 192], ["#3a5a48", "#24403a", "#6a4a38"], [40, 16], tint=LF, group="grove")
    k["grove_bamboo"] = stand("tree", [128, 176], ["#6a9a4a", "#4a7038", "#a8c870"], [36, 14], group="grove")
    k["grove_maple"] = stand("tree", [160, 176], ["#c8603a", "#8a3a28", "#5a3a28"], [40, 16], group="grove")
    k["grove_willow"] = stand("tree", [176, 160], ["#6a9a5a", "#4a7048", "#5a4030"], [40, 16], tint=LF, group="grove")
    k["reeds_tall"] = stand("pile", [48, 48], ["#a8a060", "#7a7040", "#d8c890"], [0, 0], solid=False, group="deco")
    k["thicket_reed"] = stand("pile", [96, 64], ["#a8a060", "#7a7040", "#d8c890"], [0, 0], solid=False, group="deco")
    k["grass_tall"] = stand("pile", [40, 32], ["#7a9a5a", "#5a7a48", "#a8c080"], [0, 0], solid=False, group="deco")
    k["tea_bushes"] = stand("pile", [64, 28], ["#4a8a5a", "#2f6a48", "#8ac08a"], [0, 0], solid=False, group="deco")
    k["flowers"] = stand("pile", [32, 16], ["#e8a0c0", "#c8789a", "#f0e080"], [0, 0], solid=False, group="deco")
    # rocks
    k["rock_small"] = stand("rock", [32, 24], ["#8a8494", "#5e586a", "#aaa4b4"], [24, 10], tint=ST, group="rock")
    k["rock_big"] = stand("rock", [96, 72], ["#7a7488", "#55505c", "#9a94a8"], [80, 28], tint=ST, group="rock")
    k["boulder_moss"] = stand("rock", [64, 48], ["#6a7468", "#4a5448", "#8a9a78"], [52, 20], group="rock")
    k["stone_stack"] = stand("stack", [80, 56], ["#d8ccd0", "#a89aa8", "#f0e8e8"], [72, 24], tint=ST, group="clutter",
                             _note="cut stone blocks")
    # statues, posts, clutter
    k["statue_guardian"] = stand("tower", [48, 112], ["#8a9aa0", "#5a6a70", "#c8d8d8"], [32, 16], tint=ST)
    k["watchtower"] = stand("tower", [96, 256], ["#7a5a3a", "#3a2a20", "#d8c8a0"], [72, 32])
    k["kiln_chimney"] = stand("tower", [64, 224], ["#8a4a3a", "#3a2420", "#ff8a4a"], [48, 24])
    k["dragon_kiln"] = stand("wall", [320, 96], ["#a85a3a", "#5a2a20", "#ff9a5a"], [300, 40], tint=R,
                             _note="one segment of a stepped climbing kiln")
    k["mine_mouth"] = stand("arch", [128, 112], ["#5a4a52", "#2a1a1a", "#ffb060"], [96, 16], interact="harvest",
                            light=light([0, -60], 0.8, 0.8, "#ffa040"))
    k["mine_cart"] = stand("cart", [48, 36], ["#6a5a50", "#3a2a24", "#c87a4a"], [40, 16], group="clutter")
    k["well"] = stand("pile", [48, 40], ["#8a8494", "#5e586a", "#5a8ab8"], [36, 20], group="clutter")
    k["drying_rack"] = stand("wall", [112, 56], ["#a88a5a", "#6a5030", "#d8c890"], [104, 14], group="clutter")
    k["hay_cart"] = stand("cart", [80, 48], ["#c8a85a", "#7a5a38", "#e8d890"], [64, 20], group="clutter")
    k["barrel_stack"] = stand("pile", [48, 40], ["#8a5a3a", "#5a3a28", "#c8a070"], [40, 16], group="clutter")
    k["banner_pole"] = stand("post", [16, 128], ["#c8503a", "#3a2420", "#e8c070"], [0, 0], solid=False, tint=CL)
    k["sign_post"] = stand("post", [24, 48], ["#8a5a3a", "#3a2420", "#e8d8b0"], [8, 6], interact="sign")
    k["harvest_marker"] = stand("post", [32, 64], ["#e8c070", "#5a3a28", "#9fe0d8"], [10, 8], interact="harvest",
                                _note="generic harvest site marker (basket on a pole)")
    k["fish_weir"] = stand("deck", [96, 48], ["#8a6a48", "#4a3428", "#a8d8e8"], [0, 0], solid=False, interact="harvest")
    k["lantern_tall"] = stand("post", [32, 112], ["#3a2a2a", "#c85a3a", "#ffd080"], [10, 8], group="light",
                              light=light([0, -96], 1.2, 1.1, "#ffc070"))
    k["banyan_root_arch"] = stand("arch", [192, 160], ["#7a5a40", "#4a3428", "#3f6a4a"], [0, 0], solid=False, tint=LF)
    k["tea_rack"] = stand("wall", [96, 48], ["#a88a5a", "#6a5030", "#6a9a5a"], [88, 12], group="clutter")

    for v in k.values():
        if v.pop("cls", None):
            v["class"] = "colossal"
    return {"_doc": "v0.6 shared prop kit (PLAN 3.4). 14 Suiren atlas props + atlas deco + code-drawn stand-ins. "
                    "foot = collider [w, h] in world units, bottom-centred at the prop's ground contact. tint = palette slot. "
                    "class colossal = landmark 5-16 tiles tall that the frame crops. group is a note for the art team.",
            "props": k}


# ====================================================================== palettes

def hx(r, g, b):
    return "#%02x%02x%02x" % (max(0, min(255, round(r * 255))), max(0, min(255, round(g * 255))), max(0, min(255, round(b * 255))))


def hsl(h, s, l):
    r, g, b = colorsys.hls_to_rgb((h % 360) / 360.0, l, s)
    return hx(r, g, b)


def mixc(a, b, t):
    ca = [int(a[i:i + 2], 16) for i in (1, 3, 5)]
    cb = [int(b[i:i + 2], 16) for i in (1, 3, 5)]
    return "#%02x%02x%02x" % tuple(round(ca[i] + (cb[i] - ca[i]) * t) for i in range(3))


def tri(h, s, l, d=0.09):
    return [hsl(h, s, l), hsl(h, s * 1.05, l - d), hsl(h, s * 0.95, l + d)]


TOWN_HUE = {
    # hue owner, grass hue pull, light colour, theme word
    "suiren": (268, "#ffb466"), "town_2": (48, "#ffc070"), "kirimori": (170, "#ffe0b0"),
    "town_4": (24, "#ffa860"), "town_5": (232, "#ffa040"), "town_6": (204, "#ffc890"),
    "hanyao": (4, "#ff9a5a"), "town_8": (330, "#ffd0a8"), "town_9": (92, "#ffd890"), "town_10": (146, "#ffc070"),
}


def town_palette(tid):
    hue, lamp = TOWN_HUE[tid]
    dusk = 262
    # CanvasModulate: pastel, dusk-leaning, carries the owner hue
    th = hue + ((dusk - hue + 180) % 360 - 180) * 0.35
    p = {
        "hue": hue,
        "tint": hsl(th, 0.30, 0.64),
        "light": lamp,
        "sky": [hsl(dusk + (hue - dusk) * 0.15, 0.40, 0.17), hsl(th, 0.32, 0.36), hsl(hue, 0.42, 0.62), hsl(35 + (hue - 35) * 0.25, 0.85, 0.78)],
        "haze": hsl(hue, 0.25, 0.74),
        "terrain": {
            "g": tri(128 + ((hue - 128 + 180) % 360 - 180) * 0.18, 0.26, 0.45),
            "s": tri(hue, 0.08, 0.60),
            "d": tri(28 + ((hue - 28 + 180) % 360 - 180) * 0.15, 0.22, 0.47),
            "f": tri(100 + ((hue - 100 + 180) % 360 - 180) * 0.15, 0.32, 0.48),
            "r": tri(hue, 0.07, 0.47),
            "c": tri(hue, 0.12, 0.30, 0.07),
        },
        "water": [hsl(hue + ((205 - hue + 180) % 360 - 180) * 0.82, 0.38, 0.42), hsl(205, 0.40, 0.32), hsl(195, 0.45, 0.62)],
        "slots": {
            "roof": hsl(hue, 0.55, 0.52), "wall": hsl(hue, 0.30, 0.86), "leaf": hsl(128 + ((hue - 128 + 180) % 360 - 180) * 0.2, 0.30, 0.38),
            "stone": hsl(hue, 0.08, 0.66), "wood": hsl(22, 0.35, 0.36), "cloth": hsl(hue, 0.60, 0.60), "metal": hsl(hue, 0.08, 0.50),
        },
    }
    return p


def build_palettes(roads):
    pals = {"_doc": "v0.6 palettes (PLAN 3.5). terrain entries are [base, shade, light]. tint is the CanvasModulate colour. "
                    "hue = the one colour that owns the town (degrees). water is a tint hint for the atlas water (optional). "
                    "Roads blend the two towns they join."}
    for t in TOWN_HUE:
        pals[t] = town_palette(t)
    # Suiren keeps its scene look: tint matches the scene's DuskTint (0.5, 0.47, 0.74)
    pals["suiren"]["tint"] = "#8078bc"
    pals["suiren"]["sky"] = ["#2a2450", "#5a4a8a", "#c8789a", "#ffcf8a"]
    pals["suiren"]["haze"] = "#c8a0b8"
    # hand nudges per town
    pals["hanyao"]["sky"] = ["#1e1a34", "#3e3260", "#8a4a6a", "#e8906a"]  # storm violet over kiln ember
    pals["hanyao"]["haze"] = "#b08a9a"
    pals["kirimori"]["haze"] = "#d8eee8"  # frost mist
    pals["town_5"]["sky"] = ["#14182c", "#2a3254", "#5a5a8a", "#e8a060"]  # lamp-smoke night falling
    pals["town_10"]["sky"] = ["#1a1e34", "#2e3e5a", "#4a7a6a", "#ffc080"]
    for rid, a, b in roads:
        pa, pb = pals[a], pals[b]
        p = {"hue": pa["hue"], "blend": [a, b], "tint": mixc(pa["tint"], pb["tint"], 0.5), "light": mixc(pa["light"], pb["light"], 0.5),
             "sky": [mixc(x, y, 0.5) for x, y in zip(pa["sky"], pb["sky"])], "haze": mixc(pa["haze"], pb["haze"], 0.5),
             "terrain": {c: [mixc(x, y, 0.5) for x, y in zip(pa["terrain"][c], pb["terrain"][c])] for c in pa["terrain"]},
             "water": [mixc(x, y, 0.5) for x, y in zip(pa["water"], pb["water"])],
             "slots": {s: mixc(pa["slots"][s], pb["slots"][s], 0.5) for s in pa["slots"]}}
        pals[rid] = p
    return pals


# ====================================================================== hunto graph

TOWNS = [
    # id, order, name, name_tbd, theme, level, map, music mood
    ("suiren", 1, "Suiren", False, "water-lily canal town, the start", [3, 5], [22, 82], "canal town at dusk, frogs and lanterns"),
    ("town_2", 2, "Ashibe", True, "reed marsh and the mirror paddies", [5, 7], [16, 64], "open sky, wind in reeds, slow and bright"),
    ("kirimori", 3, "Kirimori", False, "misty tea terraces, cold mountain air", [7, 9], [12, 42], "mountain mist, temple bells, cold air"),
    ("town_4", 4, "Sugimine", True, "cedar ridge, the sunset road", [9, 11], [30, 24], "golden hour on a ridge, woodcutters"),
    ("town_5", 5, "Kanaoka", True, "mining town on the hill, lamps in the shafts", [11, 13], [48, 14], "work rhythm, picks and lamps, night shift"),
    ("town_6", 6, "Nagawa", True, "river crossroads, barges and a toll bridge", [13, 15], [50, 40], "busy river trade, ferry calls, flowing"),
    ("hanyao", 7, "Hanyao", False, "walled kiln city, storm clouds over the dragon kilns", [15, 17], [70, 30], "city drums, kiln fire, storm tension"),
    ("town_8", 8, "Ishikiri", True, "quarry town, cut stone and deep pits", [17, 19], [86, 16], "hammer and echo, deep and uneasy"),
    ("town_9", 9, "Sagihara", True, "heron marsh and watchtowers", [19, 21], [84, 50], "still water, watchful, sparse"),
    ("town_10", 10, "Tomoshibi", True, "lantern river town, roots through old stone", [21, 22], [64, 68], "floating lanterns, old and solemn, last dojo"),
]

# keys of data/audio/music.json "themes" (the game calls Music.play_for_area(area_id, music_theme))
MUSIC_THEMES = {"suiren": "water", "town_2": "canal", "kirimori": "tea_mist", "town_4": "mountain", "town_5": "kiln",
                "town_6": "market", "hanyao": "kiln", "town_8": "mountain", "town_9": "tea_mist", "town_10": "capital"}

ROADS = [
    # id, a, b, name, theme, level, map
    ("road_1_2", "suiren", "town_2", "Reedmarsh Causeway", "willow causeway over the low marsh", [4, 6], [18, 74]),
    ("road_2_3", "town_2", "kirimori", "Mistfoot Climb", "foothill switchbacks, bamboo and a great waterfall", [6, 8], [13, 53]),
    ("road_3_4", "kirimori", "town_4", "Frostpine Pass", "high pass between frozen spires, drop to the clouds", [8, 10], [20, 32]),
    ("road_4_5", "town_4", "town_5", "Sunset Cedar Road", "cedar avenue glowing orange at dusk", [10, 12], [40, 18]),
    ("road_5_6", "town_5", "town_6", "Old Cart Descent", "abandoned mine rails down through hedgerows", [12, 14], [50, 27]),
    ("road_6_7", "town_6", "hanyao", "Barge Towpath", "towpath and locks along the trade canal", [14, 16], [60, 36]),
    ("road_7_8", "hanyao", "town_8", "Stonecutters' Way", "ochre hills, broken kilns and spoil heaps", [16, 18], [78, 22]),
    ("road_8_9", "town_8", "town_9", "Heron Fen Road", "descent into fens past drowned watchtowers", [18, 20], [86, 34]),
    ("road_9_10", "town_9", "town_10", "Lantern Bank Road", "river bank of roots and floating lanterns", [20, 22], [74, 60]),
]

# exits: (area_a:exit, area_b:exit, requires, locked text)
LINKS = [
    ("suiren:north_gate", "road_1_2:west", {"flags_any": ["act1_hollows_met", "act1_scene2_open"], "flags": [], "dojos": []},
     "The road north is closed for now."),
    ("road_1_2:east", "town_2:west", {}, ""),
    ("town_2:north", "road_2_3:west", {}, ""),
    ("road_2_3:east", "kirimori:south", {}, ""),
    ("kirimori:east", "road_3_4:west", {"dojos": ["mist_temple"]}, "Frost closes the pass. The temple keepers will open it for a proven partner."),
    ("road_3_4:east", "town_4:west", {}, ""),
    ("town_4:east", "road_4_5:west", {}, ""),
    ("road_4_5:east", "town_5:west", {}, ""),
    ("town_5:south", "road_5_6:west", {}, ""),
    ("road_5_6:east", "town_6:north", {}, ""),
    ("town_6:east", "road_6_7:west", {}, ""),
    ("road_6_7:east", "hanyao:west", {}, ""),
    ("hanyao:north", "road_7_8:west", {"dojos": ["kiln_court"]}, "The north gate is barred while the storm trial stands unanswered."),
    ("road_7_8:east", "town_8:west", {}, ""),
    ("town_8:south", "road_8_9:west", {}, ""),
    ("road_8_9:east", "town_9:north", {}, ""),
    ("town_9:west", "road_9_10:east", {}, ""),
    ("road_9_10:west", "town_10:east", {}, ""),
]


def build_hunto():
    areas = []
    for tid, order, name, tbd, theme, lv, mp, mood in TOWNS:
        areas.append({"id": tid, "kind": "town", "town": tid, "order": order, "name": name, "name_tbd": tbd,
                      "theme": theme, "music_mood": mood, "music_theme": MUSIC_THEMES[tid], "level": lv, "map": mp})
    for rid, a, b, name, theme, lv, mp in ROADS:
        areas.append({"id": rid, "kind": "road", "name": name, "name_tbd": True, "theme": theme, "music_theme": "road",
                      "joins": [a, b], "level": lv, "map": mp})
    links = []
    for a, b, req, txt in LINKS:
        ln = {"a": a, "b": b, "mode": "walk"}
        if req:
            ln["requires"] = req
            ln["locked_text"] = txt
        links.append(ln)
    return {
        "_doc": "v0.6 Hunto region graph (PLAN 3.2 + section 8). Links join two exits both ways. requires.flags_any: any one flag opens "
                "(test override flag env_open_all). requires.dojos: ids from data/regions.json. map is 0-100 on the travel map. "
                "music_mood is a note for the music lane; music_theme is the key the game passes: Music.play_for_area(area_id, "
                "music_theme) (data/audio/music.json themes). levels 'progression': wild and pack levels follow "
                "Progression.area_level_of(town) (a road uses the lower town it joins) and each area's level numbers only say "
                "weaker / even / stronger inside its band; 'data' uses the numbers as written.",
        "region": "hunto", "tile": 32,
        "start": {"area": "suiren", "entry": "docks"},
        "levels": "progression",
        "camera": {"zoom": 0.75, "combat_zoom": 0.7, "vista_zoom": 0.5, "fly_zoom": 0.6,
                   "_note": "field zoom is data; the live action combat and lighting farms tune these. Sprites keep their size."},
        "areas": areas,
        "links": links,
        "routes": [
            {"id": "crane_line", "mode": "fly", "mount": "kazetsuru", "stops": ["suiren", "kirimori", "hanyao", "town_10"],
             "_note": "flying is open in this build (flag env_fly_open, default true)"},
            {"id": "lantern_river", "mode": "swim", "mount": "whalesy", "stops": ["town_10", "town_6", "suiren"],
             "requires": {"dojos": ["mist_temple"]}, "_note": "the Lantern River runs from Tomoshibi through Nagawa to the Suiren bay"},
        ],
    }


# ====================================================================== write

def dump(rel, data):
    path = os.path.join(W.ROOT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(compact_json(data))
        f.write("\n")


def compact_json(o, ind=0):
    """JSON with one line per small object/array so diffs stay readable."""
    flat = json.dumps(o, ensure_ascii=False)
    if len(flat) <= 110 or not isinstance(o, (dict, list)):
        return flat
    pad = "  " * (ind + 1)
    if isinstance(o, dict):
        items = ["%s%s: %s" % (pad, json.dumps(k), compact_json(v, ind + 1)) for k, v in o.items()]
        return "{\n" + ",\n".join(items) + "\n" + "  " * ind + "}"
    items = [pad + compact_json(v, ind + 1) for v in o]
    return "[\n" + ",\n".join(items) + "\n" + "  " * ind + "]"


def main():
    import design_areas as D
    dump("data/world/prop_kit.json", build_kit())
    dump("data/world/palettes.json", build_palettes([(r[0], r[1], r[2]) for r in ROADS]))
    dump("data/world/hunto.json", build_hunto())
    for aid, data in D.build_all(TOWNS, ROADS).items():
        dump("data/world/areas/%s.json" % aid, data)
    print("gen_world: wrote kit, palettes, hunto and areas")


if __name__ == "__main__":
    main()
