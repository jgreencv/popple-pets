# Region 1 story: interface requests for the systems lane

The story lane writes content only. These are the hooks the content in `data/story/hunto/` needs from engine code. Each one says what the story needs, not how to build it. Where an older v0.6 hook already covers part of it, that hook is named.

## Must have for chapters 0 to 2

1. **Item get cutscene player.** One reusable scene that plays `cutscenes.json item_get` with an item, a card and a react line. It needs a two-handed overhead hold pose on every hero sheet (30 px HD-2D and 2D) and a "Popples look up" reaction on the follower sheets.
2. **Cutscene runner for shot lists.** It plays `scenes[].shots` (camera, subject, action, dur) with lines, sfx and music, has one-tap skip, and sets `sets` flags even on skip. The `three_d/story/director.gd` on origin/test may already cover most of it.
3. **Character creator to story handoff.** After the new creator: the path id (`warrior | light_bearer | beast_tamer`) and the weapon (`sword | spear | bow` for Warrior) in Game state. `class_roads.json path_ids` maps `warrior` to today's `sword_master`.
4. **Three new gates in Suiren:** StoryMarkers `west_gate`, `east_gate`, `south_pier`, and `keeper`. Only the hero's own path gate opens, and the others say "Not your road. Yet." on a closed gate (like `say_road_closed`).
5. **Three class road areas and three class dojo areas** (`class_roads.json roads[]`, `class_dojos[]`) on the Hunto map, with the road trials as described. The South Pier needs a ferry ride.
6. **Class halls as dojo fights.** Each hall is a dojo fight with `pre` and `post` lines (same shape as `TownBeats.play_dojo`). Hall 1 needs `v07_weapon_got`; halls 2 to 4 need only hall 1, in any order. Every hall battle scales to the hero's level and grants the class in `teaches`. The whole dojo is optional. When the gate is `choice`, show a pick of the listed classes. This replaces the level-based unlocks in `data/class_paths.json` for these classes in story mode.
7. **Rival unit.** A named trainer driven by `cast.json rival`, whose path is `counter[hero_path]`, with fights per `outline.json rival_fights` (field spar, grid, grid, ally).
8. **Title screen modes.** STORY and OPEN WORLD per `story_mode.json`, on separate save slots, with autosave on both.

## Needed for chapters 3 to 5

9. **Lantern travel.** From any Guild lantern, travel back to your class dojo, and later to any tower you have seen.
10. **Dojo challenge board and class advancement.** Six optional challenges per class dojo (`class_dojos[].challenges`), turn-based, level-scaled and repeatable at any time, paying more EXP than field fights. A per-region class advancement cleared through EXP (proposal for Hunto: class rank 4, around Lv 17). When it clears, it plays `cs_class_evolution` and then `cs_towers_rise`.
11. **Towers.** Four tower areas, five floors each, with a lantern (rest, save, roster swap) on every floor. They stay hidden until `v07_towers_risen` and show as faint marks on the map before that. The Lantern Crown is gated by `towers.json requires`.
12. **Divinity.** An equippable field-wide spell set from `divinity.json` (proposed numbers there): whole grid in turn-based, 10 to 30 targets in action combat, a Light gauge that refills for repeat casts (hook 23), and allies spared.
13. **Captured Popples on the field.** The Crown fight has thirty bound Popples that you free (break the thread) and that then join the rival's side. Thousand Lanterns breaks threads.
14. **Ally rival unit** in the Crown fight.
15. **Act 1 reorder.** The `ren` beat `lantern_hall` (now Ren's lantern, no skyship ticket) and the Pale Keep `act_close` visit move after `v07_hunto_clear`. The new Pale Keep visits `towers_risen` and `first_divinity` are listed in `outline.json keep_visits_new`, in the dream_keep.json line format.

16. **Tower boss loop.** A per-tower count of Popples defeated. At the `rumble_at` fractions it plays `cs_boss_rumble` (one line per stage). At the full count it spawns the tower's boss (`towers.json towers[].boss`) on the hero's floor and plays `cs_boss_appears`. The fight is optional, in action combat, and repeatable. It drops the tower's set box (`rules.gear_set.boxes`) plus random drops. Numbers are proposals.
17. **Set boxes and gear slots.** Lillyflower set boxes that roll for a set piece, with Resonance Gear slots: a full list for the tamer, and the sub-weapon slot for the tamer only. Popples get three slots (armband, backpack, small crown), with gear that drops mostly in towers and is forged and upgraded with dungeon materials. The Marketplace also sells set pieces. This is all the systems lane's; story only names the boxes.
18. **Tower-only rare Popples.** Spawn lists per tower (`towers[].rare_popples`) that never appear outside the towers.

19. **Make Believe Crown.** A head gear item every player owns from the first frame of both modes (+25% EXP while equipped, Jerome's number), granted in the Pale Keep by `cs_make_believe_crown`. The design is Make Believe's crown mark (`make-believe/star-to-crown` in the project files, with intro and idle-loop animations).
20. **Crowns and fashion.** Head gear shows on the hero; crowns are the showpiece of each region set. A fashion (cosmetic) layer over gear is welcome.
21. **Pale Keep arrival.** The crossing plays `cs_pale_keep_arrival`: the hero arrives as a light and takes shape before Lyra speaks.

22. **Blooms (working idea).** At Lv 60 each Divinity evolves into a Bloom (`divinity.json` bloom), replacing the standalone Covenant Bloom card. A Bloom adds a lasting area effect, a chain-effect move in action combat, and a turn-based chain reaction that casts other masters' Blooms on the same field. Open refinement questions are listed there.
23. **Light gauge and Resonance moves (working spec).** Divinity casts whenever a Light gauge fills, not once per battle. Light comes from Resonance moves (chained moves between the hero and nearby Popples, or fired when a Popple fills its own gauge), each with an animation, not from defeats alone. Matching sets between hero and Popples (Lillyflower first) raise Resonance. Open questions in `divinity.json light_gauge.refine`.
24. **No skyships.** Remove the skyship dock and ticket: `data/regions.json` (`skyship_dock`), the `skyship_mast_colossal` prop in `prop_kit.json` and `areas/hanyao.json`, and `tools/world` (`design_more.py`, `gen_world.py`, `spec.py`). Region travel goes through the Pale Keep (`outline.json region_travel`). The Hanyao mast can become another landmark of the systems lane's choosing.
25. **Races and party.** The creator offers Hunfolk only at the start (both modes). One master recruit per region joins the team (`outline.json races_and_party`), with a main-character swap at any Guild lantern. Hunto's recruit is Taiga (confirmed) after `cs_region_close`. The race homelands in `races_classes.json` sit inside Hunto today and will need to move to later regions.

## Content that still lives in act1.json

These story lane follow-ups edit `act1.json` and are best done after PR 11 merges, so it doesn't conflict:

- Bring the v0.6.1 Act 1 lines (Fox Kit gift) from origin/test onto the main line.
- The login screen shows `#1 {rival}` on the server ranking.
- Add one Bram line in Ishikiri: the vats are "for the towers".
- Replace `choose` with the systems creator in `opening.order`.
- Change the Lantern Hall's `skyship_ticket` gift and the Grand Lamplighter's skyship line to Ren's lantern, with Lyra's crossing in the act_close visit.
