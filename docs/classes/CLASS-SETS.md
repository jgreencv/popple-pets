# Popple Pets: what each class needs (Dec 24)

Jerome, Dec 24 review: Warrior with sword and shield, Light Bearer with a staff, Beast Tamer with a whip ("I kind of like that"); "we need to build out the actual pixel sets ... for each of the classes"; asked at 7:58 AM for "the pixels and the sets ... the skill sets ... the equipment sets ... the initial equipment sets".

## Where it stands in the game (pets/combined)
- Each class already has its four moves on J, K, L, U (PP-S75): Warrior Strike, Leap, Tide Cleave, Call. Light Bearer Strike, Lumen Bolt, Propulse, Light Ward. Beast Tamer Strike, Sic 'Em, Call, Bond Roar.
- Dec 24, after Jerome's typed yes (9.75 credits, spent, 13 pictures, one try each, all usable): each hero now has three class sheets in the game, assets/sprites/hd2d/set1/boy-warrior, boy-light_bearer, boy-beast_tamer, girl-warrior, girl-light_bearer, girl-beast_tamer (32 frames each: idle, walk, run, jump, then the four skills), with the crown seated on every frame. The paintings are in classes/raw/, cut by tools/hd2d/import_class_sheets.py.
- Where they show: in the fights, each kit puts on its sheet and plays each skill's own drawing on the ground (in the air the older air frames stay). In the world, the hero takes up the chosen class's weapon at the Pale Keep stone and keeps it after. Before the Keep the hero still holds the sword sheet.
- Borrowed, no drawing of their own yet: hurt (the landing crouch), victory (the fourth skill's first frames), climb and hang (walk frames). The turn-based board still draws the plain hero sheet.
- The gear icon sheet (classes/raw/gear-icons.png) is painted but not yet in the inventory screen.
- Starting gear in data (gear.json), renamed today to match: Warrior Driftwood Blade + Plank Guard (shield); Light Bearer Reed Staff (was Reed Lantern; a reed staff with a lantern at its head, since the class's transponder is a lantern); Beast Tamer Vine Whip (was Tamer Whistle). Names are proposals.

## Per class, per hero (Sora and Mika)
Two sheets each, in the set's layout (4 x 4 cells, feet on one line, 42 px tall body, crown seated by code):
1. Movement with the weapon held: idle 4, walk 4, run 4, jump and fall 4.
2. The four skills, four frames each:
   - Warrior: Strike (sword cut), Leap (rising shield bash), Tide Cleave (wide two-hand sweep), Call (sword raised, Popples rush).
   - Light Bearer: Strike (staff jab), Lumen Bolt (staff thrust, light from the lantern head), Propulse (staff swept up, a push of light), Light Ward (staff planted, a dome of light).
   - Beast Tamer: Strike (whip crack), Sic 'Em (whip points, a Popple dashes), Call (whip circles overhead), Bond Roar (arms wide, the whip coiled).
Climb, hang and hurt keep the current frames (no weapon in hand).

## Starting gear art
One sheet of icons for the inventory and the class cards: Driftwood Blade, Plank Guard, Reed Staff, Vine Whip, and each class's starting clothes.

## Price (one try each, 0.75 credits a picture, quoted Dec 24)
- Class sets: 3 classes x 2 sheets x 2 heroes = 12 pictures, 9.00. Gear icons, 1 picture, 0.75. Total 9.75. A second try on every sheet doubles it.
- Kaiolu Bay city (login night): street tiles, two sheets of island houses and shops, street props (bus stop, lamps, fences), your room's furniture: 5 pictures, 3.75. The free version in the game uses Suiren's houses.
- Not asked, optional: a painted rooftop set for the Ren fight, 2 pictures, 1.50. The free version is built.
Class sets: Jerome typed yes Dec 24 9:12 AM ET; 9.75 spent. Kaiolu Bay city and rooftops: not asked, nothing spent.
