class_name Projectile
extends Node2D
## Orb (girl, 8 directions), Ember Orb (arcing fireball that bursts), Spark Bolt, fire breath (fox kit) and water
## spit (Froggle). Drawn in code with banded glows.
## Position = ground point; `z` = height above the ground (drawn as a y offset), so y-sort stays correct.

var kind := "orb"
var move: MoveData
var stats: Stats
var level := 5
var mult := 1.0  ## damage multiplier (Banner Shout)
var z := 30.0
var life := 1.4
var vel := Vector2.ZERO
var target: Node2D
var on_hit: Callable  ## optional: called with the target when an arc lands
var popple: Popple  ## the party Popple that threw it (Resonance Gear, Spotter's Mark)
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _z0 := 0.0
var _z1 := 0.0
var _u := 0.0
var _dur := 0.4
var _arc := 0.0
var _radius := 26.0
var _trail: Array[Vector2] = []
# v0.6.3 race sprites: an orb thrown from a tall race's staff head sinks to the target's body (-1 = keep z)
var z_to := -1.0
var z_dist := 1.0
var _z_from := 0.0
var _z_run := 0.0
# end v0.6.3 race sprites
var _hit := false
var hide_t := 0.0  ## seconds to stay hidden after spawning (the girl's throw frame already draws the orb)
var _spr: AnimatedSprite2D  ## v5 vfx-orb trail sprite for the hero orb


func _straight(pos: Vector2, dir: Vector2, speed: float, p_z: float, p_move: MoveData, p_stats: Stats, p_level: int) -> void:
	position = pos
	z = p_z
	vel = Vector2(dir.x, dir.y * 0.85).normalized() * speed
	move = p_move
	stats = p_stats
	level = p_level


func setup_orb(pos: Vector2, dir: Vector2, p_z: float, p_move: MoveData, p_stats: Stats, p_level: int) -> void:
	kind = "orb"
	life = 1.2
	_straight(pos, dir, 180.0, p_z, p_move, p_stats, p_level)


func setup_bolt(pos: Vector2, dir: Vector2, p_z: float, p_move: MoveData, p_stats: Stats, p_level: int) -> void:
	kind = "bolt"
	life = 0.8
	_straight(pos, dir, 340.0, p_z, p_move, p_stats, p_level)


## Ember Orb: a high arc to a ground point, then a burst of radius `radius`.
func setup_ember(from: Vector2, from_z: float, land: Vector2, radius: float, p_move: MoveData, p_stats: Stats, p_level: int) -> void:
	kind = "ember"
	position = from
	_from = from
	_to = land
	_z0 = from_z
	_z1 = 0.0
	_dur = clampf(from.distance_to(land) / 170.0, 0.3, 0.7)
	_arc = 34.0
	_radius = radius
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


func _ready() -> void:
	if kind == "orb":
		_spr = VFX.orb_sprite(true, vel.angle())
		_spr.position = Vector2(0, -z)
		add_child(_spr)
	if hide_t > 0.0:
		visible = false


func _physics_process(delta: float) -> void:
	if hide_t > 0.0:
		hide_t -= delta
		if hide_t <= 0.0:
			visible = true
	if kind == "orb" or kind == "bolt":
		position += vel * delta
		life -= delta
		if z_to >= 0.0:  # v0.6.3 race sprites
			if _z_run == 0.0:
				_z_from = z
			_z_run += vel.length() * delta
			z = lerpf(_z_from, z_to, clampf(_z_run / maxf(z_dist, 1.0), 0.0, 1.0))
		_trail.append(global_position + Vector2(0, -z))
		for e in get_tree().get_nodes_in_group(&"enemies"):
			var en := e as Node2D
			if en.has_method("receive_attack") and absf(en.global_position.x - global_position.x) < 13.0 and absf(en.global_position.y - global_position.y) < 12.0:
				en.receive_attack(move, stats, level, global_position - vel.normalized() * 10.0, "orb" if kind == "orb" else "spark", mult)
				FX.hit_sparks(get_parent(), global_position + Vector2(0, -z), "orb")
				if kind == "orb":
					VFX.impact(get_parent(), global_position + Vector2(0, -z))
				queue_free()
				return
		if life <= 0.0:
			if kind == "orb":
				VFX.impact(get_parent(), global_position + Vector2(0, -z))
			else:
				FX.poof(get_parent(), global_position + Vector2(0, -z))
			queue_free()
	elif kind == "ember":
		_u = minf(1.0, _u + delta / _dur)
		position = _from.lerp(_to, _u)
		z = lerpf(_z0, _z1, _u) + sin(_u * PI) * _arc
		_trail.append(global_position + Vector2(0, -z))
		if _u >= 1.0 and not _hit:
			_hit = true
			_burst()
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
				target.receive_attack(move, stats, level, _from, kind, mult, popple)
				if on_hit.is_valid():
					on_hit.call(target)
			queue_free()
	if _trail.size() > 7:
		_trail.pop_front()
	queue_redraw()


func _burst() -> void:
	SkillFX.spawn(get_parent(), "burst", global_position + Vector2(0, -4), {"life": 0.45, "r0": 4.0, "r1": _radius, "color": Color("ff8a3a")})
	SkillFX.spawn(get_parent(), "ring", global_position, {"life": 0.35, "r0": 4.0, "r1": _radius + 6.0, "color": Color("ffd060")})
	FX.hit_sparks(get_parent(), global_position + Vector2(0, -6), "fire")
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var en := e as Node2D
		var d := en.global_position - global_position
		if en.has_method("receive_attack") and (d.x * d.x) / (_radius * _radius) + (d.y * d.y) / (_radius * _radius * 0.5) <= 1.0:
			en.receive_attack(move, stats, level, global_position, "fire", mult)


func _draw() -> void:
	var p := Vector2(0, -z)
	match kind:
		"orb":
			if _spr:  # v5 vfx-orb trail sprite does the orb; keep the soft glow and the ground shadow
				draw_circle(p, 7.0, Color(1.0, 0.75, 0.3, 0.12))
				draw_circle(Vector2(0, 0), 3.0, Color(0.1, 0.05, 0.16, 0.2))
				return
			for i in _trail.size():
				draw_circle(to_local(_trail[i]), 1.0 + i * 0.4, Color(1.0, 0.8, 0.4, 0.1 * i))
			draw_circle(p, 8.0, Color(1.0, 0.75, 0.3, 0.16))
			draw_circle(p, 5.0, Color(1.0, 0.82, 0.4, 0.4))
			draw_circle(p, 3.0, Color("ffe9a0"))
			draw_circle(p, 1.5, Color("fffbe8"))
			draw_circle(Vector2(0, 0), 3.0, Color(0.1, 0.05, 0.16, 0.2))
		"bolt":
			for i in _trail.size():
				draw_line(to_local(_trail[i]), p, Color(1.0, 0.95, 0.5, 0.12 * i), 2.0)
			draw_circle(p, 5.0, Color(1.0, 0.9, 0.3, 0.3))
			draw_circle(p, 2.5, Color("fff7c0"))
		"ember":
			for i in _trail.size():
				draw_circle(to_local(_trail[i]), 1.5 + i * 0.6, Color(1.0, 0.45 + 0.05 * i, 0.15, 0.09 * i))
			draw_circle(p, 9.0, Color(1.0, 0.4, 0.1, 0.22))
			draw_circle(p, 6.0, Color(1.0, 0.55, 0.15, 0.6))
			draw_circle(p, 3.5, Color("ffd060"))
			draw_circle(p, 1.5, Color("fff0b0"))
			draw_circle(Vector2(0, 0), 3.0 + (1.0 - z / 40.0) * 2.0, Color(0.1, 0.05, 0.16, 0.25))
		"fire":
			draw_circle(p, 5.0, Color(1.0, 0.45, 0.1, 0.35))
			draw_circle(p, 3.0, Color("ffb040"))
			draw_circle(p, 1.5, Color("fff0b0"))
		"water":
			draw_circle(p, 3.5, Color(0.6, 0.85, 1.0, 0.4))
			draw_circle(p, 2.0, Color("e6f6ff"))
