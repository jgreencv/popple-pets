# Popple Pets 3D: art direction target (v0.1, Dec 7 2026)

> **Superseded on Dec 19, 2026** by [`docs/ART-DIRECTION.md`](../ART-DIRECTION.md) (Round 2, locked). Where the two disagree, Round 2 wins. Kept for the record.

**One line:** soft painted JRPG figurines in a bright afternoon meadow. Square Enix-leaning shapes (clean silhouettes, layered capes, believable proportions), lighter and softer colour than the pixel build's dusk, and the same canon as the World Bible.

## Rules
1. **Proportions:** heroes 3.5-4 heads tall (no chibi). Popples are real animals with 5-7% stylization and stay smaller than people (Froggle ankle-to-shin, Fox Kit below the knee, Mudlet calf below the chest).
2. **Shading:** `soft_toon` shader. Three soft bands, shadows lifted toward lilac (never black), warm rim light (#ffd9a8). Specular off. One sun, warm (#ffe6c4).
3. **Palette:** World Bible palettes per area (`data/world/palettes.json`) pushed lighter by ~15% and desaturated slightly. Suiren: lilac roofs, cream walls, canal blue, red Lily-Arch Bridge. Reedmarsh Causeway: meadow green, reed tan, warm dirt road.
4. **Hero (Hunfolk):** madder red layered cape, warm cream tunic, plum baggy trousers, chunky ochre boots, teal sash, gold trim (race sheet palette).
5. **World scale:** the hero is small in frame; trees, rocks and far hills layer the depth. Roads are soft ribbons that wind, never straight lines outside towns.
6. **UI:** clean cream panels with a thin gold rule, plum ink text, rounded corners, a vector sans for body and a serif for area titles. The same layout goes into the pixel build (with its bitmap fonts).
7. **Original only:** nothing modelled, traced or textured from any reference game.

## Target frames
Captured from Godot (`three_d/slice1`, demo run): see `docs/3d/shots/`. Greybox meshes are primitives; the look (light, palette, proportions, UI) is the target, the meshes get replaced by sculpted low-poly models later.

## Light per time of day
Slice 1 is "Afternoon". The pixel build's dusk moods (`data/lighting.json`) map later to sun colour + sky gradient presets.
