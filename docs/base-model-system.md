# Base model system (characters, Popples, towns)

Status: **v0 spec, from Jerome's "people modeling notes" voice memo (Dec 4, 2026).** Numbers marked *proposal* are Claude's first pass and need Jerome's review. The data lives in [`data/visuals/base_models.json`](../data/visuals/base_models.json).

## The idea in one line

Don't draw every character, Popple and building from scratch. Build a small set of strong **base models** once, then make every variation by applying **modifiers** to them. The same base models work as 2D pixel sprites today and as 3D models later.

## Why

- **Scale.** V1 has **152 Popples** you can catch and evolve, each with 3 stages. Drawing all of them one by one doesn't scale. About a dozen species types does.
- **Consistency.** Every hero, Popple and house shares the same proportions, lighting and pixel density, because they all come from the same bases.
- **2D and 3D from one source.** The game is pixels first (PP-14), with a 3D battle layer later. If the source of truth is a 3D base model rendered to pixels, the 3D layer reuses the same models instead of starting over.
- **Lighter world.** Towns reuse one kit of props, so there is less to load and less to design for each new place.

## The pipeline: 3D base model, pixel output

1. **Base mesh.** A low-poly 3D model with a standard rig: one per character body type, one per Popple species type, one per world prop.
2. **Modifiers.** Per-instance changes: scale (height, width), surface (fur, feathers, scales, moss, cloth), palette, and attachments (tail, horns, cloud puff, ember tip).
3. **Pixel render.** Render each animation from the fixed 3/4 top-down camera at native pixel size, then quantize to the v4 palette with the warm upper-left rim light. The output is the same sheet layout the game already uses (`assets/sprites/v4/README.md`), so `slice4.py` and the actor scripts don't change.
4. **3D later.** The battle layer loads the same rigged meshes with a toon or pixel shader.

Animations are authored once per rig (idle, walk or move, attack, hurt, plus roll for heroes) and shared by everything on that rig.

## 1. Characters: body types + race modifiers

There are 2 body types (`boy`, `girl`) on one shared humanoid rig. A race is not a new model. It's a modifier set on the base: height, width, a surface layer, and silhouette attachments.

| Race | Height | Width | Surface | Attachments |
|---|---|---|---|---|
| Hunfolk | 1.0 (reference) | 1.0 | cloth | layered cape, laced boots |
| Sagiri | 1.3 | 0.8 *proposal* | feathers | long neck, head plumes, stilt sandals, wing cape |
| Iwabe | 1.1 | 1.8 | stone and moss | moss mantle, rope belt, wide hakama |
| Rillkin | 0.6 | 1.15 *proposal* | otter fur | thick tail, big backpack |
| Yomayu | 1.0 | 0.9 *proposal* | moth down | antennae, fluffy ruff, bell wing-cloak |

Heights come from `data/races/*.tres`. Iwabe's width (1.8) comes from its silhouette text. The other widths are proposals.

Class gear then layers on top as attachments, so 2 bodies x 5 races x 15 classes doesn't mean 150 hand-drawn heroes.

## 2. Popples: species types + per-Popple mutation

A **species type** is a base body plan with its own rig. Each Popple is a species type plus:

- **Real-animal proportions** (snout length, ear size, leg length).
- **Its 5 to 7% deviation trait** (the Popple rule, PP-19), applied as a modifier that grows across baby, juvenile and adult.
- **Element palette and surface.**
- **Stage scale** (baby 1.0, juvenile about 1.35, adult about 1.8, as a *proposal*).

These are the first species types, with the 25 Hunto Popples already sorted into them:

| Species type | Rig | Hunto Popples |
|---|---|---|
| `hopper` | amphibian hop | Froggle |
| `crawler` | low lizard crawl | Gillbub |
| `slinker` | long low mammal | Ripplet, Tenni, Nivlet |
| `small_quadruped` | 4-leg trot | Kindlit, Nukko, Pandle |
| `hoofed` | 4-leg hoof | Uribun, Mudlet, Dapplit, Hopsy |
| `perching_bird` | small bird hop and flap | Dipdot, Kinpip, Fukumi |
| `waterfowl` | duck waddle and paddle | Dabbit |
| `wader` | long-leg bird | Tufflet |
| `swimmer` | fish swim | Koiloo |
| `glider` | squirrel run and glide | Glidekin |
| `climber` | primate | Yukip |
| `shelled` | round armored roll | Prickit, Scalbie, Mossbit |
| `insect` | 6-leg crawl and wing | Grubbo, Glimby |

That's 13 rigs covering 25 Popples, and they should cover most of the 152. A new species type is only added when no existing rig can carry the animal.

## 3. World: environment bases + a shared prop kit

- **Environment bases** are the ground, water and terrain sets for each biome (canal town, reed marsh, mountain spring, snow field, and so on).
- **The prop kit** is one shared library of object files (`.obj` or `.glb`): trees, houses, docks, lanterns, fences, rocks. Every town is built from the same kit.
- **Variation** comes from per-town palette, scale and surface swaps (for example, a snow cap on the same house), not new models.
- Houses get a modular base model (walls, roof, door and window parts) so new buildings are new combinations.

The 10 towns of Hunto come from about 4 environment bases plus one kit.

## What's next

1. **Jerome:** confirm the widths and stage scales marked *proposal*, and that 152 is the V1 roster target.
2. Model the humanoid base and the `hopper` base (Froggle) as the first test, render them to pixels, and compare them with the current v4 sheets.
3. Rig the remaining species types as new Popples need them.
4. Build the first prop kit (tree, house, dock, lantern) and rebuild the Suiren docks from it.
