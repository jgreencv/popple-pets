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
| PP-S11 | Taiga is the rival, then joins as Hunto's recruit | Dec 17 + Dec 18 ("Yes, Taiga joins") | decided |
| PP-S12 | Popple gear: armband, backpack, small crown (tower drops, forged with dungeon materials); Lillyflower set first | Dec 17, story thread | decided |
| PP-S13 | Divinity Light gauge casts when full; at Lv 60 Divinities become Blooms (Covenant Bloom folds in) | Dec 17, story thread | documented for refinement |
| PP-S14 | No skyships; leave regions through the Pale Keep | Dec 17, story thread | decided (my reading of the route, to confirm) |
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
| PP-S28 | Act 1 script follow-ups from the region 1 story: HD-2D creator first in the opening; #1 TAIGA on the login ranking; Bram's "for the towers" line in Ishikiri; Ren's lantern replaces the skyship ticket (Lyra sends you on to Hoshirai as light). Fox Kit gift lines were already on main | From his Dec 17-18 story decisions (Taiga rival, no skyships, creator big); handed over Dec 20 | built on branch story/act1-followups (off main 27895d0), test run passed (core 0 failures); not on main, waits on his yes. Skyship mast prop and regions.json skyship_dock untouched (environment) |
| PP-S29 | Tagline ideas: his second line "the a premium pixel pet adventure" (read as "A premium pixel pet adventure."), beside "Explore, grow and expand in pixels with your pets." Four options added for him to pick from (both together; "Explore. Grow. Expand. In pixels, with your pets."; "You don't catch them. You promise them."; "Grow up together, one pixel at a time.") | Dec 20 ~1:18 PM ET, timeline ("working in tagline ideas please document and represent on the brand board") | decided Dec 20 ~5:18 PM ET (typed: "Both of yours together"): tagline is "A premium pixel pet adventure. Explore, grow and expand with your pets." Brand board and Alignment board updated |

## Features added (by branch)
- **pets/hd2d-suiren (PR 11, open):** HD-2D Suiren slice (walk, crate, ledge, climb, water, lanterns), 30 px hero sheets, following, wilds, chain fighting, summon/contract light, start screen, creator, autosave, tree-hollow home, Make Believe crown, Resonance gear rules.
- **story/hunto-region1 (PR 12, open draft):** region 1 story bible and data (outline, cast, class roads, towers, divinity, 16 cutscenes, story mode), checker tool.
- **pets/action-combat (PR 13) + pets/turn-based (PR 14) + pets/combat-core:** real-time action combat with tower bosses incl. Orian; turn-based dojo battles with Light, Resonance, Divinity.
- **pets/integration (PR 15, open):** every lane above on one branch (v0.6.x).
- **pets/part-one (Dec 19):** part one story rework (Taiga welcome, Zeke gated on meeting Taiga, Z Nation), premium UI (talk boxes, name labels, notices, HUD), bigger creator, Hunfolk tan, camp prop scale, --film=part1.
- **art/round2-north-star (Dec 19):** docs/ART-DIRECTION.md + Round 2 reference crops + new-set manifest.
- **pets/one-branch (Dec 19, today):** pets/part-one + art/round2-north-star, plus battle UI: dojo turn-based and tower action fight screens moved to the premium UI (commits 80da5db, ae46311). Tests: core 0 failures, save 0 failures, TB all pass, HD2D all pass, ACTION all pass.
- **pets/one-branch 27895d0 (Dec 19, Popple Pets workstream):** floating damage numbers and words (HD2DFx.text) now use the premium UI type: outlined DotGothic16 at full 18 px detail, bold cut for numbers, HUD ink outline; same world size. GitHub test run on the branch passed (import, core tests, web export). Holds every commit of PRs 11 to 15 (each PR head is behind 0); main is behind 0, so a merge to main would be a fast-forward.

- **Direction, Dec 20 (no code, no credits):** direction doc `docs/direction/2026-12-20-feel-2.5d-brand-cutscenes.md` (repo, docs/alignment) and `popple-pets/direction/` (project files): feel rules, 2.5D gap and plan, brand, Suzu as face, storybook start, 3-tier cutscene system, credit estimate from Higgsfield quotes. Review canvas "Popple Pets · Alignment and direction" https://claude.ai/artifact/1RXLtRaihiLdNtN3Z67AKv (6 boards: alignment, feel rules, 2.5D, brand and Suzu, storybook, cutscenes and credits).

## Art made (Higgsfield)
- Dec 18: 6 Soul 2.0 sheets + 15 Seedream concepts, 38.22 credits (Soul sheets off-style).
- Dec 19: 6 Seedream sheet remakes, 15 credits (show the retired old Zeke look).
- Dec 19: Round 2 new set, 19 Seedream sheets, 47.5 credits of a 250 approval.
- Dec 19: 44 part one storyboards + hero sheet, about 63.2 of 65 approved.

## Review files (project files, popple-pets/)
- part-one/Popple-Pets-part-one-review-2026-12-19.mp4 (3:23 playthrough)
- part-one/Popple-Pets-battles-new-UI-2026-12-19.mp4 (55 s, dojo master fight then Gusther tower boss, new UI) + -frames.jpg
- part-one/storyboards/f000-f043.jpg

## In flight and handed to the new Popple Pets workstream
- Battle UI update: done today, clip ready for his review. Rough spots: floating damage text font fixed in 27895d0 (clip not yet re-recorded; Godot on the cloud computer waits on his yes); big titles a bit chunky; tower fight staged on the arena meadow, not in a tower; command-bar portraits slightly soft.
- Storyboard gaps (Dec 20 review): soft CG look, eye-level camera only, no anime grammar, and the player hero in most frames still wears the retired light-skin, red-headband look.
- Storyboard rough spots: 4 place frames (Kirimori, Nagawa, Thunderkiln, Lantern Crown) copied world boards; skin range shows 5 tones.
- Audio fact check: Popple has hit-stop, damage numbers, impact shake/flash and a full music system (36 tracks) but no sound effects, and the 3D dojo and tower screens play no music.

## Open questions (his to answer)
0. Godot set up + battles clip (asked Dec 19, no answer yet). Merge and PR close done Dec 20 (PP-S27). Merge story/act1-followups (PP-S28) into main?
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
