# v0.6 environment (DEV): areas from data, travel, harvest nodes, wide camera

Engine side of the environment farm (plan: `farm/environment/PLAN.md`, sections 1-5 and the section 8 amendments).
DESIGN owns `data/world/` and `data/harvest.json`; this lane never edits them. Everything here runs on the DEV
fixture (`tests/fixtures/world/`) and on the real Hunto data as soon as `data/world/hunto.json` exists.

## What it does

- **One world runtime, many areas.** `scenes/world/area.tscn` (`scripts/world/area_world.gd`, a subclass of
  `world.gd`) builds the same node tree Suiren has (`Water`, `Ground`, `ShoreAndDeco`, `Actors/Props`,
  `PlayerSpawn`, `WildSpawns`, `Bounds`, meta `map_size`) in `_enter_tree` from `data/world/areas/<Game.area>.json`,
  so the hero, companions, mounts, HUD, touch, menus and contracts run unchanged. Suiren stays the hand-built scene;
  its JSON only adds overlays (exits, harvest nodes, deck, dock, signs, vistas).
- **Pure core** (no nodes, tested headless): `scripts/core/area_layout.gd` (layout ops -> cell grid, terrain kinds,
  walk/swim flood fill, the legacy Suiren grid) and `scripts/core/world_db.gd` (load a world folder, graph, travel
  targets, `requires` with `flags`, `flags_any`, `dojos` and the `env_open_all` test flag, routes, arenas, camera
  zoom, and `validate()` = the PLAN section 5 data checks).
- **Builder** (`scripts/world/area_builder.gd`): five tile layers (`Water`, `Ground`, `Fringe`, `Cliffs`,
  `ShoreAndDeco`), the palette dusk tint, the parallax `Backdrop`, props and seeded scatter in 16 x 16 cell chunks,
  one `StaticBody2D` holding every prop foot, wild markers with levels, invisible bounds, and a stub `DojoGate` far
  off the map (world.gd wires one).
- **Runtime tiles** (`scripts/world/terrain_tiles.gd`): the Suiren atlas (animated water with collision, shores,
  boardwalks) plus tiles painted at load from the town palette (16 px art drawn 2x, three tones, dither): grass,
  stone, dirt, boardwalk, field rows, rock floor, cliff top / mid / face, the void lip (land strata falling into the
  sky), a contact shadow under cliffs and grass fringes over path edges. Grass, stone and boardwalk use the hand-made
  Suiren tiles unless the palette tones them.
- **Prop kit** (`scripts/world/prop_factory.gd`): `src` atlas rect or file PNG; otherwise the `standin` is painted in
  code (box, house, tree / conifer, rock, tower / pagoda, arch / mine mouth, wall, pile, post, boat, deck, gate) with an
  outline, lit and shaded sides, warm windows and a soft contact shadow. `tint` modulates by a palette slot; `light`
  adds a light through `Lighting.add_light` (pass 2). Swapping in art is a data change.
- **Backdrop** (`scripts/world/backdrop.gd`): banded sky, drifting clouds, seeded ridges stepped into the haze, mist,
  or an image layer; screen-anchored on a CanvasLayer under the world, so void cells and map edges show sky, not walls.
- **AreaRuntime** (`scripts/world/area_runtime.gd`, attached to every world including Suiren):
  - exits both ways (polled rects, re-armed after you step out), locked text from the link or exit, swim links need
    Whalesy and fly links need you airborne; the mount (and flight) is carried through and you arrive mounted;
  - doors: `Game.enter_dojo(dojo_id)` when that method exists, else "<dojo> is sealed for now." Suiren's `tide`
    door is the existing `DojoGate` (never a second one);
  - harvest nodes: ACT opens the existing `HarvestScreen` straight on that site's crew picker (or the site's card if a
    crew is out), or toasts the unlock text while Harvest is locked;
  - launch decks (any number; the nearest is `launch_pos`) and docks: ACT opens the travel map;
  - vistas: stand still on one for a moment and the camera pulls to the vista zoom with a name card; any move, ACT or
    leaving returns;
  - signs (ACT reads), name tags over exits / doors / nodes / decks (screen space, crisp at any zoom), the prompt line;
  - story hooks: `world.area_id`, `world.area_point(name)`, `world.area_arenas()`, `Events.area_entered(area, from)`;
    `Music.play_for_area(area)` when the `Music` autoload exists; the Lantern Keeper is removed outside Suiren;
  - data-driven wide camera: `hunto.json camera.zoom` (per-area `camera_zoom` wins), `fly_zoom` (else 0.9 x zoom),
    `vista_zoom`; the area owns the zoom (it stops the hero's own 1.0 / 0.9 zoom tweens). With no world data nothing
    changes (zoom 1.0);
  - phone budget: prop chunks show only within one screen past each edge; lights are budgeted by the Lighting
    autoload since pass 2 (see below). Prop feet (physics) are never culled.
- **Travel map** (`scripts/ui/world_map.gd`): opened from a crane deck (fly route) or a river dock (swim route); every
  area at its `map` position, links, the route dashed; one button per seen stop (single tap or Enter). Flying is open in
  this build unless the flag `env_fly_closed` is set; you need Kazetsuru. Fly arrival: on Kazetsuru at that town's
  first deck. Swim arrival: on foot at the dock. A route's `requires` gates it.
- **Game** (`game_state.gd`, marked block): `Game.area` (default `suiren`), `areas_seen`, `explored_areas`,
  `travel(area, entry)`, `goto_area(area, spawn = "")` (Suiren's default spawn `docks`), `area_scene()`,
  `area_name()`, `v06_enter_area()`. `goto_scene(WORLD_SCENE)` loads the current area's scene, so battle return,
  dream wake and load land in the right area. Entries: an exit id (its `spawn`), `launch`, `dock`, a named point, or
  "" (the area's `points.spawn`; Suiren uses `PlayerSpawn`, which is never moved).
- **Saves**: three additive keys, no version bump: `area` (missing = `suiren`), `areas_seen`, `explored_areas`
  (area id -> base64). `explored` stays Suiren's, and each area keeps its own visited cells, so Suiren's exploration is
  never wiped. A save naming an area this build lacks wakes at the Suiren docks.

## Coordinates (worth knowing when writing data)

A placement point `[x, y]` is the centre of cell (x, y); halves land on cell edges (`[12, 19.5]` = bottom edge of row
19, the usual ground contact for props). Rects `[x, y, w, h]` are cell edges. Scatter avoids exits (plus a cell),
arrival spots, doors, nodes, decks, docks, signs, wilds and points (2 cells), prop feet and arenas.

## Tests

- `tests/core/test_core.gd` `_v06_env_tests`: layout ops, kinds, flood, placement maths, the legacy Suiren grid; the
  fixture world (travel both ways, requires, camera, entries, routes, arenas, validation passes, and broken copies are
  caught); AreaBuilder on a fixture road (node tree, props, chunks, lights, tiles); stand-in painting. When
  `data/world/` exists: 10 towns in `regions.json` order, the full data checks, every linked exit pairs back.
- `tests/save/test_save.gd` `_v06_env_tests`: old v6 save loads in Suiren at its pos; save in a built area and reload
  returns there; Suiren's exploration survives a round trip; unknown area wakes at the docks.
- `tests/shots/shots.gd` scenarios `env` (960x540 keys) and `env_touch` (540x960, single taps): every area at its
  spawn and at a void edge, Suiren gate locked then opened by a story flag, walk Suiren > road > town and back,
  Akarima through an exit, Whalesy through a swim exit, harvest node locked and open, sealed dojo door, vista
  pull-back, the travel map and a flight. `ENV_WORLD_DIR=/path/to/data/world/` points it at another world folder.

## Notes and open issues

- Field zoom 0.75 stays crisp at 960x540 and 1920x1080 because the art is 16 px drawn 2x (one art pixel = 3 or 6
  screen pixels); odd window sizes shimmer slightly, as before.
- Area build time on the design data: 110-230 ms per town on desktop (inside the scene fade); expect more on web.
- A newer save opened by an older build (no area support) spawns at the other area's pixel `pos` in Suiren
  (accepted in the plan).
- The web export include filter for `data/world/areas/*.json` still needs one check in a real web export.
- The travel map lists route stops only; walking stays the way between towns that are not on a route.

## Schema requests

- None blocking. The loader also reads `hunto.json camera.fly_zoom` and `camera.vista_zoom` (DESIGN already writes
  them), and exits accept their own `requires` / `locked_text` (merged over the link's).
- Smoke test of the design worktree (read-only) on Dec 5: the loader reads it; problems the checks report today:
  the eight `road_2_3` .. `road_9_10` area files are still missing; `suiren: harvest node suiren_reeds at (40, 30)`
  sits in the pond (water); `town_6: point ferrywoman (63, 76)` is not reachable on foot.

## Shared-file edits (all marked `v0.6 environment`)

- `scripts/autoload/game_state.gd`: `_v06_reset()` call in `reset_run`, the `goto_scene` scene swap, `to_dict`
  wrapped by `_v06_save_keys`, `_v06_load_keys` at the end of `from_dict`, the block at the end of the file.
- `scripts/world/world.gd`: 4 vars, `Game.v06_enter_area(area_id)` in `_ready`, the arrival toast, `AreaRuntime.attach`,
  wild level from `wild_levels`, the `_interact` fall-through, area pack zones in `_update_packs` / `spawn_pack`,
  `area_point()` and `area_arenas()`.
- `scripts/autoload/events.gd`: `signal area_entered(area_id, from_id)`.
- `scripts/ui/menus.gd` (Journey row) and `scripts/ui/contract_panel.gd` (contract check): the area name, not "Suiren".
- `tests/core/test_core.gd`, `tests/save/test_save.gd`, `tests/shots/shots.gd`: one call line plus one function each
  (shots: the `env` / `env_touch` scenario and its helpers).

## Compiler pass (Dec 5): integration with `test`, fixes, look

- **Merged** env-design and env-dev onto `test` c406297 (both sides kept in `game_state.gd`, `world.gd` and the three test files).
- **One rasteriser.** `AreaLayout` lines and ellipses now paint by cell centre exactly as `tools/world/worldlib.py`
  does (the engine used to stamp squares along a line, so diagonal rivers were about 40% wider than the validator and
  the previews showed, which cut Nagawa's three piers off from the shore). All 18 built areas are now cell-for-cell
  identical between the tool and the game. Point convention is unchanged: a whole number is a cell centre in the game.
- **Data fixes by hand** (mirrored in the generator sources; the generator is not deterministic for roads, do not
  re-run it blindly): Suiren reeds node moved off the pond; kit shapes for gates, stalls, carts, wheels, the aqueduct.
- **Dojo gates.** `WorldDB.requires_met` counts a dojo whose `data/regions.json` status is not `built` as beaten, so
  Kirimori east, Hanyao north and the Lantern River swim route are open until the dojo farm ships those dojos; the
  day a dojo becomes `built` its gate closes until it is beaten. `env_open_all` still opens everything.
- **Hooks from `test`:** `AreaRuntime.prepare(world)` (top of `world._ready`) sets the scene meta `town_id` (a town's
  id, "" on a road) and `Game.town_index` (a road uses the lower town it joins) before anything spawns; the systems
  lane's `Game.evo_visit(town_id)` then runs for towns only. `Music.play_for_area(id, theme)` gets the area's
  `music_theme` from `hunto.json` (keys of `data/audio/music.json` themes; roads `road`). Town themes in
  `music.json`: Kanaoka `kiln`, Nagawa `market`, the rest as they were.
- **Levels.** `hunto.json "levels": "progression"`: wild and pack levels come from `Progression.area_level` of the
  area's town; the numbers written in the area files only say weaker / even / stronger inside the area's band (so a
  strong pack stays strong), and a spawn with no level rolls `Progression.wild_level`. Suiren is Lv 1-2, Tomoshibi
  20-22. Set `"levels": "data"` to use the written numbers again.
- **Look.** `scripts/world/ground_detail.gd`: painted detail over the flat ground tiles per 16 x 16 cell chunk
  (broad light and shade patches, ragged edges where grounds meet, tufts, flowers in the town's accent, pebbles,
  ruts, cracks, moss), culled with the prop chunks. New stand-in painters: `gate` (torii or four-pillar paifang with
  tiled roofs), `citygate`, `wheel`, `aqueduct`, `stall`, `cart`, `stack` (these were a rock mound or a flat box).
- **Small fixes.** Exit tags and arrows update when a story flag opens a gate while you stand there; the area and
  vista card no longer covers the HUD goal line in landscape; web / desktop / mobile export presets list
  `data/world/*.json` and `data/world/areas/*.json` explicitly.
- **Shots.** New scenario `env_tour` (spawn, colossal landmark, arena and vista of every area; `ENV_AREAS=a,b`
  limits it, `ENV_ZOOM=0.5` overrides the field zoom to compare camera widths).
- **Not done / known:** Suiren's five overlay `wilds` are not spawned (the hand-built scene keeps its own markers);
  no web export was run (no export templates on this machine); `rootbound_gate`, `banyan_root_arch`, boats and the
  colossal trees' trunks are still plain stand-ins; houses have warm windows but cast no light.

## Integration pass 2 (Dec 5): Lighting, CombatCam, StoryDirector, Suiren wilds, regions

- **Lighting (no raw PointLight2D in our code).** Kit `light` entries are recorded by `AreaBuilder` (`light_specs`) and
  made by `make_lights()` once `Lighting.attach` has run, through `Lighting.add_light(chunk, kind, opts)`: the light
  sits on the prop's ground point, `z` = the kit's bulb height, energy and radius scale the kind's preset in
  `data/lighting.json` by the kit's `energy / 1.15` and `scale / 0.9` (the old circle). Kinds: an explicit
  `light.kind` wins, ids with torch / brazier / fire / kiln / mine / headframe / forge are `torch`, else `lantern`.
  Every house kit (stand-in shape `house`, ids `house*`, teahouses; not colossal) gets one `window` glow in front of
  its door (warm, softer than the preset: `AreaBuilder.WINDOW_GLOW`). Suiren's overlay props and the door markers go
  through the same call; Suiren's scene lanterns are adopted by `Lighting.attach` (group `lanterns`) and world.gd's
  deck glow by `Lighting.adopt_light`. `AreaRuntime` re-attaches with the area's `time` (dawn / day / dusk / night or
  an hour for `set_time_of_day`; dusk default) and the field camera. Lighting now does the budget (best
  `Lighting.max_lights()` near the view, priority then distance) and the flicker, lit or legacy; our cull only
  switches lights more than half a screen past the view off. `active_lights()` stays under `max_lights()`
  (env prints `lights N of max M`). `set_enabled(false)` keeps every area light working (env shot `lights-legacy`).
  Exit arrows, vista marks, tags, the prompt and the vista card are `Lighting.make_unlit`.
- **Camera.** The field zoom is CombatCam's. `AreaRuntime.prepare` sets the world metas `area_id` and
  `combat_camera = AreaRules.camera_meta(db, id)`: `explore_zoom` = our data zoom (`hunto.json camera.zoom` or the
  area's `camera_zoom`); `combat_zoom` only when the area sets its own (`combat_zoom`, or `camera_zoom` x CombatCam's
  combat / explore ratio). `hunto.json camera.combat_zoom` (0.7) and `fly_zoom` (0.6) are no longer used: combat zoom
  comes from `data/combat_feel.json` (0.6) and gliding is CombatCam's x0.9. `_ready` calls `set_area(id)`. Vistas ease
  `CombatCam.override_zoom` out to the vista zoom and back to CombatCam's own zoom, then hand it back (0).
- **Arenas vs the combat view.** At 960x540 and CombatCam's combat zoom 0.6 the view is 1600 x 900 world px
  (50 x 28 cells; 40 x 22.5 at the explore zoom; even the raw `view_size()` 960 x 540 is 30 x 17 cells). All 38
  arenas are smaller than that (tallest 16 cells): every arena needs to grow, mostly in height, in DESIGN's data
  (core test prints the count, `AreaRules.small_arenas`). Widest today: suiren/dock_street 48x6, town_10/lantern_green
  40x10, town_9/tall_grass 40x10, town_6/floodplain 32x14, town_8/pit_floor 26x16; most roads 26-30 x 12-14.
- **Story.** world.gd makes its director with `StoryDirector.attach(self, hero, area_id, spawn)` (one marked line), so
  every area plays its TownBeats arrival once and only Suiren runs the Keeper / Froggle / spots chain (data-built
  areas used to run Suiren's director). Suiren's road out: `AreaRules.road_blocked` = `StoryAct1.road_open(flags)`
  false and no `env_open_all`; then the hero is pushed back and the director's `say_road_closed()` talks (once per
  3 s). The link's own `flags_any` stays as the data gate.
- **Suiren overlay wilds.** `suiren.json wilds` now spawn (`[popple] suiren overlay wilds 5 of 5`), levels from
  `WorldDB.spawn_level` (Progression), skipped within 4 cells of a story marker or a named point and 2 cells of the
  scene's own wild markers. No StoryMarkers node added (story farm's call).
- **regions.json.** Dojo working names and elements from the lane brief: tide Ember Tide Dojo (fire), mist_temple
  Frost Mist Temple (ice), kiln_court Storm Kiln Court (lightning), lantern_river Rootstone Lantern Dojo (leaf, with
  `elements: [leaf, earth]`); ids and statuses kept. `skyship_dock` stays `hanyao` (it has the skyship mast);
  `harvest.unlock_town` was `town_7`, now `hanyao`. Door labels now take the regions.json names.
- **Tests.** core `_v06_env_pass2_tests` (road rule, moods, dojo names and elements, skyship town, camera meta) and
  the builder checks now look at `light_specs` (no autoloads in the core run). Shots `env` / `env_touch`: the first
  town's arrival beat is shot (`story-arrival-<id>`), the locked Suiren gate shows the director's line, story talks
  are closed between legs (`_env_story_clear`); `env_tour` marks arrivals seen; `ENV_ZOOM` sets CombatCam's override.
- **Open.** Lighting's mood ambient replaces each town's palette tint (`palette.tint` only shows with lighting off);
  the lighting farm could take a per-scene ambient tint. Windows lose budget slots to lanterns (priority 1 vs 2) in
  lantern-dense plazas. The story goal line ("Talk to the Lantern Keeper") shows in every town (story farm).

## Compiler pass 2 (Dec 5): fight-width arenas, checks, shots-v3

- **Arenas.** `tools/world/widen_arenas.py` (new, deterministic, idempotent) gives every data-built area one
  fight-width arena: towns 50 x 29 cells (Kirimori 53 x 31 for its own camera zoom), roads 56 x 30. It slides the
  rect to the cheapest open spot (no exit, door, node, deck, dock, sign, named landmark, colossal, bridge or gate
  inside), fills the few non-land cells with ground (ops marked `"_arena"`), removes designed solid props inside,
  moves lamps to the field's edge, splits solid scatter rects around it, adds worn dirt patches and up to six
  `field_lantern`s (new kit: lit, no collider). An old arena that overlaps is grown (id kept); otherwise the field
  is a new arena (`terrace_field` Kirimori, `west_field` Kanaoka and Hanyao, `north_meadow` road_6_7). Side arenas
  are also cleared of solid props. Suiren is scene-backed (60 x 36): its two arenas stay 14 x 5 and 48 x 6.
  Run order: `widen_arenas.py`, `dress.py`, `validate_world.py`. `gen_world.py` was not re-run and its sources do
  not carry these edits (re-running it would undo them).
- **Hand edits inside the tool:** Hanyao's west moat, wall, gate and bridge moved 6 cells east (the west field was
  44 cells wide; the house row against the old wall is gone); Sugimine's cedar clearing is pushed north into the
  cliff top (rows 14-42); road_4_5's sixth giant cedar moved from x 172 to 186; Sagihara's field is raised out of
  the marsh with a ragged shore (809 water cells became land); Kirimori's field cuts 160 cells of one cliff band.
- **dress.py:** arenas are no longer fully reserved: nothing solid goes in, but tall grass and flowers do
  (`arena_cover`, about one per 30 cells), so the fields are not bare lawn.
- **Rules and tests.** `AreaRules.areas_without_fight_field` and `fight_field_min` (core test: empty for the data
  areas; only side fields and Suiren's two remain in `small_arenas`, 24 of 42; every cell of a fight-width arena is
  walkable). `AreaRules.safe_cell`: on a load (not a travel) a saved spot that is no longer ground moves to the
  nearest walkable cell (Hanyao's moat moved); it does not check prop colliders.
- **The real combat view is 25 x 14 cells, not 50 x 28.** `project.godot` has `window/stretch/scale=2.0`, so
  `CombatCam.view_size()` is 480 x 270 in any 16:9 window (env_tour prints it per arena). At combat zoom 0.6 a fight
  sees 25 x 14 cells; the explore zoom 0.75 sees 20 x 11. The 50 x 28 figure in "Integration pass 2" assumed
  960 x 540. The new fields are twice the present view each way; seeing a whole one needs zoom 0.3 (CombatCam's
  floor is `min_zoom` 0.4) or stretch scale 1. That choice is the combat farm's and the lead's.
- **Shots.** `env_tour`: the arena shot is the widest arena at CombatCam's combat zoom; `ENV_ZOOM` sets
  `override_zoom` (it already did) and now lowers `min_zoom` for the comparison; `ENV_WINDOW=1920x1080` sets the
  window. Load time, headless desktop: 144-435 ms per area to build, of which 98-365 ms is painting 32-103
  stand-in textures; under the 1.5 s bar, so no cross-area cache was added (palettes differ per area anyway).
- **Review of the int and look merge in `prop_factory.gd` / `area_builder.gd`:** no conflict found. Lit kits with a
  sideways bulb offset are atlas art (mirrored by `flip`, and the light offset mirrors with them); lit stand-ins
  have x offset 0, so the look pass's "flip picks a variant" does not move a light. Window glows use the kit's
  stand-in size, not the texture with its baked shadow.
- **Known:** kit key `z` (-1 on lilies, bridges, decks) is not read by the engine; the story goal line "Talk to the
  Lantern Keeper" still shows in every town (story farm); two road spawns sit inside a vista rect, so the vista
  card opens on arrival (road_4_5, road_9_10).
