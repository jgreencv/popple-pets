"""Hand-designed layouts for the 19 Hunto areas (10 towns, 9 roads). Called by gen_world.py.

Conventions
- Walkable routes are rects ('d' dirt, 's' stone, 'b' boardwalk, 'f' field banks); scatter only lands on 'g'
  (or '~' for non-solid reeds and lilies), so a route never depends on where the engine drops a tree.
- Every town: districts, at least one cliff band with stairs (elevation), void or water edges that show the
  backdrop, dense edge scatter, 1-2 colossal landmarks, arenas (wide open fields) at the edges.
- Exits sit on the map edge, spawn 3-4 cells inside.
"""
from __future__ import annotations

from area_lib import Area

# backdrop presets ---------------------------------------------------------------------------
def bd(*ridges, clouds=0.2, image=None):
    out = [{"kind": "sky"}, {"kind": "clouds", "parallax": 0.03, "drift": clouds}]
    for seed, height, haze, par in ridges:
        out.append({"kind": "ridge", "seed": seed, "height": height, "haze": haze, "parallax": par})
    if image:
        out.append({"kind": "image", "file": image, "parallax": 0.1})
    return out


LIT = {"lantern_post", "stone_lantern", "red_lantern", "lantern_tall", "lantern_float", "boat"}


# =============================================================================== SUIREN (overlay)
def suiren():
    return {
        "id": "suiren", "size": [60, 36], "palette": "suiren", "time": "dusk",
        "scene": "res://scenes/world/suiren_docks.tscn",
        "_note": "Overlay only: the hand-built scene stays (PlayerSpawn, DojoGate, Lantern Keeper untouched). "
                 "Adds the north road exit, harvest nodes, launch deck, dock, vistas, arenas, extra wilds.",
        "exits": [{"id": "north_gate", "rect": [43, 0, 5, 3], "spawn": [45.5, 5.5], "face": "s", "kit": "road_gate"}],
        "points": {"docks": [8, 10.5], "spawn": [8, 10.5], "hollow_beat": [45.5, 6.5], "north_gate": [45.5, 4.5],
                   "dojo_steps": [15, 28.5], "pier_end": [50.5, 17.5]},
        "doors": [],
        "harvest_nodes": [
            {"site": "suiren_weirs", "at": [51, 17.5], "kit": "fish_weir"},
            {"site": "suiren_reeds", "at": [39.5, 29.5], "kit": "harvest_marker"},
        ],
        "launch": [{"at": [26.5, 10.5], "_note": "same cell as world.gd LAUNCH_CELL (26, 10); reuse the existing deck"}],
        "docks": [{"at": [20.5, 12.5]}],
        "wilds": [
            {"species": "koiloo", "at": [46, 33], "level": 4},
            {"species": "mossbit", "at": [10, 30], "level": 3},
            {"species": "glimby", "at": [56, 27], "level": 5},
            {"species": "foxkit", "at": [30, 29], "level": 4},
            {"species": "eddywhisk", "at": [44, 21], "level": 5},
        ],
        "packs": [],
        "vistas": [
            {"id": "pier_end", "rect": [50, 16, 2, 3], "zoom": 0.5, "name": "SUIREN BAY",
             "line": "Lanterns doubled in the water, and the river mouth opening to the south."},
            {"id": "north_rise", "rect": [43, 3, 5, 1], "zoom": 0.5, "name": "THE ROAD NORTH",
             "line": "Past the last roofs the causeway runs into the reeds."},
        ],
        "signs": [{"at": [42.5, 5.5], "text": "NORTH ROAD"}],
        "arenas": [{"id": "south_meadow", "rect": [34, 31, 14, 5], "_note": "the scene is small: this is the widest open patch"},
                   {"id": "dock_street", "rect": [0, 19, 48, 6], "_note": "boardwalk and stone street south of the bay; open, few props"}],
    }


# =============================================================================== TOWN 2 ASHIBE
def town_2(lv):
    a = Area("town_2", 170, 100, backdrop=bd((12, 0.55, 3, 0.05), (4, 0.36, 2, 0.1), clouds=0.15), weather="clear")
    # ---- edges: mountain cliffs to the north with sky above, marsh water and sky to the south, the mere to the east
    a.jag("n", 8, 3, "c", seed=21)
    a.jag("n", 2, 2, "x", seed=22)
    a.jag("s", 8, 4, "~", seed=23)
    a.jag("s", 2, 2, "x", seed=24)
    a.ell(170, 60, 26, 34, "~")
    a.jag("e", 2, 3, "x", seed=25)
    # ---- the irrigation stream from the north cliffs (drawn before the paddies so they swallow its foot)
    a.line([(138, 6), (138, 22), (134, 36), (130, 52), (126, 63)], 3, "~")
    # ---- Granary Rise: a terrace behind a cliff band, stairs at x 98-101
    a.band(84, 150, 34, 3, "c", gaps=[(98, 4)], wobble=1, seed=31)
    # ---- west paddies (north of the causeway) and the Mirror Paddies (south-east)
    a.rect(8, 38, 42, 16, "f")
    for i in range(4):
        for j in range(2):
            a.rect(10 + i * 10, 40 + j * 7, 8, 5, "~")
    a.rect(70, 62, 72, 26, "f")
    for i in range(6):
        for j in range(3):
            a.rect(72 + i * 11, 64 + j * 8, 9, 6, "~")
    # ---- Stilt Row: a channel with a boardwalk spine and piers
    a.ell(80, 46, 24, 7, "~")
    a.rect(58, 46, 46, 2, "b")
    for x in range(62, 100, 8):
        a.rect(x, 41, 2, 5, "v")
        a.rect(x + 4, 48, 2, 3, "v")
    # ---- the causeway (main street) and the Lantern Ring plaza
    a.path([(0, 60), (141, 60)], 3, "d")
    a.ell(50, 60, 10, 6, "s")
    # bridge where the causeway crosses the stream
    a.rect(124, 59, 5, 3, "=")
    # ---- roads: north road up through the cliffs, stairs where it climbs
    a.path([(50, 55), (50, 30), (34, 30), (34, 0)], 3, "d")
    a.rect(33, 2, 3, 10, "s")
    a.path([(50, 46), (58, 46)], 2, "d")
    a.path([(102, 46), (100, 46), (100, 36)], 3, "s")
    a.path([(100, 33), (100, 28), (108, 28)], 3, "s")
    a.ell(117, 28, 11, 4.5, "s")
    # hamlet lanes
    a.path([(6, 67), (46, 67)], 2, "s")
    a.path([(24, 61), (24, 67)], 2, "s")
    a.path([(40, 61), (40, 67)], 2, "s")
    a.path([(38, 38), (62, 38)], 2, "s")
    # reed-cutters' quarter (north-west) and the bamboo garden pond (north middle)
    a.path([(8, 24), (33, 24)], 2, "s")
    a.path([(8, 32), (33, 32)], 2, "s")
    a.path([(14, 24), (14, 32)], 2, "s")
    a.ell(68, 22, 8, 4.5, "~")
    a.path([(50, 30), (56, 30), (56, 15), (80, 15), (80, 28)], 2, "s")
    a.rect(67, 21, 3, 3, "=")
    a.path([(56, 22), (80, 22)], 2, "s")
    # reed shallows boardwalk out into the mere
    a.path([(141, 60), (150, 60), (150, 48), (158, 48)], 2, "b")
    a.district("West Gate Causeway", [0, 54, 46, 16], "entry, market stalls along the causeway, reed-cutters' hamlet")
    a.district("Lantern Ring", [40, 54, 20, 12], "hub plaza under the Old Reed Gate")
    a.district("Stilt Row", [56, 38, 48, 14], "stilt houses over a channel, boardwalk spine")
    a.district("Granary Rise", [84, 10, 66, 24], "terrace above a cliff band: the Sky Granary and the great waterwheel")
    a.district("Mirror Paddies", [70, 62, 72, 26], "water squares that hold the sky, field banks to walk")
    a.district("Reed Shallows", [140, 36, 30, 40], "the mere, a boardwalk to the fishers' hut")

    # ---- props
    a.prop("paifang_colossal", 50, 54.5, "old_reed_gate")
    a.row(["house_small", "house_teal", "house_mid", "house_small"], 10, 30, 24.0, 6)
    a.row(["house_mid", "drying_rack", "house_small", "house_red"], 18, 31, 32.0, 4.5)
    a.prop("teahouse", 68, 15.0, "pond_teahouse")
    a.prop("bridge_moon", 68.5, 23.6)
    a.prop("shrine_small", 76, 28.0)
    a.prop("stone_lantern", 60, 21.8)
    a.row(["tree_cherry", "maple", "tree_cherry"], 58, 78, 27.8, 5, jitter=0.8)
    a.prop("granary_colossal", 117, 25.0, "sky_granary")
    a.prop("waterwheel_colossal", 138.5, 38.5, "great_wheel")
    for x, k in ((44, "lantern_post"), (56, "lantern_post"), (41, "lantern_post"), (59, "lantern_post")):
        a.prop(k, x, 56.5 if x in (44, 56) else 64.5)
    for x in (10, 30, 64, 84, 104):
        a.prop("lantern_post", x, 58.6)
    a.row(["stall_market", "stall_food"], 12, 38, 58.6, 5)
    a.prop("red_lantern", 20, 58.0)
    a.prop("red_lantern", 34, 58.0)
    for x, k in ((8, "house_teal"), (14, "house_small"), (19.5, "house_red"), (29.5, "house_mid"), (35, "house_small"), (44.5, "house_teal")):
        a.prop(k, x, 66.0)
    for x, k in ((40, "house_mid"), (45.5, "house_small"), (55, "house_red"), (60.5, "house_small")):
        a.prop(k, x, 38.0)
    a.row(["longhouse", "house_wide"], 41, 48, 29.0, 7.5)
    for x in range(62, 100, 8):
        a.prop("house_stilt", x + 1, 44.9, flip=(x // 8) % 2 == 1)
    for x in (66, 82, 98):
        a.prop("red_lantern", x + 4, 48.0)
    a.row(["tree_willow"], 72, 140, 58.4, 8, jitter=1.2)
    a.row(["longhouse", "drying_rack", "longhouse"], 92, 108, 22.0, 8)
    a.row(["drying_rack", "hay_cart", "drying_rack"], 122, 132, 22.0, 5)
    a.prop("stone_lantern", 108, 31.6)
    a.prop("stone_lantern", 126, 31.6)
    a.prop("house_stilt", 154, 47.9, "fishers_hut")
    a.prop("lantern_tall", 158, 47.6)
    a.row(["sampan"], 146, 160, 54, 7)
    a.prop("well", 28, 70.5)
    a.row(["fence", "fence", "fence", "fence_end"], 70, 76, 61.95, 2, flip_alt=False)
    a.prop("cliff_face", 29.5, 11.5)
    a.prop("cliff_face", 39.5, 11.5)
    a.prop("sign_post", 6, 57.6)
    a.prop("sign_post", 37, 13)
    a.row(["hay_cart", "crate", "barrel_stack"], 62, 70, 58.6, 4)

    # ---- scatter: dense edges, reeds on water, lilies in the paddies
    a.scatter(["grove_bamboo", "bamboo_clump", "grove_willow"], 0, 6, 84, 9, 36, gap=2)
    a.scatter(["grove_cedar", "grove_maple", "cedar"], 84, 6, 70, 8, 26, gap=2)
    a.scatter(["grove_willow", "willow_big", "tree_willow"], 0, 14, 7, 9, 4, gap=2)
    a.scatter(["grove_willow", "willow_big", "tree_willow"], 0, 34, 7, 24, 9, gap=2)
    a.scatter(["tree_cherry", "bamboo_clump", "flowers"], 8, 26, 26, 5, 8, gap=3)
    a.scatter(["grove_willow", "willow_big"], 0, 70, 5, 20, 6, gap=2)
    a.scatter(["willow_big", "grove_willow", "tree_cherry"], 31, 70, 38, 18, 16, gap=3)
    a.scatter(["grove_bamboo", "bamboo_clump", "tree_cherry"], 82, 14, 4, 18, 5, gap=2)
    a.scatter(["grove_maple", "cedar", "rock_big"], 142, 12, 26, 20, 10, gap=3)
    a.scatter(["reeds_tall", "thicket_reed"], 140, 26, 30, 70, 46, on="~", gap=1)
    a.scatter(["reeds_tall", "thicket_reed", "lily_lotus"], 0, 86, 170, 14, 46, on="~", gap=1)
    a.scatter(["lily_pad", "lily_lotus"], 70, 62, 72, 26, 44, on="~", gap=1)
    a.scatter(["lily_pad", "reeds"], 8, 38, 42, 16, 14, on="~", gap=1)
    a.scatter(["grass_tall", "flowers"], 70, 62, 72, 26, 30, on="f", gap=2)
    a.scatter(["grass_tall", "flowers"], 104, 38, 22, 12, 0)

    # ---- exits, points
    a.exit("west", [0, 59, 3, 3], [6.5, 60.5], "e")
    a.exit("north", [33, 0, 3, 3], [34.5, 7.5], "s")
    a.point("spawn", 50, 61.5)
    a.point("arrival", 9, 60.5)
    a.point("market", 24, 60.5)
    a.point("hollow_beat", 68, 60.5)
    a.point("granary", 110, 29)
    a.point("reed_farmer", 30, 60.5)
    a.node("ashibe_paddies", 92.5, 71, "harvest_marker")
    # ---- wilds by level band
    a.wild("mudlet", 81.5, 75, lv[0])
    a.wild("mudlet", 114.5, 79, lv[0] + 1)
    a.wild("froggle", 103.5, 63, lv[0])
    a.wild("tufflet", 110, 42, lv[0] + 1)
    a.wild("tufflet", 120, 47, lv[1])
    a.wild("glimby", 70, 60.5, lv[0] + 1)
    a.wild("glimby", 132, 60.5, lv[1])
    a.wild("dabbit", 121, 55, lv[0] + 1)
    a.wild("mossbit", 20, 69.5, lv[0])
    a.wild("clayhorn", 136.5, 84, lv[1])
    a.wild("dipdot", 66, 47, lv[0] + 1)
    a.pack(115, 44, 4.5, ["tufflet", "mudlet"], lv[0] + 1)
    a.pack(18, 79, 4.5, ["glimby", "dabbit"], lv[0] + 1)
    a.pack(104, 71, 3.5, ["mudlet", "froggle"], lv[0])
    a.vista("granary_ledge", [104, 30, 10, 2], "THE MIRROR PADDIES", "Every square of water holds a piece of the sky.")
    a.vista("mere_end", [156, 48, 3, 2], "ASHIBE MERE", "Reeds taller than you, all the way to where the water meets the clouds.")
    a.sign(6, 58.6, "ASHIBE")
    a.sign(37, 13.5, "NORTH: MISTFOOT CLIMB")
    a.sign(52, 63.5, "LANTERN RING")
    a.arena("causeway_flats", [6, 73, 24, 12], "south-west flats between the hamlet and the marsh")
    a.arena("reed_meadow", [104, 38, 22, 12], "meadow under Granary Rise, east of Stilt Row")
    return a.to_json()


# =============================================================================== ROAD 1-2
def road_1_2(lv):
    a = Area("road_1_2", 210, 60, backdrop=bd((9, 0.42, 3, 0.05), (2, 0.28, 1, 0.1)))
    a.jag("n", 2, 2, "x", seed=41)
    a.jag("s", 13, 3, "~", seed=42)
    a.jag("s", 2, 2, "x", seed=43)
    # canal running beside the causeway into the marsh
    a.line([(18, 40), (146, 40), (152, 47)], 3, "~")
    # a creek from the woods crossing the road
    a.line([(115, 2), (115, 20), (118, 30), (118, 40)], 3, "~")
    # a low knoll with a cliff skirt: the lookout
    a.band(56, 92, 16, 2, "c", gaps=[(70, 4)], wobble=1, seed=44)
    # the causeway
    a.path([(0, 30), (40, 30), (40, 24), (90, 24), (90, 33), (140, 33), (140, 27), (209, 27)], 3, "d")
    a.rect(114, 31, 7, 5, "=")
    a.path([(72, 24), (72, 12), (80, 12)], 2, "s")
    a.path([(180, 27), (180, 50)], 2, "b")
    # props
    a.prop("statue_colossal", 124, 21.5, "stone_warden")
    a.prop("paifang_colossal", 40, 30.5, "willow_gate")
    a.prop("bridge_long", 117.5, 35.2)
    for x in (12, 36, 64, 96, 132, 160, 190):
        a.prop("lantern_post", x, 22.6 if x < 90 else (31.6 if x < 140 else 25.6))
    a.row(["tree_willow", "willow_big"], 4, 36, 28.4, 6, jitter=1)
    a.row(["willow_big", "tree_willow"], 92, 136, 31.4, 7, jitter=1)
    a.row(["tree_willow", "willow_big"], 144, 206, 25.4, 7, jitter=1)
    a.prop("shrine_small", 80, 11.0, "wayside_shrine")
    a.prop("stone_lantern", 77, 12.8)
    a.prop("stone_lantern", 83, 12.8)
    a.prop("house_stilt", 184, 46.0, "eel_hut")
    a.prop("red_lantern", 182, 47.6)
    a.prop("hay_cart", 100, 31.6)
    a.row(["fence", "fence", "fence", "fence_end"], 44, 52, 22.4, 2, flip_alt=False)
    a.row(["sampan"], 30, 130, 41.5, 33)
    a.prop("sign_post", 7, 28.6)
    a.prop("sign_post", 202, 25.6)
    # scatter
    a.scatter(["grove_willow", "willow_big", "tree_willow", "grove_bamboo"], 0, 2, 56, 13, 26, gap=2)
    a.scatter(["grove_willow", "willow_big", "tree_willow", "grove_bamboo"], 92, 2, 118, 13, 56, gap=2)
    a.scatter(["grove_willow", "willow_big", "tree_cherry"], 56, 2, 36, 7, 10, gap=2)
    a.scatter(["willow_big", "tree_cherry", "bamboo_clump"], 0, 15, 50, 6, 10, gap=3)
    a.scatter(["willow_big", "tree_willow", "boulder_moss"], 94, 15, 18, 7, 6, gap=3)
    a.scatter(["willow_big", "tree_cherry"], 124, 36, 20, 6, 0)
    a.scatter(["reeds_tall", "thicket_reed"], 0, 41, 210, 19, 70, on="~", gap=1)
    a.scatter(["reeds_tall", "grass_tall", "flowers"], 0, 36, 210, 10, 40, on="g", gap=2)
    a.scatter(["grass_tall", "flowers"], 0, 15, 210, 10, 30, on="g", gap=2)
    a.scatter(["lily_pad", "lily_lotus"], 18, 38, 130, 4, 20, on="~", gap=2)
    # exits
    a.exit("west", [0, 29, 3, 3], [5.5, 30.5], "e")
    a.exit("east", [207, 26, 3, 3], [203.5, 27.5], "w")
    a.point("spawn", 100, 33.5)
    a.point("midpoint", 100, 33.5)
    a.point("shrine", 80, 13)
    a.wild("mudlet", 60, 33, lv[0])
    a.wild("glimby", 30, 34, lv[0])
    a.wild("tufflet", 160, 34, lv[0] + 1)
    a.wild("nukko", 100, 20, lv[0] + 1)
    a.wild("dabbit", 112, 26, lv[0] + 1)
    a.wild("froggle", 150, 38, lv[0])
    a.wild("ripplet", 128, 36, lv[1])
    a.wild("glimby", 195, 32, lv[1])
    a.pack(60, 32, 5, ["mudlet", "glimby"], lv[0] + 1)
    a.pack(162, 36, 5, ["tufflet", "dabbit", "nukko"], lv[1])
    a.vista("knoll", [72, 12, 9, 2], "REEDMARSH", "The causeway threads the marsh like a dropped ribbon.")
    a.vista("eel_pier", [179, 48, 3, 3], "THE LOW MARSH", "Herons stand in the shallows, still as posts.")
    a.sign(7, 29.6, "NORTH: ASHIBE")
    a.sign(202, 26.6, "SOUTH: SUIREN")
    a.arena("willow_flats", [46, 26, 30, 12], "open flats south of the causeway bend")
    a.arena("heron_flats", [150, 30, 26, 13], "wide meadow before the marsh")
    return a.to_json()


# =============================================================================== registry
def build_all(towns, roads):
    lv = {t[0]: t[5] for t in towns}
    lv.update({r[0]: r[5] for r in roads})
    out = {"suiren": suiren()}
    for fn in (town_2, road_1_2):
        out[fn.__name__] = fn(lv[fn.__name__])
    import design_more as M
    for aid, fn in M.FUNCS.items():
        out[aid] = fn(lv[aid])
    return out
