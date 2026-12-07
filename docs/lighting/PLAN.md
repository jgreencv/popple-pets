# Popple Pets v0.6 dynamic lighting: plan (Dec 5, 2026)

Goal (Jerome): dynamic lighting that sells the 2D-to-3D diorama in live action combat and in dojo battles.
Look: HD lit pixel art in a tilted 3/4 diorama, torch / spell / lantern / window light, pastel painted world.
Do NOT darken toward moody refs: ambient never goes below the current dusk tint, characters never below the
style bible readability floor (section 8 of `farm/art-style/style-bible.md` is the recipe: banded light pools,
light at a height, cast + contact shadows, rim from the secondary light, emissive glow, 45% light tint).
Rules: V06-LANE-BRIEF.md + V06-INTEGRATION.md. Shared files get small hooks marked `# v0.6 lighting`.

## 1. Findings

Verified on Godot 4.7.2 gl_compatibility (desktop GL via xvfb/llvmpipe, 960x540, probe scripts; NOT on WebGL2/iOS):
- PointLight2D + CanvasModulate + DirectionalLight2D work. Blend modes ADD/SUB/MIX work. `light_mask` /
  `range_item_cull_mask` work (an item on mask 2 is skipped by a mask-1 light).
- Normal maps via `CanvasTexture` work on Sprite2D AND on AnimatedSprite2D frames when `AtlasTexture.atlas` is a
  CanvasTexture (margins kept). `flip_h` flips the normal correctly. Still works with `flash.gdshader` on the sprite.
- A custom `light()` function works. `NORMAL_TEXTURE` is NOT readable in `light()`; read it in `fragment()` and pass
  it through a varying. Writing `LIGHT_VERTEX` in `fragment()` works.
- Units: `Light2D.height` is in world px. `LIGHT_VERTEX` is in SCREEN px, so offsets must be multiplied by the canvas
  scale (`length((CANVAS_MATRIX * MODEL_MATRIX)[1].xy)` taken in `vertex()`); with that the measured N.L ratios
  matched theory. The absolute level was half the expected value by a constant I did not explain: tune energy by eye.
- Hard cap: 15 lights per canvas item; extra lights are silently dropped (16, 17, 24, 40 lights all rendered as 15).
  No 2D project setting for it (`rendering/limits/opengl/max_lights_per_object` is 3D only). A full-screen backdrop
  sprite or a tile quadrant is ONE item, so the budget must be enforced by us.
- LightOccluder2D shadows work (`rendering/2d/shadow_atlas/size` = 2048). They are flat ground-plane shadows, wrong
  for upright sprites in 3/4 view: use only for walls/pillars on the high tier.
- A sprite on another CanvasLayer (follow_viewport) or with `CanvasItemMaterial.light_mode = UNSHADED` ignores
  CanvasModulate and lights (this is how FX numbers stay bright; use it for grid overlays, HP bars, spell VFX).
- WorldEnvironment glow (background_mode = BG_CANVAS) does change the 2D image in compat, without `hdr_2d`.
- Runtime global shader uniforms (`RenderingServer.global_shader_parameter_add/set`) work with no project.godot edit.
- Prototype (hero sheet + generated normal map + lit shader + baked banded pool + stretched blob): a light south of
  the hero lights the front, a light north leaves the front dim with a lit edge, the floor pool reads as dithered
  rings. A Python generator made the 512x1440 hero normal map in 0.35 s (numpy + Pillow only; no scipy here).
Read in code: sprites are AnimatedSprite2D built by `SheetLoader.apply_to` (shared cached SpriteFrames of
AtlasTextures) with a per-actor `ShaderMaterial(flash.gdshader)` (hero.gd:120, battle_unit.gd:85, wild_popple.gd:96),
feet at the node origin (`offset = -anchor`), each actor has a Polygon2D blob shadow. Heroes draw about 44 world px tall.
The world has 3 TileMapLayers, `DuskTint` CanvasModulate (0.5, 0.47, 0.74) and PointLight2Ds in group `lanterns`
(only world.gd:220 reads that group). The battle builds everything in code under `TacticsBattle` (9 backdrop sprites,
`_grid`, `_units_root`, UI on a CanvasLayer) and has no light.
Assumed (device check, section 7): WebGL2 behaves like desktop GL; per-pixel light loops and the glow pass are the
iPhone cost; the first use of a lit shader variant hitches on web (synchronous compile), so we prewarm.

## 2. Design decisions

1. Lights sit on the GROUND point of their source with `height = z` (lantern bulb 30, torch 22, spell 12, window 26).
   The pool on the floor is a baked banded texture (I/(1+(d/r)^2), 10 steps, light 4x4 Bayer dither at step edges),
   shipped as PNGs. The bulb/flame itself is an unshaded emissive sprite plus an additive halo sprite.
2. Lit sprites use `lit_sprite.gdshader`, a superset of flash.gdshader (same uniforms `flash`, `flash_color`,
   `recolor`, `recolor_color`), so `make_lit` only swaps `material.shader` on the actor's existing ShaderMaterial and
   every existing `set_shader_parameter(&"flash", ...)` keeps working. Core of the shader (verified to compile/run):
   ```glsl
   global uniform vec4 lighting_lift;   // rgb multiplier = readability floor, a = 1 lit / 0 legacy look
   varying float v_h; varying float v_cs; varying float v_edge;
   void vertex() { v_cs = length((CANVAS_MATRIX * MODEL_MATRIX)[1].xy); v_h = -VERTEX.y * v_cs; }
   void fragment() { /* flash.gdshader body */ COLOR.rgb *= lighting_lift.rgb;
     v_edge = texture(NORMAL_TEXTURE, UV).b;            // B channel of our maps = 2 px silhouette mask
     LIGHT_VERTEX.y += v_h * stand; LIGHT_VERTEX.z += v_h * stand; }   // pixel = feet + height
   void light() { vec3 L = LIGHT_DIRECTION; vec3 N = NORMAL;  // L.y > 0: light is south (in front) of the feet
     float side_up = N.x * L.x - N.y * L.z;
     float d = mix(dot(N, L), side_up + N.z * L.y, stand);     // upright billboard: its face looks south
     float k = clamp((d + wrap) / (1.0 + wrap), 0.0, 1.0); k = floor(k * bands + 0.5) / bands;
     k = mix(lit_min, 1.0, k) + v_edge * rim * smoothstep(0.15, 0.5, side_up);
     LIGHT = vec4(LIGHT_COLOR.rgb * COLOR.rgb * LIGHT_ENERGY * k, LIGHT_COLOR.a); }
   ```
   Start values: bands 4, wrap 0.35, lit_min 0.5, rim 0.6, stand 1 (0 for flat ground decals). Tune so a lit hero is
   never darker than the same hero in today's build (the prototype with lit_min 0.35 was too dark). Worker A must
   confirm the sign of `N.y` with a light above vs below a sprite.
3. Normal maps are generated offline per sheet into `assets/lighting/normals/<same relative path as under assets/>`
   (e.g. `assets/lighting/normals/sprites/v5/girl.png`), so no other farm's folder or the art pipeline changes.
   Algorithm: alpha > 0.5 mask; 4-neighbour erosion distance capped at 5 px; height = sqrt(dist/5) * 4.5 +
   luminance * 1.0; 3x3 blur; gradient to normal; quantize x and y to 1/8 steps; R,G = normal (G up), B = 255 where
   dist <= 2 (rim mask), A = 255. `make_lit` wraps each frame's atlas once: `CanvasTexture(diffuse = sheet,
   normal = Lighting.normal_for(sheet.resource_path))` on the shared SpriteFrames (meta `lit` marks it done).
   No map found: the sprite still gets the shader (flat normal: tint + floor, no bevel).
4. Shadows: every actor keeps a contact blob; it stretches and slides away from the strongest nearby light
   (length = clamp(height_px * dist / light_z, 0, 35 world px), alpha scales with that light's share, blend the two
   strongest lights so it never pops). MED/HIGH add a silhouette shadow: a child that draws the sprite's current
   frame skewed along the same vector in `#1a1430` at 0.35 alpha (one extra quad, no light cost). Daylight moods use
   the mood's sun direction instead of a point light.
5. Moods are data: CanvasModulate colour (ambient), key light (colour, energy, direction; a DirectionalLight2D on
   light mask bit 2 = actors only, so the floor never pays for it), `lift` (character multiplier), `light_scale`
   (lantern energy multiplier, 0.25 by day), shadow direction/alpha, glow on/off. `set_mood` tweens all of them.
   Ids: `dawn`, `day`, `dusk` (= today's DuskTint, the default for Suiren), `night` (ambient no darker than
   (0.42, 0.44, 0.70), lift 1.3), `dojo_day` (bright shrine exterior, ambient about (0.92, 0.9, 0.95)),
   `dojo_interior` (warm, torch lit, ambient about (0.62, 0.55, 0.6)), `battle_spell` (short dim for a big cast).
6. Budget: Lighting owns a registry and each 0.1 s enables only the best N lights near the camera rect (priority,
   then distance), fading the rest; flashes use a pool of 4 reused lights with 2 reserved slots.
7. Glow: additive halo sprites on every tier. WorldEnvironment glow only on HIGH and only after a device check.
8. Legacy toggle: `set_enabled(false)` gives today's look (flat `lantern_glow.tres` circles, no bevel, round blobs,
   no key light) for before/after shots and as a kill switch.

## 3. Public API (autoload `Lighting`, `scripts/autoload/lighting.gd`, after `Game` in the autoload list)

World px everywhere. Every function is safe to call when lighting is disabled or the node is already registered.
```gdscript
signal mood_changed(mood_id: StringName)
signal quality_changed(tier: int)
enum Quality { LOW, MED, HIGH }

# scene setup
func attach(scene_root: Node2D, mood_id: StringName = &"", opts: Dictionary = {}) -> void
    # Once in a scene's _ready. Reuses the scene's CanvasModulate or adds one, adds the key light, adopts every
    # PointLight2D in group "lanterns" as kind `lantern` (and removes it from that group so world.gd stops driving
    # it), applies the mood. Cleans up when scene_root leaves the tree. opts: {"rig": String, "camera": Camera2D}
func apply_rig(root: Node2D, rig_id: String) -> Array[PointLight2D]   # lights listed under "rigs" in lighting.json
func light_actors(container: Node, opts: Dictionary = {}) -> void
    # Every current and future child actor: make_lit on its AnimatedSprite2D/Sprite2D that carries the flash
    # material, add_shadow reusing its Polygon2D blob, make_unlit on its other CanvasItem children (HP bars).

# moods and time of day
func set_mood(mood_id: StringName, blend_sec: float = 0.0) -> void
func mood() -> StringName
func mood_ids() -> PackedStringArray
func set_time_of_day(hour: float, blend_sec: float = 0.0) -> void   # 0..24, mixes dawn/day/dusk/night

# lights
func add_light(parent: Node2D, kind: StringName, opts: Dictionary = {}) -> PointLight2D
    # kind: a key of "kinds" in data/lighting.json. opts override the preset: "offset": Vector2 (ground point,
    # relative to parent), "z": float, "color": Color, "energy": float, "radius": float, "flicker": float 0..1,
    # "priority": int, "life": float (fade and free after), "halo": bool, "emissive": bool (parent becomes unlit).
func adopt_light(light: PointLight2D, kind: StringName = &"lantern") -> void   # register a light a scene already has
func remove_light(light: PointLight2D, fade_sec: float = 0.15) -> void
func pulse(light: PointLight2D, mult: float, time: float) -> void              # energy pop that eases back
func flash(pos: Vector2, color: Color = Color.WHITE, radius: float = 48.0, time: float = 0.18, energy: float = 1.6) -> void
func hit_flash(pos: Vector2, element: StringName = &"", strength: float = 1.0) -> void   # kind `hit` or `spell_<element>`
func spell_light(parent: Node2D, element: StringName, opts: Dictionary = {}) -> PointLight2D  # follows a projectile/zone

# sprites
func make_lit(sprite: CanvasItem, normal_tex: Texture2D = null, opts: Dictionary = {}) -> void
    # Sprite2D or AnimatedSprite2D. normal_tex null = normal_for(sheet). opts: "stand": bool = true, "rim": float.
func make_unlit(node: CanvasItem) -> void                    # unshaded: ignores ambient and lights
func normal_for(texture_path: String) -> Texture2D           # generated map or null
func add_shadow(actor: Node2D, size: Vector2 = Vector2(8, 3), opts: Dictionary = {}) -> Node2D
    # opts: "sprite": CanvasItem (silhouette source), "blob": Polygon2D (reuse), "height": float (actor height px)
func add_occluder(parent: Node2D, polygon: PackedVector2Array) -> LightOccluder2D   # null below HIGH

# quality and switches
func quality() -> int
func set_quality(tier: int) -> void
func auto_quality() -> int          # LOW if Game.wants_touch() or a mobile browser; MED on desktop web; HIGH native desktop
func max_lights() -> int
func shadows_enabled() -> bool      # silhouette shadows (MED+)
func set_enabled(on: bool) -> void  # false = legacy look
func is_enabled() -> bool
func stats() -> Dictionary          # {"lights": int, "active": int, "tier": int, "mood": String} for the lab HUD
```
Element ids for `spell_*` / `hit_flash`: lowercase `Elements.NAMES` (fire, frost, lightning, plant, earth, water,
wind, light, shadow) plus aliases ice = frost, leaf = plant. Unknown ids fall back to `hit`.
Web hooks handled inside lighting.gd: `?lq=low|med|high`, `?scene=lightlab` (deferred change to the lab scene).

`data/lighting.json` shape:
```json
{ "moods": { "dusk": { "ambient": "#8078bd", "key": { "color": "#ffb466", "energy": 0.35, "dir": [0.55, 0.6], "z": 0.6 },
      "lift": [1.2, 1.2, 1.1], "light_scale": 1.0, "shadow": { "dir": [-0.5, 0.3], "alpha": 0.3 }, "glow": false } },
  "kinds": { "lantern": { "color": "#ffb466", "energy": 1.15, "radius": 58, "z": 30, "flicker": 0.06, "priority": 2, "tex": "pool" },
      "torch": {}, "window": { "tex": "window" }, "carry": {}, "hit": { "life": 0.18, "tex": "spark" },
      "spell_fire": {}, "spell_frost": {}, "spell_lightning": {}, "spell_plant": {}, "spell_earth": {}, "spell_water": {},
      "spell_wind": {}, "spell_light": {}, "spell_shadow": {} },
  "tiers": { "low": { "max_lights": 6, "key_light": false, "silhouette": false, "occluders": 0, "glow": false, "tick": 0.1 },
      "med": { "max_lights": 10, "key_light": true, "silhouette": true, "occluders": 0, "glow": false, "tick": 0.05 },
      "high": { "max_lights": 14, "key_light": true, "silhouette": true, "occluders": 2, "glow": true, "tick": 0.0 } },
  "rigs": { "cloud_shrine": [ { "kind": "lantern", "pos": [74, 160], "z": 14 }, { "kind": "lantern", "pos": [458, 160], "z": 14 } ] } }
```
Rig positions above are read off a screenshot (approximate; Worker B corrects them). Spell colours start from
`Elements.COLORS`. Pure maths lives in `scripts/core/lighting_rules.gd`
(`class_name LightingRules`, static, no nodes): preset loading with defaults, mood blending, hour to mood mix, budget
pick, shadow vector, tier pick.

## 4. Performance budget (iPhone web first)

| tier | picked when | dynamic lights on screen | key light | shadows | normals | glow |
|---|---|---|---|---|---|---|
| LOW | touch or mobile browser | 6 (2 kept for flashes) | folded into ambient | stretched blobs only | hero, companions, battle units | halo sprites |
| MED | desktop web | 10 | actors only (mask 2) | + silhouette shadows | all actors | halo sprites |
| HIGH | native Mac/PC | 14 (engine cap is 15 per item) | actors only | + occluders on 2 lights, PCF5 | all actors | + WorldEnvironment glow |

- Auto fallback: average frame time above 22 ms for 3 s drops one tier, once per scene; never raises by itself.
- No per-frame allocations; flicker and budget run on the tier's tick; flashes come from the pool.
- Prewarm: on `attach`, show one lit sprite + one light for a frame so the shader variant compiles before play.
- Texture memory: a normal map doubles VRAM for that sheet. Generator skips mount/ride sheets and vfx sheets in the
  first pass (skip list in the tool); total added PNG size must stay under 1.5 MB (print it).
- Wide Lost Ark style camera (environment farm): budget is per camera rect plus a 64 px margin, so bigger maps cost
  the same; agree the zoom with the environment and action combat farms before raising any number.

## 5. File ownership (disjoint)

Worker A (core):
- `scripts/autoload/lighting.gd`, `scripts/core/lighting_rules.gd`, `scripts/lighting/lit_shadow.gd` (+ any other new
  file under `scripts/lighting/` EXCEPT `lighting_lab.gd`), `data/lighting.json`
- `assets/shaders/lit_sprite.gdshader` (+ other `lit_*.gdshader`), `assets/lighting/**` (pool/spark/window/halo PNGs,
  `normals/**`)
- `tools/gen_normal_maps.py`, `tools/gen_light_textures.py` (numpy + Pillow only)
- `tests/core/test_core.gd`: new `_v06_lighting_tests()` + one call line beside the `_v05_*` calls, marked.
- FIRST step, before anything else: write `lighting.gd` + `lighting_rules.gd` + `lighting.json` as a compiling
  skeleton with every signature in section 3 (functions return valid nodes: a real PointLight2D with the legacy
  texture, a real Node2D), so Worker B can run against it. Then fill in: presets, registry/budget, textures, shader,
  make_lit, shadows, moods, flashes, quality, legacy toggle, generator + maps, tests.

Worker B (integration + demo):
- `scenes/lighting/lighting_lab.tscn`, `scripts/lighting/lighting_lab.gd`
- hooks marked `# v0.6 lighting` in `project.godot` (one autoload line `Lighting="*res://scripts/autoload/lighting.gd"`
  after `Game`), `scripts/world/world.gd`, `scripts/battle/tactics_battle.gd`
- `tests/shots/shots.gd`: scenarios `lighting` and `lighting_touch`, marked
- `docs/changes/v06-lighting.md` (both workers' notes; A sends B its bullet list in the final report)
- B codes against section 3 exactly and never edits A's files. B may assume: every function exists, accepts the
  listed opts, ignores unknown opts, and is a harmless no-op until A's real code lands. B adds the autoload line only
  once `scripts/autoload/lighting.gd` exists (wait for A's skeleton), then runs `godot --headless --path . --import`.
  If B needs an API change it reports it; it does not work around it in shared files.

Hooks (keep each under about 8 lines):
- world.gd after the hero and camera exist: `Lighting.attach(self, &"dusk", {"camera": cam})`,
  `Lighting.adopt_light(carry, &"carry")`, `Lighting.light_actors(actors)`. Nothing else in world.gd changes (the
  flicker loop at line 220 finds an empty group).
- tactics_battle.gd at the end of `_ready`: `Lighting.attach(self, &"dojo_day", {"rig": "cloud_shrine", "camera": _cam})`,
  `Lighting.light_actors(_units_root)`, `Lighting.make_unlit(_grid)`; next to `FX.hit_sparks(_units_root, top, ...)`
  (about line 1239): `Lighting.hit_flash(top, <element id of mv.element>)`.
- Lab (keys and single-tap buttons, portrait and landscape): 1 before/after (`set_enabled`), 2 mood cycle, 3 cast a
  spell (cycles elements: projectile with `spell_light`, then `hit_flash`), 4 quality cycle, 5 time-of-day sweep.
  Contents: a deck slice with 3 lantern posts, a torch and a window cookie, the hero walking (real `Hero` if it runs
  standalone, else a looping puppet), 3 Popples, and a 6x4 battle-tile slice with 4 units. HUD label from `stats()` + FPS.

## 6. Acceptance checks

Both: `godot --headless --path . --import` clean; `godot --headless --path . --script res://tests/core/test_core.gd`
prints `failures: 0`; `godot --headless --path . res://tests/save/test_save.tscn` passes; no save format change;
commit locally (no push) with the trailer from your own session's attribution note.

Worker A:
- `python3 tools/gen_normal_maps.py` regenerates `assets/lighting/normals/**` deterministically and prints the total
  size (under 1.5 MB); `python3 tools/gen_light_textures.py` writes the pool/spark/window/halo PNGs.
- `_v06_lighting_tests()` covers: every mood and kind in the JSON loads with defaults; mood blend at 0 / 0.5 / 1;
  hour to mood mix (0, 6, 12, 18, 24); budget pick never returns more than `max_lights` and keeps priority order;
  shadow vector length is capped; no mood ambient is darker than the `night` floor; tier pick for touch/web/native.
- A headless smoke script (may live in `tests/`, new file) calls every API function on a bare Node2D scene with
  lighting enabled and disabled and exits with no error.
- Own screenshots (temporary script is fine) of one hero with a light west / east / south / north: the lit side
  follows the light, the north case shows a lit edge, and no case is darker than the legacy look.

Worker B (LOOK at every PNG with the Read tool):
- `xvfb-run -a godot --path . --resolution 960x540 --script res://tests/shots/shots.gd -- /tmp/after lighting` writes
  pairs `light-field-dusk-{before,after}`, `light-field-night-{before,after}`, `light-battle-{before,after}`,
  `light-spell-{before,after}` (mid cast, flash visible), `light-lab-{dusk,night,day,dojo}`. "before" = `set_enabled(false)`;
  compare also with `/tmp/before/field-girl-ember.png` and `/tmp/before/battle-turn.png`.
- `xvfb-run -a godot --path . --resolution 540x960 --script res://tests/shots/shots.gd -- /tmp/after lighting_touch`:
  lab buttons work with single taps, nothing overlaps the touch controls, tier reads LOW.
- Pass when: pools are banded rings not flat discs; hero and Popples show a lit side and a shadow that points away
  from the nearest lantern; the battle has visible light on units and a flash on hit; grid highlights, HP bars and
  damage numbers stay full bright; the day and dojo moods are as bright and pastel as today's build; existing
  scenarios `field` and `battle` still run.
- Web: `tools/export_web.sh` builds, and the lab opens with `?scene=lightlab` (report if the export cannot run here).

## 7. Risks and device checks

1. iPhone Safari (WebGL2) is unmeasured: check 60 fps in the lab on LOW with 6 lights + 2 flashes, then MED. If LOW
   misses, cut to 4 lights and drop the lit shader on Popples first.
2. First-use shader compile hitch on web: confirm the prewarm removes it (cast a spell right after load).
3. Glow on WebGL2 and its cost: HIGH only; keep off on web until seen on a real device.
4. Normal map memory on iPhone (tab reload under memory pressure): watch with mounts skipped; keep the skip list.
5. `stretch scale 2` with a non-integer scale on touch (layout.gd:183): check banded pools and silhouette shadows
   for shimmer at fractional scale on a phone.
6. The 15-lights-per-item cap: the budget keeps us under it; any farm adding raw PointLight2Ds bypasses it, so other
   farms must use `add_light` / `adopt_light`.
7. Other farms replace `sprite.material` (e.g. `evo_silhouette.gdshader`) or swap sheets at runtime: `make_lit` must
   be idempotent and `light_actors` must re-apply when a sprite's `sprite_frames` changes (check on a hero look change).
8. Mutating the shared cached SpriteFrames means UI code drawing the same AtlasTexture gets a CanvasTexture atlas:
   harmless on unlit CanvasLayers (verified they ignore lights), but check the turn bar and menus portraits once.
9. Generated bevel normals are a stand-in: on big flat sprites they can look puffy. Tunables are per sheet in the
   tool; the design team can later drop hand-made maps at the same paths with no code change.
10. Merge order: the dojo, environment and action combat farms also edit world.gd / tactics_battle.gd; hooks are
    single blocks at the end of setup so they rebase cleanly.
