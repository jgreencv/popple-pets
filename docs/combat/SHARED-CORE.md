# Popple Pets: shared combat core

One set of fighters, moves, fusions and Divinity for **both** combat modes: real-time action combat in the 3D world
and the turn-based grid. Everything here is plain `RefCounted` code and JSON with no scene nodes, so both lanes call
it the same way. It reuses the v0.6 rules underneath: `Stats`, `Damage.compute`, `Elements`, `ClassData`,
`PoppleSpecies`.

**Units:** 1 world unit = 1 grid cell. Ranges, sizes, launch heights and Divinity radius are all in these units, so
the grid passes cell centres and gets the same answers as the world.

| File | Does |
|---|---|
| `scripts/combat_core/cc_unit.gd` (`CCUnit`) | One fighter: side, kind (master, popple, wild), kit, level, stats at level, types, hp, MP, AP, shield, Divinity meter, marks, `pos` (x, z = cell, y = height), facing, airborne. `CCUnit.master(class_id, level)`, `CCUnit.popple(species, level)`. `node` is a free slot for the lane's actor. |
| `scripts/combat_core/cc_points.gd` (`CCPoints`) | Turn-based MP and AP base by kind (`data/combat_core/points.json`). Gear comes from the systems lane: `CCUnit.apply_gear(ResonanceGear.totals(equipped))` adds hp, pwr, grd, spr, spd, ap and mp (set bonuses included). Action mode ignores MP and AP. |
| `scripts/combat_core/cc_kits.gd` (`CCKits`) | Class kits (`data/combat_core/class_kits.json`): 3 link moves per kit, each with an aerial version, the kit's fusions and its Divinity. Maps every v0.6 class id onto a kit. |
| `scripts/combat_core/cc_shapes.gd` (`CCShapes`) | Who a move reaches: single, cone, line, circle, field; vertical reach for aerial and ledge play; flank (front, side, rear); soft lock-on. |
| `scripts/combat_core/cc_resolve.gd` (`CCResolve`) | One hit through `Damage.compute`: height difference, flank, airborne juggle (x1.15), fusion bonus (x1.5). `mode = &"action"` scales power by 0.35 (combat.md 3.2), `&"turn"` does not. Charges the meter. |
| `scripts/combat_core/cc_chain.gd` (`CCChain`) | The chain of 3 links and fusion matching. Action: one link per press, aerial moves add aerial tags. Turn-based proposal: one link per ally action in a round, so allies acting in order fuse too. |
| `scripts/combat_core/cc_divinity.gd` (`CCDivinity`) | Field-wide master spells: unlocked by towers cleared, charged in play, `cast()` picks up to `cap` (10 to 30) units within `radius`, nearest first, heals allies where the spell says so. |

## Kits (first pass, numbers to tune)

| Kit | Link 1 (J) | Link 2 (K) | Link 3 (L) | Divinity |
|---|---|---|---|---|
| Warrior | Slash / Air Slash | Rising Cut (launch) / Tide Dive (slam) | Iron Lunge / Sky Lunge | Tide of a Thousand Edges, r 13, up to 30 |
| Light Bearer | Lumen Bolt / Lumen Rain | Propulse / Sky Propulse | Light Ward | Dawn Verdict, r 14, up to 30, mends allies |
| Beast Tamer | Kunoichi Knife / Knife Fan | Sic (a Popple dashes in) | Bond Stack (the pack strikes, marks) | Stampede of the Bond, r 12, up to 20 |

## How each lane uses it

- **Action (three_d/hd2d/action):** a `CCUnit` per actor, `pos` copied from the node each frame; presses go to
  `CCKits.link_move(kit, slot, airborne)`, targets from `CCShapes.pick`, damage from `CCResolve.hit(.., &"action")`,
  links into `CCChain`, the meter into `CCDivinity`.
- **Turn-based:** a `CCUnit` per grid piece with `pos = Vector3(cell.x + 0.5, height, cell.y + 0.5)`; MP and AP from
  `CCPoints`; a skill's `ap` and `cd_turns` from the same move dictionary; damage from `CCResolve.hit(.., &"turn")`;
  Divinity from the same `CCDivinity.cast`.

## Interface requests to other lanes

- **Systems:** the chosen class id (character creator); gear totals arrive through `CCUnit.apply_gear(ResonanceGear.totals(equipped))`; `towers_cleared` for `CCDivinity.unlocked`; a hook when a Popple is summoned so the action
  lane can add it to the fight.
- **Story:** tower clears, and which Divinity each tower grants (today: one per kit).

Checks: `godot --headless --path . --script res://tests/combat_core/test_combat_core.gd` (exit 0 = all pass).
