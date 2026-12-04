class_name SkillZone
extends Node2D
## A placed class-skill zone (v0.3 placeholder effects, readable and simple). `effect` from SkillData:
##   slow     Brush Line: wild Popples inside move at 45%
##   rain     Rain Bell: slows wilds inside and heals Water Popples out with you
##   heal     Hang Lantern, Wellspring: heals you and your Popples while you stand inside
##   aura     Banner Plant, Raft Drop: you take less damage inside (x amount) and Popples never refuse
##   trap     Spring Trap: the first wild to step in is hit and launched; then it's gone
##   wall     Plank Wall: wild Popples can't walk through (pushed back out)
##   decoy    Wind-up Helper: wild Popples nearby stop to watch the doll
##   damage   Thousand Charms: hits everything inside every 0.4 s
##   strikes  Thunder Drum: `amount` lightning strikes at random points inside

var sd: SkillData
var move: MoveData
var stats: Stats
var level := 5
var hero: Node2D
var radius := 40.0
var life := 4.0
var _t := 0.0
var _tick := 0.0
var _strikes_left := 0
var _hit: Dictionary = {}


func setup(p_sd: SkillData, p_move: MoveData, p_stats: Stats, p_level: int, p_hero: Node2D) -> void:
	sd = p_sd
	move = p_move
	stats = p_stats
	level = p_level
	hero = p_hero
	radius = maxf(14.0, sd.range_px)
	life = maxf(0.5, sd.duration)
	_strikes_left = int(sd.amount) if sd.effect == "strikes" else 0
	z_index = 0


func _ready() -> void:
	SkillFX.spawn(get_parent(), "ring", global_position, {"life": 0.35, "r0": 4.0, "r1": radius, "color": sd.icon_color})


func _inside(n: Node2D, r: float = radius) -> bool:
	var d := n.global_position - global_position
	return (d.x * d.x) / (r * r) + (d.y * d.y) / (r * r * 0.49) <= 1.0


func _enemies() -> Array:
	return get_tree().get_nodes_in_group(&"enemies").filter(func(e: Node) -> bool: return _inside(e as Node2D))


func _physics_process(delta: float) -> void:
	_t += delta
	_tick -= delta
	queue_redraw()
	if _t >= life:
		queue_free()
		return
	var tick := _tick <= 0.0
	if tick:
		_tick = 0.4 if sd.effect in ["damage", "strikes"] else 0.25
	match sd.effect:
		"slow", "rain":
			for e in _enemies():
				if e.has_method("slow"):
					e.slow(0.3)
			if sd.effect == "rain" and tick and is_instance_valid(hero) and _inside(hero, radius * 2.0):
				for p in Game.party.team:
					if PoppleAffinity.primary_element(p.species) == Elements.Type.WATER:
						p.hp = mini(p.max_hp(), p.hp + maxi(1, int(round(p.max_hp() * sd.amount * 0.25))))
		"heal":
			if tick and is_instance_valid(hero) and _inside(hero):
				var h := hero as Hero
				h.hp = mini(h.max_hp, h.hp + maxi(1, int(round(h.max_hp * sd.amount * 0.25))))
				for p in Game.party.team:
					p.hp = mini(p.max_hp(), p.hp + maxi(1, int(round(p.max_hp() * sd.amount * 0.25))))
		"aura":
			if is_instance_valid(hero) and _inside(hero):
				(hero as Hero).aura_t = 0.3
				(hero as Hero).aura_mult = sd.amount
				Game.no_refuse_t = maxf(Game.no_refuse_t, 0.3)
		"trap":
			for e in _enemies():
				e.receive_attack(move, stats, level, global_position, "slash")
				if e.has_method("push"):
					e.push(((e as Node2D).global_position - global_position).normalized() * sd.amount * 3.0)
				SkillFX.spawn(get_parent(), "burst", global_position + Vector2(0, -4), {"life": 0.4, "r0": 4.0, "r1": 20.0, "color": sd.icon_color})
				queue_free()
				return
		"wall":
			for e in _enemies():
				if e.has_method("push"):
					e.push(((e as Node2D).global_position - global_position).normalized() * 160.0)
		"decoy":
			for e in _enemies():
				if e.has_method("root"):
					e.root(0.3)
		"damage":
			if tick:
				for e in _enemies():
					e.receive_attack(move, stats, level, global_position, "spark")
				SkillFX.spawn(get_parent(), "spark", global_position + Vector2(randf_range(-radius, radius) * 0.7, randf_range(-radius, radius) * 0.35 - 8), {"life": 0.3, "color": sd.icon_color})
		"strikes":
			if tick and _strikes_left > 0:
				_strikes_left -= 1
				var p := global_position + Vector2(randf_range(-1, 1) * radius * 0.7, randf_range(-1, 1) * radius * 0.35)
				SkillFX.spawn(get_parent(), "spark", p + Vector2(0, -10), {"life": 0.35, "color": sd.icon_color})
				SkillFX.spawn(get_parent(), "ring", p, {"life": 0.3, "r0": 2.0, "r1": 16.0, "color": sd.icon_color})
				for e in get_tree().get_nodes_in_group(&"enemies"):
					if (e as Node2D).global_position.distance_to(p) < 22.0:
						e.receive_attack(move, stats, level, p, "spark")


func _draw() -> void:
	if sd == null:
		return
	var fade := clampf((life - _t) / 0.4, 0.0, 1.0)
	var c := Color(sd.icon_color, 0.16 * fade)
	var pts := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		pts.append(Vector2(cos(a) * radius, sin(a) * radius * 0.7).round())
	draw_colored_polygon(pts, c)
	var dash := int(_t * 8.0)
	for i in 24:
		if (i + dash) % 3 != 0:
			draw_line(pts[i], pts[(i + 1) % 24], Color(sd.icon_color, 0.7 * fade), 1.0)
	# a small marker so each zone reads: a post (banner, lantern, doll, trap), or nothing for fields
	match sd.effect:
		"aura", "heal", "decoy":
			draw_rect(Rect2(-1, -14, 2, 14), Color(UITheme.INK, fade))
			draw_rect(Rect2(-1, -14, 6 if sd.effect == "aura" else 3, 4 if sd.effect == "aura" else 3), Color(sd.icon_color, fade))
		"trap", "wall":
			draw_rect(Rect2(-radius * 0.5, -3, radius, 3), Color(sd.icon_color.darkened(0.3), fade))
			draw_rect(Rect2(-radius * 0.5, -3, radius, 1), Color(sd.icon_color.lightened(0.3), fade))
