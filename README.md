# Popple Pets (Godot)

Original pixel-art creature RPG by **Make Believe**. This is the long-term game project, built on **Godot 4.7 (standard, GDScript, no .NET)**.

You explore Hunto with your Popples in fluid top-down action, and fight dojo trainers in fast grid tactics. The slice is the Suiren docks at dusk. v0.2 adds:

- 8-direction attacks and three field skills per hero, set up as data and equipped from the Popple Scroll.
- A turn-based battle UI that needs fewer clicks.
- Hero and Popple levels.
- JSON saves.
- A title screen with Continue and New Game.
- An opening intro (placeholder story).
- The Phaser v4.1 systems: dojo entrance, bag and Healing Tea, Light Contract, Popple Scroll.

v0.3 adds races and classes (systems first):

- Character creation after the intro: boy or girl, then one of 5 races (Hunfolk, Sagiri, Rillkin, Iwabe, Yomayu), then a class from that race's list. All 15 classes are imported from `farm/races-classes/races-classes.json` by `tools/import_races_classes.gd`.
- Class skills on Q / E / F (45 skills; v0.2 effects reused where they fit, simple placeholders elsewhere).
- Resonance Gear: a starter set per class that attunes to an element by use (stages at 40 / 150 / 400 Resonance), with a Gear tab in the Scroll.
- Race Popple bonuses (bond growth, benched drift, knowledge, Light Contract compatibility, Harvest slots).
- A 960x540 base with the v5 64x96 heroes and VFX sheets.
- Dojo entrance "Not yet", a longer hint bar, and an **H** controls overlay.

v0.4 (UI pass, v6 art and mounts) and v0.4a (endgame groundwork) add:

- **Type.** The DotGothic16 pixel font (SIL Open Font License, Fontworks; text in `assets/fonts/OFL-DotGothic16.txt`), subset to Latin and baked by `tools/make_ui_font.py` into BMFont files on the native 960x540 pixel grid. Body text (font size 9) draws one font pixel per screen pixel; font size 18 is the same glyphs doubled for titles. Mixed case everywhere, with regular, bold and ink (no outline) variants.
- **Popple Scroll.** A new **Hero** tab comes first: level of 70, XP bar, race and class, output, Resonance, stats, the next skill to learn, and the road to Lv 70 with the locked milestone tiers. **Skills** is now a board of cards (icon, element strip, cooldown, power, an I - II - III evolution track with use progress, an equipped key chip, an Evolve chip, and locked "Learn at Lv N" cards). Drag a card onto a Q / E / F slot with the mouse or a finger. With keys or a pad, W / S pick a card, Q / E / F equip it, J evolves a ready skill, and 1 / 2 (pad: left trigger) swap between 2 saved loadouts, out of combat only. The Bond tab lists the mount stable.
- **Level-up card** lists stat gains, new skills learned, skills ready to evolve and milestones reached.
- **HUD.** The Q / E / F strip is now square tiles in the skill's element colour, with a clock-sweep cooldown, key badges and stage pips (gold and pulsing when the skill can evolve). It also shows combo callouts, a "Riding" chip and the hold-M mount wheel. M is in the hint bar and the H overlay.
- **Battle.** The action strip uses the same card style (element strip, key badge, bold name, stage pips). Battle skill uses count toward evolution.
- **v6 Popples** (`assets/sprites/v6/`, 64x64 cells, feet anchor 32,60), drawn at native 960x540 pixels (node scale 0.5). They are crisp, but about 72% of the old v4 size on screen. Integer scaling cannot give both "same size" and "sharper", so this is one constant: `SheetLoader.POPPLE_SCALE_OVERRIDE`.
- **Mounts.** #27 Akarima (ride) and #26 Whalesy (swim) are owned from the start. Kazetsuru (fly) is unlocked for testing only (`Game.TEST_MOUNTS`). Tap **M** to summon by spot: on the launch tile you get Kazetsuru, facing or beside water you get Whalesy, anywhere else Akarima. **Hold M** for the wheel (A / D choose, release to summon). M again gets off with a 0.3 s sideways hop. Whalesy swims the bay and Suiren's town canal. The launch tile is the lookout deck on the north boardwalk. There, Space takes off and lands. No attacks while mounted; a battle trigger dismounts first; a hit knocks you off.
- **Action-combat groundwork.** An input buffer plus a data combo table: dodge then attack is a Dash Strike, three attacks then a skill is a Finisher, a skill right after a dodge is an Evasive Cast (+25% for 2.5 s), and holding attack charges a 360 degree strike. Hit-stop and screen shake read from the same json.
- **Crowding packs.** 3-4 wild Popples that circle the hero and attack from several sides, sharing 2 attack tokens. One zone in the south meadow (by the pond), or press F3 anywhere (dev).
- **Hero level cap 70.** The curve is smooth to 59, then very steep. Milestones: Awakening at 60, Final Form at 60, Succession at 65. These are data hooks only (`ClassData.awakening_skills` / `succession_skills`, empty for now).

v0.5 (mobile) adds a portrait layout that switches live with the phone's rotation, new touch controls, portrait
Scroll / battle / creation, a Screen option and mobile web fixes. See **Mobile** below. Review fixes: touch can
evolve skills again (second tap or the Evolve chip), and a save made while riding or swimming stores the last
walkable ground the hero stood on, so loading never puts the hero inside water or props.

v0.4b (class paths, from Jerome's class voice memo, Dec 4) adds:

- **Three starting paths.** After the race, you pick a path. Every race can take every path; a race that is strong on any class under a path gets the strong mark and output.
  - **Sword Master** (working name; the memo called it "the mechanic, but not mechanic"): a user of tools of war. Pick a main weapon: **Sword** (close arcs, a lunge), **Spear** (long reach, a vault) or **Bow** (piercing shots, a rolling shot, a short sword for close calls). Sword and Spear carry a **Javelin Toss** attachment.
  - **Light Bearer**: a caster who propels light particles (Lumen Bolt, Propulse push wave, Light Ward heal).
  - **Beast Tamer**: fights through the Popples. **Bond Stack** stacks +8% Popple damage per cast, up to 5, and all stacks fade 12 s after the last cast. Sic 'Em sends every Popple in, and the Kunoichi Knife is a fast thrown blade.
- **Branch classes.** The 15 v0.3 classes are kept as branches under a path (Swordsman, Archer, Brawler, Tinker and the knights under Sword Master; Wizard, Ink Sage and Storm Caller under Light Bearer; Tender, Lantern Warden and Saddle Knight under Beast Tamer). New branches from the memo: **Blade Master** (the sword or javelin route, in Shogun gear) and **Lumen Lancer** (the Light Bearer's offensive route with two light spears). Branch unlocks are not built yet, so a "Branch classes (testing)" row on the path screen opens all of them.
- **Covenant Bloom** (the Lv 60 Final Form; working name from `farm/combat/COMBAT-v0.2.md`): every class learns it as a sixth card at Lv 60. It strikes every foe in about a screen's radius at power x (average bond / 100 + 0.5), then you and your Popples hit 25% harder for 6 s. Cooldown 90 s. This is a first cut: the Popple signature skills, the element field and the Essence cost from the design are not built yet.
- **Enemy AI tier 2** from hero Lv 60 (`data/combat_tuning.json` "ai_tiers"): packs of 4-6 instead of 3-4, 3 attackers at once instead of 2, faster orbits and attacks, and pack level near the hero's.
- **Tower Dojo rules** (`scripts/core/tower_dojo.gd`, `data/tower_dojo.json`): 100 floors with a boss every 10, held by the top 100 of the ladder (floor 100 = rank 1). After floor 100 you can challenge any slot, and winning takes it. In a challenge the recipient picks action or turn-based. These are rules and tests only; there is no hub, network or ghost AI yet.
- **Dev key F4**: jump to Lv 60, through the normal level-up card, to test Covenant Bloom and the tier 2 packs.
- **Structure change and saves**: see `docs/CHANGES-v0.4b.md`. Saves are now v5 and write the path. Older saves keep their class, because every old class still exists as a branch.

### v0.4 numbers (to tune; data in `data/skill_progression.json`, `data/combat_tuning.json`, `data/mounts.json` "game")

| Rule | Value |
|---|---|
| Skill stages | I free; II at 15 uses and hero Lv 6 (power x1.15, cooldown x0.9); III at 40 uses and Lv 10 (x1.3, x0.8) |
| Learned skills | each class learns 2 more v0.2 skills at Lv 6 and Lv 9 (5 cards per board) |
| Loadouts | 2 sets of 3, swap out of combat only |
| Hero XP to next | floor(12 L^1.5 + 20) up to Lv 59; from 60, x1.35^(L-59). Lv 69 to 70 needs 138,674 XP, about 20x the smooth curve |
| Combo buffer | 0.35 s; Dash Strike x1.4 (gap 0.4 s); Finisher x1.5 (gaps 0.7 s); Evasive Cast +25% for 2.5 s (gap 0.45 s) |
| Charged Strike | hold 0.45 s (x1.6) to 0.9 s (x2.2), radius 34 |
| Hit-stop / shake | field 0.04 / 0.08 / 0.12 s (light, heavy, crit) at time scale 0.05; shake 1 / 2.5 / 3.5 px, decay 18; battle 0.07 / 0.12 s, 2 px |
| Crowd packs | 3-4 wilds at Lv 4, 2 tokens, orbit 38 px at 1.1 rad/s, lunge range 26, token cooldown 0.8 s |
| Mount speeds | Akarima x1.8 walk (135 px/s); Whalesy x1.5 on water only; Kazetsuru x1.2 walking, x1.6 gliding |
| Glide stamina | 100 max, takeoff 20, 14/s gliding, 35/s refill on the ground; dry: lands ahead, splashes down into Whalesy over water, or fades back to the deck |
| Summon | hold M 0.4 s for the wheel; hop 0.3 s; 0.8 s of i-frames and a 3 s summon cooldown after a knock-off |

### v0.3 numbers (tuning lives in `data/races_classes_tuning.json` and the constants named here)

| Rule | Value | Where |
|---|---|---|
| Strong class affinity | output 1.10, +5% growth on the class's main stats | `ClassRules.STRONG`, `STRONG_GROWTH` |
| Normal affinity | output 1.00 | `ClassRules.NORMAL` |
| Hunfolk on their own list / off it | 1.00 / 0.90 | `FLEX_LISTED`, `FLEX_BASE` |
| Hunfolk catch-up | up to +0.20: 0.20 x (0.5 x stage/3 + 0.5 x min(1, avg bond/75)), output capped at 1.10 | `CATCHUP_MAX` |
| Resonance stages | 40 / 150 / 400 | `GearSet.THRESHOLDS` |
| Stage passives (attuned element) | +5% skill power (that element or Neutral) / +10% bond with that element's Popples / +10% Light Contract compatibility | `GearSet` |
| Resonance per event | Popple hit 1, hero hit 0.5, calm 6, battle KO 6, Harvest 1 per worker per 20 s; race fast elements x1.25 | `Game.RES` |
| Gear rarity | Common to Mythical, Resonance gain x1.00 / 1.05 / 1.10 / 1.15 / 1.20 / 1.30, drop weights 600/250/100/40/9/1 | `GearSet.RARITY_GAIN` |
| Gear drops | 15% per calm (first calm always drops a set); only starter sets drop | `Game.GEAR_DROP_CHANCE` |
| Feed old gear into new | 50% of the old set's stage progress, capped at stage 1; stages 2-3 still need use | `GearSet.feed_amount` |
| Harvest slots | 3, Hunfolk +1 | `PoppleAffinity.HARVEST_SLOTS` |
| Dojo gate cooldown after "Not yet" | 4 s | `Game.GATE_COOLDOWN` |
| Opening hint bar | at least 12 s and 6 inputs | `hud.gd HINT_MIN, HINT_INPUTS` |

## Open and run

1. Install **Godot 4.7.x standard** (not the .NET build) from https://godotengine.org/download.
2. In the Project Manager, choose **Import**, pick this folder's `project.godot`, then **Import & Edit**. The first import takes a few seconds.
3. Press **F5** (Run Project). It starts on the title screen. To run a single scene, open it and press **F6**:
   - `scenes/world/suiren_docks.tscn` is the map.
   - `scenes/battle/tactics_battle.tscn` is the battle.

From a terminal:

```sh
godot --path .                                                        # play
godot --headless --path . --script res://tests/core/test_core.gd      # core formula tests
godot --headless --path . res://tests/save/test_save.tscn             # save migration tests (needs autoloads)
```

## Controls

| Action | Keyboard | Gamepad | Touch |
|---|---|---|---|
| Move (8 directions) | WASD / arrow keys | Left stick / d-pad | Stick (left half of the screen) |
| Run | Shift (hold) | RT | Push the stick all the way |
| Attack, 8 directions (boy slashes, girl casts an orb) | J | X | ATK |
| Dodge roll (with i-frames) | K | B | DODGE |
| Skills 1 / 2 / 3 | Q / E / F | LB / RB / Y | 3 skill buttons in an arc around ATK |
| Send Popples at the nearest wild | L | LT | L |
| Interact (Light Contract on a downed Popple), confirm | Space | A | ACT |
| Popple Scroll | Tab | Back / Select | SCROLL |
| Bag | I | Right stick click | BAG |
| Pause menu (Save / Load) | Esc | Start | II |
| Mount by spot / get off (hold for the wheel) | M | Left stick click | M |
| Kazetsuru take off / land (on the launch deck) | Space | A | ACT |
| Controls overlay | H | Start, then Controls | |
| Crowd pack (dev) | F3 | | |
| Jump to Lv 60 (dev) | F4 | | |

In menus: A / D change tabs, W / S move, J / Space / Enter confirm, and K / Esc close. On the Scroll's Skills board, drag a card onto a slot, or pick a card and press Q / E / F. J evolves a ready skill. 1 / 2 (pad: left trigger) swap loadouts.

Combos: dodge then attack (Dash Strike), attack x3 then a skill (Finisher), dodge then a skill (Evasive Cast), hold attack (Charged Strike, 360 degrees).

**Battle**

| Action | Keyboard | Mouse / touch |
|---|---|---|
| Choose an action | 1-6 (Attack, skills, Item, Wait); gamepad: LB / RB to highlight, Y to pick | Click it in the side strip |
| Use the action on a target | Cursor (arrows / WASD), then Enter / Space / J | Click a lit target |
| Move | Cursor to a blue cell, then Enter | Click a blue cell |
| Back | Esc / K | Right-click |
| Toggle auto-battle (dev) | F2 or Tab | |

The touch overlay appears on phones and tablets (see **Mobile** below). On desktop web, add `?touch=1` to show it.

## Export

Five presets are in `export_presets.cfg`: **Web**, **macOS**, **Windows**, **Android** and **iOS**.

- **Web.** Uses the no-threads variant, so any static host works and no COOP/COEP headers are needed. Run `tools/export_web.sh`, or `godot --headless --path . --export-release "Web" build/web/index.html`. Serve `build/web/` over HTTP.
- **Other platforms.** Install the export templates with *Editor > Manage Export Templates*. Then:
  - macOS: add signing and notarization.
  - Windows: optionally rcedit for the icon.
  - Android: add the SDK and a keystore.
  - iOS: add a team ID; this export needs a Mac with Xcode.
- **CI.** `.github/workflows/export-web.yml` downloads the official Godot Linux binary and templates, runs the core tests, exports Web and uploads `build/web` as an artifact.

Web test hooks (URL params):

- `?hero=girl&scene=world` skips the title with a fresh run.
- `&scene=entrance` or `&scene=battle` opens the dojo.
- `&spawn=x,y` sets the spawn point for the first world load of the page.
- `&auto=1` turns on auto-battle.
- `?continue=1` loads the save.

`tests/web/smoke.js` plays the v0.3 flow: title, New Game, skip the intro, boy, Rillkin, Tinker, class skills Q/E/F, Resonance from fighting wilds, the Gear tab, the H overlay, save, reload, Continue. It fails on any console error. Run it with `node tests/web/smoke.js build/web out/`; it needs Playwright and chromium.

Desktop screenshots: `xvfb-run -a godot --path . --resolution 960x540 --script res://tests/shots/shots.gd -- OUTDIR [field|title|intro|battle|all]`.

## Mobile (v0.5): portrait and landscape

The game now plays on a phone held upright (portrait) and switches live when the phone is turned sideways
(landscape), including with the Scroll open. Desktop is unchanged: 960x540 landscape, integer scaling, keyboard
hints, no touch buttons.

**Layouts** (`scripts/autoload/layout.gd`, the `Layout` autoload):

| | Landscape | Portrait |
|---|---|---|
| Stretch base | 960x540, scale 2 (480x270 UI units), aspect keep | 540x960, scale 2 (270 units wide), aspect expand |
| On an iPhone 13 | 480x270, letterboxed left and right | 270 x about 584 (the extra height is used) |
| World view | 480x270 | 270 wide, about 460-580 tall; the camera sits lower so the hero is at about 40% height |
| Switch rule | wider than tall by 5% | taller than wide by 5% (near square keeps the current layout) |

Desktop keeps integer scaling; touch devices use fractional scaling so a phone in landscape fills its height.
Touch UI shows on phones and tablets (mobile OS, or a browser with a coarse pointer and touch), or with `?touch=1`;
a physical key press hides it again on desktop. Safe-area insets (notch, home bar) are read from
`DisplayServer.get_display_safe_area()` on Android / iOS builds.

**Touch controls** (same style in both layouts; sizes in UI units, 1 unit = 2 px at the 2x base):

| Control | Where | Size |
|---|---|---|
| Virtual stick (floating: it jumps under your thumb anywhere in the lower left; full push runs) | bottom left | 64 across (portrait), 52 (landscape) |
| ATK | bottom right | 44 across (88 px) |
| DODGE, Q / E / F skills (icons, cooldown sweep, key badge) | an arc around ATK | 34 across |
| M (mount by spot), L (send Popples), ACT (interact / Light Contract / take off) | above the arc | 30 across |
| Scroll, Bag, pause | small chips, top right | 30 x 26 |
| HUD card (name, Lv, HP, XP, Essence) and the Popple strip | top left | |

Hit areas are 4 units larger than the art.

**Menus in portrait.** The Scroll becomes one column: two rows of tabs (Close in the eighth cell), a body you
swipe to scroll, a scroll thumb on the right. On the Skills board, the loadout chips and the three Q / E / F slots
stay fixed at the top, and the selected card's details stay fixed at the bottom. To equip, tap a card, then tap a
slot; or hold a card still for 0.3 s and drag it onto a slot (a quick swipe scrolls instead). A second tap on the
selected card, or a tap on its Evolve chip, evolves it (this also fixes evolving by touch in landscape). Bag and
pause are a full-width card with a Close button.

**Battle in portrait.** The grid sits on top (the camera zooms to fit the 8 columns in 270 units), the unit card and
the actions become a bottom sheet with 2 columns of 86 x 30 buttons. Tap an action, then tap a lit cell.

**Other screens in portrait.** Title, intro, hero pick and character creation stack into one column (the preview
stands beside the list). The dojo entrance zooms the hall to the width and keeps the dialogue and the Popple pick
full size. The H controls overlay is letterboxed (scaled down).

**Screen option.** Pause menu > "Screen: Auto / Portrait / Landscape" (saved in `user://options.cfg`). Auto follows
the phone's rotation. Portrait or Landscape asks the OS to lock (Android / iOS builds) or the browser to lock once
in fullscreen (Android Chrome; iOS Safari ignores it). `display/window/handheld/orientation` is "sensor".

**Mobile web.** The Web export is single-threaded (no COOP/COEP needed). On a phone, the first tap asks for
fullscreen. The page blocks pinch-zoom and pull-to-refresh on the canvas.

### Play it on your phone

1. Export Web (`tools/export_web.sh`) and put `build/web/` on any static HTTPS host (GitHub Pages, Netlify,
   itch.io as an HTML game). For a quick test on the same Wi-Fi: `python3 -m http.server 8000 -d build/web` and open
   `http://<your Mac's IP>:8000` on the phone.
2. Open it in Safari or Chrome. Tap once (fullscreen on Android), play upright, turn the phone to switch.
3. iPhone: Share > Add to Home Screen gives a full-screen icon without the browser bar.

### Android APK from the Godot editor (Mac, optional)

The `Android` preset is in `export_presets.cfg` (arm64, immersive, sensor orientation). No keystore is stored in the
repo, and none should be.

1. Install Android Studio (for the SDK) and a JDK 17 (`brew install openjdk@17`).
2. Godot > Editor Settings > Export > Android: set the Android SDK path and the Java SDK path. A debug keystore is
   created by the editor (or set one there).
3. Editor > Manage Export Templates > Download for 4.7.2.
4. Project > Export > Android > Export Project, tick "Export With Debug" for a debug APK. Enable USB debugging on the
   phone and use the one-click deploy button (top right of the editor), or copy the APK over and open it.
5. A release (store) build needs your own keystore: fill it in Editor Settings or the preset's Keystore fields
   locally and do not commit it.

### Tests

- `godot --headless --path . --script res://tests/core/test_core.gd`: includes the layout-mode rules
  (`Layout.pick_mode`, UI sizes, safe-area insets, the orientation option) and the save-while-mounted fix.
- `xvfb-run -a godot --path . --resolution 540x960 --script res://tests/shots/shots.gd -- OUTDIR mobile`: portrait
  field, crowd fight, Whalesy, Scroll (Hero, Skills, tap-to-equip, touch evolve, Gear, Bond), pause, title, intro,
  creation, dojo entrance, battle; landscape field, Whalesy, Scroll and battle; and the rotation frames (portrait,
  a near-square frame, landscape, back to portrait) with the Scroll open. Parts: `mobile_field`, `mobile_menus`,
  `mobile_battle`, `mobile_creation`.
- `node tests/web/mobile.js build/web OUT`: Playwright iPhone 13 emulation, portrait and landscape. Drags the stick,
  taps ATK, Q and the Scroll chip, rotates with the Scroll open, and fails on console errors.

## Architecture

```
project.godot            960x540 base with stretch scale 2 (world and UI units stay 480x270; v5 art draws at
                         native pixels with node scale 0.5), integer scaling (fractional below 960x540),
                         canvas_items stretch, nearest filter, pixel snap,
                         GL Compatibility renderer (desktop, mobile and web), input map
scripts/
  autoload/events.gd     "Events": global signal bus (battle_requested, toast, skill_used, levelups_ready, saved, ...)
  autoload/game_state.gd "Game": the run (hero, levels, party, bag, skills, knowledge, exploration, Essence, flags),
                         XP + level-up queue, scene routing with a fade + autosave, JSON save/load, URL test hooks
  core/                  pure data and formulas, no nodes (unit tested in tests/core/)
    stats.gd             stat block + level curve, XP (combat.md 2.1-2.2)
    damage.gd            damage formula, tactics and action variants (combat.md 2.3, 3.2)
    elements.gd          the 9 popples-25 elements + Neutral, matchup chart (proposal)
    move_data.gd         combat moves (power, kind, range min..max, cooldown)
    field_skill.gd       world / life skills ("one skill, two worlds")
    evolution_stage.gd   evolution stage + conditions (level, bond tier, flags)
    popple_species.gd    species Resource: elements, base stats, basic move, combat skill, field skill, evolution line
    popple.gd            an owned Popple: level, XP, bond, HP, evolve()
    party.gd             party of 6 (first 3 follow in the field) + Harvest overflow (port of party.ts)
    bag.gd               bag + Healing Tea (port of items.ts)
    contract.gd          Light Contract: Knowledge, Exploration, compatibility, Essence, bond refuse/work speed,
                         capture timings (port of contract.ts + field.ts CAPTURE)
    progression.gd       XP -> levels, stat gains for the level-up card, dojo win bonus
    skill_data.gd        a hero skill as data: field numbers (cooldown, power, range) + battle numbers (SP, range)
    skill_db.gd          loads data/skills/*.tres, default loadouts
    hero_class.gd        hero / trainer classes (Swordsman, Wizard, Monk)
    race_data.gd, class_data.gd, race_class_db.gd   v0.3 races and classes (data/races, data/classes)
    class_rules.gd       class locks, affinity output, Hunfolk catch-up, growth, hero stats
    gear_set.gd          Resonance Gear: per-element Resonance, stages, attunement, passives, rarity, feeding
    popple_affinity.gd   race Popple bonuses: bond, drift, knowledge, compatibility, Harvest slots, Resonance rate
    sprite_set.gd, hero_visual.gd   the hero art seam: data/visuals/<gen>_<hero>[_<race>[_<class>]].tres
    battle_rules.gd      turn order, move range, reachability, attack ranges, Kaito's roster size
    species_db.gd        loads data/species/*.tres
  actors/                hero.gd (8-way attack hitboxes, Q/E/F skills), companion.gd (trail follow, bond refusals),
                         wild_popple.gd (roaming AI, downed state), projectile.gd (orb, ember arc + burst),
                         skill_fx.gd (lit-pixel skill effects), trail.gd, fx.gd,
                         sheet_loader.gd (SpriteFrames from sheet JSON, 8-direction + mirror resolver, gameplay
                         hints), vfx.gd (v5 slash arcs, orb / trail / impact, hit spark, dust), skill_zone.gd,
                         resonance_accent.gd
  world/world.gd         Suiren docks runtime: spawns, camera, gate, menus, Light Contract, exploration, respawns
  battle/                dojo_entrance.gd (candlelit hall, Kaito's lines, pick up to 6), tactics_battle.gd (side panel,
                         action strip, targets, tooltip, banner, hit-stop, victory card, AI), battle_unit.gd (SP, statuses)
  ui/                    title (Continue / New Game), intro (opening + hero pick), hud (cooldown rings, XP bar,
                         level-up cards), menus.gd (Popple Scroll, bag, pause), contract_panel.gd, levelup_card.gd,
                         skill_icon.gd, touch overlay, ui_theme.gd (pixel font, palette)
scenes/world/suiren_docks.tscn   TileMapLayers (Water / Ground / ShoreAndDeco), y-sorted props, PointLight2D
                                 lanterns, CanvasModulate dusk tint, DojoGate Area2D, spawn markers
scenes/battle/{dojo_entrance,tactics_battle}.tscn, scenes/ui/{title,intro,hud,touch_controls}.tscn
data/skills/*.tres       hero skills: Rising Cut, Tide Guard, Banner Shout, Crescent Arc (Swordsman);
                         Ember Orb, Mist Step, Ink Bind, Spark Bolt (Wizard)
data/species/*.tres      77 species (25 popples-25 lines x 3 stages + Fox Kit), generated by tools/import_popples.gd
data/species/seed_species.json   hand-tuned entries (Froggle, Fox Kit) that override popples-25
data/popples_25.json     copy of farm/popples-25/popples-25.json
assets/sprites/v5/       v5 heroes (64x96 + 112x120 action cells) and VFX sheets, from sprites/v5 (in use)
assets/sprites/hero44/   44 px heroes (as in Phaser v4.1): idle/walk/run/roll + 8-way attack rows (tools/slice4.py)
assets/sprites/v4/       production sheets (sprites/v4): foxkit, p01-p06
assets/sprites/phaser-lane/   trainer Kaito (44 px) and Tsurupip the crane, from the Phaser lane
assets/fonts/            px.fnt (5x7 pixel font, baked outline) and px_ink.fnt, from tools/make_pixel_font.py
assets/tiles/            Suiren tileset (2x nearest of farm/design/world/hunto-town1-tiles.png), TileSet, glow
assets/backdrops/        battle backdrop: cloud-shrine (farm/world-scale) and sf-10 (crisp 480x270)
assets/shaders/flash.gdshader    hit flash + placeholder recolour
assets/audio/            empty for now
assets_src/              raw art for the tools (ignored by Godot via .gdignore)
tools/                   offline pipeline (see below)
```

**Rules of the road**

- `scripts/core` stays engine-light: Resources and RefCounted only, no scene nodes. Gameplay numbers live in core or `data/`, never in scene scripts.
- Never scale art at runtime. Pre-scale it in `tools/` with PIL (box filter plus quantize, or integer nearest), and import with the Nearest filter.
- Y-sort is by feet. Every actor and prop has its origin at its ground contact point.
- Scenes talk through `Events` and `Game`. They don't reach into each other.

## Tools (offline pipeline)

| Command | What it does |
|---|---|
| `python3 tools/slice4.py` | Slices the hero sheets to 44 px, including the v0.2 attack rows (raw art in `assets_src/sprites-hf/v02-attack`). |
| `python3 tools/make_pixel_font.py` | Builds the BMFont pixel fonts in `assets/fonts/` from `tools/pixel_glyphs.py`. |
| `python3 tools/prescale_art.py` | Tileset at 2x nearest (32 px tiles), plus the battle backdrops at 480x270. |
| `godot --headless --path . --script res://tools/setup_input.gd` | Writes the input map into `project.godot`. |
| `godot --headless --path . --script res://tools/import_popples.gd [-- file.json]` | JSON to `data/species/*.tres`. Copy a new popples-25 to `data/popples_25.json` first. |
| `godot --headless --path . --script res://tools/build_world.gd` | Regenerates the TileSet and `suiren_docks.tscn` from the layout in code. **Stop running it once people hand-edit the map.** |
| `tools/export_web.sh` | Import, then export Web to `build/web/`. |
| `python3 tools/gen_paths_v04b.py` | Writes the v0.4b path and branch classes and their skills (`data/classes`, `data/skills`), and tags the v0.3 classes with their path. |

## Numbers and sources

- **Formulas** come from the development farm (`farm/development/combat/combat.md`):
  - level curve, XP and damage `power * A/(A+D) * (0.6+0.05L) * type * height * terrain * flank * combo * crit * variance`
  - action combat at x0.35 power with no variance
- **Shared with the Phaser lane's core** (`popple-pets-app/src/core`), so the two prototypes balance the same:
  - hero, trainer and Fox Kit stats
  - move ranges and cooldowns
  - move bonus from base SPD
  - field feel (walk 75, a dodge roll with i-frames); v0.2 raises run to 158 px/s with quick acceleration
  - wild HP x0.4 in the field
- **Elements** use the popples-25 set (Water, Fire, Plant, Earth, Wind, Lightning, Frost, Light, Shadow). The chart in `elements.gd` is a **proposal**. Older names (Tide, Ember and so on) still import.

## Status: what is stubbed

- **Placeholders**
  - The opening story and the hero names (Ren, Mika) are placeholders, marked in `scripts/ui/intro.gd` and `game_state.gd`. Jerome writes the real ones.
  - Fox Kit stages 2-3 have no names yet [TBD: design].
  - Stage 2-3 Popples from popples-25 have no sprites. Their stats are role defaults scaled by stage, as a proposal.
  - Any species without a sheet falls back to a recoloured Fox Kit, marked `TODO(art)`.
- **Tactics**
  - Statuses are in: guard (half damage and a counter), Banner Shout (+30% for 2 turns), Ink Bind (no move next turn) and Ember splash.
  - Not yet: push-a-front lanes, height, terrain or bond combos. The board is 8x4 and flat.
- **World**
  - One map, built from the 16 px Hunto tileset at 2x.
  - The dojo is a house prop with a gate trigger into the entrance scene.
  - No audio yet.
- **Wild AI** is simple: it wanders, chases, lunges, and is downed at 15% HP. Pack members orbit and take turns by token.
- **v0.4 placeholders and gaps**
  - The launch deck is drawn in code (placeholder art).
  - The ridden Whalesy sheet has no surface (dive) row, and the ridden Kazetsuru sheet has no takeoff row (eased in code).
  - Akarima's sprint and wider collision while riding are not built.
  - Awakening (Second Light) and Succession are locked tiers with empty data hooks. Co-op and PvP are not started.
- **v0.4b placeholders and gaps**
  - The new path classes (Sword Master, Light Bearer, Beast Tamer, Blade Master, Lumen Lancer) reuse the v5 hero sheets and the v0.3 starter gear. Their own art, including Shogun gear and the light spears, is not drawn yet.
  - Their skills reuse existing field effects with new names and numbers. Light-spear and knife effects, and a weapon swap mid-fight, are not built yet.
  - Branch unlock rules are not built yet (branches are open for testing).
  - Covenant Bloom is a first cut (see above). The Tower Dojo is rules only.

## License

All rights reserved, Make Believe. See `LICENSE`.
