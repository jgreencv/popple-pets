# Popple Pets (Godot)

Original pixel-art creature RPG by **Make Believe**. This is the long-term game project, built on **Godot 4.7 (standard, GDScript, no .NET)**.

You explore Hunto with your Popples in fluid top-down action, and fight dojo trainers in fast grid tactics. This first slice is the Suiren docks at dusk: the hero and two Popples, two wild Popples, and a dojo gate that opens a turn-based battle.

## Open and run

1. Install **Godot 4.7.x standard** (not the .NET build) from https://godotengine.org/download.
2. In the Project Manager, choose **Import**, pick this folder's `project.godot`, then **Import & Edit**. The first import takes a few seconds.
3. Press **F5** (Run Project). It starts on the title screen. To run a single scene, open it and press **F6**:
   - `scenes/world/suiren_docks.tscn` is the map.
   - `scenes/battle/tactics_battle.tscn` is the battle.

From a terminal:

```sh
godot --path .                                                        # play
godot --headless --path . --script res://tests/core/test_core.gd      # core formula tests
```

## Controls

| Action | Keyboard | Gamepad | Touch |
|---|---|---|---|
| Move (8 directions) | WASD / arrow keys | Left stick / d-pad | Stick (left half of the screen) |
| Run | Shift (hold) | RB / RT | RUN |
| Dodge roll (with i-frames) | C or K | B | DODGE |
| Attack (boy slashes, girl casts an orb) | Space or J | A | ATK |
| Pets attack the nearest wild Popple | F or L | Y | PETS |
| Battle: cursor, confirm, back | Arrows / WASD, Enter / Space / Z, Esc / X | D-pad, A, B | Tap a cell or button |
| Battle: toggle auto-battle (dev) | Tab | | |

The touch overlay appears on touchscreens. On desktop web, add `?touch=1` to show it.

## Export

Five presets are in `export_presets.cfg`: **Web**, **macOS**, **Windows**, **Android** and **iOS**.

- **Web.** Uses the no-threads variant, so any static host works and no COOP/COEP headers are needed. Run `tools/export_web.sh`, or `godot --headless --path . --export-release "Web" build/web/index.html`. Serve `build/web/` over HTTP.
- **Other platforms.** Install the export templates with *Editor > Manage Export Templates*. Then:
  - macOS: add signing and notarization.
  - Windows: optionally rcedit for the icon.
  - Android: add the SDK and a keystore.
  - iOS: add a team ID; this export needs a Mac with Xcode.
- **CI.** `.github/workflows/export-web.yml` downloads the official Godot Linux binary and templates, runs the core tests, exports Web and uploads `build/web` as an artifact.

Web test hooks (URL params): `?hero=girl&scene=world` skips the title. `&scene=battle` opens the battle, `&spawn=x,y` sets the spawn point and `&auto=1` turns on auto-battle. `tests/web/smoke.js` uses these. Run it with `node tests/web/smoke.js build/web out/`; it needs Playwright and chromium.

## Architecture

```
project.godot            480x270 base, integer scaling, canvas_items stretch, nearest filter, pixel snap,
                         GL Compatibility renderer (desktop, mobile and web), input map
scripts/
  autoload/events.gd     "Events": global signal bus (battle_requested, damage_number, toast, ...)
  autoload/game_state.gd "Game": hero pick, Party, SpeciesDB, scene routing with a fade, URL test hooks
  core/                  pure data and formulas, no nodes (unit tested in tests/core/)
    stats.gd             stat block + level curve, XP (combat.md 2.1-2.2)
    damage.gd            damage formula, tactics and action variants (combat.md 2.3, 3.2)
    elements.gd          the 9 popples-25 elements + Neutral, matchup chart (proposal)
    move_data.gd         combat moves (power, kind, range min..max, cooldown)
    field_skill.gd       world / life skills ("one skill, two worlds")
    evolution_stage.gd   evolution stage + conditions (level, bond tier, flags)
    popple_species.gd    species Resource: elements, base stats, basic move, combat skill, field skill, evolution line
    popple.gd            an owned Popple: level, XP, bond, HP, evolve()
    party.gd             team of 3 + roster
    hero_class.gd        hero / trainer classes (Swordsman, Wizard, Monk)
    battle_rules.gd      turn order, move range, reachability, attack ranges
    species_db.gd        loads data/species/*.tres
  actors/                hero.gd, companion.gd (party trail follow), wild_popple.gd (roaming AI),
                         projectile.gd, trail.gd, fx.gd (damage numbers, sparks, dust, afterimages),
                         sheet_loader.gd (SpriteFrames from sheet JSON, 8-direction + mirror resolver)
  world/world.gd         Suiren docks runtime: spawns, camera, gate, lantern flicker
  battle/                tactics_battle.gd (grid, turn bar, Move/Attack/Skill/End, AI), battle_unit.gd
  ui/                    title, HUD, touch overlay, shared theme
scenes/world/suiren_docks.tscn   TileMapLayers (Water / Ground / ShoreAndDeco), y-sorted props, PointLight2D
                                 lanterns, CanvasModulate dusk tint, DojoGate Area2D, spawn markers
scenes/battle/tactics_battle.tscn, scenes/ui/{title,hud,touch_controls}.tscn
data/species/*.tres      77 species (25 popples-25 lines x 3 stages + Fox Kit), generated by tools/import_popples.gd
data/species/seed_species.json   hand-tuned entries (Froggle, Fox Kit) that override popples-25
data/popples_25.json     copy of farm/popples-25/popples-25.json
assets/sprites/v4/       production sheets (sprites/v4): boy, girl (58 px), foxkit, p01-p06
assets/sprites/attack/   hero attack rows at 58 px (tools/prescale_sprites.py)
assets/sprites/phaser-lane/trainer.png   trainer Kaito, from the Phaser lane
assets/tiles/            Suiren tileset (2x nearest of farm/design/world/hunto-town1-tiles.png), TileSet, glow
assets/backdrops/        battle backdrop: cloud-shrine (farm/world-scale) and sf-10 (crisp 480x270)
assets/shaders/flash.gdshader    hit flash + placeholder recolour
assets/audio/            empty for now
assets_src/              raw art for the tools (ignored by Godot via .gdignore)
tools/                   offline pipeline (see below)
```

**Rules of the road**

- `scripts/core` stays engine-light: Resources and RefCounted only, no scene nodes. Gameplay numbers live in core or `data/`, never in scene scripts.
- Never scale art at runtime. Pre-scale it in `tools/` with PIL (box filter plus quantize, or integer nearest), and import with the Nearest filter.
- Y-sort is by feet. Every actor and prop has its origin at its ground contact point.
- Scenes talk through `Events` and `Game`. They don't reach into each other.

## Tools (offline pipeline)

| Command | What it does |
|---|---|
| `python3 tools/prescale_sprites.py` | Hero attack rows at 58 px from the raw art in `assets_src/sprites-hf`. `--all` rebuilds the v3-style sheets. |
| `python3 tools/prescale_art.py` | Tileset at 2x nearest (32 px tiles), plus the battle backdrops at 480x270. |
| `godot --headless --path . --script res://tools/setup_input.gd` | Writes the input map into `project.godot`. |
| `godot --headless --path . --script res://tools/import_popples.gd [-- file.json]` | JSON to `data/species/*.tres`. Copy a new popples-25 to `data/popples_25.json` first. |
| `godot --headless --path . --script res://tools/build_world.gd` | Regenerates the TileSet and `suiren_docks.tscn` from the layout in code. **Stop running it once people hand-edit the map.** |
| `tools/export_web.sh` | Import, then export Web to `build/web/`. |

## Numbers and sources

- **Formulas** come from the development farm (`farm/development/combat/combat.md`):
  - level curve, XP and damage `power * A/(A+D) * (0.6+0.05L) * type * height * terrain * flank * combo * crit * variance`
  - action combat at x0.35 power with no variance
- **Shared with the Phaser lane's core** (`popple-pets-app/src/core`), so the two prototypes balance the same:
  - hero, trainer and Fox Kit stats
  - move ranges and cooldowns
  - move bonus from base SPD
  - field feel (walk 75, run 120, a dodge roll of about 44 px with i-frames)
  - wild HP x0.4 in the field
- **Elements** use the popples-25 set (Water, Fire, Plant, Earth, Wind, Lightning, Frost, Light, Shadow). The chart in `elements.gd` is a **proposal**. Older names (Tide, Ember and so on) still import.

## Status: what is stubbed

- **Placeholders**
  - Fox Kit stages 2-3 have no names yet [TBD: design].
  - Stage 2-3 Popples from popples-25 have no sprites. Their stats are role defaults scaled by stage, as a proposal.
  - Any species without a sheet falls back to a recoloured Fox Kit, marked `TODO(art)`.
- **Tactics**
  - Not yet: push-a-front lanes, height, terrain, status effects, the Spirit pool or bond combos. The data hooks exist in `Damage.compute(opts)`.
  - The board is 8x4 and flat.
- **World**
  - One map, built from the 16 px Hunto tileset at 2x.
  - The dojo is a house prop with a gate trigger.
  - No dialogue, save system, audio or recruiting yet.
- **Wild AI** is simple: it wanders, chases, then lunges.

## License

All rights reserved, Make Believe. See `LICENSE`.
