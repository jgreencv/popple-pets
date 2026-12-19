# v0.6 navigation lane: menu shell, hub, equipment showcase

Build doc: `farm/navigation/NAV-SPEC.md`. Worker 1 (shell and equipment) notes below; Worker 2 adds a section
for the Bag, Popples and Scroll pages.

## Worker 1: shell, hub, System, Harvest, Hero > Showcase / Resonance, Equipment

**One menu shell** (`scripts/ui/menus.gd`, still `GameMenu`, still created by the world, layer 40, pauses the
field). "Lantern lacquer" frame, a ribbon of six sections (Hero, Popples, Bag, Scroll, Harvest, System), a chapter
strip (Hero: Showcase / Resonance / Road; Scroll: Popple Log / Skills / Dojos / Journey), the page, and a footer with
Back, a hint or the 2-second message, and Confirm labelled with the page's verb. Pages are `NavPage`s in
`scripts/ui/nav/`; menus.gd went from 1414 lines of tabs to a shell of about 600.
- Entry points: Esc / the pause chip = the hub (six live tiles, Resume, Save game); Tab = the Scroll at its last
  chapter; I = the Bag. Back steps out of a picker, then to the hub (when opened from the hub), then closes.
- Keys and pad: Q / E (LB / RB) cycle sections from anywhere; A / D cycle chapters when the page does not use left /
  right; on the Showcase, Up from the top slot reaches the chapter strip. W A S D move, J / Space / Enter confirm,
  K / Esc back, Tab / I close, F turns the hero, 1 / 2 and LT reach the page (loadouts).
- Touch: single taps only, acting on release everywhere (landscape used to act on press). First tap selects, the
  Confirm button or a second tap on the same thing acts; tiles, tabs, chapters, Resume / Save and the lockup act on
  the first tap. A vertical swipe scrolls the body; drags are plumbed for the Skills board (mouse: 4 units; touch:
  hold 0.3 s). Every hit rect is at least 34x34 (`NavFrame.hit`), portrait Confirm is 44 tall.
- Rotation: `Layout.changed` and the root's `size_changed` re-flow live; the page keeps its selection and mode.
- Missing pages show "Coming soon" (the shell loads page scripts by path), so each worker runs alone.

**Registration API for other farms** (`NavRegistry`, forwarded as statics on `GameMenu`): `register_section`,
`register_chapter`, `register_page`, `register_rows(route, build_rows, order)`, `unregister`, `refresh`, and
`menus.goto(route, arg)`. Please announce: farms add menu content through this API instead of editing menus.gd.
Example: `GameMenu.register_rows("scroll/journey", func() -> Array: return [{"text": "Hollows met"}])`.

**Hero > Showcase** (`page_hero_gear.gd`): the designer's pre-scaled lockups drawn 1:1 in screen pixels (70x158
units), centred by the feet anchor, on a lacquer stage with a lantern glow and plinth (portrait adds a hanging
lantern and a name plate). Tap the hero or press F to turn front / side / back. Four slots each side with pixel
glyph icons, rarity trim and a tier-letter badge; a thin gold leader line runs from the selected slot to the part of
the figure it dresses. Stats with green / red compare deltas while choosing, gear score, the Resonance set panel
(Attune goes to Resonance), and the A / B / C tier strip ("Adventure refit at Lv 36", "Hero-forward at Lv 60",
"Hero-forward reached"); focusing or tapping a thumbnail previews that look with a Preview banner. Change opens the
owned pieces for the slot with Best fit on top. Gear changes are refused in battle.
The lockup is shown for the hero (boy = Zeke, girl = Mika) regardless of path for now (spec risk 4).

**Hero > Resonance** (`page_hero_resonance.gd`): the old Gear tab as a list (attune auto + nine elements with
progress bars and stage pips, Feed into carried sets) with the equipped set in the detail pane.

**System** and **Harvest** pages: the old pause list and the old Harvest rows (they still open the untouched
`HarvestScreen`). Both are open for `register_rows`.

## For the integrator
- **Equipment changes hero stats from Lv 36.** `Game.hero_stats()` now adds `Game.equipment.bonus()`. Tier A
  (every hero below Lv 36, every old save below Lv 36) adds exactly zero. Tier B (granted at Lv 36) and tier C
  (Lv 60) bonuses live in `data/equipment.json`, per path, deliberately small. Totals for the full set:
  - sword_master: B = HP +12, Pow +4, Grd +7, Spr +4, Spd +4; C = HP +24, Pow +8, Grd +14, Spr +8, Spd +8
  - light_bearer: B = HP +10, Pow +3, Grd +1, Spr +10, Spd +5; C = HP +20, Pow +6, Grd +3, Spr +20, Spd +9
  - beast_tamer: B = HP +12, Pow +3, Grd +3, Spr +8, Spd +5; C = HP +24, Pow +6, Grd +7, Spr +16, Spd +9
  For scale, a Lv 36 Swordsman has about Pow 220 and HP 240, so tier B is about +2 % Pow. Dojo and live-action
  combat lanes balance against `hero_stats()`: tune the JSON, not code. Tier piece names are placeholders
  [TBD: design lane].
- Look tier is level-driven: `HeroTier.look_tier(level)` (scripts/core/hero_tier.gd) = A below 36, B 36-59, C 60+,
  forwarded to the class paths lane's `HeroVisual.look_tier`. The class was first called `HeroLook`; renamed at
  integration because the class paths lane's field seam `scripts/actors/hero_look.gd` already owns that name.
- Save: additive `"equipment"` key, no `SAVE_VERSION` bump. A save without it loads the class's starter kit plus
  the tier B / C pieces its level has earned. `Game.sync_equipment()` (also called on level-up and when the
  Showcase opens) grants once per tier with a toast.
- Shared-file edits, all marked `# v0.6 nav`: `game_state.gd` (equipment var, reset_run, to_dict / from_dict,
  hero_stats, award_hero_xp, `sync_equipment()`, two toast texts), `events.gd` (`equipment_changed`), `world.gd`
  (one dev toast text), `ui_theme.gd` (additive palette: LACQUER, WOOD, WOOD_HI, PAPER_DEEP, INK_SOFT, SEAL, GOOD,
  BAD), `tests/core/test_core.gd` (`_v06_nav_tests()`), `tests/save/test_save.gd` (`_nav_equipment_tests`),
  `tests/shots/shots.gd` (scenario fixes below, the `nav` / `nav_portrait` scenarios).
- Old shots scenarios: `field`, `v03`, `v04b`, `board` now use `menus.goto(route)` instead of counting A / D
  presses; `panel_px` reads the menu panel's origin. `harvest`, `story`, `mobile_menus`, `ceremony` drive the menu
  through the kept forwards (`_set_tab` with the legacy map, `_rows`, `_row_rect`, `_card_rect`, `_slot_rect`,
  `_scroll`, `_panel`, `_content`, `_activate`, `_rebuild`, `_harvest`, `TABS`). `board`, `mobile_menus` and
  `ceremony` need Worker 2's Skills and Popples pages and only pass after the merge.
- `nav_portrait` is run with `--resolution 960x540`; it switches the window to 540x960 itself.
- Worker 2's shots steps live in `tests/shots/nav_pages_steps.gd`; the `_nav_pages` hook in both scenarios calls
  `NavPagesSteps.run(self, g, portrait)`.

## Tests
- `godot --headless --path . --script res://tests/core/test_core.gd`: `_v06_nav_tests()` covers look tiers,
  lockup paths (and that every file exists), the starter kit for all 22 classes, tier A = +0, grants once at 36 /
  60, equip refusals, compare signs, best fit, gear score, save round trip, the registry (order, chapters, rows,
  unregister, dead Callables), the legacy tab map, and the shell layout at 480x270, 270x480 and 270x585 (hits at
  least 34, inside the frame, no overlaps, clear of the body).
- `godot --headless --path . res://tests/save/test_save.tscn`: old saves get the starter kit, a Lv 40 old save
  owns tier B, choices round-trip, Lv 60 grants tier C.
- Shots: `nav` (keys only) and `nav_portrait` (single taps) print `check` lines.

## Integration (Dec 5, on test c406297)
- **Single taps everywhere (Jerome's rule).** Every list row acts on the first tap (`NavPage.on_tap`). Only rows
  flagged `"confirm": true` ask first (System: Load game, Title screen): the first tap turns the sub into
  "Tap again to <verb>" (gold), a second tap acts. `one_tap` is gone. Custom pages, one tap = one step:
  - Bag: a cell tap opens the target list for usable items, or shows gear / goods detail with its verb on
    Confirm; a target tap gives one at once (the list stays while any are left). A cell tap also leaves the
    target list.
  - Showcase: a slot tap selects it and opens its piece list (seal and set panel open Resonance); a piece tap
    equips it and the footer message carries the compare ("Equipped Tideguard Blade  Pow -4  Spd +1"). Hover or
    key focus on a piece still shows the deltas before equipping; a tap on the open slot folds its list.
  - Popples: a card tap selects it and opens its action list; an action tap does it; the banner evolves on one tap.
  - Skills: tap a card, then a slot (two operands); a tap on the Evolve chip evolves; a tap on the picked card
    puts it down. Popple Log: a tap shows the entry.
  - Keys and pad are unchanged (focus moves, J confirms). Footer hints say the one-tap verbs. NAV-SPEC section 4
    is updated.
- **Music rows** (ported from the old menus.gd on test): System has "Music: <vol>" (cycles 100 > 80 > ... ;
  unmutes first) and "Mute music: On / Off". The `music` shots scenario now goes to System after pausing.
- **Evolution line** (ported from the old Bond tab's `_evo_line_row`): the Popples detail pane draws the line
  ("Froggle > Nimbuffle > ?") and what the next form needs (EvoRules.requirements / summary with Game.evo_ctx())
  as a strip; one tap on it, or the new "Evolution line" action, opens `EvoLineCard`. In `rows` the line rows
  come after the mounts (one per member with a line), so the section 8 order the ceremony tests use is kept.
  The old Bond paging is obsolete (pages scroll).
- **Hero > Class** (`hero/class`, after Road): `scripts/ui/nav/page_hero_class.gd` over the pure
  `scripts/core/class_change_view.gd` (`ClassChangeView.rows(current, open_ids, next_steps, race)`): the current
  class ("Now" badge), each open branch from `Game.open_branches()` (name, path, role, first line of the field
  text, "Strong" badge from `ClassRules.affinity`), then locked next steps (`ClassPaths.next_steps`) with what
  they need, disabled. One tap or J calls `Game.change_class(id)` and says "Now a <Class>"; refused in battle.
- Fixes found at integration: `BagView` read `Equipment.owned_for()` as ids but it returns item dictionaries
  (every Bag draw raised a script error with real equipment); the nav steps picked a target row that did not
  exist with a party of two. `HeroLook` renamed to `HeroTier` (see above).
- Tests: `_v06_nav_integration_tests()` in test_core (class rows, Now a / an, BagView with a real Equipment).
  Shots: `nav` / `nav_portrait` drive the one-tap flows and Hero > Class; `mobile_menus` evolves with one tap on
  the Evolve chip; `systems6_mobile` focuses Froggle before tapping its line strip.

## Follow-up after the towns, roads and dojos merge (Dec 5)

The integrator merged all 10 Hunto towns, 9 roads and the four dojos and asked the lane to check the menu in
every town. What was broken, and the fix:

1. **Scroll > Journey and Scroll > Dojos outside Suiren.**
   - Journey: after the road north opened, `StoryAct1.journey_rows` returns the road block and "Next seal: <name>
     / In <town>. Seals n / 4", but the page still drew the five Suiren steps in row 1, so the next seal and its
     town never showed. Now (`page_scroll_journey.gd`) row 1 is the next seal (or the Lantern Hall / skyship
     line) and the road through the ten towns in two columns, in order: seen towns in ink, the rest pale, dojo
     towns with their seal (stamped when won, ringed when next), "here" on the hero's town. The ledger starts
     with the current area and its own explored share, then time in the region, towns reached n / 10, the old
     counters, and every other area seen with its explored share (`Game.explored_areas` over the area's
     `WorldDB.layout(id).walk_bytes()`; "seen" when the sizes do not match). The landscape "Region time" footer
     became a ledger row. The Suiren chain (road closed) is drawn as before.
   - Dojos: town names were hardcoded ("Town 10"). `ScrollPaper.Model.dojo_rows` now takes the town from
     `data/regions.json` (`WorldDB.DOJO_TOWNS` fallback), its name from the world db (hunto.json "name":
     Tomoshibi, Ashibe ...; then the story's working names), its number from the region's town order, the
     elements and master from `data/dojos/<id>.json`, the element label from regions.json ("Leaf and earth").
     The detail says "you are here" in the dojo's town. New pure helpers: `Model.town_label`,
     `Model.explored_pct`, `Model.road_towns`.
   - Hub: the Scroll tile said "Act 1, scene 2 unlocked" in every town after the road opened; it now names the
     next seal and its town. The Harvest tile counts seals ("Locked: seals 1 / 3").
2. **Harvest nodes.** The 14 nodes opened AreaRuntime's own second HarvestScreen directly (or a toast when
   locked), past the shell. Now `_use_harvest` (small marked edit in `area_runtime.gd`) calls
   `GameMenu.open_harvest_site(site_id)` = `goto("harvest", site_id)`: the Harvest page puts the site's row first
   and, when Harvest is open, opens the shell's HarvestScreen straight on that site (its crew picker, or the crew
   already out there); one tap / key at the node, and closing that screen returns to the field (mode
   `harvest_node`). Locked, the page names the site ("Kirimori tea terraces (locked)") with the seal count;
   Back returns to the field. The shell's frame steps aside while the HarvestScreen is up. AreaRuntime's own
   screen is kept only as the fallback for a world without a menu.
3. **The travel map.** New chapter **Scroll > Map** (`page_scroll_map.gd`, a built-in NavRegistry entry
   `scroll/map`, order 50): the Hunto map on parchment (links, towns at their hunto.json spots, the hero's area
   ringed, dojo seals) and the ten towns with explored share and dojo. Confirm "Open map" (or one tap on the map)
   calls `GameMenu.open_map()`, which shows the environment farm's `WorldMap` in a new **view** mode (no travel
   stops, only Close; you still fly from a crane deck and sail from a river dock). While the map is up the shell
   hides its frame and ignores keys and taps (`_covered()`), so the map and the ribbon never overlap or both
   read a key; Esc / Close brings the Map page back. The deck / dock map is unchanged (the tree is paused and the
   touch chips are hidden while it is up, so the menu cannot open over it).
4. **HUD.**
   - The hint card (`hint_card.gd`) sat at y 42 in landscape over the story goal chip (y 58-70); it now sits at
     y 74, under the chip (portrait was already clear). `story_director.gd` hid the goal chip while a card
     existed, but only on its next redraw and nothing redrew it when the card faded, so the chip could vanish
     for a long time: that hide is removed (both show, apart).
   - The contract prompt (`contract_prompt.gd`) ran off the bottom in landscape (touch and desktop) with the
     longest chance list (an earlier try, low Essence: six lines); it is now kept inside the safe area.
   - The Froggle tutorial card (`froggle_tutorial.gd`) placed itself under ContractPanel's readout at the confirm
     step, but `offer_now` never shows that readout; its stale spot (y 52) put the card on the toast line ("The
     light draws a contract circle..."). It only follows the readout when it is visible now.
   - `ContractPanel.open()` (the readout, kept for callers) labelled its buttons "Offer [Space]" / "Leave [K]"
     on touch with 15-unit hit boxes: "Offer" / "Leave", 34 tall, on touch.

Shared-file edits, all marked `# v0.6 nav`: `scripts/world/area_runtime.gd` (`_use_harvest`), `scripts/ui/world_map.gd`
(view mode: three lines), `scripts/ui/hint_card.gd`, `scripts/ui/contract_prompt.gd`, `scripts/ui/contract_panel.gd`,
`scripts/story/froggle_tutorial.gd`, `scripts/world/story_director.gd`, `tests/shots/shots.gd` (one call line in `_nav`;
the `env` scenario reads the shell's HarvestScreen and closes the locked page), `tests/core/test_core.gd` (Scroll
chapters now end with Map; `_v06_nav_followup_tests`).

Tests: `_v06_nav_followup_tests` (dojo towns / numbers / masters / elements, the road, explored share, town
labels). Shots: `tests/shots/nav_followup_steps.gd` (`NavFollowupSteps.run`), called at the end of `nav` and
`nav_portrait`: Journey in Kirimori, Hanyao and Tomoshibi with 1, 2 and 4 seals; Dojos names, masters and seals;
the Kirimori tea terraces node locked then open; Scroll > Map and the WorldMap above the shell (keys do not leak);
the hint card against the goal chip and the contract prompt in landscape (touch). Run with `--resolution 960x540`.

Left for other farms: the WorldMap (environment) clips a town name at the right edge of its sheet (Ishikiri in
portrait); the map could offer a "fly / sail from here" hint per town once decks and docks are in the world db
API. Journey's next-seal text comes from `StoryAct1.journey_rows` (story farm).

### Toasts and tip cards vs the level-up card (integrator ask, Dec 5)
- hud.gd: while a level-up card is up, the toast line moves just under the card (landscape and portrait), so a
  closed-exit or area toast never sits on it. New `levelup_up()` on the HUD (group `hud`).
- hint_card.gd: a tip card holds (hidden, timer paused) while a level-up card is up or queued, then shows.
- shots: `nav_toast` checks both orientations.

### v0.6.1 (integrator asks, Dec 7)
- Scroll > Skills: the class's dash (DashSlot) card shows "Dash, on R" with an R badge and its level-scaled cooldown
  (Game.dash_cooldown). It cannot be picked up, dragged or set in Q / E / F; J or a tap on it says it is fixed on R
  (with the cooldown), and the Confirm button hides for it unless it can evolve. Evolving it still works.
- nav_portrait "Scroll > Map is a chapter ()": the Journey step before the map step leaves the menu open (goto opens
  it), so the map step's tap on the touch Scroll button went through an open, paused menu and the result depended on
  frame order (on slower runs the menu closed and the chip tap hit the field). The map step now closes the menu and
  waits for the field and the touch controls first. New nav / nav_portrait checks for the dash card.
