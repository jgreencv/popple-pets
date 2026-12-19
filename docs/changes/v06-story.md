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

## Compiler review (Dec 5)
Reviewed `9f06f66..HEAD` (DEV 5c61bfe, 5d7115f, 1848c63 + the DESIGN data). Fixes:

**Bugs**
- **SKIP TUTORIAL did not open the road.** It set only the tutorial flags, so a skipper still had to do the Keeper,
  mount, lantern marks and Hollows steps. Title row and the home-town button now add
  `StoryAct1.skip_tutorial_flags()` (whole Suiren chain + `act1_hollows_met`). `act1_scene2_open` is left out on
  purpose, so the road-open card shows once on the docks (it names the Hollows and Ren) and saves.
  `skip_flags()` (tutorial only) is unchanged: old-save migration and the quick-start test hooks still use it.
- **World talks had no SKIP.** `StoryDirector` talks (wake, tutorial lines, Keeper, Hollows before/after, town
  arrival, Ren) now show a one-tap `SKIP >` button for two lines or more; Esc / pad Start skips on keys. The
  talk's `done` still runs, so flags and the fight are never lost.
- **The Hollows run-in could lock the road for good.** `HollowsEncounter` used `director.say()`, which drops the
  call when another talk is up; `_done` (sets `act1_hollows_met`) then never ran. Both talks use `say_when_free`.
- **Ren's boat froze on the water** (its timer only ran in one phase, and the paused talk stopped it). It now
  slides away during the after lines and always leaves.
- **Hollow Popples were red, not grey**, under the dock lanterns (a dark modulate only). They use the wild sprite's
  own luminance recolor now. Their "is down. Space: Light Contract" toast is replaced by "The Hollow folds into mist".
- **Home town:** a second tap on SKIP / SKIP TUTORIAL during the fade changed scene twice (`Game.goto_scene` is not
  re-entrant). Guarded.
- **Pale Keep order:** an open visit (`first_contract`) could take a dojo clear's slot and push every dojo visit
  one dojo late, so `act_close` might never play. `DreamKeep.next_visit` now picks a gated visit whose need is
  met first; an unmet gate never blocks later visits; the four dojo visits also fire on `save` / `sleep` to catch up.
- **Login night:** "TAP LOG IN" stayed on screen after switching to keys. It follows the input mode now.
- **Portrait goal line** sat on top of the party line (and one row lower, on the toast). In portrait it is now
  right-aligned under the II / BAG / SCROLL row, without the "GOAL" word.
- Shots: scenarios run back to back left the tree paused after a world talk (test-only); `_story_window` unpauses.

**Design-to-dev integration**
- **Ren beat `lantern_hall`** (order 5, town_10): act1.json entry gets `requires_flag: act1_ren_lantern_barge`.
  `TownBeats.pending_ren(area_id, flags, hero, popple)` returns it; `StoryDirector` (attached to town_10) plays it
  once, sets `act1_ren_lantern_hall`, toasts "Skyship ticket received" and saves. The Journey tab shows the ticket
  only after it. `act_close` in dream_keep.json now also needs `requires_flag: act1_ren_lantern_hall`, so the order
  is: dojo 4 post lines + barge > Lantern Hall > the next rest plays `act_close`.
- **Tutorial wording** matches the real buttons: keys "Press Space, the Offer [Space] button", touch "Tap Offer".
- **Lore format** is a `[title, body]` array in both JSON files (the analysis said `{title, body}`); `DreamKeep.lore(id)`
  reads the array and tolerates a dictionary. Tested.
- Core tests: new checks in `_v06_story_tests` / `_v06_story_data_tests` (skip flags, Lantern Hall, Keep order,
  lore and line format, tutorial wording). The four new Keep visits are now required, not a warning.

**Hooks other farms must provide** (story works without them through fallbacks; each is used when present)
- **Environment**
  - `StoryMarkers` (Node2D) in `suiren_docks.tscn` with Marker2D children `froggle`, `spot_bridge`, `spot_house`,
    `spot_dojo`, `hollows`, `north_gate`. Until then `StoryDirector.FALLBACK` pixels are used (the boat and the
    Binders sit close to the pier there).
  - In town_10: optional `StoryMarkers/lantern_hall`. With it the Lantern Hall beat plays when the hero walks
    within 70 px; without it the beat plays as soon as town_10 loads after the barge.
  - One line per `area_*.gd`: `StoryDirector.attach(self, hero, "<area_id>", spawn)` (arrival beat once, goal line,
    Ren beats, road-open card).
  - Road gate: every exit from Suiren checks `StoryAct1.road_open(Game.flags)`; when false call
    `story.say_road_closed()` and stop. Nothing closes the road today.
- **Integrator (systems / actors)**
  - `WildPopple.tutorial := false` (no flee, no lunge, never slips away) and `WildPopple.hollow := false` (grey,
    no Essence, no XP, cannot be contracted, defeated instead of downed, no "is down" toast). Story sets both with
    `"tutorial" in w` / `"hollow" in w` checks.
  - `ContractPanel.is_open() -> bool` (story reads the private `_open` today) and
    `ContractPanel.open(w, opts := {})` with `opts.tutorial` (longer window, timeout restarts at no cost, the offer
    always holds). The world opens the panel, so `world._interact` must pass `{"tutorial": w.get_meta("story_tutorial", false)}`.
  - ContractPanel button label: "Offer  [Space]" on keys and "Offer" on touch (it shows `[Space]` on touch today;
    the tutorial text already says "Tap Offer").
  - `data/regions.json` still lists the old dojo elements (water, wind, fire, light) and `skyship_dock: hanyao`;
    act1.json uses fire, ice, lightning, leaf and earth, and hands the ticket over in town_10.
- **Dojo farm**
  - `TownBeats.play_dojo(self, dojo_id, "pre", cb)` before the master fight and `TownBeats.play_dojo(self, dojo_id,
    "post", cb)` after a win, then the existing `Game.request_dream("dojo")`. Dojo 4's post call plays Ren's barge
    and sets `act1_ren_lantern_barge`, which unlocks the Lantern Hall. Not called anywhere yet.

**Still open**
- `creation.gd` (class paths farm): in portrait "TAP TO CHOOSE, THEN NEXT" runs under the NEXT button; in landscape
  the path card's last line runs under the hero sprite.
- After SKIP TUTORIAL the mount tip card and the road-open card show together (the tip sits dimmed behind).
- The Pale Keep shows one Dusk Mantle figure for both heroes (v0.5 sheet).
- A save from the pause menu during the Froggle tutorial can still open the first Keep visit (`request_dream` does
  not read `StoryAct1.in_tutorial`).

## After merging test c406297
- Story XP: `StoryAct1.pays_xp(flag)` picks the beats that pay once through `Game.award_story_xp` (Froggle contract, the Hollows, town arrivals, Ren's beats, dojo wins); `StoryDirector._flag` and `TownBeats.play_dojo` call it.
- Hollows music: `Music.play_event("hollows")` at the run-in, `Music.resume()` when it ends.
- Froggle tutorial follows the one-step offer (`ContractPanel.offer_now`): the "confirm" step is now the contract circle being drawn; the prompts say Space / click (keys) and ACT / tap the Froggle (touch).
- Open for the integrator: the level-up card can sit on top of the story talk box right after the Froggle contract (portrait).

## Lit opening scenes (home town, login night)
- `home_town.gd` / `login_night.gd`: the street and the bedroom moved off the layer-10 CanvasLayer to a Node2D
  `Stage` under the scene root (same look and sizes from `Layout` at 960x540 and 540x960). The CanvasLayer keeps only
  the UI (talk box, SKIP / SKIP TUTORIAL, goal, hints, handheld card, login title / text / LOG IN), so it stays crisp
  and untinted. Taps still land on the full-rect UI catcher (`_on_tap`), keys and pad unchanged; flags and the public
  fields the shots read (`_cam`, `_ground`, `_friends_x`, `hero_x`, `talk`, `phase`, `_btn`) are the same.
- Home town Stage layers: Sky (unlit, screen-fixed) > Back (ridge) > Houses (parallax 0.6) + HouseGlow (unlit
  windows) > Street (scrolls) > StreetGlow (unlit door, home window, talk marks) > Actors (lit via
  `Lighting.light_actors`) > Front (lamp posts) > FrontGlow (unlit lamp heads).
  `Lighting.attach(self, &"dusk")`, one `street_lamp` per lamp at `(x, ground)`, one `window` per house and the home's
  upper window, and a warm `window` light at the door once both friends are talked to. Lights are rebuilt on a
  layout change. The fake lamp and door glow circles are gone.
- Login night Stage layers: Room (lit) > Glow (unlit window glass and screen) > Over (unlit star, flash, fades).
  `Lighting.attach(self, &"dusk")`, a `monitor` light on the desk below the screen, a cool `window` light at the rainy
  window, `Lighting.set_mood(&"night", 2.0)` at the "that night" beat, and a small light on the star as it leaves the
  screen. The layered screen-glow rings (faint banding) are gone.
- Both guard with `get_node_or_null("/root/Lighting")`: without the autoload the scenes run unlit.
- Windows and the room use the `pool` texture (the `window` texture's pane pattern read as spotlight cones on the
  side-view walls).
- Shots: `/mnt/project-files/popple-pets/farm/story/v06/shots/lit-*.png`.

## Story walk (Dec 5, on test 3a5b81c: 10 towns, 9 roads, 4 built dojos)
**Goal line per town.** The Suiren chain ("GOAL 2/5 Talk to the Lantern Keeper") showed in every town. Now
`StoryDirector.goal_text()` = `StoryAct1.area_goal_line(area_id, flags, contracts, dojos, dream_seen)` (pure):
Suiren shows the chain until the Hollows; every other area (and Suiren after) shows `StoryAct1.town_goal`, in order:
a pending Ren beat's `goal` (act1.json ren `lantern_hall`: "Visit the Lantern Hall") > the town's optional act1.json
`goal` string (`{town}` filled; overrides the lines below) > an unbeaten built dojo from regions.json ("Find the
dojo in <town>" until its pre lines played, then "Beat the <dojo name>") > after the ticket "Rest: the Pale Keep is
calling" (until `act_close` is seen) > "Head on to <next town>" (regions.json order; a road `road_a_b` points at
town b). Core tests: `_v06_story_goal_tests`.

**`story_walk` shots scenario** (`tests/shots/shots.gd`, 960x540 then 3 portrait arrivals at 540x960). Flags as
after the Hollows (`skip_tutorial_flags` + scene 2 open). Every move is a real exit: the hero is put in the forward
exit rect, `AreaRuntime` travels (`Game.travel`) like a road transition, Suiren > road_1_2 > town_2 > ... > town_10.
Checks per area: the arrival beat plays once and sets `act1_arrive_<town>` (Ashibe re-entered: no replay), the goal
line, the closed exits before the Frost Mist Temple (kirimori:east) and the Storm Kiln Court (hanyao:north), dojo
pre lines (once) > goal "Beat the ..." > badge added the way `TacticsBattle` adds it > post lines > the Keep visit it
queues (tide_cleared, mist_cleared, dora_line; none for dojo 4) > the town reloads with no replay. Dojo 4: post
lines end with Ren on the barge; back in town_10 the Lantern Hall plays, the ticket is handed over, the goal turns
to "Rest", and the next save queues `act_close`. Dojo fights are not driven: `TownBeats.play_dojo` is called on
the world with the tree paused (as in the battle scene).

**Layout.** The talk SKIP button (world talks and `StoryTalk`) sat in the screen's top-right corner, where the
environment's area-name banner and the level-up card come down on a town arrival; it now sits on the talk box's
top-right corner. The home town keeps it in the corner (`StoryTalk.skip_in_corner`): there the talk's tap catcher
covers the scene's own SKIP >, so the talk SKIP sits on top of it as before.

**Seen in the walk, other farms' side**
- Systems / environment: on arrival the level-up card (story XP for the arrival) and the area-name banner overlap
  in the top middle when the arrival talk is skipped quickly; at a closed exit (hanyao:north) the locked-text toast
  sits under both.
- Environment: town_9 (Sagihara) spawns the hero behind the pagoda (hidden in the arrival shot).
- Shots: a `SceneTree` script must not name `StoryTalk` (or other classes that use the autoloads) as a type: it
  compiles before the autoloads and the class stays broken for the run (`play_dojo` then failed in the shots only).

## Patch v0.6.1 (note 2): the Fox Kit is a gift
- The story path (New Game without SKIP TUTORIAL) wakes on the Suiren docks with no Popple: `Game.story_start_without_fox()` runs when creation ends. You weaken the Froggle yourself.
- Beat chosen: right after the Froggle Light Contract (the first goal of the Suiren chain), Suzu, the friend who explained Light Contracts in the home town, runs up the dock with a Fox Kit that "was waiting for you", gives it to you and heads north to find Ollo and Bram (so the later watchtower reunion still reads). Lines: act1.json `tutorial.fox_gift_lines` / `fox_gift_toast`. `Game.give_fox_gift()` adds it once and sets `act1_fox_gift`; the talk's SKIP still grants it.
- `create_character` still gives the fox, so SKIP TUTORIAL, quick starts and other farms' tests keep it. `StoryAct1.skip_flags()` now includes `act1_fox_gift`, so SKIP TUTORIAL and old saves (which keep their fox) count the gift as given.
- Tests: save tests for the empty start, the one-time gift, save/load, skip and old saves; the froggle shots check the fox joins after the contract.
