# v0.6 lane: races, class paths, class and race looks

Branch `claude/project-thread-0hqhdq` (cut from `test` 9f06f66). Built by a team of one analyzer and two workers, compiled here. All names below are working names until the owner confirms them.

## What is new
- **Race action sets.** Each race has one active skill (a normal card on the skill board, equip to Q / E / F) and one passive. Data: `data/race_actions.json`, `data/skills/race_*.tres`. Rules: `scripts/core/race_actions.gd`, `race_action_state.gd`.
  - Hunfolk: Hearth Call / First Friend. Sagiri: Still Watch / Long Sight. Rillkin: Slipstream / Shipmates. Iwabe: Stone Root / Steady. Yomayu: Rekindle / Lamplight.
- **Race and Popple interaction.** `scripts/core/race_popple.gd`: `kinship` (kin, friendly, neutral), `greeting`, `command_bonus`, `mount_bond_mult`, `summary`. Exposed and tested, not yet wired into wild Popples or the contract timer (those files belong to other lanes).
- **Class path trees.** `data/class_paths.json` + `scripts/core/class_paths.gd` (`tree`, `check`, `available`, `next_steps`). `Game.class_ctx()`, `Game.open_branches()`, `Game.change_class(id)`. No UI calls them yet.
- **Seven skills with their own mechanic** instead of a reused one: javelin, thrust, knife, twin_spears, spear_volley, propel, iai_draw (`scripts/actors/skill_kinds_v06.gd`, maths in `scripts/core/skill_shapes.gd`).
- **Class visible on the hero.** Palette swap per class (`flash.gdshader` `swap_*`, off by default), a class kit overlay (weapon and hero piece, `scripts/actors/class_kit.gd`, `assets/sprites/v06/kits.png`), and swing effects for weapons the sheet does not draw.
- **Three look tiers** from hero level: 1 Clean-up (Lv 1), 2 Adventure refit (Lv 36), 3 Hero-forward (Lv 60). One place: `HeroVisual.look_tier(level)`, `look_tier_name`, `LOOK_TIER_LEVELS`. `HeroVisual.resolve(..., tier)` picks `<stem>_t<tier>.tres` when real tier sheets exist.
- **Race traits** drawn on the body (`scripts/actors/race_trait.gd`): Sagiri plumes, Rillkin ears and tail, Iwabe moss mantle, Yomayu antennae and wing cloak. The race tint now recolours skin only, so class colours survive.
- **13 new effect kinds** in `SkillFX` and a Bond Stack aura on companions.

## Structure changes (patching notes)
- `SkillData` shape is unchanged. Seven skills changed `kind`; each keeps a `battle_fx` the battle already knows.
- `SkillProgress.extra_ids` adds the race card to every class board (one more card on the Scroll's skill board).
- `hero.gd`: one default arm in `cast_skill()`, one line in `setup()`, `_setup_tag()` hides the text tag when trait art exists.
- `game_state.gd`: `race_state`, two lines in `_process`, one multiply in `popple_attack_mult`, hooks in `create_character` / `from_dict`, four functions appended. Save version unchanged.
- All overlay anchors come from `data/visuals/v5_*_sockets.json`; generators in `assets_src/v06/` re-run on a new or taller sheet.
- Never re-run `tools/import_races_classes.gd` (it would drop the v0.4b path fields). New data comes from `tools/gen_v06_lane.py`.

## Known limits
- The hero sheets still have a sword (boy) and hat and lantern staff (girl) drawn in, and the body still plays the sword swing. Kits and colours are a stopgap until class sheets are drawn.
- Race height and width differences need real sheets. Race traits are a first pass.
- Creation, title and battle show tier 1 colours until those screens pass a tier.
- No UI yet for changing class or for the race and Popple greeting rules.
- `flash.gdshader` has always multiplied the texture colour twice (sprites draw darker than the art). Left as is.

## Checks
- `godot --headless --path . --script res://tests/core/test_core.gd`: failures 0 (86 new checks in `tests/core/v06_lane_checks.gd`).
- `godot --headless --path . res://tests/save/test_save.tscn`: failures 0.
- Screenshots: `xvfb-run -a godot --path . --resolution 960x540 --script res://tests/shots/shots_v06.gd -- OUTDIR look` (and `fx`).

## Patch v0.6.1: race sheets as playable characters
- **Real sheets per race.** `assets/sprites/v061/<hero>-<race>.png` (+ `-action`, json, sockets) for Sagiri, Rillkin, Iwabe and Yomayu, boy and girl, in the v5 frame layout. Built by `python3 assets_src/v061_races/build.py [race]` from the v5 frames (body reshape, race skin and hair ramps, parts drawn per facing). The build checks layout, hard alpha, clothing colours and the feet line, and drops a race that fails.
- **Sizes.** Sagiri about 1.2x tall (106 px), Rillkin 0.72x (63 px, same proportions, not a big head), Iwabe broader with a straw and moss mantle, Yomayu with antennae, ruff and wing cloak. Cells grow per sheet; everything aligns on the feet.
- **In the game.** `python3 tools/gen_race_sets.py` writes `data/visuals/v5_<hero>_<race>.tres` and sockets. `HeroVisual.resolve` picks them up, so the race shows in the world, battle, dojo, bag and the creation screen (the big preview got a hook in `creation.gd`, marked `# v0.6.1 races`). `SpriteSet.traits_baked` turns off the old trait overlay and tint. Class colours, kits and look tiers still apply (clothing colours are kept exact).
- **Fallback.** A race with no sheet still uses the tint and trait overlay, so races can ship one at a time. Saves are unchanged.
- **Stand-in still.** Costumes are the Hunfolk cut for every race; roll frames are recolours; kits are Hunfolk sized (too big on Rillkin); mounts show a Hunfolk rider; battle and creation show tier 1 colours; the Iwabe creation preview overlaps the race rows by about 8 px in portrait.
- **Checks.** Core and save suites: failures 0. `shots_v06.gd -- OUTDIR races` at 960x540 and 540x960: 320 shots each, no script errors.

## Patch v0.6.1, slice 2: roll frames, first costume cuts, race riders
- **Roll frames per race** (`assets_src/v061_races/roll.py`, `roll_pose.json`): race-sized, race parts follow the roll; no size pop between roll and idle.
- **Costume cuts kept:** Sagiri obi with a knot and trim hems; Rillkin fur dome (no headband) with a woven basket pack (boy) and a net bag (girl); headband tails cut on Yomayu and Iwabe boys; brim reshaped on Yomayu and Iwabe girls. Each cut has a switch in `assets_src/v061_races/cuts.py`.
- **Costume cuts tried and switched off** (read as flat boxes): Yomayu robe panels, Iwabe hakama for both heroes. Full race outfits need drawn art, not this reshaping pipeline.
- **Race riders on mounts:** 24 sheets in `assets/sprites/v061/mounts/` (4 races x 2 heroes x Akarima, Whalesy, Kazetsuru), listed in `data/visuals/race_riders.json`, resolved by `HeroVisual.rider_sheet()` from one marked block in `scripts/actors/mount.gd`; falls back to the Hunfolk rider. Draft quality: head, skin, hair and race parts change; the body and seat stay as painted. The Rillkin rider is human sized (stand-in). Riders show no class colours (true for Hunfolk too).
- **Creation screen, portrait:** the big preview no longer overlaps the race rows or the title for the larger races (`creation.gd`, marked block).
- **Checks:** core and save suites failures 0; `shots_v06.gd` `races` and `races_create` at 960x540 and 540x960, 510 shots each, no script errors.

## Patch v0.6.2: class weapons on the hero (Jerome's combat and animation notes, Dec 7)
- **Weapon sets** (`assets/sprites/v062/<hero>-<weapon>.png` + `-action`, built by `python3 assets_src/v062_weapons/build.py`): sword, spear, bow, staff and knife for boy and girl. The weapon is drawn on the body: on the back or sheathed while idle, walking and running, with `draw`, `ready` and weapon attack rows (spear `thrust1/thrust2/sweep`, bow `aim/fire/fire2`, staff `cast/throw`, knife `stab1/stab2/whistle`, sword `slash1/slash2/rising`).
- **Behaviour** (`scripts/actors/weapon_state.gd`, `scripts/core/weapon_sets.gd`): the hero starts sheathed, the first attack draws the weapon (0.2 s), a ready stance replaces idle while armed, and the weapon is put away after 4 s without fighting.
- **Chains** added to `data/action_kits.json`: `sword_master_spear` (two thrusts and a sweep, long narrow reach, no sword arc), `sword_master_bow` (aim, fire a real arrow, quick second shot; hold to aim), `light_bearer` (the staff orb combo, now on both heroes), `beast_tamer` (two stabs, then a whistle that sends the party Popples in). `default_slash` and `sword_master_sword` are unchanged.
- **Looks:** the girl Sword Master carries and swings a sword; the boy Light Bearer carries a lantern staff; Beast Tamer has a charm sash, cord and reverse-grip knife. The floating weapon overlay is off for classes with a weapon set. Branch classes fall back by weapon (`data/visuals/class_weapons.json`, written by `tools/gen_weapon_sets.py`).
- **Hooks in the live combat lane's file** `scripts/actors/hero.gd`, six small blocks marked `# v0.6.2 class weapons` (a `_wstate` var; `setup`, `_idle`, `_start_attack`, `_start_kit_attack`, `_update_kit_attack`). Nothing changes when no weapon set is active. No save change.
- **Capture tool:** `tools/capture/anim_capture.gd` + `tools/capture/mkgif.py` record the class reels (move, combo, dodge, skills) from the real game.
- **Draft status.** All sets are drafts made by re-posing the v5 frames in code. Known: the boy keeps his hip sword in walk, roll and hurt frames in every set; rolls do not show the new weapon; the girl's staff erase leaves a few specks and her run reuses the walk cycle; the girl Light Bearer still holds the staff in hand (no back carry); non-human races keep their race sheet with the older overlay weapon.
- **Checks:** core and save suites failures 0; `races` shots clean at 960x540.

## Patch v0.6.3: race x class lock (Jerome, Dec 7 2026, 12:56 PM ET)

Final lineup for the three starting classes: Hunfolk take all three; Sagiri take Sword Master only; Rillkin take
Beast Tamer, plus the new Mechanic class when it exists (Rillkin only); Iwabe take Light Bearer only; Yomayu take
Light Bearer only.

- `ClassRules.RACE_PATHS` and `ClassRules.path_open(race, path)`; `can_take`, `affinity` and `valid_classes` refuse
  the starting classes of a closed path (output 0).
- The lock covers the starting classes (tier "path"). Branch and advanced classes keep their old race lists until
  the advanced class review, so a race's old default start class (Tinker, Archer, Brawler, Tender) still loads.
- Creation: the race row and card name the allowed classes; a closed path row reads "NOT FOR <RACE>" and cannot be
  confirmed; the cursor starts on an open path. Hooks marked `# v0.6.3 race lock`.
- Saves: no format change. A save holding a now closed start class (for example a Rillkin Sword Master) loads as
  the race's default class (`GameState.reset_run`, existing behaviour).
- Mechanic has no class data yet; "mechanic" is already in the Rillkin list so it opens when the data lands.

## Patch v0.6.3: race sprites in the game (concept-cut art, assets/sprites/v063)
- **Sets.** `python3 tools/gen_weapon_sets.py` now reads `assets/sprites/v063/manifest.json` first and writes
  `data/visuals/v5_<hero>_<race>_w_<weapon>.tres` (12 sets: Sagiri sword / spear / bow, Rillkin knife, Iwabe staff,
  Yomayu staff, boy and girl) with `SpriteSet.art_final = true`. Native pixels (pixel_scale 0.5, the art stays 1.25x
  the Hunfolk scale), per-sheet cells and anchors from the json (feet aligned by SheetLoader), height_px =
  target_height x 44 / 78. No sockets, no class_looks entry, no v5 action fallback. `class_weapons.json` gets
  `race_weapons` {race: {weapons, default}}.
- **Resolve.** `HeroVisual.resolve` returns `race_art()` first for a non-Hunfolk race: the class's weapon if the race
  has it, else the race default (Sagiri sword, Rillkin knife, Iwabe / Yomayu staff), so old branch classes (tinker,
  archer, tender, brawler ...) also wear the race art. Drawn as is: no palette swap, tint or tier variant; HeroLook
  adds no ClassKit / RaceTrait overlay. The set's weapon picks the fight (WeaponState, unchanged). Hunfolk unchanged.
- **Body scale.** `HeroVisual.body_scale(set)` (height_px / 44, 1.0 for any other set) moves the shadow, the
  resonance accent height, the orb and arrow launch point and height, the sword trail chest and the slash VFX.
  A missing anim ends on the set's own first attack row, then ready / idle (`Hero._anim`).
- **Hooks** marked `# v0.6.3 race sprites`: hero.gd (setup, _anim, orb launch, two VFX.slash calls), hero_look.gd,
  hero_visual.gd, weapon_sets.gd, weapon_state.gd, sword_trail.gd, vfx.gd. No save change.
- **Capture.** `tools/capture/film.sh OUT classes heroes reels races` (races: hunfolk | all | list) films
  `race-<race>-<class>-<move|combo|ability>-<hero>`; `ability` = the race active twice, then the class Q skill.
- **Colour.** flash.gdshader and lit_sprite.gdshader multiply the texture by COLOR, which already holds the texture,
  so every sprite draws its colours squared (the shipped v5 look). Final race art sets a new `tex_once` uniform
  (HeroVisual.apply_tint) and draws its sheet colours once; Hero sets gentler lit parameters for it each frame
  (HeroVisual.race_lit_params: the key light adds at most ~5%). Measured with `tools/capture/color_probe.gd`
  (Yomayu girl, day): mean |diff| vs the sheet 23/34/41 -> 5/1/2 (0..255), saturation 0.65 -> 0.44 (sheet 0.43).
- **Projectiles.** Arrows and orbs from final race art sink from the hand to the target's body centre.
- **Not done.** Mount riders still use the v061 rider sheets (the v063 art has no seated pose).

### v0.6.3 follow-up: readability and download size (integrator review, Dec 7)
- Race art read pale beside the Hunfolk hero at dusk. `assets_src/v063_races/punch.py` is now the last build
  step: more saturation and contrast, a near-black plum outline grown one pixel outward so it survives the
  half-size draw. `HeroVisual.race_lit_params` gives final race art a brighter light response.
- Removed from the build: the v0.6.1 race sheets and their sets (`assets/sprites/v061/{boy,girl}-*`,
  `data/visuals/v5_<hero>_<race>.tres`) and the v0.6.2 race x weapon drafts (`assets/sprites/v062/*-<race>*`).
  About 14 MB of sprites. Kept: `assets/sprites/v061/mounts` (race riders still use them) and the ten Hunfolk
  weapon sets. A race with no final art would fall back to the tinted Hunfolk sheet; all four races have final art.
