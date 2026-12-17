# Popple Pets: the bigger plan (Jerome, Dec 17)

Jerome's Dec 17 notes, set against what the game already has, and turned into a build order. Names of other
games are feel references only: nothing is copied from them (no names, art, code or assets).

Also on the gap analysis canvas as the page "Popple Pets: the bigger plan".

## What he asked for

| # | Feature | What it is | What exists already | Phase |
|---|---|---|---|---|
| 1 | House interiors | Step inside a house. Reference: a cozy tree-hollow room, round window, vines, root walls, straw beds. | Nothing in 3D. The 2D game draws a home-town street in code. | A |
| 2 | Summon and contract light | A notification and a light animation when you summon a Popple and when you try to make a contract with one. | The 2D Light Contract: glyph circle, the Essence star spiralling into your hand, a ring of light, a name card. | A |
| 3 | Character creator | Skin colour, race, class path, 5 to 10 hairstyles (the feel of a bright side-scrolling online game), eye looks, name. | 2D creation: hero, name, race (5), path (3), weapon. No hair, eye or skin choice. | A |
| 4 | Autosave | Progress saves by itself. | 2D `user://save.json`, autosave on scene change. | A |
| 5 | Two ways in at login | Open world (what we play now) and Story mode. | 2D title: Continue, New game, Skip tutorial. | A (menu), B (story) |
| 6 | Story mode intro | Why Popples are summoned and how you get into the world. | Act 1 opening as 2D scenes and data: home town, login night, the crossing, waking on the Suiren docks, the Froggle tutorial. | B |
| 7 | Item cutscenes | Short cutscenes when you get your map, your first Popple and your first weapon (the feel of a sea-faring cel-shaded adventure: the camera closes in, the hero holds it up, a banner). | None. | B |
| 8 | Three roads from the first town | Suiren opens three ways, one per class dojo: Warrior, Light Bearer, Beast Tamer. You go to your class's dojo first. | 3 paths in data: Sword Master, Light Bearer, Beast Tamer. 4 elemental dojos per region. | C |
| 9 | Class story paths and evolution | Each class has its own story path; you learn skills and evolve the class. | Class path trees (22 classes, rank levels, branches). No class story yet. | C |
| 10 | 4 classes per region | Each region has 4 classes to learn and progress through. | 4 dojos per region (elements). | C |
| 11 | Region towers | After your class dojo, the region's 4 towers open: huge towers into the sky (the feel of the dungeon towers in a desert-kingdom anime). Clear a region's towers to move on. | Regions are data; skyships join regions. | D |
| 12 | Factions | Groups racing you for the towers' power. | Act 1 has the Binders, the Hollows and Ren's boat. | D |
| 13 | Divinity | Clearing a tower gives Divinity: master-level spells that hit the whole field in turn-based battles (the feel of a handheld tactics game), and 10 to 30 Popples or enemies at once on the action grid. | Chain fusions in the 3D slice; skill evolution in 2D. | D |
| 14 | Resonance gear | Gear levels up with drops from beaten Popples. Tower bosses Gusther, Magnar and Radium drop set-piece boxes (weapon, sub-weapon, necklace) after enough Popples fall and a cutscene announces them; optional fights; a tower master clears the tower. Popples have 3 slots, masters a full list. Also from play and the marketplace. | GearSet (element attunement) and Equipment (7 worn slots). | D (rules now) |

## Classes (Jerome, Dec 17, later message)
- Four classes per region; class advancement clears once per region.
- Class dojos are optional. Clearing one opens that class's **derivatives** (breadth: branch classes and their
  skills). Skipping it is allowed; you just keep fewer derivatives open.
- Class **depth** (the class level) grows only by class EXP from play. Dojo battles give the most EXP: 4 to clear
  a dojo, 6 more optional, any time, scaled to your level (the turn-based lane builds the battles).
- Rules: `scripts/core/class_progress.gd`, data `data/class_progress.json`, checks
  `tests/gear/test_class_progress.gd`. Our reading: region 1's four are the three starting paths plus one class of
  the region, not named yet.

## Crowns, fashion and the Make Believe crown (Jerome, Dec 17)
- Each region's fourth tower drops its crown, the head piece of that region's set (region 1: the Lantern Crown).
- Gear changes how your tamer looks, and fashion items change only the look.
- Popples wear an armband, a backpack and a small crown, forged from tower blueprints and upgraded with materials
  harvested in dungeons.
- The first three towers of a region can be taken in any order; factions are met along the way whatever you pick.
- Every player starts with the **Make Believe crown** (+25% EXP while worn), gifted in the Pale Keep when you
  arrive as light, before crossing into the Popple world. In the open world it is gifted on arrival. It is drawn
  from the brand crown and shows on the 30 px hero.
- Details in docs/hd2d/RESONANCE-GEAR.md.

## Lanes (from Dec 17)
Systems (this lane: summon and contract light, creator, autosave, interiors, class mechanics, Resonance gear), Story,
Action combat and Turn-based combat (the grids and Divinity in battle) run side by side and merge, systems first.

## Build order

**Phase A, now, on draft pull request 11** (open-world login play stays as it is)
1. Summon and contract light with notification cards.
2. Character creator with autosave, and a start menu: Continue, New character, Open world, Story mode (next).
3. The first house interior, from his reference.

**Phase B: Story mode**
4. The Act 1 opening in 3D: why Popples are summoned, the crossing, waking on the Suiren docks.
5. An item cutscene system, used three times: the map, the first Popple (the Froggle contract), the first weapon.

**Phase C: Classes**
6. Suiren's three roads, each to one class dojo.
7. The first class dojo as the big turn-based grid (the old Step 3).
8. One class story path and the first class evolution.

**Phase D: Towers** (the Resonance gear rules and data are already in: docs/hd2d/RESONANCE-GEAR.md)
9. The first region tower: the outside from far away, then 3 floors to climb.
10. One faction rival on the tower.
11. Divinity: earned at the top, one spell, cast on both the turn-based grid and the action field.

**Phase E: Repeat with kits**: the other regions, 4 classes each, more towers, more Divinity.

The old Step 2 (a Popple zone with chase, knowledge and contracts) feeds phases A and C: contracts now come in
Phase A, the zone comes with the roads in Phase C.

## Settled (Jerome, Dec 17)
- Warrior is the Sword Master path renamed (the id stays `sword_master` so saves keep working).
- Lillyflower is Hunto's set, one piece per tower boss: Gusther (Thunderkiln, weapon), Magnar (Cloudstair,
  sub-weapon), Radium (Drowned Spire, necklace), Orian (Lantern Crown, the crown). First three in any order.
- 4 classes per region = the 4 halls of your path's class dojo, each opening one class (story lane, PR 12). The
  dojo is optional; class advancement by EXP opens the towers.
- The rival is Taiga (story lane).

## Transponders (working spec, Jerome on a call, Dec 17)
A transponder is the nanite device that forms the player's weapons, shared by Popple Pets and Z World. It is the
first thing a player picks, before the class (after Zeke's story; Zeke uses rings).
- **Rings:** Warrior affinity ("rings usually do better with swords").
- **Watch set:** Light Bearer affinity; wizards add a grimoire-like book that turns into nanites.
- **Whistle:** Beast Tamer affinity.
Affinity makes the matching class easier (proposal: off-affinity class EXP x0.8, switching costs x1.5). Any
transponder can take any class. Data: `data/class_progress.json` (transponders), rules in `ClassProgress`. No UI yet;
the creator will gain a transponder step before Path.
The transponder is part of Resonance gear: the first master slot (`transponder`), with items `transponder_rings`, `transponder_watch` and `transponder_whistle`. Same gear in Popple Pets and Z World; only the look differs per world (Jerome, Dec 17). It may vary a little per class.


## Roster and party size (Jerome on a call, Dec 17)
- You start as the region 1 race (Hunfolk, Hunto). Each region lets you recruit one master from that region's race
  and classes, and you can swap your main character to any recruited master.
- Masters per fight: 1 in Hunto, 2 in region 2, then capped at 3.
- Turn-based: up to 3 masters + 3 Popples (6 on the field). Action combat: 1 master on the field, still 3 Popples.
- Rules: `scripts/core/roster.gd` (`Roster`; the old `Party` class still holds the Popples), data `data/roster.json`,
  test `tests/gear/test_roster.gd`. No roster screen yet.
- Open: which race each later region gives; whether the creator should lock the starting race to Hunfolk (it offers
  all 5 today).

## Open questions for Jerome
- Do the towers replace the skyships as the way between regions, or come before them?
- Keep the 5 races (Hunfolk, Sagiri, Rillkin, Iwabe, Yomayu)?
