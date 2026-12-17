# Popple Pets: real-time action combat (action lane)

Action combat in the HD-2D world, on the shared combat core that the turn-based lane wrote and both modes read
(`scripts/core/combat`, `data/combat`; see "Shared combat core" in `docs/changes/turn-based-hd2d.md`, PR 14).
What only 3D needs is action-side: `data/combat/action_moves.json` (world shapes, aerial versions, launch, hover,
slam, Popple commands; an aerial version counts as the same link, so fusions match in both modes) and
`data/combat/action_bosses.json`.
Built beside the Suiren slice without changing it: `action_arena.gd` extends `hd2d_slice.gd`, sets the first-pass
chain and the roaming wilds aside, and puts `HD2DAction` on the hero.

**Feel target** (Jerome, Dec 17): fluid chained combat like Re:Chain of Memories sleights (links in an order fuse
into a finisher, here without cards), now with the third dimension. Read here as: no gap between links, launchers that carry the fight into the
air, aerial versions of every link, slams back down, dodges that cancel anything, and a field-wide Divinity.

**Play:** open `three_d/hd2d/action/action_arena.tscn`, press F6.

| Key | Does |
|---|---|
| WASD, Shift, Space | move, run, jump |
| J / K / L / U (pad X / Y / RB / up) | the class's four skills from `class_skills`; chain 3 to fuse; in the air they play their aerial versions |
| C (pad LB) | dodge, ground or air; cancels any move; just before a hit = Perfect Dodge (slow motion, meter, next hit crits) |
| Q (pad R3) | Divinity when the gauge is full (`Divinity.gain`: links, fusions, KOs, hits taken): up to 10 to 30 foes within its radius |
| Tab (pad L3) | lock on / next target |
| 1 / 2 / 3 | Warrior, Light Bearer, Beast Tamer (stand-in for the class the character creator picks) |
| N / M | a new pack / a swarm of 24 |

| File | Does |
|---|---|
| `act_shapes.gd` (`ActShapes`) | Who a move reaches in world units: single, cone, line, circle. |
| `hd2d_action.gd` (`HD2DAction`) | Input buffer, chain flow and cancel windows, aerial links, launch / hover / slam, fusions, dodge and Perfect Dodge, Divinity cast, Popple assists and Beast Tamer commands, attack tokens, hit-stop. |
| `hd2d_foe.gd` (`HD2DFoe`) | A foe on a `CombatUnit`: stalks a ring, takes a token, telegraphs (red ring), lunges; knockback, launch, juggle float, falls with a real shadow. Tower bosses: poise and stagger, swipe / slam (jump it) / charge, phase 2 with adds. |
| `action_arena.gd`, `.tscn` | The arena on the Suiren meadow: spawning, combat camera (frames the fight, follows the height of a juggle, pushes in on fusions, pulls up for Divinity, shakes), HUD, checks and films. |
| `data/combat/action_bosses.json` | Gusther, Magnar, Radium as action fights (poise, attacks, phase 2, stand-in sheets), their drops. Story data for them is in PR 12. |

**Checks:** `godot --headless --path . res://three_d/hd2d/action/action_arena.tscn -- --test` (exit 0 = all pass):
Lantern Burst air chain, launch height, Tide Flurry, Breakwater, a Perfect Dodge, Tide Ascension hits 10 to 30,
Daybreak Lance and Stampede, Popple hits, Dawn Veil heals, a boss stagger, phase 2 and adds.

**Films:** `godot --path . res://three_d/hd2d/action/action_arena.tscn --write-movie /tmp/a.avi --fixed-fps 30 -- --film=warrior`
(also `--film=classes`, `--film=boss` with `--boss=gusther|magnar|radium`).

**Party:** one master on the field with up to three Popples (`HD2DAction.MAX_POPPLES`); the arena adds a Ripplet as
the third. Switching the main master comes from the systems lane's roster.

## Interface requests

- **Systems lane:** the chosen class id (character creator); set `HD2DAction.gear = ResonanceGear.totals(equipped)`;
  `towers_cleared` for `HD2DAction.ctx`; a summon hook so a newly summoned Popple joins `HD2DAction.party`; the
  Resonance gear stats (bosses drop boxes by name today; contents are yours).
- **Story lane:** when a tower boss appears (after N tower Popples) and the "something powerful rumbles" cutscene;
  `spawn_boss(id, at)` is the call.
- **Turn-based lane:** the core files are yours and arrive here unchanged; this lane adds only action-side data.
  Shape requests: a per-skill flag to mark which skills launch (today `action_moves.json` decides), and whether
  `Divinity.targets` should also take the caster's own side for heal kinds in action mode (it does today).
- Divinity frequency (once per battle or whenever the gauge is full) is open with Jerome; today: whenever full.

## Open

- No new sprite rows: aerial moves reuse slash / rising frames with code motion; bosses are tinted, scaled stand-ins.
- The hero does not faint yet (HP refills at 0, as in the first pass).
- Divinity is open for testing (`HD2DAction.testing`) until tower clears reach it (`HD2DAction.towers`).
