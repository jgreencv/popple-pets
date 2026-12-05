# v0.6 story farm: Act 1 opening and the Suiren chain

Branch `claude/project-thread-pysf07`. Words live in `data/story/act1.json` and `data/dream_keep.json` (DESIGN lane);
code reads them through `StoryScript` and `StoryAct1`.

## Play order
1. **Title**: CONTINUE / NEW GAME / **SKIP TUTORIAL** (`Game.new_game(true)`). Single tap, keys, pad.
2. **The light cutscene** (`scripts/ui/intro.gd`, `opening.light`): 3-5 lines, under 30 s. One-tap SKIP or Esc.
3. **Choose yourself** in the same scene: hero (HeroPick) > name (NameEntry, default Zeke / Mika, presets,
   on-screen keyboard only on a tap) > race, path, weapon (CreationPanel). With SKIP TUTORIAL: straight to the
   Suiren docks after this, Froggle contracted (`Game.apply_tutorial_skip`).
4. **Home town** (`scripts/story/home_town.gd`, `opening.home`): a dusk street drawn in code. Walk with A/D or the
   stick, or tap the street; tap a friend (or Space) to talk. Each friend holds up a handheld (`HandheldCard`)
   showing the game "Popple". Then the lit door. Buttons: SKIP > (ends a talk, else the scene) and SKIP TUTORIAL.
   Sets `act1_home_done`.
5. **Log in and play, that night** (`scripts/story/login_night.gd`, `opening.login`, `opening.night`): the retro
   POPPLE login card with the tamer name; LOG IN (one tap / Enter / pad A); play lines over a dock town on the
   monitor; the room goes dark; the blue star leaves the screen. Then `Game.dream_pending = "crossing"`.
6. **Pale Keep crossing** (`scripts/dream/pale_keep.gd`): a plain visit now (creation moved out). Lines plus any
   `after_lines`, then the docks. Sets `act1_crossed`. Skip (one tap) wakes you at once.
7. **Wake on the Suiren docks** (`StoryDirector`): wake lines + `tutorial.intro_lines`, sets `act1_woke`.
8. **Froggle Light Contract tutorial** (`scripts/story/froggle_tutorial.gd`): a Froggle (level `tutorial.level`)
   at the `froggle` marker; a step card (approach > weaken > offer > confirm) worded for touch or keys; it uses the
   normal contract flow (world Space/ACT > ContractPanel). Cannot be lost: it hops back if it slips away; a failed
   offer refunds the Essence. Knowledge of Froggle starts full ("your friends told you"). Sets `act1_froggle`.
   Packs and the mount tip card wait until it is done.
9. **Explore Suiren**: talk to the Lantern Keeper (`act1_talked`), call a mount (`act1_mounted`), walk to the three
   lantern marks (`scripts/story/suiren_spots.gd`; `act1_spot_bridge|house|dojo`, then `act1_explored`).
   The goal line shows `GOAL 4/5  Look around Suiren 2/3`.
10. **The Hollows** (`scripts/story/hollows_encounter.gd`): at the `hollows` marker three masked Binders (code
    stand-ins after the design sheet) hold a small Popple on a violet thread. Walk up: `before` lines; three grey
    Hollow Popples fight (they dissolve instead of going down for a contract); `after` lines while a black boat with
    one violet lantern slides away (Ren, seen only). Sets `act1_hollows_met` + `act1_ren_suiren_boat`; the
    road-open card shows once (`act1_scene2_open`) and saves.
11. **Towns and dojos** (hooks, see below): arrival beat once per town, dojo pre/post lines once, Ren's barge after
    dojo 4. Journey tab: `StoryAct1.journey_rows`.

## Flags (Game.flags strings)
`act1_tutorial_skipped, act1_home_done, act1_crossed, act1_woke, act1_froggle, act1_talked, act1_mounted,
act1_spot_<bridge|house|dojo>, act1_explored, act1_hollows_met, act1_scene2_open, act1_arrive_<town>,
act1_dojo_pre_<dojo>, act1_dojo_post_<dojo>, act1_ren_<id>`.

## Saves
- `hero_name` is saved additively (`""` = the default Zeke / Mika). Read it with `Game.hero_name()` (a method).
- No SAVE_VERSION bump. A save without the `hero_name` key (v0.5 and older) runs `StoryAct1.migrate_flags`: it
  gets `skip_flags()` (tutorial done; Froggle was a starter there), and a save that had `act1_scene2_open` also gets
  the rest of the chain with the road open. Tested in `tests/save/test_save.gd` (v0.5 fixtures) and core tests.

## Hooks for other farms
- `StoryAct1.road_open(flags)`: true after the Hollows (or a v0.5 scene 2). Environment: each exit from Suiren checks
  it; when false call `world.story.say_road_closed()` and stop.
- `StoryAct1.in_tutorial(flags)`: true until `act1_froggle` (hold back packs, random dreams, hints).
- `StoryDirector.attach(world, hero, area_id, spawn)`: one line per `area_*.gd`; plays the arrival beat once.
- `StoryMarkers` (environment): a Node2D in `suiren_docks.tscn` with Marker2D children `froggle, spot_bridge,
  spot_house, spot_dojo, hollows, north_gate`. Until it exists `StoryDirector.FALLBACK` positions are used.
- Dojo farm: `TownBeats.play_dojo(self, dojo_id, "pre", cb)` before the master fight and `"post"` after a win (plays
  once, sets the flags; dojo 4 post adds Ren's barge). Or `StoryTalk.play(host, lines, cb)` with
  `StoryScript.dojo_lines(...)`.
- Systems (requested, used when present): `WildPopple.tutorial` / `WildPopple.hollow` vars, `ContractPanel.is_open()`,
  `ContractPanel.open(w, {tutorial = true})` (the world opens the panel today, so the story cannot pass opts yet).
- Music (used if the autoload exists): `Music.play("home_town" | "login_night" | "hollows")`.

## Shared-file edits (all marked `v06-story`)
- `scripts/autoload/game_state.gd`: from_dict migration block (plus the WIP's hero name / skip tutorial block).
- `scripts/world/world.gd`: packs wait during the tutorial and the Hollows run-in; the mount tip waits for the tutorial.
- `scripts/ui/menus.gd`: `_story_rows()` returns `StoryAct1.journey_rows(...)`.
- `scripts/ui/title.gd`: SKIP TUTORIAL row, the save summary shows the typed name.
- `scripts/ui/creation.gd`: `hero_label` (the typed name in the crumbs).
- `tests/core/test_core.gd`: `_v06_story_tests`, `_v06_story_data_tests` (replace `_v05_story_tests`).
- `tests/shots/shots.gd`: scenarios `opening, opening_portrait, skip_tutorial, froggle, froggle_touch, hollows,
  old_save` (`story` runs them all; `story_portrait` = the portrait opening).

## act1.json contract
See the analysis (farm/story/v06/ANALYSIS.md, section 4). `_v06_story_data_tests` checks it; missing Keep visits
and old crossing wording print `warn` lines rather than failing while the DESIGN lane edits.
