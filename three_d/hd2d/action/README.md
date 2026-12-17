# Popple Pets: real-time action combat (action lane)

Action combat in the HD-2D world, on the shared combat core (`scripts/combat_core`, `docs/combat/SHARED-CORE.md`).
Built beside the Suiren slice without changing it: `action_arena.gd` extends `hd2d_slice.gd`, sets the first-pass
chain and the roaming wilds aside, and puts `HD2DAction` on the hero.

**Feel target** (Jerome, Dec 17): fluid chained combat ("re:chain": links that flow into each other, ordered sets
that fuse), now with the third dimension. Read here as: no gap between links, launchers that carry the fight into the
air, aerial versions of every link, slams back down, dodges that cancel anything, and a field-wide Divinity.

**Play:** open `three_d/hd2d/action/action_arena.tscn`, press F6.

| Key | Does |
|---|---|
| WASD, Shift, Space | move, run, jump |
| J / K / L (pad X / Y / RB) | the kit's three links; chain 3 to fuse; in the air they are the aerial moves |
| C (pad LB) | dodge, ground or air; cancels any move; just before a hit = Perfect Dodge (slow motion, meter, next hit crits) |
| Q (pad R3) | Divinity when the meter is full: up to 10 to 30 foes in the field |
| Tab (pad L3) | lock on / next target |
| 1 / 2 / 3 | Warrior, Light Bearer, Beast Tamer (stand-in for the class the character creator picks) |
| N / M | a new pack / a swarm of 24 |

| File | Does |
|---|---|
| `hd2d_action.gd` (`HD2DAction`) | Input buffer, chain flow and cancel windows, aerial links, launch / hover / slam, fusions, dodge and Perfect Dodge, Divinity cast, Popple assists and Beast Tamer commands, attack tokens, hit-stop. |
| `hd2d_foe.gd` (`HD2DFoe`) | A foe on a `CCUnit`: stalks a ring, takes a token, telegraphs (red ring), lunges; knockback, launch, juggle float, falls with a real shadow. Tower bosses: poise and stagger, swipe / slam (jump it) / charge, phase 2 with adds. |
| `action_arena.gd`, `.tscn` | The arena on the Suiren meadow: spawning, combat camera (frames the fight, follows the height of a juggle, pushes in on fusions, pulls up for Divinity, shakes), HUD, checks and films. |
| `data/combat_core/tower_bosses.json` | Gusther, Magnar, Radium (tower 1, stand-in sheets), their drops. |

**Checks:** `godot --headless --path . res://three_d/hd2d/action/action_arena.tscn -- --test` (exit 0 = all pass):
Skyfall air chain, launch height, Tide Flurry, a Perfect Dodge, Divinity hits 10 to 30, Light Bearer and Beast Tamer
fusions, Popple hits, a boss stagger, phase 2 and adds.

**Films:** `godot --path . res://three_d/hd2d/action/action_arena.tscn --write-movie /tmp/a.avi --fixed-fps 30 -- --film=warrior`
(also `--film=classes`, `--film=boss` with `--boss=gusther|magnar|radium`).

## Interface requests

- **Systems lane:** the chosen class id (character creator); set `HD2DAction.gear = ResonanceGear.totals(equipped)`;
  `towers_cleared` for `HD2DAction.ctx`; a summon hook so a newly summoned Popple joins `HD2DAction.party`; the
  Resonance gear stats (bosses drop boxes by name today; contents are yours).
- **Story lane:** when a tower boss appears (after N tower Popples) and the "something powerful rumbles" cutscene;
  `spawn_boss(id, at)` is the call.
- **Turn-based lane:** same kits, fusions and Divinity through the core; nothing here touches the grid.

## Open

- No new sprite rows: aerial moves reuse slash / rising frames with code motion; bosses are tinted, scaled stand-ins.
- The hero does not faint yet (HP refills at 0, as in the first pass).
- Divinity is unlocked for testing (`ctx = {"testing": true}`) until towers exist.
