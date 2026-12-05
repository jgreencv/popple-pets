class_name ActionKit
extends RefCounted
## v0.6 live combat: the data-driven basic-attack chain for field combat (data/action_kits.json). Pure logic, no
## nodes: chain step selection, cancel windows, the expiring input buffer, the lunge curve and the soft aim-assist
## maths. The hero (scripts/actors/hero.gd) asks this for every number; tests/core/test_live_combat_hero.gd checks it.

const PATH := "res://data/action_kits.json"
const DEFAULT_KIT := "default_slash"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f:
			var v: Variant = JSON.parse_string(f.get_as_text())
			if v is Dictionary:
				_data = v
	return _data


## The kit for a class: its own key, else default_slash for slash classes. Orb classes get {} (they keep the
## old attack untouched).
static func kit_for(class_id: String, attack_style: String) -> Dictionary:
	if attack_style != "slash":
		return {}
	var d := data()
	if d.has(class_id) and d[class_id] is Dictionary:
		return d[class_id]
	return d.get(DEFAULT_KIT, {})


static func step_count(kit: Dictionary) -> int:
	return (kit.get("steps", []) as Array).size()


static func step(kit: Dictionary, i: int) -> Dictionary:
	var s: Array = kit.get("steps", [])
	if s.is_empty():
		return {}
	return s[clampi(i, 0, s.size() - 1)]


## The next chain step: cur + 1 (wrapping) while the chain is alive, else the first step.
static func next_step(kit: Dictionary, cur: int, chain_alive: bool) -> int:
	var n := step_count(kit)
	if n <= 0 or not chain_alive or cur < 0:
		return 0
	return (cur + 1) % n


static func num(kit: Dictionary, key: String, fallback: float) -> float:
	return float(kit.get(key, fallback))


static func sub(kit: Dictionary, section: String, key: String, fallback: float) -> float:
	return float((kit.get(section, {}) as Dictionary).get(key, fallback))


## Concrete timings for one step on a sheet animation with `frames` frames at `fps` and a sheet hit frame
## `sheet_hit`: {length, hit_from, hit_to, hit_t, chain_t, dodge_t, move_t, skill_t} (seconds at time scale 1).
static func timings(st: Dictionary, fps: float, frames: int, sheet_hit: int) -> Dictionary:
	var sp := maxf(0.05, float(st.get("speed", 1.0)))
	var rate := maxf(1.0, fps) * sp
	var length := frames / rate
	var hf: Array = st.get("hit_frames", [sheet_hit, sheet_hit + 1])
	var hit_from := int(hf[0])
	var hit_to := int(hf[-1])
	var hit_t := hit_from / rate
	var out := {"length": length, "rate": rate, "hit_from": hit_from, "hit_to": hit_to, "hit_t": hit_t}
	for k in ["chain", "dodge", "move", "skill"]:
		var v: Variant = st.get(k + "_from", -1)
		var t := length
		if v is String and String(v) == "hit":
			t = hit_t
		elif v is float or v is int:
			t = length if float(v) < 0.0 else minf(float(v), length)
		out[k + "_t"] = t
	return out


static func can_chain(tm: Dictionary, t: float) -> bool:
	return t >= float(tm.get("chain_t", 0.0))


static func can_dodge(tm: Dictionary, t: float) -> bool:
	return t >= float(tm.get("dodge_t", 0.0))


static func can_move(tm: Dictionary, t: float) -> bool:
	return t >= float(tm.get("move_t", 0.0)) and t < float(tm.get("length", 0.0)) + 1.0


static func can_skill(tm: Dictionary, t: float) -> bool:
	return t >= float(tm.get("skill_t", 0.0))


## The frame index a step shows at time t (for hit windows; matches the sprite at speed_scale = speed).
static func frame_at(tm: Dictionary, t: float) -> int:
	return int(t * float(tm.get("rate", 14.0)))


static func in_hit_window(tm: Dictionary, t: float) -> bool:
	var fi := frame_at(tm, t)
	return fi >= int(tm.get("hit_from", 2)) and fi <= int(tm.get("hit_to", 3))


## Lunge distance covered at time t (ease-out quad): 0 before lunge_delay, lunge_px from delay + lunge_time on.
static func lunge_offset(st: Dictionary, t: float) -> float:
	var l := float(st.get("lunge_px", 0.0))
	var d := float(st.get("lunge_delay", 0.0))
	var lt := maxf(0.001, float(st.get("lunge_time", 0.1)))
	var u := clampf((t - d) / lt, 0.0, 1.0)
	return l * (1.0 - (1.0 - u) * (1.0 - u))


## Lunge speed (px/s) at time t: the derivative of lunge_offset.
static func lunge_speed(st: Dictionary, t: float) -> float:
	var l := float(st.get("lunge_px", 0.0))
	var d := float(st.get("lunge_delay", 0.0))
	var lt := maxf(0.001, float(st.get("lunge_time", 0.1)))
	var u := (t - d) / lt
	if u < 0.0 or u >= 1.0:
		return 0.0
	return 2.0 * l / lt * (1.0 - u)


## Soft aim assist: the aim turned toward `to_target` by at most max_deg (no change if the target is outside
## cone_deg of the aim, or further than reach). Both vectors on the screen plane.
static func assist_dir(aim: Vector2, to_target: Vector2, max_deg: float, reach: float, cone_deg: float) -> Vector2:
	if aim == Vector2.ZERO:
		return aim
	var a := aim.normalized()
	if to_target == Vector2.ZERO or to_target.length() > reach:
		return a
	var ang := a.angle_to(to_target)
	if absf(ang) > deg_to_rad(cone_deg):
		return a
	var lim := deg_to_rad(max_deg)
	return a.rotated(clampf(ang, -lim, lim))


## Index of the assist target among `offsets` (enemy position - hero position): the nearest inside reach and the
## cone, or -1.
static func pick_target(aim: Vector2, offsets: Array, reach: float, cone_deg: float) -> int:
	var best := -1
	var bd := INF
	if aim == Vector2.ZERO:
		return -1
	var cone := deg_to_rad(cone_deg)
	for i in offsets.size():
		var v: Vector2 = offsets[i]
		var d := v.length()
		if d > reach or d < 0.001:
			continue
		if absf(aim.angle_to(v)) > cone:
			continue
		if d < bd:
			bd = d
			best = i
	return best


## How far to lunge so the hero stops `stop_px` short of a target `dist` px away (never more than lunge_px).
static func lunge_toward(lunge_px: float, dist: float, stop_px: float) -> float:
	if dist <= 0.0:
		return lunge_px
	return clampf(dist - stop_px, 0.0, lunge_px)


## Expiring input buffer: a press is kept `window` seconds, then dropped. take() consumes it.
class Buffer:
	extends RefCounted
	var window := 0.2
	var pressed_at := -1.0

	func _init(p_window: float = 0.2) -> void:
		window = p_window

	func press(now: float) -> void:
		pressed_at = now

	func alive(now: float) -> bool:
		return pressed_at >= 0.0 and now - pressed_at <= window

	func take(now: float) -> bool:
		var ok := alive(now)
		pressed_at = -1.0
		return ok

	func clear() -> void:
		pressed_at = -1.0
