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
var story: StoryDirector
var _gate_armed := false
var _t := 0.0
var _boat_base: Dictionary = {}
var _respawns: Array = []  ## [{t, species, pos}]
## v0.4 mounts: Kazetsuru launch tile (a raised lookout on the north boardwalk, west of the town canal).
const LAUNCH_CELL := Vector2i(26, 10)
const LAUNCH_RADIUS := 18.0
var launch_pos := Vector2.ZERO
## v0.4a crowding packs (data/combat_tuning.json "crowd"): one zone in the south meadow + F3 debug toggle.
var pack_tokens: Combo.Tokens
var _pack: Array = []
var _pack_cd := 0.0
var _shake := 0.0
var _cam: Camera2D
## Review fix (v0.5): the last walkable spot the hero stood on unmounted, so a save while riding lands on ground.
var last_ground := Vector2.INF
# --- v0.6 environment ---
var area_id := "suiren"  ## the Hunto area this world shows (area_world.gd sets it from Game.area)
var wild_levels: Dictionary = {}  ## WildSpawns marker position -> level (data-built areas); missing = 3
var area_rt: AreaRuntime  ## exits, doors, harvest nodes, decks, vistas, camera (scripts/world/area_runtime.gd)
var pack_override: Dictionary = {}  ## species / level of the area pack zone the hero stands in
# --- end v0.6 environment ---

@onready var actors: Node2D = $Actors


func _ready() -> void:
	var fx_layer := CanvasLayer.new()
	fx_layer.name = "FXOverlay"
	fx_layer.layer = 5
	fx_layer.follow_viewport_enabled = true
	add_child(fx_layer)
	FX.overlay = fx_layer
	Game.current_scene = Game.WORLD_SCENE
	Game.v06_enter_area(area_id)  # v0.6 environment: Game.area and its exploration match this world
	AreaRuntime.prepare(self)  # v0.6 environment: town_id meta and Game.town_index before anything spawns
	if Game.dream_pending != "":  # v0.5: a dojo clear (or boss) queued a Pale Keep visit
		Game.enter_dream.call_deferred()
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
	last_ground = spawn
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
	cam.offset = _cam_offset()
	hero.add_child(cam)
	cam.make_current()
	_cam = cam
	# v0.6 live-combat: wide top-down combat camera (zoom, look-ahead, pack framing) + Encounter (F9 dev patrol)
	CombatCam.attach(self, cam)
	add_child(Encounter.new())
	# end v0.6 live-combat
	# v0.6 lighting: moods, banded lantern pools, lit actors and light-aware shadows (docs/lighting/PLAN.md)
	Lighting.attach(self, &"dusk", {"camera": cam})
	Lighting.adopt_light(carry, &"carry")
	Lighting.light_actors(actors)
	_setup_launch()
	pack_tokens = Combo.Tokens.new(int(CombatTuning.section("crowd").get("tokens", 2)))
	Events.shake.connect(func(a: float) -> void: _shake = maxf(_shake, a))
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
	# v0.5 story play: Act 1 scene 1 in Suiren (the Lantern Keeper, the goal line, the scene 2 unlock)
	story = StoryDirector.attach(self, hero, area_id, ($PlayerSpawn as Marker2D).position)  # v0.6 environment: once per area (TownBeats arrivals; Suiren keeps its chain)
	$DojoGate.body_entered.connect(_on_gate)
	for b in get_tree().get_nodes_in_group(&"boats"):
		_boat_base[b] = (b as Node2D).position
	_gate_armed = hero.position.distance_to($DojoGate.position) > 48.0
	if Game.returning_from_battle:
		Game.returning_from_battle = false
		if Game.left_dojo:
			Game.left_dojo = false
			Events.toast.emit("Old Nami: come back when you are ready.")
		else:
			Events.toast.emit(Game.take_battle_toast("You won the Ember Tide Dojo trial!" if Game.last_battle_won else "Old Nami bows. Train and try again."))  # v0.6 dojo
	else:
		Events.toast.emit(AreaRuntime.arrival_text(area_id))  # v0.6 environment
	Events.levelups_ready.emit.call_deferred()
	_lane_c_ready()
	_systems6_ready()
	area_rt = AreaRuntime.attach(self)  # v0.6 environment


## v0.5: in portrait the touch controls fill the lower third, so the view sits lower and the hero rides at
## about 40% of the screen height instead of the middle.
func _cam_offset() -> Vector2:
	if Layout.is_portrait():
		return Vector2(0, roundf(Layout.size().y * 0.1) - 16.0)
	return Vector2(0, -16)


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
	w.level = Progression.wild_level(Game.town_index, randf())  # v0.6 systems: wild levels scale by area
	if wild_levels.has(pos):  # v0.6 environment: area data sets the level (explicit, or the area's level band)
		w.level = int(wild_levels[pos])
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
	if not hero.is_mounted() and not hero.is_hopping() and MountRules.is_ground(terrain_at(hero.global_position)):
		last_ground = hero.global_position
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
	_update_packs(delta)
	_lane_c_tick(delta)
	if _cam:
		_shake = move_toward(_shake, 0.0, CombatTuning.shake("decay") * delta)
		_cam.offset = _cam_offset() + (Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake).round()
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
	var bd: float = ContractWindow.offer_range()  # v0.6 systems: a generous reach (data/contract.json)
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
		if area_rt:  # v0.6 environment: doors, harvest nodes, decks, docks, signs, vistas
			area_rt.interact()
		return
	hero.input_locked = true
	w.in_contract = true
	contract.offer_now(w)  # v0.6 systems: one prompt, one step (the chance is on the ring and the prompt card)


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
		if hero.is_mounted():
			hero.dismount(true)  # a battle trigger (and any door) dismounts first
		save_snapshot()
		Game.start_battle($DojoGate.get_meta(&"encounter", &"dojo_trial_1"), $DojoGate.position + Vector2(0, 40))


## Called by Game.save_game(): store where the hero stands and their HP.
func save_snapshot() -> void:
	if hero == null:
		return
	if not Game.returning_from_battle:
		Game.world_pos = MountRules.save_position(hero.is_mounted() or hero.is_hopping(), hero.global_position, last_ground)
	Game.has_world_pos = true
	Game.hero_hp = hero.hp



# --- v0.6 environment: story and combat hooks ---
## A named story point of this area (data `points`), or Vector2.INF.
func area_point(nm: String) -> Vector2:
	return area_rt.point(nm) if area_rt else Vector2.INF


## Combat-ready open fields: [{id, rect (world units)}].
func area_arenas() -> Array:
	return area_rt.arenas() if area_rt else []
# --- end v0.6 environment ---


# ---------- v0.4 terrain queries (mounts) ----------

## land / water (open water) / bridge (walkable water) / none (off the map), from the tile layers.
func terrain_at(p: Vector2) -> String:
	var size: Vector2 = get_meta(&"map_size", Vector2(1920, 1152))
	if p.x < 0 or p.y < 0 or p.x >= size.x or p.y >= size.y:
		return "none"
	var water := $Water as TileMapLayer
	var cell := water.local_to_map(water.to_local(p))
	if ($Ground as TileMapLayer).get_cell_source_id(cell) != -1:
		return "land"
	if water.get_cell_source_id(cell) != -1:
		return "bridge" if water.get_cell_alternative_tile(cell) == 1 else "water"
	return "land"


func is_launch(p: Vector2) -> bool:
	return p.distance_to(launch_pos) <= LAUNCH_RADIUS


## The launch tile: a raised plank lookout with a wind-ribbon pole (drawn in code; placeholder art).
func _setup_launch() -> void:
	var ground := $Ground as TileMapLayer
	launch_pos = ground.to_global(ground.map_to_local(LAUNCH_CELL))
	var deck := Node2D.new()
	deck.name = "LaunchTile"
	deck.position = launch_pos + Vector2(0, 12)
	deck.draw.connect(func() -> void:
		var r := Rect2(-15, -24, 30, 22)
		deck.draw_rect(Rect2(r.position + Vector2(0, r.size.y), Vector2(30, 6)), Color("3a2420"))
		deck.draw_rect(r, Color("8a5a3a"))
		for i in 5:
			deck.draw_rect(Rect2(-15, -24 + i * 4.5, 30, 1), Color("6a4030"))
		deck.draw_rect(r, Color("2a1a1a"), false, 1.0)
		deck.draw_line(Vector2(11, -22), Vector2(11, -52), Color("3a2a2a"), 1.0)
		deck.draw_colored_polygon(PackedVector2Array([Vector2(11, -52), Vector2(26, -48), Vector2(11, -44)]), Color("9fe0d8"))
		deck.draw_line(Vector2(-13, -2), Vector2(13, -2), Color("9fe0d8", 0.6), 1.0))
	add_child(deck)  # flat on the ground: above the tile layers, below every actor
	move_child(deck, $Actors.get_index())
	Lighting.add_light(deck, &"launch_deck", {"offset": Vector2(0, -8)})  # v0.6 lighting: was a raw FX.carry_light


# ---------- v0.4a crowding packs ----------

func _update_packs(delta: float) -> void:
	_pack = _pack.filter(func(w: Variant) -> bool: return is_instance_valid(w) and not (w as WildPopple).downed and not (w as WildPopple).defeated)
	_pack_cd = maxf(0.0, _pack_cd - delta)
	if Input.is_action_just_pressed(&"debug_level60"):
		_debug_level60()
	if Input.is_action_just_pressed(&"debug_pack") and _pack.is_empty():
		spawn_pack(hero.global_position)
		return
	if StoryAct1.in_tutorial(Game.flags) or StoryAct1.hollows_ready(Game.flags):  # v06-story: no packs during the Froggle tutorial or the Hollows run-in
		return
	var z: Dictionary = CombatTuning.section("crowd").get("zone", {})
	# --- v0.6 environment: an area's own pack zones replace the Suiren crowd zone ---
	var az: Dictionary = area_rt.pack_zone(hero.global_position) if area_rt else {}
	if not az.is_empty():
		z = {} if az.has("none") else az
		pack_override = {} if az.has("none") else {"species": az["species"], "level": az["level"]}
	# --- end v0.6 environment ---
	if z.is_empty() or not _pack.is_empty() or _pack_cd > 0.0:
		return
	if hero.global_position.distance_to(Vector2(float(z["x"]), float(z["y"]))) < float(z["r"]):
		spawn_pack(hero.global_position)


## A pack of 3-4 wild Popples around `center` that circles the hero; at most `tokens` attack at once.
func spawn_pack(center: Vector2) -> Array:
	var c: Dictionary = CombatTuning.section("crowd").merged(pack_override, true)  # v0.6 environment
	# v0.4b: the enemy AI tier for the hero's level (tier 2 from Lv 60: bigger packs, more attackers at once)
	var tier := CombatTuning.ai_tier(Game.hero_level)
	var sizes: Array = tier.get("pack_size", c.get("pack_size", [3, 4]))
	var n := randi_range(int(sizes[0]), int(sizes[-1]))
	pack_tokens = Combo.Tokens.new(int(tier.get("tokens", c.get("tokens", 2))))
	var species: Array = c.get("species", ["ripplet"])
	var out: Array = []
	for i in n:
		var w := WildPopple.new()
		w.species_id = StringName(species[i % species.size()])
		w.level = maxi(int(c.get("level", 4)), Game.hero_level + int(tier.get("level_offset", 0))) if int(tier.get("tier", 1)) > 1 else int(c.get("level", 4))
		w.ai_tier = tier
		var a := TAU * i / n
		w.position = center + Vector2(cos(a), sin(a) * 0.7) * 80.0
		w.set_meta(&"home", w.position)
		w.pack_tokens = pack_tokens
		w.pack_index = i
		w.pack_size = n
		actors.add_child(w)
		out.append(w)
	_pack = out
	_pack_cd = 20.0
	Events.toast.emit("A pack closes in!" if int(tier.get("tier", 1)) <= 1 else "A tier %d pack closes in!" % int(tier["tier"]))
	print("[popple] pack spawned %d" % n)
	return out


## v0.4b dev key (F4): jump the hero to Lv 60 so Covenant Bloom and the tier 2 packs can be tested. Testing only.
func _debug_level60() -> void:
	if Game.hero_level >= 60:
		Events.toast.emit("Already Lv %d" % Game.hero_level)
		return
	var need := -Game.hero_xp
	for l in range(Game.hero_level, 60):
		need += CombatTuning.hero_xp_to_next(l)
	Game.award_hero_xp(need)  # the normal level-up path: card with the Lv 60 milestones and Covenant Bloom
	Events.levelups_ready.emit()
	Events.toast.emit("DEV: hero is Lv %d. Covenant Bloom is on the Skills board" % Game.hero_level)
	print("[popple] dev level 60")


# ---------- v0.5 lane C: mount hints, evolution notices ----------

var _evo_check_t := 0.0


func _lane_c_ready() -> void:
	# the first time a save has a mount: a short tip card (once per save, Game.flags "hint_mounts")
	var owned := Game.owned_mounts()
	if not owned.is_empty() and not Game.flags.has("hint_mounts") and Game.dream_pending == "" and not StoryAct1.in_tutorial(Game.flags):  # v06-story: after the tutorial
		Game.flags.append("hint_mounts")
		HintCard.show_on(self, "Mount Popples are ready!", MountRules.hint_lines(owned, Game.wants_touch()), 10.0)


func _lane_c_tick(delta: float) -> void:
	_evo_check_t += delta
	if _evo_check_t >= 1.0:
		_evo_check_t = 0.0
		Game.announce_evolutions()
	# standing on the launch deck for the first time, on foot, owning Kazetsuru
	if not Game.flags.has("hint_launch") and not hero.is_mounted() and is_launch(hero.global_position) \
			and Game.owned_mounts().has("kazetsuru"):
		Game.flags.append("hint_launch")
		Events.toast.emit(MountRules.launch_hint(Game.wants_touch()))
	if Game.TEST_EVOLVE and InputMap.has_action(&"debug_evolve") and Input.is_action_just_pressed(&"debug_evolve") and not hero.input_locked:
		var p := Game.test_ready_evolution()
		Events.toast.emit("DEV: %s can evolve. Menu > Popples" % p.display_name() if p else "DEV: no Popple here has a next form yet")  # v0.6 nav: was "Scroll > Bond"


# ---------- v0.6 systems lane: the timed contract window prompt, evolution places ----------

var contract_prompt: ContractPrompt


func _systems6_ready() -> void:
	contract_prompt = ContractPrompt.new()
	contract_prompt.world = self
	contract_prompt.hero = hero
	add_child(contract_prompt)
	# this scene's town (data/regions.json id): Popples out with you remember the place, wild levels follow it.
	# WORLD LANE: set the scene's "town_id" meta (or call Game.evo_visit(id) on arrival) for the other nine towns.
	var town := String(get_meta(&"town_id", "suiren"))
	if town != "":  # v0.6 environment: a road is no town (AreaRuntime.prepare sets "" and the road's level index)
		Game.evo_visit(town)


## The nearest calm wild Popple on screen, in or out of offer range (the prompt card says "go closer").
func calm_any() -> WildPopple:
	var best: WildPopple = null
	var bd := 300.0
	for w in get_tree().get_nodes_in_group(&"wilds"):
		var wp := w as WildPopple
		if wp.downed and not wp.in_contract:
			var d := wp.global_position.distance_to(hero.global_position)
			if d <= bd:
				bd = d
				best = wp
	return best


## One tap (or click) on a calm Popple offers the contract, the same as the prompt button or Space.
func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT or hero == null or hero.input_locked:
		return
	var w := downed_near()
	if w == null:
		return
	var at: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * mb.position
	var body := w.global_position + Vector2(0, -(w.popple.species.height_px if w.popple else 16) * 0.5)
	if at.distance_to(body) <= ContractWindow.num("window", "tap_radius", 22.0):
		get_viewport().set_input_as_handled()
		_interact()
