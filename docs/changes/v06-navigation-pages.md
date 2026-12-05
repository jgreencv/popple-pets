# v0.6 navigation: the pages (Worker 2) · Dec 5, 2026

Part of the v0.6 navigation lane (NAV-SPEC sections 8 and 9). The shell (menus.gd, NavPage, NavFrame, the
registry, hub, system, harvest and hero gear pages) is Worker 1's; this part is the pages the shell shows.
All pages extend `NavPage` and use only the section 5 interface; they draw themselves (`clip_contents`, no
paint-over clipping) and keep `sel`, their mode and a picked card across rotation.

## Pages (scripts/ui/nav/)
- `page_bag.gd` (`bag`): filter tabs All / Items / Gear / Goods / Key (one tap), a grid of 34-unit cells
  (38 in portrait) with rarity trim and counts, the "9 / 40" counter and petals, a fixed detail pane.
  Use flow: select, Confirm "Use", the pane becomes the target list (hero first, then the party, HP bars,
  refused targets disabled with the reason), select a target to see "+20 HP", Confirm "Give" uses one and stays
  while any are left; Back returns. Gear opens `hero/resonance` (sets) or `hero/gear` with the slot (pieces);
  Goods are read only and "Sell" opens the Harvest market. `on_enter(uid)` makes that Popple the preferred target.
  Keys: arrows in the grid, Up from the top row moves to the filter tabs (A / D change filter, Down returns).
- `page_popples.gd` (`popples`, the old Bond tab): evolve banner, six party cards (sprite, name, level, HP bar,
  bond pips, "Out" on the first three, KO), reserve chips (Harvest list, mounts, the test row) and a detail pane
  (species, elements, role, level and XP, five stats, HP, bond and mood, basic / combat / field moves, the
  evolution line and what the next stage needs). Row order as the ceremony tests need: ready evolutions, members,
  the test "ready an evolution" row, Harvest, mounts. Confirm (or a second tap) on a member opens Bring out /
  Evolve / Use item. Evolve keeps today's flow (close, `Game.evolve_popple`, `EvolutionScene.run`, respawn).
- `page_scroll_log.gd` (`scroll/log`): parchment spread; list on the left page (one page in portrait, list under
  the entry), entry on the right: sprite or ink silhouette, number, status (Partner / Contracted / Seen /
  Unknown) with a red seal, elements, habitat, the species note, knowledge bar. The list comes from
  `data/popples_25.json` (first stages, in number order, Fox Kit first), not from a constant.
- `page_scroll_skills.gd` (`scroll/skills`): the v0.4 board ported intact (loadout chips, Q / E / F slots,
  cards with the I-II-III track and the Evolve chip, details, milestone tiers, drag and drop with a ghost).
  Change from the spec: J / Confirm on a card evolves it when ready, otherwise picks it up; then Q / E / F, or
  A / D and J, or a tap on a slot sets it; Back puts it down. `wants_slot_keys()` is true while a card is picked.
  Tap a card (picks it), then tap a slot; a second tap on the selected card evolves it. 1 / 2 and LT swap
  loadouts. `card_rect(i)`, `slot_rect(i)` and `row_rect(i)` are public (page-local, scrolled).
- `page_scroll_dojos.gd` (`scroll/dojos`): the four contract ids (tide, mist_temple, kiln_court, lantern_river)
  with working names, towns and elements, a seal tally and a red stamp per beaten dojo. Open for `register_rows`.
- `page_scroll_journey.gd` (`scroll/journey`): the Act 1 story goal and steps (stamped when done) and the ledger
  of counters. Open for `register_rows` (appended rows join the ledger).
- `page_hero_road.gd` (`hero/road`): the old Hero tab on lacquer (hero card, road to the cap, milestones).
- `scroll_paper.gd` (`ScrollPaper`): shared drawing (parchment spread, seals, lacquer cards, cells, focus rings,
  bars, pips, element tags, code-drawn item and goods icons, Popple sprites cropped from their sheets, spatial
  focus) and `ScrollPaper.Model`, the pure models behind the pages (Popples row order, log order and status,
  dojo rows, story rows) so the core tests can check them without autoloads.

## Core
- `scripts/core/bag.gd`: optional `"cat"` key on items (`item` or `key`, default `item`), `Bag.cat_of(id)`.
- `scripts/core/bag_view.gd` (`BagView`): `entries(bag, gear_bag, equipment, goods, filter)` and
  `targets(bag, item, hero_name, hero_hp, hero_max, members)`, pure. Equipment is read through `has_method`
  (`owned_for`, `equipped_id`, `item`), so it works before and after Worker 1's `Equipment` lands.

## Tests
- `tests/core/test_core.gd`: `_v06_nav_pages_tests(db)` (one call line): BagView per filter and empty, item
  categories, targets disable full-HP and knocked-out targets, Popples row order with and without a ready
  evolution, log order and the four statuses, the four dojo rows.
- `tests/nav_pages_harness.gd`: runs every page in a stand-in frame without the shell, landscape and portrait:
  `xvfb-run -a godot --path . --resolution 960x540 --script res://tests/nav_pages_harness.gd -- OUT [portrait]`.
- `tests/shots/nav_pages_steps.gd` (`NavPagesSteps.run(shots, g, portrait)`): the page steps for the `nav`
  and `nav_portrait` scenarios (Popples actions and Bring out, Bag tea on a hurt Popple, the Scroll chapters,
  Skills pick and set to E, Hero road), for the lead to call from shots.gd after the merge.

## Uses from the shell beyond section 5
`shell.goto(route, arg)` (Use item, Gear "Open"), `shell.close()` (Evolve) and `shell._harvest` (Goods "Sell"),
all from section 9, called through `has_method` / `get` so a missing one only shows a message.
