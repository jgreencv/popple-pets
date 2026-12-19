# Popple Pets v0.6: what is in the test build and what is left

Updated Dec 6, 2026 (evening, ET). Test build: `test` at 27009b9, https://popple-pets-git-test-cv-family.vercel.app.
Production moves when PR 4 (`test` into `main`) is merged; `main` is 146 commits behind `test`.

Every lane branch is merged into `test`. Checked Dec 6: each of the seven lane branches has zero commits that are
not in `test`. Checks on 27009b9: core tests failures 0, save tests failures 0, shots scenarios clean (see the end).

Per-lane detail lives in `docs/changes/v06-*.md` and `docs/CHANGES-v0.6-classes-races.md`. This file is the summary.

## In the test build

### Story (Act 1), branch pysf07
- The new opening: light cutscene, choose and name yourself (Zeke / Mika by default), home town with friends
  showing "Popple", log in, that night, the Pale Keep, the Suiren docks. Every scene and the whole tutorial skip.
- Froggle contract tutorial, the first Hollows run-in, the road-open card.
- All 10 towns: an arrival beat per town, a goal line per town, dojo before and after scenes, Pale Keep visits,
  Ren's barge, the Lantern Hall and the skyship ticket, the act close.
- `story_walk` test walks Suiren to town 10 through the real exits.

### World (10 Hunto towns), branch podho3
- 10 towns and 9 roads as data, a tap travel map with crane and river routes, 14 harvest nodes, vistas.
- Road gates: Suiren's gate opens after the Hollows; the Frost Mist Temple badge opens towns 4 to 7; the Storm
  Kiln Court badge opens towns 8 to 10.
- Fixes on Dec 5 and 6: stone lanterns light up, Sagihara arrival is clear of the watchtower, the area banner
  waits for a level-up card, map names no longer clip in portrait.

### Dojo combat (turn-based), branch c87xus
- Four dojos, each with floors before the master: Ember Tide Dojo (fire, Suiren), Frost Mist Temple (ice,
  Kirimori), Storm Kiln Court (lightning, Hanyao), Rootstone Lantern Dojo (leaf and earth, town 10).
- Action and move points, height, terrain per element, boss phases, contracts inside a battle.
- Battle contracts and field contracts share one rule (`Game.complete_contract`).

### Live action combat, branch x5lum1
- Attack chains with lunges, cancels, input buffer, aim assist, perfect dodge, telegraphs, Hollow grunts, Popple
  auto-assist.
- Camera (Jerome's choice, Dec 6): fights at zoom 0.45, 6 or more enemies or a boss pull back to 0.35, phones
  stay at 0.45, exploring stays at 0.75.

### Menus and navigation, branch xfnyo0
- Six-section hub: Hero, Popples, Bag, Scroll, Harvest, System. Equipment showcase with the three hero looks
  (Lv 1, 36, 60).
- Journey and Dojos pages for all 10 towns, a Map chapter in the Scroll, harvest nodes open the site's crew
  picker in one tap.
- HUD: hint card under the goal chip, toasts move under a level-up card, touch labels on the contract panel.

### Lighting, branch u40ahx
- Passes 1 to 6: lit home town and bedroom, per-town tint, light budgets for phones, a halo fallback for lights
  cut by the budget, combat hit flashes and spell lights.

### Class paths and races, branch 0hqhdq
- Races with class affinities, class kits and colours on the hero, look tiers A / B / C, Resonance Gear starter
  state.

### Systems and music (integrator lane)
- Levels from Lv 1, evolutions for the first 25 Popples (data and ceremony), harvest and market, contract window.
- Region music for Hunto, title footer "MAKE BELIEVE V0.6".

## Left to do, by lane

### Needs Jerome
- Dojo elements: confirm leaf and earth share the fourth dojo (five elements were named for four dojos).
- Names: the 7 working town names (Ashibe, Sugimine, Kanaoka, Nagawa, Ishikiri, Sagihara, Tomoshibi), the dojo
  names and the masters. The data still has two names for the Suiren master (Old Nami in the story, Kaito in older
  dojo text); the other three are Abbess Mifuyu, Kilnmaster Hibana, Warden Iwane.
- Ren's look (A or B) and the Lantern Keeper's name (Lume is the proposal).
- Combat reference screenshots and videos (Dofus, Final Fantasy Tactics) for the dojo lane.
- PR 3 (base model spec, Dec 4, two files) was never merged: merge or close.
- Merge PR 4 to put v0.6 on production.

### Art
- 68 of 75 evolved forms use tinted stand-in sprites. Fox Kit has no designed stage 2 or 3.
- Hero class sheets: the sword and staff are still drawn into the base sheets; lunge, thrust and javelin are code
  motion over the slash and cast rows. Race height and width need real sheets.
- Town landmarks and most props are stand-ins. Dojo terrain is procedural and masters use the trainer sheet.

### Story
- Later slices past the Act 1 close. Friends and Hollows use stand-ins after the design sheets.

### World
- Suiren is still the small hand-built scene (60 x 36), so its fight arenas are small.
- Sagihara and Heron Fen Road read emptier than the other areas.
- Walking is the only way between towns that are not on a crane or river route.

### Dojo combat
- One hand-played run per dojo. Dojos 3 and 4 are tuned on auto-battle and assume second-stage Popples.
- Line attacks hit foes only (no ally damage yet).

### Live combat
- Enemy reactions to hits (stagger, launch, knock-back by hit type). Bind Shot only deals damage.
- A hurt row and field scale for wild Popples.

### Menus
- No screen yet for changing class or for the race and Popple greeting rules.
- Creation, title and battle show tier 1 hero colours.

### Lighting
- Real phone check: iPhone Safari frame rate on the low and medium tiers, first-cast shader hitch.
- Companion and wild Popple carry lights sit outside the light budget.

### Systems, music, tests
- `tests/web/smoke.js` still follows the pre-v0.6 flow and needs a rewrite for the new opening.
- Music stutter on slow phones is not measured. Loops are 36 to 62 seconds.
- Not started from the Dec 5 direction: regions 2 and 3, co-op and the Tower Dojo, PvP.

## Checks on 27009b9
- `test_core.gd` failures 0; `test_save.tscn` failures 0.
- Shots with no failures or script errors: `nav`, `nav_toast` (portrait), `env`, `env_touch` (portrait),
  `story_walk`, `harvest`, `dojo`, `lc_world`, `lc_mobile` (portrait), `lighting`, `lighting_audit`.
- Local web export opened in a browser with 0 console errors (run on af012ad, Dec 5).

## Released
v0.6 went to production on Dec 6, 2026 (PR 4 merged, `main` dc22fe8). https://popple-pets.vercel.app

## Patch v0.6.1 (Jerome's patch notes, Dec 6, 10:03 PM ET; verbatim in the project ledger FEEDBACK.md)

| # | Note | Lane | Status |
|---|------|------|--------|
| 1 | Light Contract is optional: a weakened Popple shows a "ready" cue; the player can contract, walk away, or finish it (it faints and respawns). Froggle in the opening too. | Live combat (mechanic), story (Froggle script) | On test (9edeef2): READY tag on a calm Popple; walk away and it recovers, attack and it faints and respawns; the offer panel names the choices |
| 2 | The hero does not start with the fox. The female friend gives it as a gift after the first flag quest. | Story | On test (1df55e8, 6ed4d32): Suzu walks up and gives the Fox Kit right after the Froggle contract |
| 3 | Race sheets drawn and placed in the game as playable characters. | Class paths and races | On test (1c94dc8): Sagiri, Rillkin, Iwabe and Yomayu have real boy and girl sheets, shown at creation, in the world and in menus. Still stand-in: costumes use the Hunfolk cut, roll frames are recolours, mounts show a Hunfolk rider |
| 4 | Dash is its own skill on its own hotkey for every class (off E), shown on screen a bit smaller than the other abilities; its cooldown gets shorter as the hero levels. | Live combat | On test (9edeef2, 7de1603): dash on R, smaller R tile and DASH touch button, cooldown shortens each level down to 45%; classes without a dash get Quick Dash |

Each row is marked "On test" with its commit when it is merged and checked.

## Patch v0.6.2 (Jerome's Dec 7 combat and animation notes)

| Item | Lane | Status |
|------|------|--------|
| Class weapons drawn on the hero (sword, spear, bow, staff, knife), sheathed and armed with a draw before the first attack, new chains for spear, bow, Light Bearer and Beast Tamer, bow arrows, Beast Tamer whistle | Class paths | On test (2677a60). All art is draft (re-posed v5 frames) |

Also on test since v0.6.1 was logged: races slice 2 (cf5c41e: roll frames, race riders on mounts as drafts, first small costume cuts), the dash card on Scroll > Skills (33313f4), the Froggle tutorial text.

## Patch v0.6.3 (Jerome, Dec 7, 12:56 PM ET; verbatim in the project ledger FEEDBACK.md)

| Item | Lane | Status |
|------|------|--------|
| Race and class lock at creation: Hunfolk all three starting classes; Sagiri Sword Master; Rillkin Beast Tamer (Mechanic when it exists); Iwabe Light Bearer; Yomayu Light Bearer. A save with a now closed class loads as the race's default class. | Class paths | On test (7176428) |
| Race sprite redesign (clearer in pixel form) and race GIFs | Class paths | On test (5232ff6), art status "review": 12 race sets cut from the concept and pose sheets. Readability pass and sprite trim merged (cd52d1c): more contrast, saturation and outline; web download now 29 MB (was 17 MB before the race and weapon sets). Open: Sagiri and Yomayu still read a little paler than the Hunfolk hero at dusk, mount riders are still the older drafts, race actions have no body pose |
| Mechanic class for Rillkin | Class paths | Not built |

## Branch and PR state (Dec 7, 4 PM ET)

Every lane branch has zero commits outside `test`: class paths 0hqhdq, story pysf07, towns podho3, dojo c87xus, menus xfnyo0, lighting u40ahx, live combat x5lum1, and the old v0.2 and v0.3 branches. PR 3 (base model system spec: `data/visuals/base_models.json`, `docs/base-model-system.md`, not yet read by the game) is merged into `test` and closed, so no PR is open. Branches are kept. Production (`main`) stays on v0.6 until Jerome releases; `test` holds patches v0.6.1 to v0.6.3 on top.

## On test after v0.6.3 (Dec 7 evening, not released)

- **World map prototype** (proto/world_map), **Yomayu rebuild**, **base model spec** (PR 3), world lane capture rig and the early_dusk and blue_hour moods, and the **3D Slice 1 greybox** (three_d/, docs/3d/) are all merged.
- **Party screen, Popple sheet and artifacts (v0.7, reference batch 2).** Popples > pick a Popple > "Sheet and artifacts" opens the Party screen (route `popples/party`, `scripts/ui/nav/page_party.gd`):
  - Roster of the hero plus the party Popples, each card with portrait, level and a readiness quip.
  - Popple sheet: stats with Move and Jump, Nature (lean and personality line), element, Bond tier, and a skills chart of learned and locked skills by form.
  - Artifacts: 3 slots per Popple, equip list with category tabs, in-use / owned counts, live stat preview and a help box.
  - Shared data for the 3D build: `data/natures.json` (10), `data/artifacts.json` (12), rules in `scripts/core/popple_kit.gd`. Both are in the save (additive keys; older saves get a nature from the Popple's uid and the three starter artifacts).
  - Artifacts change real numbers: stats in field and dojo fights, Move cells and climb height in dojo fights. A first dojo clear gives one artifact.
- Left to do: artifacts from treasure and the market, nature shown on wild Popples before a contract, the hero page on this layout (it links to the Showcase for now), the light clean-UI skin, and Jerome's pick of nature and artifact names and numbers.
