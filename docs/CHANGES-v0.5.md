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
