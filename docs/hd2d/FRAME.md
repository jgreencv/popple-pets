# Popple Pets HD-2D: the frame (Step 0) and the Suiren slice (Step 1)

Direction (Jerome, Dec 17): a 2D pixel game inside a 3D world, so perspective and light are real.
This file records the Step 0 choices made to start building. Each is a default that can change; the ones
marked **Jerome** are his call.

## Step 0: the frame

| Choice | Default now | Why |
|---|---|---|
| Renderer | Compatibility (gl_compatibility), unchanged, on every platform | Real 3D sun shadows, lantern light, glow and fog all run on it, and Mac, PC, iPhone and web keep one look. |
| Platforms | Mac, PC, iPhone, web, as today | Nothing in the slice needs more. |
| UI grid | 480x270 units | The game already runs at 960x540 with stretch 2, so the UI is 480x270 today. |
| 3D pixel frame | 960x540, shown 2x (1080p); F2 shows 480x270 for comparison | Today's 32 px tiles and props stay pixel-for-pixel; hero44 (drawn for 480x270) shows at a clean 2x. |
| World units | 1 cell = 1 unit; camera 36 degrees down, FOV 20, about 30 x 17 cells in view | Same framing as the 2D game. |
| Hero size | **30 px on the 480x270 grid (Jerome, Dec 17)**, about 1.9 cells tall; new sheet `assets/sprites/hd2d/hero-boy` | Made by `tools/hd2d/make_sheets_30.py` from the v5 art; adds jump, fall, climb and hang rows. |
| Popple size | small tier on the same grid: Froggle 14 px, Fox Kit 18 px (`assets/sprites/hd2d/`) | Same tool; more tiers come with the sheet factory (Step 4). |
| Where 3D lives | `three_d/` in this project; the 3D slice from z-world is back in Pets unchanged | The toon 3D prototype stays for reference; the HD-2D path is `three_d/hd2d/`. |
| How 3D is made | From the 2D data at load: Suiren's own scene and the road's area data, plus `data/world/hd2d/suiren_slice.json` for placement, joins and relief | Areas stay one source of truth; no hand-built 3D scenes. |

**Jerome:**
1. Hero size: decided, 30 px with new sheets.
2. Desktop extras. Switching desktop to Forward+ (keeping Compatibility on iPhone and web) would add ambient
   occlusion, volumetric fog and engine depth of field, at the cost of two looks to tune.
3. Retire the toon 3D models (`three_d/models`, `three_d/slice1`) once the HD-2D path covers what they show.

## Step 1: Suiren in 3D light

Open `three_d/hd2d/hd2d_slice.tscn` and press F6.

- Suiren (from `scenes/world/suiren_docks.tscn`) and the west 100 cells of Road 1-2 (from its area data) as one lit
  3D diorama, joined by a footbridge over the river from Suiren's north gate.
- The hero, Froggle and Fox Kit at the new scale, shaded by real lights through their normal maps, casting pixel
  shadows. Froggle and Fox Kit follow on the hero's trail (up to 3 can be out).
- Walk, run, jump, crates to stand on, a 2-high ledge to grab and pull up, and a rock outcrop to climb and mantle.
- Midday to dusk: sun height and colour, sky, fog, water, and 42 lanterns and window glows that come on at dusk.
- Tilt-shift depth of field on top, as a post pass that works on the Compatibility renderer.

Shots from the scripted tour are in `shots/`.

### Following, wild Popples and chained fighting (first pass)

- **Following:** Froggle and Fox Kit walk the hero's own footsteps, keep a set gap, run faster the further back they
  fall, hop up and down wherever the hero climbed or jumped, and step aside instead of standing on the hero. They only
  puff back to the hero if more than 24 cells behind (a teleport, say). Popple sizes are unchanged.
- **Wild Popples** in the meadow have a temperament. Curious ones (Gillbub, Koiloo) come over, trade hearts with your
  Popples and circle them; shy ones (Ripplet) run and hide; feisty ones (Kindlit) puff up and come for you.
- **Chained fighting** (feel only, nothing copied): Strike (J, pad X), Leap (K, pad Y) and Call (L, pad RB) fill a
  chain of 3 that plays back to back. Four chains fuse into a finisher: Strike-Strike-Strike = Tide Flurry,
  Strike-Strike-Leap = Rising Arc, Call-Call-Strike = Pack Rush, Leap-Strike-Call = Lantern Burst. Your Popples
  join in on the target. A beaten wild puffs away, gives +1 knowledge of that kind and comes back later.
  Moves and fusions are data: `data/world/hd2d/chain_moves.json`.

### Systems lane, Dec 17 (summon and contract light, creator, autosave, home, gear rules)

Start from `three_d/hd2d/hd2d_start.tscn`: Continue (if a save exists), New character, Open world. Story mode is
listed and comes next.

- **Light Contract (E, pad LB)** next to a wild: a glyph circle opens under it, light spirals into your hand and the
  contract holds or breaks. Chance rises with temperament (curious > shy > feisty), how weak it is and your knowledge of
  its kind. Feisty ones over 60% HP refuse ("Too wild"). A held Popple joins you if fewer than 3 are out, otherwise it
  goes home. A notice card top right names what happened.
- **Summon / recall (Q, pad D-pad up):** Popples rise on pillars of light and fade back to light when recalled.
- **Character creator:** name, race fixed to Hunfolk (other races join later as recruits), 3 paths, 6 skin tones, 8 hairstyles, 10 hair colours, 6 eye styles, 6 eye
  colours, Random, a lit turning preview and a pixel portrait.
- **Autosave** to `user://hd2d_save.json` after a contract, on the way in or out of home, every 60 s and on quit:
  look, place, time of day, party, Popples at home, knowledge, contracted wilds, gear, inventory.
- **Home:** walk into the red house by the docks for a tree-hollow room (round window that follows the time of day,
  vines, roots, two straw nests, lantern). Popples go to the nests and sleep if you stand still.
- **Make Believe crown** is in your bag and worn from the start: shows on the hero's head, +25% EXP.
- **Rules only (no screen yet):** Resonance gear (`data/gear/resonance.json`, `scripts/core/resonance_gear.gd`) and
  class breadth vs depth (`data/class_progress.json`, `scripts/core/class_progress.gd`). See
  `docs/hd2d/RESONANCE-GEAR.md` and `docs/hd2d/PLAN-dec17.md`.
- Films: `-- --film=light`, `-- --film=home` on the slice, `-- --film=creator` on the start scene. Tests:
  `tests/gear/test_resonance.gd`, `tests/gear/test_class_progress.gd`.

## What is not done yet

- The 30 px sheets are shrunk from the existing art, and the jump, fall, climb and hang rows are assembled from existing poses. Drawn 30 px frames would be sharper, faces most of all.
- Props are flat cards with guessed collider heights; only the red house by the docks can be entered.
- Eyes and race traits show on the creator portrait, not yet on the 30 px sprite; there is no girl body yet.
- Gear and class progress have rules and tests but no menu yet; story mode and item cutscenes are next.
- No touch controls in the 3D slice yet, and the title screen does not link to it.
- Fighting is a first pass: the hero's HP simply refills at 0, wilds only live in the meadow, and the turn-based
  dojo grid is still to come.
- Pad Y and the shoulders no longer move the time of day (they are Leap and Call now); T, [ and ] still do.
- The rest of Road 1-2 and the other towns wait for chunk streaming (Step 4).
