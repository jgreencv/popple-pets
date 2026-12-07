# v0.6 live combat: the world reacting (worker B)

Plan: `farm/combat-live/ANALYSIS.md` section 3.2. All numbers live in `data/combat_feel.json`.

## Camera (scripts/world/combat_camera.gd, `CombatCam`, group `combat_cam`)
- Wide top-down camera: explore zoom 0.75 (640x360 world px in landscape), combat zoom 0.6 (800x450).
  Eases out over 0.6 s when an enemy is within 160 px, back over 1.2 s, 2.5 s after the last enemy / hit.
- Locked to the hero (built-in smoothing off), with an eased 24 px look-ahead in the move direction and a pull of
  up to 48 px toward the centroid of the enemies within 160 px.
- Per-area tuning: `camera.default` < `camera.areas.<area_id>` < world root meta `combat_camera` (Dictionary).
  The area id is the world root meta `area_id` (default `suiren`).
- Never shows outside the map: the zoom is clamped so the view fits the map (landscape 480x270 and portrait
  270xN), and the camera limits are shifted by `cam.offset` (Camera2D clamps before adding the offset, so the old
  -16 px offset showed 16 px past the top edge). world.gd keeps owning `cam.offset` (shake, portrait lift); the
  lift is rescaled by 1/zoom so the hero stays at the same screen spot.
- API for the hero lane: `kick(dir, px)`, `punch(zoom_delta, time)`, `set_mount_zoom(z)` (multiplies, eased),
  `notify_combat()`, `set_area(id)`. Listens to `hero.landed_hit` when it exists and to `Events.player_hurt`.
  Without the hero lane, hero.gd's glide zoom tween is stopped and read as the same x0.9 multiplier.
- `override_zoom` (tests, comparison strip).
- Damage numbers (fx.gd) and the wild / Hollow HP bars scale by 1/zoom, so they keep their screen size.

## Telegraphs (scripts/actors/telegraph.gd)
- Ground decals: circle, fan, line. Fill grows to the commit, flash on commit, then fade. `_draw` only, no lights.
  Placed under the y-sorted Actors. `contains(p)` uses the same math as the hit tests: outside the shape you are
  never hit. Group `telegraphs` (followers hop out).
- Wild lunge: 0.35 s wind-up (crouch squash, tremble, line decal) > commit flash > 0.18 s dash > 0.5 s recovery.
  The dash only hurts if the hero is in contact AND inside the line. Pack tokens unchanged. A hit interrupts it.

## Hit reactions (CombatFeel.reaction / CombatFeel.React)
- Read from the hero's `hit_ctx` (step, heavy, launch, knock px, stagger s, dir) when present; otherwise today's
  knockback (slash ~20 px), light stagger 0.18 s, and x1.5+ hits count as heavy.
- Per-entity freeze 2 frames (4 on heavy), stagger (AI idle, tilted away from the hit and squashed, since the
  Popple sheets have no hurt row), launch on a heavy launch step (sprite hops on an arc, the shadow stays).

## Hollow grunt (scripts/actors/hollow_grunt.gd)
- First human field enemy for the Hollow run-ins. Group `enemies` + `hollows` (not `wilds`: no Light Contract).
  Same `receive_attack(...)` signature; `push`, `root`, `slow`, `mark` too.
- Cleave: fan 38 px / 110 deg, 0.45 s wind-up (first slash frame held, leaning back, eye glint). Bind Shot:
  line 150 px, 0.7 s wind-up, then a slow violet bolt (110 px/s) along the line (the decal stays while it flies).
- Poise: staggers on every 2nd hit or any heavy hit (pips under the HP bar); other hits only flinch.
- Defeat: poof, KO XP (trainer rate), `Events.enemy_defeated(&"hollow_grunt", pos)`.
- Stand-in look: the v5 hero sheets recoloured dark violet; `grunt.sheets` in the data so design can swap.
  The cozy 1 HP floor in hero.hurt is untouched.

## Encounters (scripts/world/encounter.gd)
- `Encounter.spawn(world, "hollow_patrol", pos) -> Array` (2 grunts); also `test_pack` (3 wilds sharing pack
  tokens) and `arena_mix` (1 grunt + 2 wilds). `pos = Vector2.INF` uses the nearest CombatSpace.
- CombatSpace: a Marker2D in group `combat_space` (meta `radius`, `encounter`); fallback per area in
  `combat_space.default` (Suiren: 1180,700 r120). `Encounter.spawn_at_space(world, near)`.
- Dev key F9 (debug builds): a Hollow patrol in front of the hero.

## Party (scripts/actors/companion.gd)
- While an enemy is within 140 px of the hero each follower auto-attacks the hero's last target (else the nearest
  enemy) every 2.5 s x (1.4 at bond 0 .. 0.8 at bond 100); first attacks after 0.5 s + 0.45 s per follower.
- A heavy / launch hit by the hero calls the nearest free follower for a follow-up (1.5 s cooldown).
- Followers hop out of an enemy telegraph they stand in. The L command is unchanged (refuse rule).

## Shared-file edits
- world.gd: one block after `_cam = cam` (`CombatCam.attach`, `Encounter` node for the dev key).
- fx.gd: `inv_zoom()` and the damage number scale only.

## Tests
- tests/core/test_live_combat_world.gd (zoom clamp both orientations, override merge, engage ramp and calm-down,
  look-ahead, pull, telegraph phases and shapes, escape, poise, reactions, freeze frames, assist by bond, data).
- tests/shots/lc_world.gd (scenario `lc_world`): explore, pack fight framing, lunge wind-up, auto-assist, ease
  back, Hollow cleave / bind wind-ups, poise, launch, defeat + XP, map edges at zoom 0.5, and (landscape) the
  zoom comparison strip at `farm/combat-live/zoom-strip.png`.

## Open
- Pixel crispness: canvas_items stretch with nearest filtering; at a 1920x1080 window 0.75 maps 1 world px to
  3 screen px (crisp), at 960x540 to 1.5 px (slightly uneven pixel widths). 0.5 is crisp everywhere.
- Wild Popple sheets are small at 0.6; a hurt row and bigger field scale are design questions.
- Bind Shot only deals damage (the hero has no slow / bind status yet).

## Follow-up on test f644cea (rebase)
- CombatCam ignores calm (downed), defeated and hidden enemies when deciding a fight is on, so a calm Popple waiting for its Light Contract (the Froggle tutorial) no longer pulls the camera out to combat zoom.
- lc_world waits for the camera to settle (engage < 0.02, up to 8 s) instead of fixed sleeps. The portrait "explore zoom 0.67" failure was the camera still easing back from an enemy that stood near the spawn at load (story actors near the docks), not a portrait zoom bug: 0.67 = halfway between explore 0.75 and combat 0.6.
- Combat light goes through the Lighting autoload: `Lighting.hit_flash` on every landed chain hit (stronger on later steps and heavy hits), `Lighting.flash` (cyan) on a perfect dodge, `Lighting.spell_light(shot, &"shadow")` on the Hollow Bind Shot plus a `hit_flash` when it pops. All calls are skipped when the autoload is absent.

## Combat camera decision (Jerome, Dec 6: "Wider, pulls back for big fights")
- data/combat_feel.json camera.default: combat_zoom 0.45 (was 0.6), big_fight_zoom 0.35, big_fight_count 6, big_fight_radius 200, phone_min_combat_zoom 0.45, min_zoom 0.3. Explore stays 0.75; stretch scale stays 2.
- CombatCam: a second eased weight `big` (same ease out/back as engage) pulls the fight zoom toward big_fight_zoom when 6+ threats are within big_fight_radius or any boss is (group "boss", meta boss, or is_boss). It lets go once the fight is over or drops below count - 2. On touch devices (Game.wants_touch()) neither fight zoom goes under 0.45.
- CombatFeel.zoom_for(e, p, big, phone), is_big_fight, is_boss + pure tests.
- tests/core/test_core.gd (env arena check, marked block): checks arenas against the real view (480 x 270) at the widest fight zoom (0.35 = 43 x 24 cells); fight_field_min still requires 50 x 28 / 56 x 30.
- Shots: lc_world checks 0.45 for a 3-pack, 0.35 for 6 enemies (0.45 on the phone); lc_arena compares zooms in the arenas (ARENA_AREAS, ARENA_ZOOMS).
