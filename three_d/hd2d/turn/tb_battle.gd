class_name TBBattle
extends Node
## Popple Pets turn-based battle, HD-2D, first pass. FFTA on the GBA for the field (a terraced map you cross with
## MP, Jump limits on steps, a CT turn order), Dofus for the turn itself (AP and MP from gear, a cast bar, the
## spell's range on the grid, a showcase on every turn), and Re:Chain of Memories for the flow: up to 3 casts in a
## turn form a chain, each landed link gives back 1 MP to reposition, and a chain in a fusion's order fires it.
## Height matters (damage, range from above, knockback off ledges hurts), and Divinity hits the whole field.
##
## Play: open three_d/hd2d/turn/tb_battle.tscn, F6. Click or arrows + Enter to move; 1-4 pick a skill, click or
## Enter to cast; Space ends the turn; Q / E turn the camera; I opens the team menu (gear is set before the first
## turn); D casts Divinity when the gauge is full; F2 lets the battle play itself.
## Args: -- --test (checks, exit code), -- --film (captioned demo for video), -- --shots=DIR.

const BOARD := "res://data/combat/boards/suiren_yard.json"
const FRAME := Vector2i(960, 540)
const FOV := 20.0
const VIEW_H := 11.5          ## world units visible top to bottom
const PITCH := 34.0
const MAX_LINKS := 3

signal turn_done()

var cfg: Dictionary
var board: TBRules.Board
var view: TBBoardView
var k := 1.0                   ## the board's scale: with the Dec 23 sprites every tile grows as the people did (44 / 30)
var body := 1.0                ## the units' scale on it: 30% under the board's (PP-S72), so people stand to tiles and trees
var units: Array = []          ## CombatUnit
var actors := {}               ## CombatUnit -> TBActor
var ct: Array = []
var bag: Array = []
var cur: CombatUnit
var ap := 0
var mp := 0
var moved := false
var acted := false
var chain: Array = []          ## skill ids cast this turn
var chains := {0: PoppleChain.new(), 1: PoppleChain.new()}  ## each side's Popple chains and Light (shared core)
var chain_log: Array = []  ## every Popple chain move, for the checks
var light_at_cast: Array = []  ## Light on the gauge each time Divinity was cast
var light_log: Array = []  ## [event, Light before, Light after] for events that must not add Light
var divinity_id := ""
var selected := -1             ## skill index on the bar, -1 = moving
var cursor := Vector2i(-1, -1)
var round_no := 0
var over := false
var winner := -1
var auto := false
var film := false
var in_formation := true
var log: Array = []            ## event lines (tests and the film's results card)
var fusions_fired: Array = []
var falls: Array = []
var dojo: Dictionary = {}       ## the dojo set when this is a dojo fight

var vp: SubViewport
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var hud: TBHud
var menu: TBTeamMenu
var yaw := deg_to_rad(45.0)
var _yaw_shown := 999.0
var pitch := deg_to_rad(PITCH)
var focus := Vector3.ZERO
var zoom := 1.0
var _shake := 0.0
var _args := {}
var _from_world := {}          ## set when the world opened this fight: back to Suiren when it ends
var _busy := false
var _rng := RandomNumberGenerator.new()
var _script := {}              ## film: unit id -> Array of turns (each an Array of steps)
var _caption: Label
var _fade: ColorRect


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_rng.seed = 1217
	HD2DSprites.read_args(_args)
	k = HD2DSprites.SCALE if HD2DSprites.on else 1.0
	HD2DSprites.size = float(_args.get("size", HD2DSprites.ACTION_SIZE)) if HD2DSprites.on else 1.0
	body = k * HD2DSprites.size
	HD2DFx.grow = body
	if _args.has("test"):
		_checks.call_deferred()
		return
	if not _args.has("dojo") and not HD2DSave.battle.is_empty():  # started from the world (first-hour demo)
		_from_world = HD2DSave.battle.duplicate()
		HD2DSave.battle = {}
		for k in ["dojo", "fight", "level"]:
			_args[k] = str(_from_world.get(k, ""))
		if _from_world.has("board"):  # a fight that brings its own team (the snowball fight's handheld Popples)
			_args["board"] = str(_from_world["board"])
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(String(_args.get("board", BOARD))))
	cfg = d if d is Dictionary else {}
	if _args.has("dojo"):
		_dojo_setup(String(_args["dojo"]), String(_args.get("fight", "hall_1")), int(_args.get("level", 6)))
	board = TBRules.Board.from_dict(cfg)
	_build_view()
	view = TBBoardView.new()
	view.name = "Board"
	view.k = k
	vp.add_child(view)
	view.build(board)
	for ud: Dictionary in cfg.get("units", []):
		_dress(ud)
		var u := CombatUnit.from_dict(ud)
		units.append(u)
		var a := TBActor.new()
		vp.add_child(a)
		a.setup(u, view, pitch)
		a.facing = Vector2i(int(ud.get("facing", [0, 1])[0]), int(ud.get("facing", [0, 1])[1]))
		a.place(Vector2i(int(ud["cell"][0]), int(ud["cell"][1])))
		actors[u] = a
		ct.append(_rng.randf_range(0.0, 30.0))
	_setup_chains()
	bag = (cfg.get("bag", []) as Array).duplicate()
	var opened := Divinity.unlocked(cfg.get("towers_cleared", []))
	divinity_id = String(opened[0]) if not opened.is_empty() else ""
	_build_hud()
	focus = view.centre()
	_apply_camera()
	if _args.has("sizes"):
		(func() -> void:
			await get_tree().create_timer(float(String(_args["sizes"]).split(",")[0]), true, false, true).timeout
			var first: PixelSprite3D = null
			for n in find_children("*", "PixelSprite3D", true, false):
				first = n; break
			HD2DSprites.audit(self, first, "turn-based board %s" % String(_args.get("dojo", "")))
			get_tree().quit()).call_deferred()
	if _args.has("shots"):
		_shots.call_deferred(String(_args["shots"]))
	elif _args.has("film"):
		film = true
		auto = true
		if String(_args["film"]) == "dojo":
			_film_dojo.call_deferred()
		elif String(_args["film"]) == "cast":
			_film_cast.call_deferred()
		else:
			_film.call_deferred()
	else:
		if _args.has("auto"):  # both sides play themselves (checks of a fight setup; prints who won)
			auto = true
			Engine.time_scale = float(_args.get("speed", "1"))
		_run.call_deferred()


# --- view --------------------------------------------------------------------------------------------------------

## The Dec 23 sprites on this field: the new sheet for each unit that has one. A person the set draws loses the tint
## that told recoloured heroes apart.
func _dress(ud: Dictionary) -> void:
	if not HD2DSprites.on:
		return
	var id := String(ud.get("id", ""))
	var was := String(ud.get("sheet", ""))
	ud["sheet"] = HD2DSprites.fit(was, id)
	if was.get_file().begins_with("hero-boy") and HD2DSave.hero == "mika" and (String(ud.get("name", "")) == "You" or id in ["you", "hero", "player"]):
		ud["sheet"] = HD2DSprites.sheet("girl")  # you picked Mika
	if (HD2DSprites.data().get("by_unit", {}) as Dictionary).has(id):
		ud.erase("tint")


func _exit_tree() -> void:
	HD2DFx.grow = 1.0
	HD2DSprites.size = 1.0


func _build_view() -> void:
	vp = SubViewport.new()
	vp.size = FRAME * 2 if HD2DSprites.size < 1.0 else FRAME  # smaller units, same drawing: the frame has the pixels for it
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.positional_shadow_atlas_size = 2048
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	var display := TextureRect.new()
	display.texture = vp.get_texture()
	display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	display.stretch_mode = TextureRect.STRETCH_SCALE
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var post := ShaderMaterial.new()
	post.shader = preload("res://three_d/hd2d/tilt_shift.gdshader")
	if HD2DSprites.size < 1.0:  # units stand on the far rows too: the blur stays off them
		post.set_shader_parameter(&"focus_half", 0.34)
	display.material = post
	layer.add_child(display)
	cam = Camera3D.new()
	cam.fov = FOV
	cam.near = 4.0
	cam.far = 200.0
	vp.add_child(cam)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 80.0
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.rotation = Vector3(deg_to_rad(-52.0), deg_to_rad(28.0), 0.0)
	vp.add_child(sun)
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.42, 0.6, 0.86)
	sm.sky_horizon_color = Color(0.86, 0.84, 0.8)
	sm.ground_bottom_color = Color(0.2, 0.18, 0.22)
	sm.ground_horizon_color = Color(0.6, 0.58, 0.56)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.78)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	hud = TBHud.new()
	layer.add_child(hud)
	hud.skill_pressed.connect(func(i: int): if _player_ready(): _pick_skill(i))
	hud.end_pressed.connect(func(): if _player_ready(): _end_turn())
	hud.divinity_pressed.connect(func(): if _player_ready() and _divinity_ready(): _do_divinity())
	menu = TBTeamMenu.new()
	layer.add_child(menu)
	menu.closed.connect(func():
		_setup_chains()  # new gear can change the matching sets
		_refresh_bar())
	hud.hide_bar()
	_refresh_gauge()


func _cam_offset() -> Vector3:
	var dist := VIEW_H * k * zoom / (2.0 * tan(deg_to_rad(FOV) / 2.0))
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist


func _apply_camera() -> void:
	var shake := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), 0) * _shake * 0.15
	cam.global_position = focus + _cam_offset()
	cam.look_at(focus, Vector3.UP)
	cam.position += cam.global_transform.basis * shake
	if absf(_yaw_shown - yaw) > 0.0001:
		_yaw_shown = yaw
		view.face(yaw, pitch)
		for u in actors:
			(actors[u] as TBActor).set_yaw(yaw, pitch)


func _process(delta: float) -> void:
	if cam == null:
		return
	_shake = maxf(0.0, _shake - delta * 3.0)
	_apply_camera()


## Ease the camera to look at `at` with `z` zoom (1 = the whole board). Awaitable.
func _cam_to(at: Vector3, z: float, t := 0.45) -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "focus", at, t).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(self, "zoom", z, t).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	await tw.finished


func _turn_camera(steps: int) -> void:
	var tw := create_tween()
	tw.tween_property(self, "yaw", yaw + deg_to_rad(90.0) * steps, 0.55).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	await tw.finished


# --- turn loop ---------------------------------------------------------------------------------------------------

func _run() -> void:
	await _enter()
	hud.say("Formation: press I to set gear, any other key to begin")
	in_formation = not auto  # a fight that plays itself starts at once
	if auto:
		hud.say("")
	await _formation_wait()
	await _loop()


func _formation_wait() -> void:
	while in_formation:
		await get_tree().process_frame


func _enter() -> void:
	# units drop in from above, the camera eases from high and wide to the board
	zoom = 1.5
	pitch = deg_to_rad(52.0)
	for u in actors:
		var a: TBActor = actors[u]
		a.visible = false
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "zoom", 1.0, 1.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(self, "pitch", deg_to_rad(PITCH), 1.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	hud.cast_caption("%s  -  %s" % [cfg.get("name", "Battle"), cfg.get("subtitle", "")], TBHud.PAPER)
	var nth := 0
	for u in actors:
		var a: TBActor = actors[u]
		var home := a.position
		a.position = home + Vector3(0, 4.0 * k, 0)
		a.visible = true
		var dt := create_tween()
		dt.tween_interval(0.25 + 0.08 * nth)
		dt.tween_property(a, "position", home, 0.32).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		dt.tween_callback(func(): HD2DFx.puff(vp, a.global_position + Vector3(0, 0.1, 0), Color(0.9, 0.88, 0.8, 0.9), 10, 0.09))
		nth += 1
	await tw.finished
	_yaw_shown = 999.0
	_apply_camera()


func _loop() -> void:
	while not over:
		var speeds := units.map(func(u: CombatUnit) -> int: return u.speed())
		var alive := units.map(func(u: CombatUnit) -> bool: return u.alive())
		var i := TBRules.next_turn(ct, speeds, alive)
		if i < 0:
			break
		cur = units[i]
		await _take_turn()
		ct[i] = float(ct[i]) - TBRules.ct_spent(moved, acted)
		_check_end()
	await _results()
	if _args.has("auto") and _from_world.is_empty():
		print("TB auto: %s won" % ("your side" if winner == 0 else "the other side"))
		get_tree().quit()
		return
	Engine.time_scale = 1.0
	if not _from_world.is_empty():
		HD2DSave.battle_result = {"fight": String(_from_world.get("fight", "")), "won": winner == 0}
		HD2DSave.boot = {"mode": "continue"}
		get_tree().change_scene_to_file("res://three_d/hd2d/hd2d_slice.tscn")


func _timeline() -> void:
	var speeds := units.map(func(u: CombatUnit) -> int: return u.speed())
	var alive := units.map(func(u: CombatUnit) -> bool: return u.alive())
	var nxt := TBRules.preview(ct, speeds, alive, 7)
	var order: Array = [cur] if cur != null else []
	for i in nxt:
		order.append(units[i])
	hud.set_timeline(order)


func _take_turn() -> void:
	round_no += 1
	ap = cur.max_ap()
	mp = cur.max_mp()
	moved = false
	acted = false
	chain.clear()
	if cur.kind == "master":
		(chains[cur.side] as PoppleChain).new_turn()
	selected = -1
	cur.tick_buffs()
	var a: TBActor = actors[cur]
	_timeline()
	hud.set_chain([], "")
	view.mark("turn", [a.cell])
	await _cam_to(a.position + Vector3(0, 0.6 * k, 0), 0.82, 0.4)
	var sub := "%s  ·  AP %d  MP %d" % [_cls(cur), ap, mp]
	await hud.showcase(cur, sub)
	_refresh_bar()
	var plan: Array = _film_turn(cur)
	if film:
		log.append("turn %s at %s AP %d MP %d plan %d" % [cur.name, (actors[cur] as TBActor).cell, ap, mp, plan.size()])
	if not plan.is_empty():
		await _run_plan(plan)
	elif cur.side == 0 and not auto:
		_show_moves()
		await turn_done
	else:
		await _ai_turn(cur)
	view.clear_marks()
	hud.show_target("")
	await get_tree().create_timer(0.15).timeout


func _end_turn() -> void:
	view.clear_marks()
	turn_done.emit()


func _player_ready() -> bool:
	return cur != null and cur.side == 0 and not auto and not _busy and not over and not menu.visible


func _cls(u: CombatUnit) -> String:
	return {"warrior": "Warrior", "light_bearer": "Light Bearer", "beast_tamer": "Beast Tamer"}.get(u.class_id, "Popple")


func _refresh_bar() -> void:
	if cur == null:
		return
	var sk := cur.skills.map(func(id: String) -> Dictionary: return CombatSkills.get_skill(id))
	hud.show_unit(cur, ap, mp, sk, selected, cur.side == 0 and not auto and chain.size() < MAX_LINKS)
	_refresh_gauge()
	var names := chain.map(func(id: String) -> String: return String(CombatSkills.get_skill(id).get("name", id)))
	var hint := ""
	if chain.size() > 0 and chain.size() < MAX_LINKS:
		var open := CombatSkills.open_fusions(chain, cur.skills)
		if not open.is_empty():
			var f: Dictionary = open[0]
			hint = "next: %s  >  %s" % [CombatSkills.get_skill(String(f["links"][chain.size()])).get("name", ""), f["name"]]
	hud.set_chain(names, hint)


## Each side's Popple chains: its master and the Popples out with them set the matching-set Resonance.
func _setup_chains() -> void:
	for side in [0, 1]:
		var m: CombatUnit = null
		for u: CombatUnit in units:
			if u.side == side and u.kind == "master" and u.alive():
				m = u
				break
		var pops: Array = units.filter(func(p: CombatUnit) -> bool: return m != null and p.kind == "popple" and p.owner_id == m.id)
		(chains[side] as PoppleChain).setup(m, pops)


## The player's party on this field against the shared roster caps (masters by region reached, Popples, field of six).
func _party_counts(side: int) -> Dictionary:
	var m := units.filter(func(u: CombatUnit) -> bool: return u.side == side and u.kind == "master").size()
	var p := units.filter(func(u: CombatUnit) -> bool: return u.side == side and u.kind == "popple").size()
	var region := String(cfg.get("region", "hunto"))
	return {"masters": m, "popples": p, "max_masters": Roster.masters_in_fight({"masters": [{}, {}, {}], "regions_reached": [region]}, "turn_based"),
		"max_popples": Roster.popples_in_fight("turn_based"), "field": int(((Roster.data().get("caps", {}) as Dictionary).get("turn_based", {}) as Dictionary).get("field", 6))}


func _refresh_bonds() -> void:
	for u: CombatUnit in units:
		if u.kind == "popple":
			(actors[u] as TBActor).set_bond(float((chains[u.side] as PoppleChain).bond(u)) / PoppleChain.bond_max())


func _refresh_gauge() -> void:
	_refresh_bonds()
	var d := Divinity.get_def(divinity_id)
	hud.set_gauge(int(round((chains[0] as PoppleChain).light.value)), int(LightGauge.cap()), String(d.get("name", "")), _divinity_ready())


func _divinity_ready() -> bool:
	return divinity_id != "" and cur != null and cur.side == 0 and cur.kind == "master" and (chains[0] as PoppleChain).ready()


func _occupied(except: CombatUnit = null) -> Dictionary:
	var out := {}
	for u: CombatUnit in units:
		if u.alive() and u != except:
			out[(actors[u] as TBActor).cell] = u
	return out


func _side_cells(side: int) -> Dictionary:
	var out := {}
	for u: CombatUnit in units:
		if u.alive() and u.side == side:
			out[(actors[u] as TBActor).cell] = u
	return out


func _unit_at(c: Vector2i) -> CombatUnit:
	for u: CombatUnit in units:
		if u.alive() and (actors[u] as TBActor).cell == c:
			return u
	return null


func _reach(u: CombatUnit) -> Dictionary:
	var a: TBActor = actors[u]
	return TBRules.reach(board, a.cell, mp, u.jump(), _side_cells(1 - u.side), _side_cells(u.side))


func _show_moves() -> void:
	view.clear_marks("aim")
	view.clear_marks("area")
	if selected < 0:
		view.mark("move", _reach(cur).keys())


# --- player input ------------------------------------------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if cam == null or menu.visible:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		var k := (e as InputEventKey).physical_keycode
		if in_formation:
			if k == KEY_I:
				menu.open(units, bag, true)
			else:
				in_formation = false
			return
		match k:
			KEY_Q: _turn_camera(-1)
			KEY_E: _turn_camera(1)
			KEY_I: menu.open(units, bag, false)
			KEY_F2:
				auto = not auto
				if auto and cur != null and cur.side == 0:
					_end_turn()
		if not _player_ready():
			return
		match k:
			KEY_1, KEY_2, KEY_3, KEY_4:
				_pick_skill(k - KEY_1)
			KEY_ESCAPE:
				selected = -1
				_refresh_bar()
				_show_moves()
			KEY_SPACE:
				_end_turn()
			KEY_D:
				if _divinity_ready():
					_do_divinity()
			KEY_UP, KEY_W: _move_cursor(Vector2i(0, -1))
			KEY_DOWN, KEY_S: _move_cursor(Vector2i(0, 1))
			KEY_LEFT, KEY_A: _move_cursor(Vector2i(-1, 0))
			KEY_RIGHT: _move_cursor(Vector2i(1, 0))
			KEY_ENTER, KEY_KP_ENTER:
				_confirm(cursor)
	elif e is InputEventMouseMotion and _player_ready():
		_hover(view.pick(cam, _to_vp((e as InputEventMouseMotion).position)))
	elif e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and _player_ready():
		_confirm(view.pick(cam, _to_vp((e as InputEventMouseButton).position)))


func _to_vp(p: Vector2) -> Vector2:
	var vr := get_viewport().get_visible_rect().size
	return p / vr * Vector2(vp.size)


func _move_cursor(d: Vector2i) -> void:
	# arrows move in screen space: rotate by the camera's quarter turn
	var q := int(round(fposmod(rad_to_deg(yaw) - 45.0, 360.0) / 90.0)) % 4
	var g := d
	for i in q:
		g = Vector2i(-g.y, g.x)
	if cursor.x < 0:
		cursor = (actors[cur] as TBActor).cell
	_hover(Vector2i(clampi(cursor.x + g.x, 0, board.size.x - 1), clampi(cursor.y + g.y, 0, board.size.y - 1)))


func _hover(c: Vector2i) -> void:
	if not board.in_bounds(c):
		return
	cursor = c
	view.mark("cursor", [c])
	var u := _unit_at(c)
	var a: TBActor = actors[cur]
	if selected >= 0:
		var sk := CombatSkills.get_skill(String(cur.skills[selected]))
		if TBRules.can_target(board, sk, a.cell, c):
			view.mark("area", TBRules.shape_cells(board, sk, a.cell, c))
		else:
			view.clear_marks("area")
		if u != null and int(sk.get("power", 0)) > 0 and u.side != cur.side:
			var r := CombatResolve.hit(sk, cur, u, _ctx(cur, u, a.cell, (actors[u] as TBActor).cell, chain.size()))
			hud.show_target("%s  HP %d/%d\n%s: about %d" % [u.name, u.hp, u.max_hp(), sk["name"], r.amount])
			return
	else:
		var reach := _reach(cur)
		if reach.has(c):
			view.mark("path", TBRules.path(board, a.cell, c, mp, cur.jump(), _side_cells(1 - cur.side)))
		else:
			view.clear_marks("path")
	hud.show_target("" if u == null else "%s  Lv %d  HP %d/%d\n%s" % [u.name, u.level, u.hp, u.max_hp(), _cls(u)])


func _pick_skill(i: int) -> void:
	if i < 0 or i >= cur.skills.size() or chain.size() >= MAX_LINKS:
		return
	var sk := CombatSkills.get_skill(String(cur.skills[i]))
	if int(sk.get("ap", 2)) > ap:
		return
	selected = i if selected != i else -1
	_refresh_bar()
	view.clear_marks("move")
	view.clear_marks("path")
	if selected >= 0:
		var a: TBActor = actors[cur]
		view.mark("ally" if sk.get("ally", false) else "aim", TBRules.target_cells(board, sk, a.cell))
		hud.cast_caption(String(sk["name"]), Color(String(sk.get("color", "#ffffff"))))
	else:
		_show_moves()


func _confirm(c: Vector2i) -> void:
	if not board.in_bounds(c):
		return
	var a: TBActor = actors[cur]
	if selected >= 0:
		var sk := CombatSkills.get_skill(String(cur.skills[selected]))
		if TBRules.can_target(board, sk, a.cell, c):
			_busy = true
			await _cast(cur, String(cur.skills[selected]), c)
			selected = -1
			_busy = false
			_after_action()
	elif _reach(cur).has(c):
		_busy = true
		await _move(cur, c)
		_busy = false
		_after_action()


func _after_action() -> void:
	if over:
		turn_done.emit()
		return
	_refresh_bar()
	_show_moves()


# --- acting ------------------------------------------------------------------------------------------------------

func _move(u: CombatUnit, to: Vector2i) -> void:
	var a: TBActor = actors[u]
	var steps := TBRules.path(board, a.cell, to, mp, u.jump(), _side_cells(1 - u.side))
	if steps.is_empty():
		return
	var spent := int(TBRules.reach(board, a.cell, mp, u.jump(), _side_cells(1 - u.side), _side_cells(u.side)).get(to, steps.size()))
	view.clear_marks("move")
	view.mark("path", steps)
	var tw := create_tween()
	tw.tween_property(self, "focus", view.cell_pos(to) + Vector3(0, 0.6 * k, 0), 0.25 * steps.size()).set_ease(Tween.EASE_IN_OUT)
	await a.walk(steps)
	mp -= spent
	moved = true
	view.clear_marks("path")
	view.mark("turn", [a.cell])
	_refresh_bar()


func _ctx(att: CombatUnit, def: CombatUnit, ac: Vector2i, dc: Vector2i, step: int, fusion := false) -> Dictionary:
	var da: TBActor = actors[def]
	return {"mode": "turn", "height_diff": board.height(ac) - board.height(dc), "chain_step": step, "fusion": fusion,
		"flank": CombatResolve.flank(ac, dc, da.facing), "rng": null if film or _args.has("test") else _rng}


## One link of a chain. Awaitable.
func _cast(u: CombatUnit, id: String, target: Vector2i) -> void:
	var sk := CombatSkills.get_skill(id)
	var a: TBActor = actors[u]
	var step := chain.size()
	ap -= int(sk.get("ap", 2))
	acted = true
	chain.append(id)
	view.clear_marks()
	a.face_dir(TBRules.facing_from(a.cell, target))
	a.idle()
	var col := Color(String(sk.get("color", "#ffffff")))
	hud.cast_caption(String(sk["name"]) + ("" if step == 0 else "  x%d" % (step + 1)), col)
	HD2DFx.text(vp, a.global_position + Vector3(0, a.height + 0.4 * body, 0), String(sk["name"]), col, 1.1, 0.4, 0.9)
	var tp := view.cell_pos(target)
	await _cam_to((a.position + tp) * 0.5 + Vector3(0, 0.6 * k, 0), 0.62, 0.22)
	var landed := false
	if sk.get("call", false):
		landed = await _call(u, target, sk, step)
	elif sk.get("leap", false):
		var land := _land_cell(a.cell, target)
		if land != a.cell:
			await a.leap_to(land, 1.2 + 0.25 * absi(board.height(land) - board.height(a.cell)))
		a.face_dir(TBRules.facing_from(a.cell, target))
		a.lunge_at(tp, 0.25, 0.12)
		landed = await _apply(u, sk, a.cell, target, step)
	elif sk.get("bolt", false):
		a.cast_pose()
		await _bolt(a.position + Vector3(0, a.height * 0.6, 0), tp + Vector3(0, 0.6 * body, 0), col)
		landed = await _apply(u, sk, a.cell, target, step)
	elif String(sk.get("kind", "")) == "support":
		a.cast_pose()
		await get_tree().create_timer(0.2).timeout
		landed = await _apply(u, sk, a.cell, target, step)
	else:
		a.lunge_at(tp)
		await get_tree().create_timer(0.12).timeout
		HD2DFx.arc(vp, a.global_position + Vector3(0, 0.7 * body, 0) + (tp - a.position).normalized() * 0.4 * body, (tp - a.position).normalized(), col, 0.55 * body)
		landed = await _apply(u, sk, a.cell, target, step)
		await get_tree().create_timer(0.2).timeout
	if landed and u.kind == "master":
		var finisher := chain.size() == MAX_LINKS and not CombatSkills.fuse(chain).is_empty()
		await _popple_chain(u, sk, target, step, finisher)
	if landed and String(sk.get("kind", "")) != "support":
		var gain := CombatSkills.momentum_mp()
		mp += gain
		HD2DFx.text(vp, a.global_position + Vector3(0, a.height + 0.1 * body, 0), "+%d MP" % gain, TBHud.MP_C, 1.0, 0.6, 0.8)
	log.append("%s used %s" % [u.name, sk["name"]])
	if chain.size() == MAX_LINKS:
		var f := CombatSkills.fuse(chain)
		if not f.is_empty():
			await _fusion(u, f, target)
	_refresh_bar()
	await _cam_to(a.position + Vector3(0, 0.6 * k, 0), 0.82, 0.3)
	_check_end()


## A master's landed link becomes a Popple chain move when a bonded Popple is within reach (proximity) or its
## bond gauge is full: the Popple joins the link, Resonance plays between them and Light builds. Awaitable.
func _popple_chain(u: CombatUnit, sk: Dictionary, target: Vector2i, step: int, finisher := false) -> void:
	var lg: PoppleChain = chains[u.side]
	var ua: TBActor = actors[u]
	var p := lg.partner(u, units, "turn", func(q: CombatUnit) -> float:
		return float(TBRules.manhattan((actors[q] as TBActor).cell, ua.cell)))
	if p == null:
		return
	var pa: TBActor = actors[p]
	var close := TBRules.manhattan(pa.cell, ua.cell) <= int(PoppleChain.proximity("turn"))
	var res := lg.chain_move(u, p, close, finisher)
	var t := _unit_at(target)
	# the Popple joins the link: on its first join this turn it rushes in for a quick hit on a foe
	if bool(res["first"]) and t != null and t.alive() and t.side != u.side and String(sk.get("kind", "")) != "support":
		var land := _land_cell(pa.cell, target)
		if land != pa.cell and TBRules.manhattan(pa.cell, target) > 1:
			await pa.leap_to(land, 0.9, 0.24)
		pa.face_dir(TBRules.facing_from(pa.cell, target))
		pa.lunge_at(view.cell_pos(target), 0.25, 0.1)
		await _hit(p, t, CombatSkills.get_skill(String(p.skills[0])), pa.cell, step, false, 0.5)
	await _resonance_fx(ua, pa, float(res["resonance"]), int(round(float(res["gain"]))), bool(res["by_bond"]), bool(res["matching"]))
	chain_log.append(res.merged({"master": u.id, "popple": p.id, "close": close, "finisher": finisher, "cast_index": light_at_cast.size()}))
	log.append("%s chain move with %s: +%d Light (Resonance x%.2f%s%s)" % [u.name, p.name, int(round(float(res["gain"]))), float(res["resonance"]),
		", Lillyflower match" if res["matching"] else "", ", full bond" if res["by_bond"] else ""])
	_refresh_gauge()


## Resonance between a master and a Popple: a ribbon of light between them, rings at their feet, the Light gained.
## Brighter and pinker with a matching set (Lillyflower).
func _resonance_fx(a: TBActor, b: TBActor, res: float, gain: int, by_bond: bool, matching := false) -> void:
	var setc := Color("ffc8e6") if matching else Color("fff3c0")
	var from := a.global_position + Vector3(0, 0.8 * body, 0)
	var to := b.global_position + Vector3(0, 0.5 * body, 0)
	var beads: Array = []
	var n := 10
	for i in n:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.14, 0.14) * (1.0 + (res - 1.0)) * body
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = setc
		q.material = m
		mi.mesh = q
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vp.add_child(mi)
		beads.append(mi)
	var glow := OmniLight3D.new()
	glow.light_color = setc
	glow.omni_range = 3.0
	glow.light_energy = 1.2 * res
	vp.add_child(glow)
	_ring(a.global_position, setc, 1.1)
	_ring(b.global_position, setc, 0.9)
	HD2DFx.text(vp, (from + to) * 0.5 + Vector3(0, 0.9 * body, 0), ("Resonance x%.2f  set match" % res) if matching else ("Resonance x%.2f" % res if res > 1.01 else "Resonance"), setc, 1.1, 0.5, 1.1)
	HD2DFx.text(vp, a.global_position + Vector3(0, a.height + 0.6 * body, 0), "+%d Light" % gain, Color(1, 0.95, 0.7), 1.2, 0.7, 1.0)
	if by_bond:
		HD2DFx.text(vp, b.global_position + Vector3(0, b.height + 0.5 * body, 0), "Bond full!", Color(1, 0.8, 0.5), 1.0, 0.6, 1.0)
	var tw := create_tween()
	tw.tween_method(func(g: float) -> void:
		for i in n:
			var f := fposmod(float(i) / n + g * 2.0, 1.0)
			(beads[i] as Node3D).global_position = from.lerp(to, f) + Vector3(0, sin(f * PI) * 0.6, 0)
		glow.global_position = from.lerp(to, 0.5) + Vector3(0, 0.6 * body, 0), 0.0, 1.0, 0.7)
	await tw.finished
	for mi: Node in beads:
		mi.queue_free()
	glow.queue_free()


## Where a Leap lands: the free cell next to the target nearest the caster (any height).
func _land_cell(from: Vector2i, target: Vector2i) -> Vector2i:
	var occ := _occupied()
	var best := from
	var bd := 999
	for d: Vector2i in TBRules.DIRS:
		var c := target + d
		if c != from and (not board.walkable(c) or occ.has(c)):
			continue
		var dd := TBRules.manhattan(c, from)
		if dd < bd:
			bd = dd
			best = c
	return best


func _bolt(from: Vector3, to: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.14 * body
	sm.height = 0.28 * body
	mi.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 2.5
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp.add_child(mi)
	mi.global_position = from
	var light := OmniLight3D.new()
	light.light_color = col
	light.omni_range = 2.5
	light.light_energy = 1.6
	mi.add_child(light)
	var tw := create_tween()
	var dist := from.distance_to(to)
	tw.tween_method(func(g: float) -> void:
		mi.global_position = from.lerp(to, g) + Vector3(0, sin(g * PI) * 0.4 * dist / 4.0, 0), 0.0, 1.0, clampf(dist * 0.06, 0.15, 0.4))
	await tw.finished
	HD2DFx.puff(vp, to, Color(col, 0.9), 14, 0.1)
	mi.queue_free()


## Apply a skill's hits on every unit it covers. Returns true when something was hit or helped.
func _apply(u: CombatUnit, sk: Dictionary, from: Vector2i, target: Vector2i, step: int, fusion := false) -> bool:
	var cells := TBRules.shape_cells(board, sk, from, target)
	var hit_any := false
	var col := Color(String(sk.get("color", "#ffffff")))
	for c: Vector2i in cells:
		var t := _unit_at(c)
		if t == null:
			continue
		var ta: TBActor = actors[t]
		if String(sk.get("kind", "")) == "support":
			if t.side != u.side:
				continue
			if sk.has("heal"):
				var n := t.heal(float(sk["heal"]))
				HD2DFx.text(vp, ta.global_position + Vector3(0, ta.height + 0.2 * body, 0), "+%d" % n, Color(0.6, 1, 0.65), 1.2, 0.8, 0.9)
			if sk.has("buff"):
				t.add_buff("pwr", float(sk["buff"].get("pwr", 1.2)), int(sk["buff"].get("turns", 2)))
				HD2DFx.text(vp, ta.global_position + Vector3(0, ta.height + 0.2 * body, 0), "POW up", Color(1, 0.75, 0.45), 1.0, 0.8, 0.9)
			HD2DFx.puff(vp, ta.global_position + Vector3(0, 0.6 * body, 0), Color(col, 0.9), 12, 0.1)
			ta.update_bar()
			hit_any = true
			continue
		if t.side == u.side:
			continue
		hit_any = true
		await _hit(u, t, sk, from, step, fusion)
		if not t.alive():
			continue
		if sk.has("slow"):  # frost: the target's turns come round slower for a while (PP-S124)
			t.add_buff("spd", float(sk["slow"].get("spd", 0.6)), int(sk["slow"].get("turns", 2)))
			HD2DFx.puff(vp, ta.global_position + Vector3(0, 0.6, 0), Color(0.85, 0.95, 1.0, 0.9), 10, 0.1)
		var push := int(sk.get("push", 0))
		if push > 0:
			await _knock(t, TBRules.facing_from(from, ta.cell), push)
		if int(sk.get("rise", 0)) > 0 and fusion:
			await ta.launched(1.6)
			var extra := maxi(1, int(round(t.max_hp() * 0.06)))
			_damage(t, extra, Color(1, 0.85, 0.6), "slam")
	return hit_any


func _hit(u: CombatUnit, t: CombatUnit, sk: Dictionary, from: Vector2i, step: int, fusion: bool, scale := 1.0) -> void:
	var ta: TBActor = actors[t]
	var ctx := _ctx(u, t, from, ta.cell, step, fusion)
	ctx["power_scale"] = scale
	var r := CombatResolve.hit(sk, u, t, ctx)
	if u.kind == "popple":
		(chains[u.side] as PoppleChain).feed_bond(u, "hit")
	var col := Color(1, 1, 1)
	if r.type_mult > 1.01:
		col = Color(1, 0.85, 0.4)
	elif r.type_mult < 0.99:
		col = Color(0.75, 0.8, 0.9)
	var note := ""
	if int(ctx["height_diff"]) > 0:
		note = "high ground"
	elif String(ctx["flank"]) == "rear":
		note = "from behind"
	_damage(t, r.amount, col, note, Vector3((actors[u] as TBActor).position))
	_shake = maxf(_shake, 0.4 if not fusion else 1.0)


func _damage(t: CombatUnit, n: int, col: Color, note := "", from := Vector3.INF) -> void:
	var ta: TBActor = actors[t]
	t.hp = maxi(0, t.hp - n)
	HD2DFx.text(vp, ta.global_position + Vector3(0, ta.height + 0.15 * body, 0), str(n), col, 1.5, 0.8, 0.9)
	if note != "":
		HD2DFx.text(vp, ta.global_position + Vector3(0, ta.height + 0.55 * body, 0), note, Color(0.85, 0.95, 1.0), 0.9, 0.5, 0.9)
	ta.recoil(from if from != Vector3.INF else ta.position + Vector3(0, 0, -1))
	HD2DFx.puff(vp, ta.global_position + Vector3(0, 0.6 * body, 0), Color(1, 0.95, 0.8, 0.9), 10, 0.09)
	if t.kind == "popple":
		(chains[t.side] as PoppleChain).feed_bond(t, "hit_taken")
	if not t.alive():
		ta.faint()
		log.append("%s fainted" % t.name)
	_refresh_gauge()


func _knock(t: CombatUnit, dir: Vector2i, n: int) -> void:
	var ta: TBActor = actors[t]
	var k := TBRules.knock(board, ta.cell, dir, n, _occupied(t))
	if (k["path"] as Array).size() > 0:
		await ta.knocked(k["path"], int(k["fell"]))
	var frac := TBRules.fall_frac(int(k["fell"]))
	if frac > 0.0:
		_damage(t, maxi(1, int(round(t.max_hp() * frac))), Color(1, 0.7, 0.5), "fell %d" % int(k["fell"]))
		falls.append("%s fell %d levels" % [t.name, int(k["fell"])])
	elif k["bumped"] and (k["path"] as Array).is_empty():
		_damage(t, maxi(1, int(round(t.max_hp() * TBRules.BUMP))), Color(0.9, 0.9, 0.9), "bump")


## Call: every Popple bonded to the caster within 4 cells of the target rushes in and strikes. Awaitable.
func _call(u: CombatUnit, target: Vector2i, sk: Dictionary, step: int) -> bool:
	var a: TBActor = actors[u]
	a.cast_pose()
	var t := _unit_at(target)
	if t == null or t.side == u.side:
		return false
	var any := false
	for p: CombatUnit in units:
		if not p.alive() or p.kind != "popple" or p.owner_id != u.id:
			continue
		var pa: TBActor = actors[p]
		if TBRules.manhattan(pa.cell, target) > 4:
			continue
		HD2DFx.emote(pa, "!", Color(1, 0.85, 0.5), pa.height + 0.3 * body, 0.6)
		var land := _land_cell(pa.cell, target)
		if land != pa.cell:
			await pa.leap_to(land, 0.9, 0.3)
		pa.face_dir(TBRules.facing_from(pa.cell, target))
		pa.lunge_at(view.cell_pos(target), 0.25, 0.1)
		var bite := CombatSkills.get_skill(String(p.skills[0]))
		await _hit(p, t, bite, pa.cell, step, false, 0.8)
		any = true
		if not t.alive():
			break
	return any


func _fusion(u: CombatUnit, f: Dictionary, target: Vector2i) -> void:
	var a: TBActor = actors[u]
	var col := Color(String(f.get("color", "#ffd27a")))
	fusions_fired.append(String(f["name"]))
	log.append("%s fused %s" % [u.name, f["name"]])
	hud.cast_caption("FUSION  %s" % f["name"], col)
	await _cam_to(a.position.lerp(view.cell_pos(target), 0.5) + Vector3(0, 0.6 * k, 0), 0.5, 0.25)
	_flash(col)
	var sk := f.duplicate()
	sk["shape"] = {"line": "line", "burst": "burst"}.get(String(f.get("kind", "")), "single")
	var t := _unit_at(target)
	match String(f.get("kind", "single")):
		"pack":
			var pops: Array = units.filter(func(p: CombatUnit) -> bool: return p.alive() and p.kind == "popple" and p.owner_id == u.id)
			if t != null:
				for p: CombatUnit in pops:
					var pa: TBActor = actors[p]
					var land := _land_cell(pa.cell, target)
					if land != pa.cell:
						await pa.leap_to(land, 1.1, 0.26)
					pa.face_dir(TBRules.facing_from(pa.cell, target))
					pa.lunge_at(view.cell_pos(target), 0.3, 0.1)
				if t.alive():
					await _hit(u, t, sk, a.cell, 2, true)
		"launch":
			if t != null:
				a.lunge_at(view.cell_pos(target), 0.35, 0.12)
			await _apply(u, sk, a.cell, target, 2, true)
		_:
			a.cast_pose()
			if String(f.get("kind", "")) == "burst":
				_ring(view.cell_pos(target), col, float(f.get("radius", 1)) + 0.5)
			await _apply(u, sk, a.cell, target, 2, true)
	if f.has("heal_allies"):
		for p: CombatUnit in units:
			if p.alive() and p.side == u.side:
				p.heal(float(f["heal_allies"]))
				(actors[p] as TBActor).update_bar()
	await get_tree().create_timer(0.3).timeout


func _flash(col: Color) -> void:
	var r := ColorRect.new()
	r.color = Color(col, 0.0)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(r)
	var tw := r.create_tween()
	tw.tween_property(r, "color:a", 0.45, 0.06)
	tw.tween_property(r, "color:a", 0.0, 0.35)
	tw.tween_callback(r.queue_free)
	_shake = 1.2


func _ring(at: Vector3, col: Color, radius: float) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.85
	tm.outer_radius = 1.0
	mi.mesh = tm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(col, 0.8)
	m.emission_enabled = true
	m.emission = col
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp.add_child(mi)
	mi.global_position = at + Vector3(0, 0.15, 0)
	mi.scale = Vector3(0.2, 0.2, 0.2)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius * k, 0.4, radius * k), 0.35).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.45)
	tw.chain().tween_callback(mi.queue_free)


# --- Divinity ----------------------------------------------------------------------------------------------------

func _do_divinity() -> void:
	_busy = true
	var d := Divinity.get_def(divinity_id)
	var col := Color(String(d.get("color", "#7fd0ff")))
	(chains[cur.side] as PoppleChain).spend()
	acted = true
	_refresh_gauge()
	view.clear_marks()
	hud.hide_bar()
	var a: TBActor = actors[cur]
	a.cast_pose()
	hud.cast_caption("DIVINITY  %s" % d["name"], col)
	var targets := Divinity.targets(d, "turn", cur, units)
	log.append("%s cast Divinity %s on %d" % [cur.name, d["name"], targets.size()])
	# the sky dims, the camera lifts over the whole field
	var amb := env.ambient_light_energy
	var sun_e := sun.light_energy
	var tw := create_tween().set_parallel(true)
	tw.tween_property(env, "ambient_light_energy", amb * 0.45, 0.6)
	tw.tween_property(sun, "light_energy", sun_e * 0.35, 0.6)
	tw.tween_property(self, "pitch", deg_to_rad(58.0), 0.9).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(self, "zoom", 1.12, 0.9).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(self, "focus", view.centre(), 0.9).set_ease(Tween.EASE_IN_OUT)
	view.mark("divine", board.cells().filter(func(c: Vector2i) -> bool: return board.walkable(c)))
	await tw.finished
	_flash(col)
	var pillars: Array = []
	for t: CombatUnit in targets:
		var ta: TBActor = actors[t]
		pillars.append(_pillar(ta.global_position, col))
		await get_tree().create_timer(0.09).timeout
	await get_tree().create_timer(0.35).timeout
	for t: CombatUnit in targets:
		match String(d.get("kind", "damage")):
			"damage":
				var sk := {"id": d["id"], "name": d["name"], "kind": "spirit", "element": d.get("element", "light"), "power": int(d.get("power", 70))}
				var r := CombatResolve.hit(sk, cur, t, {"mode": "turn", "fusion": false})
				_damage(t, r.amount, col, "")
			"heal":
				var n := t.heal(float(d.get("heal", 0.3)))
				var ta2: TBActor = actors[t]
				HD2DFx.text(vp, ta2.global_position + Vector3(0, ta2.height + 0.2, 0), "+%d" % n, Color(0.6, 1, 0.65), 1.4, 0.8, 0.9)
				ta2.update_bar()
			"buff":
				t.add_buff("pwr", float(d["buff"].get("pwr", 1.25)), int(d["buff"].get("turns", 3)))
		await get_tree().create_timer(0.07).timeout
	_shake = 1.6
	await get_tree().create_timer(0.6).timeout
	for p: Node in pillars:
		var m: StandardMaterial3D = (p as MeshInstance3D).material_override
		var ft := p.create_tween()
		ft.tween_property(m, "albedo_color:a", 0.0, 0.4)
		ft.tween_callback(p.queue_free)
	view.clear_marks("divine")
	var back := create_tween().set_parallel(true)
	back.tween_property(env, "ambient_light_energy", amb, 0.6)
	back.tween_property(sun, "light_energy", sun_e, 0.6)
	back.tween_property(self, "pitch", deg_to_rad(PITCH), 0.6)
	await back.finished
	_busy = false
	_check_end()
	_refresh_bar()


func _pillar(at: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.38 * k
	cm.bottom_radius = 0.42 * k
	cm.height = 9.0
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(col, 0.55)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp.add_child(mi)
	mi.global_position = at + Vector3(0, 4.5, 0)
	mi.scale = Vector3(0.1, 1, 0.1)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(1, 1, 1), 0.2).set_ease(Tween.EASE_OUT)
	var l := OmniLight3D.new()
	l.light_color = col
	l.omni_range = 3.0
	l.light_energy = 2.0
	mi.add_child(l)
	l.position = Vector3(0, -3.8, 0)
	return mi


# --- AI ----------------------------------------------------------------------------------------------------------

## A plain AI: try every cell it can reach (and staying), every skill it can pay for, every target; score damage,
## a knockback that drops the target off a ledge, a kill, and the high ground. Then chain while AP lasts.
func _ai_turn(u: CombatUnit) -> void:
	await get_tree().create_timer(0.2).timeout
	for n in MAX_LINKS:
		if over or not u.alive():
			return
		var best := _ai_best(u, n == 0 or mp > 0)
		if best.is_empty():
			break
		var a: TBActor = actors[u]
		if best["cell"] != a.cell:
			await _move(u, best["cell"])
		await _cast(u, String(best["skill"]), best["target"])
		await get_tree().create_timer(0.15).timeout
	if over or not u.alive():
		return
	# no more casts: close in on (or hold) the nearest foe with what MP is left
	var a2: TBActor = actors[u]
	if mp > 0 and not _reach(u).is_empty():
		var goals: Array = []
		for f: CombatUnit in units:
			if f.alive() and f.side != u.side:
				goals += _melee_spots(f)
		var bc := _approach(u, goals)
		if bc != a2.cell:
			await _move(u, bc)


func _nearest(c: Vector2i, cells: Dictionary) -> int:
	var b := 999
	for k: Vector2i in cells:
		b = mini(b, TBRules.manhattan(c, k))
	return b


func _ai_best(u: CombatUnit, may_move: bool) -> Dictionary:
	var a: TBActor = actors[u]
	var spots: Array = [a.cell]
	if may_move:
		spots += _reach(u).keys()
	var best := {}
	var bs := 0.0
	var occ := _occupied(u)
	for c: Vector2i in spots:
		for id in u.skills:
			var sk := CombatSkills.get_skill(String(id))
			if int(sk.get("ap", 2)) > ap:
				continue
			for tc: Vector2i in TBRules.target_cells(board, sk, c):
				var t: CombatUnit = occ.get(tc)
				if t == null:
					continue
				var score := 0.0
				if String(sk.get("kind", "")) == "support":
					if t.side == u.side and sk.has("heal") and t.hp < t.max_hp() * 0.55:
						score = 40.0
					elif sk.has("buff") and chain.size() == 0 and u.kind == "master":
						score = 8.0
					else:
						continue
				elif t.side == u.side:
					continue
				else:
					var r := CombatResolve.hit(sk, u, t, {"mode": "turn", "height_diff": board.height(c) - board.height(tc), "chain_step": chain.size(), "flank": CombatResolve.flank(c, tc, (actors[t] as TBActor).facing)})
					score = float(r.amount)
					if sk.get("call", false):
						score = 9.0 * units.filter(func(p: CombatUnit) -> bool: return p.alive() and p.owner_id == u.id and TBRules.manhattan((actors[p] as TBActor).cell, tc) <= 4).size()
					if r.amount >= t.hp:
						score += 25.0
					if int(sk.get("push", 0)) > 0:
						var k := TBRules.knock(board, tc, TBRules.facing_from(c, tc), int(sk["push"]), occ)
						score += 30.0 * TBRules.fall_frac(int(k["fell"])) * 10.0
					score += 2.0 * (board.height(c) - board.height(tc))
					var nxt := chain.duplicate()
					nxt.append(String(id))
					if not CombatSkills.open_fusions(nxt, u.skills).is_empty():
						score += 6.0 * nxt.size()
				if c != a.cell:
					score -= 0.5
				if u.kind == "popple" and u.owner_id != "":
					var owner: CombatUnit = units.filter(func(m: CombatUnit) -> bool: return m.id == u.owner_id).front() if units.any(func(m: CombatUnit) -> bool: return m.id == u.owner_id) else null
					if owner != null and owner.alive() and TBRules.manhattan(c, (actors[owner] as TBActor).cell) <= int(PoppleChain.proximity("turn")):
						score += 8.0  # Popples fight beside their master: that is where chain moves (and Light) come from
				if score > bs:
					bs = score
					best = {"cell": c, "skill": String(id), "target": tc}
	return best


# --- end -----------------------------------------------------------------------------------------------------------

func _check_end() -> void:
	if over:
		return
	for s in [0, 1]:
		if units.filter(func(u: CombatUnit) -> bool: return u.alive() and u.side == s).is_empty():
			over = true
			winner = 1 - s
			turn_done.emit()
			return


func _results() -> void:
	hud.hide_bar()
	var t := "VICTORY" if winner == 0 else "DEFEAT"
	if winner == 0 and not dojo.is_empty():
		var gained := DojoBattles.exp_for(dojo, units.filter(func(u: CombatUnit) -> bool: return u.side == 1))
		t += "   +%d EXP (dojo x%.1f)" % [gained, float(dojo.get("exp_mult", 1.5))]
		log.append("EXP %d" % gained)
	hud.cast_caption(t, TBHud.GOLD if winner == 0 else TBHud.FOE)
	for u: CombatUnit in units:
		if u.side == winner:
			(actors[u] as TBActor).cheer()
	await get_tree().create_timer(2.0).timeout


## A dojo fight: the board and party from the board file, the foes from the dojo set at the player's level.
func _dojo_setup(dojo_id: String, fight: String, level: int) -> void:
	dojo = DojoBattles.load_dojo(dojo_id)
	if dojo.is_empty():
		push_error("TB: no dojo %s" % dojo_id)
		return
	var keep: Array = (cfg.get("units", []) as Array).filter(func(u: Dictionary) -> bool: return int(u.get("side", 0)) == 0)
	var towers: Array = cfg.get("towers_cleared", [])
	cfg = DojoBattles.setup(dojo, fight, level, keep)
	cfg["towers_cleared"] = towers  # until the save carries tower clears (interface request)


# --- film, shots and checks ----------------------------------------------------------------------------------------

func _film_turn(u: CombatUnit) -> Array:
	if not film or not _script.has(u.id):
		return []
	var turns: Array = _script[u.id]
	if turns.is_empty():
		return []
	return turns.pop_front()


## A scripted turn: ["move", cell] / ["cast", skill_id, cell] / ["divinity"] / ["camera", steps] / ["say", text].
func _run_plan(plan: Array) -> void:
	for st: Array in plan:
		if over:
			return
		match String(st[0]):
			"move":
				await get_tree().create_timer(0.3).timeout
				view.mark("move", _reach(cur).keys())
				await get_tree().create_timer(0.45).timeout
				await _move(cur, st[1])
			"cast":
				var csk := CombatSkills.get_skill(String(st[1]))
				if int(csk.get("ap", 2)) > ap or not TBRules.can_target(board, csk, (actors[cur] as TBActor).cell, st[2]):
					log.append("film step skipped: %s" % st[1])
					continue
				var idx := cur.skills.find(String(st[1]))
				selected = idx
				_refresh_bar()
				var sk := CombatSkills.get_skill(String(st[1]))
				view.mark("aim", TBRules.target_cells(board, sk, (actors[cur] as TBActor).cell))
				view.mark("area", TBRules.shape_cells(board, sk, (actors[cur] as TBActor).cell, st[2]))
				view.mark("cursor", [st[2]])
				await get_tree().create_timer(0.5).timeout
				await _cast(cur, String(st[1]), st[2])
				selected = -1
				await get_tree().create_timer(0.2).timeout
			"divinity":
				if not _divinity_ready():
					log.append("film step skipped: Divinity before Light is full")
					continue
				await get_tree().create_timer(0.4).timeout
				light_at_cast.append((chains[cur.side] as PoppleChain).light.value)
				await _do_divinity()
			"light":
				# Divinity once Light is full; until then another chain turn with the Popples
				if _divinity_ready():
					_say("Light is full: Divinity, the tide tower's spell, hits the whole field")
					await get_tree().create_timer(0.4).timeout
					light_at_cast.append((chains[cur.side] as PoppleChain).light.value)
					await _do_divinity()
				else:
					_say("Light builds only from chain moves with Popples (Light %d of %d)" % [int((chains[cur.side] as PoppleChain).light.value), int(LightGauge.cap())])
					await _film_fuse(st[1])
			"fuse":
				await _film_fuse(st[1])
			"ledge":
				var pick := _ledge_plan(cur)
				if not pick.is_empty():
					if pick["cell"] != (actors[cur] as TBActor).cell:
						view.mark("move", _reach(cur).keys())
						await get_tree().create_timer(0.4).timeout
						await _move(cur, pick["cell"])
					var sk := CombatSkills.get_skill(String(pick["skill"]))
					view.mark("aim", TBRules.target_cells(board, sk, (actors[cur] as TBActor).cell))
					view.mark("cursor", [pick["target"]])
					await get_tree().create_timer(0.5).timeout
					await _cast(cur, String(pick["skill"]), pick["target"])
				else:
					log.append("film: no ledge push open")
			"camera":
				await _turn_camera(int(st[1]))
			"say":
				_say(String(st[1]))
			"wait":
				await get_tree().create_timer(float(st[1])).timeout


## Film: Strike, Strike, then step back with the MP the hits gave and Leap in: the Rising Arc fusion, every step
## inside the rules (reach, AP, range). `target_id` is the foe to aim at, or "" for the nearest one.
func _film_fuse(target_id: String) -> void:
	var a: TBActor = actors[cur]
	var foes := units.filter(func(u: CombatUnit) -> bool: return u.alive() and u.side != cur.side and (target_id == "" or u.id == target_id))
	if foes.is_empty():
		log.append("film: no foe to fuse on")
		return
	foes.sort_custom(func(x: CombatUnit, y: CombatUnit) -> bool:
		return TBRules.manhattan((actors[x] as TBActor).cell, a.cell) < TBRules.manhattan((actors[y] as TBActor).cell, a.cell))
	var strike := CombatSkills.get_skill("strike")
	var t: CombatUnit = foes[0]
	var reach0 := _reach(cur)
	for f: CombatUnit in foes:
		var fc: Vector2i = (actors[f] as TBActor).cell
		if TBRules.can_target(board, strike, a.cell, fc) or reach0.keys().any(func(c: Vector2i) -> bool: return TBRules.can_target(board, strike, c, fc)):
			t = f
			break
	# 1. walk next to the target, on its level or one step from it
	if not TBRules.can_target(board, strike, a.cell, (actors[t] as TBActor).cell):
		var reach := _reach(cur)
		var best := Vector2i(-1, -1)
		var bc := 999
		for c: Vector2i in reach:
			if TBRules.can_target(board, strike, c, (actors[t] as TBActor).cell) and int(reach[c]) < bc:
				bc = int(reach[c])
				best = c
		if best.x < 0:
			# nobody in reach this turn: close in, and try the chain again on Sora's next turn
			_say("Out of reach: Sora closes in, and chains next turn")
			var near := _approach(cur, _melee_spots(t))
			if near != a.cell:
				await _run_plan([["move", near]])
			(_script[cur.id] as Array).push_front([["fuse", target_id], ["wait", 0.4], ["camera", 1], ["say", ""]])
			return
		await _run_plan([["move", best]])
	for i in 2:
		if not t.alive():
			return
		await _run_plan([["cast", "strike", (actors[t] as TBActor).cell]])
	if not t.alive():
		return
	# 2. the momentum MP: step back to Leap range
	var leap := CombatSkills.get_skill("leap")
	var tc: Vector2i = (actors[t] as TBActor).cell
	if not TBRules.can_target(board, leap, a.cell, tc):
		var reach2 := _reach(cur)
		var spot := Vector2i(-1, -1)
		for c: Vector2i in reach2:
			if TBRules.can_target(board, leap, c, tc):
				spot = c
				break
		if spot.x < 0:
			log.append("film: no Leap spot")
			return
		_say("Each landed link gives back 1 MP: step back, then Leap in")
		await _run_plan([["move", spot]])
	_say("Strike > Strike > Leap fuses: Rising Arc")
	await _run_plan([["cast", "leap", tc]])

## Where `u` should walk this turn to get closest, by walking cost, to any of `goals` (cliffs and Jump included).
## Returns the unit's own cell when no goal can be walked to.
func _approach(u: CombatUnit, goals: Array) -> Vector2i:
	var a: TBActor = actors[u]
	var foes := _side_cells(1 - u.side)
	var allies := _side_cells(u.side)
	var best_path: Array[Vector2i] = []
	for g: Vector2i in goals:
		if not board.walkable(g) or foes.has(g) or (allies.has(g) and g != a.cell):
			continue
		var p := TBRules.path(board, a.cell, g, 99, u.jump(), foes)
		if not p.is_empty() and (best_path.is_empty() or p.size() < best_path.size()):
			best_path = p
	if best_path.is_empty():
		return a.cell
	var reach := _reach(u)
	var end := a.cell
	for c: Vector2i in best_path:
		if reach.has(c):
			end = c
		elif TBRules.reach(board, a.cell, mp, u.jump(), foes, {}).has(c):
			continue  # an ally stands there: walk through, keep going
		else:
			break
	return end


## Cells next to `t` from which a melee skill can reach it (same level or one step).
func _melee_spots(t: CombatUnit) -> Array:
	var tc: Vector2i = (actors[t] as TBActor).cell
	var out: Array = []
	for d: Vector2i in TBRules.DIRS:
		var c := tc + d
		if board.walkable(c) and absi(board.height(c) - board.height(tc)) <= 1:
			out.append(c)
	return out


## The best knockback for `u` that drops a foe 2 or more levels (for the film's ledge beat): {cell, skill, target}.
func _ledge_plan(u: CombatUnit) -> Dictionary:
	var spots: Array = [(actors[u] as TBActor).cell] + _reach(u).keys()
	var occ := _occupied(u)
	var best := {}
	var bf := 0.0
	for c: Vector2i in spots:
		for id in u.skills:
			var sk := CombatSkills.get_skill(String(id))
			if int(sk.get("push", 0)) <= 0 or int(sk.get("ap", 2)) > ap:
				continue
			for tc: Vector2i in TBRules.target_cells(board, sk, c):
				var t: CombatUnit = occ.get(tc)
				if t == null or t.side == u.side:
					continue
				var k := TBRules.knock(board, tc, TBRules.facing_from(c, tc), int(sk["push"]), occ)
				var f := TBRules.fall_frac(int(k["fell"]))
				if f > bf:
					bf = f
					best = {"cell": c, "skill": String(id), "target": tc}
	return best


## Light added by chain moves before the first Divinity cast.
func _gained_before_cast() -> float:
	var g := 0.0
	for c: Dictionary in chain_log:
		if int(c.get("cast_index", 0)) == 0:
			g += float(c["gain"])
	return g


func _film_setup() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.05, 0.04, 0.08, 1.0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	# the film caption on a translucent ink plate in the fine type, as the part one slice's help and captions
	_caption = HD2DUI.label("", HD2DUI.CREAM, false, true, true)
	_caption.add_theme_stylebox_override(&"normal", HD2DUI.plate_style())
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_caption.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_caption.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_caption.position.y -= 74
	layer.add_child(_caption)


func _say(t: String) -> void:
	if _caption:
		_caption.text = t
		_caption.visible = t != ""


func _fade_to(a: float, t: float) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", a, t)
	await tw.finished


func _w(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _film() -> void:
	_film_setup()
	var ren: CombatUnit = units.filter(func(u: CombatUnit) -> bool: return u.id == "ren")[0]
	var fox: CombatUnit = units.filter(func(u: CombatUnit) -> bool: return u.id == "foxkit")[0]
	_say("Popple Pets  -  turn-based battle, pass 3: Light and Popple chain moves")
	await _fade_to(0.0, 0.6)
	await _enter()
	await _w(0.6)
	# formation: the team menu, gear sets AP and MP
	_say("Formation: the team menu. Gear sets AP, MP and Jump.")
	menu.open(units, bag, true)
	await _w(1.2)
	menu.select_row(CombatGear.slots("master").find("feet"))
	await _w(0.6)
	var mp0 := ren.max_mp()
	menu.cycle(1)
	await _w(0.9)
	menu.cycle(1)
	await _w(0.7)
	menu.cycle(-1)
	await _w(1.0)
	var ap0 := ren.max_ap()
	menu.select_row(CombatGear.slots("master").find("charm"))
	await _w(0.4)
	menu.cycle(-1)  # Koi Charm (the list wraps: none, Heron Charm, Koi Charm)
	await _w(1.2)
	var ap1 := ren.max_ap()
	var mp1 := ren.max_mp()
	menu.select_member(2)  # Fox Kit: Froggle keeps its Lillyflower armband for set Resonance
	await _w(0.8)
	var j0 := fox.jump()
	menu.select_row(0)
	for n in 3:  # step through the armbands to the Spring Collar
		menu.cycle(1)
		await _w(0.7)
		if fox.jump() > j0:
			break
	await _w(0.7)
	var j1 := fox.jump()
	menu.select_member(0)
	menu.set_tab(1)
	_say("Skills and the fusions they chain into")
	await _w(2.2)
	menu.close()
	_say("")
	# the scripted turns; everyone else plays on the AI
	_script = {
		"ren": [
			[["say", "Sora steps to the mound's edge and Tide Cleave knocks a foe off. Froggle is close, so it joins: a chain move"], ["ledge"], ["wait", 0.5], ["say", ""]],
			[["say", "Three links with the Popples beside Sora. Each Popple that joins builds Light; Lillyflower sets build more"], ["fuse", ""], ["wait", 0.4], ["camera", 1], ["say", ""]],
			[["light", ""], ["wait", 0.6], ["camera", -1], ["say", ""]],
			[["light", ""], ["wait", 0.6], ["say", ""]],
			[["light", ""], ["wait", 0.6], ["say", ""]],
		],
	}
	var turns := 0
	var after_cast := 0
	while not over and turns < 40 and after_cast < 3:
		var speeds := units.map(func(u: CombatUnit) -> int: return u.speed())
		var alive := units.map(func(u: CombatUnit) -> bool: return u.alive())
		var i := TBRules.next_turn(ct, speeds, alive)
		cur = units[i]
		await _take_turn()
		ct[i] = float(ct[i]) - TBRules.ct_spent(moved, acted)
		_check_end()
		turns += 1
		if not light_at_cast.is_empty():
			after_cast += 1
	var results := PackedStringArray()
	results.append(_verdict("Gear sets AP and MP", mp1 == mp0 + 1 and ap1 == ap0 + 1, "Ferry-Step Boots MP %d to %d, Koi Charm AP %d to %d" % [mp0, mp1, ap0, ap1]))
	results.append(_verdict("Gear sets Jump", j1 == j0 + 1, "Spring Collar: Fox Kit Jump %d to %d" % [j0, j1]))
	results.append(_verdict("Fusion from a 3-link chain", fusions_fired.has("Rising Arc"), "fired: %s" % ", ".join(fusions_fired)))
	results.append(_verdict("Divinity hits the whole field once Light is full", not light_at_cast.is_empty() and float(light_at_cast[0]) >= LightGauge.cap(), _last("Divinity")))
	results.append(_verdict("Light came only from Popple chain moves", not chain_log.is_empty() and not light_at_cast.is_empty() and is_equal_approx(float(light_at_cast[0]), minf(LightGauge.cap(), _gained_before_cast())),
		"%d chain moves, %d KOs gave none" % [chain_log.size(), log.filter(func(l: String) -> bool: return l.contains("fainted") or l.contains("KO")).size()]))
	var matched := chain_log.filter(func(c: Dictionary) -> bool: return bool(c["matching"]))
	results.append(_verdict("Matching Lillyflower sets raise Resonance", not matched.is_empty() and float(matched[0]["resonance"]) > 1.0, "x%.2f, %d of %d chain moves with a matching Popple" % [float(matched[0]["resonance"]) if not matched.is_empty() else 1.0, matched.size(), chain_log.size()]))
	var pc0 := _party_counts(0)
	results.append(_verdict("Hunto: one master, field of six at most", int(pc0["masters"]) <= int(pc0["max_masters"]) and int(pc0["masters"]) + int(pc0["popples"]) <= int(pc0["field"]), "%d master, %d Popples" % [int(pc0["masters"]), int(pc0["popples"])]))
	results.append(_verdict("Knockback off a ledge hurts", not falls.is_empty(), ", ".join(falls) if not falls.is_empty() else "no fall"))
	results.append(_verdict("Every scripted step within the rules", not log.any(func(l: String) -> bool: return l.begins_with("film")), ", ".join(log.filter(func(l: String) -> bool: return l.begins_with("film"))) if log.any(func(l: String) -> bool: return l.begins_with("film")) else "AP, MP and range checked"))
	await _fade_to(1.0, 0.5)
	_caption.visible = true
	_caption.text = "Turn-based pass 3: Light from Popple chain moves\n\n" + "\n".join(results)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_caption.grow_vertical = Control.GROW_DIRECTION_BOTH
	await _w(4.5)
	print("TB film done\n", "\n".join(results))
	print("TB log\n", "\n".join(log))
	get_tree().quit()


## Film: a dojo fight at the player's level on auto, then its EXP. Run with --dojo=suiren --fight=... --level=N.
func _film_dojo() -> void:
	_film_setup()
	var lv := int(_args.get("level", 6))
	var foes := units.filter(func(u: CombatUnit) -> bool: return u.side == 1)
	var levels := PackedStringArray()
	for u: CombatUnit in foes:
		levels.append("%s Lv %d" % [u.name, u.level])
	_say("%s  -  %s\nYour team is Lv %d. Foes scale to you: %s" % [cfg.get("name", ""), cfg.get("subtitle", ""), lv, ", ".join(levels)])
	await _fade_to(0.0, 0.6)
	await _enter()
	await _w(2.4)
	_say("")
	var turns := 0
	while not over and turns < int(_args.get("turns", 12)):
		var speeds := units.map(func(u: CombatUnit) -> int: return u.speed())
		var alive := units.map(func(u: CombatUnit) -> bool: return u.alive())
		var i := TBRules.next_turn(ct, speeds, alive)
		cur = units[i]
		if cur.id == "ren" and divinity_id != "" and (chains[0] as PoppleChain).ready():
			_script["ren"] = [[["say", "Divinity at full: the whole field"], ["divinity"], ["say", ""]]]
		await _take_turn()
		ct[i] = float(ct[i]) - TBRules.ct_spent(moved, acted)
		_check_end()
		turns += 1
	var gained := DojoBattles.exp_for(dojo, foes, true, String(_args.get("fight", "hall_1")))
	var open_world := DojoBattles.exp_for(dojo, foes, false)
	await _fade_to(1.0, 0.5)
	_caption.visible = true
	_caption.text = "Dojo fights: 4 hall battles to clear the dojo, 6 challenges any time\nFoes scale to your level (+1 to +5)\nBeating this set pays %d EXP here, %d in the open world" % [gained, open_world]
	await _w(4.0)
	print("TB dojo film done: %d EXP vs %d; %d Popple chain moves, Light %d, Divinity cast %d" % [gained, open_world, chain_log.size(), int((chains[0] as PoppleChain).light.value), log.filter(func(l: String) -> bool: return l.contains("cast Divinity")).size()])
	get_tree().quit()


## Film: any board on auto (sprite checks). Run with --film=cast --board=... --turns=N.
func _film_cast() -> void:
	_film_setup()
	_say("%s  -  %s" % [cfg.get("name", ""), cfg.get("subtitle", "")])
	await _fade_to(0.0, 0.5)
	await _enter()
	await _w(0.8)
	_say("")
	var turns := 0
	while not over and turns < int(_args.get("turns", 10)):
		var speeds := units.map(func(u: CombatUnit) -> int: return u.speed())
		var alive := units.map(func(u: CombatUnit) -> bool: return u.alive())
		var i := TBRules.next_turn(ct, speeds, alive)
		cur = units[i]
		await _take_turn()
		ct[i] = float(ct[i]) - TBRules.ct_spent(moved, acted)
		_check_end()
		turns += 1
	hud.hide_bar()
	view.clear_marks()
	for a: TBActor in actors.values():
		if a.unit.side == 0 or winner == a.unit.side:
			a.cheer()
	await _cam_to(view.centre(), 0.95, 0.6)
	await _w(1.6)
	await _fade_to(1.0, 0.4)
	print("TB cast film done: %d turns\n%s" % [turns, "\n".join(log)])
	get_tree().quit()


func _last(s: String) -> String:
	for i in range(log.size() - 1, -1, -1):
		if String(log[i]).contains(s):
			return String(log[i])
	return "none"


func _verdict(nm: String, ok: bool, detail: String) -> String:
	var line := "%s  %s  (%s)" % ["PASS" if ok else "FAIL", nm, detail]
	print("TB ", line)
	return line


func _shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	await _enter()
	await _w(0.3)
	cur = units[0]
	ap = cur.max_ap()
	mp = cur.max_mp()
	_refresh_bar()
	_timeline()
	_show_moves()
	await _w(0.3)
	get_viewport().get_texture().get_image().save_png(dir.path_join("tb_board.png"))
	_pick_skill(0)
	await _w(0.3)
	get_viewport().get_texture().get_image().save_png(dir.path_join("tb_aim.png"))
	menu.open(units, bag, true)
	await _w(0.3)
	get_viewport().get_texture().get_image().save_png(dir.path_join("tb_menu.png"))
	menu.set_tab(1)
	await _w(0.3)
	get_viewport().get_texture().get_image().save_png(dir.path_join("tb_skills.png"))
	get_tree().quit()


func _checks() -> void:
	var res := PackedStringArray()
	var ok_all := true
	var check := func(nm: String, ok: bool, detail: String) -> void:
		res.append("%s %s (%s)" % ["PASS" if ok else "FAIL", nm, detail])
		if not ok:
			ok_all = false
	# fusion table
	check.call("fuse strike>strike>leap", String(CombatSkills.fuse(["strike", "strike", "leap"]).get("name", "")) == "Rising Arc", "Rising Arc")
	check.call("no fusion for a wrong order", CombatSkills.fuse(["leap", "strike", "strike"]).is_empty(), "leap strike strike")
	# gear sets AP / MP / Jump
	var u := CombatUnit.from_dict({"id": "t", "kind": "master", "class": "warrior", "level": 5, "gear": {}})
	var ap0 := u.max_ap()
	check.call("gear totals come from ResonanceGear", CombatGear.slots("popple").has("armband") and CombatGear.bonus({"charm": "koi_charm"})["ap"] == 1, "Resonance slots and totals")
	var mp0 := u.max_mp()
	u.equip("charm", "koi_charm")
	u.equip("feet", "ferry_step_boots")
	check.call("gear AP and MP", u.max_ap() == ap0 + 1 and u.max_mp() == mp0 + 1, "AP %d to %d, MP %d to %d" % [ap0, u.max_ap(), mp0, u.max_mp()])
	# Light: only Popple chain moves build it (shared LightGauge + PoppleChain), matching sets build more
	var yard: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/combat/boards/suiren_yard.json"))
	var ys := {}
	for ud: Dictionary in yard.get("units", []):
		ys[String(ud["id"])] = CombatUnit.from_dict(ud)
	var ren: CombatUnit = ys["ren"]
	var frog: CombatUnit = ys["froggle"]
	var gill: CombatUnit = ys["gillbub"]
	var fox: CombatUnit = ys["foxkit"]
	var pc := PoppleChain.new()
	pc.setup(ren, [frog, gill, fox])
	check.call("defeating foes gives no Light", pc.light.add("kill") == 0.0 and pc.light.value == 0.0, "kill adds %.0f" % pc.light.add("kill"))
	pc.feed_bond(frog, "hit_taken")
	check.call("hits taken fill a Popple's bond, not Light", pc.light.value == 0.0 and pc.bond(frog) > 0, "bond %d, Light %.0f" % [pc.bond(frog), pc.light.value])
	check.call("Lillyflower on Ren and two Popples raises Resonance", PoppleChain.matches(ren, frog) and not PoppleChain.matches(ren, fox) and pc.light.mult > 1.25, "x%.2f" % pc.light.mult)
	var plain := PoppleChain.new()
	plain.setup(CombatUnit.from_dict({"id": "ren", "kind": "master"}), [frog])
	var units_t: Array = [ren, frog, gill, fox]
	var dist := {frog: 1.0, gill: 5.0, fox: 6.0}
	var dfn := func(q: CombatUnit) -> float: return float(dist.get(q, 99.0))
	var p1 := pc.partner(ren, units_t, "turn", dfn)
	var g1 := float(pc.chain_move(ren, frog, true)["gain"]) if p1 == frog else 0.0
	var g0 := float(plain.chain_move(ren, frog, true)["gain"])
	check.call("a close Popple turns a move into a chain move", p1 == frog and g1 > 0.0, "+%.1f Light with Froggle 1 cell away" % g1)
	check.call("matching sets build more Light per chain move", g1 > g0, "%.1f vs %.1f with no set" % [g1, g0])
	var again := pc.partner(ren, units_t, "turn", dfn)
	var r_again := pc.chain_move(ren, frog, true) if again == frog else {}
	check.call("a close Popple chains with every link, striking on the first", again == frog and not bool(r_again.get("first", true)), "second join is Resonance alone")
	dist[frog] = 5.0
	check.call("a far Popple without a full bond does not chain", pc.partner(ren, units_t, "turn", dfn) == null, "Froggle and Gillbub 5 cells away")
	for i in 3:
		pc.feed_bond(gill, "hit")
	var p2 := pc.partner(ren, units_t, "turn", dfn)
	var r2 := pc.chain_move(ren, gill, false) if p2 == gill else {}
	check.call("a full bond lets a far Popple chain, and spends the bond", p2 == gill and bool(r2.get("by_bond", false)) and pc.bond(gill) == 0, "Gillbub bond %d after" % pc.bond(gill))
	pc.new_turn()
	dist[frog] = 1.0
	var fills := 0
	while not pc.ready() and fills < 40:
		pc.chain_move(ren, frog, true, fills % 3 == 2)
		pc.new_turn()
		fills += 1
	check.call("Divinity whenever Light fills, as often as it fills", pc.ready() and pc.spend() and not pc.ready() and pc.light.value == 0.0, "full after %d more chain moves" % fills)
	# party caps from the shared roster
	var two := [{"id": "a", "kind": "master"}, {"id": "b", "kind": "master"}, {"id": "pa", "kind": "popple", "owner": "a"},
		{"id": "pb", "kind": "popple", "owner": "b"}, {"id": "pc", "kind": "popple", "owner": "a"}, {"id": "pd", "kind": "popple", "owner": "a"}, {"id": "pe", "kind": "popple", "owner": "a"}]
	var hunto := DojoBattles.party(two, "hunto")
	var gold := DojoBattles.party(two, "golden_reach")
	check.call("Hunto fights take one master", hunto.filter(func(x: Dictionary) -> bool: return x["kind"] == "master").size() == 1 and hunto.size() == 4, "%d on the field in Hunto, %d later" % [hunto.size(), gold.size()])
	check.call("the field tops out at six (3 masters + 3 Popples)", gold.size() <= 6 and Roster.field_size({"masters": [{}, {}, {}], "regions_reached": ["golden_reach"]}, "turn_based") == 6, "%d" % gold.size())
	# board, Jump and knockback
	var b := TBRules.Board.from_dict({"height": ["0120", "0000"], "terrain": ["gggg", "gg#g"]})
	var r1 := TBRules.reach(b, Vector2i(0, 0), 3, 1, {}, {})
	check.call("Jump 1 cannot step up 2 levels at once", not TBRules.path(b, Vector2i(1, 0), Vector2i(2, 0), 3, 1, {}).is_empty() and r1.has(Vector2i(1, 0)), "1 to 2 is one level")
	var r0 := TBRules.reach(b, Vector2i(0, 0), 3, 0, {}, {})
	check.call("Jump 0 stays on its level", not r0.has(Vector2i(1, 0)), "cells %d" % r0.size())
	var k := TBRules.knock(b, Vector2i(2, 0), Vector2i(1, 0), 2, {})
	check.call("knockback drops off a ledge", int(k["fell"]) == 2 and k["to"] == Vector2i(3, 0), "fell %d" % int(k["fell"]))
	check.call("fall damage from 2 levels down", TBRules.fall_frac(2) > 0.0 and TBRules.fall_frac(1) == 0.0, "%.2f of max HP" % TBRules.fall_frac(2))
	# damage through the shared formula: height helps, a fusion hits harder than a link
	var att := CombatUnit.from_dict({"id": "a", "kind": "master", "level": 6, "base": [46, 50, 42, 40, 54]})
	var def := CombatUnit.from_dict({"id": "d", "kind": "popple", "level": 6, "base": [40, 40, 40, 40, 50], "types": ["fire"]})
	var flat := CombatResolve.hit(CombatSkills.get_skill("strike"), att, def, {"mode": "turn"}).amount
	var high := CombatResolve.hit(CombatSkills.get_skill("strike"), att, def, {"mode": "turn", "height_diff": 2}).amount
	var act := CombatResolve.hit(CombatSkills.get_skill("strike"), att, def, {"mode": "action"}).amount
	check.call("high ground hits harder", high > flat, "%d vs %d" % [high, flat])
	check.call("action mode uses the field scale", act < flat, "%d vs %d" % [act, flat])
	# Divinity targets
	var d := Divinity.get_def("tide_ascension")
	var many: Array = []
	for i in 40:
		many.append(CombatUnit.from_dict({"id": "f%d" % i, "side": 1, "kind": "popple"}))
	var pos := {}
	for i in many.size():
		pos[many[i]] = Vector3(i * 0.3, 0, 0)
	check.call("Divinity turn mode: whole field", Divinity.targets(d, "turn", att, many).size() == 40, "40 foes")
	var at := Divinity.targets(d, "action", att, many, {"positions": pos, "origin": Vector3.ZERO})
	check.call("Divinity action mode: capped at 30", at.size() == 30, "%d" % at.size())
	check.call("Divinity opens with its tower", Divinity.unlocked(["tower_r1_tide"]).has("tide_ascension"), "tide")
	# CT order: faster units act more often
	var order := TBRules.preview([0.0, 0.0], [60, 30], [true, true], 6)
	check.call("CT: speed 60 acts twice as often as 30", order.count(0) == 4 and order.count(1) == 2, str(order))
	# dojo set: 4 required + 6 optional, foes scale with the player, dojo EXP beats the open world
	var dj := DojoBattles.load_dojo("ironcrest")
	check.call("dojo set: 4 required, 6 optional", DojoBattles.required(dj).size() == 4 and DojoBattles.optional(dj).size() == 6, "%d + %d" % [DojoBattles.required(dj).size(), DojoBattles.optional(dj).size()])
	var team: Array = []
	for i in 4:
		team.append({"id": "a%d" % i, "side": 0, "kind": "popple", "cell": [0, 0]})
	var bad := PackedStringArray()
	for bt: Dictionary in dj.get("battles", []):
		var bc := DojoBattles.setup(dj, String(bt["id"]), 7, team)
		var bb := TBRules.Board.from_dict(bc)
		var seen := {}
		for ud: Dictionary in bc["units"]:
			var cc := Vector2i(int(ud["cell"][0]), int(ud["cell"][1]))
			if not bb.walkable(cc) or seen.has(cc):
				bad.append("%s %s" % [bt["id"], ud["id"]])
			seen[cc] = true
	check.call("every dojo fight places both teams on open cells", bad.is_empty(), "10 fights, 4 boards" if bad.is_empty() else ", ".join(bad))
	var f5: Array = DojoBattles.foes(dj, "hall_2", 5)
	var f20: Array = DojoBattles.foes(dj, "hall_2", 20)
	check.call("dojo foes scale with the player", int(f5[0]["level"]) == 6 and int(f20[0]["level"]) == 21, "Lv 5 player: %d, Lv 20 player: %d" % [int(f5[0]["level"]), int(f20[0]["level"])])
	var fu: Array = f5.map(func(x: Dictionary) -> CombatUnit: return CombatUnit.from_dict(x))
	check.call("dojo EXP beats the open world", DojoBattles.exp_for(dj, fu) > DojoBattles.exp_for(dj, fu, false), "%d vs %d" % [DojoBattles.exp_for(dj, fu), DojoBattles.exp_for(dj, fu, false)])
	check.call("challenges pay less than halls, more than the field", DojoBattles.exp_for(dj, fu, true, "challenge_1") < DojoBattles.exp_for(dj, fu, true, "hall_1") and DojoBattles.exp_for(dj, fu, true, "challenge_1") > DojoBattles.exp_for(dj, fu, false), "x1.25")
	check.call("dojo cleared after the 4 required", DojoBattles.dojo_cleared(dj, ["hall_1", "hall_2", "hall_3", "hall_4"]) and not DojoBattles.dojo_cleared(dj, ["hall_1", "challenge_1"]), "class advancement opens")
	for l in res:
		print("TB ", l)
	print("TB checks: %s" % ("all pass" if ok_all else "FAILED"))
	get_tree().quit(0 if ok_all else 1)
