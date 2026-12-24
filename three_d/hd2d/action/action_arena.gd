extends "res://three_d/hd2d/hd2d_slice.gd"
## Popple Pets action combat lane: the Suiren slice's world, hero and Popples, with real-time action combat on
## the shared combat core (scripts/core/combat, shared with the turn-based lane) in place of the first-pass chain. Built on top of hd2d_slice.gd without changing it.
##
## Play:   open three_d/hd2d/action/action_arena.tscn, press F6. A pack of wild Popples comes at you in the meadow.
## Keys:   WASD move, Shift run, Space jump, J / K / L / U the class's four skills (chain 3 to fuse; in the air
##         they become aerial moves), C dodge (perfect if just before a hit), Q Divinity when the meter is full,
##         Tab lock on, 1 / 2 / 3 Warrior, Light Bearer, Beast Tamer, N a new pack, M a swarm of 24, H help.
## Checks: godot --headless --path . res://three_d/hd2d/action/action_arena.tscn -- --test   (exit 0 = all pass)
## Film:   godot --path . res://three_d/hd2d/action/action_arena.tscn --write-movie /tmp/a.avi --fixed-fps 30 -- --film=warrior
##         (also --film=classes)

const PACK := ["kindlit", "ripplet", "gillbub", "koiloo"]

var action: HD2DAction
var foe_nodes: Array = []
var beaten_count := 0
var _hud_name: Label
var _hud_kit: Label
var _hud_hp: Label
var _hp_gauge: HD2DUI.Gauge
var _meter_gauge: HD2DUI.Gauge
var _meter_label: Label
var _hud_chain: HBoxContainer
var _hud_hint: Label
var _hud_cmds: Array = []   ## [Command, name Label] per skill key
var _hud_combo: Label
var _hud_foes: Label
var _zoom := 1.0
var _zoom_want := 1.0
var _near := 1.0            ## the camera stands a little closer when the bodies are smaller
var _pitch_add := 0.0
var _pitch_want := 0.0
var _shake := 0.0
var _cine_t := 0.0
var _rng := RandomNumberGenerator.new()
var boss_node: HD2DFoe
var orian_fight: OrianFight          ## the Lantern Crown's master fight, while Orian is out
var drops: Array = []
var _boss_box: HD2DUI.Plate
var _boss_name: Label
var _boss_lv: Label
var _boss_sub: Label
var _boss_gauge: HD2DUI.Gauge


func _ready() -> void:
	_rng.seed = 7
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	HD2DSprites.read_args(_args)
	HD2DSprites.size = float(_args.get("size", HD2DSprites.ACTION_SIZE)) if HD2DSprites.on else 1.0
	_inputs()
	_action_inputs()
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string(SLICE))
	if not (cfg is Dictionary):
		push_error("action arena: cannot read %s" % SLICE)
		return
	_build_view()
	if HD2DSprites.size < 1.0:  # smaller on the ground, same drawing: the frame gets the pixels to show all of it
		vp.size = FRAME * 2
		# the scenery stands to the bodies as it should: a tree about three heroes tall, a lamp post well over one
		prop_sizes = {"tree": 2.0, "willow": 2.0, "bamboo": 2.0, "lanternpost": 1.5, "house": 1.25, "dojo": 1.25}
		post.set_shader_parameter(&"blur_top", 4.4)
		post.set_shader_parameter(&"blur_bottom", 2.6)
	var ren := HD2DSave.battle.has("ren") or _args.has("ren") or HD2DSave.battle.has("spar") or _args.has("spar")
	if ren:  # the Ren fight: only the Popples you have by then (Froggle; Suzu's Fox Kit comes after it)
		var have: Array = HD2DSave.battle.get("party", ["froggle"])
		cfg["party"] = (cfg.get("party", []) as Array).filter(func(pd: Dictionary) -> bool:
			return have.has(String(pd.get("species", String(pd.get("name", "")).to_lower()))))
	_build_world(cfg)
	_build_actors(cfg)
	_build_hud()
	# the crown: what you wear in the world comes with you; films and checks of the tower, the spar and Ren have it on
	if HD2DSave.battle.get("gear") is Dictionary and not (HD2DSave.battle["gear"] as Dictionary).is_empty():
		gear = (HD2DSave.battle["gear"] as Dictionary).duplicate(true)
		_wear()
	elif ren or HD2DSave.battle.has("tower_boss") or String(_args.get("tower", "")) != "":
		crowned()
	# one master and up to three Popples on the field (Jerome, Dec 17): a third joins for the arena
	if followers.size() < HD2DAction.MAX_POPPLES and not ren:
		var f := HD2DFollower.new()
		f.name = "Ripplet"
		vp.add_child(f)
		f.setup(hero, trail, HD2DSprites.fit("res://assets/sprites/hd2d/ripplet.json"), "lope", 6 + followers.size() * 6, pitch)
		f.global_position = hero.global_position + Vector3(-1.2 - followers.size(), 0, 0.8)
		f.world = world
		f.slot = followers.size()
		followers.append(f)
	# the first-pass chain and the slice's roaming wilds step aside
	chain.set_process_unhandled_input(false)
	chain.set_physics_process(false)
	for w: HD2DWild in wilds:
		w.visible = false
		w.process_mode = Node.PROCESS_MODE_DISABLED
	action = HD2DAction.new()
	action.name = "Action"
	hero.add_child(action)
	action.world = world
	action.gear = gear.duplicate()
	action.setup(hero, followers, vp, String(_args.get("kit", HD2DSave.battle.get("kit", "warrior"))))  # the class chosen at the Keep
	action.impact.connect(func(s: float): _shake = maxf(_shake, s))
	action.fused.connect(_on_fused)
	action.divinity_started.connect(_on_divinity)
	action.divinity_cast.connect(func(res: Dictionary): _flash(Color(String((res["def"] as Dictionary).get("color", "#ffffff"))).lerp(Color.WHITE, 0.6)))
	action.perfect_dodge.connect(func(): _cine(0.6, 0.86, -4.0))
	_build_action_hud()
	help.text = "WASD move  Shift run  Space jump  J K L U skills (in the air too)  C dodge  Q Divinity\nTab lock on  1 2 3 Warrior / Light Bearer / Beast Tamer  N new pack  M swarm  H hide"
	tod = float(_args.get("tod", 0.3))
	_apply_tod()
	_put_hero("meadow_mid")
	_near = float(_args.get("near", 0.88 if HD2DSprites.size < 1.0 else 1.0))
	_snap_camera()
	if _args.has("sizes"):
		_size_audit.call_deferred()
	if HD2DSave.battle.has("spar") or _args.has("spar"):
		Music.play_for_battle.call_deferred("dojo_floor", 0.4)
		HD2DSave.battle = {}
		_spar_battle.call_deferred()
		return
	if HD2DSave.battle.has("ren") or _args.has("ren"):
		Music.play_for_battle.call_deferred("hollows", 0.4)
		var party: Array = HD2DSave.battle.get("party", ["froggle"])
		HD2DSave.battle = {}
		_ren_battle.call_deferred(party)
		return
	if HD2DSave.battle.has("tower_boss") or String(_args.get("tower", "")) != "":
		Music.play_for_battle.call_deferred("boss", 0.4)
		var tb: Dictionary = HD2DSave.battle.duplicate()
		HD2DSave.battle = {}
		_tower_battle.call_deferred(tb)
		return
	if _args.has("air"):
		_air_checks.call_deferred()
		return
	if _args.has("test"):
		_checks_action.call_deferred()
	elif _args.has("film"):
		match String(_args["film"]):
			"classes":
				_film_classes.call_deferred()
			"cast":
				_film_cast.call_deferred()
			"boss":
				if String(_args.get("boss", "")) == "orian":
					_film_orian.call_deferred()
				else:
					_film_boss.call_deferred()
			_:
				_film_warrior.call_deferred()
	else:
		spawn_pack(hero.global_position + Vector3(5, 0, 0), 4, 4)


## The new sprite set stands in for the hero and the Popples out with you (--hero=girl for Mika's sprite;
## --sprites=old for the sheets from before). The rest of the world keeps its own sheets.
func _build_actors(cfg: Dictionary) -> void:
	if HD2DSprites.on:
		cfg = cfg.duplicate(true)
		var who := String(_args.get("hero", "boy"))
		cfg["hero_sheet"] = HD2DSprites.sheet(who) if who != "boy" else HD2DSprites.fit(String(cfg.get("hero_sheet", "")))
		for p: Dictionary in cfg.get("party", []):
			p["sheet"] = HD2DSprites.fit(String(p["sheet"]))
	super(cfg)


func _exit_tree() -> void:
	HD2DSprites.size = 1.0  # the world and the turn-based board keep their own sizes


func _pack() -> Array:
	return HD2DSprites.data().get("pack", PACK) if HD2DSprites.on else PACK


func _action_inputs() -> void:
	var add := func(nm: StringName, keys: Array, pads: Array) -> void:
		if InputMap.has_action(nm):
			return
		InputMap.add_action(nm)
		for k in keys:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(nm, e)
		for b in pads:
			var j := InputEventJoypadButton.new()
			j.button_index = b
			InputMap.action_add_event(nm, j)
	add.call(&"act_fourth", [KEY_U], [JOY_BUTTON_DPAD_UP])
	add.call(&"act_dodge", [KEY_C], [JOY_BUTTON_LEFT_SHOULDER])
	add.call(&"act_divinity", [KEY_Q], [JOY_BUTTON_RIGHT_STICK])
	add.call(&"act_lock", [KEY_TAB], [JOY_BUTTON_LEFT_STICK])
	add.call(&"act_kit_1", [KEY_1], [])
	add.call(&"act_kit_2", [KEY_2], [])
	add.call(&"act_kit_3", [KEY_3], [])
	add.call(&"act_pack", [KEY_N], [])
	add.call(&"act_swarm", [KEY_M], [])


# --- foes ----------------------------------------------------------------------------------------------------

func spawn_pack(center: Vector3, n: int, level := 4, radius := 2.5, species: Array = []) -> Array:
	var out: Array = []
	if species.is_empty():
		species = _pack()
	for i in n:
		var sp := String(species[i % species.size()])
		var a := TAU * float(i) / float(n) + _rng.randf() * 0.4
		var r := radius * (0.6 + 0.4 * _rng.randf()) + (float(i) / 8.0)
		var at := center + Vector3(cos(a) * r * 1.4, 0, sin(a) * r * 0.45)   # the meadow is a long strip
		for k in 12:
			if HD2DFoe.land_ok(world, at):
				break
			at = at.lerp(center, 0.25)
		out.append(spawn_foe(sp, level, at))
	return out


func spawn_foe(sp: String, level: int, at: Vector3, size := 1.0, sheet := "") -> HD2DFoe:
	var f := HD2DFoe.new()
	f.name = "Foe_%s_%d" % [sp, foe_nodes.size()]
	vp.add_child(f)
	f.world = world
	f.setup(HD2DAction.popple_unit(sp, level, 1), _foe_sheet(sp) if sheet == "" else sheet, pitch, action, size)
	f.global_position = Vector3(at.x, hero.global_position.y + 0.5, at.z)
	f.ground_y = f._ground_at(f.global_position)
	f.global_position.y = f.ground_y
	f.beaten.connect(_on_foe_beaten)
	foe_nodes.append(f)
	action.foes.append(f)
	HD2DFx.puff(vp, f.global_position + Vector3(0, 0.3, 0), Color(1, 0.85, 0.7, 0.8), 10, 0.1)
	return f


func _foe_sheet(sp: String) -> String:
	var old := "res://assets/sprites/hd2d/%s.json" % sp
	return HD2DSprites.fit(old) if ResourceLoader.exists(old.replace(".json", ".png")) else HD2DSprites.sheet(sp)


## A tower boss (data/combat/action_bosses.json): announced, then it lands.
func spawn_boss(id: String, at: Vector3) -> HD2DFoe:
	var defs: Dictionary = _boss_defs()
	var def: Dictionary = defs.get(id, {})
	if def.is_empty():
		return null
	if HD2DSprites.on and def.has("set_sheet"):  # redrawn for the set: its own size and colours
		def = def.duplicate(true)
		def["sheet"] = HD2DSprites.sheet(String(def["set_sheet"]))
		def["size"] = 1.0
		def.erase("tint")
	# the other bosses still wear the older drawings: they grow with the hero, so a boss towers over the new sprites as before
	var k := HD2DSprites.old_scale(String(def.get("sheet", ""))) if HD2DSprites.in_set(hero.sprite) else 1.0
	if k != 1.0:
		def = def.duplicate(true)
		var was := float(def.get("size", 2.5))
		def["size"] = was * k
		def["hover"] = float(def.get("hover", 0.0)) * k
	var f := spawn_foe(String(def.get("species", "kindlit")), int(def.get("level", 14)), at, float(def.get("size", 2.5)),
		String(def.get("sheet", "")))
	if k > 1.0:
		f.girth = 23.0 * HD2DSprites.PS * 0.5 * float(def["size"]) * (1.0 - 1.0 / k)  # its extra half width
	f.make_boss(def)
	if id == "orian":
		orian_fight = OrianFight.new()
		orian_fight.name = "OrianFight"
		vp.add_child(orian_fight)
		var c := OrianFight.find_center(world, hero.global_position.lerp(at, 0.5), float(def.get("lantern_ring", 6.0)))
		c.y = hero.global_position.y
		orian_fight.setup(action, f, def, c, vp)
	f.phase_changed.connect(_on_boss_phase)
	boss_node = f
	_boss_box.visible = true
	_boss_name.text = String(def.get("name", id))
	HD2DFx.puff(vp, f.global_position + Vector3(0, 0.6, 0), Color(String(def.get("tint", "#ffffff"))), 60, 0.22)
	_shake = 1.4
	return f


func _boss_defs() -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/combat/action_bosses.json"))
	return (v as Dictionary).get("bosses", {}) if v is Dictionary else {}


func _on_boss_phase(f: HD2DFoe, _phase: int) -> void:
	_cine(1.0, 0.95, -3.0)
	spawn_pack(f.global_position, int(f.boss.get("adds", 3)), 6, 3.0)


func _on_foe_beaten(f: HD2DFoe) -> void:
	beaten_count += 1
	if f == boss_node:
		var drop: Dictionary = f.boss.get("drop", {})
		drops.append(String(drop.get("name", "a box")))
		hero.pose("victory", 2.4)
		HD2DFx.text(vp, f.global_position + Vector3(0, 2.0, 0), "%s beaten" % f.unit.name, Color(1, 0.9, 0.6), 1.8, 1.0, 2.5)
		HD2DFx.text(vp, f.global_position + Vector3(0, 1.2, 0), "Drop: %s" % String(drop.get("name", "")), Color(0.8, 1, 0.9), 1.3, 0.8, 3.0)
		_boss_box.visible = false
		boss_node = null
	knowledge[f.unit.species] = int(knowledge.get(f.unit.species, 0)) + 1
	action.foes.erase(f)
	foe_nodes.erase(f)
	if action.live_foes().is_empty():
		hero.pose("victory", 1.6)
	f.queue_free.call_deferred()


func clear_foes() -> void:
	for f: HD2DFoe in foe_nodes:
		f.queue_free()
	foe_nodes.clear()
	action.foes.clear()
	boss_node = null
	_boss_box.visible = false
	if orian_fight:
		orian_fight.queue_free()
		orian_fight = null


func _unhandled_input(e: InputEvent) -> void:
	super(e)
	if e.is_action_pressed(&"act_pack"):
		spawn_pack(hero.global_position + Vector3(4, 0, 0), 4, 4)
	elif e.is_action_pressed(&"act_swarm"):
		spawn_pack(hero.global_position, 24, 3, 7.0)


# --- camera: frames the fight, follows the height of a juggle, pushes in on fusions, pulls up for Divinity ----

func _process(delta: float) -> void:
	if hero == null or action == null:
		return
	_trail_t += delta
	if _trail_t > 0.08 and hero.state == &"ground":
		_trail_t = 0.0
		if hero.global_position.distance_to(trail.back()) > 0.2:
			trail.append(hero.global_position)
			if trail.size() > 60:
				trail.pop_front()
	_combat_camera(delta)
	if not world.tall_props.is_empty():
		var seen: Array = [hero.global_position]
		for f: HD2DFoe in action.live_foes():
			if f.global_position.distance_to(hero.global_position) < 6.0:
				seen.append(f.global_position)
		world.see_through(seen, delta)
	_update_hud()


func _combat_camera(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.05)
	_cine_t = maxf(0.0, _cine_t - real)
	if _cine_t <= 0.0:
		var near := 0
		var centre := Vector3.ZERO
		for f: HD2DFoe in action.live_foes():
			if f.global_position.distance_to(hero.global_position) < 9.0:
				near += 1
				centre += f.global_position
		_zoom_want = 1.0 if near == 0 else clampf(0.82 + near * 0.025, 0.82, 1.2)
		_pitch_want = 0.0
	_zoom = lerpf(_zoom, _zoom_want, clampf(real * 3.0, 0.0, 1.0))
	_pitch_add = lerpf(_pitch_add, _pitch_want, clampf(real * 3.0, 0.0, 1.0))
	var want := hero.global_position + Vector3(0, 1.2, 0)
	if action.lock and action.lock.state != &"gone":
		want = want.lerp(action.lock.global_position + Vector3(0, 1.0, 0), 0.3)
	var ground := hero.global_position.y
	if hero.state == &"air":
		ground = minf(hero.global_position.y, _cam_target.y - 1.2)
		want.y = lerpf(ground + 1.2, hero.global_position.y + 1.2, 0.55)
	_cam_target = _cam_target.lerp(want, clampf(real * 5.5, 0.0, 1.0))
	var p := pitch + deg_to_rad(_pitch_add)
	var dist := FOCUS_HEIGHT / (2.0 * tan(deg_to_rad(FOV) / 2.0)) * _zoom * _near
	var shake := Vector3.ZERO
	if _shake > 0.01:
		shake = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), 0) * _shake * 0.18
		_shake = maxf(0.0, _shake - real * 3.5)
	cam.global_position = _cam_target + Vector3(0, sin(p), cos(p)) * dist + shake
	cam.rotation = Vector3(-p, 0, 0)


func _cine(t: float, zoom: float, pitch_add: float) -> void:
	_cine_t = t
	_zoom_want = zoom
	_pitch_want = pitch_add


func _on_fused(_f: Dictionary) -> void:
	_cine(0.7, 0.78, -5.0)


func _on_divinity(_def: Dictionary, _count: int) -> void:
	_cine(2.4, 1.7, 14.0)


func _flash(c: Color, a := 0.75, t := 0.6) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	var r := ColorRect.new()
	r.color = Color(c.r, c.g, c.b, a)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(r)
	var tw := r.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(r, "color:a", 0.0, t)
	tw.tween_callback(layer.queue_free)


# --- HUD -----------------------------------------------------------------------------------------------------

func _build_action_hud() -> void:
	# The action HUD in the shared HD2DUI look (the part one HUD plate, dialogue box and banners): a status plate top
	# left (name, class and level, HP, the Light gauge), the Chain links under it, the four skill keys as a command
	# list, a hit counter at the right and the boss's name plate and HP gauge at the bottom.
	info.visible = false
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	var col := VBoxContainer.new()
	col.position = Vector2(6, 6)
	col.add_theme_constant_override(&"separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(col)
	var plate := HD2DUI.Plate.new(HD2DUI.GOLD, 4.0)
	plate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(plate)
	var v := VBoxContainer.new()
	v.add_theme_constant_override(&"separation", 2)
	plate.add_child(v)
	var top := HBoxContainer.new()
	top.custom_minimum_size.x = 136
	v.add_child(top)
	_hud_name = HD2DUI.label(look.name if look else "", HD2DUI.CREAM, true)
	top.add_child(_hud_name)
	_hud_kit = HD2DUI.label("", HD2DUI.GOLD_HI)
	_hud_kit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud_kit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_hud_kit)
	var rule := ColorRect.new()
	rule.color = Color(HD2DUI.GOLD, 0.28)
	rule.custom_minimum_size = Vector2(0, HD2DUI.DOT)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(rule)
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override(&"separation", 3)
	v.add_child(hp_row)
	var hl := HD2DUI.label("HP", HD2DUI.GOLD, true)
	hl.custom_minimum_size.x = 22
	hp_row.add_child(hl)
	_hp_gauge = HD2DUI.Gauge.new(62.0, 4.0)
	_hp_gauge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hp_row.add_child(_hp_gauge)
	_hud_hp = HD2DUI.label("", HD2DUI.CREAM)
	hp_row.add_child(_hud_hp)
	var lt_row := HBoxContainer.new()
	lt_row.add_theme_constant_override(&"separation", 3)
	v.add_child(lt_row)
	var ll := HD2DUI.label("LIGHT", HD2DUI.GOLD_HI, true)
	ll.custom_minimum_size.x = 22
	lt_row.add_child(ll)
	_meter_gauge = HD2DUI.Gauge.new(62.0, 4.0)
	_meter_gauge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_meter_gauge.ratio = 0.0
	lt_row.add_child(_meter_gauge)
	_meter_label = HD2DUI.label("", HD2DUI.CREAM)
	lt_row.add_child(_meter_label)
	var chain_plate := HD2DUI.Plate.new(HD2DUI.GOLD, 2.5, false)
	chain_plate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(chain_plate)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override(&"separation", 1)
	chain_plate.add_child(cv)
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override(&"separation", 4)
	cv.add_child(cr)
	var cl := HD2DUI.label("CHAIN", HD2DUI.GOLD, true)
	cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cr.add_child(cl)
	_hud_chain = HD2DUI.chain_row(30.0)
	cr.add_child(_hud_chain)
	_hud_hint = HD2DUI.label("", HD2DUI.SKY)
	_hud_hint.visible = false
	cv.add_child(_hud_hint)
	var cmd_plate := HD2DUI.Plate.new(HD2DUI.GOLD, 3.0)
	cmd_plate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(cmd_plate)
	var cmds := VBoxContainer.new()
	cmds.add_theme_constant_override(&"separation", 2)
	cmd_plate.add_child(cmds)
	for i in 4:
		var b := HD2DUI.Command.new(HD2DUI.GOLD)
		b.custom_minimum_size = Vector2(76, 13)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var k := HD2DUI.label(["J", "K", "L", "U"][i], HD2DUI.GOLD_HI, true)
		k.position = Vector2(5, 1)
		b.add_child(k)
		var n := HD2DUI.label("", HD2DUI.CREAM)
		n.position = Vector2(15, 1)
		b.add_child(n)
		cmds.add_child(b)
		_hud_cmds.append([b, n])
	# hit counter: a big gold count with the foes left under it, right of centre
	var combo := VBoxContainer.new()
	combo.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	combo.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	combo.position += Vector2(-10, -40)
	combo.add_theme_constant_override(&"separation", 0)
	combo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(combo)
	_hud_combo = HD2DUI.label("", HD2DUI.GOLD_HI, true, true, true, 18)
	_hud_combo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	combo.add_child(_hud_combo)
	_hud_foes = HD2DUI.label("", HD2DUI.CREAM, false, true, true)
	_hud_foes.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	combo.add_child(_hud_foes)
	# the boss's name plate and HP gauge
	_boss_box = HD2DUI.Plate.new(HD2DUI.CORAL.lerp(HD2DUI.GOLD, 0.3), 4.0)
	_boss_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_boss_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_boss_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_boss_box.position.y -= 34
	_boss_box.visible = false
	layer.add_child(_boss_box)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override(&"separation", 2)
	_boss_box.add_child(bv)
	var bt := HBoxContainer.new()
	bv.add_child(bt)
	var skull := HD2DUI.icon_rect("star", HD2DUI.CORAL)
	skull.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bt.add_child(skull)
	_boss_name = HD2DUI.label("", Color("ffd2c4"), true)
	bt.add_child(_boss_name)
	_boss_lv = HD2DUI.label("", HD2DUI.GOLD_HI)
	_boss_lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_boss_lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bt.add_child(_boss_lv)
	_boss_gauge = HD2DUI.Gauge.new(250.0, 5.0)
	_boss_gauge.set_colors(Color("ff9a82"), Color("b0443a"))
	bv.add_child(_boss_gauge)
	_boss_sub = HD2DUI.label("", HD2DUI.CREAM_DIM)
	_boss_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_sub.visible = false
	bv.add_child(_boss_sub)


func _update_hud() -> void:
	var me := action.me
	var names := {"warrior": "Warrior", "light_bearer": "Light Bearer", "beast_tamer": "Beast Tamer"}
	_hud_kit.text = "%s  Lv %d" % [names.get(action.kit, action.kit), me.level]
	var hr := clampf(float(me.hp) / float(me.max_hp()), 0.0, 1.0)
	_hud_hp.text = "%d/%d" % [me.hp, me.max_hp()]
	var hc := HD2DUI.hp_colors(hr)
	_hp_gauge.hi = hc[0]
	_hp_gauge.lo = hc[1]
	_hp_gauge.ratio = hr
	var g := action.light.ratio()
	_meter_gauge.ratio = g
	var div := action.divinity_def()
	_meter_label.text = ("Q  " + String(div.get("name", ""))) if action.divinity_ready() else "%d%%" % int(g * 100)
	_meter_gauge.hi = Color("fff6cf") if action.divinity_ready() else Color("ffe39e")
	_meter_gauge.lo = Color("ffd56a") if action.divinity_ready() else Color("c98a2a")
	var shown := []
	for i in mini(action.links.size(), 3):
		shown.append(String(CombatSkills.get_skill(String(action.links[i])).get("name", "")))
	HD2DUI.set_chain_row(_hud_chain, shown)
	var hint := ""
	if not action.links.is_empty():
		var open := CombatSkills.open_fusions(action.links, action.skills).map(func(f: Dictionary) -> String: return String(f["name"]))
		if not open.is_empty():
			hint = "> " + " / ".join(PackedStringArray(open))
	_hud_hint.text = hint
	_hud_hint.visible = hint != ""
	var last := String(action.links.back()) if not action.links.is_empty() else ""
	for i in _hud_cmds.size():
		var b: HD2DUI.Command = _hud_cmds[i][0]
		var on := i < action.skills.size()
		b.visible = on
		if on:
			var id := String(action.skills[i])
			(_hud_cmds[i][1] as Label).text = String(action.action_skill(id, action.airborne()).get("name", ""))
			if b.selected != (id == last):
				b.selected = id == last
	if boss_node and is_instance_valid(boss_node):
		_boss_gauge.ratio = boss_node.hp_ratio()
		_boss_name.text = "%s%s" % [boss_node.unit.name, "  enraged" if boss_node.phase > 1 else ""]
		_boss_lv.text = "Lv %d" % boss_node.unit.level
		var sub := ""
		if orian_fight and orian_fight.orian == boss_node:
			var st := "pinned" if boss_node.pinned_t > 0.0 else ("in the dark" if boss_node.dark else "in the light")
			sub = "Lanterns %d/%d   %s%s" % [orian_fight.lit_count(), orian_fight.lanterns.size(), st,
				("   Eclipse %.1f" % orian_fight.eclipse_left) if orian_fight.eclipse_left >= 0.0 else ""]
		_boss_sub.text = sub
		_boss_sub.visible = sub != ""
	_hud_combo.text = ("%d HITS" % action.combo) if action.combo > 1 else ""
	var nf := action.live_foes().size()
	_hud_foes.text = ("%d %s left" % [nf, "foe" if nf == 1 else "foes"]) if nf > 0 else ""


# --- scripted play for the checks and the films ---------------------------------------------------------------

func _put_hero(point: String) -> void:
	hero.velocity = Vector3.ZERO
	hero.state = &"air"
	hero.global_position = world.points.get("hd2d:%s" % point, hero.global_position) + Vector3(0, 0.1, 0)
	for i in trail.size():
		trail[i] = hero.global_position
	for f in followers:
		f.reset_to_hero()
	_cam_target = hero.global_position + Vector3(0, 1.2, 0)


func _links(slots: Array, gap := 0.17) -> void:
	for s in slots:
		action.press(int(s))
		await _w(gap)
	while not action.links.is_empty():
		await get_tree().process_frame


func _walk_to(f: HD2DFoe, stop := 1.5, limit := 1.6) -> void:
	var t := 0.0
	if is_instance_valid(f):
		stop += hero.girth + f.girth
	while is_instance_valid(f) and f.state != &"gone" and t < limit:
		var to := Vector3(f.global_position.x - hero.global_position.x, 0, f.global_position.z - hero.global_position.z)
		if to.length() < stop:
			break
		hero.scripted_input = Vector2(to.x, to.z).normalized()
		await get_tree().process_frame
		t += get_process_delta_time()
	hero.scripted_input = Vector2.ZERO


func _nearest() -> HD2DFoe:
	var best: HD2DFoe = null
	for f: HD2DFoe in action.live_foes():
		if best == null or f.global_position.distance_to(hero.global_position) < best.global_position.distance_to(hero.global_position):
			best = f
	return best


func _perfect_dodge(limit := 6.0) -> bool:
	var t := 0.0
	var before := action.perfect_dodges
	var near := _nearest()
	if near:
		await _walk_to(near, 2.4, 1.0)
		near.force_attack()
	while t < limit:
		if _args.has("verbose") and int(t * 10) % 5 == 0:
			print("pd t%.1f ", action.live_foes().map(func(f): return "%s %.1f" % [f.state, f.global_position.distance_to(hero.global_position)]))
		for f: HD2DFoe in action.live_foes():
			if f.state == &"lunge" and (f == near or f.global_position.distance_to(hero.global_position) < 2.3 + hero.girth + f.girth):
				var away := Vector3(hero.global_position.x - f.global_position.x, 0, hero.global_position.z - f.global_position.z).normalized()
				action.dodge(Vector2(-away.z, away.x))   # sideways through the swing
				await _w(0.6)
				return action.perfect_dodges > before
		await get_tree().process_frame
		t += get_process_delta_time()
	return false


func _fight_on(slots: Array, rounds: int) -> void:
	for i in rounds:
		var f := _nearest()
		if f == null:
			return
		await _walk_to(f)
		await _links(slots)
		await _w(0.12)


## Presses the skills (ids) as one chain.
func _chain(ids: Array, gap := 0.2) -> void:
	await _links(ids.map(func(id): return action.skills.find(String(id))), gap)


func _fight_with(ids: Array, rounds: int, stop := 1.5) -> void:
	for i in rounds:
		var f := _nearest()
		if f == null:
			return
		await _walk_to(f, stop)
		await _chain(ids)
		await _w(0.12)


## Keep chaining with your Popples until the Light gauge fills (at most `tries` fused chains). Returns whether it filled.
func _earn_light(tries := 4) -> bool:
	var n := 0
	while not action.light.full() and n < tries:
		if _nearest() == null:
			_tough_pack(hero.global_position + Vector3(2.5, 0, 0), 3, 4, 1.0)
			await _w(0.8)
		await _fight_with(["leap", "strike", "call"], 1)
		n += 1
	return action.light.full()


func _tough_pack(at: Vector3, n: int, level: int, radius: float, mult := 3) -> Array:
	var pack := spawn_pack(at, n, level, radius)
	for f: HD2DFoe in pack:
		f.unit.hp = f.unit.max_hp() * mult
	return pack


func _checks_action() -> void:
	hero.input_enabled = false
	var fails := PackedStringArray()
	await _w(0.5)
	# warrior: Leap launches and carries the chain into the air; Leap, Air Slash, Call fuses Lantern Burst
	var pack := _tough_pack(hero.global_position + Vector3(2.5, 0, 0), 3, 5, 1.0)
	await _w(1.0)
	await _walk_to(pack[0], 1.4)
	action.light.value = 0.0
	await _chain(["leap", "strike", "call"])
	if not "Lantern Burst" in action.fusions_fired:
		fails.append("warrior: Lantern Burst did not fuse (%s)" % [action.fusions_fired])
	# Light: three links, a commanded Popple move and the finisher; Jerome's rule is Resonance moves, not kills
	var chain_light := action.light.value
	if chain_light < 25.0 or chain_light > 50.0:
		fails.append("light: a fused chain gave %.0f (want about 35)" % chain_light)
	var nips := action.popple_hits
	await _w(2.6)
	if action.popple_hits > nips and action.light.value != chain_light:
		fails.append("light: the Popples' own nips added Light (%.0f to %.0f)" % [chain_light, action.light.value])
	if float((LightGauge.data().get("gain", {}) as Dictionary).get("kill", 0)) != 0.0:
		fails.append("light: kills give Light")
	# matching Lillyflower set: master wears 2 pieces, one Popple wears one, so Light gains x1.15
	var keep_gear := action.gear
	action.gear = {"weapon": {"set": "lillyflower"}, "necklace": {"set": "lillyflower"}}
	action.popple_loadouts = [{"armband": {"set": "lillyflower"}}]
	action.refresh_resonance()
	if absf(action.light.mult - 1.15) > 0.001:
		fails.append("light: matching set mult %.2f (want 1.15)" % action.light.mult)
	action.gear = keep_gear
	action.popple_loadouts = []
	action.refresh_resonance()
	var lifted := 0.0
	for f: HD2DFoe in pack:
		lifted = maxf(lifted, f.max_air)
	if lifted < 1.5:
		fails.append("warrior: foes only rose %.2f" % lifted)
	if action.air_hits < 1:
		fails.append("warrior: no aerial hits")
	await _w(0.4)
	await _fight_with(["strike", "strike", "strike"], 1)
	if not "Tide Flurry" in action.fusions_fired:
		fails.append("warrior: Tide Flurry did not fuse (%s)" % [action.fusions_fired])
	await _fight_with(["cleave", "strike", "leap"], 1)
	if not "Breakwater" in action.fusions_fired:
		fails.append("warrior: Breakwater did not fuse (%s)" % [action.fusions_fired])
	if not await _perfect_dodge():
		fails.append("no perfect dodge (%d)" % action.perfect_dodges)
	# Divinity: a swarm of 24, the Light gauge filled by the chains above, 10 to 30 hit
	if not await _earn_light():
		fails.append("four more fused chains never filled the Light gauge (%d%%)" % int(action.light.ratio() * 100))
		action.fill_light()
	clear_foes()
	await _w(0.3)
	spawn_pack(hero.global_position, 24, 3, 7.0)
	await _w(1.0)
	action.cast_divinity()
	await action.divinity_cast
	if action.divinity_hits < 10 or action.divinity_hits > 30:
		fails.append("divinity hit %d (want 10 to 30)" % action.divinity_hits)
	await _w(1.0)
	# the other classes fuse too
	var plans := {"light_bearer": ["lumen_bolt", "propulse", "lumen_bolt"], "beast_tamer": ["sic", "call", "sic"]}
	for k: String in plans:
		clear_foes()
		action.set_kit(k)
		var p2 := _tough_pack(hero.global_position + Vector3(2.5, 0, 0), 3, 4, 1.0)
		await _w(0.9)
		var n := action.fusions_fired.size()
		await _walk_to(p2[0], 2.0)
		await _chain(plans[k])
		if action.fusions_fired.size() == n:
			fails.append("%s: no fusion (%s)" % [k, action.fusions_fired])
	if action.popple_hits < 1:
		fails.append("Popples never landed a hit")
	# a heal Divinity mends your side
	action.set_kit("light_bearer")
	action.me.hp = action.me.max_hp() / 3
	action.fill_light()
	action.cast_divinity()
	await action.divinity_cast
	if action.divinity_healed <= 0:
		fails.append("Dawn Veil healed nobody")
	# a tower boss: soaks launches until its poise breaks, then staggers; enrages at half
	clear_foes()
	action.set_kit("warrior")
	var b := spawn_boss("gusther", hero.global_position + Vector3(3.0, 0, 0))
	await _w(1.0)
	var tries := 0
	while b.staggers == 0 and tries < 14:
		await _walk_to(b, 2.4, 0.8)
		await _chain(["strike", "strike", "strike"])
		tries += 1
	if b.staggers == 0:
		fails.append("boss never staggered (poise %.0f)" % b.poise)
	b.unit.hp = int(b.unit.max_hp() * 0.45)
	await _chain(["strike"])
	await _w(0.3)
	if b.phase != 2:
		fails.append("boss did not enter phase 2")
	if action.live_foes().size() < 2:
		fails.append("boss phase 2 called no adds")
	await _checks_orian(fails)
	print("ACTION fusions: %s  hits %d  air hits %d  best combo %d  perfect %d  divinity %d  healed %d  popple hits %d" % [
		action.fusions_fired, action.hits, action.air_hits, action.best_combo, action.perfect_dodges, action.divinity_hits,
		action.divinity_healed, action.popple_hits])
	if fails.is_empty():
		print("ACTION checks: all pass")
	else:
		print("ACTION checks FAILED:\n  " + "\n  ".join(fails))
	get_tree().quit(0 if fails.is_empty() else 1)


## Orian, master of the Lantern Crown: dark halves the hurt, lanterns dim, a touch relights and pins, the Eclipse.
func _checks_orian(fails: PackedStringArray) -> void:
	clear_foes()
	await _w(0.3)
	action.set_kit("warrior")
	var b := spawn_boss("orian", hero.global_position + Vector3(4.0, 0, 0))
	var of := orian_fight
	await _w(1.2)
	if of == null or of.lanterns.size() != 6 or of.lit_count() != 6:
		fails.append("orian: lanterns not set up (%s)" % ("none" if of == null else "%d/%d" % [of.lit_count(), of.lanterns.size()]))
		return
	var l0: Dictionary = of.lanterns[0]
	var lp: Vector3 = l0["pos"]
	# in a lantern's light it takes full damage; in the dark a fifth
	b.global_position = Vector3(lp.x + 1.0, b.global_position.y, lp.z)
	await _w(0.1)
	var lit_scale := b.dmg_scale
	var far := Vector3.ZERO
	for l: Dictionary in of.lanterns:
		far += (l["pos"] as Vector3) / of.lanterns.size()
	b.global_position = Vector3(far.x, b.global_position.y, far.z)
	await _w(0.1)
	if not b.dark or b.dmg_scale > 0.3 or lit_scale < 0.95:
		fails.append("orian: dark %s scale %.2f, in light %.2f" % [b.dark, b.dmg_scale, lit_scale])
	var before := b.unit.hp
	action._apply(CombatSkills.get_skill("strike"), b, 0, false)
	var dark_hit := before - b.unit.hp
	b.global_position = Vector3(lp.x + 1.0, b.global_position.y, lp.z)
	await _w(0.1)
	before = b.unit.hp
	action._apply(CombatSkills.get_skill("strike"), b, 0, false)
	var lit_hit := before - b.unit.hp
	if dark_hit * 2 > lit_hit:
		fails.append("orian: a hit in the dark did %d, in the light %d" % [dark_hit, lit_hit])
	# it dims a lantern on its own
	of._dim_t = 99.0
	await _w(0.2)
	if of.lit_count() != 5:
		fails.append("orian: did not dim a lantern (%d lit)" % of.lit_count())
	# touching a dark lantern relights it, and pins Orian when it is close
	var dark_l: Dictionary = {}
	for l: Dictionary in of.lanterns:
		if not l["lit"]:
			dark_l = l
	var dp: Vector3 = dark_l["pos"]
	b.global_position = Vector3(dp.x + 2.0, b.global_position.y, dp.z)
	hero.global_position = Vector3(dp.x, dp.y + 0.2, dp.z)
	hero.velocity = Vector3.ZERO
	await _w(0.25)
	if not dark_l["lit"] or of.relights < 1:
		fails.append("orian: touching a dark lantern did not relight it")
	if b.pinned_t <= 0.0 or b.state != &"pinned":
		fails.append("orian: not pinned in the light (state %s)" % b.state)
	# pinned, a launcher lifts it without breaking poise
	var leap := action.action_skill("leap", false)
	action._apply(leap, b, 0, false)
	await _w(0.05)
	if b.state != &"air":
		fails.append("orian: a launcher did not lift it while pinned (state %s)" % b.state)
	await _w(2.0)
	# every lantern dark starts the Eclipse; a relight breaks it and pins Orian
	b.pinned_t = 0.0
	hero.global_position = Vector3(far.x, hero.global_position.y + 0.3, far.z)
	await _w(0.2)
	for l: Dictionary in of.lanterns:
		of.dim(l)
	if of.eclipse_left < 0.0:
		fails.append("orian: no Eclipse with every lantern dark")
	of.relight(of.lanterns[2])
	if of.eclipses_broken != 1 or b.pinned_t <= 0.0:
		fails.append("orian: relighting did not break the Eclipse (%d broken)" % of.eclipses_broken)
	# a Divinity is light: it relights every lantern
	for l: Dictionary in of.lanterns:
		of.dim(l)
	of._end_eclipse(true)
	action.fill_light()
	action.cast_divinity()
	await action.divinity_cast
	await _w(0.2)
	if of.lit_count() != of.lanterns.size():
		fails.append("orian: the Divinity relit %d of %d lanterns" % [of.lit_count(), of.lanterns.size()])
	# beaten, it drops the crown box
	var pins := of.pins
	var stats := [of.relights, of.eclipses, of.eclipses_broken]
	b.unit.hp = 1
	b.pinned_t = 0.0
	b.state = &"stalk"
	action._apply(CombatSkills.get_skill("strike"), b, 0, false)
	await _w(2.5)
	if not "Orian's Lillyflower Crown Box" in drops:
		fails.append("orian: no crown box (%s)" % [drops])
	print("ORIAN dark hit %d, lit hit %d, relights %d, pins %d, eclipses %d broken %d" % [dark_hit, lit_hit, stats[0], pins, stats[1], stats[2]])


func _walk_to_point(p: Vector3, stop := 0.4, limit := 2.5) -> void:
	var t := 0.0
	while t < limit:
		var to := Vector3(p.x - hero.global_position.x, 0, p.z - hero.global_position.z)
		if to.length() < stop:
			break
		hero.scripted_input = Vector2(to.x, to.z).normalized()
		await get_tree().process_frame
		t += get_process_delta_time()
	hero.scripted_input = Vector2.ZERO


func _film_orian() -> void:
	_film_setup()
	var results := PackedStringArray()
	await _scene("meadow_mid", 0.97, "The Lantern Crown: the top of tower 4, after dark")
	_put_hero("meadow_mid")
	env.ambient_light_energy = 0.28
	sun.light_energy = 0.22
	await _w(1.0)
	_caption.text = "The tower rumbles. Something powerful stirs above"
	for k in 3:
		_shake = 1.2
		await _w(0.5)
	var b := spawn_boss("orian", hero.global_position + Vector3(5.0, 0, 0))
	var of := orian_fight
	_cine(1.6, 0.9, -4.0)
	_caption.text = "Orian, master of the Lantern Crown, has appeared"
	await _w(2.4)
	_caption.text = "It dims the lanterns one by one and strikes from the dark"
	var t := 0.0
	var cast_once := false
	var plan := [["strike", "strike", "strike"], ["cleave", "strike", "leap"], ["leap", "strike", "call"]]
	var i := 0
	var dark_tip := false
	var light_tip := false
	while is_instance_valid(b) and b.state != &"gone" and t < 150.0:
		var d := b.global_position.distance_to(hero.global_position)
		if _args.has("verbose"):
			print("orian t%.1f hp %d/%d state %s dark %s lit %d pins %d phase %d light %.0f d %.1f ecl %.1f" % [t, b.unit.hp, b.unit.max_hp(),
				b.state, b.dark, of.lit_count(), b.pins, b.phase, action.light.value, d, of.eclipse_left])
		if of.eclipse_left >= 0.0:
			_caption.text = "Every lantern is dark: relight one before the Eclipse lands"
			var dl := _nearest_lantern(of, false)
			if not dl.is_empty():
				await _walk_to_point(dl["pos"], 0.5, 3.0)
			t += 1.0
			await _w(0.2)
			continue
		if b.state == &"windup" and d < 3.6 and b._t > 0.3:
			if b.attack == "slam":
				hero.scripted_jump = true
			else:
				var away := Vector3(hero.global_position.x - b.global_position.x, 0, hero.global_position.z - b.global_position.z).normalized()
				action.dodge(Vector2(-away.z, away.x))
			await _w(0.5)
			t += 0.5
			continue
		if b.state == &"air":
			_caption.text = "Lifted out of its hold: juggle it"
			await _chain(["strike", "strike", "call"])
			t += 1.2
			continue
		if b.pinned_t > 0.0:
			_caption.text = "Pinned in the light: it takes more, and a launcher lifts it"
			await _walk_to(b, 2.0, 0.8)
			await _chain(["leap", "strike", "call"])
			t += 1.5
			continue
		if b.phase > 1 and not cast_once and action.divinity_ready():
			cast_once = true
			_caption.text = "A Divinity is light: every lantern relights at once"
			action.cast_divinity()
			await action.divinity_cast
			await _w(1.0)
			t += 2.5
			continue
		if b.dark:
			var dl := _nearest_lantern(of, false)
			if not dl.is_empty():
				var lp: Vector3 = dl["pos"]
				if not dark_tip:
					dark_tip = true
					_caption.text = "In the dark it takes almost nothing. Wait by a dark lantern"
				else:
					_caption.text = "Wait by a dark lantern for it to come close"
				var wait_at := lp + (hero.global_position - lp).normalized() * 2.2
				await _walk_to_point(wait_at, 0.4, 2.0)
				var w := 0.0
				while w < 4.0 and is_instance_valid(b) and b.state != &"gone" \
						and _flat_d(b.global_position, lp) > float(b.boss.get("pin_radius", 4.4)) - 1.4 and of.eclipse_left < 0.0:
					if b.state == &"windup" and b._t > 0.3:
						break
					await _w(0.1)
					w += 0.1
				_caption.text = "Relight it as Orian comes in: pinned in the light"
				await _walk_to_point(lp, 0.5, 1.5)
				t += w + 2.0
				continue
			# every lantern lit, but Orian keeps to the dark middle: draw it to the light
			var ll := _nearest_lantern(of, true)
			if not ll.is_empty():
				_caption.text = "Draw it out to the lantern light"
				await _walk_to_point(ll["pos"], 1.2, 2.0)
				await _w(0.6)
				t += 2.6
				continue
		if not light_tip:
			light_tip = true
			_caption.text = "In the lantern light it can be hurt"
		await _walk_to(b, 2.2, 0.8)
		await _chain(plan[i % plan.size()])
		i += 1
		await _w(0.1)
		t += 1.6
	await _w(2.6)
	results.append(_verdict("Orian beaten", not is_instance_valid(b) or b.state == &"gone", "%.0f s" % t))
	results.append(_verdict("Lanterns relit", of.relights >= 2, "%d" % of.relights))
	results.append(_verdict("Pinned in the light", of.pins >= 2, "%d times" % of.pins))
	results.append(_verdict("Eclipse", of.eclipses >= 1, "%d, broken %d" % [of.eclipses, of.eclipses_broken]))
	results.append(_verdict("Drop", "Orian's Lillyflower Crown Box" in drops, ", ".join(PackedStringArray(drops))))
	await _results_card(results, "Tower master: Orian")


func _nearest_lantern(of: OrianFight, lit: bool) -> Dictionary:
	var best: Dictionary = {}
	var bd := INF
	for l: Dictionary in of.lanterns:
		if bool(l["lit"]) != lit:
			continue
		var d := _flat_d(l["pos"], hero.global_position)
		if d < bd:
			bd = d
			best = l
	return best


static func _flat_d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _film_warrior() -> void:
	_film_setup()
	var results := PackedStringArray()
	await _scene("meadow_mid", 0.3, "Action combat: a Warrior and a pack of wild Popples")
	_put_hero("meadow_mid")
	_tough_pack(hero.global_position + Vector3(4.5, 0, 0.5), 4, 5, 1.6, 2)
	await _w(1.4)
	_caption.text = "K Leap throws a foe up and carries you with it"
	await _walk_to(_nearest(), 1.4)
	action.press_skill("leap")
	await _w(0.34)
	_caption.text = "In the air J is Air Slash; L Call sends your Popples: Lantern Burst"
	await _chain(["strike", "call"], 0.24)
	await _w(0.5)
	_caption.text = "Strike, Strike, Strike flows into Tide Flurry"
	await _fight_with(["strike", "strike", "strike"], 1)
	await _w(0.4)
	_caption.text = "Cleave, Strike, Leap: Breakwater"
	await _fight_with(["cleave", "strike", "leap"], 1)
	await _w(0.4)
	_caption.text = "Strike, Strike, Leap: Rising Arc throws it high"
	await _fight_with(["strike", "strike", "leap"], 1)
	await _w(0.4)
	_caption.text = "A red ring is a lunge coming. Dodge through it"
	var pd := await _perfect_dodge(7.0)
	_caption.text = "Perfect Dodge: time slows, the next hit lands harder"
	await _fight_with(["strike", "strike", "strike"], 1)
	results.append(_verdict("Chains fused", action.fusions_fired.size() >= 3, ", ".join(PackedStringArray(action.fusions_fired))))
	results.append(_verdict("Air combat", action.air_hits >= 2, "%d aerial hits" % action.air_hits))
	results.append(_verdict("Perfect dodge", pd, "%d" % action.perfect_dodges))
	await _w(0.6)
	if not action.light.full():
		_caption.text = "Chains with your Popples fill the Light gauge, not kills"
	var earned: bool = await _earn_light()
	if not earned:
		action.fill_light()
	results.append(_verdict("Light from chains", earned, "full from links, Popple moves and fusions"))
	clear_foes()
	_caption.text = "A Popple zone swarms: 24 wild Popples"
	spawn_pack(hero.global_position, 24, 3, 7.5)
	await _w(2.6)
	_caption.text = "The Light gauge is full, so the Divinity is ready. Q"
	await _w(1.0)
	action.cast_divinity()
	await action.divinity_cast
	_caption.text = "Tide Ascension: %d foes at once" % action.divinity_hits
	await _w(2.4)
	results.append(_verdict("Divinity", action.divinity_hits >= 10 and action.divinity_hits <= 30, "%d hit, cap 30" % action.divinity_hits))
	_caption.text = "Then it is just you, your Popples and what is left"
	await _fight_with(["leap", "strike", "call"], 2)
	await _fight_with(["strike", "strike", "strike"], 2)
	results.append(_verdict("Best combo", action.best_combo >= 6, "%d hits" % action.best_combo))
	await _results_card(results, "Warrior action combat")


func _film_classes() -> void:
	_film_setup()
	var results := PackedStringArray()
	await _scene("meadow_mid", 0.45, "The same buttons, three classes: Light Bearer")
	_put_hero("meadow_mid")
	action.set_kit("light_bearer")
	_tough_pack(hero.global_position + Vector3(4.5, 0, 0), 4, 4, 1.4, 2)
	await _w(1.2)
	_caption.text = "K Lumen Bolt from range"
	await _walk_to(_nearest(), 4.5)
	_caption.text = "Bolt, Propulse (up you go), Lumen Rain: Daybreak Lance"
	await _chain(["lumen_bolt", "propulse", "lumen_bolt"], 0.24)
	await _w(0.4)
	_caption.text = "Ward, Propulse, Bolt: Halo"
	await _fight_with(["light_ward", "propulse", "lumen_bolt"], 1, 2.2)
	await _w(0.4)
	_caption.text = "Light Ward mends and shields you and your Popples"
	await _fight_with(["light_ward", "strike", "strike"], 1)
	var lb := action.fusions_fired.size()
	results.append(_verdict("Light Bearer fused", lb >= 2, ", ".join(PackedStringArray(action.fusions_fired))))
	action.me.hp = action.me.max_hp() / 3
	if not action.light.full():
		action.fill_light()
	_caption.text = "Dawn Veil: light on the whole field, and your side mends"
	await _w(0.6)
	action.cast_divinity()
	await action.divinity_cast
	await _w(2.0)
	results.append(_verdict("Dawn Veil", action.divinity_healed > 0, "+%d HP" % action.divinity_healed))
	clear_foes()
	await _fade_to(1.0, 0.3)
	action.set_kit("beast_tamer")
	_put_hero("meadow_mid")
	_snap_camera()
	_caption.text = "Beast Tamer: your Popples are the weapon"
	await _fade_to(0.0, 0.3)
	_tough_pack(hero.global_position + Vector3(4.5, 0, 0), 4, 4, 1.4, 2)
	await _w(1.2)
	_caption.text = "Sic sends a Popple in and up. Sic, Call, Sic: Stampede"
	await _fight_with(["sic", "call", "sic"], 1, 2.5)
	await _w(0.4)
	_caption.text = "Bond Roar powers your Popples. Roar, Call, Strike: Wild Bond"
	await _fight_with(["bond_roar", "call", "strike"], 1)
	await _w(0.4)
	_caption.text = "Sic, Call, Sic again"
	await _fight_with(["sic", "call", "sic"], 1, 2.5)
	results.append(_verdict("Beast Tamer fused", action.fusions_fired.size() - lb >= 2, ", ".join(PackedStringArray(action.fusions_fired.slice(lb)))))
	results.append(_verdict("Popples fought", action.popple_hits >= 4, "%d Popple hits" % action.popple_hits))
	await _results_card(results, "Three classes")


## Sprite check: Akarima alone, then the people of the Dec 23 set as sparring foes, three at a time. Not a story fight.
func _film_cast() -> void:
	_film_setup()
	await _scene("meadow_mid", 0.3, "Sprite check: Akarima beside the new hero")
	_put_hero("meadow_mid")
	var groups := [["akarima"], ["ren", "taiga", "zeke"], ["suzu", "lyra", "keeper"]]
	var says := ["", "Ren, Taiga and Zeke as sparring foes", "Suzu, Lyra and the Lantern Keeper"]
	for g in groups.size():
		clear_foes()
		_put_hero("meadow_mid")
		if says[g] != "":
			_caption.text = says[g]
		var n := (groups[g] as Array).size()
		for i in n:
			var f := spawn_foe(String(groups[g][i]), 4, hero.global_position + Vector3(4.0 + i * 1.9, 0, 0.5 if i % 2 == 0 else -1.2))
			f.unit.hp = f.unit.max_hp() * (5 if n == 1 else 2)
		await _w(1.5)
		await _fight_with(["strike", "strike", "strike"], 1)
		await _w(0.5)
		if n > 1:
			await _fight_with(["cleave", "strike", "leap"], 1)
			await _w(0.4)
		await _fight_with(["leap", "strike", "call"], 1)
		await _w(0.6)
	for i in 5:
		if _nearest() == null:
			break
		await _fight_with(["strike", "strike", "leap"], 1)
	hero.pose("victory", 2.0)
	await _w(1.8)
	await _fade_to(1.0, 0.4)
	get_tree().quit()


func _film_boss() -> void:
	_film_setup()
	var results := PackedStringArray()
	var id := String(_args.get("boss", "gusther"))
	await _scene("meadow_mid", 0.55, "Inside a region tower, its Popples beaten")
	_put_hero("meadow_mid")
	await _w(1.0)
	_caption.text = "The tower rumbles. Something powerful is coming"
	for i in 3:
		_shake = 1.2
		await _w(0.5)
	var b := spawn_boss(id, hero.global_position + Vector3(5.5, 0, 0))
	_cine(1.6, 0.9, -4.0)
	_caption.text = "%s has appeared" % b.unit.name
	await _w(2.0)
	_caption.text = "A boss shrugs off launches until its poise breaks"
	var t := 0.0
	var plan := [["strike", "strike", "strike"], ["cleave", "strike", "leap"], ["strike", "strike", "leap"]]
	var i := 0
	var cast_once := false
	while is_instance_valid(b) and b.state != &"gone" and t < 110.0:
		if b.state == &"windup" and b.attack == "slam" and b._t > 0.62:
			_caption.text = "A wide red ring is a shockwave: jump it"
			hero.scripted_jump = true
			await _w(0.6)
			t += 0.6
			continue
		if b.state == &"lunge" and b.global_position.distance_to(hero.global_position) < 3.2:
			_caption.text = "A charge: roll through it"
			var away := Vector3(hero.global_position.x - b.global_position.x, 0, hero.global_position.z - b.global_position.z).normalized()
			action.dodge(Vector2(-away.z, away.x))
			await _w(0.5)
			t += 0.5
			continue
		if not b.unit.alive():  # beaten in the air: let it come down, so the film ends
			await _w(0.1)
			t += 0.1
			continue
		if b.state == &"air":
			_caption.text = "Staggered: launch it and juggle it"
			await _chain(["leap", "strike", "call"])
			t += 1.2
			continue
		if b.phase > 1 and not cast_once and (b.hp_ratio() < 0.35 or t > 40.0):
			cast_once = true
			if action.divinity_ready():
				_caption.text = "Finish it with the Divinity"
				action.cast_divinity()
				await action.divinity_cast
				await _w(0.8)
				t += 2.5
				continue
		if _args.has("verbose"):
			print("boss t%.1f hp %d/%d state %s poise %.0f staggers %d phase %d" % [t, b.unit.hp, b.unit.max_hp(), b.state, b.poise, b.staggers, b.phase])
		await _walk_to(b, 2.2, 0.8)
		await _chain(plan[i % plan.size()])
		i += 1
		await _w(0.1)
		t += 1.6
	await _w(2.4)
	results.append(_verdict("Boss beaten", not is_instance_valid(b) or b.state == &"gone", "%s" % id.capitalize()))
	results.append(_verdict("Drop", not drops.is_empty(), ", ".join(PackedStringArray(drops))))
	await _results_card(results, "Tower boss")


## Gusther in Thunderkiln's Storm Hall (floor 10, PP-S77): the fight plays in the hall itself. He tests you, the
## plates open at half, and at 10% he climbs the wall into the dark ("until he runs away"). Then back to the walk.
func _tower_battle(tb: Dictionary) -> void:
	var id := String(tb.get("tower_boss", _args.get("tower", "gusther")))
	_ensure_tower()
	in_tower = true
	tower_n = 10
	for w: HD2DWild in wilds:
		w.visible = false
	hero.velocity = Vector3.ZERO
	hero.global_position = tower.cell_pos(10, Vector2(18, 22)) + Vector3(0, 0.2, 0)
	for i in trail.size():
		trail[i] = hero.global_position
	for f in followers:
		f.global_position = hero.global_position + Vector3(-1.0, 0, 0.8)
	_apply_tod()
	_snap_camera()
	if _args.has("clean") or _args.has("film"):
		help.visible = false
	notice.card("Floor 10: The Storm Hall", "Break his plates and drive him off", "info")
	var b := spawn_boss(id, tower.cell_pos(10, Vector2(16, 11)))
	var fled := false
	var t := 0.0
	while t < 600.0:
		await get_tree().create_timer(0.2).timeout
		t += 0.2
		if boss_node == null or not is_instance_valid(b):
			fled = true
			break
		if float(b.unit.hp) <= float(b.unit.max_hp()) * GUSTHER_FLEE:
			fled = true
			HD2DFx.text(vp, b.global_position + Vector3(0, 2.4, 0), "Gusther runs!", Color(1, 0.9, 0.6), 1.8, 1.4, 2.4)
			var tw := b.create_tween()
			tw.tween_property(b, "global_position", b.global_position + Vector3(0, 9.0, -3.0), 1.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			await tw.finished
			break
		if _args.has("test") and t > 1.0:
			b.unit.hp = int(b.unit.max_hp() * 0.05)  # tests: skip to the end of the fight
		if _args.has("film") and t > 0.4:  # films: fight him for a while, then the plates crack and he runs
			if t < 16.0:
				await _fight_with(["strike", "strike", "leap"], 1, 1.2)
				await _fight_with(["cleave", "strike", "call"], 1, 1.2)
			else:
				b.unit.hp = int(b.unit.max_hp() * 0.08)
	await get_tree().create_timer(0.8).timeout
	HD2DSave.battle_result = {"tower": id, "result": "fled" if fled else "lost", "floor": 10}
	if _args.has("test") or _args.has("film"):
		print("HD2D tower fight: %s %s" % [id, HD2DSave.battle_result["result"]])
		get_tree().quit(0 if fled else 1)
		return
	get_tree().change_scene_to_file("res://three_d/hd2d/hd2d_slice.tscn")


## Frame 28 (Dec 24): the fight with Ren beside Zeke, on the Suiren docks after dark. Zeke fights at your side;
## Ren leaves when his guard breaks (the film's "his lantern cracks" picks up from there). -- --ren for the fight alone.
const REN_LEAVES := 0.35
func _ren_battle(party: Array = ["froggle"]) -> void:
	if _args.has("debug"):
		print("ren start %s" % [party])
	# night, as in the film: moonlight, blue ambient, the lanterns carry the warm light
	tod = 1.0
	_apply_tod()
	env.ambient_light_color = Color(0.32, 0.36, 0.6)
	env.ambient_light_energy = 0.32
	sun.light_energy = 0.22
	sun.light_color = Color(0.55, 0.62, 1.0)
	if sky_mat:
		sky_mat.sky_top_color = Color(0.02, 0.03, 0.08)
		sky_mat.sky_horizon_color = Color(0.08, 0.1, 0.2)
		sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
		sky_mat.ground_bottom_color = sky_mat.sky_top_color
	env.fog_light_color = Color(0.1, 0.12, 0.22)
	# moonlight on the fighters: a soft cool light that keeps with you, so the night stays dark but you can read the fight
	var moon := OmniLight3D.new()
	moon.light_color = Color(0.72, 0.8, 1.0)
	moon.light_energy = 1.3
	moon.omni_range = 7.5
	moon.shadow_enabled = false
	hero.add_child(moon)
	moon.position = Vector3(0, 3.2, 1.2)
	for w: HD2DWild in wilds:
		w.visible = false
	# on the rooftops over Suiren, as in the Ren film (Jerome, Dec 24: "Yes, please ... So it's aligned")
	var roofs := HD2DRooftops.new()
	vp.add_child(roofs)
	roofs.build(pitch * world.prop_lean)
	hero.velocity = Vector3.ZERO
	hero.global_position = roofs.spawn + Vector3(0, 0.1, 0)
	for i in trail.size():
		trail[i] = hero.global_position
	for f in followers:
		f.global_position = hero.global_position + Vector3(-1.0, 0, 0.8)
	_snap_camera()
	if _args.has("clean") or _args.has("film"):
		help.visible = false
	var z := HD2DNpc.new()
	vp.add_child(z)
	z.setup("zeke_ally", "Zeke", HD2DSprites.sheet("zeke") if HD2DSprites.on else "res://assets/sprites/hd2d/zeke-young.json", pitch, "e")
	z.global_position = hero.global_position + Vector3(-1.2, 0, -0.6)
	notice.card("Ren", "Break his guard, with Zeke beside you", "info")
	var b := spawn_boss("ren", hero.global_position + Vector3(4.5, 0, -1.0))
	var left := false
	var t := 0.0
	var zt := 0.0
	while t < 600.0:
		await get_tree().create_timer(0.2).timeout
		t += 0.2
		zt += 0.2
		if boss_node == null or not is_instance_valid(b):
			break
		if _args.has("debug") and int(t * 5) % 25 == 0:
			print("ren t %.1f hp %d/%d zeke %.1f" % [t, b.unit.hp, b.unit.max_hp(), z.global_position.distance_to(b.global_position)])
		# Zeke keeps close to Ren and cuts in every so often
		var to := b.global_position - z.global_position
		to.y = 0.0
		if to.length() > 1.6:
			z.walk_to(b.global_position - to.normalized() * 1.3, 3.2)
		elif zt > 1.4:
			zt = 0.0
			z.face_toward(b.global_position)
			z.sprite.play("slash1" if randf() < 0.5 else "slash2", z.facing, true)
			var dmg := maxi(1, int(b.unit.max_hp() * 0.045))
			b.unit.hp = maxi(1, int(b.unit.hp) - dmg)
			b.react({"amount": dmg, "knock": 0.2}, z.global_position)
			HD2DFx.text(vp, b.global_position + Vector3(0, 1.8, 0), str(dmg), Color(1, 0.8, 0.6), 1.0, 0.6, 1.0)
		if float(b.unit.hp) <= float(b.unit.max_hp()) * REN_LEAVES:
			left = true
			HD2DFx.text(vp, b.global_position + Vector3(0, 2.2, 0), "Ren's guard breaks!", Color(0.85, 0.75, 1.0), 1.8, 1.4, 2.4)
			HD2DFx.puff(vp, b.global_position + Vector3(0, 0.8, 0), Color(0.7, 0.5, 1.0, 0.9), 50, 0.2)
			var tw := b.create_tween()
			tw.tween_property(b, "scale", Vector3(0.05, 1.0, 0.05), 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			await tw.finished
			b.visible = false
			z.face_toward(hero.global_position)
			break
		if _args.has("test") and t > 1.0 and t < 1.3:
			b.unit.hp = int(b.unit.max_hp() * 0.4)  # tests: skip to near the end once; Zeke lands the last cuts
		if _args.has("film") and t > 0.4:
			if t < 14.0:
				await _fight_with(["strike", "strike", "leap"], 1, 1.2)
				await _fight_with(["cleave", "strike", "call"], 1, 1.2)
			else:
				b.unit.hp = int(b.unit.max_hp() * 0.3)
	await get_tree().create_timer(0.8).timeout
	HD2DSave.battle_result = {"ren": "fled" if left else "lost"}
	if _args.has("test") or _args.has("film"):
		print("HD2D ren fight: %s" % HD2DSave.battle_result["ren"])
		get_tree().quit(0 if left else 1)
		return
	get_tree().change_scene_to_file("res://three_d/hd2d/hd2d_slice.tscn")


## Frame 24 (Dec 24): training with Zeke, a spar at dusk by the north bridge. He fights you with his wooden sword;
## it ends when you have landed enough on him (half his health). -- --spar for the spar alone.
const SPAR_ENDS := 0.5
func _spar_battle() -> void:
	tod = 0.75
	_apply_tod()
	for w: HD2DWild in wilds:
		w.visible = false
	# at Zeke's camp at dusk, by his fire, as in the camp film (Jerome, Dec 24: "Yes, please ... So it's aligned")
	hero.velocity = Vector3.ZERO
	hero.global_position = dry_spot(Vector3(51.5, 0.0, -25.2), 5) + Vector3(0, 0.1, 0)
	var camp_zeke: HD2DNpc = npcs.get("zeke")
	if camp_zeke != null:
		camp_zeke.visible = false  # he is the one you spar with
	for i in trail.size():
		trail[i] = hero.global_position
	for f in followers:
		f.global_position = hero.global_position + Vector3(-1.0, 0, 0.8)
	_snap_camera()
	if _args.has("clean") or _args.has("film"):
		help.visible = false
	notice.card("Training with Zeke", "Show him what you've got", "info")
	var b := spawn_boss("zeke", hero.global_position + Vector3(3.5, 0, -0.5))
	var done := false
	var t := 0.0
	while t < 600.0:
		await get_tree().create_timer(0.2).timeout
		t += 0.2
		if boss_node == null or not is_instance_valid(b):
			done = true
			break
		if float(b.unit.hp) <= float(b.unit.max_hp()) * SPAR_ENDS:
			done = true
			HD2DFx.text(vp, b.global_position + Vector3(0, 2.2, 0), "Zeke: \"Not bad.\"", Color(1, 0.9, 0.6), 1.8, 1.4, 2.4)
			b.set_physics_process(false)
			await get_tree().create_timer(1.4).timeout
			break
		if _args.has("test") and t > 1.0 and t < 1.3:
			b.unit.hp = int(b.unit.max_hp() * 0.45)
		if _args.has("film") and t > 0.4:
			if t < 12.0:
				await _fight_with(["strike", "strike", "leap"], 1, 1.2)
				await _fight_with(["cleave", "strike", "call"], 1, 1.2)
			else:
				b.unit.hp = int(b.unit.max_hp() * 0.45)
		if chain_hp_low():
			break
	await get_tree().create_timer(0.6).timeout
	HD2DSave.battle_result = {"spar": "done" if done else "lost"}
	if _args.has("test") or _args.has("film"):
		print("HD2D spar: %s" % HD2DSave.battle_result["spar"])
		get_tree().quit(0 if done else 1)
		return
	get_tree().change_scene_to_file("res://three_d/hd2d/hd2d_slice.tscn")


## The spar never knocks you out: when your health runs low, Zeke calls it.
func chain_hp_low() -> bool:
	return chain != null and float(chain.hp) <= float(chain.max_hp) * 0.15


## -- --air: how long a launched foe stays up (Jerome, Dec 24: "they stay in the air a little bit too long, which can
## be exploited"). Each case launches a fresh foe the way the hero's moves do and times it until it lands (cap 20 s).
func _air_checks() -> void:
	action.set_process(false)  # the timing alone: no one else hits it
	for fl in followers:
		fl.process_mode = Node.PROCESS_MODE_DISABLED
		fl.visible = false
	var cases := [
		["one launcher", false, 0.0, 0.0],
		["launcher, then air hits every 0.3 s", false, 0.3, 0.0],
		["launcher again every 0.7 s", false, 0.0, 0.7],
		["boss staggered, then air hits every 0.3 s", true, 0.3, 0.0],
	]
	for c in cases:
		var at := hero.global_position + Vector3(2.5, 0, 0)
		var f: HD2DFoe
		if bool(c[1]):
			f = spawn_boss("gusther", at)
		else:
			f = spawn_foe("mudlet", 30, at)
		f.unit.extra["no_ko"] = true
		await get_tree().create_timer(0.4).timeout
		f.state = &"stalk"
		if bool(c[1]):
			f.poise = float(f.boss.get("poise", 80))  # its poise is broken: the next hit staggers it into the air
		f.react({"amount": 1, "launch": 3.4 if not bool(c[1]) else 2.6, "knock": 0.0}, hero.global_position)
		var t := 0.0
		var next_hit := float(c[2])
		var next_launch := float(c[3])
		while f.state == &"air" and t < float(_args.get("aircap", 20)):
			await get_tree().physics_frame
			var dt := get_physics_process_delta_time()
			t += dt
			if float(c[2]) > 0.0 and t >= next_hit:
				next_hit += float(c[2])
				f.unit.hp = f.unit.max_hp()
				f.react({"amount": 1, "launch": 0.0, "knock": 0.0}, hero.global_position, true)
			if float(c[3]) > 0.0 and t >= next_launch:
				next_launch += float(c[3])
				f.react({"amount": 1, "launch": 3.4, "knock": 0.0}, hero.global_position)
		print("AIR %-42s %5.2f s in the air%s  (lifts %d, top %.1f)" % [String(c[0]), t, " (still up at the cap)" if t >= float(_args.get("aircap", 20)) else "", f.holds, f.max_air])
		f.queue_free()
		foe_nodes.erase(f)
		action.foes.erase(f)
		await get_tree().create_timer(0.3).timeout
	get_tree().quit()

