# Popple Pets sprites v6: 2x Popples and the first mounts (v0.4, 960x540)

v6 brings the core Popples up to the 960x540 game resolution, next to the v5 64x96 heroes (88 px tall). It also adds the first three mount Popples with ridden sheets for the boy and the girl. The mount design notes are in `farm/mounts/MOUNTS.md`, and the data is in `farm/mounts/mounts.json`.

- **True pixel art, redrawn rather than scaled.** Every sheet comes from a new high-resolution Higgsfield generation (gpt_image_2_6, high, 2k, transparent background), using the v4 sheets and the popples-25 art as references. It is then snapped to the grid with the v5 majority-vote pipeline. Nothing is nearest-neighbour upscaled from v4, so the fur clusters, rim light and feather detail are new.
- **Palette and edges.** Each sheet has its own palette: 25-27 colours for the Popples and 37-41 for the mounts and ridden sheets. Alpha is only 0 or 255, and every sprite has a 1 px hue-matched dark outline.
- **Baseline.** Feet (or the waterline) sit on the anchor in every frame. Hops and pounces keep a capped lift, and flight rows use a fixed altitude.
- **Directions.** Every animation is drawn in s, e and n. W is `e` played with `flip_h`. The JSON `mirror` map is `{"w": "e"}`, the same convention as v4 and v5.
- **Scaling.** Use nearest-neighbour filtering and integer scaling only.

## Popples (cell 64 x 64, anchor 32, 60)

Idle size is the median bounding box in px at 960x540. For scale: the v4 Foxkit was 25 px tall next to a 58 px hero, and the v6 Foxkit is 36 px next to the 88 px hero, which keeps the same ratio of about 41%. Foxkit and Kindlit sit at knee to thigh height, well below the hero's hip (about 46 px). The frogs and chicks are at shin height.

| Sheet | What it is | Idle S (w x h) | Idle E | Rows (6 frames each) |
|---|---|---|---|---|
| `foxkit` | Foxkit, the v3 / v4 fox kit with a flame-tip tail | 31 x 36 | 46 x 33 | idle 6@6, trot 6@10, attack (pounce) 6@12 once |
| `p01-froggle` | #1 Froggle, baby: mint tree frog with a lavender cloud puff | 23 x 22 | 27 x 19 | idle, hop 6@10, attack (Cloud Bop) |
| `p02-ripplet` | #2 Ripplet, otter pup with a floating droplet | 22 x 24 | 34 x 19 | idle, lope 6@10, attack (whirl tail slap) |
| `p03-dipdot` | #3 Dipdot, kingfisher chick with a water bead at its beak | 20 x 22 | 29 x 20 | idle, hop 6@10, attack (beak jab) |
| `p04-koiloo` | #4 Koiloo, kohaku koi fry with moonlit fins, in a ripple ring | 25 x 24 | 34 x 19 | idle, swim 6@8, attack (moon veil) |
| `p05-gillbub` | #5 Gillbub, giant salamander larva with back pebbles | 23 x 20 | 36 x 14 | idle, crawl 6@8, attack (stone roll) |
| `p06-kindlit` | #6 Kindlit, popples-25 red fox kit with an ember tail tip | 32 x 36 | 41 x 34 | idle, trot 6@10, attack (ember flick) |

Every Popple sheet has 9 rows and 6 columns: `idle_s, idle_e, idle_n, <move>_s, <move>_e, <move>_n, attack_s, attack_e, attack_n`. The attack JSON has `events.hit_frame = 3`.

## Mounts

| Sheet | Cell | Anchor | Rows (6 frames each) |
|---|---|---|---|
| `akarima` (#27, ride) | 176 x 128 | 88, 123 | idle 6@6, trot 6@10 |
| `akarima-ride-boy`, `akarima-ride-girl` | 176 x 128 | 88, 123 | idle, trot (rider composited) |
| `whalesy` (#26, swim) | 192 x 136 | 96, 131 (waterline) | idle 6@6, swim 6@8, surface 6@8 (dive, resurface, cloud spout) |
| `whalesy-ride-boy`, `whalesy-ride-girl` | 192 x 136 | 96, 131 | idle, swim |
| `kazetsuru` (#11 adult, fly) | 224 x 192 | 112, 187 | idle 6@6, walk 6@10, takeoff 6@10 once, fly 6@8 (drawn at `fly_altitude` 96 px) |
| `kazetsuru-ride-boy`, `kazetsuru-ride-girl` | 224 x 192 | 112, 187 | walk, fly. For mounted idle, hold walk frame 0. |

Mount sizes at idle: Akarima is 57 x 100 (S) and 125 x 86 (E). Whalesy is 110 x 81 (S) and 136 x 61 (E, above the water). Kazetsuru is 111 x 124 (S) and 163 x 104 (E), with about 210 px wingspan in flight.

- **Rider anchor.** Mount JSONs (and ridden JSONs) carry `rider_anchor[anim_dir] = [[dx, dy], ...]`, one per frame. It is the offset from the feet anchor to the saddle top. Use it for the mount and dismount hop tween and for seat effects, or later to pin a separate seated-rider overlay.
  - The values are estimated from a per-direction saddle point plus each frame's measured bob, so check them in game.
- **Swapping sheets.** The mount-only and ridden sheets of a mount share the same cell and anchor, so mounting is a `SpriteFrames` swap.

## Other files

- `contact-sheet-v6.png`: every new sheet at 1x and 2x on one ground line beside the v5 boy and girl, with height ticks every 16 native px.
- `*-preview-3x.png`: the whole sheet at 3x, with row labels and the baseline marked.
- `gif/<sheet>-<anim>.gif`: each animation at 3x, with s, e and n side by side. The walk previews are `*-trot`, `*-hop`, `*-lope`, `*-swim`, `*-crawl` and `*-walk`, plus `*-ride-*-trot/swim/walk/fly`.
- `slice-log-*.txt`: the slicer report. It lists rows and frames found, the scale per raw image, and any clipping (none in the final build).
- `raw/`: the original Higgsfield generations, 2688 x 1520 with transparent backgrounds. The `card-*.png` files are the mount concept cards (also copied to `farm/mounts/`).
- `tools/`: the build scripts.
  - `snap6.py` is the pipeline. It needs `snap5.py` beside it.
  - `contact6.py` builds the contact sheet.
  - `prompts6.py` and `cards6.py` hold the exact Popple and card prompts.
  - `mounts6.py` holds the mount prompt templates. The sent prompts are lightly hand-edited versions of these.

Rebuild:

```
python3 tools/snap6.py raw .                        # all sheets, previews, GIFs, logs
python3 tools/contact6.py . ../v5 contact-sheet-v6.png
```

## How the scale was set

1. One scale per raw image. The idle image sets the target: idle S height, or idle E width for the flat Koiloo, Gillbub and Whalesy.
2. Attack, surface and takeoff images match their rest frames to idle in each of the three directions, and take the median.
3. Kazetsuru's flight image matches the flight width of the ridden sheets.
4. Ridden sheets match the mount's width in the same direction, so the mount keeps one size whether it is ridden or not. The rider's size comes from the generator's own mount-to-rider ratio, which is close to the v5 heroes (see the contact sheet).

## Status

**Production-ready (my call after checking previews):**
- All seven Popple idle, move and attack rows. They are on model to v4 and popples-25, with steady scale and clean baselines.
- Akarima: mount-only, boy and girl.
- Whalesy idle, swim and surface.
- Kazetsuru: idle, walk, takeoff and fly.

**Usable but rough:**
- **Froggle's expression.** It has an open smiling mouth. This matches Jerome's canon art, but it is more cartoon than the other Popples.
- **Dipdot attack.** The tiny water spray drops out at 1x, because the cleanup pass removes detached specks. The beak jab still reads.
- **Ridden rider scale.** The generator's mount-to-rider ratio varied between sheets, so a seated rider can be up to about 10% off the standing v5 hero. Whalesy with the girl reads a little small, and Kazetsuru with the girl a little large (see the contact sheet). It reads fine in motion, but a later pass could rescale the rider layer separately.
- **No surface row for the ridden Whalesy sheets.** Play `surface` only when the whale is not ridden, or accept a cut.
- **Kazetsuru takeoff into fly.** The last takeoff frame and the fly altitude can differ by a few px. Ease the node over 2-3 frames.
- **Rider anchors** are estimates (see above).
