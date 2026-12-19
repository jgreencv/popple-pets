class_name PP3DKitPopple
extends Node3D
## Drop-in for PP3DPopple using the Suiren-kit meshes (froggle, mudlet, foxkit).
## The scans are unrigged, so the whole body is animated procedurally on one pivot:
## breathing, hop / trot bob + waddle, lunge, squash, faint onto the side, revive pop,
## happy bounce, look-around turn. Faces -Z. Same API as PP3DPopple.

signal action_finished(action: String)

const HEIGHTS := {"froggle": 0.22, "mudlet": 0.75, "foxkit": 0.35}

@export var species := ""

var p: Dictionary = {}  # "body" -> pivot (kept for callers that poke PP3DPopple.p)
var h := 0.3
var side_w := 0.1  # half-width, for lying on the side
var _body: Node3D
var _mats: Array[BaseMaterial3D] = []
var _speed := 0.0
var _speed_s := 0.0
var _phase := 0.0
var _time := 0.0
var _action := ""
var _fainted := false
var _tween: Tween
var _flash_tween: Tween


func _ready() -> void:
	if species != "" and _body == null:
		build(species)


func build(sp: String) -> void:
	for c in get_children():
		c.queue_free()
	species = sp
	h = HEIGHTS.get(sp, 0.3)
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	p = {"body": _body}
	if not HEIGHTS.has(sp):
		push_warning("PP3DKitPopple: unknown species '%s'" % sp)
		return
	var m := PP3DKit.spawn(sp, h)
	_body.add_child(m)
	var a := PP3DKit.aabb(m)
	side_w = maxf(a.size.x * 0.5, 0.04)
	_mats = PP3DKit.own_materials(m)
	_time = randf() * 10.0


## 0 idle, 0..1 hop (froggle) / trot (others).
func set_move(speed01: float) -> void:
	_speed = clampf(speed01, 0.0, 1.0)


func is_busy() -> bool:
	return _action != ""


func _process(delta: float) -> void:
	if _body == null:
		return
	_time += delta
	_speed_s = lerpf(_speed_s, _speed, 1.0 - exp(-8.0 * delta))
	var s := _speed_s
	if s > 0.02:
		_phase += delta * (lerpf(7.0, 10.0, s) if species == "froggle" else lerpf(9.0, 15.0, s))
	if _action != "" or _fainted:
		return
	var pos := Vector3.ZERO
	var rot := Vector3.ZERO
	var scl := Vector3.ONE
	var br := sin(_time * 2.4)
	# idle breathing: a soft scale-y swell, conserving volume a little
	var breathe := 0.025 * br * (1.0 - clampf(s * 3.0, 0.0, 1.0))
	scl = Vector3(1.0 - breathe * 0.4, 1.0 + breathe, 1.0 - breathe * 0.4)
	if s > 0.02:
		if species == "froggle":
			var hop := maxf(0.0, sin(_phase))
			pos.y = hop * h * lerpf(0.35, 0.6, s)
			rot.x = 0.35 * hop * cos(_phase)  # nose up on take-off, down on landing
			var land := maxf(0.0, -sin(_phase))
			scl = Vector3(1.0 + 0.12 * land, 1.0 - 0.15 * land + 0.1 * hop, 1.0 + 0.12 * land)
		else:
			var amp := lerpf(0.6, 1.0, s)
			pos.y = absf(sin(_phase)) * h * 0.07 * amp
			rot.z = sin(_phase) * 0.09 * amp  # waddle
			rot.x = -0.05 * s + 0.03 * cos(_phase * 2.0)
			rot.y = sin(_phase) * 0.05 * amp
	else:
		rot.y = 0.06 * sin(_time * 0.6)
	var w := 1.0 - exp(-14.0 * delta)
	_body.position = _body.position.lerp(pos, w)
	_body.rotation = _body.rotation.lerp(rot, w)
	_body.scale = _body.scale.lerp(scl, w)


## Actions: attack, hurt, faint, idle_look, happy, idle/revive (stand back up).
func play(action: String) -> void:
	if _body == null:
		return
	var fwd := Vector3(0, 0, -1)
	match action:
		"attack":
			_seq(action, [
				[0.12, {"pos": -fwd * 0.15 * h, "rot": Vector3(-0.15, 0, 0), "scl": Vector3(1.1, 0.88, 1.1)}],
				[0.1, {"pos": fwd * 0.7 * h + Vector3(0, 0.15 * h, 0), "rot": Vector3(0.2, 0, 0), "scl": Vector3(0.92, 1.08, 1.12)}],
				[0.24, {}],
			])
		"hurt":
			flash()
			_seq(action, [
				[0.05, {"pos": -fwd * 0.18 * h, "rot": Vector3(0.35, 0, 0.12), "scl": Vector3(1.18, 0.78, 1.18)}],
				[0.12, {"pos": -fwd * 0.12 * h, "rot": Vector3(0.2, 0, 0.06), "scl": Vector3(0.95, 1.06, 0.95)}],
				[0.22, {}],
			])
		"faint":
			_fainted = true
			_seq(action, [
				[0.14, {"pos": Vector3(0, 0.12 * h, 0), "rot": Vector3(0.2, 0, 0.3), "scl": Vector3(0.95, 1.05, 0.95)}],
				[0.3, {"pos": Vector3(side_w * 0.6, side_w, 0), "rot": Vector3(0, 0, PI * 0.5), "scl": Vector3(1.08, 0.92, 1.0)}],
				[0.22, {"pos": Vector3(side_w * 0.6, side_w * 0.9, 0), "rot": Vector3(0, 0, PI * 0.5 - 0.06), "scl": Vector3.ONE}],
			], true)
		"idle", "revive":
			_fainted = false
			_seq(action, [
				[0.18, {"pos": Vector3(0, 0.25 * h, 0), "rot": Vector3(0, 0, 0.15), "scl": Vector3(0.9, 1.15, 0.9)}],
				[0.12, {"pos": Vector3.ZERO, "scl": Vector3(1.15, 0.85, 1.15)}],
				[0.16, {}],
			])
		"idle_look":
			_seq(action, [
				[0.3, {"rot": Vector3(-0.05, 0.6, 0.05)}],
				[0.5, {"rot": Vector3(-0.05, 0.6, 0.05)}],
				[0.4, {"rot": Vector3(0.0, -0.6, -0.05)}],
				[0.5, {"rot": Vector3(0.0, -0.6, -0.05)}],
				[0.3, {}],
			])
		"happy":
			var up := {"pos": Vector3(0, 0.45 * h, 0), "rot": Vector3(-0.15, 0, 0), "scl": Vector3(0.9, 1.15, 0.9)}
			var down := {"pos": Vector3.ZERO, "rot": Vector3(0.05, 0, 0), "scl": Vector3(1.15, 0.85, 1.15)}
			_seq(action, [[0.14, up], [0.12, down], [0.14, up], [0.12, down], [0.16, {}]])
		_:
			push_warning("PP3DKitPopple: unknown action '%s'" % action)


func flash() -> void:
	if _flash_tween:
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(set_flash, 1.0, 0.0, 0.28)


func set_flash(v: float) -> void:
	PP3DKit.set_flash(_mats, v)


## keys: Array of [duration, {"pos", "rot", "scl"}]; unspecified channels ease to rest.
func _seq(action: String, keys: Array, hold := false) -> void:
	if _tween:
		_tween.kill()
	_action = action
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	for k in keys:
		var d: Dictionary = k[1]
		var dur: float = k[0]
		_tween.tween_property(_body, "position", d.get("pos", Vector3.ZERO), dur)
		_tween.parallel().tween_property(_body, "rotation", d.get("rot", Vector3.ZERO), dur)
		_tween.parallel().tween_property(_body, "scale", d.get("scl", Vector3.ONE), dur)
	if not hold:
		_tween.tween_callback(_end_action)


func _end_action() -> void:
	var a := _action
	_action = ""
	action_finished.emit(a)
