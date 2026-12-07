# Popple Pets 3D (Slice 1 greybox)

The 3D build lives in the same Godot 4.7 project as the pixel build (GL Compatibility, so it runs on Mac, iPhone, PC and web, and shares `data/` and one save later). The pixel build's main scene is untouched.

**Play it:** open the project in Godot 4.7, open `three_d/slice1/slice1.tscn`, press F6 (Run Current Scene).

| Key | Does |
|---|---|
| WASD / arrows | move |
| Shift | sprint (uses SP) |
| Space | jump (cancels attack recovery) |
| R | dash |
| K | dodge (once in the air too) |
| J | attack, tap 3 times for the chain |
| Hold J | charge, release for a spin slash |
| Q | finisher after the 3rd hit |
| L | partner Popple assist |
| C | Light Contract a fainted Popple (needs bond: stand still beside it while it is calm) |
| E | Harvest a fainted Popple (needs the life skill) |
| M | Atlas (3D Hunto map; A/D picks a town) |

**Demo capture:** `godot --path . res://three_d/slice1/slice1.tscn --write-movie out.avi --fixed-fps 30 -- --demo` plays the scripted run (town, gate, Atlas, bond with Froggle, spar, Light Contract, Mudlet notices you, charge, assist, harvest).

Folders: `models/` (hero, Popples, toon materials), `shaders/` (soft_toon, soft_toon_world for static props), `slice1/` (world, player, wild Popples, HUD). Docs: `docs/3d/`.
