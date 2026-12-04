# Popple Pets sprites v4

Production field sprites for the heroes and the first Popples. All sheets are at **native 480x270** pixel scale. Don't scale them in the source files: scale the whole game view by an integer (x4 = 1920x1080) with nearest-neighbour filtering.

- **Style:** HD lit pixel art in a 3/4 top-down view, with the pastel dusk palette and warm lantern rim light from the upper left.
- **Hero height:** 58 px. That is about 10% smaller than v3's 64 px, as Jerome asked.
- **Popple sizes:** unchanged from v3. Foxkit and Kindlit are about knee height on the hero. The frogs are about ankle to shin height. See `lineup-3x.png`.

## Files

| Sheet | What it is | Cell (w x h) | Anchor | Rows | Animations (frames @ fps) |
|---|---|---|---|---|---|
| `boy.png` / `.json` | Boy hero, 8-direction movement | 60 x 61 | 30, 60 | 20 | idle 4@5 loop, walk 8@10 loop, run 8@14 loop, roll 6@14 once |
| `girl.png` / `.json` | Girl hero, 8-direction movement | 58 x 61 | 29, 60 | 20 | idle 4@5, walk 8@10, **run 7@14** (the generator drew 7 frames), roll 6@14 once |
| `foxkit.png` / `.json` | Foxkit (v3 design, flame-tip tail), field | 38 x 30 | 19, 29 | 12 | idle 4@5, trot 6@10, attack 6@12 once, hurt 4@10 once |
| `froggle.png` / `.json` | Froggle (v3 / sprites-hf design, pink blossom puff), field | 26 x 23 | 13, 22 | 12 | idle 4@5, hop 6@10, attack 6@12 once, hurt 4@10 once |
| `p01-froggle` | Popples-25 #1 Froggle, baby (mint, pink cheeks, lavender cloud puff) | 26 x 21 | 13, 20 | 12 | idle 6@6, hop 6@10, attack (cloud bop) 6@12, hurt 6@10 |
| `p02-ripplet` | #2 Ripplet, otter pup with tail droplet | 26 x 20 | 13, 19 | 12 | idle 6@6, lope 6@10, attack (whirl slap) 6@12, hurt 6@10 |
| `p03-dipdot` | #3 Dipdot, kingfisher chick with beak water bead | 24 x 18 | 12, 17 | 12 | idle 6@6, hop 6@10, attack (beak jab) 6@12, hurt 6@10 |
| `p04-koiloo` | #4 Koiloo, koi fry with moonlit fins, drawn in a ripple ring | 24 x 17 | 12, 16 | 12 | idle 6@6, swim 6@10, attack (moon veil) 6@12, hurt 6@10 |
| `p05-gillbub` | #5 Gillbub, salamander larva with back pebbles | 22 x 13 | 11, 12 | 12 | idle 6@6, crawl 6@10, attack (stone roll) 6@12, hurt 6@10 |
| `p06-kindlit` | #6 Kindlit, red fox kit with ember tail tip | 36 x 27 | 18, 26 | 12 | idle 6@6, trot 6@10, attack (ember flick) 6@12, hurt 6@10 |

Other files:

- `*-preview-4x.png`: the whole sheet at 4x. Each row is labelled, and a line marks the foot baseline.
- `gif/<sheet>-<anim>.gif`: one GIF per animation, with every direction side by side, at 4x.
- `lineup-3x.png`: a scale check. It shows idle S and E for every sheet on one baseline.
- `slice-log-*.txt`: rows and frames found, the scale of each row, and any drift warnings.
- `raw/`: the original Higgsfield generations (gpt_image_2_6, 2k, transparent), plus `fixes.json`, which lists the rows that were mirrored.
- `tools/slice4.py`: the slicer. Run `python3 slice4.py RAWDIR OUTDIR [--only boy,girl] [--sharp 70]`.
- `tools/lineup4.py`: builds the lineup. Run `python3 lineup4.py OUTDIR lineup-3x.png`.

## Sheet layout

- Every sheet is a uniform grid. Each **row** is one animation in one direction, and frames run left to right from column 0.
- Rows are grouped by animation, then by direction:
  - **Heroes:** directions `s, se, e, ne, n`, so rows run `idle_s, idle_se, idle_e, idle_ne, idle_n, walk_s ... roll_n` (20 rows).
  - **Popples:** directions `s, e, n`, so rows run `idle_s, idle_e, idle_n, <move>_s ... hurt_n` (12 rows).
- **Mirrored directions:** the JSON `mirror` map lists the directions you get by flipping a drawn row horizontally (`flipX`).
  - Heroes: `sw` = flipped `se`, `w` = flipped `e`, `nw` = flipped `ne`.
  - Popples: `w` = flipped `e`.
- **Anchor:** `anchor` is the same `[x, y]` in every cell. x is the body centre and y is the foot or shadow baseline. Put the sprite's origin there and every frame and direction lines up. The anchor is horizontally centred, so mirroring needs no offset.
- **Frame lookup:** `anims[name] = {row, frames:[ids], count, fps, loop}`. `frames[id] = {x, y, w, h}` in sheet pixels.
- **Effects in the cell:** dodge-roll and the Popple attacks draw their effects (water, sparks, fire puff) inside the cell, centred on the anchor. The sprite does not travel inside its cell, so the engine moves the body, for example the roll distance.

### Phaser 3

```js
// preload
this.load.spritesheet('boy', 'sprites/v4/boy.png', { frameWidth: 60, frameHeight: 61 });
this.load.json('boyMeta', 'sprites/v4/boy.json');
// create
const m = this.cache.json.get('boyMeta');
for (const [key, a] of Object.entries(m.anims)) {
  this.anims.create({ key: `boy-${key}`, frames: a.grid_frames.map(i => ({ key: 'boy', frame: i })),
                      frameRate: a.fps, repeat: a.loop ? -1 : 0 });
}
const boy = this.add.sprite(x, y, 'boy').setOrigin(m.anchor[0] / m.cell[0], m.anchor[1] / m.cell[1]);
// facing: dir in {s,se,e,ne,n,sw,w,nw}
const src = m.mirror[dir] || dir;  boy.setFlipX(!!m.mirror[dir]);  boy.play(`boy-walk_${src}`, true);
```

The JSON has two kinds of frame index. Don't mix them up:

- **`anims[k].grid_frames`** are grid cell numbers: `row * columns + col`, where `columns` is in the JSON (8 for the heroes, 6 for the Popples). Phaser's `load.spritesheet` and Godot's `hframes`/`vframes` number cells this way. Use these with a spritesheet loader.
- **`anims[k].frames`** index into the JSON `frames[]` list, which holds the exact pixel rect for each frame. Use these to build atlas regions. Rows shorter than the sheet width (idle 4 of 8, girl run 7 of 8) leave empty cells, so the two kinds of index differ.

### Godot 4 (AnimatedSprite2D + SpriteFrames)

- Import each PNG with **Filter: Nearest**, Mipmaps off, Compress: Lossless.
- Build a `SpriteFrames` from the JSON. Add one animation per `anims` key, with speed = `fps` and loop = `loop`. Each frame is an `AtlasTexture` whose `region` is `Rect2(x, y, w, h)` from `frames[id]`. A small `@tool` script or an EditorImportPlugin can generate this from the JSON.
- Set `AnimatedSprite2D.centered = false` and `offset = -Vector2(anchor[0], anchor[1])`. The node's position is then the character's feet. Use Y-sort on the parent so depth sorts by feet.
- For mirrored directions, set `flip_h = true` and play the row named in `mirror`. The anchor is centred, so flipping keeps the feet in place.
- Hero movement: pick the direction from the velocity angle in 45° sectors. idle → walk → run are separate animations. Play roll once and return to idle or run on `animation_finished`.

```gdscript
var meta = JSON.parse_string(FileAccess.get_file_as_string("res://sprites/v4/boy.json"))
var tex = load("res://sprites/v4/boy.png"); var sf = SpriteFrames.new()
for key in meta.anims:
    var a = meta.anims[key]; sf.add_animation(key); sf.set_animation_speed(key, a.fps); sf.set_animation_loop(key, a.loop)
    for id in a.frames:
        var f = meta.frames[id]; var at = AtlasTexture.new(); at.atlas = tex
        at.region = Rect2(f.x, f.y, f.w, f.h); sf.add_frame(key, at)
$AnimatedSprite2D.sprite_frames = sf
$AnimatedSprite2D.centered = false
$AnimatedSprite2D.offset = -Vector2(meta.anchor[0], meta.anchor[1])
```

## How they were made

1. **One Higgsfield image per animation.**
   - Heroes and the v3 Popples: rows are directions.
   - Popples-25: two animations per image, 6 rows by 6 columns.
   - References: the sprites-hf raw sheet plus sf-2 for the heroes. For #1–6, the baby-stage crop of each popples-25 strip, with the foxkit sheet as a style reference.
   - The prompt asks for a strict grid with the same character scale in every cell. This mostly fixed the v3 row-scale drift.
2. **Slicing (`slice4.py`).**
   - Rows are found by alpha projection and frames by connected components.
   - Soft haze or glow is cut: the alpha threshold rises to 220 on halo images, and near-white rim pixels touching the background are peeled off.
3. **Scale normalised to idle.**
   - The idle image has one scale, so idle_s = target height.
   - Each walk and run row is scaled to match the idle row of the same direction.
   - Roll, attack and hurt rows are scaled from their rest frames (first and last; for roll the crouch counts as 0.86 of standing height).
   - A row is clamped to ±8% of its image's median scale, and any clamp is logged as `WARN`.
4. **Downscale and palette.** Premultiplied box downscale, then a light unsharp mask, binary alpha, and a shared palette (64 colours for the heroes, 40 for the Popples).

## Still rough / known issues

- **Hero dodge-roll, S and N rows.** The dive frames (1 and 4) are drawn diving sideways to the viewer's right, not toward or away from the camera. They read fine at speed, but the roll is really a side roll with front and back bookends.
- **Mirrored SE rows.** The generator drew the boy's walk SE row and the girl's idle, walk and run SE rows facing SW, so those rows are mirrored (see `raw/fixes.json`). On those rows the boy's sword hip and the girl's staff hand are swapped. The engine's own W/SW/NW mirroring swaps them the same way.
- **Girl run.** 7 frames instead of 8, still at 14 fps, so the cycle is slightly quicker than the boy's.
- **NE rows.** These lean toward a plain back view with only a slight right turn, especially boy walk NE and girl run N/NE.
- **Froggle designs.**
  - The v3 `froggle` sheet follows the old sprites-hf design: sage/beige with a big pink blossom puff, which is larger than "one small trait".
  - `p01-froggle` is the popples-25 canon: mint, pink cheeks, lavender cloud.
  - Pick one for the build. p01 is the newer canon.
- **Foxkit and Kindlit.** Foxkit (v3 sheet) has a real tail flame. Kindlit (#6 baby) only has a faint ember glow, per popples-25.
- **Koiloo (#4).** At 15 px the white koi with its ripple ring reads as a small white and orange blob, and some glow-halo speckle remains on the edges. It needs a hand pass or a regenerate without the glow.
- **Kindlit halo.** The idle and trot rows of p06-kindlit had a white glow halo. Most of it was removed, but a few light edge pixels remain on trot S and E.
- **Gillbub (#5).** Only 11 px tall and dark. The pebble count on its back varies (2–4) between frames.
- **Clamped rows.** These rows drifted more than 8% and were clamped. They look acceptable in the previews but are the first place to check if a size pop shows up in game:
  - ripplet attack and hurt (S and N)
  - dipdot hop_n and hurt_n
  - foxkit trot_e
  - froggle attack_n
  - kindlit attack_e and hurt_e
