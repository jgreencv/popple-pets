# v0.5 structure changes

Each step from docs/ROADMAP-v0.5.md that changes the old structure is logged here, with the patch.

## Step 1: region data model (Dec 4)

- **New:** `data/regions.json` and `scripts/core/regions.gd` (`Regions`). Three regions: Hunto (playable), Hoshirai and Golden Reach (coming soon; names are proposals).
- **Changed:** Hunto goes from 3 dojos to **4** (Jerome, Dec 4): Tide (built), Mist Temple, Kiln Court, and Lantern River (proposed).
- **Save impact:** none. `Game.dojos_beaten` already stores dojo ids. A v5 save with `"tide"` reads as 1 of 4 badges. `SAVE_VERSION` stays at 5 until the Pale Keep adds new save fields.
- **Tests:** `_v05_regions_tests` in tests/core/test_core.gd.

## Step 10: Harvest Market v1 (Dec 5)

- **New:** `data/harvest.json` (sites per town, jobs with element affinities, goods with base prices, rarities, the Hunto market) and `scripts/core/harvest_rules.gd` (`HarvestRules`, pure, plus `HarvestRules.State`).
  - Hunto sites: Suiren fish weirs and reed beds, Kirimori tea terraces and berry and pumpkin patch, Hanyao kiln quarry, and for the unnamed town 7 an old cedar wood (logging allowed) and a firefly meadow.
  - Jobs: fire and earth mine, plant picks fruit and tea, water fishes, wind and bug catch insects. A Popple's own life skill (its field skill) adds +0.25. There is no Bug element, so `rules.bug_species` lists the bug species. Fliers and horses (`rules.no_work`: Akarima, Whalesy, Kazetsuru and every glide courier) never work.
  - Up to 3 Popples per site. Concurrent crews = `PoppleAffinity.harvest_slots` (3; Hunfolk 4). Trip = 2 x distance x 20 s + work time / (1 + 0.5 x affinity), slower with a low bond (`Contract.work_speed`).
  - Yield and rarity come from affinity, bond and knowledge. The haul is rolled at collect from a seed stored at dispatch, so a reload never re-rolls it. Workers gain +2 bond on return.
  - Market price = base x rarity (1 / 1.8 / 4) x region mult x (1 + bonus). The bonus is +35% for goods the region lists as scarce, and +60% for goods no site in that region yields (the cross-region rule; there's only one playable region so far).
- **Changed:** `data/regions.json`: Hunto gets a `harvest` block (`unlock_dojos: 3`, `unlock_town: town_7`, `market_town: kirimori`). Harvest and the Market open at 3 Hunto badges (any 3 of the 4). Debug: **F6** toggles the `harvest_debug_unlock` flag, and **F7** brings every crew home now (`Game._unhandled_key_input`).
- **Changed (save):** the save's `"harvest"` key was the Harvest list (an Array of Popples, `party.harvest`). It's now a block: `{"box": [Popples], "expeditions": [...], "goods": {id: [common, fine, rare]}, "sold", "earned"}`. `SAVE_VERSION` stays at 6. An older save's Array loads as the box, with no expeditions and an empty storehouse. Popples on an expedition leave the party (they're saved inside their expedition) and come back via `party.add` on collect.
- **Changed (Game, additive):** `harvest_state`, `harvest_unlocked()`, `harvest_force_unlock()`, `harvest_dispatch(site, uids)`, `harvest_collect(i)`, `harvest_collect_all()`, `harvest_sell()`, `harvest_to_save()` / `harvest_from_save()`. A toast fires when a crew gets back. Timers run on `play_time`, so they pause with the game, including while the Scroll is open.
- **UI:** the Popple Scroll gets an 8th tab, **Harvest** (locked note, or Sites, Market stall and one row per crew). Tab geometry is now computed from the tab count: landscape fits 8 in one row, and portrait uses 5 columns x 2 rows with Close in the 10th cell. The new `scripts/ui/harvest_screen.gd` (`HarvestScreen`) has three views: site cards (tap to send or collect), crew picker (fit for the job, bond, where the Popple is; Send shows trip time and expected goods), and the market stall (sell one, or sell all). It uses single taps, a drag-scroll list, and W/S, A/D, J, K or a pad. It reflows on `Layout.changed` (landscape 440x250 with 2 columns, portrait full safe area with 1 column). `open()` pauses the game itself when nothing else has, so a future town stall can open it directly.
- **Tests:** `_v05_harvest_tests` (tests/core), `_harvest_tests` (tests/save: old Array save, unlock, dispatch, timer across save and load, collect, sell), and the `harvest` shots scenario (keyboard in landscape, touch in portrait).

## Lane C: contract and evolution animations, mounts testable now (Dec 5)

Jerome, Dec 4: "Let's deal with have the animations and the contracts work for developing [Popples]" and "We want to make sure that mounts are executable in the game right now so we can test them." Single taps only, smooth on Mac, PC and iPhone.

- **New:** `scripts/core/ceremony.gd` (`Ceremony`): pure timings and math for both animations (contract phases, the Essence spiral, the name-card slide, the evolution swap schedule that speeds up, skip rules). Tuning lives in its `CONTRACT`, `FIZZLE` and `EVO` tables.
- **New:** `scripts/ui/contract_ceremony.gd` (`ContractCeremony`). Success (about 2.35 s): the Essence, a blue pixel star, rises out of the Popple and spirals into the hero's hand, then a ring of light, the name card ("Light Contract! Kindlit Lv 3, joins your party") slides in with a short sparkle. Failure (1.5 s): the star wobbles and fizzles into falling motes. Drawn in code on whole units, no blur.
- **Changed:** `ContractPanel._offer()` applies the result first, then plays the animation. One tap, click or key skips the glyph circle and the animation (the first 0.15 s are ignored, so the Offer tap never skips by accident).
- **New:** `scripts/ui/evolution_scene.gd` (`EvolutionScene`) and `assets/shaders/evo_silhouette.gdshader`. The field dims, the Popple turns into a white silhouette that swaps between the old and new form, faster and faster (13 swaps in 2 s), then a burst and "Froggle became Nimbuffle!". About 3.3 s to the reveal, then a 1.4 s hold. The first tap jumps to the reveal, and the second tap closes it. Forms without a sheet yet (Nimbuffle) use the tinted Fox Kit placeholder, the same way the field does.
- **New (evolution in play):** before this, Popple evolution only existed in tests. Now:
  - `Popple.evolve_target(db)` returns the next form only when it is met and has data, so Fox Kit's `[TBD]` stage 2 is never offered.
  - `Game.evolve_popple(p)` evolves in place, keeping the same uid. It emits `Events.popple_evolved`.
  - The world toasts "X can evolve! Scroll > Bond" once per Popple.
  - Scroll > Bond lists "Evolve X into Y" rows at the top. They take one tap, or J. The menu closes, the animation plays, and the followers re-spawn in the new form.
- **Test option (test build, `Game.TEST_EVOLVE`):** the Bond tab row "Test: ready an evolution" works with one tap on touch, and F8 does the same (F6 is the Harvest unlock) on desktop. Each gives the first Popple with a next form the level, bond and flags it needs: Froggle gets `learned_rain_skill` and bond tier 3. `Popple.meet_next_stage(db)` does the work.
- **Mounts:**
  - A new run already owns Akarima, Whalesy and Kazetsuru (`test_save` in data/mounts.json, `TEST_MOUNTS`). This was verified in game: M on land rides Akarima, M facing water swims on Whalesy, and M on the launch deck at tile (26,10) calls Kazetsuru.
  - Older saves are topped up with any missing test mount (`MountRules.missing_test_mounts`).
  - Touch already had an M button in the right-hand cluster. The wheel was not usable by touch: a thumb cannot hold M and pick at the same time. Now, on touch, the wheel stays open after M is let go. One tap on a mount summons it, and M again closes the wheel. A click on a slot works on desktop too (`Hero.choose_wheel`, `Hero.cancel_wheel`, `wheel_sticky`).
  - First-time hints:
    - A tip card the first time a save has mounts (`Game.flags` "hint_mounts", `HintCard`).
    - A toast the first time you stand on the launch deck ("hint_launch").
    - Both have keyboard and touch wording (`MountRules.hint_lines`, `launch_hint` and `wheel_hint`).
- **Shared files (small, additive):**
  - `game_state.gd`: the mount top-up, plus an evolution block (`TEST_EVOLVE`, `evolve_ready`, `evolve_popple`, `announce_evolutions`, `test_ready_evolution`).
  - `events.gd`: `popple_evolved`.
  - `menus.gd`: the Bond tab Evolve and test rows, plus one-tap rows (`"one_tap": true` activates on the first tap).
  - `hud.gd`: wheel slot hit-testing and the wheel hint text.
  - `hero.gd`: the touch wheel.
  - `world.gd`: `_lane_c_ready` and `_lane_c_tick`.
  - `project.godot`: the `debug_evolve` action (F8).
- **Save impact:** none. The hint flags ride in the existing `flags` array, and evolved Popples save their new species id as before. `SAVE_VERSION` stays 6.
- **Tests:**
  - `_v05_lane_c_tests` in tests/core/test_core.gd: 34 checks.
  - Screenshot scenarios `ceremony` (run at 960x540) and `mobile_ceremony` (run at 540x960; shoots portrait, then landscape, with forced touch) in tests/shots/shots.gd. They print ok and FAIL lines for the contract, the skip, the one-tap Evolve, the evolution, M on the launch deck, and the touch wheel.
- **Open:**
  - The landscape Bond tab still has no scroll, so with 4 or more Popples plus 3 mounts, the last rows run under the Essence line. This was already true before this change. The Evolve rows are listed first so they stay visible.
  - Other menu rows still use "tap twice to use", which predates this lane.
  - Under xvfb, pale tints in `flash.gdshader`'s `recolor` did not render. The field placeholder tint `Color(0.62, 0.84, 1.0)` may not show either, so check it on a device. The evolution scene uses a saturated tint instead.

## Story play: Act 1 scenes 1-3, choose yourself in the Pale Keep, the Suiren exit test (lane A, Dec 5)

Jerome, Dec 4, 10:12 PM: the first 3 scenes as story play, then "choose yourself" all the way through, then you are dropped in Suiren. The exit test to Act 1 scene 2 is to play through Suiren with the current mechanics.

- **Changed: the intro.** `scripts/ui/intro.gd` no longer shows the placeholder premise or the hero pick. It plays three staged scenes drawn in code (`StoryAct1.INTRO`): I. the spark, II. the everyday world, III. the night the game pulls you in. Lines type out and move on by themselves (about 50 s if you just watch). A tap or key hurries a line. SKIP (one tap) or Esc goes straight to the Keep. Then it sends you to the Pale Keep with `Game.dream_pending = "crossing"`.
- **New: character creation inside the Pale Keep.** A new visit, `crossing` in `data/dream_keep.json` (trigger `intro`, added to `DreamKeep.TRIGGERS`; it never fires from a save), has `lines` and `after_lines`. `pale_keep.gd` has a crossing mode: you are a blue star, Lyra talks, then the hero pick (`scripts/ui/hero_pick.gd`, new, moved out of the intro) and the `CreationPanel` float over the Keep with Lyra's line on each step (`CreationPanel.guides`, `StoryAct1.GUIDE`). After you choose, `Game.create_character` runs, then `dream_seen += "crossing"` and `flags += "act1_crossed"`, then Lyra's last lines play, and you wake on the Suiren docks (autosave).
- **New: the design lane's stand-in sprites in the Keep.** `assets/sprites/v05/` holds `lyra-idle` and `hero-dusk-mantle-idle` (4 frames each) plus the Mantle seam mask, which pulses. They replace the code-drawn figures, at 1 texel = 1 UI unit (2x). The code figures stay as a fallback. The Mantle stand-in only exists as the boy, so Mika shows it too for now.
- **New: the Act 1 scene 1 quest chain.** The pure logic is `scripts/core/story_act1.gd` (`StoryAct1`). The world runs it through `scripts/world/story_director.gd` (`StoryDirector`; `world.gd` adds 5 lines). It shows a wake-up beat (once), the **Lantern Keeper** NPC on the docks (a title, not a name, until Jerome names her; talk with Space, pad A or ACT), and a goal chip under the HUD card. The four steps can be done in any order: talk to the Keeper (`act1_talked`), make a Light Contract (`Game.contracted`), call a mount (`act1_mounted`, from `Events.mounted`), and clear the Tide Dojo (`dojos_beaten` has `tide`). When all four are done, `act1_scene2_open` is set, the "Act 1, scene 2 unlocked" card shows (one tap or key closes it), and the game saves. The Scroll's Journey tab now opens with the goal and the steps done (`menus.gd` `_story_rows`, an additive change).
- **Save impact: none.** Everything is in `Game.flags` and `dream_seen`, which v6 already saves. Old saves have no story flags, so they see the goal chain from step 1 (talking to the Keeper takes one tap). They do not replay the intro.
- **Mobile fixes, single taps everywhere:**
  - `CreationPanel` was **0x0** (it set anchors without offsets), so taps on its rows and on NEXT never reached it, while keys worked. It now uses `set_anchors_and_offsets_preset`. This is very likely the creation screen Jerome got stuck on.
  - The Pale Keep's root Control was STOP, which ate every tap, so the Keep only advanced by key (or Skip). It is IGNORE now, and the text box and lore card let taps through.
  - The Keep read both the ScreenTouch and the emulated mouse press, so one tap counted as two steps. It reads the mouse only now, and acts on the release after a press.
  - Taps that hide a control (closing a dialogue, finishing creation) act on the release, so Godot's mouse focus never sticks on a hidden control. Before, it dropped every later tap.
  - The hero pick no longer starts the game on a second tap of the same card. Tap a card to select it, then BEGIN.
- **Tests:** `_v05_story_tests` in tests/core/test_core.gd covers 3 scenes, the intro length, the crossing lines, that saves never replay the crossing, Lyra's guide lines, the step order and out-of-order steps, the unlock fires once, and the Keeper's lines. tests/shots/shots.gd adds a `story` scenario (both orientations: keys at 960x540, single taps at 540x960) and `story_portrait`. `mobile_creation` follows the new flow.
- **Known (it was already there at 9fa2ed1):** the `dream` shots scenario fails at HEAD as well, because the Keep returns to the docks before the harness reads it.
