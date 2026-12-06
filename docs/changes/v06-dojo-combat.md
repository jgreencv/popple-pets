# v0.6 dojo combat (dojo farm, developer)

Spec: `farm/combat/DOJO-COMBAT-v0.6.md`. Jerome (Dec 5): Dofus + FFTA feel, smoother transitions and actions.

## What changed
- **Data-driven dojos.** `Game.enter_dojo(id)` loads `data/dojos/<id>.json` (falls back to `_sample.json` when the
  file is missing, so the Suiren gate always opens). `start_battle(&"dojo_trial_1")` forwards to `enter_dojo("tide")`.
  An `"kind": "encounter"` file skips the hall. Floors: entrance (lines, team size, floor ladder) > trainer floors >
  master. Victory card: **Next floor** (heal 30%, KO back at 30%) or **Rest outside**. Flags `dojo_<id>_f<n>`, badge
  appended once to `dojos_beaten`, `request_dream("dojo")` kept. Badge held = master rematch at half rewards.
- **Rules** (`scripts/core/tactics_rules.gd`, numbers in `data/dojos/_rules.json`): 6 AP / 3-5 MP spent in any order,
  Attack 3 AP, Brace at 3+ AP left, height 0-3 (climb 1, drop 2, damage x0.8-1.3, +1 range and +/-5 hit from above),
  tackle, line of sight (hatched cells), terrain codes (embers, vents, lava, ice slides, pillars, snow, plates + chain,
  rods, clay, thorns, moss, rootstones), glyphs and traps, statuses (bosses halved, max 2 AP lost), move effects table,
  boss phases with the phase guard, summons (cap 3), wild guests.
- **Timed Light Contract in battle** (`scripts/core/battle_contract.gd`): a wild guest weakened to the shared line
  (`ContractWindow.weaken_at()`, 30%) opens a 2-hero-turn window (pips over it, ring of light, gold **CONTRACT nn%**
  button, key C / pad X). The chance is `ContractWindow.chance()` (calm floor 60%, quick offer on the first turn,
  retries, a save's first contracts, low Essence); a missed window or a failed offer leaves the guest at
  `ContractWindow.recover_frac()` and weakening it again reopens the window (at most 3 per guest). Only `turns` and
  `max_windows` are battle numbers (`_rules.json`). `apply_result` is still a copy of the panel's result code (now
  with `Game.award_contract_xp`): `test` has no shared `Game.complete_contract` yet. `contract.gd` and
  `contract_window.gd` are not edited.
- **Presentation** (`scripts/battle/battle_board.gd`): the map is a tilted diorama (top, front and left cliff faces per
  level, a slab under it). Draw layers for the lighting farm: plinth, ground (per row), marks (per row), units (per row
  z). Battle-enter (rows drop in, units pop, camera eases out, title card), floor-to-floor transition, cell-by-cell
  walks with a hop on height changes, slides, melee lunge + target recoil, misses dodge, camera eases, phase beat
  (zoom, flash, banner). Actions stay under ~0.5 s; F2 / `?auto=1` finishes a fight.
- **Inputs**: blue cells show by themselves, path + "MP n" on hover, quick attack (tap an enemy twice), END is a
  thumb-sized button (E, pad Start), tap snapping and unit-body picking, lock mark when tackled. Touch reads the
  emulated mouse only (a tap no longer counts twice; this also fixes the entrance pick toggling twice).

## Tests
- `tests/core/test_core.gd` `_v06_dojo_tests` (map, movement, sight, height, terrain, turn, phases, contract, run,
  validates every file in `data/dojos/`). `tests/save/test_save.gd` `_v06_dojo_save_tests`.
- Shots: `dojo` (960x540, keys + mouse) and `mobile_dojo` (540x960, single taps + one landscape shot).
  `mobile_battle` loop raised from 8 to 16 turns (AP/MP turns close in more slowly).

## Shared-file edits (marked `# v0.6 dojo`)
`scripts/autoload/game_state.gd` (enter_dojo, ensure_dojo_run, battle_toast / take_battle_toast, the dojo_trial_1
forward), `scripts/world/world.gd` (one toast line), `tests/core/test_core.gd`, `tests/save/test_save.gd`,
`tests/shots/shots.gd`.

## Compile pass (merged with the designer's data on `test` c406297)
- **Levels follow the map.** `DojoRun.scaled_level()` maps each file's level band onto
  `Progression.dojo_level(town)` .. `dojo_level(town, true)` (Suiren 2-3, Kirimori 6-7, Hanyao 16-17, town 10
  22-23), so the designer's shape is kept and `data/progression.json` owns the numbers. First dojo: boss HP x1.4,
  master HP x1.15 (were 1.8 / 1.3).
- **XP.** A first-clear floor pays `Game.award_dojo_floor_xp(town_index, boss)`; the data's `xp_bonus` and the old
  `DOJO_WIN_BONUS` are not used by the battle. A held contract pays `Game.award_contract_xp`.
- **Music.** Trainer floors call `Music.play_for_battle("dojo_floor")`; the master floor keeps the scene default.
- **Designer schema now supported:** hazard `alternate` (rods take turns, back half / front half), a hazard timer on
  `S` (timed rootstone rise), event `behavior: rod_hop`, `move_effect` fields `shape: line` + `length`, `range_bonus`,
  `chain_plates`, `glyph`; unit `partner`, buff target `partners`, buff `brace`, phase `or: partner_down` (partners
  only when a stage marks any), unit `hp_frac`, top-level `hints` (tutorial log lines), `stages[].tip` (under the
  floor ladder in the hall). An encounter with only wild guests ends when the guest has joined or fled.
- **Fixes:** F2 pressed during an action no longer leaves the turn stuck in auto; a phase fired outside an action
  (hazard, burn, counter, a partner falling) plays before the next turn; open windows close if the hero falls (the
  guest no longer cowers forever); the floor flag and badge are saved the moment a floor is cleared; hit-stop
  restores the previous time scale and never outlives the scene; the result card of a LEAVE-only card no longer
  says "Esc: rest".
- **Auto-play check:** `... shots.gd -- OUTDIR dojo_auto [dojo_id] [level_plus]` and `mobile_dojo_auto` (540x960,
  touch) play a dojo from the hall to the badge on auto-battle and print `DOJO_AUTO` lines. In auto mode the
  player's side offers a contract as soon as a window is open.
- `data/regions.json`: the four dojos carry the v0.6 names and elements, all `built`.

## Pass 2 (Dec 5, after merging `test` at 21a9e2f: live combat pass 1, Lighting, story slices 1-2)
- **Merge.** `tactics_battle.gd` keeps the v0.6 rewrite; `test_core.gd` and `shots.gd` keep both sides' tests and
  scenarios (`_v06_dojo_tests`, the live-combat plug-ins, `_v06_lighting_tests`; `dojo*`, `lc_*`, `lighting*`).
- **Lighting** (all calls in the new `scripts/battle/battle_lights.gd`, no raw PointLight2D): `Lighting.attach(self,
  "dojo_<element>", {camera})` with four additive moods in `data/lighting.json` (`dojo_fire`, `dojo_frost`,
  `dojo_lightning`, `dojo_plant`; earth uses the plant mood; fallback `dojo_interior`); `Lighting.light_actors` on the
  units; stone lanterns at the board corners through `Lighting.add_light` (2 on a trainer floor, 4 on the master's);
  up to 3 low-priority glows on rods, lava, vents, pillars and moss; `Lighting.hit_flash` per hit in the move's
  element; `Lighting.spell_light` on projectiles; vents flash; a rod discharge pulses the rod glows and lanterns and
  double-flickers the plates; a phase break dips to `battle_spell` and flares the lanterns. Unlit: the board's marks
  layer (`BattleBoard.mark_nodes()`), HP bars, and the FX root (moved onto Lighting's FX overlay).
- **Story.** `TownBeats.play_dojo(self, id, "pre", cb)` after the master floor's intro (not on a rematch) and
  `"post"` after a master win, before the seal card / save / dream / return. One tap or Space per line, SKIP button
  or Esc; `?auto=1` skips by itself, a player on AUTO still reads it.
- **Balance.** `_rules.json` `"ai"`: `enemy_focus` 0.7 (a trainer's unit hits the weakest target in reach on 70% of
  its turns, else the nearest), `auto_tea_below` 0.35 (auto-battle drinks Healing Tea). A dojo may carry
  `"floor": {"heal", "revive"}` (`DojoRun.rest_between`); the Rootstone Lantern Dojo rests 50% / 40%.
  Data: tide (Brazier Walk without the Kindlit, master HP x1.0, 1 Kinpip in phase 2), kiln_court master floor (boss
  x1.5, master x1.15, 1 Prickit in phase 2), lantern_river (lighter floors 1-3, boss x1.5, partner x1.2, master
  x1.15, 1 Mossbit in phase 2, +1 AP in phase 3). Numbers and the visit table: DOJO-COMBAT-v0.6.md section 8.4.
- **Harness.** `dojo_auto [id] [level_plus] [master | f<n> | all] [base | new]`: the team evolves to stage 2 two
  levels past the stage's level (`base` keeps first forms, `new` is a new run's small team); the scenarios read and
  skip the story beats by keys and by taps; `--headless --fixed-fps 30` plays a dojo in seconds for balance batches.
- **Tests.** `_v06_dojo_tests` adds the per-dojo rest, the AI numbers, each dojo's element mood and story lines.

## Open
- Balance: tuned on auto-battle at the map level (pass 2). Still wanted: one hand-played run per dojo. Dojo 4 expects
  a team with its first evolutions; a first-forms team at Lv 23-24 needs more than 3 visits.
- Master names differ between the story file (Old Nami, Abbot Hakue, Forgemistress Raika, Elder Moku) and the dojo
  data (Kaito, Abbess Mifuyu, Kilnmaster Hibana, Warden Iwane): Jerome picks, then a data rename on one side.
- Systems lane: a shared `Game.complete_contract` (then drop `BattleContract.apply_result`).
- `scripts/ui/menus.gd` and `scripts/core/story_act1.gd` still say "Tide Dojo" (navigation / story farms).
- Not built: `boulder_roll`-style lines hit foes only (no ally damage); the wild guest's level is scaled with the
  roster; master sprites are the trainer sheet; most Popples without a sheet use the tinted stand-in.
- Art: terrain is procedural (lit as flat tops: no normal maps for the board); the corner lanterns are drawn in code.
