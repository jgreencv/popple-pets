class_name SwordTrail
extends Node2D
## v0.6 live combat: a cyan-white additive ribbon behind the blade. Two modes:
##  - "arc": the tip sweeps an arc around the hero's chest (basic chain steps, Drawing Cut), following the hero
##    as it lunges, so the ribbon smears forward with the step.
##  - "follow": the tip rides a point ahead of the hero (Iron Lunge, Dash Strike), leaving a straight streak.
## Points are snapped to whole world units so the ribbon stays crisp next to the pixel art. Runs on scaled time,
## so it freezes during hit-stop.

const COL_CORE := Color(1.0, 1.0, 1.0)
const COL_EDGE := Color(0.55, 0.92, 1.0)

var hero: Node2D
var mode := "arc"
var dir := Vector2.RIGHT
var a0 := -1.2  ## arc start, radians relative to dir
var a1 := 1.1  ## arc end
var sweep_time := 0.1
var delay := 0.0
var radius := 20.0
var chest := Vector2(0, -18)
var width := 4.0
var fade := 0.16  ## how long a point lives
var rise := false  ## the rising slash: the arc climbs (y lifts as it sweeps)
var follow_time := 0.2
var behind := false  ## swings facing away (north): drawn in the actors layer just behind the hero (y-sorted)
var _t := 0.0
var _pts: Array = []  ## [{p: Vector2, age: float}]


static func _host(parent: Node) -> Node:
	return FX.overlay if is_instance_valid(FX.overlay) else parent


## An arc ribbon for a swing. opts: a0, a1, time, delay, radius, width, rise.
static func arc(parent: Node, h: Node2D, d: Vector2, opts := {}) -> SwordTrail:
	var s := SwordTrail.new()
	s.hero = h
	s.mode = "arc"
	s.dir = d.normalized() if d != Vector2.ZERO else Vector2.RIGHT
	s.a0 = float(opts.get("a0", -1.2))
	s.a1 = float(opts.get("a1", 1.1))
	s.sweep_time = float(opts.get("time", 0.1))
	s.delay = float(opts.get("delay", 0.0))
	s.radius = float(opts.get("radius", 20.0))
	s.width = float(opts.get("width", 4.0))
	s.rise = bool(opts.get("rise", false))
	# v0.6.3 race sprites: a taller / smaller final race body swings around its own chest (1.0 for every other set)
	var bk := HeroVisual.body_scale(h.get("visual") as SpriteSet) if h != null else 1.0
	s.chest *= bk
	s.radius *= sqrt(bk)
	# end v0.6.3 race sprites
	s.behind = s.dir.y < -0.45
	s.z_index = 35
	if s.behind:
		s.z_index = 0
		parent.add_child(s)
		s.global_position = h.global_position + Vector2(0, -1)
	else:
		_host(parent).add_child(s)
	return s


## A straight streak riding ahead of the hero for `time` seconds (dashes).
static func follow(parent: Node, h: Node2D, d: Vector2, time: float, opts := {}) -> SwordTrail:
	var s := SwordTrail.new()
	s.hero = h
	s.mode = "follow"
	s.dir = d.normalized() if d != Vector2.ZERO else Vector2.RIGHT
	s.follow_time = time
	s.width = float(opts.get("width", 5.0))
	s.fade = float(opts.get("fade", 0.14))
	s.z_index = 35
	_host(parent).add_child(s)
	return s


func _ready() -> void:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = m


func _tip() -> Vector2:
	var base := hero.global_position if is_instance_valid(hero) else Vector2.ZERO
	if mode == "follow":
		return base + Vector2(dir.x * 14.0, dir.y * 10.0) + chest * 0.8
	var k := clampf((_t - delay) / maxf(0.01, sweep_time), 0.0, 1.0)
	k = 1.0 - (1.0 - k) * (1.0 - k)  # ease out: fast start, like the blade
	var a := lerpf(a0, a1, k)
	var v := dir.rotated(a) * radius
	v.y *= 0.62  # flatten onto the 3/4 view
	var lift := (-10.0 * k) if rise else 0.0
	return base + chest + v + Vector2(0, lift)


func _process(delta: float) -> void:
	_t += delta
	if behind and is_instance_valid(hero):
		global_position = hero.global_position + Vector2(0, -1)  # y-sort: just behind the hero
	for p in _pts:
		p["age"] += delta
	while not _pts.is_empty() and float(_pts[0]["age"]) > fade:
		_pts.pop_front()
	var active := (_t >= delay and _t <= delay + sweep_time + 0.01) if mode == "arc" else (_t <= follow_time)
	if active and is_instance_valid(hero):
		var p := _tip().round()
		if _pts.is_empty() or (_pts[-1]["p"] as Vector2).distance_to(p) >= 1.0:
			_pts.append({"p": p, "age": 0.0})
	elif _pts.is_empty() and _t > delay:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var n := _pts.size()
	if n < 2:
		return
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var cols := PackedColorArray()
	for i in n:
		var p: Vector2 = _pts[i]["p"]
		var nxt: Vector2 = _pts[mini(i + 1, n - 1)]["p"]
		var prv: Vector2 = _pts[maxi(i - 1, 0)]["p"]
		var tan := (nxt - prv).normalized()
		var nrm := Vector2(-tan.y, tan.x)
		var life := 1.0 - clampf(float(_pts[i]["age"]) / fade, 0.0, 1.0)
		var along := float(i) / float(n - 1)  # 0 = tail, 1 = head
		var w := width * life * (0.35 + 0.65 * along) * 0.5
		var lp := p - global_position
		left.append((lp + nrm * w).round())
		right.append((lp - nrm * w).round())
		cols.append(Color(COL_EDGE.lerp(COL_CORE, along), life * (0.25 + 0.7 * along)))
	for i in n - 1:
		var quad := PackedVector2Array([left[i], left[i + 1], right[i + 1], right[i]])
		var qc := PackedColorArray([cols[i], cols[i + 1], cols[i + 1], cols[i]])
		if Geometry2D.triangulate_polygon(quad).size() >= 3:
			draw_polygon(quad, qc)
	# a 1 px white core line for the newest half
	for i in range(n / 2, n - 1):
		var a := float(_pts[i]["age"])
		draw_line((_pts[i]["p"] as Vector2) - global_position, (_pts[i + 1]["p"] as Vector2) - global_position, Color(1, 1, 1, 0.8 * (1.0 - a / fade)), 1.0)
