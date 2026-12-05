# v0.6 dynamic lighting (Dec 5, 2026)

Farm: Dynamic lighting. Spec: `docs/lighting/PLAN.md`. Lights, shadows, normal maps, shaders and light rigs for the
2D-to-3D diorama look in the field (live action) and in dojo battles, behind one autoload API (`Lighting`) that the
environment, dojo and action combat farms call instead of hand-rolling PointLight2Ds.

## Try it
- Light Lab: `res://scenes/lighting/lighting_lab.tscn` (web: `?scene=lightlab`). Keys 1-5 or one tap on the buttons
  (left column in landscape, bottom row in portrait):
  1 before/after (legacy look), 2 mood cycle, 3 cast a spell (cycles the 9 elements: a projectile with a spell
  light, then a hit flash), 4 quality tier LOW/MED/HIGH, 5 time-of-day sweep (a full day in 12 s; again to stop).
  The hero walks a loop past three lantern posts, a window glow and a torch, with three Popples on the trail;
  WASD / arrows take over for 3 s. Below the deck is a 6x4 dojo tile slice with four units. HUD: mood, tier,
  active/registered lights and FPS from `Lighting.stats()`.
- Field: Suiren at dusk now uses the lit look (lantern pools, lit hero / Popples, light-aware shadows).
- Dojo: the Tide Dojo battle runs in the `dojo_day` mood with the two shrine stone lanterns as a light rig; every
  hit flashes in the move's element colour.
- Quality: `?lq=low|med|high` on web; touch devices start on LOW.

## Integration (Worker B)
- `project.godot`: autoload `Lighting="*res://scripts/autoload/lighting.gd"` after `Game` (marked comment).
- `scripts/world/world.gd` (one block after the camera exists, marked `# v0.6 lighting`):
  `Lighting.attach(self, &"dusk", {"camera": cam})`, `Lighting.adopt_light(carry, &"carry")`,
  `Lighting.light_actors(actors)`. The old lantern flicker loop now finds an empty `lanterns` group (Lighting adopts
  those lights and drives the flicker itself).
- `scripts/battle/tactics_battle.gd` (marked): at the end of setup `Lighting.attach(self, &"dojo_day",
  {"rig": "cloud_shrine", "camera": _cam})`, `Lighting.light_actors(_units_root)`, `Lighting.make_unlit(_grid)`;
  beside `FX.hit_sparks` in `_strike`: `Lighting.hit_flash(top, <lowercase element name of mv.element>)`
  (`neutral` falls back to the plain `hit` flash).
- New: `scenes/lighting/lighting_lab.tscn`, `scripts/lighting/lighting_lab.gd`.
- `tests/shots/shots.gd` (marked): scenarios `lighting` (960x540) and `lighting_touch` (540x960, single taps).
  ```
  xvfb-run -a godot --path . --resolution 960x540 --script res://tests/shots/shots.gd -- /tmp/after lighting
  xvfb-run -a godot --path . --resolution 540x960 --script res://tests/shots/shots.gd -- /tmp/after lighting_touch
  ```
  `lighting` writes before/after pairs (`before` = `Lighting.set_enabled(false)`): `light-field-dusk`,
  `light-field-night`, `light-battle`, `light-spell` (a real `_strike`, shot mid hit), plus
  `light-lab-{dusk,night,day,dojo,dojo-interior,cast,night-before}`. `lighting_touch` taps every lab button
  in portrait, checks each effect (prints `ok` / `FAIL`), checks the tier reads LOW, then shoots landscape.

## Core (Worker A)
<!-- Worker A: paste your bullet list here (autoload, rules, shader, moods, budget, normal maps, tools, tests). -->
- _pending: Worker A's notes._

## Review notes from the integration pass (Dec 5, B)
- `cloud_shrine` rig: the backdrop's two stone lanterns stand at x 64 and x 453 with their bases at y 185 and the
  lit window 18 px up, so the rig wants `{"pos": [64, 185], "z": 18}` and `{"pos": [453, 185], "z": 18}`
  (ground point + height, PLAN design decision 1).
- Web export could not run here (no 4.7.2 web export templates on this machine).

## Open / device checks
- iPhone Safari (WebGL2) frame rate on LOW and MED in the lab, first-cast shader hitch, glow (HIGH only).
- Companions and wild Popples still create their own small carry light (`FX.carry_light`); they are raw
  PointLight2Ds unless Lighting adopts them, so they sit outside the light budget.

## Compiler pass (rebased on test c406297)
- lit_sprite.gdshader carries the class-paths palette swap (swap_count / swap_from / swap_to), same as flash.gdshader.
- Every flash adds a short additive burst sprite, so hits read in bright moods (dojo_day) too.
- `attach` creates an FXOverlay layer when the scene has none (battle), so damage numbers stay full bright.
- Tuning: dojo_day ambient #f8f6fb (as bright as before), lantern 1.45/78, carry 0.95/72, hit 2.2/56,
  cloud_shrine rig at the stone lanterns (64,185) and (453,185), z 18.
- Comparisons for Jerome: /mnt/project-files/popple-pets/farm/lighting/.

## Pass 2 (on test f644cea)
- Suiren launch-deck glow now goes through `Lighting.add_light(deck, &"launch_deck")` (new kind in data/lighting.json) instead of a raw FX.carry_light.
- The Hollows' victim sprite (scripts/story/hollows_encounter.gd) is lit like every actor (`Lighting.make_lit`, one marked line).
- Story opening arrival at the Suiren docks and the Hollows run-in were checked lit (shots `opening`, `hollows`).
- Home town and login night are drawn as Controls on a UI CanvasLayer (layer 10). 2D lights and CanvasModulate only touch their own canvas layer, so the Lighting system cannot light them without also tinting their buttons and text. To light them, the street/room would move to a Node2D under the scene root (UI stays on the CanvasLayer), then `Lighting.attach(self, &"dusk")` and `add_light` for the street lamps, windows and monitor.
- New kinds ready for the story's home town and login night: `monitor` (cool blue screen glow, z 16) and `street_lamp` (warm, tall z 40).

## Pass 3 (on test 21a9e2f)
- New smooth pool `assets/lighting/soft.png` (48 dithered levels, no visible rings). Kinds may set `pool_tex`; `window`, `street_lamp` and `monitor` use `soft` even when a caller passes `"tex": "pool"`. `street_lamp` and `monitor` default to `soft`.
- Budget balance: each light of a kind already picked costs the next one of that kind 0.75 priority (`LightingRules.KIND_SHARE`), so street lamps no longer crowd out windows on LOW. Test added.
- `light_actors` now also lights bare AnimatedSprite2D children (the story's side-view home town); before, they were skipped and read dark.

## Pass 4 (on test f8b941d)
- Per-town colour: `Lighting.attach(root, mood, {"ambient_tint": Color or "#hex", "tint_mix": 0..1})` and `Lighting.set_ambient_tint(color, mix, blend_sec)` blend the mood ambient toward a scene's hue at the mood's own brightness (`LightingRules.tint_ambient`), so night stays night. A new scene starts with no tint. `ambient_tint()` reads it back.
- Shadow direction settled to the towns' baked prop shadows (key from the upper left, shadows fall right and down): outdoor moods dawn/day/dusk/night now have shadow.dir [0.5, 0.3] and a key light from the west. Dojo moods unchanged.

## Pass 5 review (on test 3a5b81c): 10 towns, 9 roads, 4 dojos
- New shots scenario `lighting_audit` (ENV_AREAS=a,b limits it): per area and tier it prints registered lights, lights in budget, raw PointLight2Ds not owned by Lighting, and saves a LOW shot.
- Audit result: 0 raw lights in all 19 areas; active lights never pass the tier cap (LOW 4 of 6 with 2 kept for flashes, MED 8 of 10, HIGH up to 12 of 14). Big towns register 87 to 153 lights (town_10 the most).
- Perf: lights the budget switched off are hidden once and then skipped in the per-frame loop (before, all 150 lights in a big town were written every frame).
- Carry light back down to energy 0.75, radius 66: on pale stone streets the hero's ring was blowing out to white.
- Dojo moods (dojo_fire/frost/lightning/plant) from the dojo farm reviewed in the `dojo` shots: readable units, warm pools, unlit marks. No change needed.

## Pass 6 (on test af012ad)
- Halo fallback: a lantern, torch, street lamp or monitor that is on screen but cut by the budget (mostly LOW on phones) shows a cheap additive halo at its bulb (no light slot), so it still reads as lit. Freed with its light.
