# Popple Pets v0.5: "The Pale Keep" (next release plan)

Sources: Jerome's Dec 4 memos (story arc and evolution at 3:06 PM, combat and co-op at 9:15 AM, mobile at 2:18 PM). Story detail is in `farm/story/STORY-ARC-v0.2.md` (project files). The live build is at https://popple-pets.vercel.app: `main` is production, `test` is a protected preview.

## Where we are (built and live on `test`)

- Core loop: explore Hunto (Suiren start), field combat (Q/E/F, dodge, combos, crowding packs), turn-based dojo tactics, the Light Contract.
- Creation flow: race > path > weapon (v0.4b paths). The skills board has I-III evolutions and 2 loadouts. Resonance Gear. Level cap 70 with milestones. Covenant Bloom at Lv 60 (debug F4).
- 25 Popples plus the v6 sprites. Mounts on M: Akarima to ride, Whalesy to swim, Kazetsuru to fly (stamina).
- Tower Dojo core. Save v5.
- Mobile: portrait and landscape switch live, touch controls, the Scroll menu reflows.
- Web hosting: Vercel builds every push, and the core tests gate each deploy.

## Release order (each step ships to `test` on its own and stays playable)

| # | Feature | What "done" means | Breaks old structure? |
|---|---|---|---|
| 1 | **Region data model** | `data/regions.json`: regions, 10 towns each, **4 dojos each**, deviation band, species targets, life skills, businesses. Hunto is filled in. Hoshirai and Golden Reach are stubbed. | Yes. Hunto goes from 3 dojos to 4. Migrate the save (v6) so old saves keep their dojo badges. Add the 4th dojo (Lantern River) as locked. |
| 2 | **The Pale Keep** (dream world) | A new scene. It triggers on save, sleep, dojo clear and boss clear. Mentor dialogue, a lore card, skip after the first visit. The player wears the Dusk Mantle. | No. It's added on top of save and sleep. |
| 3 | **Story installment: Act 1 part 2** (see below) | 8 beats are playable, from first sleep to the Hanyao harbour, using the Pale Keep scenes. | Small. The intro beats move. Old saves skip to the right beat. |
| 4 | **Chibi style sheet, then the human sprite pass** | Jerome approves the sheet (Ren, Zeke, a villager in 3 regional outfits). Then the player, NPC and ridden sheets are redrawn at about 1:2.2. | Sprite anchors change. Re-check mount offsets and the HUD portrait. |
| 5 | **Lantern River Dojo** (Hunto's 4th) | A tactics map with river current cells and light pillars. Master and partner Popple. A badge. | Fills the slot from step 1. |
| 6 | **Businesses v1** | Open one business in Hunto (a tea house in Kirimori). Popples work shifts, it earns income, upgrades are tied to life skills. | No. It's a new system. |
| 7 | **Skyship dock** | The Hanyao harbour dock and a ticket from the Act 1 close. Hoshirai is a "coming soon" scene with art. | No. |
| 8 | **Species registry** | `data/species/registry.json` with region, base or evolved form, line, and deviation. Validation test: Hunto's target is 152, and every species is inside its deviation band. | Yes for tooling. The existing 25 plus the v6 sprites get registry entries. |
| 9 | **Region concept art** | Environment keys and 6 master species each for Hoshirai and Golden Reach, plus the Pale Keep key art (art lanes). | — |

Rule: each step updates `docs/CHANGES-v0.5.md` with anything that breaks the old structure, plus the patch.

## Story installment for v0.5: Act 1 part 2, "The Pale Keep"

1. **First sleep in Suiren.** You fall into the Pale Keep in the Dusk Mantle. Lirae greets you by name, which you never told her.
2. **The first memory.** Lirae shows Auren making the first Light Contract with an Essence. Auren is never seen clearly, always backlit.
3. **The Tide Dojo win, then the Keep.** Lirae explains that the Light Contracts are thinning and the Hollow Accord is forging Dark Contracts.
4. **Kirimori.** The Mist Temple win, then the Keep. A dream fight against a Hollow echo teaches dodging in Mantle form.
5. **Hanyao.** At the Kiln Court, the Accord's Binders try to take your Popple's contract. Your bond glows white, the same light as Auren's.
6. **The Keep.** Lirae says it out loud: you carry Auren's line. That's why the crossing chose you.
7. **The Lantern River Dojo** (the new 4th). The Accord's leader watches from a lantern barge and leaves without a fight.
8. **The Act 1 close.** A skyship ticket arrives at the Hanyao harbour. Hoshirai is on the horizon. In the last Keep visit, a second shadow stands behind Lirae (Morrow, unnamed).

## Waiting on Jerome (this doesn't block steps 1-3)

The species count math, the names (Auren, Morrow, Bax, Lirae, Hoshirai, Golden Reach, Fogharbor), the Region 3 deviation, the Lantern River Dojo, and the 5 COMBAT-v0.2 questions.
