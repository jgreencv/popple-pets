class_name CombatFeel
extends RefCounted
## v0.6 live combat, the world reacting: data/combat_feel.json loader plus the pure rules the camera, telegraphs,
## enemies and party use (zoom clamp, override merge, engage ramp, telegraph phases and shapes, poise, assist
## cooldown, hit reactions). Everything here is testable headless (tests/core/test_live_combat_world.gd).

const PATH := "res://data/combat_feel.json"

static var _data: Dictionary = {}
## The enemy the hero hit last (followers aim their auto-attacks at it).
static var last_hero_target: Node2D
## Tests only: a hit context used in place of the hero's (the shots fake a heavy launch step without the hero lane).
static var ctx_override: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {}
	return _data


static func section(name: String) -> Dictionary:
	var s: Variant = data().get(name, {})
	return s if s is Dictionary else {}


static func sub(sec: String, key: String) -> Dictionary:
	var s: Variant = section(sec).get(key, {})
	return s if s is Dictionary else {}


static func num(d: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = d.get(key, fallback)
	return float(v) if (v is float or v is int) else fallback


# ---------- camera ----------

## Shallow merge: keys of `over` replace keys of `base` (a null value in `over` is ignored).
static func merge(base: Dictionary, over: Dictionary) -> Dictionary:
	var out := base.duplicate()
	for k in over:
		if over[k] != null:
			out[k] = over[k]
	return out


## Camera numbers for an area: camera.default < camera.areas.<area_id> < `meta` (the world root's override).
static func camera_params(area_id: String, meta: Dictionary = {}, src: Dictionary = {}) -> Dictionary:
	var cam: Dictionary = src if not src.is_empty() else section("camera")
	var d: Variant = cam.get("default", {})
	var areas: Variant = cam.get("areas", {})
	var a: Variant = (areas as Dictionary).get(area_id, {}) if areas is Dictionary else {}
	return merge(merge(d if d is Dictionary else {}, a if a is Dictionary else {}), meta)


## The smallest zoom whose view (`view` = visible size in world px at zoom 1) still fits inside `map`.
static func min_fit_zoom(view: Vector2, map: Vector2) -> float:
	if map.x <= 0.0 or map.y <= 0.0:
		return 0.0
	return maxf(view.x / map.x, view.y / map.y)


## Clamp a wanted zoom so the view never exceeds the camera limits, and stays within [min_zoom, max_zoom].
static func clamp_zoom(z: float, view: Vector2, map: Vector2, min_zoom: float = 0.4, max_zoom: float = 1.25) -> float:
	return maxf(clampf(z, min_zoom, max_zoom), min_fit_zoom(view, map))


## Engage factor 0..1: rises over ease_out seconds while engaged, falls over ease_back when calm.
static func engage_step(e: float, engaged: bool, p: Dictionary, delta: float) -> float:
	if engaged:
		return minf(1.0, e + delta / maxf(0.01, num(p, "ease_out", 0.6)))
	return maxf(0.0, e - delta / maxf(0.01, num(p, "ease_back", 1.2)))


## Still in a fight: an enemy was near or a hit landed less than calm_down seconds ago.
static func engaged(since_last: float, p: Dictionary) -> bool:
	return since_last < num(p, "calm_down", 2.5)


## The zoom for an engage factor (smoothstep between explore and combat).
## `big` 0..1 eases the fight zoom toward big_fight_zoom (6+ enemies or a boss); `phone` keeps both fight zooms at or
## above phone_min_combat_zoom so a phone screen still reads the hero and the Popples.
static func zoom_for(e: float, p: Dictionary, big: float = 0.0, phone: bool = false) -> float:
	var k := smoothstep(0.0, 1.0, clampf(e, 0.0, 1.0))
	var combat := num(p, "combat_zoom", 0.45)
	var big_z := num(p, "big_fight_zoom", combat)
	if phone:
		var floor_z := num(p, "phone_min_combat_zoom", 0.0)
		combat = maxf(combat, floor_z)
		big_z = maxf(big_z, floor_z)
	var fight := lerpf(combat, big_z, smoothstep(0.0, 1.0, clampf(big, 0.0, 1.0)))
	return lerpf(num(p, "explore_zoom", 0.75), fight, k)


## A big fight: big_fight_count or more threats near the hero, or any boss among them.
static func is_big_fight(threats_near: int, boss_near: bool, p: Dictionary) -> bool:
	return boss_near or threats_near >= int(num(p, "big_fight_count", 6))


## Boss tag on an enemy node: group "boss", meta "boss", or a true `is_boss` property.
static func is_boss(e: Object) -> bool:
	if e == null:
		return false
	if e is Node and (e as Node).is_in_group(&"boss"):
		return true
	return e.get_meta(&"boss", false) == true or e.get("is_boss") == true


## Look-ahead offset for a move velocity (idle keeps a smaller lead toward `facing`).
static func look_ahead(vel: Vector2, facing: Vector2, p: Dictionary) -> Vector2:
	var la := num(p, "look_ahead", 24.0)
	if vel.length() > 20.0:
		return vel.normalized() * la
	return facing.normalized() * la * num(p, "look_ahead_idle", 0.5) if facing != Vector2.ZERO else Vector2.ZERO


## Pull toward the centroid of the enemies within pull_radius of `hero`, at most pull_max px.
static func pull_toward(hero: Vector2, enemies: Array, p: Dictionary) -> Vector2:
	var r := num(p, "pull_radius", 160.0)
	var sum := Vector2.ZERO
	var n := 0
	for e in enemies:
		var v: Vector2 = e
		if v.distance_to(hero) <= r:
			sum += v
			n += 1
	if n == 0:
		return Vector2.ZERO
	var d := sum / n - hero
	return d.limit_length(num(p, "pull_max", 48.0))


# ---------- telegraphs ----------

## Attack phase at time t since the wind-up started: windup > active > recovery > done.
static func phase(t: float, windup: float, active: float, recovery: float) -> String:
	if t < windup:
		return "windup"
	if t < windup + active:
		return "active"
	if t < windup + active + recovery:
		return "recovery"
	return "done"


## 0..1 fill of a telegraph during its wind-up (1 at the commit).
static func fill(t: float, windup: float) -> float:
	return clampf(t / maxf(0.001, windup), 0.0, 1.0)


static func in_circle(origin: Vector2, radius: float, p: Vector2) -> bool:
	return p.distance_to(origin) <= radius


static func in_fan(origin: Vector2, dir: Vector2, radius: float, angle_deg: float, p: Vector2) -> bool:
	var v := p - origin
	if v.length() > radius:
		return false
	if v.length() < 2.0:
		return true
	return absf(rad_to_deg(dir.angle_to(v))) <= angle_deg * 0.5


## A line (capsule-free rectangle) from origin along dir, `length` long and `width` wide.
static func in_line(origin: Vector2, dir: Vector2, length: float, width: float, p: Vector2) -> bool:
	var d := dir.normalized()
	var v := p - origin
	var along := v.dot(d)
	var side := absf(v.dot(d.orthogonal()))
	return along >= 0.0 and along <= length and side <= width * 0.5


static func in_shape(shape: String, origin: Vector2, dir: Vector2, dims: Dictionary, p: Vector2) -> bool:
	match shape:
		"circle":
			return in_circle(origin, num(dims, "radius", 20.0), p)
		"fan":
			return in_fan(origin, dir, num(dims, "radius", 30.0), num(dims, "angle", 90.0), p)
		"line":
			return in_line(origin, dir, num(dims, "length", 40.0), num(dims, "width", 12.0), p)
	return false


## The smallest push that moves `p` out of the shape (plus `pad` px). Zero when already outside.
static func escape(shape: String, origin: Vector2, dir: Vector2, dims: Dictionary, p: Vector2, pad: float = 5.0) -> Vector2:
	if not in_shape(shape, origin, dir, dims, p):
		return Vector2.ZERO
	var v := p - origin
	match shape:
		"line":
			var d := dir.normalized()
			var n := d.orthogonal()
			var s := v.dot(n)
			var sgn := 1.0 if s >= 0.0 else -1.0
			return n * sgn * (num(dims, "width", 12.0) * 0.5 - absf(s) + pad)
		"fan":
			var out := v.normalized() if v.length() > 0.5 else dir.normalized()
			return out * (num(dims, "radius", 30.0) - v.length() + pad)
		_:
			var o := v.normalized() if v.length() > 0.5 else Vector2.RIGHT
			return o * (num(dims, "radius", 20.0) - v.length() + pad)


# ---------- enemies ----------

## Poise: does this hit stagger? Every `poise_hits`-th hit (hits counted including this one) or any heavy hit.
static func poise_breaks(hits: int, heavy: bool, poise_hits: int) -> bool:
	return heavy or (poise_hits > 0 and hits > 0 and hits % poise_hits == 0)


## Reaction numbers for a hit. `ctx` is the hero's hit_ctx (may be empty); `kind` the hit kind; `mult` its multiplier.
## Returns {knock px, stagger s, launch, heavy, freeze frames}.
static func reaction(ctx: Dictionary, kind: String, mult: float, r: Dictionary = {}) -> Dictionary:
	var rr: Dictionary = r if not r.is_empty() else section("reactions")
	var heavy := bool(ctx.get("heavy", mult >= num(rr, "heavy_mult", 1.5)))
	var launch := bool(ctx.get("launch", false))
	var knock := num(ctx, "knock", num(rr, "knock_slash", 20.0) if kind == "slash" else num(rr, "knock_other", 8.0))
	var stagger := num(ctx, "stagger", num(rr, "stagger_heavy", 0.55) if heavy or launch else num(rr, "stagger_light", 0.18))
	var freeze := int(num(rr, "freeze_heavy", 4)) if heavy or launch else int(num(rr, "freeze_light", 2))
	return {"knock": knock, "stagger": stagger, "launch": launch, "heavy": heavy or launch, "freeze": clampi(freeze, 2, 4)}


## Initial knockback speed (px/s) that travels `px` under constant deceleration `decel`.
static func knock_speed(px: float, decel: float) -> float:
	return sqrt(maxf(0.0, 2.0 * decel * px))


## Launch arc height at time t of a launch lasting `dur`.
static func launch_height(t: float, dur: float, h: float) -> float:
	if t <= 0.0 or t >= dur:
		return 0.0
	return sin(t / dur * PI) * h


# ---------- party ----------

## Seconds between a follower's auto-attacks for a bond (0..100).
static func assist_interval(bond: float, a: Dictionary = {}) -> float:
	var aa: Dictionary = a if not a.is_empty() else section("assist")
	var k := lerpf(num(aa, "slow_at_zero", 1.4), num(aa, "fast_at_max", 0.8), clampf(bond / 100.0, 0.0, 1.0))
	return num(aa, "interval", 2.5) * k


# ---------- runtime glue (not pure: used by enemies on a hit) ----------

## The hero's hit context for the hit being dealt now ({} for Popple hits or when the hero lane has none).
static func hero_ctx(tree: SceneTree, src_popple: Variant) -> Dictionary:
	if src_popple != null or tree == null:
		return {}
	if not ctx_override.is_empty():
		return ctx_override
	var h := tree.get_first_node_in_group(&"player")
	if h == null:
		return {}
	var c: Variant = h.get("hit_ctx")
	return c if c is Dictionary else {}


## After an enemy took a hit: keep the camera in combat framing, remember the hero's target for the party, and on a
## heavy or launch hit by the hero call the nearest free follower for a follow-up.
static func after_hit(enemy: Node2D, info: Dictionary, src_popple: Variant) -> void:
	var tree := enemy.get_tree()
	if tree == null:
		return
	tree.call_group(&"combat_cam", &"notify_combat")
	if src_popple == null:
		last_hero_target = enemy
		if info.get("heavy", false) or info.get("launch", false):
			follow_up(tree, enemy)


## The nearest free follower (group "party", can_follow_up()) answers with a follow-up on `enemy`.
static func follow_up(tree: SceneTree, enemy: Node2D) -> Node:
	var best: Node2D = null
	var bd := 1e9
	for n in tree.get_nodes_in_group(&"party"):
		var c := n as Node2D
		if c == null or not c.has_method(&"can_follow_up") or not c.call(&"can_follow_up"):
			continue
		var d := c.global_position.distance_to(enemy.global_position)
		if d < bd:
			bd = d
			best = c
	if best:
		best.call(&"follow_up_on", enemy)
	return best


# ---------- reaction state (shared by WildPopple and HollowGrunt) ----------

## Per-entity reaction state: freeze frames (hit-stop for this entity only), stagger time (AI paused, tilted and
## squashed pose), launch hop (sprite rises on an arc, the shadow stays). `update` returns true while the
## entity should not think.
class React:
	extends RefCounted
	var freeze := 0
	var stagger_t := 0.0
	var launch_t := -1.0
	var launch_dur := 0.5
	var launch_h := 16.0
	var tilt := 0.0
	var tilt_amt := 0.28

	func hit(info: Dictionary, from_x_sign: float, stagger: bool) -> void:
		freeze = int(info.get("freeze", 2))
		if stagger:
			stagger_t = maxf(stagger_t, float(info.get("stagger", 0.18)))
			tilt = -from_x_sign * tilt_amt * (1.4 if info.get("heavy", false) else 1.0)
		if info.get("launch", false):
			launch_t = 0.0
			stagger_t = maxf(stagger_t, launch_dur)

	func clear() -> void:
		freeze = 0
		stagger_t = 0.0
		launch_t = -1.0
		tilt = 0.0

	func busy() -> bool:
		return freeze > 0 or stagger_t > 0.0 or launch_t >= 0.0

	## Advances one physics step. Returns true while the AI must stay idle (frozen, staggered or airborne).
	func update(delta: float, sprite: Node2D, rest_scale: Vector2 = Vector2.ONE) -> bool:
		if freeze > 0:
			freeze -= 1
			if sprite is AnimatedSprite2D:
				(sprite as AnimatedSprite2D).speed_scale = 0.0
			return true
		if sprite is AnimatedSprite2D:
			(sprite as AnimatedSprite2D).speed_scale = 1.0
		var air := 0.0
		if launch_t >= 0.0:
			launch_t += delta
			air = CombatFeel.launch_height(launch_t, launch_dur, launch_h)
			if launch_t >= launch_dur:
				launch_t = -1.0
				air = 0.0
		stagger_t = maxf(0.0, stagger_t - delta)
		var k := clampf(stagger_t / 0.2, 0.0, 1.0)
		if sprite:
			sprite.position.y = -roundf(air)
			sprite.rotation = tilt * k
			sprite.scale = rest_scale * Vector2(1.0 + 0.1 * k, 1.0 - 0.12 * k)
		if stagger_t <= 0.0:
			tilt = 0.0
		return stagger_t > 0.0 or launch_t >= 0.0
