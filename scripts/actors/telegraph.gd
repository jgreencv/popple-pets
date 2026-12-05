class_name Telegraph
extends Node2D
## v0.6 live combat: a ground decal that warns of an enemy attack (circle / fan / line). The fill grows from the
## origin until the commit, then the shape flashes and fades. Drawn with _draw only (no lights: lighting is its
## own farm). Lives on the ground (above the tile layers, below every actor). Group "telegraphs": followers read
## it to hop out. `contains(p)` uses the same shape math as the hit test, so outside the shape you are never hit.

const COL := Color("ff3a20")
const COL_EDGE := Color("ffe0c8")

var shape := "circle"
var dir := Vector2.RIGHT
var dims: Dictionary = {}
var windup := 0.35
var hold := 0.0  ## seconds to stay full after the commit (Bind Shot: while the shot travels)
var color := COL
var t := 0.0
var committed := false
var _flash := 0.0
var _gone := false


## Places a telegraph on the ground of the world that holds `actor_parent` (an Actors node or the world).
static func spawn(actor_parent: Node, p_shape: String, origin: Vector2, p_dir: Vector2, p_dims: Dictionary, p_windup: float, p_color: Color = COL) -> Telegraph:
	var tg := Telegraph.new()
	tg.shape = p_shape
	tg.dir = p_dir.normalized() if p_dir != Vector2.ZERO else Vector2.RIGHT
	tg.dims = p_dims
	tg.windup = p_windup
	tg.color = p_color
	tg.position = origin
	var host := actor_parent
	if host.name == &"Actors" and host.get_parent() != null:
		host = host.get_parent()
		host.add_child(tg)
		host.move_child(tg, actor_parent.get_index())  # flat on the ground, under the y-sorted actors
	else:
		tg.z_index = -1
		host.add_child(tg)
	return tg


func _ready() -> void:
	add_to_group(&"telegraphs")


func contains(p: Vector2) -> bool:
	return CombatFeel.in_shape(shape, global_position, dir, dims, p)


## Push that takes `p` out of the shape (zero if outside).
func escape_from(p: Vector2) -> Vector2:
	return CombatFeel.escape(shape, global_position, dir, dims, p)


func is_live() -> bool:
	return not _gone


## The attack lands now: flash, then fade (after `hold` seconds when set).
func commit() -> void:
	if committed:
		return
	committed = true
	t = maxf(t, windup)
	_flash = 1.0
	if hold <= 0.0:
		_fade(0.18)


## The attacker was interrupted (staggered, downed): fade quickly without a flash.
func cancel() -> void:
	_fade(0.1)


func finish() -> void:
	_fade(0.15)


func _fade(time: float) -> void:
	if _gone:
		return
	_gone = true
	remove_from_group(&"telegraphs")
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, time)
	tw.tween_callback(queue_free)


func _process(delta: float) -> void:
	t += delta
	_flash = maxf(0.0, _flash - delta * 6.0)
	if committed and hold > 0.0 and not _gone:
		hold -= delta
		if hold <= 0.0:
			_fade(0.15)
	queue_redraw()


func _draw() -> void:
	var f := 1.0 if committed else CombatFeel.fill(t, windup)
	var pulse := 0.5 + 0.5 * sin(t * 22.0)
	var base := Color(color.r, color.g, color.b, 0.26 + 0.08 * pulse)
	var fillc := Color(color.r, color.g, color.b, 0.5 + 0.2 * f)
	var edge := Color(COL_EDGE.r, COL_EDGE.g, COL_EDGE.b, 0.7 + 0.3 * f)
	if _flash > 0.0:
		fillc = fillc.lerp(Color(1, 0.97, 0.9, 0.9), _flash)
		edge = edge.lerp(Color.WHITE, _flash)

	match shape:
		"circle":
			var r := CombatFeel.num(dims, "radius", 20.0)
			draw_circle(Vector2.ZERO, r, base)
			draw_circle(Vector2.ZERO, r * f, fillc)
			draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, edge, 1.0)
		"fan":
			var r := CombatFeel.num(dims, "radius", 30.0)
			var half := deg_to_rad(CombatFeel.num(dims, "angle", 90.0)) * 0.5
			var a0 := dir.angle() - half
			draw_colored_polygon(_fan_pts(r, a0, half * 2.0), base)
			if f > 0.02:
				draw_colored_polygon(_fan_pts(r * f, a0, half * 2.0), fillc)
			draw_polyline(_fan_outline(r, a0, half * 2.0), edge, 1.0)
		"line":
			var l := CombatFeel.num(dims, "length", 40.0)
			var w := CombatFeel.num(dims, "width", 12.0)
			var n := dir.orthogonal() * w * 0.5
			draw_colored_polygon(PackedVector2Array([n, n + dir * l, -n + dir * l, -n]), base)
			if f > 0.02:
				draw_colored_polygon(PackedVector2Array([n, n + dir * l * f, -n + dir * l * f, -n]), fillc)
			draw_polyline(PackedVector2Array([n, n + dir * l, -n + dir * l, -n, n]), edge, 1.0)
			# chevrons along the line show the direction
			for i in 3:
				var c := dir * l * (0.3 + 0.25 * i)
				var w2 := w * 0.3
				draw_polyline(PackedVector2Array([c - dir * 3 + dir.orthogonal() * w2, c, c - dir * 3 - dir.orthogonal() * w2]), edge, 1.0)


func _fan_pts(r: float, a0: float, span: float) -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2.ZERO])
	var steps := 14
	for i in steps + 1:
		var a := a0 + span * i / steps
		pts.append(Vector2(cos(a), sin(a)) * r)
	return pts


func _fan_outline(r: float, a0: float, span: float) -> PackedVector2Array:
	var pts := _fan_pts(r, a0, span)
	pts.append(Vector2.ZERO)
	return pts
