class_name HitFX
extends Node2D
## v0.6 live combat feedback drawn in code (no new art): directional hit streaks on a landed swing, the perfect
## dodge burst, and the shared time-scale helper used for hit-stop and slow-mo (the newest request wins, and the
## restore runs on a real-time timer so it never leaks when the hero is freed mid-stop).

const COL_HIT := Color(1.0, 0.96, 0.84)
const COL_CYAN := Color(0.72, 0.96, 1.0)

static var _ts_token := 0

var kind := "streaks"
var dir := Vector2.RIGHT
var life := 0.18
var heavy := false
var color := COL_HIT
var _t := 0.0
var _seed := 0


## Engine.time_scale = `scale` for `real_secs` real seconds, then back to 1 (unless a newer request took over).
static func time_scale(tree: SceneTree, scale: float, real_secs: float) -> void:
	if tree == null or real_secs <= 0.0:
		return
	_ts_token += 1
	var tok := _ts_token
	Engine.time_scale = scale
	tree.create_timer(real_secs, true, false, true).timeout.connect(HitFX._ts_restore.bind(tok))


static func _ts_restore(tok: int) -> void:
	if tok == _ts_token:
		Engine.time_scale = 1.0


static func _host(parent: Node) -> Node:
	return FX.overlay if is_instance_valid(FX.overlay) else parent


## Speed streaks bursting from `pos` along `d` (the swing's push direction). Heavy hits are longer and wider.
static func streaks(parent: Node, pos: Vector2, d: Vector2, is_heavy := false) -> HitFX:
	var n := HitFX.new()
	n.kind = "streaks"
	n.dir = d.normalized() if d != Vector2.ZERO else Vector2.RIGHT
	n.heavy = is_heavy
	n.life = 0.2 if is_heavy else 0.14
	n.position = pos.round()
	n.z_index = 40
	n._seed = randi()
	_host(parent).add_child(n)
	return n


## Perfect dodge: a cyan-white ring and radial rays around the hero, plus a quick white flash ring.
static func perfect_burst(parent: Node, pos: Vector2) -> HitFX:
	var n := HitFX.new()
	n.kind = "perfect"
	n.life = 0.45
	n.color = COL_CYAN
	n.position = pos.round()
	n.z_index = 40
	n._seed = randi()
	_host(parent).add_child(n)
	return n


func _ready() -> void:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = m


func _process(delta: float) -> void:
	_t += delta  # scaled time: freezes during hit-stop like everything else
	if _t >= life:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k := clampf(_t / life, 0.0, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	if kind == "streaks":
		var count := 6 if heavy else 4
		var base_len := 16.0 if heavy else 11.0
		for i in count:
			var spread := rng.randf_range(-0.55, 0.55)
			var d := dir.rotated(spread)
			var start := d * (3.0 + 10.0 * k) + Vector2(0, rng.randf_range(-3.0, 3.0))
			var ln := base_len * (1.0 - k) * rng.randf_range(0.6, 1.0)
			var a := (1.0 - k) * 0.95
			var w := 1.0 if (i % 2 == 1 or not heavy) else 2.0
			draw_line(start.round(), (start + d * ln).round(), Color(color, a), w)
		if k < 0.35:
			draw_circle(Vector2.ZERO, (4.0 if heavy else 3.0) * (1.0 - k * 2.0), Color(1, 1, 1, 0.9))
	elif kind == "perfect":
		var r := 6.0 + 30.0 * (1.0 - pow(1.0 - k, 2.0))
		var a := 1.0 - k
		draw_arc(Vector2(0, -14), r, 0.0, TAU, 32, Color(color, a), 2.0)
		draw_arc(Vector2(0, -14), r * 0.6, 0.0, TAU, 24, Color(1, 1, 1, a * 0.7), 1.0)
		for i in 10:
			var d := Vector2.RIGHT.rotated(TAU * i / 10.0 + rng.randf_range(-0.15, 0.15))
			var p0 := Vector2(0, -14) + d * (r * 0.75)
			var p1 := Vector2(0, -14) + d * (r * 0.75 + 7.0 * (1.0 - k))
			draw_line(p0.round(), p1.round(), Color(1, 1, 1, a), 1.0)
		if k < 0.2:
			draw_circle(Vector2(0, -14), 14.0 * (1.0 - k * 5.0), Color(1, 1, 1, 0.35))
