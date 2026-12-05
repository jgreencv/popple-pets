# v0.6 live combat, hero feel (Worker A)

## Plug-in API (shared hooks; Worker B plugs in here)

Both hooks are one marked block (`# v0.6 live-combat` ... `# end v0.6 live-combat`). Files are loaded only if they
exist (`ResourceLoader.exists`), so a missing file is simply skipped.

**Core tests** (`tests/core/test_core.gd` loads `tests/core/test_live_combat_hero.gd` and
`tests/core/test_live_combat_world.gd`):

```gdscript
extends RefCounted
func run(t) -> void:          # t = the test_core SceneTree instance
	t.check(cond, "message")  # its existing helper: prints ok / FAIL and counts failures
```

Runs after the v0.5 tests, before `failures:` is printed. Keep it synchronous (no await).

**Shots** (`tests/shots/shots.gd`, scenarios `lc_hero`, `lc_world`, `lc_mobile`):

```gdscript
extends RefCounted
func run(s) -> void:          # async; s = the shots SceneTree instance
	var g: Node = s.game()               # the Game autoload
	await s.goto(g.WORLD_SCENE)          # change scene, waits 0.6 s
	await s.press(&"attack", 0.06)       # hold an input action
	await s.key(KEY_SPACE)               # a key press
	await s.click(Vector2(480, 270))     # a mouse click in window px
	await s.wait(0.3)
	await s.shot("lc-world-name")        # PNG into the output folder
	# also: s.hero_node(), s._hide_wilds(), s.current_scene, s.to_screen(node, p), s.process_frame,
	#       s.lc_mobile (true in lc_mobile), s.touch_layer().call("button_pos", "attack"), s.tap(p_ui, hold)
```

- `lc_hero` runs `tests/shots/lc_hero.gd`; `lc_world` runs `tests/shots/lc_world.gd`.
- `lc_mobile` forces touch (like the `mobile_*` scenarios: `Layout.force_touch`, `set_touch(true)`), sets
  `s.lc_mobile = true`, then runs `lc_hero.gd` and `lc_world.gd` (if it exists). Run it at `--resolution 540x960`.
  Name mobile screenshots with an `lc-mobile-` prefix.

## Hero contract for the world side (unchanged from ANALYSIS.md 3.3)

- `Hero.landed_hit(target: Node2D, info: Dictionary)` fires after every hero hit (`hit_area`).
- `Hero.hit_ctx` is set just before each `receive_attack` call from `hit_area` and cleared right after:
  `{step: int (1-3 chain step, 0 = skill/dash), heavy: bool, launch: bool, knock: float px, stagger: float s, dir: Vector2}`.
  Direct `receive_attack` calls in other skill kinds (wave, bind, target strike) leave it empty: treat `{}` as a
  plain hit.
- Camera: the hero calls `get_tree().get_first_node_in_group("combat_cam")` and, when present,
  `kick(dir: Vector2, px: float)` on hits, `punch(zoom_delta: float, time: float)` on heavy hits / perfect dodge
  (positive delta = zoom in a little: 0.04 heavy, 0.05 perfect dodge), and `set_mount_zoom(z)` from `_set_cam_zoom`
  (gliding 0.9, back to 1.0). Without that node it falls back to `Events.shake` and today's zoom tween.
- Perfect dodge: an enemy that calls `player.hurt()` during the first 0.14 s of a roll gets a perfect dodge.
  `is_invulnerable()` now returns false in that window on purpose, so attackers that check it still call `hurt()`.

## What changed

- **Data-driven chain** (`data/action_kits.json`, `scripts/core/action_kit.gd`). Per step: anim, speed, lunge
  px / time / delay, hit frames, hit ellipse, power, knock px, stagger, launch, hit-stop kind, camera kick, and
  chain / dodge / move / skill cancel times. `sword_master_sword`: 8 / 10 / 16 px lunges, x1.0 / 1.1 / 1.5,
  step 3 launches with a heavy stop and a 3 px kick; chain from 0.21 s, dodge from 0.06 s, skills from the hit
  frame, walking from 0.28 s; mashed J-J-J = 0.75 s (was 1.14 s). Every other slash class uses `default_slash`
  (today's timings + a 6 px lunge, 0.4 s buffer so it never drops a press the old boolean kept). Orb classes have
  no kit and keep the old attack code path untouched.
- **Input buffer**: presses expire after 0.2 s (SM) instead of the old never-expiring `_queued_attack`; a press
  in a cancel window acts at once; the aim is re-read between steps.
- **Soft aim assist**: the lunge turns up to 25 deg (40 on touch) toward the nearest `enemies` member within
  48 px inside a 70 deg cone, and stops 11 px short of it.
- **Dodge**: 46 px (was 34), cancels any chain step from 0.06 s, denser afterimages, landing squash, a buffered
  attack comes out of the roll once it has travelled (Dash Strike still triggers from `_pending`).
  A dodge pressed while flinching comes out when the flinch ends.
- **Perfect dodge**: hit during the first 0.14 s of a roll: no damage, 0.25 s slow-mo at x0.3, a cyan burst,
  "Perfect Dodge!" on the HUD combo line, and the next swing within 1.5 s is a guaranteed heavy hit (x1.6,
  heavy stop, kick). Prints `[popple] perfect dodge`.
- **Hit feel**: per-step hit-stop kind, camera kick, directional hit streaks (`scripts/actors/hit_fx.gd`).
  Being hit: a 0.06 s stop and a shake. Hit-stop and slow-mo share `HitFX.time_scale` (real-time restore, newest
  request wins, no stuck slow-down when a scene changes mid-stop).
- **Code-driven motion** (`scripts/actors/hero_anim.gd`): anticipation squash, stretch along the lunge, settle on
  recovery, run-start lean, run-stop skid dust, landing squash after a roll, 1 px sub-frame slide on swing rows.
  It multiplies the sprite scale (pixel_scale stays the base) and is idle while mounted or hopping.
- **Sword ribbon** (`scripts/actors/sword_trail.gd`): cyan-white additive ribbon on chain swings, Drawing Cut,
  Iron Lunge and Dash Strike; north-facing swings draw just behind the hero.
- **Sword Master skills** (feel only, skill data untouched; `skills` block of the kit): Drawing Cut steps in 9 px,
  heavy stop, kick; Iron Lunge has a ribbon and its recovery tail is a cancel window (attack, dodge, skill, walk);
  Javelin Toss winds up with a squash and kicks the camera on release. Any skill (Q/E/F) cancels a chain step from
  its hit frame.
- Charged Strike lands as a heavy hit (it used to be clipped to a light stop).

## Tests

- `tests/core/test_live_combat_hero.gd`: chain step selection and wrap, cancel predicates, buffer expiry, lunge
  integral = table value, aim-assist clamp and target pick, stop-short, kit fallback for an unknown class, orb
  classes get no kit, mashed chain length.
- `tests/shots/lc_hero.gd` (`lc_hero`, and the hero half of `lc_mobile`): J-J-J east / north / south with a shot
  mid-lunge per step and the per-step travel, a buffered single press, dodge cancel, walking out of step 3, Q/E/F
  cancels after the hit frame, perfect dodge vs a wild lunge (and none on a plain roll or a late hit), the heavy
  reward hit, a full chain on a sturdy wild with `landed_hit` info.

## Open

- Enemy reactions to `hit_ctx` (stagger, launch hop, knock px) are Worker B's; today's wild still uses its own
  140 px/s knockback.
- No new sprite rows: lunge / thrust / javelin throw are still the slash / cast rows with code motion on top.
