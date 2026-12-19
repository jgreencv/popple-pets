# Popple Pets 3D: models and components list (v0.1, Dec 7 2026)

Status key: **G** = greybox in Godot now, **P** = planned, **S** = shared with the pixel build (data or rules, one save).

## Characters
| Component | Status | Notes |
|---|---|---|
| Hunfolk base body (male) + Sword Master kit | G (low-poly lofted, v0.2) | `three_d/models/hero_model.gd`, pivots for procedural animation |
| Hunfolk base body (female) | P | Mika/Zeke pair |
| Race modifiers: Sagiri, Rillkin, Iwabe, Yomayu | P | height/width/fur from `data/visuals/base_models.json` (S) |
| Class kits (22 classes, 3 look tiers Lv 1/36/60) | P | `data/class_paths.json` (S) |
| Hero animation set | G (procedural) | walk, sprint, attack x3, heavy/finisher, charge, release, dodge, jump, hurt, carve (harvest), contract |
| Equipment sockets (weapon, head, cape, boots) | P | `data/equipment.json` (S) |

## Popples
| Component | Status | Notes |
|---|---|---|
| Froggle (Japanese tree frog) | G (low-poly lofted, v0.2) | starter, hop cycle |
| Mudlet (Asian water buffalo calf) | G | Lv 7 aggressive-by-level demo |
| Fox Kit (red fox kit) | G | story gift |
| Remaining first-25 lines (75 forms) | P | species base + 5-7% trait, from `data/popples_25.json`, `data/evolutions.json` (S) |
| Popple animation set | G (procedural) | idle, hop/trot, attack lunge, hurt, faint, revive, happy, look |
| Partner follow + assist (L) | G | contracted Popple follows and jumps into your chain |

## World
| Component | Status | Notes |
|---|---|---|
| Suiren edge: canal, Lily-Arch Bridge, Canal Row houses, lanterns | G | primitives |
| Causeway gate + depart prompt | G | |
| Road ribbon from a curve | G | baked Curve3D, width varies |
| Wilds kit: ponds, reeds, meadow tufts, rocks, trees, far hills | G | MultiMesh for reeds/tufts |
| Prop kit (houses as object files) | P | `data/world/prop_kit.json` (S) |
| Heightmap terrain from `data/world/hunto.json` | G (region, in the Atlas) / P (walkable field terrain) | `three_d/data/hunto_atlas.json` (S) |
| Remaining 9 towns + 9 roads | P | town look sheets in `bible/world/WORLD-town-looks.md` |
| Harvest nodes (reeds, fishing, mining) | P | `data/harvest.json` (S) |

## Systems
| Component | Status | Notes |
|---|---|---|
| Controller: move, sprint (SP), jump, dash, dodge (+air dodge), jump cancel | G | `three_d/slice1/player3d.gd` |
| J combo x3, Q finisher, hold-J charge | G | combo window 0.75 s, charge full 0.9 s |
| Popple aggro by level, telegraph discs | G | `wild_popple.gd` |
| Bond by standing beside a calm Popple | G | gates the Light Contract |
| Faint > Light Contract (C) / Harvest (E, life skill gate) | G | Harvest gives items + life skill XP; Popple calms and leaves |
| Area triggers + title cards | G | |
| Atlas (M): 3D Hunto diorama from the shared heightmap, towns/dojos/gold roads, you-are-here marker, A/D picks a town | G | `three_d/atlas/`, data baked by `three_d/tools/bake_hunto_3d.py` from the world map prototype (S) |
| Save shared with the pixel build | P | one save across Mac, iPhone, PC |
| Turn-based dojo board in 3D | P | same height step as pixel tactics maps |

## Clean UI (both builds)
| Component | Status |
|---|---|
| Crest + class/level tag + HP/SP bars (top-left) | G |
| Quest tracker with time of day (top-right) | G |
| Context key hints, explore vs combat (bottom-right) | G |
| Combo panel with next inputs, charge label | G |
| Loot/skill toasts (bottom-left) | G |
| Area title card (serif, region line, gold rule) | G |
| World prompt pills + nameplates (red = hostile) | G |
| Pixel build port: area title card, context key hints, combo panel (`scripts/ui/clean_hud.gd`) | G |
| Pixel build: quest tracker top-right, loot toasts bottom-left | P |
