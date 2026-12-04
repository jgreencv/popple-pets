# Popple Pets (Godot)

Original pixel-art creature RPG by **Make Believe**. This is the long-term game project, built on **Godot 4.7 (standard, GDScript, no .NET)**.

You explore Hunto with your Popples in fluid top-down action, and fight dojo trainers in fast grid tactics. The slice is the Suiren docks at dusk. v0.2 adds:

- 8-direction attacks and three field skills per hero, set up as data and equipped from the Popple Scroll.
- A turn-based battle UI that needs fewer clicks.
- Hero and Popple levels.
- JSON saves.
- A title screen with Continue and New Game.
- An opening intro (placeholder story).
- The Phaser v4.1 systems: dojo entrance, bag and Healing Tea, Light Contract, Popple Scroll.

v0.3 adds races and classes (systems first):

- Character creation after the intro: boy or girl, then one of 5 races (Hunfolk, Sagiri, Rillkin, Iwabe, Yomayu), then a class from that race's list. All 15 classes are imported from `farm/races-classes/races-classes.json` by `tools/import_races_classes.gd`.
- Class skills on Q / E / F (45 skills; v0.2 effects reused where they fit, simple placeholders elsewhere).
- Resonance Gear: a starter set per class that attunes to an element by use (stages at 40 / 150 / 400 Resonance), with a Gear tab in the Scroll.
- Race Popple bonuses (bond growth, benched drift, knowledge, Light Contract compatibility, Harvest slots).
- A 960x540 base with the v5 64x96 heroes and VFX sheets.
- Dojo entrance "Not yet", a longer hint bar, and an **H** controls overlay.

### v0.3 numbers (tuning lives in `data/races_classes_tuning.json` and the constants named here)

| Rule | Value | Where |
|---|---|---|
| Strong class affinity | output 1.10, +5% growth on the class's main stats | `ClassRules.STRONG`, `STRONG_GROWTH` |
| Normal affinity | output 1.00 | `ClassRules.NORMAL` |
| Hunfolk on their own list / off it | 1.00 / 0.90 | `FLEX_LISTED`, `FLEX_BASE` |
| Hunfolk catch-up | up to +0.20: 0.20 x (0.5 x stage/3 + 0.5 x min(1, avg bond/75)), output capped at 1.10 | `CATCHUP_MAX` |
| Resonance stages | 40 / 150 / 400 | `GearSet.THRESHOLDS` |
| Stage passives (attuned element) | +5% skill power (that element or Neutral) / +10% bond with that element's Popples / +10% Light Contract compatibility | `GearSet` |
| Resonance per event | Popple hit 1, hero hit 0.5, calm 6, battle KO 6, Harvest 1 per worker per 20 s; race fast elements x1.25 | `Game.RES` |
| Gear rarity | Common to Mythical, Resonance gain x1.00 / 1.05 / 1.10 / 1.15 / 1.20 / 1.30, drop weights 600/250/100/40/9/1 | `GearSet.RARITY_GAIN` |
| Gear drops | 15% per calm (first calm always drops a set); only starter sets drop | `Game.GEAR_DROP_CHANCE` |
| Feed old gear into new | 50% of the old set's stage progress, capped at stage 1; stages 2-3 still need use | `GearSet.feed_amount` |
| Harvest slots | 3, Hunfolk +1 | `PoppleAffinity.HARVEST_SLOTS` |
| Dojo gate cooldown after "Not yet" | 4 s | `Game.GATE_COOLDOWN` |
| Opening hint bar | at least 12 s and 6 inputs | `hud.gd HINT_MIN, HINT_INPUTS` |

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
| Run | Shift (hold) | RT | Push the stick all the way |
| Attack, 8 directions (boy slashes, girl casts an orb) | J | X | ATK |
| Dodge roll (with i-frames) | K | B | DODGE |
| Skills 1 / 2 / 3 | Q / E / F | LB / RB / Y | 3 skill buttons in an arc around ATK |
| Send Popples at the nearest wild | L | LT | PETS |
| Interact (Light Contract on a downed Popple), confirm | Space | A | ACT |
| Popple Scroll | Tab | Back / Select | SCROLL |
| Bag | I | Right stick click | BAG |
| Pause menu (Save / Load) | Esc | Start | II |
| Controls overlay | H | Start, then Controls | |

In menus: A / D change tabs, W / S move, J / Space / Enter confirm, and K / Esc close. In the Scroll's Skills tab, press Q / E / F to choose the slot to fill.

**Battle**

| Action | Keyboard | Mouse / touch |
|---|---|---|
| Choose an action | 1-6 (Attack, skills, Item, Wait); gamepad: LB / RB to highlight, Y to pick | Click it in the side strip |
| Use the action on a target | Cursor (arrows / WASD), then Enter / Space / J | Click a lit target |
| Move | Cursor to a blue cell, then Enter | Click a blue cell |
| Back | Esc / K | Right-click |
| Toggle auto-battle (dev) | F2 or Tab | |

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

Web test hooks (URL params):

- `?hero=girl&scene=world` skips the title with a fresh run.
- `&scene=entrance` or `&scene=battle` opens the dojo.
- `&spawn=x,y` sets the spawn point for the first world load of the page.
- `&auto=1` turns on auto-battle.
- `?continue=1` loads the save.

`tests/web/smoke.js` plays the v0.3 flow: title, New Game, skip the intro, boy, Rillkin, Tinker, class skills Q/E/F, Resonance from fighting wilds, the Gear tab, the H overlay, save, reload, Continue. It fails on any console error. Run it with `node tests/web/smoke.js build/web out/`; it needs Playwright and chromium.

Desktop screenshots: `xvfb-run -a godot --path . --resolution 960x540 --script res://tests/shots/shots.gd -- OUTDIR [field|title|intro|battle|all]`.

## Architecture

```
project.godot            960x540 base with stretch scale 2 (world and UI units stay 480x270; v5 art draws at
                         native pixels with node scale 0.5), integer scaling (fractional below 960x540),
                         canvas_items stretch, nearest filter, pixel snap,
                         GL Compatibility renderer (desktop, mobile and web), input map
scripts/
  autoload/events.gd     "Events": global signal bus (battle_requested, toast, skill_used, levelups_ready, saved, ...)
  autoload/game_state.gd "Game": the run (hero, levels, party, bag, skills, knowledge, exploration, Essence, flags),
                         XP + level-up queue, scene routing with a fade + autosave, JSON save/load, URL test hooks
  core/                  pure data and formulas, no nodes (unit tested in tests/core/)
    stats.gd             stat block + level curve, XP (combat.md 2.1-2.2)
    damage.gd            damage formula, tactics and action variants (combat.md 2.3, 3.2)
    elements.gd          the 9 popples-25 elements + Neutral, matchup chart (proposal)
    move_data.gd         combat moves (power, kind, range min..max, cooldown)
    field_skill.gd       world / life skills ("one skill, two worlds")
    evolution_stage.gd   evolution stage + conditions (level, bond tier, flags)
    popple_species.gd    species Resource: elements, base stats, basic move, combat skill, field skill, evolution line
    popple.gd            an owned Popple: level, XP, bond, HP, evolve()
    party.gd             party of 6 (first 3 follow in the field) + Harvest overflow (port of party.ts)
    bag.gd               bag + Healing Tea (port of items.ts)
    contract.gd          Light Contract: Knowledge, Exploration, compatibility, Essence, bond refuse/work speed,
                         capture timings (port of contract.ts + field.ts CAPTURE)
    progression.gd       XP -> levels, stat gains for the level-up card, dojo win bonus
    skill_data.gd        a hero skill as data: field numbers (cooldown, power, range) + battle numbers (SP, range)
    skill_db.gd          loads data/skills/*.tres, default loadouts
    hero_class.gd        hero / trainer classes (Swordsman, Wizard, Monk)
    race_data.gd, class_data.gd, race_class_db.gd   v0.3 races and classes (data/races, data/classes)
    class_rules.gd       class locks, affinity output, Hunfolk catch-up, growth, hero stats
    gear_set.gd          Resonance Gear: per-element Resonance, stages, attunement, passives, rarity, feeding
    popple_affinity.gd   race Popple bonuses: bond, drift, knowledge, compatibility, Harvest slots, Resonance rate
    sprite_set.gd, hero_visual.gd   the hero art seam: data/visuals/<gen>_<hero>[_<race>[_<class>]].tres
    battle_rules.gd      turn order, move range, reachability, attack ranges, Kaito's roster size
    species_db.gd        loads data/species/*.tres
  actors/                hero.gd (8-way attack hitboxes, Q/E/F skills), companion.gd (trail follow, bond refusals),
                         wild_popple.gd (roaming AI, downed state), projectile.gd (orb, ember arc + burst),
                         skill_fx.gd (lit-pixel skill effects), trail.gd, fx.gd,
                         sheet_loader.gd (SpriteFrames from sheet JSON, 8-direction + mirror resolver, gameplay
                         hints), vfx.gd (v5 slash arcs, orb / trail / impact, hit spark, dust), skill_zone.gd,
                         resonance_accent.gd
  world/world.gd         Suiren docks runtime: spawns, camera, gate, menus, Light Contract, exploration, respawns
  battle/                dojo_entrance.gd (candlelit hall, Kaito's lines, pick up to 6), tactics_battle.gd (side panel,
                         action strip, targets, tooltip, banner, hit-stop, victory card, AI), battle_unit.gd (SP, statuses)
  ui/                    title (Continue / New Game), intro (opening + hero pick), hud (cooldown rings, XP bar,
                         level-up cards), menus.gd (Popple Scroll, bag, pause), contract_panel.gd, levelup_card.gd,
                         skill_icon.gd, touch overlay, ui_theme.gd (pixel font, palette)
scenes/world/suiren_docks.tscn   TileMapLayers (Water / Ground / ShoreAndDeco), y-sorted props, PointLight2D
                                 lanterns, CanvasModulate dusk tint, DojoGate Area2D, spawn markers
scenes/battle/{dojo_entrance,tactics_battle}.tscn, scenes/ui/{title,intro,hud,touch_controls}.tscn
data/skills/*.tres       hero skills: Rising Cut, Tide Guard, Banner Shout, Crescent Arc (Swordsman);
                         Ember Orb, Mist Step, Ink Bind, Spark Bolt (Wizard)
data/species/*.tres      77 species (25 popples-25 lines x 3 stages + Fox Kit), generated by tools/import_popples.gd
data/species/seed_species.json   hand-tuned entries (Froggle, Fox Kit) that override popples-25
data/popples_25.json     copy of farm/popples-25/popples-25.json
assets/sprites/v5/       v5 heroes (64x96 + 112x120 action cells) and VFX sheets, from sprites/v5 (in use)
assets/sprites/hero44/   44 px heroes (as in Phaser v4.1): idle/walk/run/roll + 8-way attack rows (tools/slice4.py)
assets/sprites/v4/       production sheets (sprites/v4): foxkit, p01-p06
assets/sprites/phaser-lane/   trainer Kaito (44 px) and Tsurupip the crane, from the Phaser lane
assets/fonts/            px.fnt (5x7 pixel font, baked outline) and px_ink.fnt, from tools/make_pixel_font.py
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
| `python3 tools/slice4.py` | Slices the hero sheets to 44 px, including the v0.2 attack rows (raw art in `assets_src/sprites-hf/v02-attack`). |
| `python3 tools/make_pixel_font.py` | Builds the BMFont pixel fonts in `assets/fonts/` from `tools/pixel_glyphs.py`. |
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
  - field feel (walk 75, a dodge roll with i-frames); v0.2 raises run to 158 px/s with quick acceleration
  - wild HP x0.4 in the field
- **Elements** use the popples-25 set (Water, Fire, Plant, Earth, Wind, Lightning, Frost, Light, Shadow). The chart in `elements.gd` is a **proposal**. Older names (Tide, Ember and so on) still import.

## Status: what is stubbed

- **Placeholders**
  - The opening story and the hero names (Ren, Mika) are placeholders, marked in `scripts/ui/intro.gd` and `game_state.gd`. Jerome writes the real ones.
  - Fox Kit stages 2-3 have no names yet [TBD: design].
  - Stage 2-3 Popples from popples-25 have no sprites. Their stats are role defaults scaled by stage, as a proposal.
  - Any species without a sheet falls back to a recoloured Fox Kit, marked `TODO(art)`.
- **Tactics**
  - Statuses are in: guard (half damage and a counter), Banner Shout (+30% for 2 turns), Ink Bind (no move next turn) and Ember splash.
  - Not yet: push-a-front lanes, height, terrain or bond combos. The board is 8x4 and flat.
- **World**
  - One map, built from the 16 px Hunto tileset at 2x.
  - The dojo is a house prop with a gate trigger into the entrance scene.
  - No audio yet.
- **Wild AI** is simple: it wanders, chases, lunges, and is downed at 15% HP.

## License

All rights reserved, Make Believe. See `LICENSE`.
