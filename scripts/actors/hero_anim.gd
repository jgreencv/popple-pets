class_name HeroAnim
extends Node
## v0.6 live combat: code-driven motion on top of the hero's sprite rows (no new art). Squash and stretch, lean,
## settle, skid dust and 1-2 px sub-frame offsets so the 14 fps rows read smoother. Everything here MULTIPLIES the
## sprite's own scale (visual.pixel_scale) and ADDS to its position; when something else sets them (setup, the
## mount hop) that becomes the new base. Runs in _process on scaled time, so hit-stop freezes it too.
## Idle while mounted / hopping (the mount code owns the sprite then).

var hero: Node2D
var spr: AnimatedSprite2D
var _base_scale := Vector2.ONE
var _base_pos := Vector2.ZERO
var _applied_scale := Vector2.ONE
var _applied_pos := Vector2.ZERO
var _applied_skew := 0.0
var _pulses: Array = []  ## [{sq: float, dur: float, t: float, delay: float, dir: Vector2}]
var _lean := 0.0
var _lean_target := 0.0
var _lean_kick := 0.0
var _sub := Vector2.ZERO  ## sub-frame push direction while swinging
var _sub_px := 0.0
var _peak := 0.0
var _was_moving := false
var _released := true


func bind(h: Node2D, s: AnimatedSprite2D) -> void:
	hero = h
	spr = s
	_take_base()


func _take_base() -> void:
	_base_scale = spr.scale
	_base_pos = spr.position
	_applied_scale = spr.scale
	_applied_pos = spr.position
	_applied_skew = spr.skew


## Squash (sq > 0: wider and shorter) or stretch (sq < 0) that springs back over `dur`, after `delay`.
## With `along` set, a stretch lengthens along that screen direction instead of straight up.
func pulse(sq: float, dur: float, delay := 0.0, along := Vector2.ZERO) -> void:
	_pulses.append({"sq": sq, "dur": maxf(0.01, dur), "t": 0.0, "delay": delay, "dir": along})


func anticipation() -> void:
	pulse(0.1, 0.07)


func stretch_along(d: Vector2, amount := 0.12, dur := 0.12, delay := 0.03) -> void:
	pulse(-amount, dur, delay, d)


func settle() -> void:
	pulse(0.06, 0.12)


func land() -> void:
	pulse(0.14, 0.14)


func hurt_jolt() -> void:
	pulse(-0.08, 0.1)
	_lean_kick = -0.12 * _face()


## Lean the top of the body toward x (skew), e.g. a run start or a lunge. Decays back.
func lean_kick(amount: float) -> void:
	_lean_kick = amount


## Sub-frame push: while the hero swings, the body slides up to `px` along `d` inside each sheet frame.
func set_swing(d: Vector2, px: float) -> void:
	_sub = d
	_sub_px = px


func clear_swing() -> void:
	_sub_px = 0.0


func _face() -> float:
	return float(hero.get("hface")) if hero else 1.0


func _process(delta: float) -> void:
	if spr == null or not is_instance_valid(spr):
		return
	var busy: bool = hero.call("is_mounted") or hero.call("is_hopping") or bool(hero.get("wheel_open"))
	if busy:
		_release()
		return
	if _released:
		_released = false
		_take_base()
	# something else set the sprite (setup / hop end): that is the new base
	if not spr.scale.is_equal_approx(_applied_scale):
		_base_scale = spr.scale
	if not spr.position.is_equal_approx(_applied_pos):
		_base_pos = spr.position
	_watch_motion(delta)
	var sx := 1.0
	var sy := 1.0
	for p in _pulses.duplicate():
		p["t"] += delta
		var tt := float(p["t"]) - float(p["delay"])
		if tt < 0.0:
			continue
		if tt >= float(p["dur"]):
			_pulses.erase(p)
			continue
		var k := 1.0 - tt / float(p["dur"])
		var amt := float(p["sq"]) * k * k
		var d: Vector2 = p["dir"]
		if d == Vector2.ZERO or amt > 0.0:
			sx += amt
			sy -= amt
		else:
			var s := -amt  # stretch along d, thin across it
			var ax := absf(d.x)
			var ay := absf(d.y)
			sx += s * ax - s * 0.5 * ay
			sy += s * ay - s * 0.5 * ax
	_lean_kick = move_toward(_lean_kick, 0.0, delta * 0.9)
	_lean = lerpf(_lean, _lean_target + _lean_kick, clampf(delta * 18.0, 0.0, 1.0))
	var off := Vector2.ZERO
	if _sub_px > 0.0 and spr.is_playing():
		off = (_sub * (spr.frame_progress - 0.5) * _sub_px * 2.0)
		off = (off * 2.0).round() / 2.0  # native pixels (sprites draw at 0.5)
	var sc := Vector2(_base_scale.x * sx, _base_scale.y * sy)
	spr.scale = sc
	spr.position = _base_pos + off
	spr.skew = clampf(_lean, -0.2, 0.2)
	_applied_scale = sc
	_applied_pos = spr.position
	_applied_skew = spr.skew


## Run start lean, run stop skid (dust + lean back).
func _watch_motion(_delta: float) -> void:
	var v: Vector2 = hero.get("velocity")
	var st := String(hero.call("action_state"))
	var spd := v.length()
	var moving := st == "move" and spd > 20.0
	if st == "move":
		if moving and not _was_moving and absf(v.x) > 10.0:
			lean_kick(0.1 * signf(v.x))
		elif _was_moving and spd <= 20.0 and _peak > 120.0:
			lean_kick(-0.09 * _face())
			pulse(0.06, 0.1)
			FX.dust_puff(hero.get_parent(), hero.global_position + Vector2(_face() * 3.0, 0))
		_lean_target = clampf(v.x / 158.0, -1.0, 1.0) * 0.05 if spd > 120.0 else 0.0
	else:
		_lean_target = 0.0
	if moving:
		_peak = maxf(_peak, spd)
	else:
		_peak = 0.0
	_was_moving = moving


func _release() -> void:
	if _released:
		return
	_released = true
	_pulses.clear()
	_lean = 0.0
	_lean_kick = 0.0
	_sub_px = 0.0
	if spr.scale.is_equal_approx(_applied_scale):
		spr.scale = _base_scale
	spr.skew = 0.0
