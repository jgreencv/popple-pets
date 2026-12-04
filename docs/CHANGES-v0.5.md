# v0.5 structure changes

Each step from docs/ROADMAP-v0.5.md that changes the old structure is logged here, with the patch.

## Step 1: region data model (Dec 4)

- **New:** `data/regions.json` and `scripts/core/regions.gd` (`Regions`). Three regions: Hunto (playable), Hoshirai and Golden Reach (coming soon; names are proposals).
- **Changed:** Hunto goes from 3 dojos to **4** (Jerome, Dec 4): Tide (built), Mist Temple, Kiln Court, and Lantern River (proposed).
- **Save impact:** none. `Game.dojos_beaten` already stores dojo ids. A v5 save with `"tide"` reads as 1 of 4 badges. `SAVE_VERSION` stays at 5 until the Pale Keep adds new save fields.
- **Tests:** `_v05_regions_tests` in tests/core/test_core.gd.
