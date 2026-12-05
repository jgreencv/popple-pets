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
  adds an existing-style `PointLight2D`. Swapping in art is a data change.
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
  - phone budget: prop chunks show only within one screen past each edge; at most 24 lights glow (nearest first,
    within half a screen past the edges) and only those flicker. Prop feet (physics) are never culled.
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
