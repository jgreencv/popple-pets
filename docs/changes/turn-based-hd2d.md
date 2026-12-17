# Turn-based battle, HD-2D, first pass (turn-based lane, Dec 17, 2026)

Branch `pets/turn-based`, built on PR 11 (`pets/hd2d-suiren`). Merges after the systems lane.

## Direction (Jerome, Dec 17)
- Battlefield like Final Fantasy Tactics Advance (GBA): cross the terrain with MP, height and steps matter.
- Dofus for the turn: character animation, skill selection, the casting UI and a showcase on every turn.
- MP (move) and AP (act) for masters and Popples, set by their equipment.
- An FFTA team menu: switch members, set their equipment, look at their skills.
- Combat flow like Kingdom Hearts Re:Chain of Memories (chained skills, no cards), with the 3D world's height.
- Divinity: master-level spells a region tower opens, over the whole field in turn-based.
- Dojos: hard turn-based fights, 4 to clear plus 6 optional any time, scaled to the player's level, better EXP
  than the open world. The dojo is optional (wider class branches without it, but no extra depth).

## How a turn plays
1. **Turn order (FFTA CT).** Each unit gains speed / 5 CT per tick; the first to 100 acts. Moving and acting
   costs 100 CT, one of them 80, neither 60. The bar at the top shows the next turns.
2. **Showcase (Dofus).** A band slides in with the unit's portrait, class, AP and MP.
3. **Move with MP.** Blue cells show by themselves; a step up or down more than the unit's **Jump** is not possible.
   Shallows cost 2 MP. Moving and casting can be mixed in any order while MP and AP last.
4. **Chain up to 3 skills with AP.** Picking a skill shows its range (sight, +1 range from above) and the area under
   the cursor, with a damage preview. Each link hits harder (x1.0, x1.1, x1.2), and each link that lands gives
   back **1 MP** (momentum) so the unit can step between links. A chain of 3 in a fusion's order fires the fusion
   (Rising Arc, Pack Rush, Daybreak Lance and so on). This is the Re:Chain sleight without the cards.
5. **Height and position.** From above: up to x1.3 damage and +1 range; from behind x1.25, the side x1.1 (the
   existing damage formula). Knockback (Tide Cleave, Propulse) drops units off ledges: a drop of 2 levels or
   more costs 6% of max HP per level (the dojo rule in `data/dojos/_rules.json`). Jump decides where a unit may walk. A Leap lands next to its target at any height.
6. **Popples.** Each Popple takes its own turns. A master's **Call** brings every bonded Popple within 4 cells of
   the target in for a strike; Pack Rush and Stampede are the fusions built on it.
7. **Divinity.** The gauge fills from links (8), fusions (22), hits taken (6) and KOs (12). Full, with a cleared
   tower, a master casts it: the sky dims, the camera lifts over the board and every foe on the field is hit.

## Classes (first kits)
- **Warrior:** Strike, Leap, Tide Cleave (arc, knockback), Call.
- **Light Bearer:** Strike, Lumen Bolt (range 2-5), Propulse (knockback 2), Light Ward (heal).
- **Beast Tamer:** Strike, Sic 'Em, Call, Bond Roar (POW up around them).
Numbers and fusions are data: `data/combat/skills.json`.

## Shared combat core (with the action lane)
`scripts/core/combat/` and `data/combat/`; both modes read the same skills, fusions, gear and Divinity.
- `CombatUnit`: one fighter; stats from the level curve plus gear; AP, MP and Jump from gear.
- `CombatSkills`: skills (links), fusions (`fuse(seq)`), class kits, chain bonus, momentum MP. The skill fields
  `time`, `reach`, `lunge`, `rise` keep the action names from `data/world/hd2d/chain_moves.json`.
- `CombatGear`: slots and totals come from the systems lane's `ResonanceGear` (`slots_for`, `totals` with set
  bonuses, which carry AP and MP). `data/combat/gear.json` holds the starter items in the Resonance item shape, the
  base AP / MP / Jump before gear, and Jump on items (Jump is not a Resonance stat yet).
- `CombatResolve.hit(skill, attacker, defender, ctx)`: the existing `Damage.compute`; `ctx.mode` "action" applies
  the field scale (x0.35, no variance).
- `Divinity.targets(def, mode, caster, units, ctx)`: "turn" = every foe on the field; "action" = foes within the
  radius, nearest first, capped 10 to 30.
- `DojoBattles`: dojo sets, level scaling, dojo EXP (halls x1.5, challenges x1.25, the open world x1.0), dojo cleared after the 4 required.

## Dojo battle set
Four boards (pass 2): the Suiren yard, the cliff terraces (three plateaus split by 2-level cliffs, ramps on two
rows), the channel (deep water with one raised bridge) and the master's hall (a ring arena with a centre dais and
pillars). Each fight names its board, and the board's `ally_cells` / `foe_cells` place the teams. `DojoBattles.setup`
builds a fight's battle data from that.

`data/combat/dojos/ironcrest_dojo.json` (the warrior road's dojo, named as in the story lane's PR 12): hall battles 1-3 and the master (Old Nami, a placeholder), plus 6 challenges. Halls pay x1.5 EXP, challenges x1.25. Foe level = player
level + the fight's offset (+1 to +5). Play one with `-- --dojo=ironcrest --fight=hall_4 --level=8`.

## Checks
`godot --headless --path . res://three_d/hd2d/turn/tb_battle.tscn -- --test`: 20 checks (fusions, gear AP/MP,
Jump, knockback and falls, high ground, action scale, Divinity in both modes, CT order, dojo set, scaling, EXP, every dojo fight's start cells).

## Interface requests (systems lane)
- `jump` as a Resonance stat key (today it is summed in `CombatGear.bonus`).
- The base AP / MP / Jump per owner kind in `data/gear/resonance.json`, if it should live there.
- The player's master: class, level, gear and party from the save (today they come from the board file).
- Tower clears (`tower_r1_tide`, ...) as save flags, to open Divinity.
- Dojo progress (`cleared` battle ids) and EXP awards on the save; class advancement when a dojo is cleared.
- An entry point from the dojo door in the HD-2D slice into `tb_battle.tscn` with `dojo` and `fight`.

## Pass 2 (Dec 17)
- The battle film knocks Kindlit 2 levels off the mound with Tide Cleave on camera.
- Every scripted film step obeys AP, MP and range (the first film let one Leap through at 7 AP with 6, and from range
  1); Koi Charm in formation gives Ren the 7 AP the Rising Arc chain needs, and Ren steps back with the momentum MP
  to Leap in.
- AI and the film walk toward a foe by real walking cost (cliffs and Jump), so units no longer stall on a ledge.
- Call is scored lower by the AI (it was cast 3 times a turn).
- The demo board's team is 2 levels above its foes; dojo fights set every level from the player's.
- `#` cells draw as rocks or pillars standing above the ground.

## Open
- Rival masters reuse the hero sheet with a tint; Popples have no hurt or faint frames yet.
- "Re:Chain" read as Kingdom Hearts Re:Chain of Memories (from Jerome's Dec 17 call: "Kingdom Hearts Rechain ...
  not the card play ... I like the chaining of skills").
- Gear is set in formation (before the first turn); in a fight the menu is read-only.
- Light Contract in turn-based fights is not wired yet (the dojo v0.6 contract code is 2D).

## Pass 3 (Dec 17): Light from Popple chain moves, party caps

Jerome's rules: Divinity casts whenever the Light gauge fills, not once a battle. Light never comes from defeating
enemies. It builds from chain moves with your Popples. Being near a Popple, or that Popple's own gauge filling,
unlocks a chain move with you, and it plays a Resonance animation. Popples in the same set as you build more,
Lillyflower first. Party caps: up to 3 masters and 3 Popples on the turn-based field, with masters per fight
growing by region (1 in Hunto).

- **Shared core**: the gauge is the systems lane's `LightGauge` (scripts/core/light_gauge.gd, data/light_gauge.json)
  and its matching-set rule `ResonanceGear.resonance_mult`. New beside it: `PoppleChain`
  (scripts/core/combat/popple_chain.gd, data/combat/popple_chain.json), which decides when a master's move is a
  chain move and feeds the gauge. The action lane can use it with distances in world units.
  - A Popple within 2 cells (3.0 units in action) chains with every link of the master's turn; it strikes alongside
    on its first join, later joins are Resonance alone.
  - A Popple farther away chains once its own bond gauge is full (its hits fill it, hits taken fill it a little);
    that spends the bond.
  - Each chain move adds player_move + popple_move + chain_link; a chain move that finishes a fusion adds finisher.
    Kills and hits taken add nothing.
- **Turn-based**: the HUD gauge is now LIGHT, Popples show a gold bond bar under their HP, the Resonance animation is
  a ribbon of light between master and Popple with rings and "+N Light" (pink with a matching set). Divinity's button
  shows whenever Light is full; casting empties it.
- **Sets**: Ren wears three Lillyflower master pieces; Froggle and Gillbub wear the forged Lillyflower armband and
  backpack. Two matching Popples give x1.30 on every gain. `CombatGear` reads `set:<set>:<slot>` and
  `forge:<blueprint>` ids.
- **Party caps**: `DojoBattles.party()` trims a team to `Roster` caps (1 master in Hunto, 3 Popples, 6 on the field).
  Foes are not capped by masters (hall 4 keeps its three), but no side passes six.
- **Popple AI** prefers cells within chain reach of its master.
- Checks: 31 pass (11 new: no Light from kills or hits taken, chain by proximity, chain by full bond, set Resonance,
  repeat Divinity, Hunto one master, field of six). Film: 9 of 9 pass; video Popple-TurnBased-pass3-light-chains.mp4.
- Open: foes build Light too but cannot cast Divinity yet (no foe Divinity design); whether a close Popple should
  chain with every link or once per turn is a tuning call.
