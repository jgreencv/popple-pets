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
| Q (pad R3) | Divinity whenever the Light gauge is full: up to 10 to 30 foes within its radius |
| Tab (pad L3) | lock on / next target |
| 1 / 2 / 3 | Warrior, Light Bearer, Beast Tamer (stand-in for the class the character creator picks) |
| N / M | a new pack / a swarm of 24 |

| File | Does |
|---|---|
| `act_shapes.gd` (`ActShapes`) | Who a move reaches in world units: single, cone, line, circle. |
| `hd2d_action.gd` (`HD2DAction`) | Input buffer, chain flow and cancel windows, aerial links, launch / hover / slam, fusions, dodge and Perfect Dodge, Divinity cast, Popple assists and Beast Tamer commands, attack tokens, hit-stop. |
| `hd2d_foe.gd` (`HD2DFoe`) | A foe on a `CombatUnit`: stalks a ring, takes a token, telegraphs (red ring), lunges; knockback, launch, juggle float, falls with a real shadow. Tower bosses: poise and stagger, swipe / slam (jump it) / charge, phase 2 with adds. |
| `orian_fight.gd` (`OrianFight`) | Orian, master of the Lantern Crown (tower 4): the ring of lanterns, dimming, the dark, relight to pin, the Eclipse, stained-glass wings and crown drawn in code. |
| `action_arena.gd`, `.tscn` | The arena on the Suiren meadow: spawning, combat camera (frames the fight, follows the height of a juggle, pushes in on fusions, pulls up for Divinity, shakes), HUD (status plate, Chain links, skill command list, hit counter, boss name plate, all in the shared `HD2DUI` look), checks and films. |
| `data/combat/action_bosses.json` | Gusther, Magnar, Radium and the tower master Orian as action fights (poise, attacks, phase 2, Orian's lantern numbers, stand-in sheets), their drops. Story data for them is in PR 12. |

**Light gauge** (Jerome, Dec 17: Divinity "whenever the gauge fills"). Action combat uses the shared `LightGauge`
from PR 11 (`scripts/core/light_gauge.gd`, `data/light_gauge.json`). Light comes only from Resonance moves: the first
link of a chain (`player_move`), each later link (`chain_link`), a commanded Popple move such as Call or Sic
(`popple_move`) and a fusion finisher (`finisher`). Kills, hits taken, Perfect Dodges and the Popples' own nips give
none. `light.mult = ResonanceGear.resonance_mult(gear, popple_loadouts)`, so matching Lillyflower sets fill it faster.
About three fused chains with your Popples fill it; Q spends it.

**Orian, master of the Lantern Crown** (tower 4; story in PR 12). A crowned lantern-moth with stained-glass wings.
Six lanterns ring the floor and Orian dims the lit one nearest it every 6 s (4 s enraged). Outside every lantern's
light it is veiled: it takes a fifth of the damage and blinks behind you to strike from the dark. Touch a dark
lantern to relight it; if Orian is close, it is pinned in the light (4 s, more damage, any launcher lifts it).
Every relight makes the crown burn brighter and Orian a little softer. At half health it snuffs every lantern and
calls the Eclipse: relight one before it lands to break it and pin Orian, or dodge it. A Divinity relights every
lantern. Drop: Orian's Lillyflower Crown Box (head slot). Film: `--film=boss --boss=orian`.

**Checks:** `godot --headless --path . res://three_d/hd2d/action/action_arena.tscn -- --test` (exit 0 = all pass):
Lantern Burst air chain, launch height, Tide Flurry, Breakwater, a Perfect Dodge, Tide Ascension hits 10 to 30,
Daybreak Lance and Stampede, Popple hits, Dawn Veil heals, a boss stagger, phase 2 and adds; Light from a fused
chain, none from nips or kills, the x1.15 matching-set Resonance; Orian: a fifth of the damage in the dark, a
lantern dims, a touch relights and pins, a launcher lifts it while pinned, the Eclipse and its break, a Divinity
relights every lantern, the crown box.

**Films:** `godot --path . res://three_d/hd2d/action/action_arena.tscn --write-movie /tmp/a.avi --fixed-fps 30 -- --film=warrior`
(also `--film=classes`, `--film=boss` with `--boss=gusther|magnar|radium|orian`).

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
- **Systems lane:** the Popples' worn gear for `HD2DAction.popple_loadouts` (set Resonance counts it); a public way
  for the hero to let go of a ledge (action calls `HD2DHero._drop_off()` when a skill is pressed while hanging in a
  fight); the tower 4 interior for Orian (the film uses the meadow after dark); `hd2d_room.gd` `_vine_img` writes
  pixel y = -1 when the arena builds (a harmless error in the log).
- **Turn-based lane / shared core:** tower 4's Divinity, Thousand Lanterns (PR 12 story data), is not in
  `data/combat/divinity.json` yet.

## Open

- No new sprite rows: aerial moves reuse slash / rising frames with code motion; bosses are tinted, scaled stand-ins.
- The hero does not faint yet (HP refills at 0, as in the first pass).
- Divinity is open for testing (`HD2DAction.testing`) until tower clears reach it (`HD2DAction.towers`).
