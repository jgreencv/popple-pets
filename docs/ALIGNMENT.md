# Popple Pets · Alignment doc

Source of truth for Popple Pets decisions, features and open items. Updated Sun Dec 20, 2026, ~1:10 PM ET (Popple Pets workstream). Standing rule (his words, Dec 20): update this doc every time a change or feature lands.
Repo: jgreencv/popple-pets. Project files: popple-pets/. Every item carries its date and where it was decided.
Status words: **decided** (his words), **built** (in a branch), **open** (waits on him), **retired**.

## North Star (locked)
| ID | Decision | Date, where | Status |
|---|---|---|---|
| PP-NS1 | Round 2 is the North Star for every character, Popple, place, prop and UI piece; past looks archived, not deleted ("lock that in and run all future develop ... against that look") | Dec 19, typed, hero-sheet thread | decided, built: docs/ART-DIRECTION.md, art library canvas opens on "North Star: Round 2 (locked)" with 8 Archive pages |
| PP-NS2 | Story assets and elements align to Round 2 going forward | Dec 19, typed, hero-sheet thread | decided |
| PP-NS3 | Young Zeke = Captain Z at 13 to 15 (dark brown skin, black curls with fade and line-up, black double-breasted jacket, red buttons, Z patch, father's ring on a cord). He guides the player; he is not the player | Dec 19, call + Round 2 lock | decided |
| PP-NS4 | UI: premium but nostalgic, Pokémon and Final Fantasy Tactics feel, "rather than just like looking like 1995" | Dec 19, call, part one thread | decided, built for part one + battles |

## Story and world decisions
| ID | Decision | Date, where | Status |
|---|---|---|---|
| PP-S1 | Part one in Hunto: player arrives in the Pale Keep, gets a first Popple, friend Taiga shows the world, Zeke is the first main character you MEET (can gain him later) | Dec 19, call, part one thread | built (pets/part-one) |
| PP-S2 | "Z Nation", not "Zeke Nation" | Dec 19, typed, relayed to part one | built |
| PP-S3 | Hunfolk starting skin black/tan ("think Moana" for colour only), changeable in the creator | Dec 19, typed | built (default tone + darker tone) |
| PP-S4 | Character creation "is going to be big here": give it real weight | Dec 19, call | built (creator rework) |
| PP-S5 | Fix: bed at Zeke's camp too small, not to scale | Dec 19, call | built |
| PP-S6 | Build on existing work and restyle (Dec 18-19 art), don't redo from scratch | Dec 19, call | decided |
| PP-S7 | Class name "Warrior" replaces Sword Master | Dec 17, region 1 story thread | decided |
| PP-S8 | Arrive in Pale Keep as light, gifted the Make Believe Crown (+25% EXP), then fall to region 1 | Dec 17, story thread | built (PR 12 data) |
| PP-S9 | 4 classes per region; class dojo optional (breadth), EXP gives depth; 4 hall battles + 6 optional challenges, turn-based | Dec 17, story thread | built |
| PP-S10 | Tower bosses Gusther, Magnar, Radium appear after N defeats, optional, action combat; towers 1-3 any order; 4th boss Orian, Lantern Crown (crown = head gear) | Dec 17, story thread | built |
| PP-S11 | Taiga is the rival, then joins as Hunto's recruit | Dec 17 + Dec 18 ("Yes, Taiga joins") | decided UPDATED Dec 22 (call, his words: "he's a warm friend"): Taiga is a warm friend who also races you; the Hollow Accord temptation is dropped. |
| PP-S12 | Popple gear: armband, backpack, small crown (tower drops, forged with dungeon materials); Lillyflower set first | Dec 17, story thread | decided |
| PP-S13 | Divinity Light gauge casts when full; at Lv 60 Divinities become Blooms (Covenant Bloom folds in) | Dec 17, story thread | documented for refinement |
| PP-S14 | No skyships; leave regions through the Pale Keep | Dec 17, story thread | decided (my reading of the route, to confirm) CONFIRMED Dec 22 for skyships (call, his words: "the flying ships and pirate ships is only applicable to Z World. In Papa Pets, you're still like you have mounts that you're going to use to get around faster. But again, we're not going to have pirate ships. Maybe we will, but right now that's not the goal."). Leaving regions through the Pale Keep is still my reading. The skyship mast prop in Hanyao is leftover art to remove. |
| PP-S15 | Start Hunfolk only; one master recruit per region | Dec 17, story thread | decided |
| PP-S16 | Working names (tbd) kept for now | Dec 18, story thread ("Keep them for now") | decided |
| PP-S17 | Collapse each game's lanes into one branch; nothing to main without his yes | Dec 18-19 | decided |
| PP-S18 | Popple dojo/tower battle update is UI only; Z World hit effects and sound not folded in ("No need.") | Dec 19, call | decided |
| PP-S19 | Each project keeps its own repo and its own workstream; don't merge across projects | Dec 19, call ~1:10 PM | decided |
| PP-S20 | Tagline: "explore grow and expand in pixels with your pets" (his words; written "Explore, grow and expand in pixels with your pets.") | Dec 20, timeline | decided |
| PP-S21 | Suzu is the face of Popple Pets for the first social posts and newsletters | Dec 20, timeline (his idea: "it might be a great idea") | proposed, waits on his yes to drafts |
| PP-S22 | Push 2.5D: 2D anime look and depth on the 3D world, like Hunter x Hunter; the Dec 19 storyboards don't show it yet | Dec 20, timeline | decided (goal); plan proposed |
| PP-S23 | Feel references: Hunter x Hunter, Medabots (fight scenes), Kingdom Hearts, Digimon; broken into 6 rules (low camera, impact frames, pose cards, animate on twos, soaring key art, drawn effects) | Dec 20, timeline + 7 images | rules proposed (direction doc) |
| PP-S24 | Cutscenes: full anime art for every main and side story character, tied to the character creator; talking portraits; lip movement only at large story points; fully animated cutscenes for big beats, especially early | Dec 20, timeline | decided (goal); 3-tier plan proposed |
| PP-S25 | Make a brand and storybook for Popple Pets to present as he starts sharing it | Dec 20, timeline | started (direction doc + canvas) |
| PP-S26 | Update this alignment doc every time a change or feature lands, and present it for review | Dec 20, timeline | decided (standing rule) |
| PP-S27 | Merge pets/one-branch into main; close PRs 11 to 15 | Dec 20, typed in the task ("Merge to main", "Close PRs 11 to 15") | built: main fast-forwarded to 27895d0 (was dc22fe8); PRs 11, 12, 15 show as merged, 13 and 14 closed; branches kept |
| PP-S28 | Act 1 script follow-ups from the region 1 story: HD-2D creator first in the opening; #1 TAIGA on the login ranking; Bram's "for the towers" line in Ishikiri; Ren's lantern replaces the skyship ticket (Lyra sends you on to Hoshirai as light). Fox Kit gift lines were already on main | From his Dec 17-18 story decisions (Taiga rival, no skyships, creator big); handed over Dec 20 | built and merged: main fast-forwarded to 55259e7 on Dec 20 ~11:33 PM ET after his typed yes ("Merge the Act 1 fixes into main? yes"); test run on the branch passed (core 0 failures). Skyship mast prop and regions.json skyship_dock untouched (environment) |
| PP-S29 | Tagline ideas: his second line "the a premium pixel pet adventure" (read as "A premium pixel pet adventure."), beside "Explore, grow and expand in pixels with your pets." Four options added for him to pick from (both together; "Explore. Grow. Expand. In pixels, with your pets."; "You don't catch them. You promise them."; "Grow up together, one pixel at a time.") | Dec 20 ~1:18 PM ET, timeline ("working in tagline ideas please document and represent on the brand board") | decided Dec 20 ~5:18 PM ET (typed: "Both of yours together"): tagline is "A premium pixel pet adventure. Explore, grow and expand with your pets." Brand board and Alignment board updated |
| PP-S30 | Cutscene system, first build: anime talking busts for 9 cast members (Suzu, Taiga, Lyra, Lantern Keeper, Zeke, Ollo, Bram, Sora, Mika: 8 expressions plus calm and smiling mouth frames each) in every talk box; 8 cuts in data/story/hunto/anime_cuts.json played by AnimeCut (manga panels moved like a 2.5D camera, impact flash with speed lines, item cards); full anime tier for 3 beats (Pale Keep arrival, first Light Contract, meeting Zeke). Taiga and Zeke start in the world with their bust, then hand over to their cut. A new game plays the crossing and the crown. Hero defaults to Sora (Mika's bust if named Mika) until the layered creator bust; mouth movement only, no lip sync (no voices yet) | Dec 20 direction + Dec 21 ~11:35 PM ET ("proceed with the credit quote and complete build then run a test playing through the initial set of content"), budget typed Dec 21 ~11:44 PM ET ("upto 500 credits") | built on branch pets/cutscenes-part-one (off main 55259e7), not on main. Spent about 379.5 of 500 credits (43 Seedream images 64.5, 9 Seedance 720p 5 s shots 315). Tests: core 0 failures, HD2D checks all pass incl. new cut and bust checks. The 9 animated shots are not inside the game yet: the cloud computer cannot download them, so in-game the anime tier shows their approved keyframes with camera motion |
| PP-S31 | Monster Hunter is a feel and mechanics reference for Popple Pets (Granblue is Z World's, handled there). Borrow how it plays, never its monsters or art; Round 2 stays the North Star. Fits now: red-glow tells on tower bosses, a field guide that fills from species knowledge, gear forged from bosses and the world, part breaks, a living Hunto (habitats, Hollows chasing Popples), mount Popples with field skills, Popples with home and field jobs, a simple touch mode with one-tap lock-on. Doesn't fit: hunting or carving Popples (Light Contracts), gacha and many currencies (premium), the realistic big-3D look, punishing fail rules and grind, a long tutorial opening. Suggested to play: Monster Hunter Stories on iPhone; Outlanders (out Oct 29, 2026, free, iPhone 12+) for touch feel. Research board on the Alignment and direction canvas | Dec 21 ~4:21 PM ET, call ("Grand Blue for Z World, and then Monster Hunter for Popple Pets") | reference logged; no build change, no credits UPDATED Dec 22 (call): Granblue Fantasy: Relink is also Popple Pets' reference for tower boss fights, beside Monster Hunter ("There's massive boss fights, and we could use that like for reference for Popple Pets"). |
| PP-S32 | Fighting and combat animations stay as they are (his words: "I love the fighting animations, and I love the animations across. I love animations across the fighting and the combat. We really like dialed that in.") | Dec 22 ~8:30 AM ET, call | decided: keep |
| PP-S33 | Pixel models for masters and Popples refined toward Final Fantasy Tactics readability (his words: "Even though they're pixels, you can still see their faces. You can still see like what they are. Right now, it's unclear."; later: "they're not Final Fantasy Tactics esque. They're more pixel art esque. And we still want to have that level of detail within the popples ... in our characters") | Dec 22 call + Dec 22 ~8:37 AM ET timeline | study on the canvas (Pixels board): people 16x31 px, about 40 colours, shrunk by a tool from 88 px art; Popples 14-17 px; masters reuse the hero sprite with a tint. Plan: hand-finish at game size, 16-colour palette each, face rule, top light, Popples a size up, a sprite per master. Next: rebuild Old Nami and Froggle as a test |
| PP-S34 | Cutscene zoom shake (his words: "when you zoom in on, any of the content, it has like this weird shake around it") | Dec 22, call | fixed on pets/cutscenes-part-one cc0ffd3: cause was the project's snap-to-pixel setting moving the panel a whole UI pixel (4 screen pixels) at a time; in a test render 42% of frames held still then jumped, now every frame moves. Camera moves inside the picture in a shader. HD2D checks pass. Not on main |
| PP-S35 | Story drift (his words: "the story elements for both Z World and Popple Pets, there is a lot of deviation based on my intent. So we're going to have to reel those back in"; later: "align on the story ... we're just continually changing. The backgrounds every single time") | Dec 22 call + timeline | 8 differences listed on the canvas (Story board) with sources; 5 questions for him; no rewrite yet. Until he answers, his most recent words win |
| PP-S36 | Monster Hunter reference is "the iPhone game that costs like $20" | Dec 22, call | likely Monster Hunter Stories ($19.99 on the App Store, Capcom), marked likely until he confirms |
| PP-S37 | Work as a game studio: research, a test branch, build scenes and combat, a reviewer and analyzer, a North Star to present; he reviews yes or no; little Higgsfield spend (his words: "set up a reviewer, set up an analyzer, like develop a North Star, and then present it to me ... I'm just the head, and I review and I say yes or no"). Goal: "where I actually really want to sit down and play it" | Dec 22 ~8:37 AM ET, timeline | started; staged: story and storyboards first, then the 2 test sprites, then a proposed North Star (Round 2 stands until his yes) |
| PP-S38 | Story answers (his words, call): "First popple that you gain is going to be Froggle. And Taiga shows you how to build that relationship. And then the next will be Foxkit, but Foxkit is not delivered immediately. You have to go through some trials and tribulations before you get Foxkit. You can also catch the Foxkit in the wild, but the Foxkit that is gifted to you has better stats." Home town and login night before the Pale Keep: "Yes, they should. But I want to introduce the idea of essence in the Pale Keep before you actually enter the Pale Keep, so foreshadowing." Zeke: Enzo Industries and nanites are Z World's; in Popple Pets "he looked at the Hollow Accord and he's watched what's happening and he wanted to make a stand." Villain: "keep Ren and the Dark Contracts ... That's super sick." | Dec 22 ~8:42 AM ET, call | decided; storyboard updated (canvas, "Part one, settled"). Game not changed yet: Zeke's "wore their colours" line, Fox Kit timing, home town in HD-2D and Taiga teaching the Froggle bond are still to build |
| PP-S39 | "Suzu and Taiga are actual real friends and from the real world. But they get re-represented in Papa Pets as well. And Suzu is the one that gives you Fox Kit." | Dec 22 ~8:43 AM ET, call | decided; home town, login night and Fox Kit frames updated |
| PP-S40 | Tower boss fights inside the towers, massive monsters, feel of Granblue Fantasy: Relink's boss fights ("I do want the boss fights for the monsters in the towers to be in the towers and to look and not look but feel like this") | Dec 22, call + his Relink video link | to do on a test branch; the fight is staged on the arena meadow today. The video wouldn't play in my browser ("Video unavailable"), so I worked from reviews and the Relink combat guide |
| PP-S41 | Sprite reference is Final Fantasy Tactics Advance on the Game Boy Advance, for Popples and masters ("we have to align Popple Pets to that Final Fantasy Tactics Advance Game Boy Advance look, for the Popples and then for the actual masters") | Dec 22, call | replaces "Final Fantasy Tactics" in PP-S33; the redraw of Old Nami and Froggle follows it |
| PP-S42 | Hair that flows and is a signature for each character and class ("the hairstyles in both games they just don't flow at all ... develop hair that actually flows and is like is signature to the characters, and the class types ... On the pixel") | Dec 22, call | to show on the Old Nami redraw |
| PP-S43 | Sprite test v1: Old Nami (24x35, 16 colours) and Froggle (24x23, 13 colours) drawn pixel by pixel to the Final Fantasy Tactics Advance rules, with Old Nami's white wave ponytail as signature hair (2-frame sway); reviewer scripts tools/review/sprite_check.py and motion_check.py | Dec 22, from PP-S33, PP-S37, PP-S41, PP-S42 | built on branch pets/studio-test 7e22531 (off pets/cutscenes-part-one); not in the game yet (shown as a mock on a dojo frame, canvas "Sprite test v1"); Old Nami's look is my design proposal. Waits on his review |

## Features added (by branch)
- **pets/hd2d-suiren (PR 11, open):** HD-2D Suiren slice (walk, crate, ledge, climb, water, lanterns), 30 px hero sheets, following, wilds, chain fighting, summon/contract light, start screen, creator, autosave, tree-hollow home, Make Believe crown, Resonance gear rules.
- **story/hunto-region1 (PR 12, open draft):** region 1 story bible and data (outline, cast, class roads, towers, divinity, 16 cutscenes, story mode), checker tool.
- **pets/action-combat (PR 13) + pets/turn-based (PR 14) + pets/combat-core:** real-time action combat with tower bosses incl. Orian; turn-based dojo battles with Light, Resonance, Divinity.
- **pets/integration (PR 15, open):** every lane above on one branch (v0.6.x).
- **pets/part-one (Dec 19):** part one story rework (Taiga welcome, Zeke gated on meeting Taiga, Z Nation), premium UI (talk boxes, name labels, notices, HUD), bigger creator, Hunfolk tan, camp prop scale, --film=part1.
- **art/round2-north-star (Dec 19):** docs/ART-DIRECTION.md + Round 2 reference crops + new-set manifest.
- **pets/one-branch (Dec 19, today):** pets/part-one + art/round2-north-star, plus battle UI: dojo turn-based and tower action fight screens moved to the premium UI (commits 80da5db, ae46311). Tests: core 0 failures, save 0 failures, TB all pass, HD2D all pass, ACTION all pass.
- **pets/one-branch 27895d0 (Dec 19, Popple Pets workstream):** floating damage numbers and words (HD2DFx.text) now use the premium UI type: outlined DotGothic16 at full 18 px detail, bold cut for numbers, HUD ink outline; the text now reads about half its old size, finer and matching the UI. GitHub test run on the branch passed (import, core tests, web export). Holds every commit of PRs 11 to 15 (each PR head is behind 0); main is behind 0, so a merge to main would be a fast-forward.
- **pets/cutscenes-part-one (Dec 21, not on main):** PP-S30. New: three_d/anime/anime_cast.gd, anime_bust.gd, anime_cut.gd; data/story/hunto/anime_cuts.json; assets/anime/panels (22 key art stills) and assets/anime/busts (144 frames). Changed: HD2DTalk shows the speaker's anime bust; hd2d_slice plays the crossing on a new game, Taiga and Zeke hand over to their cuts, new film --film=part1_cutscenes. Lines are pointers into the story data, so the words stay in one place.

- **Direction, Dec 20 (no code, no credits):** direction doc `docs/direction/2026-12-20-feel-2.5d-brand-cutscenes.md` (repo, docs/alignment) and `popple-pets/direction/` (project files): feel rules, 2.5D gap and plan, brand, Suzu as face, storybook start, 3-tier cutscene system, credit estimate from Higgsfield quotes. Review canvas "Popple Pets · Alignment and direction" https://claude.ai/artifact/1RXLtRaihiLdNtN3Z67AKv (6 boards: alignment, feel rules, 2.5D, brand and Suzu, storybook, cutscenes and credits).

## Art made (Higgsfield)
- Dec 18: 6 Soul 2.0 sheets + 15 Seedream concepts, 38.22 credits (Soul sheets off-style).
- Dec 19: 6 Seedream sheet remakes, 15 credits (show the retired old Zeke look).
- Dec 19: Round 2 new set, 19 Seedream sheets, 47.5 credits of a 250 approval.
- Dec 19: 44 part one storyboards + hero sheet, about 63.2 of 65 approved.
- Dec 21: cutscene art, about 379.5 of 500 approved: 43 Seedream 5.5 images (talking sheets, manga panels, anime keyframes; 4 redone) and 9 Seedance 2.5 shots (720p, 5 s). Source stills in popple-pets/cutscenes-2026-12-21/.

## Review files (project files, popple-pets/)
- part-one/Popple-Pets-part-one-review-2026-12-19.mp4 (3:23 playthrough)
- part-one/Popple-Pets-battles-new-UI-2026-12-19.mp4 (55 s, dojo master fight then Gusther tower boss, new UI) + -frames.jpg
- part-one/storyboards/f000-f043.jpg
- part-one/battles-new-damage-font-2026-12-21.mp4 (75 s, Ironcrest dojo fight then Gusther tower boss, new damage font, Godot 4.7.2 render)
- part-one/part-one-cutscenes-playthrough-2026-12-21.mp4 (test playthrough: home, crossing, crown, first contract, Fox Kit, Lantern Keeper's map, Taiga, Zeke)
- Anime beats reel (50 s, the 9 animated shots): https://d2ol7oe51mr4n9.cloudfront.net/user_3Fpe9LguIu6QBVmZ7ZguKirS952/e082a752-3c5c-43e5-bc55-bfcd2e89ef04.mp4

## In flight and handed to the new Popple Pets workstream
- Battle UI update: clip ready for his review. Rough spots: floating damage text font fixed in 27895d0 (re-recorded Dec 21); big titles a bit chunky; tower fight staged on the arena meadow, not in a tower; command-bar portraits slightly soft.
- Storyboard gaps (Dec 20 review): soft CG look, eye-level camera only, no anime grammar, and the player hero in most frames still wears the retired light-skin, red-headband look.
- Storyboard rough spots: 4 place frames (Kirimori, Nagawa, Thunderkiln, Lantern Crown) copied world boards; skin range shows 5 tones.
- Audio fact check: Popple has hit-stop, damage numbers, impact shake/flash and a full music system (36 tracks) but no sound effects, and the 3D dojo and tower screens play no music.

## Open questions (his to answer)
0. Done Dec 20: Godot yes (typed), Act 1 fixes merged (PP-S28). Done Dec 21: battles clip re-recorded.
0g. Merge pets/cutscenes-part-one (PP-S30) into main?
0i. Story clean-up (his words, Dec 21 call: "we need to clean up the story in Popple"). Logged only; no rewrite asked yet. Story sequences are a separate piece of work from gameplay.
0j. Done Dec 22: all five story questions answered (PP-S11 update, PP-S38, PP-S39).
0m. Open, not asked right now (his Dec 22 call: close stalled asks): lock the settled storyboard as part one and change the game's lines; merge pets/cutscenes-part-one; review sprite test v1. Asked again only when there is something finished to look at.
0k. Is the $20 iPhone Monster Hunter "Monster Hunter Stories"?
0l. Cross-project: Suzu is a young adult intern in Captain Z and Z World, a school friend in Popple Pets; Zeke left Enzo Industries there, the Hollow Accord here. Popple only changes on his word.
0h. Bring the 9 animated shots into the game: needs the cloud computer allowed to download from Higgsfield's video host, or the files dropped into the repo by hand.
0a. Hero in full anime cutscenes: default Sora/Mika, face out of shot, or 2-4 preset looks?
0b. Voiced cutscenes (needed for lip sync) or text with mouth flaps?
0c. Are the 6 proposed full-anime beats right (Pale Keep arrival, Make Believe Crown, first Light Contract, Taiga's welcome and meeting Zeke, towers rise, region close)?
0d. 2.5D storyboard test of 6 frames (about 9 credits) or the full pilot (about 100)?
0e. Logo before Suzu's first post; newsletter name ("Suzu's Lantern Letter", working)?
0f. Done Dec 20: tagline locked (PP-S29).
1. Done Dec 20: pets/one-branch merged to main.
2. Done Dec 20: PRs 11 to 15 closed.
3. Older branches left untouched: character/zeke-body-style, claude/project-thread-nxskt1 and z-world hold early Z World (Godot-built Zeke) work inside this repo. Keep, or archive?
4. Offered Dec 19, no answer: archive 2 overtaken tasks (first Suiren build, Soul 2.0 hero sheets); fold region 1 story canvas into the art library canvas.
5. Bosses still on Dec 19 sheets, not redrawn in Round 2; no Round 2 UI art yet.
6. Hero size 44 px vs 30 px resolved to 30 (Dec 17); Forward+ on desktop and retiring toon 3D still unanswered.

## Sources
Task threads (main channel): part one cmsg_01Kb44xokm8NRWNR9Apz7zG57mixsYoKDH3m9GPgah7Ui7 · region 1 story cmsg_01Kb44xokm8NRWNR9Apz7zG5BJiGMaUmb9uNqDvtvpQtif · Suiren slice cmsg_01Kb44xokm8NRWNR9Apz7zG58qLZTrfRYEFgXHeGDobG3L · hero sheets / Round 2 lock cmsg_01Kb44xokm8NRWNR9Apz7zG5545pixXFCcBDfKiWzGBcQz · combined workstream cmsg_01Kb44xokm8NRWNR9Apz7zG5XDqQgLbq6BWUv4Z3QHCSbn.
Canvases: Alignment and direction https://claude.ai/artifact/1RXLtRaihiLdNtN3Z67AKv · Art library https://claude.ai/artifact/Gd1JsPSdLywqJ1dKf1s1ve · Region 1 story https://claude.ai/artifact/88n6VJiorA2RfmjX3prBq8 · Gap analysis https://claude.ai/artifact/6hmHbS3aLciHhoRZN27XJx
