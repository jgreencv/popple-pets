# v0.6 systems lane: timed contract, evolutions for the 25, levels

Item 4 (classes visible) was dropped from this lane by the coordinator. Nothing was built for it and
`hero_visual.gd`, the class data and the hero sprite pipeline are untouched.

## 1. Timed Light Contract window

- A wild Popple goes calm at 30% HP (`data/contract.json` `weaken_at`). A window of 8 to 12 seconds opens:
  9 s base, longer with knowledge of the species, race/gear affinity and team bond.
- On the Popple: a ring of 16 studs that drains, with the chance in the middle. It turns red and blinks in the
  last 3 seconds.
- On screen: one prompt card (`scripts/ui/contract_prompt.gd`) with a big OFFER CONTRACT button, the chance,
  a time bar and the lines that make up the chance. Out of reach it says "Go closer".
- One step to offer: Space / pad interact, one tap on the button, or one tap (or click) on the Popple.
  The old readout panel with a second confirm is skipped (`ContractPanel.offer_now`).
- The chance is never below 60% inside the window. Quick offers get +15%. The first three contracts of a save
  are 100%, 95%, 90%.
- If the window runs out, or the contract breaks, the Popple recovers some HP and fights on, or runs when it
  is far below the hero's level. Each retry on the same Popple adds +10% (up to +30%). The calm XP is paid once.
- Rules live in `scripts/core/contract_window.gd` (`ContractWindow`), numbers in `data/contract.json`.
- Fixed on the way: after the one-step offer the panel stayed "busy", so a second contract in the same
  session locked the hero. The offer now clears its own flag and always reports back to the world.

## 2. Evolutions for the first 25

- `data/evolutions.json` holds all 25 lines (75 forms): level, bond tier and one trigger per step, a new skill
  per stage, and the stand-in look. `tools/import_popples.gd` writes it into `data/species/*.tres`
  (rerun: `godot --headless --path . --script res://tools/import_popples.gd`).
- Stage 2 needs Lv 6 to 13 and bond tier 3. Stage 3 needs Lv 18 to 22 and bond tier 5.
- Every trigger now has a real source (`scripts/core/evo_rules.gd`, `EvoRules`):
  - `skill_uses`: the Popple uses its skill in the field (Froggle's `learned_rain_skill`: 6 uses of Drizzle Bop)
  - `calms`: wild Popples calmed while it is out
  - `harvest`: Harvest trips it came back from
  - `town`: arriving in a town with it out
  - `dojo`: a dojo seal
  - `contracts`: species contracted
  - `item`: a Harvest good, used up by the evolution
- Per-Popple progress is saved as an additive `counters` key. Old saves load unchanged.
- Stand-in look for forms without a sheet (`scripts/actors/popple_look.gd`, `PoppleLook`): the line's drawn
  form scaled 1.5x / 2x, a light element tint, and one code-drawn trait (puff, flame, orbit, ridge, spark, glow,
  sprout, lance). Used in the field, as companion, in tactics battles, the evolution scene and the contract card.
  A real sheet at `assets/sprites/v6/pNN-<form>.png` replaces the stand-in with no code change.
- Missing sheets are listed in `farm/art-style/v06/MISSING-EVOLUTION-SHEETS.md` (68 of 75 forms).
- Scroll > Bond: a row under each Popple shows its line and "Next X: 2 of 3 done". One tap (or J) opens the
  line card (`scripts/ui/evo_line_card.gd`): the three forms and a checklist with progress.
  The Bond list now pages in landscape ("v more"), since it grew.
- A toast fires the moment a trigger is earned, then "X can evolve! Scroll > Bond".

## 3. Levels

- A new run starts at Lv 1 (hero and starters). Old saves without a level keep the old default of 5.
- `data/progression.json` + `scripts/core/progression.gd`. Curve unchanged: `floor(12 L^1.5 + 20)` XP per level.
- Town levels (regions.json order): 1, 3, 5, 8, 10, 12, 15, 17, 19, 21. Lv 1 to 22 costs 10,696 XP.
- XP sources: fights (calm XP), contracts (+50% for a new species), dojo floors and clears, Harvest returns
  (paid by minutes away; the hero gets a 20% share), story beats (once each).
- A simulated Act 1 (6 fights per town plus contracts, dojos, story, harvest) ends each town at hero level
  4, 6, 9, 11, 13, 15, 18, 19, 21, 24. The test accepts 20 to 24 at the end.
- Level-up card: stat gains, new skills, and now "Next skill: X at Lv N" (hero) or the next form and what it
  needs (Popple). A toast also names who levelled.

## Harvest with levels

Checked end to end in `tests/save/test_save.gd`: dispatch, save/load, collect. Workers gain XP on return, the hero
gets a share, and the trip counts toward Harvest evolution triggers. Nothing found broken. One addition was needed:
`Game.harvest_collect` now reads the trip's duration before collecting, so XP can be paid by time away.

## For the other lanes

- WORLD: `Progression.area_level(town_index)` (1-based, Suiren = 1) is the level wild Popples and trainers should
  be around; `Progression.wild_level(town_index, randf())` rolls one. Set the scene meta `town_id`
  (regions.json id) or call `Game.evo_visit(town_id)` on arrival. That sets `Game.town_index` and marks the
  "town" evolution triggers. Without it a scene counts as Suiren.
- DOJO: call `Game.award_dojo_floor_xp(town_index, boss)` when a floor is cleared. Use
  `Progression.dojo_level(town_index, boss)` for enemy levels. The tactics battle still pays the old
  `DOJO_WIN_BONUS`; it was left alone.
- STORY: call `Game.award_story_xp(town_index, beat_id)` when a beat ends (pays once per `beat_id`).

## Shared-file edits (all marked "v0.6 systems")

- `game_state.gd`: start level, evolve/announce sync, harvest XP, calm counter, level-up entry keys `evo` and
  `next_skill`, one appended block of helpers.
- `world.gd`: wild level by town, offer range, one-step offer, appended block (prompt, `calm_any`, tap on Popple).
- `menus.gd`: line row per Popple in Bond, `_evo_line_row`, Bond list paging in landscape.
- `hud.gd`: the old "Light Contract" prompt text is blanked while the prompt card exists.
- `tests/core/test_core.gd`, `tests/save/test_save.gd`: one new function each; the old Froggle test now uses Lv 6.
- `tests/shots/shots.gd`: `_start_contract` helper, scenarios `systems6` and `systems6_mobile`.

## Tests

- `godot --headless --path . --script res://tests/core/test_core.gd` : failures: 0
- `godot --headless --path . res://tests/save/test_save.tscn` : failures: 0
- `xvfb-run -a godot --path . --resolution 960x540 --script res://tests/shots/shots.gd -- <OUT> systems6` : 13 checks ok
- `xvfb-run -a godot --path . --resolution 540x960 --script res://tests/shots/shots.gd -- <OUT> systems6_mobile` :
  26 checks ok (portrait touch, then landscape touch)
- The old `ceremony` scenario still passes.

## Open

- Suiren dojo and trainer levels were tuned for a Lv 5 start. With the Lv 1 start they need the dojo lane's pass.
- Fox Kit has no designed stage 2 or 3; its line shows "?" and "not designed yet".
- Stage-2 stand-ins use a 1.5x scale, so their pixels are uneven. Tunable in `data/evolutions.json` `look.stage_scale`.
- The boy's default name in `game_state.gd` `HERO_NAMES` is still "Ren" (decision: Zeke). Left for the owner of
  that change.
- Scroll rows other than the new line row still need "tap twice" on touch (older behaviour, not changed here).
- Only Suiren exists as a scene, so "town" triggers for the other nine towns wait on the world lane.
