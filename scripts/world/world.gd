extends Node2D
## Suiren docks runtime: spawns the hero, the party trail and the wild Popples, wires the dojo gate,
## camera, HUD and touch overlay. The map itself (tiles, props, lights) is data in suiren_docks.tscn.

const HUD_SCENE := preload("res://scenes/ui/hud.tscn")
const TOUCH_SCENE := preload("res://scenes/ui/touch_controls.tscn")

var hero: Hero
var companions: Array[Companion] = []
var trail := Trail.new()
var _gate_armed := false
var _t := 0.0
var _boat_base: Dictionary = {}

@onready var actors: Node2D = $Actors


func _ready() -> void:
	var fx_layer := CanvasLayer.new()
	fx_layer.name = "FXOverlay"
	fx_layer.layer = 5
	fx_layer.follow_viewport_enabled = true
	add_child(fx_layer)
	FX.overlay = fx_layer
	var url_hero := Game.url_param("hero")
	if url_hero == "boy" or url_hero == "girl":
		Game.choose_hero(url_hero)
	var spawn: Vector2 = Game.world_return_pos if Game.has_return_pos else ($PlayerSpawn as Marker2D).position
	var url_spawn := Game.url_param("spawn")  # web test hook: ?spawn=620,900
	if url_spawn.contains(","):
		spawn = Vector2(float(url_spawn.get_slice(",", 0)), float(url_spawn.get_slice(",", 1)))
	hero = Hero.new()
	hero.name = "Hero"
	hero.hero_id = Game.hero
	hero.position = spawn
	actors.add_child(hero)
	# a faint lantern the hero carries, so characters stay readable at dusk (style bible 6, readability floor)
	var carry := PointLight2D.new()
	carry.texture = load("res://assets/tiles/lantern_glow.tres")
	carry.texture_scale = 1.1
	carry.energy = 0.75
	carry.color = Color("ffd9a8")
	carry.position = Vector2(0, -20)
	hero.add_child(carry)
	trail.reset(spawn)
	var dists := [36.0, 64.0]
	for i in Game.party.team.size():
		var p: Popple = Game.party.team[i]
		var c := Companion.new()
		c.species_id = p.species.id
		c.popple = p
		c.trail = trail
		c.trail_distance = dists[mini(i, dists.size() - 1)]
		c.position = spawn + Vector2(-c.trail_distance, 0)
		actors.add_child(c)
		companions.append(c)
	for m in $WildSpawns.get_children():
		var sp: StringName = m.get_meta(&"species", &"ripplet")
		var w := WildPopple.new()
		w.species_id = sp
		w.level = 3
		w.tint = Color(0.62, 0.84, 1.0)  # used only if the species has no sheet (placeholder recolour)
		w.position = (m as Marker2D).position
		actors.add_child(w)
	var cam := Camera2D.new()
	cam.name = "Camera"
	var size: Vector2 = get_meta(&"map_size", Vector2(1920, 1152))
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = int(size.x)
	cam.limit_bottom = int(size.y)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 7.0
	cam.offset = Vector2(0, -20)
	hero.add_child(cam)
	cam.make_current()
	var hud := HUD_SCENE.instantiate()
	add_child(hud)
	hud.call(&"bind", hero)
	var touch := TOUCH_SCENE.instantiate()
	add_child(touch)
	touch.call(&"bind", hero)
	$DojoGate.body_entered.connect(_on_gate)
	for b in get_tree().get_nodes_in_group(&"boats"):
		_boat_base[b] = (b as Node2D).position
	# arm the gate only once the hero has stepped away from it (returning from a battle lands near it)
	_gate_armed = hero.position.distance_to($DojoGate.position) > 48.0
	if Game.has_return_pos:
		Events.toast.emit("You won the trial!" if Game.last_battle_won else "The trainer bows. Train and try again.")
	else:
		Events.toast.emit("Suiren docks at dusk")


func _exit_tree() -> void:
	FX.overlay = null


func _physics_process(delta: float) -> void:
	_t += delta
	trail.push(hero.global_position)
	if Input.is_action_just_pressed(&"pets"):
		pets_attack()
	if not _gate_armed and hero.position.distance_to($DojoGate.position) > 48.0:
		_gate_armed = true
	for b in _boat_base:
		(b as Node2D).position = _boat_base[b] + Vector2(0, round(sin(_t * 1.6 + (b as Node2D).position.x) * 1.0))
	for l in get_tree().get_nodes_in_group(&"lanterns"):
		var pl := l as PointLight2D
		if not pl.has_meta(&"base"):
			pl.set_meta(&"base", pl.energy)
		pl.energy = float(pl.get_meta(&"base")) * (0.94 + 0.06 * sin(_t * 7.0 + pl.global_position.x * 0.1))


func pets_attack() -> void:
	var best: Node2D = null
	var bd := 1e9
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var d := (e as Node2D).global_position.distance_to(hero.global_position)
		if d < bd:
			bd = d
			best = e
	if best == null or bd > 260.0:
		Events.toast.emit("No wild Popples nearby")
		return
	var side := -1 if hero.global_position.x < best.global_position.x else 1
	for i in companions.size():
		companions[i].command_attack(best, side if i == 0 else -side, 0.18 * i)
	Events.toast.emit("Go, pets!")


func _on_gate(body: Node) -> void:
	if body == hero and _gate_armed:
		_gate_armed = false
		Game.start_battle($DojoGate.get_meta(&"encounter", &"dojo_trial_1"), $DojoGate.position + Vector2(0, 40))
