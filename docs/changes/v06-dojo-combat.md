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
- **Timed Light Contract in battle** (`scripts/core/battle_contract.gd`): a wild guest at <=35% opens a 2-hero-turn
  window (pips over it, ring of light, gold **CONTRACT nn%** button, key C / pad X), second chance at 15%, missed =
  back to 40%. Numbers read through one adapter (`BattleContract.numbers()`: `Contract.WINDOW` if the systems lane
  publishes it, else `_rules.json`). `apply_result` is a temporary copy of the panel's 12 lines, marked for removal.
  `contract.gd` is not edited.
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

## Open
- The designer's four dojo files: run the validation test and an F2 + manual pass on each master floor when they land.
- `data/regions.json` still names the old dojo elements (integrator).
- Systems lane: publish `Contract.WINDOW` and `Game.complete_contract` (then drop `BattleContract.apply_result`).
- Encounter tutorial hint lines (`encounter_froggle`) are not shown yet; `start_hp` on a wild unit is supported.
- Art: terrain is procedural, masters use the trainer sheet; dynamic lighting comes from the lighting farm.
