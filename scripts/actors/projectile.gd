class_name Projectile
extends Node2D
## Orb (girl), fire breath (fox kit) and water spit (Froggle). Drawn in code with banded glows.
## Position = ground point; `z` = height above the ground (drawn as a y offset), so y-sort stays correct.

var kind := "orb"
var move: MoveData
var stats: Stats
var level := 5
var z := 30.0
var life := 1.4
var vel := Vector2.ZERO
var target: Node2D
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _z0 := 0.0
var _z1 := 0.0
var _u := 0.0
var _dur := 0.4
var _arc := 0.0
var _trail: Array[Vector2] = []
var _hit := false


func setup_orb(pos: Vector2, dir_x: int, p_move: MoveData, p_stats: Stats, p_level: int) -> void:
	kind = "orb"
	position = pos
	z = 46.0
	vel = Vector2(dir_x * 170.0, 0)
	move = p_move
	stats = p_stats
	level = p_level


func setup_arc(p_kind: String, from: Vector2, from_z: float, tgt: Node2D, p_move: MoveData, p_stats: Stats, p_level: int) -> void:
	kind = p_kind
	position = from
	_from = from
	_z0 = from_z
	target = tgt
	_to = tgt.global_position
	_z1 = 14.0
	_dur = 0.32 if kind == "fire" else 0.45
	_arc = 3.0 if kind == "fire" else 16.0
	move = p_move
	stats = p_stats
	level = p_level


func _physics_process(delta: float) -> void:
	if kind == "orb":
		position += vel * delta
		z = maxf(26.0, z - 14.0 * delta)
		life -= delta
		_trail.append(global_position + Vector2(0, -z))
		for e in get_tree().get_nodes_in_group(&"enemies"):
			var en := e as Node2D
			if en.has_method("receive_attack") and absf(en.global_position.x - global_position.x) < 14.0 and absf(en.global_position.y - global_position.y) < 18.0:
				en.receive_attack(move, stats, level, global_position - vel.normalized() * 10.0, "orb")
				queue_free()
				return
		if life <= 0.0:
			FX.poof(get_parent(), global_position + Vector2(0, -z))
			queue_free()
	else:
		if is_instance_valid(target):
			_to = target.global_position
		_u = minf(1.0, _u + delta / _dur)
		position = _from.lerp(_to, _u)
		z = lerpf(_z0, _z1, _u) + sin(_u * PI) * _arc
		if _u >= 1.0 and not _hit:
			_hit = true
			if is_instance_valid(target) and target.has_method("receive_attack"):
				target.receive_attack(move, stats, level, _from, kind)
			queue_free()
	if _trail.size() > 6:
		_trail.pop_front()
	queue_redraw()


func _draw() -> void:
	var p := Vector2(0, -z)
	match kind:
		"orb":
			for i in _trail.size():
				draw_circle(to_local(_trail[i]), 1.0 + i * 0.4, Color(1.0, 0.8, 0.4, 0.1 * i))
			draw_circle(p, 9.0, Color(1.0, 0.75, 0.3, 0.16))
			draw_circle(p, 6.0, Color(1.0, 0.82, 0.4, 0.4))
			draw_circle(p, 3.5, Color("ffe9a0"))
			draw_circle(p, 2.0, Color("fffbe8"))
			draw_circle(Vector2(0, 0), 3.0, Color(0.1, 0.05, 0.16, 0.2))
		"fire":
			draw_circle(p, 5.0, Color(1.0, 0.45, 0.1, 0.35))
			draw_circle(p, 3.0, Color("ffb040"))
			draw_circle(p, 1.5, Color("fff0b0"))
		"water":
			draw_circle(p, 3.5, Color(0.6, 0.85, 1.0, 0.4))
			draw_circle(p, 2.0, Color("e6f6ff"))
