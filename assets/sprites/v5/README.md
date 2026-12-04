# Popple Pets sprites v5: 64x96 production heroes (Godot v0.3)

These are the first production hero sprites at the 64x96 in-game size Jerome approved. There are two heroes: the Hunfolk Swordsman boy in the **Reedmouth Guard** set and the Hunfolk Wizard girl in the **Lantern Kasa Vestments** set. There are also three VFX sheets that any class can reuse.

- **True pixel art.** Every pixel sits on the grid, with no blur or half pixels. Alpha is only 0 or 255.
- **Palettes.** Each hero has one palette of 32 colours, including the outline inks. The VFX sheets use 13-17 colours each.
- **Outline.** Every hero frame has a clean 1 px dark outline in a hue-matched colour.
- **Height.** Idle S is **88 px** tall for both heroes, measured from hat or hair tip to sole. Other directions are 88-92 px, because N and E show more hair or hat.
- **Popples unchanged.** Popple pixel sizes are the same as v4. Jerome judges the scale in game (see `lineup-*.png`).
- **Scaling.** Use nearest-neighbour filtering and integer scale only.

## Files

| Sheet | Cell | Anchor (feet centre) | Grid | Animations (frames @ fps, mode) |
|---|---|---|---|---|
| `boy.png` / `.json` | 64 x 96 | 32, 95 | 8 cols x 15 rows | idle 4@5 loop, walk 8@10 loop, run 8@14 loop |
| `boy-action.png` / `.json` | 112 x 120 | 56, 116 | 6 x 25 | roll 6@16 once, hurt 3@10 once, slash1 5@14 once, slash2 5@14 once, rising 6@14 once |
| `girl.png` / `.json` | 64 x 96 | 32, 95 | 8 x 15 | idle 4@5 loop, walk 8@10 loop, run 8@14 loop |
| `girl-action.png` / `.json` | 112 x 120 | 56, 116 | 6 x 20 | roll 6@16 once, hurt 3@10 once, cast 6@10 once (hold 3-4), throw 6@14 once |
| `vfx-slash.png` / `.json` | 112 x 112 | 56, 56 (centre) | 5 x 15 | slash1 / slash2 / rising, 5@20 once, in each of s, se, e, ne, n |
| `vfx-orb.png` / `.json` | 64 x 40 | 32, 20 | 6 x 3 | orb 6@12 loop, trail 6@12 loop, impact 6@16 once |
| `vfx-common.png` / `.json` | 40 x 40 | 20, 20 | 6 x 2 | hitspark 6@20 once, dust 6@14 once |

**Why two cells per hero.** The 64x96 cell holds the locomotion set. Roll, hurt and attacks reach well outside 64 px: the roll dive, the recoil, and the sword or staff at full extension. They live in a 112x120 action sheet with the **same feet anchor and the same character scale**. Both sheets use the same pixel size, so the engine just swaps SpriteFrames. Nothing is rescaled.

Other files:

- `*-preview-3x.png`: the whole sheet at 3x. Each row is labelled, cell borders are drawn, and the foot baseline is marked.
- `gif/<sheet>-<anim>.gif`: each animation at 3x, with all directions side by side.
- `lineup-1x.png` (native) and `lineup-3x.png`: v5 boy and girl (idle S and E) beside the v4.1 44 px boy, Foxkit, Froggle and p01 Froggle, on one ground line.
- `slice-log-*.txt`: what the slicer found. It lists rows and frames, the scale for each row, `NOTE` and `CAP` scale corrections, and any `nudge` or `CLIP`.
- `raw/`: the original Higgsfield generations (gpt_image_2_6, high, 2k, transparent background). `*-v1*` are rejected takes, kept for reference.
- `tools/snap5.py`: the hero pipeline. `tools/vfx5.py` handles VFX, `tools/lineup5.py` builds the lineup, and `tools/prompts5.py` holds the exact prompts.

## Sheet layout and JSON

- **Rows.** Each row is one animation in one direction. Directions are drawn as **s, se, e, ne, n**, so the boy's `boy.png` rows run `idle_s, idle_se, idle_e, idle_ne, idle_n, walk_s ... run_n`. Frames run left to right from column 0.
- **Mirroring.** `"mirror": {"sw": "se", "w": "e", "nw": "ne"}`. For those facings, play the listed row with `flip_h = true`. The anchor is horizontally centred, so flipping keeps the feet in place.
  - Every drawn row was generated facing the correct way, so no row in v5 is pre-flipped. This fixes v4's swapped SE rows.
  - The only hand swap left is the engine's own W/SW/NW flip: the sword or staff changes hands on those facings. This is standard for 5-direction sheets.
- **Frame lookup.** `anims[key] = {row, frames, grid_frames, count, fps, loop, mode, events?}`.
  - `frames` index the `frames[]` list. Each entry has `{x, y, w, h}` in sheet pixels, which is the Godot `AtlasTexture.region`.
  - `grid_frames` are `row * columns + col`, for hframes/vframes or Phaser spritesheets.
- **Gameplay hints** in `anims[].events`:
  - slash1 and slash2: `hit_frame` 2
  - rising: `hit_frame` 3
  - roll: `iframes` 1-4, and spawn dust on frames 1 and 5
  - cast: `hold_frames` [3, 4]. Loop these while charging, then play throw.
  - throw: `release_frame` 2. Spawn the orb from `vfx-orb` at the lantern, about 40 px above the feet, in the facing direction.
- **Palette.** `palette` lists the hex colours of each sheet.

### Godot 4 (AnimatedSprite2D)

- Import each PNG with Filter **Nearest**, Mipmaps off, Compress Lossless.
- Set `centered = false` and `offset = -Vector2(anchor)`. The node position is then the character's feet. Turn on Y-sort on the parent.
- Locomotion and action sheets have different anchors, so set the offset each time you switch SpriteFrames.

```gdscript
func load_frames(path_json: String) -> Dictionary:
    var meta = JSON.parse_string(FileAccess.get_file_as_string(path_json))
    var tex: Texture2D = load(path_json.get_base_dir() + "/" + meta.image)
    var sf := SpriteFrames.new(); sf.remove_animation("default")
    for key in meta.anims:
        var a = meta.anims[key]
        sf.add_animation(key); sf.set_animation_speed(key, a.fps); sf.set_animation_loop(key, a.loop)
        for id in a.frames:
            var f = meta.frames[id]; var at := AtlasTexture.new(); at.atlas = tex
            at.region = Rect2(f.x, f.y, f.w, f.h); sf.add_frame(key, at)
    return {"frames": sf, "anchor": Vector2(meta.anchor[0], meta.anchor[1]), "mirror": meta.mirror}

func play_dir(spr: AnimatedSprite2D, set: Dictionary, anim: String, dir: String) -> void:
    var src: String = set.mirror.get(dir, dir)
    spr.sprite_frames = set.frames; spr.centered = false; spr.offset = -set.anchor
    spr.flip_h = set.mirror.has(dir); spr.play(anim + "_" + src)
```

### VFX

- **Slash arcs** (`vfx-slash`).
  - The rows `slash1_e`, `slash2_e` and `rising_e` are the drawn arcs.
  - The `_s`, `_se`, `_ne` and `_n` rows are baked rotations of them. They were rotated at 6x and majority-downsampled, so they stay pixel-clean.
  - W, SW and NW use `flip_h` of e, se and ne. You can also rotate the `_e` row freely.
  - Put the cell centre on the hero anchor plus `(facing * 18, -40)`, then tune by eye.
- **Orb** (`vfx-orb`).
  - `orb` is the projectile loop.
  - `trail` is an orb with its tail pointing left: rotate the node to the travel angle.
  - `impact` plays at the hit point.
- **Common** (`vfx-common`). `hitspark` goes on any hit. `dust` is the dodge-roll puff, placed with its anchor about 8 px above the feet.
- **Style.** The VFX are lit pixels with no dark outline, so additive or normal blending both work.

## How they were made

1. **Generation.** One Higgsfield image per animation: gpt_image_2_6, quality high, 2k, transparent background.
   - Each image is a strict grid of 5 rows (s, se, e, ne, n) by N frame columns.
   - References: that hero's turnaround (`farm/races-classes/art/08` or `09`) plus `refs/races-classes/04` as the hi-fi pixel target. The VFX sheets used `refs/combat-fusion/01`.
   - Each prompt spells out every row's facing and says no row may face left. The girl's prompt also fixes which side the staff is on in every row.
   - The roll prompt says S rolls toward the camera and N rolls away. This fixes the v4 sideways roll.
2. **Slicing** (`snap5.py`). Rows come from alpha projection and frames from connected components. Two touching frames are split at the emptiest column.
3. **Palette.** One per hero, from k-means in chroma-weighted Lab over every raw frame. Colours are sampled by the square root of their count, so small accents (plum, blossom pink, teal pauldron) keep their own entries.
4. **Scale.** Idle S sets 88 px. Every other row is normalised to idle in the same direction, using all frames for walk and run and the rest frames for roll, hurt and attacks.
   - The few rows that would poke out of the top of the cell are shrunk by up to 3% (`CAP` in the logs).
5. **Snap.** Each source pixel maps to its nearest palette colour first. Each game pixel then takes the **majority** colour under it, with dark inks weighted up so thin lines survive. Nothing is averaged.
   - **Cleanup:** orphans and pin holes are removed, and light texture speckle (the quilting noise) is smoothed. Detached generator shadow dashes are dropped.
   - **Outline:** every silhouette edge pixel is re-inked with the nearest dark ink to a darkened version of itself.
6. **Placement.** The anchor is the feet centre:
   - x is the median column of the torso band.
   - y is each row's ground line. Run float, roll and rising-slash hops keep a capped lift.
   - A frame whose staff or hat tip is 1-3 px over one cell edge slides inward by that much (`nudge` in the logs) instead of being cut.

Re-run everything:

```
python3 tools/snap5.py heroes raw .          # boy + girl sheets, previews, GIFs
python3 tools/vfx5.py raw .                  # VFX sheets
python3 tools/lineup5.py . ../v4 lineup      # lineup-1x / -3x
```

The raw folder is `raw/` (`fixes5.json` is optional; v5 needs none).

## Status: production-ready vs rough

**Production-ready (my call after checking every 3x preview):**

- Boy and girl idle, walk and run in all 5 directions. They are on model to the turnarounds, with steady scale, feet on the baseline and clean loops.
- Boy and girl dodge roll. S tumbles toward the camera and N tumbles away, with front and back views. SE, E and NE roll forward.
- Boy slash1 and rising, all directions.
- Girl cast, all directions. The orb builds at the lantern on frames 4-6.
- Girl and boy hurt, all directions.
- `vfx-orb`, `vfx-common`, and the `_e` rows of `vfx-slash`.

**Usable but rough:**

- **Boy slash2.** On S and SE the backhand sweeps to the same side as slash1 instead of the opposite side, so slash1 into slash2 reads less like a left-right combo on the front facings. E, NE and N are fine.
- **Girl throw, S and SE.** The forward thrust swings low to the viewer's left, not straight at the camera.
  - The E, NE and N throw rows draw a small orb dot leaving the lantern on frame 2. If the engine also spawns the VFX orb, hide one of them.
- **Baked slash rotations** (`_s`, `_n` and the diagonals). These are programmatic rotations, not hand-drawn arcs. They read fine at speed, but the droplets get a little chunkier.
- **Proportions.** The generator drew the heroes at about 4.5 heads, slightly chunkier than the 5.5-head turnarounds. All rows match each other, though.
- **Faces at 1x.** Eyes are 1-2 px dark marks, and the girl's face is small under the kasa brim. That is normal at this size, but worth a hand-pixel pass on the idle S frames if they read too dark.
- **Texture.** The boy's quilted vest and the girl's robe embroidery still show some single-pixel texture.
- **Girl run SE frame 2.** It was split from a touching neighbour, and 4 px of the staff tip is cut at the cell edge.
- **Shadow pixels.** A few idle frames keep a faint 1-2 px generator shadow under the boots.
- **Action sheet cell.** The 112x120 action cell is not 64x96. Jerome should confirm that a separate action-cell size is fine for v0.3.
