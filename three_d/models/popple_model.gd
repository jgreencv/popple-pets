class_name PP3DPopple
extends Node3D
## Procedural greybox Popples (near-real animals, light stylisation). Faces -Z.
## Call build(species) once (or set `species` before _ready).

signal action_finished(action: String)

const HEIGHTS := {"froggle": 0.22, "mudlet": 0.75, "foxkit": 0.35}
const T = preload("res://three_d/models/toon.gd")

@export var species := ""

var p: Dictionary = {}  # pivot name -> Node3D ("body", "head", "tail", "leg_fl", "leg_fr", "leg_hl", "leg_hr")
var rest: Dictionary = {}
var eyes: Array[Node3D] = []
var h := 0.3  # height
var side_w := 0.1  # half-width for lying on side
var _speed := 0.0
var _phase := 0.0
var _time := 0.0
var _action := ""
var _fainted := false
var _tween: Tween
var _flash_tween: Tween


func _ready() -> void:
	if species != "" and p.is_empty():
		build(species)


func build(sp: String) -> void:
	for c in get_children():
		c.queue_free()
	p.clear()
	eyes.clear()
	species = sp
	h = HEIGHTS.get(sp, 0.3)
	var body := T.pivot(self, "Body")
	p.body = body
	match sp:
		"froggle":
			_build_froggle(body)
		"mudlet":
			_build_mudlet(body)
		"foxkit":
			_build_foxkit(body)
		_:
			push_warning("PP3DPopple: unknown species '%s'" % sp)
			return
	rest = {"body_pos": Vector3.ZERO}
	for k in p:
		rest[k] = p[k].rotation
	_time = randf() * 10.0


func _eye(parent: Node3D, pos: Vector3, r: float, col := Color("2e2630")) -> void:
	var e := T.pivot(parent, "Eye", pos)
	T.add(e, T.sphere(r), col, Vector3.ZERO, Vector3.ONE, Vector3.ZERO, 0.0)
	T.add(e, T.sphere(r * 0.32), Color("fffaf0"), Vector3(r * 0.3, r * 0.4, -r * 0.75), Vector3.ONE,
		Vector3.ZERO, 0.0)
	eyes.append(e)


func _build_froggle(body: Node3D) -> void:
	side_w = 0.08
	var green := Color("8cc97a")
	var dark_green := Color("74b366")
	var cream := Color("f4eccb")
	T.add(body, T.sphere(0.085), green, Vector3(0, 0.085, 0.01), Vector3(1.0, 0.82, 1.18), Vector3(0.25, 0, 0))
	T.add(body, T.sphere(0.075), cream, Vector3(0, 0.068, -0.025), Vector3(0.92, 0.72, 1.08), Vector3(0.25, 0, 0))
	var head := T.pivot(body, "Head", Vector3(0, 0.12, -0.06))
	p.head = head
	T.add(head, T.sphere(0.07), green, Vector3(0, 0.0, -0.01), Vector3(1.2, 0.78, 1.0))
	T.add(head, T.sphere(0.06), cream, Vector3(0, -0.022, -0.02), Vector3(1.15, 0.6, 1.0))
	for sx in [1.0, -1.0]:
		T.add(head, T.sphere(0.034), green, Vector3(0.048 * sx, 0.04, -0.015))
		_eye(head, Vector3(0.054 * sx, 0.046, -0.03), 0.026)
		T.add(head, T.sphere(0.02), Color("a9d8ea"), Vector3(0.074 * sx, -0.005, -0.03),
			Vector3(0.35, 0.6, 1.0), Vector3.ZERO, 0.2)
	# front legs
	for sx in [1.0, -1.0]:
		var k := "leg_fr" if sx > 0 else "leg_fl"
		var leg := T.pivot(body, k, Vector3(0.05 * sx, 0.06, -0.07))
		p[k] = leg
		T.add(leg, T.capsule(0.014, 0.07), green, Vector3(0, -0.03, 0))
		T.add(leg, T.sphere(0.016), dark_green, Vector3(0.006 * sx, -0.058, -0.01), Vector3(1.3, 0.5, 1.3))
	# hind legs (folded)
	for sx in [1.0, -1.0]:
		var k := "leg_hr" if sx > 0 else "leg_hl"
		var leg := T.pivot(body, k, Vector3(0.07 * sx, 0.05, 0.05))
		p[k] = leg
		T.add(leg, T.capsule(0.028, 0.11), green, Vector3(0.01 * sx, -0.005, -0.02), Vector3.ONE,
			Vector3(PI * 0.5 - 0.2, 0, 0))
		T.add(leg, T.capsule(0.016, 0.09), dark_green, Vector3(0.025 * sx, -0.035, -0.02), Vector3.ONE,
			Vector3(PI * 0.5, 0, 0))
		T.add(leg, T.sphere(0.02), dark_green, Vector3(0.03 * sx, -0.045, -0.075), Vector3(1.4, 0.4, 1.4))


func _build_mudlet(body: Node3D) -> void:
	side_w = 0.2
	var slate := Color("8a8580")
	var slate_l := Color("a39d96")
	var mud := Color("8c6c52")
	var hoof := Color("4f4746")
	var horn := Color("d9cfbf")
	for k in ["leg_fl", "leg_fr", "leg_hl", "leg_hr"]:
		var sx := 1.0 if k.ends_with("r") else -1.0
		var sz := -0.2 if k.contains("_f") else 0.21
		var leg := T.pivot(body, k, Vector3(0.115 * sx, 0.44, sz))
		p[k] = leg
		T.add(leg, T.capsule(0.072, 0.28), slate, Vector3(0, -0.1, 0))
		T.add(leg, T.capsule(0.062, 0.22), mud, Vector3(0, -0.29, 0))
		T.add(leg, T.cyl(0.056, 0.064, 0.06), hoof, Vector3(0, -0.41, -0.005))
	T.add(body, T.capsule(0.2, 0.7), slate, Vector3(0, 0.55, 0), Vector3(1.0, 1.0, 1.0), Vector3(PI * 0.5, 0, 0))
	T.add(body, T.sphere(0.21), slate, Vector3(0, 0.56, -0.16), Vector3(1.02, 1.0, 1.0))  # shoulder hump
	T.add(body, T.capsule(0.16, 0.5), slate_l, Vector3(0, 0.47, 0.0), Vector3(1.0, 1.0, 1.0), Vector3(PI * 0.5, 0, 0))
	var head := T.pivot(body, "Head", Vector3(0, 0.62, -0.34))
	p.head = head
	T.add(head, T.sphere(0.13), slate, Vector3(0, -0.02, -0.07), Vector3(0.9, 0.95, 1.15))
	T.add(head, T.sphere(0.09), Color("b3a6a0"), Vector3(0, -0.1, -0.18), Vector3(1.05, 0.78, 0.9))
	for sx in [1.0, -1.0]:
		T.add(head, T.sphere(0.014), hoof, Vector3(0.035 * sx, -0.09, -0.26), Vector3.ONE, Vector3.ZERO, 0.0)
		_eye(head, Vector3(0.085 * sx, 0.005, -0.15), 0.02)
		T.add(head, T.sphere(0.05), slate, Vector3(0.14 * sx, 0.02, -0.02), Vector3(1.5, 0.45, 0.85),
			Vector3(0, 0, -0.3 * sx))
		var hp := T.pivot(head, "Horn", Vector3(0.07 * sx, 0.09, -0.04))
		T.add(hp, T.cyl(0.006, 0.026, 0.12), horn, Vector3(0, 0.05, 0))
		hp.rotation = Vector3(1.15, 0, -0.75 * sx)
	var tail := T.pivot(body, "Tail", Vector3(0, 0.66, 0.42))
	p.tail = tail
	T.add(tail, T.capsule(0.016, 0.26), slate, Vector3(0, -0.12, 0))
	T.add(tail, T.sphere(0.03), hoof, Vector3(0, -0.25, 0), Vector3(0.9, 1.4, 0.9))
	tail.rotation = Vector3(0.2, 0, 0)


func _build_foxkit(body: Node3D) -> void:
	side_w = 0.075
	var orange := Color("eb9a5a")
	var cream := Color("fbefdc")
	var sock := Color("5a4342")
	for k in ["leg_fl", "leg_fr", "leg_hl", "leg_hr"]:
		var sx := 1.0 if k.ends_with("r") else -1.0
		var sz := -0.09 if k.contains("_f") else 0.09
		var leg := T.pivot(body, k, Vector3(0.045 * sx, 0.16, sz))
		p[k] = leg
		T.add(leg, T.capsule(0.024, 0.1), orange, Vector3(0, -0.04, 0))
		T.add(leg, T.capsule(0.021, 0.1), sock, Vector3(0, -0.1, 0))
		T.add(leg, T.sphere(0.022), sock, Vector3(0, -0.15, -0.01), Vector3(1.0, 0.6, 1.3))
	T.add(body, T.capsule(0.075, 0.3), orange, Vector3(0, 0.2, 0.01), Vector3.ONE, Vector3(PI * 0.5, 0, 0))
	T.add(body, T.sphere(0.06), cream, Vector3(0, 0.19, -0.1), Vector3(0.95, 1.05, 0.8))
	var head := T.pivot(body, "Head", Vector3(0, 0.25, -0.13))
	p.head = head
	T.add(head, T.sphere(0.068), orange, Vector3(0, 0.02, -0.02), Vector3(1.08, 0.95, 1.0))
	for sx in [1.0, -1.0]:
		T.add(head, T.sphere(0.04), cream, Vector3(0.035 * sx, -0.01, -0.05), Vector3(1.0, 0.8, 0.9))
		_eye(head, Vector3(0.034 * sx, 0.032, -0.072), 0.014)
		var ear := T.pivot(head, "Ear", Vector3(0.04 * sx, 0.075, -0.0))
		T.add(ear, T.cyl(0.003, 0.03, 0.08, 10), orange, Vector3(0, 0.035, 0), Vector3(1, 1, 0.55))
		T.add(ear, T.cyl(0.002, 0.012, 0.03, 8), sock, Vector3(0, 0.065, 0), Vector3(1, 1, 0.55))
		ear.rotation = Vector3(-0.1, 0, -0.32 * sx)
	T.add(head, T.cyl(0.012, 0.036, 0.08), cream, Vector3(0, -0.01, -0.1), Vector3(1, 0.85, 1),
		Vector3(-PI * 0.5, 0, 0))
	T.add(head, T.sphere(0.012), sock, Vector3(0, -0.005, -0.142), Vector3.ONE, Vector3.ZERO, 0.0)
	var tail := T.pivot(body, "Tail", Vector3(0, 0.22, 0.14))
	p.tail = tail
	T.add(tail, T.capsule(0.048, 0.24), orange, Vector3(0, 0.1, 0.0), Vector3(1, 1, 1))
	T.add(tail, T.sphere(0.043), cream, Vector3(0, 0.21, 0.0), Vector3(1, 1.2, 1))
	tail.rotation = Vector3(1.05, 0, 0)


## 0 idle, 0..1 hop (froggle) / trot (others).
func set_move(speed01: float) -> void:
	_speed = clampf(speed01, 0.0, 1.0)


func is_busy() -> bool:
	return _action != ""


func _process(delta: float) -> void:
	if rest.is_empty():
		return
	_time += delta
	var s := _speed
	if s > 0.01:
		_phase += delta * (lerpf(7.0, 11.0, s) if species == "froggle" else lerpf(8.0, 15.0, s))
	if _action != "" or _fainted:
		return
	var tgt := rest.duplicate()
	var br := sin(_time * 2.4)
	if s < 0.01:
		tgt.body_pos = Vector3(0, 0.006 * h * br, 0)
		tgt.head = rest.head + Vector3(0.03 * br, 0.08 * sin(_time * 0.7), 0)
		if p.has("tail"):
			tgt.tail = rest.tail + Vector3(0, 0, 0.15 * sin(_time * 1.6))
	elif species == "froggle":
		var hop := maxf(0.0, sin(_phase))
		tgt.body_pos = Vector3(0, hop * 0.09 * lerpf(0.6, 1.2, s), 0)
		tgt.body = Vector3(-0.35 * hop, 0, 0)
		tgt.leg_hl = Vector3(-1.2 * hop, 0, 0)
		tgt.leg_hr = Vector3(-1.2 * hop, 0, 0)
		tgt.leg_fl = Vector3(0.8 * hop, 0, 0)
		tgt.leg_fr = Vector3(0.8 * hop, 0, 0)
	else:
		var sw := sin(_phase)
		var amp := lerpf(0.45, 0.8, s)
		tgt.leg_fl = Vector3(sw * amp, 0, 0)
		tgt.leg_hr = Vector3(sw * amp, 0, 0)
		tgt.leg_fr = Vector3(-sw * amp, 0, 0)
		tgt.leg_hl = Vector3(-sw * amp, 0, 0)
		tgt.body_pos = Vector3(0, absf(cos(_phase)) * 0.05 * h, 0)
		tgt.head = rest.head + Vector3(0.06 * cos(_phase * 2.0), 0, 0)
		if p.has("tail"):
			tgt.tail = rest.tail + Vector3(-0.2 * s, 0, 0.2 * sin(_phase))
	var w := 1.0 - exp(-14.0 * delta)
	for k in tgt:
		if k == "body_pos":
			p.body.position = p.body.position.lerp(tgt[k], w)
		else:
			p[k].rotation = p[k].rotation.lerp(tgt[k], w)


## Actions: attack, hurt, faint, idle_look, happy, idle/revive (stand back up).
func play(action: String) -> void:
	if rest.is_empty():
		return
	var fwd := Vector3(0, 0, -1)
	match action:
		"attack":
			_seq(action, [
				[0.12, {"body_pos": -fwd * 0.12 * h, "body": Vector3(0.15, 0, 0), "head": rest.head + Vector3(0.25, 0, 0)}],
				[0.1, {"body_pos": fwd * 0.6 * h + Vector3(0, 0.12 * h, 0), "body": Vector3(-0.2, 0, 0),
					"head": rest.head + Vector3(-0.3, 0, 0)}],
				[0.22, {}],
			])
		"hurt":
			flash()
			_seq(action, [
				[0.06, {"body_pos": -fwd * 0.15 * h, "body": Vector3(0.3, 0, 0.12), "head": rest.head + Vector3(0.35, 0, 0)}],
				[0.25, {}],
			])
		"faint":
			_fainted = true
			_seq(action, [
				[0.15, {"body": Vector3(0.25, 0, 0.3), "body_pos": Vector3(0, 0.1 * h, 0)}],
				[0.35, {"body": Vector3(0, 0, PI * 0.5 - 0.05), "body_pos": Vector3(side_w, side_w, 0),
					"head": rest.head + Vector3(-0.3, 0, 0.2)}],
			], true)
			_eyes(0.12, 0.4)
		"idle", "revive":
			_fainted = false
			_eyes(1.0, 0.2)
			_seq(action, [[0.35, {}]])
		"idle_look":
			_seq(action, [
				[0.3, {"head": rest.head + Vector3(-0.05, 0.75, 0.1)}],
				[0.5, {"head": rest.head + Vector3(-0.05, 0.75, 0.1)}],
				[0.4, {"head": rest.head + Vector3(0.05, -0.7, -0.1)}],
				[0.5, {"head": rest.head + Vector3(0.05, -0.7, -0.1)}],
				[0.3, {}],
			])
		"happy":
			var up := {"body_pos": Vector3(0, 0.3 * h, 0), "body": Vector3(0.15, 0, 0),
				"head": rest.head + Vector3(0.25, 0, 0)}
			var down := {"body_pos": Vector3(0, 0, 0), "body": Vector3(-0.05, 0, 0)}
			if p.has("tail"):
				up.tail = rest.tail + Vector3(0, 0, 0.5)
				down.tail = rest.tail + Vector3(0, 0, -0.5)
			_seq(action, [[0.14, up], [0.12, down], [0.14, up], [0.12, down], [0.15, {}]])
			_eyes(0.4, 0.1)
			get_tree().create_timer(0.6).timeout.connect(_eyes.bind(1.0, 0.1))
		_:
			push_warning("PP3DPopple: unknown action '%s'" % action)


func flash() -> void:
	if _flash_tween:
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(func(v: float) -> void: T.set_flash(self, v), 1.0, 0.0, 0.28)


func _eyes(open: float, dur: float) -> void:
	for e in eyes:
		if is_instance_valid(e):
			create_tween().tween_property(e, "scale:y", open, dur)


func _seq(action: String, keys: Array, hold := false) -> void:
	if _tween:
		_tween.kill()
	_action = action
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.set_parallel(true)
	for i in keys.size():
		var pose: Dictionary = rest.duplicate()
		pose.merge(keys[i][1], true)
		var dur: float = keys[i][0]
		var first := true
		for k in pose:
			var node: Node3D = p.body if k == "body_pos" else p[k]
			var prop := "position" if k == "body_pos" else "rotation"
			if first and i > 0:
				_tween.chain().tween_property(node, prop, pose[k], dur)
			else:
				_tween.tween_property(node, prop, pose[k], dur)
			first = false
	if not hold:
		_tween.chain().tween_callback(_end_action)


func _end_action() -> void:
	var a := _action
	_action = ""
	action_finished.emit(a)
