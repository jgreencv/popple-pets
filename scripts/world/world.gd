extends Node2D
## Suiren docks runtime: spawns the hero, the party trail and the wild Popples, wires the dojo gate, camera, HUD,
## touch overlay, menus (Tab Scroll, I bag, Esc pause) and the Light Contract (Space near a downed Popple).
## Ticks bond, Essence and region exploration. The map itself (tiles, props, lights) is data in suiren_docks.tscn.

const HUD_SCENE := preload("res://scenes/ui/hud.tscn")
const TOUCH_SCENE := preload("res://scenes/ui/touch_controls.tscn")
const FOLLOW_DISTS := [30.0, 54.0, 78.0]

var hero: Hero
var companions: Array[Companion] = []
var trail := Trail.new()
var hud: CanvasLayer
var menus: GameMenu
var contract: ContractPanel
var _gate_armed := false
var _t := 0.0
var _boat_base: Dictionary = {}
var _respawns: Array = []  ## [{t, species, pos}]

@onready var actors: Node2D = $Actors


func _ready() -> void:
	var fx_layer := CanvasLayer.new()
	fx_layer.name = "FXOverlay"
	fx_layer.layer = 5
	fx_layer.follow_viewport_enabled = true
	add_child(fx_layer)
	FX.overlay = fx_layer
	Game.current_scene = Game.WORLD_SCENE
	var url_hero := Game.url_param("hero")
	if (url_hero == "boy" or url_hero == "girl") and not Game.has_world_pos:
		Game.choose_hero(url_hero)
	var spawn: Vector2 = Game.world_pos if Game.has_world_pos else ($PlayerSpawn as Marker2D).position
	var url_spawn := Game.url_param("spawn")  # web test hook: ?spawn=620,900
	if url_spawn.contains(",") and not Game.returning_from_battle and not Game.url_spawn_used:
		Game.url_spawn_used = true  # once per page load
		spawn = Vector2(float(url_spawn.get_slice(",", 0)), float(url_spawn.get_slice(",", 1)))
	hero = Hero.new()
	hero.name = "Hero"
	hero.hero_id = Game.hero
	hero.position = spawn
	actors.add_child(hero)
	# a faint lantern the hero carries, so characters stay readable at dusk (style bible 6, readability floor)
	var carry := PointLight2D.new()
	carry.texture = load("res://assets/tiles/lantern_glow.tres")
	carry.texture_scale = 1.0
	carry.energy = 0.75
	carry.color = Color("ffd9a8")
	carry.position = Vector2(0, -16)
	hero.add_child(carry)
	trail.reset(spawn)
	_spawn_companions(spawn)
	for m in $WildSpawns.get_children():
		_spawn_wild(m.get_meta(&"species", &"ripplet"), (m as Marker2D).position)
	var cam := Camera2D.new()
	cam.name = "Camera"
	var size: Vector2 = get_meta(&"map_size", Vector2(1920, 1152))
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = int(size.x)
	cam.limit_bottom = int(size.y)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 8.0
	cam.offset = Vector2(0, -16)
	hero.add_child(cam)
	cam.make_current()
	_setup_exploration(size)
	hud = HUD_SCENE.instantiate()
	add_child(hud)
	hud.call(&"bind", hero)
	var touch := TOUCH_SCENE.instantiate()
	add_child(touch)
	touch.call(&"bind", hero)
	menus = GameMenu.new()
	add_child(menus)
	menus.closed.connect(_on_menu_closed)
	contract = ContractPanel.new()
	add_child(contract)
	contract.finished.connect(_on_contract_finished)
	$DojoGate.body_entered.connect(_on_gate)
	for b in get_tree().get_nodes_in_group(&"boats"):
		_boat_base[b] = (b as Node2D).position
	_gate_armed = hero.position.distance_to($DojoGate.position) > 48.0
	if Game.returning_from_battle:
		Game.returning_from_battle = false
		if Game.left_dojo:
			Game.left_dojo = false
			Events.toast.emit("Kaito: come back when you are ready.")
		else:
			Events.toast.emit("You won the Tide Dojo trial!" if Game.last_battle_won else "Kaito bows. Train and try again.")
	else:
		Events.toast.emit("Suiren docks at dusk")
	Events.levelups_ready.emit.call_deferred()


func _exit_tree() -> void:
	FX.overlay = null


func _spawn_companions(at: Vector2) -> void:
	for c in companions:
		if is_instance_valid(c):
			c.queue_free()
	companions.clear()
	var team := Game.party.team
	for i in team.size():
		var p: Popple = team[i]
		var c := Companion.new()
		c.species_id = p.species.id
		c.popple = p
		c.trail = trail
		c.trail_distance = FOLLOW_DISTS[mini(i, FOLLOW_DISTS.size() - 1)]
		c.position = at + Vector2(-c.trail_distance, 0)
		actors.add_child(c)
		companions.append(c)


## Call Home swapped the lead Popple: re-spawn the followers around the hero.
func respawn_companions() -> void:
	_spawn_companions(hero.global_position)


func _spawn_wild(species: StringName, pos: Vector2) -> void:
	var w := WildPopple.new()
	w.species_id = species
	w.level = 3
	w.tint = Color(0.62, 0.84, 1.0)  # used only if the species has no sheet (placeholder recolour)
	w.position = pos
	w.set_meta(&"home", pos)
	w.slipped_away.connect(_on_wild_gone)
	actors.add_child(w)


func _on_wild_gone(w: WildPopple) -> void:
	_respawns.append({"t": Contract.CAPTURE["respawn_time"], "species": w.species_id, "pos": w.get_meta(&"home", w.global_position)})


## Walkable = any Ground tile (32 px) that isn't covered by a prop's collision (approximated by Ground cells).
func _setup_exploration(size: Vector2) -> void:
	var ground := $Ground as TileMapLayer
	var tile := 32
	var w := int(size.x) / tile
	var h := int(size.y) / tile
	var walk := PackedByteArray()
	walk.resize(w * h)
	for c in ground.get_used_cells():
		if c.x >= 0 and c.y >= 0 and c.x < w and c.y < h:
			walk[c.y * w + c.x] = 1
	Game.exploration.setup(w, h, walk, tile)


func _physics_process(delta: float) -> void:
	_t += delta
	trail.push(hero.global_position)
	Game.tick_bond(delta)
	Game.exploration.visit(hero.global_position.x, hero.global_position.y)
	if not hero.input_locked:
		if Input.is_action_just_pressed(&"pets"):
			pets_attack()
		elif Input.is_action_just_pressed(&"interact"):
			_interact()
		elif Input.is_action_just_pressed(&"scroll"):
			_open_menu("scroll")
		elif Input.is_action_just_pressed(&"bag"):
			_open_menu("bag")
		elif Input.is_action_just_pressed(&"pause"):
			_open_menu("pause")
	if not _gate_armed and hero.position.distance_to($DojoGate.position) > 48.0 and Game.gate_cooldown <= 0.0:
		_gate_armed = true
	for r in _respawns.duplicate():
		r["t"] -= delta
		if r["t"] <= 0.0:
			_respawns.erase(r)
			_spawn_wild(r["species"], r["pos"])
	for b in _boat_base:
		(b as Node2D).position = _boat_base[b] + Vector2(0, round(sin(_t * 1.6 + (b as Node2D).position.x) * 1.0))
	for l in get_tree().get_nodes_in_group(&"lanterns"):
		var pl := l as PointLight2D
		if not pl.has_meta(&"base"):
			pl.set_meta(&"base", pl.energy)
		pl.energy = float(pl.get_meta(&"base")) * (0.94 + 0.06 * sin(_t * 7.0 + pl.global_position.x * 0.1))


func _open_menu(mode: String) -> void:
	hero.input_locked = true
	menus.open(mode)


func _unlock_soon() -> void:
	# let the key that closed a menu go before the field reads input again
	await get_tree().create_timer(0.15).timeout
	hero.input_locked = false


func _on_menu_closed() -> void:
	_unlock_soon()
	# the Scroll's Bond tab may have changed who is out: re-spawn the followers
	var ids: Array = companions.map(func(c: Companion) -> int: return c.popple.uid if c.popple else -1)
	var now: Array = Game.party.team.map(func(p: Popple) -> int: return p.uid)
	if ids != now:
		_spawn_companions(hero.global_position)
	hero.refresh_stats_if_needed()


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
	var refused: PackedStringArray = []
	for i in companions.size():
		if not companions[i].command_attack(best, side if i % 2 == 0 else -side, 0.18 * i) and companions[i].state == Companion.State.FOLLOW:
			refused.append(companions[i].popple.display_name() if companions[i].popple else "Popple")
	if refused.is_empty():
		Events.toast.emit("Go, Popples!")
	else:
		Events.toast.emit("%s ignored you (low bond)" % ", ".join(refused))


func downed_near() -> WildPopple:
	var best: WildPopple = null
	var bd: float = Contract.CAPTURE["interact_range"] + 8.0
	for w in get_tree().get_nodes_in_group(&"wilds"):
		var wp := w as WildPopple
		if wp.downed and not wp.in_contract:
			var d := wp.global_position.distance_to(hero.global_position)
			if d <= bd:
				bd = d
				best = wp
	return best


func _interact() -> void:
	var w := downed_near()
	if w == null:
		return
	hero.input_locked = true
	w.in_contract = true
	contract.open(w)


func _on_contract_finished(w: WildPopple, ok: bool, attempted: bool) -> void:
	_unlock_soon()
	if not is_instance_valid(w):
		return
	if not attempted:
		w.in_contract = false
		return
	w.contract_result(ok)
	if ok:
		_spawn_companions(hero.global_position)
		_respawns.append({"t": Contract.CAPTURE["respawn_time"] * 2.0, "species": w.species_id, "pos": w.get_meta(&"home", w.global_position)})


func _on_gate(body: Node) -> void:
	if body == hero and _gate_armed and Game.gate_cooldown <= 0.0:
		_gate_armed = false
		save_snapshot()
		Game.start_battle($DojoGate.get_meta(&"encounter", &"dojo_trial_1"), $DojoGate.position + Vector2(0, 40))


## Called by Game.save_game(): store where the hero stands and their HP.
func save_snapshot() -> void:
	if hero == null:
		return
	if not Game.returning_from_battle:
		Game.world_pos = hero.global_position
	Game.has_world_pos = true
	Game.hero_hp = hero.hp
