# v0.6 environment farm: DESIGN lane (world as data)

Dec 5, 2026. The 10 Hunto towns, 9 roads, harvest sites, mount routes, prop kit and palettes, all as data in the PLAN section 3 schema (with the section 8 amendments). No `.gd`, `.tscn`, `project.godot`, tests or `data/regions.json` were touched.

## Files
- `data/world/hunto.json`: region graph. 10 towns in `regions.json` order + 9 roads, 18 walk links, camera block (`zoom` 0.75, `combat_zoom` 0.7, `vista_zoom` 0.5, `fly_zoom` 0.6), routes `crane_line` (fly: suiren, kirimori, hanyao, town_10) and `lantern_river` (swim: town_10, town_6, suiren; needs `mist_temple`), travel-map positions.
  - Suiren `north_gate` to `road_1_2:west` opens on `requires.flags_any: ["act1_hollows_met", "act1_scene2_open"]` (DEV adds the `env_open_all` override).
  - `kirimori:east` needs dojo `mist_temple`; `hanyao:north` needs `kiln_court` (the far exits of dojo towns). Locked texts included.
- `data/world/areas/<id>.json`, 19 files. `suiren.json` is an overlay on `scenes/world/suiren_docks.tscn` (size 60 x 36, matches the scene; PlayerSpawn untouched; adds the north road exit, harvest nodes for both Suiren sites, the launch deck at the existing `LAUNCH_CELL` (26, 10), a bay dock, 2 vistas, 2 arenas, 5 extra wilds). Other towns are 160-180 x 100-110 cells, roads 200-230 x 60-66.
- `data/world/prop_kit.json`: 14 Suiren atlas props + 3 atlas deco (lilies, reeds) + 86 code-drawn stand-ins, 20 of them `class: colossal` (pagoda, granary, waterwheel, cedars, banyan, headframe, kiln stack, monolith, spire, waterfall, stone warden, bridge tower, heron tower, quarry crane, skyship mast, city gate, rootbound gate, aqueduct, giant paifang).
- `data/world/palettes.json`: 10 town palettes (each town owns one hue: Suiren violet, Ashibe straw gold, Kirimori frost mint, Sugimine sunset orange, Kanaoka slate indigo with amber lamps, Nagawa river blue, Hanyao vermilion with storm sky, Ishikiri chalk mauve, Sagihara sage, Tomoshibi jade) + 9 road palettes blended from the two towns each road joins. Suiren's tint equals the scene's DuskTint.
- `data/harvest.json` (additive only): 7 goods (`paddy_rice`, `cedar_resin`, `silver_ore`, `river_pearl`, `white_stone`, `marsh_lily`, `banyan_fig`) and 7 sites (`ashibe_paddies`, `sugimine_cedars`, `kanaoka_mine`, `nagawa_fishing`, `ishikiri_quarry`, `sagihara_marsh`, `tomoshibi_grove`). Every town has a site; every one of the 14 sites has exactly one `harvest_node` in its own town. No existing id or number changed; `test_core.gd` still prints `failures: 0`.
- `tools/world/`: `worldlib.py` (rasteriser, Suiren scene reader, flood fill), `validate_world.py` (PLAN section 5 checks), `preview.py` (PNG previews, `--reach` overlays blocked and unreachable cells), `gen_world.py` + `area_lib.py` + `design_areas.py` + `design_more.py` (the generator that writes all world JSON; re-running overwrites hand edits), `spec.py` (writes WORLD-SPEC.md).
- Project files: `farm/environment/WORLD-SPEC.md` (one section per area, area ids and a music theme per town for the integrator), `farm/environment/maps/<id>.png` (19 previews).

Commands:
```
python3 tools/world/gen_world.py          # regenerate data/world/*
python3 tools/world/validate_world.py -v  # must end "0 errors"
python3 tools/world/preview.py [ids] [--out DIR] [--reach]
python3 tools/world/spec.py
```

## What every town has (section 8 detail rules)
Districts (named in `_districts`), at least one cliff band with stairs (Kirimori has four terraces, Kanaoka three cliff rings, Ishikiri three quarry steps, Hanyao a moat and city wall), void or water edges that show the backdrop, dense edge scatter (groves count as one prop), 1-9 colossal landmarks, 2 arenas (16 x 10 or larger, open, no solid props or scatter inside), 2 vistas, 2-3 packs and 8-11 wilds in its level band (3-22, real species ids by habitat; stage 3 forms only at the top of a band), signs, story points (`spawn`, `arrival`, `hollow_beat` and named NPC spots from the story farm's act1 draft). Dojo doors only in Kirimori (`mist_temple`), Hanyao (`kiln_court`) and Tomoshibi (`lantern_river`), with `encounter` empty so the door calls `Game.enter_dojo(dojo_id)`; Suiren keeps its `DojoGate`. Roads have 2 arenas (20 x 12 or larger), 2 vistas, 1-8 colossal props.

Validator result: `validate_world: 19 areas, 0 errors, 0 warnings`. Largest area 230 x 60; most props 665 incl. scatter (road_4_5); most lights 20 (Hanyao).

## Schema additions (all optional; unknown keys are ignored)
- Area: `arenas: [{id, rect, _note}]` (from the lead), `camera_zoom` (Kirimori 0.72), `weather` (`clear`, `mist`, `storm`, `smoke`, `snow`: a hint for the lighting farm), `_districts` (notes), `_note` on overlay entries.
- `hunto.json`: `camera.vista_zoom`, `camera.fly_zoom`; per area `music_mood` (towns), `theme` and `joins` (roads); `requires.flags_any` (from the lead); `requires` on routes. `requires` may omit `flags` and `dojos`.
- Palettes: `hue` (degrees), `water` [base, deep, light] as a tint hint for the atlas water, `blend` on road palettes, extra slots `stone`, `wood`, `cloth`, `metal`.
- Prop kit: `z: -1` (draw under actors: bridges, decks, lilies, stairs), `group` (a note for the art team), `_note`. Stand-in `colors` are [main, shade, accent].
- Fill `~` is used for Sagihara (the whole map starts as water; islands are ellipses).

## Assumptions DEV should match (or tell me)
- Rasterisation (`tools/world/worldlib.py`): rect covers x..x+w-1; ellipse paints a cell when its centre is inside; a line paints a cell when its centre is within w/2 of a segment. Every route that must stay walkable is drawn with rects, so small edge differences in lines and ellipses never cut a path.
- Scatter: `on` is a string of terrain codes; items land only on those cells inside `rect`; `gap` is the minimum distance in cells. The validator treats every candidate cell of a solid scatter rect as blocked, so no exit, point, node, door, arena or route depends on where the engine drops a tree. Scatter never uses lit kits.
- Prop `at` is the ground contact (bottom centre) in cells; feet as in the kit. Doors, nodes and launch decks are interact points and are reachable from a neighbouring cell; node kits (`harvest_marker`, `fish_weir`, `mine_mouth`) are drawn at the node.
- Exits sit on the map edge; Suiren's `north_gate` rect is y 0-3 so it reaches past the scene's top Bounds wall (40 px).

## Requests for DEV / the lead
- `requires.dojos` on Kirimori east and Hanyao north: until the dojo farm builds `mist_temple` and `kiln_court`, those exits are closed. Suggest the loader counts a dojo whose `regions.json` status is not `built` as passed (or the lead drops the dojo gates for this build), so towns 4-10 are not dead ends in v0.6.
- The Suiren overlay `launch` is the existing `LAUNCH_CELL`: reuse the existing deck rather than drawing a second one.

## Still rough
- All landmarks and most props are stand-ins; the look depends on DEV's stand-in drawing and the palettes. Art swaps by `src` in the kit.
- Preview scatter uses Python's RNG, so tree positions in the game will differ (routes do not depend on them).
- Suiren stays 60 x 36 (scene-backed), so its two arenas are small (14 x 5 meadow, 48 x 6 dock street).
- Sagihara and Heron Fen Road read emptier than the others (open water by design); Kanaoka and Ishikiri use few explicit houses for their size.
- Names are the story farm's working names (`name_tbd`), roads are mine (also `name_tbd`).

## Pass 2: LOOK (Dec 5, 2026)
Goal: towns and roads that read massive, dense and painted (lit 3/4 diorama pixel world) instead of flat and empty.
Files: `scripts/world/{terrain_tiles,ground_detail,prop_factory,backdrop}.gd` (drawing only; the light code in
`prop_factory.gd` / `area_builder.gd` is untouched), `data/world/{palettes,prop_kit}.json`, `data/world/areas/*.json`
(dressing props only), `tools/world/*`. Shots: `farm/environment/shots-v2/` (01-14 match the pass 1 numbering,
15-20 are extra zoom 0.5 views, `contact.png`).

- **Ground** (`terrain_tiles.gd`, `ground_detail.gd`): every terrain has texture: grass blades with lit tips and cool
  roots, worn dirt with pebbles, ruts, puddles and footprints, flagstones of mixed widths each with its own warm or
  cool cast, tilled rows with crop tufts, slabbed rock with lichen. Shade bands lean cool (blue-violet) and lit
  bands lean warm (gold) via `TerrainTiles.warm/cool`, so a field carries three hues, not one. Grass grows over path
  edges with a lit lip and a contact shadow. Big plazas get paving: kerb bands every 7 x 5 cells, warm/cool panels
  between them, inlaid medallions in the town accent where the square is deepest, drain grates, petals.
- **Palettes** (`tools/world/palette_v2.py`, deterministic): pastel, lighter terrain per town. Grass leans to the
  town hue (straw in Ashibe, mint in Kirimori, olive in Hanyao); warm towns get stone in their own hue (ochre
  Hanyao, chalk mauve Ishikiri); cool towns (Kirimori, Kanaoka, Nagawa, Tomoshibi) get warm stone so their hue lives
  in roofs, water and leaves. Roads blend their two towns. Roof slots eased to pastel. Suiren and all `tint` values
  are unchanged.
- **Props** (`prop_factory.gd`): new painters with 3/4 volume, lit top-left. Houses: hip roofs with tile columns and
  courses, a lit left hip and shaded right hip, swept eaves, scalloped tile ends, ridge curls and a gold finial;
  facades with posts, beams, shoji in plaster margins (some shuttered or blank), wainscot, a noren door with warm
  floor light, a pot plant, a hanging lantern, a stone footing and step; two-storey houses get a skirt roof and
  balcony; `stilts: true` houses stand on braced posts. Pagodas use the same roofs per tier. Trees: layered crowns
  (cool under-mass, mid leaves, warm lit clumps, leaf flecks), tapered trunks with root flare; kinds `broad`,
  `conifer`, `snow`, `willow`, `dead`, `banyan`; `grove` (4-9 overlapping trees, back row cooler), `bamboo`.
  Faceted rocks and spires, waterfall, dragon kiln, reeds (no outline), bushes, flower beds, barrels, crates,
  planters, stone lanterns (unlit), laundry lines, benches, wells, fences.
  Every stand-in with height bakes a **cast shadow** (projected silhouette, eased for tall props) plus a contact band;
  texture meta `anchor` keeps the ground point. `paint()` keeps its old contract (w + 2 by h + 3, what test_core checks);
  `paint_lit()` adds the shadow and is what the game draws. Palette slot colours are painted into the tinted part only (roof,
  leaves, cloth, stone) instead of modulating the whole sprite. `flip` on a stand-in now selects a second painted
  variant (other seed, sibling roof hue) instead of mirroring, so light and shadow stay consistent.
- **Kit** (`tools/world/kit_v2.py`): 24 kits upgraded to the new shapes, 16 dressing kits added (`crate_stack`,
  `barrels`, `planter`, `planter_tree`, `stone_lantern_deco`, `laundry_line`, `bench`, `fence_wood`, `bush`,
  `bush_flower`, `hedge`, `cattails`, `tree_round`, `tree_round_big`, `grove_round`, `stilt_hut`).
- **Density** (`tools/world/dress.py`, deterministic, idempotent: its props carry `"dress": 1` and are replaced on
  each run): street-front houses, back-lot house rows, frontage clutter, plaza features (planted trees, lantern
  pairs, benches, wells, market stalls) on deep plazas, field fences and town-edge greenery, shores (cattails, reeds,
  stilt huts in marshes), water (lilies, lotus, boats; marsh towns out on open water), quarry floors (cut stone,
  carts, crates, boulders), wild ground. It never uses lit kits, keeps exits, spawns, doors, nodes, decks, docks,
  signs, points, wilds, packs, arenas and vistas clear, keeps building bodies off streets and each other, and undoes
  any solid placement that cuts off a walkable cell (flood fill). Every area ends at 868-870 props incl. scatter
  (limit 900). `validate_world.py`: 0 errors.
- **Backdrop** (`backdrop.gd`): 3 px art pixels; dithered sky bands, a low sun with stepped halos, banded pixel
  clouds lit warm on top, a snow-capped far range with lit and shaded faces, tree-crowned nearer ridges, one far
  pagoda with lit windows, mist bands.
- **Tools**: `kit_sheet.gd` (all stand-ins on one sheet), `backdrop_sheet.gd` (one area's backdrop alone),
  `look_shots.gd` (`name:area:x,y:zoom[:nohud]`, sets the combat camera's `override_zoom`).

### Findings for other farms (not changed here)
- **Monochrome is mostly the ambient.** `Lighting.attach(self, &"dusk")` in `world.gd` replaces the palette `tint` (the
  DuskTint colour becomes `_legacy_ambient`, only shown when lighting is off), so every town renders under the same
  `#8078bd` violet. Per-area mood or ambient from the palette `tint` / area `time` would give each town its own light.
- `ENV_ZOOM` in `shots.gd` sets `area_rt.base_zoom`, which the combat camera no longer reads; use
  `combat_cam.override_zoom` (as `look_shots.gd` does). Vista pull-backs did not look wider than the field in my shots.
- Prop shadows fall slightly right and down (`PropFactory.CAST`), matching the top-left lighting of the Suiren atlas;
  `lighting.json` dusk `shadow.dir` is `[-0.5, 0.3]` (left). One of the two should move so actors and props agree.

### Still weak
- Stand-ins are at 2 world units per art pixel; Suiren's atlas is 1:1. Detail is coarser than Suiren, but it holds up
  at zoom 0.5. Real art still swaps in through `src`.
- Plaza centres near spawns stay open because story points reserve them. Sagihara is still mostly open water (by
  design). The backdrop shows only where the map has void, in a strip near the top of the screen.
- Painting all ~100 stand-ins takes about 1 s on desktop (cached per kit and palette, about 30-60 per area); check
  load time on phones.
