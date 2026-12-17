# Popple Pets HD-2D (Step 1 slice)

Pixel sprites in a lit 3D world, built at load from the 2D game's own data. See `docs/hd2d/FRAME.md`.

**Play:** open `three_d/hd2d/hd2d_slice.tscn`, press F6.

| Key | Does |
|---|---|
| WASD / arrows, left stick | move |
| Shift, pad B | run |
| Space, pad A | jump; on a ledge, pull up; on a wall, leap off |
| push into rock | climb (W / S up and down, A / D across) |
| J, pad X | Strike |
| K, pad Y | Leap |
| L, pad RB | Call your Popples |
| T | play or pause the day |
| [ and ] | earlier or later |
| F2 | 960x540 or 480x270 frame |
| H | hide the help |

**Checks:** `godot --headless --path . res://three_d/hd2d/hd2d_slice.tscn -- --test` (walk, crate, ledge, climb,
water, followers, lanterns; exit code 0 when all pass).
**Film:** `godot --path . res://three_d/hd2d/hd2d_slice.tscn --write-movie /tmp/hd2d.avi --fixed-fps 30 -- --film` (the same checks, captioned, with a results card). `--film=follow`, `--film=meet` and `--film=fight` film the following, wild Popple and chained fighting checks.
**Shots:** `godot --path . res://three_d/hd2d/hd2d_slice.tscn -- --shots=/tmp/hd2d`.

| File | Does |
|---|---|
| `hd2d_area.gd` | Reads one area (a hand-built scene or area data) into codes, tiles, props, colliders and lights. |
| `hd2d_world.gd` | Builds the 3D ground (chunked, with skirts), water, collision, prop cards and lights. |
| `pixel_sprite.gd`, `.gdshader` | A sheet sprite or card standing in 3D, lit through its normal map, casting a pixel shadow. |
| `hd2d_hero.gd` | Walk, run, jump, ledge grab, mantle, climb. |
| `hd2d_follower.gd` | A Popple out in the field, walking the hero's footsteps and hopping where the hero climbed. |
| `hd2d_wild.gd` | A wild Popple with a temperament: curious, shy or feisty. |
| `hd2d_chain.gd` | Strike, Leap, Call, the chain of 3 and its fusions. |
| `hd2d_fx.gd` | Damage numbers, emotes, puffs and slash arcs. |
| `hd2d_slice.gd` | The slice: frame, camera, time of day, HUD, tour and checks. |
| `tilt_shift.gdshader`, `water.gdshader` | Post pass and water. |

Placement, joins, relief and the party are data: `data/world/hd2d/suiren_slice.json`.
