# Popple Pets, region 1 (Hunto): story bible v0.7

Story lane, Dec 17, 2026. Built on the Act 1 already in `data/story/act1.json` and `data/dream_keep.json`, with Jerome's Dec 17 vision layered on top. Everything a game reads is in `data/story/hunto/`. Run `python3 tools/story/check_hunto.py` to check it.

Names marked *tbd* in the data are working names, kept for now (Jerome, Dec 18).

## The premise

You fall asleep playing the online game *Popple* and wake inside it, on the Suiren docks in Hunto. You carry the line of Dora, who made the first Light Contract. Light Contracts are thinning, and the Hollow Accord binds Popples with Dark Contracts instead.

You learn your path in Suiren, and your class dojo is there whenever you want to widen it. Clearing your class's advancement for the region raises four towers that Dora sank long ago. Each tower holds a Warden and the Divinity it lends. The Hollow Accord, and your rival, race you to the top.

## Why Popples are summoned, and how you got here

- A Popple is a spark of Essence that only takes a body when someone believes in it.
- A Light Contract is a promise, not a leash. The Popple agrees, and the bond gives it form and gives you its strength.
- Summoning is calling a contracted Popple along the white thread to your side. The stronger the bonds, the more you can call: 3 in the field, 6 on a dojo grid.
- The game *Popple* is a window. Sparks of Dora's line fall through it when Hunto needs them. That is how you got here.
- Every spark arrives in the Pale Keep first, as light, and takes shape there. Lyra gives each one a Make Believe Crown (+25% EXP while worn), then sends them down into Hunto.
- A Dark Contract skips the promise. The Popple is bound, emptied, and becomes a Hollow.

## How region 1 plays, chapter by chapter

| # | Chapter | Levels | What happens |
|---|---|---|---|
| 0 | The Spark | 1 | Light cutscene, the new character creator, Kaiolu Bay, logging in (the server ranking shows #1 Taiga), falling asleep. You arrive in the Pale Keep as light and take shape; Lyra gives you the **Make Believe Crown**, then you fall to Suiren. |
| 1 | Wake in Suiren | 1 to 3 | Froggle contract, **first Popple cutscene**. Suzu's Fox Kit. The Lantern Keeper gives the **map cutscene**. Your path's gate, **first weapon cutscene**. |
| 2 | Your Road | 2 to 4 | Your class road and its trial, ending at your class dojo. Hall 1 is optional. The rival meets you on the bridge and spars. The Hollows at the north gate open the road north. |
| 3 | The Road North | 4 to 17 | Act 1's ten towns and element dojos, unchanged. Your class dojo stays open the whole way, with level-scaled battles and the best EXP. Clearing Hunto's class advancement through EXP plays the **class evolution cutscene.** |
| 4 | The Towers Rise | 17 to 21 | **Four towers rise across Hunto.** Lyra explains the Wardens and Divinity. Thunderkiln, Cloudstair and the Drowned Spire, each with an optional boss (Gusther, Magnar, Radium) and its Lillyflower set box. The rival takes the Accord's shortcut. The 4th element seal opens the last tower. |
| 5 | The Lantern Crown | 21 to 22 | Ren has bound the last Warden and thirty Popples. The rival turns and fights with you. Thousand Lanterns. Ren's lantern, then the Pale Keep sends you on to Hoshirai as light. |

## The first town: Suiren as a crossroads

Suiren sits where three waters meet. The north gate leads to the road north. The other three edges each open one class road:

- **West Gate (the Breakwater) > Breakwater Steps > Ironcrest Dojo.** Warrior. Sea cliffs, a tide that floods the steps, Master Gaku.
- **East Gate (the Lamplighters' Steps) > Lamplighters' Steps > Dawnlamp Sanctum.** Light Bearer. A headland of dark stone lanterns you relight on the way up, an old lighthouse, Sister Akari.
- **South Pier (the Lilypad Ferry) > Lilypad Crossing > Wildheart Grove.** Beast Tamer. A lagoon of lily pads to Moss Isle, a ring of giant trees, Old Moku and a Popple the size of a house.

The other two gates say "Not your road. Yet." The Popple House interior follows Jerome's reference: a hollow inside a great tree, a round cross-framed window, two straw nests and root-stump stools.

## Classes: 4 per path in each region (Jerome, Dec 17)

- **The class dojo is optional.** Skip it and you keep your base class, still level and still advance. You just miss its skills and benefits.
- **The dojo gives breadth.** Each hall battle you win unlocks one of the region's four classes for your path (a class derivative) and its skills.
- **Experience gives depth.** Class rank and skill power grow only from EXP earned in play. Dojo battles are hard, turn-based and pay the best EXP.
- **Battles:** 4 hall battles (hall 1 first, then any order) plus 6 optional challenges you can take any time. All of them scale to your level.
- **Advancement:** each region has a class advancement to clear through EXP. Clearing Hunto's plays the class evolution cutscene and raises the towers.

| Hall | Warrior (Ironcrest) | Light Bearer (Dawnlamp) | Beast Tamer (Wildheart) |
|---|---|---|---|
| 1 | Warrior (sword, spear or bow) | Light Bearer | Beast Tamer |
| 2 | Swordsman / Archer / Brawler, by weapon | Wizard | Tender |
| 3 | Blade Master / Reedlancer | your pick: Lumen Lancer, Ink Sage or Storm Caller | your pick: Lantern Warden or Saddle Knight |
| 4 | **Tidebreaker** (new) | **Dawnkeeper** (new) | **Packheart** (new) |

Six challenges per dojo, for example Ironcrest's Low Tide (the floor drains a row a turn) and One Blade (your hero alone against a full team). All 18 are in `class_roads.json`.

## The rival: Taiga

He came from the real world too, about a month of Hunto time earlier. He is #1 on the HUNTO server and already has a name in town. He always takes the path that counters yours: Light Bearer beats Warrior at range, Warrior cuts through a Beast Tamer's pack, and a Beast Tamer's pack overwhelms a Light Bearer.

He treats Popples like a loadout. His own Popple never looks at him.

1. **The bridge in Suiren:** a spar after your hall 1.
2. **The Kanaoka mine:** a grid fight; he can't work out why checking on your Popples keeps working.
3. **Floor 4 of the third tower you clear:** he took that tower captain's shortcut and two of his Popples are on violet threads. You win; he makes the captain cut them loose.
4. **The Lantern Crown:** he sees Ren holding thirty Popples on threads, says "That's not a team. That's a cage," and fights beside you. The freed Popples choose him.

His arc sets up region 2, Hoshirai, where everyone thinks a bond is a score.

## The faction: the Hollow Accord, racing for the towers

Ren could never raise the towers himself; only Dora's line can. That is why he let your Popple go in Hanyao. Once the towers are up, each Thread Captain climbs from the far side, and the climbs meet on floor 4.

Ren's goal: put every Warden's Divinity on a Dark Contract. One would bind every Popple in a field; all four would bind every Popple in Hunto. He calls it "no one left behind."

New rank: **Thread Captain**, one per tower: Moro, Tsurara, Raijo and Kasumi (the only Hollow who shows her face).

## The towers

They are tall enough to see from anywhere in Hunto. Each has five floors: a gate with a carved rule, an action floor, a puzzle floor, the captain on a grid, and the tower master fight (the Warden's trial), which clears the tower. Every floor has a Guild lantern to rest and save. Rare Popples live only in the towers. The 100-floor co-op Tower Dojo is out of scope for now.

The first three can be climbed in any order (Jerome, Dec 17); the numbers are only the suggested route from Hanyao.

| # | Tower | Rule on the gate | Boss (optional) | Set box | Tower master | Divinity |
|---|---|---|---|---|---|---|
| 1 | Thunderkiln, outside Hanyao | Only those who strike true may climb | **Gusther**, a storm beast whose gusts arrive before it does | Lillyflower Weapon Box | Kamitoki, a storm-maned kiln boar | Heaven's Kiln |
| 2 | Cloudstair, above Kirimori | Only those who can wait may climb | **Magnar**, a golem of lodestone and old ice | Lillyflower Sub-weapon Box (tamer only) | Yukibane, a six-winged frost crane | Hoarfrost Veil |
| 3 | The Drowned Spire, off Suiren | Only those who carry others may climb | **Radium**, a deep-water leviathan that glows from inside | Lillyflower Necklace Box | Shiomaru, a whale-turtle of tide pools | Tidefall |
| 4 | The Lantern Crown, Tomoshibi | Only those who keep the light for others may climb | **Orian**, a crowned lantern-moth that dims the lights | Lillyflower Crown Box (head gear) | Tomoshi, a moth of a thousand lanterns (after Ren) | Thousand Lanterns |

### Tower bosses (Jerome, Dec 17)

- Defeating Popples anywhere in a tower fills a hidden count. At about half and four fifths the tower rumbles ("Something powerful is stirring above you"). At the full count a banner reads "GUSTHER HAS APPEARED".
- Boss fights are optional, in action combat, and repeatable. Each drops its own Lillyflower set box plus random drops. Opening a box is a pull for the set piece.
- Set pieces also come through ordinary play and the Marketplace, so a player never has to farm a boss.
- The last piece of every region's set is a **crown**, the head gear, and crowns are the showpiece: gorgeous, and they change the hero's look. Fashion (cosmetic) equips are welcome too.
- Every player starts with the **Make Believe Crown** from the Pale Keep: Make Believe's own five-point crown mark in pale gold, +25% EXP while worn.
- The tamer (the "master") has the full gear slot list, and the sub-weapon slot is the tamer's only.
- Popples have three slots: armband, backpack and a smaller crown. Their gear drops mostly in the towers and is forged and upgraded with materials harvested in the dungeons. The gear system itself is the systems lane's.

## Divinity

A Warden lends its Divinity the way a Popple agrees to a contract. A Divinity is a master-level spell over the whole field:

- **Turn-based:** it hits every foe on the grid, each time the Light gauge fills.
- **Action combat:** it hits 10 to 30 Popples or enemies around you, more as your bonds grow.

It casts whenever its Light gauge fills (see below). Allies are healed or shielded, never hit. Numbers are proposals for the systems lane.

- **Tidefall:** a ring of sea falls inward as one wave.
- **Hoarfrost Veil:** six wings of snow freeze every foe mid-move.
- **Heaven's Kiln:** kiln mouths in the clouds drop a bolt on every foe at once.
- **Thousand Lanterns:** lanterns rise across the field, burning foes, healing friends, and breaking any Dark Contract thread.

### The Light gauge and Resonance (working spec, Jerome, Dec 17)

Divinity casts whenever its gauge fills, not once per battle. The gauge is **Light**, and beating enemies alone doesn't fill it.

- **Resonance moves** fill it. A Resonance move is a chained move between you and your Popples. It fires when you are close enough to your Popples, or when a Popple fills its own gauge. Each one is acting on the light contract, with its own animation.
- **Matching sets** give more Resonance: you gain more when your Popples wear the same set as you. In Hunto the first set for both is **Lillyflower**.

To refine (also in `divinity.json` light_gauge.refine): how close is close enough in each mode; how a Popple's own gauge fills and whether its chained move is automatic; how much Light one move gives; how set matching scales (per piece, per Popple, or full set only); whether Light carries between battles; and whether Blooms share the same gauge.

### Blooms at level 60 (working idea, Jerome, Dec 17)

At level 60 every Divinity evolves into a Bloom, and the old Covenant Bloom folds into this. A Bloom:

- leaves a lasting area effect after the cast, such as clear water that slows foes or lanterns that keep healing allies;
- gains a chain-effect move in action combat that chains through foes;
- can set off a chain reaction in turn-based combat: if other masters are on the field when a Bloom is cast, their Blooms cast too.

To refine (also in `divinity.json` bloom.refine): which Divinities bloom; how long the area lasts; which masters count for the chain (players only, or allies like Taiga); whether enemy Blooms can chain; whether a chained Bloom uses up its owner's cast; and whether the action chain is a button or automatic.

## Races and your team (Jerome, Dec 17)

- **You start as Hunfolk,** Hunto's canal-town people. At the start the creator offers Hunfolk only. ("Hunksfolk" on the call is read as Hunfolk.)
- **One master per region joins your team,** of that region's race and a class you haven't got yet. All five races stay, met region by region.
- **You can switch your main character** to a recruit once they join, at any Guild lantern.
- **Hunto's recruit is Taiga** (Jerome, Dec 18), after he fights beside you at the Lantern Crown. Later regions (suggested order): Sagiri, Rillkin, Iwabe, Yomayu.

To refine (also in `outline.json races_and_party.refine`): which race and class each region's master is; whether race homelands, now all inside Hunto, move to their regions; whether a swapped-in master keeps their own level and Popples; and whether recruits fight beside you or only swap in.

## Cutscenes (`cutscenes.json`)

Every "you got something" moment uses one shared **item get** template: the world dims, the hero lifts the item overhead, the Popples react, and a name card slides in. Our own staging, built once by systems.

- **Pale Keep:** you arrive as light and take shape, then the Make Believe Crown item get.
- **Item gets:** first Popple (Froggle), Fox Kit, Lantern Map, first weapon (three versions, one per path), and the class crest.
- **Story scenes:** rival intro, class evolution, the towers rise (seven shots, one per tower plus the map and the black boat), tower entry, the boss rumble and the boss's appearance, Divinity get, Ren at the Crown, and the region close.

## Files

| File | What it holds |
|---|---|
| `data/story/hunto/outline.json` | chapters and beats (pointing into act1.json where a beat exists), rival fights, faction beats, new Pale Keep visits, new flags |
| `data/story/hunto/cast.json` | rival, class masters, gate wardens, Thread Captains, tower Wardens |
| `data/story/hunto/class_roads.json` | Suiren as a crossroads, the Popple House interior, three roads, three class dojos with 4 halls each, new evolutions |
| `data/story/hunto/towers.json` | four towers, five floors each, bosses, rare Popples, the Lillyflower set boxes, tower rules |
| `data/story/hunto/divinity.json` | Divinity lore, four Divinities, proposed numbers |
| `data/story/hunto/cutscenes.json` | item get template and 18 cutscenes with shots and lines |
| `data/story/hunto/story_mode.json` | STORY and OPEN WORLD on the title screen |
| `docs/story/hunto/INTERFACE-REQUESTS.md` | hooks the systems lane needs to add |

## Decided

- **Start as Hunfolk, one master recruit per region, and you can switch your main character to them** (Jerome, Dec 17, on a call). All five races stay, met region by region. Taiga is Hunto's recruit (Jerome, Dec 18).
- **No skyships** in Popple Pets (Jerome, Dec 17, on a call). You leave a region through the Pale Keep, where Lyra sends you on as light. The Pale Keep route is my reading, to confirm.
- **Divinity runs on Light:** it casts whenever the Light gauge fills, and Resonance moves with your Popples fill it, with more for matching sets (working spec, Jerome, Dec 17).
- **Warrior** is the first path's name (Jerome, Dec 17). The data still maps `warrior` to `sword_master` so saves keep working.
- **The Lantern Crown gets a fourth boss and box**, and that box is the crown, the head gear (Jerome, Dec 17).
- **Taiga is the rival** (Jerome, Dec 17).
- **The Lillyflower set comes first,** found across Hunto's four towers (Jerome, Dec 17).
- **Co-op Tower Dojo:** out of scope for now, so no rename.
- **Divinity and Covenant Bloom:** Divinities evolve into Blooms at level 60, and Covenant Bloom folds into that (working idea, Jerome, Dec 17).
- **The first three towers go in any order,** and the Hollow Accord appears across your travels whatever you pick (Jerome, Dec 17).
- **Popple gear:** armband, backpack and small crown, mostly from towers, forged and upgraded with dungeon materials (Jerome, Dec 17).
- **Four classes per region; the class dojo is optional** and gives breadth, while EXP gives depth (Jerome, Dec 17). See Classes above.

## Working names

The names marked tbd stay as working names for now (Jerome, Dec 18): the three class dojos, masters and first weapons; the four towers and Wardens; the Thread Captains; the three new evolutions.

## Part one, reworked (Dec 19, 2026)

Jerome, on a call: the player meets Zeke rather than playing him, and the opening stays as built. Part one is everything in Hunto, from the creator to the Lantern Crown, in this order:

1. Creator. Hunfolk start with warm black/tan skin (Jerome, Dec 19); every tone stays open.
2. Home. Taiga, your best friend, shows you Popple on his handheld. He is #1 on the HUNTO server.
3. Night, then the Pale Keep. You arrive as light; Lyra gives you the Make Believe Crown.
4. Suiren. You wake on the docks and make your first Light Contract (Froggle).
5. Taiga's welcome (cs_taiga_welcome). He crossed over first, finds you by the north gate and shows you Hunto: Popples, Light Contracts, lanterns, the three roads.
6. Zeke (cs_zeke_nation). The first main character you meet. Across the north bridge he asks you into Z Nation (renamed from Zeke Nation, Dec 19).
7. The three gates and your first weapon, then your class road and dojo.
8. The road north, class advancement, the four towers and their bosses, the Lantern Crown. Taiga is tempted by the Accord's shortcut, turns back, and joins.

Default boy name: Sora (placeholder). Zeke is never the player.
