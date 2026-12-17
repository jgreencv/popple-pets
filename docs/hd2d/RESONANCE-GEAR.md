# Resonance gear (Jerome, Dec 17)

Owned by the systems lane. Rules in `scripts/core/resonance_gear.gd` (pure, no autoloads), numbers in
`data/gear/resonance.json`, checks in `tests/gear/test_resonance.gd`. Feel references (a famous Korean MMO's gear
levels and boss boxes, a French tactics MMO's slot list) are feel only: nothing is copied from them.

## What Jerome asked for
- Gear levels up with drops from beaten Popples.
- Rare Popples live only in towers.
- In a tower, once enough Popples are beaten, a cutscene: the tower rumbles, something powerful stirs, then "the
  boss has appeared". Boss fights are optional, in action combat, and drop boxes toward a set.
- The first three tower bosses are **Gusther, Magnar and Radium**. Tower 1 drops the weapon box, tower 2 the
  sub-weapon (masters only), tower 3 the necklace. Each boss drops its own version of its piece.
- A tower master fight clears the tower.
- Set pieces also come through normal play and the marketplace.
- Popples have 3 gear slots; masters have a full slot list.

## Crowns, fashion and the gift (Jerome, Dec 17)
- A head slot holds the crown: each region's fourth tower boss drops that region's crown box. Region 1's crown is
  the **Lantern Crown** (set Lillyflower, head piece). Crowns should look gorgeous.
- Gear changes the look; **fashion** slots (fashion_head, fashion_body, fashion_weapon, fashion_back) change only
  the look, with no stats. `ResonanceGear.shown_look(loadout, slot)` picks what shows.
- **Make Believe crown**: every player has it from the start, gifted in the Pale Keep (story mode start; in the
  open world, on arrival). +25% EXP while worn (stat `exp`, a percent). It does not level. Its pixel version is
  drawn from the brand crown still (make-believe/star-to-crown) and sits on the hero's head in the game.
- `ResonanceGear.unique_item(id)`, `ResonanceGear.starting_inventory()`.

## Popple gear (Jerome, Dec 17)
- A Popple's three slots: **armband, backpack and a small crown**. You put them on your Popples.
- Popple equips drop mostly in towers, as blueprints (tower bosses 50%, tower Popples 4%, the field rarely).
- A blueprint is **forged** with materials harvested in dungeons, then **upgraded** (+1 to +10) with more
  materials, not shards: root amber, glow moss, lantern silk, star flake (first-pass names).
- `ResonanceGear.forge(blueprint, bag)`, `ResonanceGear.enhance(item, bag, roll)` (pays materials for Popple gear),
  `ResonanceGear.blueprint_drop(source, roll, pick)`.
- The first three towers of a region can be taken in any order; the crown tower comes after.

## How we read it (please check)
- **Lillyflower** is Hunto's set, spread across the towers (confirmed by Jerome, Dec 17), so Gusther drops
  "Gusther's Lillyflower Blade" in a box.
- **"Each boss drops its own version"**: each tower's boss drops that tower's piece, with a small lean of its own
  (Gusther power, Magnar guard, Radium spirit). It could also mean every boss drops every piece.
- Tower 4 (the Lantern Crown) drops the crown piece; its boss is Orian (Jerome, Dec 17). Tower ids match the story
  lane: thunderkiln, cloudstair, drowned_spire, lantern_crown.

The transponder is part of Resonance gear: the first master slot (`transponder`), with items `transponder_rings`, `transponder_watch` and `transponder_whistle`. Same gear in Popple Pets and Z World; only the look differs per world (Jerome, Dec 17). It may vary a little per class.

## Matching sets and the Light gauge (Jerome, Dec 17)
- You gain more Resonance when your Popples wear the same set as you. Lillyflower is the first set for both you and
  your Popples (Popple armband, backpack and small crown are Lillyflower pieces).
- A Popple matches when it wears 1+ piece of a set you wear 2+ pieces of. Each matching Popple out raises Light gained
  by 15%, up to 3 (proposal). `ResonanceGear.matching_popples()` and `resonance_mult()`.
- **Light gauge** (`scripts/core/light_gauge.gd`, `data/light_gauge.json`), shared combat core: Light builds from the
  player's and Popples' chain moves (player move 4, Popple move 4, chain link 6, finisher 15; kills 0), up to 100.
  A full gauge lets the player cast Divinity; casting empties it. Set `gauge.mult` from `resonance_mult()` at the
  start of a fight. How Divinity is cast stays with the combat lanes.

## The model, for the combat lanes
- Stats: `hp, pwr, grd, spr, spd` (the same keys as `Equipment`) plus `ap` and `mp` for the turn-based grid, and
  `exp` (percent more EXP).
- Master slots (13): weapon, offhand (sub-weapon), head, body, legs, feet, charm (the 7 `Equipment` slots), then
  necklace, ring_1, ring_2, earring_1, earring_2, belt. Popple slots (3): armband, backpack, small_crown.
- Item: `{id, name, slot, owner_kind, set, version, level 0..20, resonance, stats, look, no_levels}`.
- Fashion slots: fashion_head, fashion_body, fashion_weapon, fashion_back (look only).
- `ResonanceGear.totals(loadout)` returns the stat totals for one master or one Popple: item stats at their levels
  plus set bonuses (Lillyflower: 2 pieces +10 hp, 3 pieces +1 AP, 4 pieces +1 MP). Combat adds these to its own numbers.
- Levels: +1 to +15, then Echo I to Echo V (16 to 20). Each try costs shards (resonance shards up to +15, tower
  shards after). Levels 1 to 5 always work; after that the chance falls. A failed try loses only the shards and
  builds resonance, a bonus to the next try (+2% each, up to +50%), reset on success. Echo III adds 1 AP, Echo V
  adds 1 MP.
- Towers: `boss_due(tower, beaten)` (30, 35, 40, 45 Popples), `boss_lines(tower)` for the cutscene,
  `boss_drop(tower, set, roll)` (a box at 35 / 30 / 25 / 20%, always tower shards), `open_box(box, owner_kind)`.

## Not built yet
Crown art beyond the Make Believe crown, fashion items, tower scenes, rare tower Popples, the boss and master fights (action combat lane), the gear screen, the
marketplace, and saving gear (it will join `Equipment` in the save once the gear screen exists).
