class_name WeaponArrow
extends Node2D
## v0.6.2 class weapons: the bow's basic-attack arrow (WeaponState, Sword Master bow chain steps "w": "arrow").
## Flies straight along the aim on the 3/4 ground plane at shoulder height, and lands through the hero's own
## hit_area (so hit feel, landed_hit, hit-stop and the calm-wild "finish it" rule are the same as a swing).
## Position = ground point; `z` = height above the ground (drawn as a y offset), like Projectile.

var hero: Node2D
var vel := Vector2.ZERO
var z := 22.0
var life := 0.6
var mult := 1.0
var _t := 0.0
var _done := false


func setup(h: Node2D, pos: Vector2, dir: Vector2, speed: float, range_px: float, p_mult: float) -> void:
	hero = h
	position = pos
	vel = Vector2(dir.x, dir.y * 0.85).normalized() * speed
	life = maxf(0.1, range_px / maxf(1.0, speed))
	mult = p_mult
	z_index = 2


func _physics_process(delta: float) -> void:
	if _done:
		return
	_t += delta
	position += vel * delta
	life -= delta
	if not is_instance_valid(hero):
		queue_free()
		return
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var en := e as Node2D
		if en == null or not en.has_method("receive_attack") or not en.visible:
			continue
		if absf(en.global_position.x - global_position.x) < 11.0 and absf(en.global_position.y - global_position.y) < 9.0:
			hero.call("hit_area", en.global_position, 6.0, 6.0, hero.get("attack_move"), "slash", mult)
			FX.hit_sparks(get_parent(), global_position + Vector2(0, -z), "slash")
			_done = true
			queue_free()
			return
	if life <= 0.0:
		FX.poof(get_parent(), global_position + Vector2(0, -z * 0.5))
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var n := vel.normalized()
	var p := Vector2(0, -z)
	var tail := p - n * 14.0
	var perp := n.orthogonal()
	# a short motion streak, the wooden shaft, the steel head and the fletching
	draw_line(tail - n * 10.0, tail, Color(1.0, 0.95, 0.85, 0.25), 1.0)
	draw_line(tail, p, Color("8a5a32"), 2.0)
	draw_line(tail, p, Color("c89058"), 1.0)
	draw_colored_polygon(PackedVector2Array([p + n * 4.0, p + perp * 2.0, p - perp * 2.0]), Color("e8eef8"))
	draw_line(tail, tail - n * 3.0 + perp * 2.5, Color("f4ecd8"), 1.0)
	draw_line(tail, tail - n * 3.0 - perp * 2.5, Color("e8503c"), 1.0)
	draw_circle(Vector2.ZERO, 1.5, Color(0.1, 0.05, 0.16, 0.25))
