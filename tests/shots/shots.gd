extends SceneTree
## Desktop screenshot driver (needs a display; on Linux CI use xvfb-run):
##   xvfb-run -a godot --path . --resolution 960x540 --script res://tests/shots/shots.gd -- OUTDIR [scenario]
## Drives the real scenes with simulated input actions and saves PNGs. Used for the v0.2 review screenshots.

var out := "user://shots"
var scenario := "all"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		scenario = args[1]
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func press(action: StringName, hold: float = 0.08) -> void:
	Input.action_press(action)
	await wait(hold)
	Input.action_release(action)
	await process_frame


func key(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await process_frame
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	await process_frame


func click(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = p
	e.global_position = p
	e.pressed = true
	root.push_input(e)
	await process_frame
	e = e.duplicate()
	e.pressed = false
	root.push_input(e)
	await process_frame


func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("shot ", name)


## World position in a scene to window pixels (camera, then the integer stretch).
func to_screen(n: Node, p: Vector2) -> Vector2:
	var vp := n.get_viewport()
	return vp.get_final_transform() * (vp.get_canvas_transform() * p)


func game() -> Node:
	return root.get_node("/root/Game")


func goto(path: String) -> void:
	change_scene_to_file(path)
	await wait(0.6)


func _run() -> void:
	var g := game()
	await wait(0.3)
	if scenario in ["all", "field"]:
		g.choose_hero("boy")
		g.world_pos = Vector2(1180, 650)
		g.has_world_pos = true
		await goto(g.WORLD_SCENE)
		await wait(0.5)
		await press(&"move_right", 0.3)
		await press(&"attack")
		await wait(0.12)
		await shot("field-boy-attack-e")
		await wait(0.6)
		await press(&"move_up", 0.05)
		await press(&"attack")
		await wait(0.12)
		await shot("field-boy-attack-n")
		await wait(0.6)
		await press(&"move_down", 0.05)
		await press(&"attack")
		await wait(0.12)
		await shot("field-boy-attack-s")
		await press(&"skill_1")
		await wait(0.12)
		await shot("field-boy-rising-cut")
		await wait(0.4)
		await press(&"skill_3")
		await wait(0.2)
		await shot("field-boy-banner")
		await press(&"skill_2")
		await wait(0.2)
		await shot("field-boy-guard")
		await wait(1.0)
		g.choose_hero("girl")
		g.world_pos = Vector2(1180, 650)
		g.has_world_pos = true
		await goto(g.WORLD_SCENE)
		await wait(0.5)
		await press(&"move_right", 0.2)
		await press(&"attack")
		await wait(0.3)
		await shot("field-girl-orb-e")
		await press(&"skill_1")
		await wait(0.35)
		await shot("field-girl-ember")
		await wait(0.4)
		await press(&"skill_3")
		await wait(0.2)
		await shot("field-girl-bind")
		await press(&"move_up", 0.05)
		await press(&"skill_2")
		await wait(0.1)
		await shot("field-girl-mist")
		await press(&"scroll")
		await wait(0.3)
		await key(KEY_D)
		await wait(0.1)
		await shot("scroll-popples")
		for i in 2:
			await key(KEY_D)
		await wait(0.2)
		await shot("scroll-skills")
		await key(KEY_ESCAPE)
		await wait(0.4)
		# field level up (as after calming a wild Popple)
		g.award_hero_xp(400)
		g.award_popple_xp(g.party.members[0], 400)
		g.get_node("/root/Events").levelups_ready.emit()
		await wait(0.6)
		await shot("field-levelup")
		await wait(4.0)
	if scenario == "gate":
		g.choose_hero("boy")
		g.world_pos = Vector2(470, 950)
		g.has_world_pos = true
		await goto(g.WORLD_SCENE)
		await wait(0.5)
		var hh: Node2D = current_scene.get_node("Actors/Hero")
		for a in [&"skill_1", &"skill_2", &"skill_3"]:
			await press(a)
			await wait(0.6)
			print(a, " ", hh.global_position, " armed=", current_scene.get("_gate_armed"))
		await press(&"move_up", 0.09)
		await press(&"attack")
		await wait(0.3)
		await press(&"move_down", 0.09)
		await press(&"attack")
		await wait(0.3)
		print("after attacks ", hh.global_position, " armed=", current_scene.get("_gate_armed"))
		Input.action_press(&"move_up")
		for i in 16:
			await wait(0.1)
			var h: Node2D = current_scene.get_node_or_null("Actors/Hero") if current_scene else null
			print("t=%.1f scene=%s hero=%s" % [i * 0.1, current_scene.scene_file_path if current_scene else "-", h.global_position if h else "-"])
		Input.action_release(&"move_up")
	if scenario in ["all", "v03"]:
		# character creation: boy -> Rillkin -> Tinker
		await goto(g.INTRO_SCENE)
		await wait(0.6)
		await key(KEY_SPACE)
		await wait(0.5)
		await key(KEY_SPACE)  # boy
		await wait(0.3)
		await key(KEY_S)
		await key(KEY_S)
		await wait(0.3)
		await shot("v0.3-race-pick")
		await key(KEY_SPACE)
		await wait(0.3)
		await shot("v0.3-class-pick")
		await key(KEY_SPACE)
		await wait(1.6)
		var w: Node = current_scene
		await wait(0.4)
		await press(&"move_right", 0.2)
		await press(&"skill_1")
		await wait(0.2)
		await shot("v0.3-skill-q")
		await wait(0.5)
		await press(&"skill_2")
		await wait(0.2)
		await shot("v0.3-skill-e")
		await wait(0.5)
		await press(&"skill_3")
		await wait(0.3)
		await shot("v0.3-skill-f")
		await wait(1.0)
		g.add_resonance(Elements.Type.WATER, 40.0, "shots")
		await wait(0.5)
		await shot("v0.3-stage-up")
		await wait(3.5)
		g.add_resonance(Elements.Type.WATER, 400.0, "shots")
		g.add_resonance(Elements.Type.FIRE, 70.0, "shots")
		g.drop_gear()
		await wait(3.6)
		await shot("v0.3-stage3-accent")
		await press(&"scroll")
		await wait(0.3)
		for i in 4:
			await key(KEY_D)
		await wait(0.3)
		await shot("v0.3-gear-tab")
		for i in 8:
			g.drop_gear()
		current_scene.menus._rebuild()
		for i in 18:
			await key(KEY_S)
		await wait(0.2)
		await shot("v0.3-gear-scrolled")
		await key(KEY_A)
		await wait(0.2)
		await shot("v0.3-skills-tab")
		await key(KEY_ESCAPE)
		await wait(0.3)
	if scenario == "v04b":
		# v0.4b: character creation boy -> Hunfolk -> path -> Sword Master weapon (spear)
		await goto(g.INTRO_SCENE)
		await wait(0.6)
		await key(KEY_SPACE)
		await wait(0.5)
		await key(KEY_SPACE)  # boy
		await wait(0.3)
		await key(KEY_SPACE)  # Hunfolk
		await wait(0.3)
		await shot("v0.4b-path-pick")
		await key(KEY_S)
		await wait(0.2)
		await shot("v0.4b-path-light-bearer")
		await key(KEY_S)
		await wait(0.2)
		await shot("v0.4b-path-beast-tamer")
		await key(KEY_S)
		await wait(0.2)
		await shot("v0.4b-path-branches")
		await key(KEY_S)  # wraps to Sword Master
		await key(KEY_SPACE)
		await wait(0.3)
		await key(KEY_S)
		await wait(0.2)
		await shot("v0.4b-weapon-pick")
		await key(KEY_SPACE)
		await wait(1.8)
		await press(&"move_right", 0.2)
		for a2 in [&"skill_1", &"skill_2", &"skill_3"]:
			await press(a2)
			await wait(0.25)
			await shot("v0.4b-spear-" + String(a2))
			await wait(0.6)
		# Lv 60: dev key, Covenant Bloom on the board, a tier 2 pack, then the Bloom
		await key(KEY_F4)
		await wait(0.8)
		await shot("v0.4b-levelup-60")
		await wait(5.0)
		await press(&"scroll")
		await wait(0.3)
		for i in 3:
			await key(KEY_D)
		await wait(0.3)
		await shot("v0.4b-skills-lv60")
		await key(KEY_ESCAPE)
		await wait(0.4)
		g.equip_skill(2, &"covenant_bloom")
		await key(KEY_F3)
		await wait(4.0)
		await shot("v0.4b-tier2-pack")
		await press(&"skill_3")
		await wait(0.35)
		await shot("v0.4b-covenant-bloom")
		await wait(1.5)
		for c in ["light_bearer", "beast_tamer"]:
			g.create_character("girl" if c == "light_bearer" else "boy", "hunfolk", c)
			g.world_pos = Vector2(1180, 650)
			g.has_world_pos = true
			await goto(g.WORLD_SCENE)
			await wait(0.6)
			await press(&"move_right", 0.2)
			for a3 in [&"skill_1", &"skill_2", &"skill_3"]:
				await press(a3)
				await wait(0.3)
				await shot("v0.4b-%s-%s" % [c, String(a3)])
				await wait(0.7)
			await press(&"attack")
			await wait(0.15)
			await shot("v0.4b-%s-attack" % c)
			await wait(0.6)
	if scenario == "skills_all":
		# smoke every class's Q / E / F in the field next to a wild Popple (errors show in the log)
		for cd in RaceClassDB.classes():
			var r := "hunfolk"
			for rd in RaceClassDB.races():
				if rd.class_affinities.has(String(cd.id)) and not rd.flexible:
					r = String(rd.id)
			g.create_character("girl", r, String(cd.id))
			for id in [&"ripplet", &"dipdot"]:
				g.party.add(Popple.create(g.db.get_species(id), 5))
			g.world_pos = Vector2(1240, 650)
			g.has_world_pos = true
			await goto(g.WORLD_SCENE)
			await wait(0.4)
			await press(&"move_right", 0.1)
			for a in [&"skill_1", &"skill_2", &"skill_3", &"attack"]:
				await press(a)
				await wait(0.9)
			print("class ok ", cd.id, " ", r, " out=", g.hero_output())
	if scenario in ["all", "title"]:
		await goto(g.TITLE_SCENE)
		await wait(0.5)
		await shot("title")
	if scenario in ["all", "intro"]:
		await goto(g.INTRO_SCENE)
		await wait(2.2)
		await shot("intro")
		await key(KEY_SPACE)
		await wait(0.6)
		await shot("intro-pick")
	if scenario in ["all", "v5"]:
		# 960x540 base + v5 heroes: scale beside the fox kit and Froggle, the boy's combo, the girl's throw, roll dust
		for h in ["boy", "girl"]:
			g.choose_hero(h)
			g.world_pos = Vector2(1180, 650)
			g.has_world_pos = true
			await goto(g.WORLD_SCENE)
			await press(&"move_left", 0.25)
			await wait(1.6)
			await press(&"move_down", 0.04)
			await wait(0.8)
			var hero_n: Node2D = get_first_node_in_group(&"player")
			var k := 0
			for c in get_nodes_in_group(&"party"):
				c.set_physics_process(false)
				(c as Node2D).global_position = hero_n.global_position + Vector2(-34 - 30 * k, 2)
				k += 1
			await wait(0.3)
			await shot("v0.3-hero-scale-" + h)
			for c in get_nodes_in_group(&"party"):
				c.set_physics_process(true)
			await press(&"move_right", 0.04)
			for e in get_nodes_in_group(&"enemies"):
				(e as Node2D).global_position += Vector2(0, 400)  # keep wilds out of the combo shots
			if h == "boy":
				await press(&"attack")
				await wait(0.1)
				await shot("v0.3-boy-slash1")
				await press(&"attack")
				await wait(0.32)
				await shot("v0.3-boy-slash2")
				await press(&"attack")
				await wait(0.38)
				await shot("v0.3-boy-rising")
			else:
				await press(&"attack")
				await wait(0.1)
				await shot("v0.3-girl-throw")
				await wait(0.25)
				await shot("v0.3-girl-orb")
			await wait(0.6)
			await press(&"dodge")
			await wait(0.12)
			await shot("v0.3-roll-dust-" + h)
			await wait(0.6)
	if scenario in ["all", "fixes"]:
		# v0.3 fixes: dojo "Not yet", the longer hint bar, and the H controls overlay
		g.choose_hero("boy")
		await goto(g.ENTRANCE_SCENE)
		await wait(1.0)
		await key(KEY_SPACE)
		await wait(0.5)
		await press(&"move_up")
		await wait(0.2)
		await shot("v0.3-dojo-not-yet")
		await key(KEY_K)
		await wait(1.4)
		await shot("v0.3-left-dojo")
		await key(KEY_H)
		await wait(0.3)
		await shot("v0.3-controls")
		await key(KEY_H)
		await wait(0.3)
	if scenario in ["all", "battle"]:
		g.choose_hero("boy")
		for id in [&"ripplet", &"dipdot"]:
			if g.db.has(id):
				g.party.add(Popple.create(g.db.get_species(id), 5))
		await goto(g.ENTRANCE_SCENE)
		await wait(5.5)
		await shot("entrance")
		await key(KEY_SPACE)
		await wait(0.5)
		await shot("pick")
		await key(KEY_ENTER)
		await wait(1.5)
		# play a few player turns: step toward the enemy, and once Attack has a target, aim it (target + tooltip shot)
		var b: Node = current_scene
		var aimed := false
		for turn in 12:
			for i in 160:
				if b.get("mode") == 1:
					break
				await wait(0.25)
			if turn == 0:
				await shot("battle-turn")
			var acts: Array = b.get("actions")
			if not acts[0]["ok"]:
				var mc: Array = b.get("move_cells")
				if not mc.is_empty():
					var best: Vector2i = mc[0]
					for c2 in mc:
						if c2.x > best.x:
							best = c2
					await click(to_screen(b, b.call("cell_pos", best) - Vector2(0, 6)))
					for i in 40:
						if b.get("mode") == 1:
							break
						await wait(0.1)
			acts = b.get("actions")
			if acts[0]["ok"]:
				await key(KEY_1)
				await wait(0.2)
				var tc: Array = b.get("target_cells")
				var p: Vector2 = b.call("cell_pos", tc[0]) - Vector2(0, 6)
				var e := InputEventMouseMotion.new()
				e.position = to_screen(b, p)
				e.global_position = e.position
				root.push_input(e)
				await wait(0.3)
				await shot("battle-target")
				aimed = true
				break
			await key(KEY_1 + acts.size() - 1)  # Wait
			await wait(0.3)
		if not aimed:
			await shot("battle-target")
		await key(KEY_F2)
		for i in 400:
			if b.get("_card_wait"):
				break
			await wait(0.25)
		await wait(0.5)
		await shot("battle-victory")
	if scenario in ["all", "v04", "board"]:
		await _board(g)
	if scenario in ["all", "v04", "hud"]:
		await _hud(g)
	if scenario in ["all", "v04", "mounts"]:
		await _mounts(g)
	if scenario in ["all", "v04", "crowd"]:
		await _crowd(g)
	if scenario in ["v05", "dream"]:
		await _dream(g)
	if scenario in ["v05", "ceremony"]:
		await _ceremony(g, false)
	if scenario in ["mobile", "mobile_ceremony"]:
		await _ceremony(g, true)
	if scenario in ["v05", "story"]:
		await _story(g, "land")
	if scenario in ["story", "story_portrait"]:
		await _story(g, "port")
	if scenario in ["mobile", "mobile_field"]:
		await _mobile(g, "field")
	if scenario in ["mobile", "mobile_menus"]:
		await _mobile(g, "menus")
	if scenario in ["mobile", "mobile_battle"]:
		await _mobile(g, "battle")
	if scenario in ["mobile", "mobile_creation"]:
		await _mobile(g, "creation")
	if scenario == "systems6":
		await _systems6(g, false)
	if scenario == "systems6_mobile":
		await _systems6(g, true)
	if scenario in ["v05", "harvest"]:
		await _harvest(g)
	if scenario in ["v06", "music", "mobile_music"]:
		await _music(g, scenario == "mobile_music")
	if scenario in ["v06", "env"]:  # v0.6 environment
		await _env(g, false)
	if scenario in ["env_touch"]:
		await _env(g, true)
	if scenario in ["env_tour"]:  # compiler: a look at every area's landmark, arena and edge (ENV_AREAS=a,b limits it)
		await _env_tour(g)
	quit()


## v0.6 music lane. Desktop: run at 960x540 (scenario "music"). Mobile: run at 540x960 ("mobile_music").
## Walks the scenes and prints what the Music autoload plays in each (the audio driver may be dummy), fires the
## jingles and field combat, and shoots the pause menu with the Music rows.
func _music(g: Node, mobile: bool) -> void:
	var mu := root.get_node("/root/Music")
	var tag := "mobile-music" if mobile else "music"
	if mobile:
		var L := layout()
		L.force_touch = true
		L.set_touch(true)
		L.set("_applied", "")
		L.call("_on_size_changed")
	var was_volume: float = mu.volume
	var was_muted: bool = mu.muted
	await goto(g.TITLE_SCENE)
	print("music title: ", mu.current, " playing=", mu.playing_id())
	await goto(g.INTRO_SCENE)
	print("music intro: ", mu.current)
	g.dream_pending = "first_rest"
	await goto(g.DREAM_SCENE)
	print("music dream: ", mu.current)
	g.dream_pending = ""
	g.choose_hero("boy")
	g.world_pos = Vector2(1180, 650)
	g.has_world_pos = true
	await goto(g.WORLD_SCENE)
	await wait(0.6)
	print("music world: ", mu.current, " area=", mu.area_id)
	mu.combat_ping()
	await wait(0.6)
	print("music field combat: ", mu.current)
	mu.set("_combat_left", 0.05)
	await wait(0.4)
	print("music after combat: ", mu.current)
	for area in ["town_2", "kirimori", "town_4", "town_5", "hanyao", "town_10", "road_1"]:
		mu.play_for_area(area)
		print("music area ", area, ": ", mu.current)
	mu.play_event("hollows")
	print("music hollows event: ", mu.current)
	mu.resume()
	print("music resume: ", mu.current)
	mu.play_for_area("suiren")
	for j in ["contract_success", "evolution", "level_up"]:
		mu.set("_jingle_at", -10.0)
		mu.play_event(j)
		await wait(0.15)
		print("music jingle ", j, ": duck_target=%.2f" % float(mu.get("_duck_target")))
	var m: Node = current_scene.get("menus")
	await press(&"pause")
	await wait(0.4)
	await shot(tag + "-pause")
	# the Music rows: volume steps down, mute toggles (through the menu's own actions, as a tap or key would)
	var rows: Array = m.get("_rows")
	for r: Dictionary in rows:
		if String(r["text"]).begins_with("Music:"):
			(r["act"] as Callable).call()
	await wait(0.2)
	print("music option volume: ", mu.volume_label(), " muted=", mu.muted)
	rows = m.get("_rows")
	for r: Dictionary in rows:
		if String(r["text"]).begins_with("Mute music"):
			(r["act"] as Callable).call()
	await wait(0.2)
	print("music option muted: ", mu.muted)
	await shot(tag + "-pause-muted")
	mu.set_muted(was_muted)
	mu.set_volume(was_volume)
	m.call("close")
	await wait(0.2)
	await goto(g.ENTRANCE_SCENE)
	print("music dojo entrance: ", mu.current)
	await goto(g.BATTLE_SCENE)
	print("music tactics battle: ", mu.current)


## v0.5 Harvest Market (step 10): the Scroll's Harvest tab locked and open, the sites, picking a crew by keyboard,
## crews working and back, the market stall; then the same by touch in portrait (540x960).
func _harvest(g: Node) -> void:
	await set_window(Vector2i(960, 540))
	g.choose_hero("boy")
	for id in ["rumblin", "mossbit", "driftmo", "eddywhisk"]:
		g.party.add(Popple.create(g.db.get_species(StringName(id)), 6))
	g.party.harvest.append(Popple.create(g.db.get_species(&"kindlit"), 7))
	g.world_pos = Vector2(1180, 900)
	g.has_world_pos = true
	await goto(g.WORLD_SCENE)
	await wait(0.4)
	_hide_wilds()
	await press(&"scroll")
	await wait(0.4)
	var m: Node = null
	for n in current_scene.get_children():
		if n.has_method("_set_tab"):
			m = n
	m.call("_set_tab", 7)
	await wait(0.2)
	await shot("harvest-l-tab-locked")
	g.harvest_force_unlock(true)
	m.call("_rebuild")
	await wait(0.1)
	await shot("harvest-l-tab")
	m.call("_activate", 0)
	await wait(0.2)
	var h: Node = m.get("_harvest")
	await shot("harvest-l-sites")
	# keyboard: J on the first site (fish weirs) opens the crew picker; J, S, J picks the two best fishers
	await key(KEY_J)
	await wait(0.15)
	await key(KEY_J)
	await key(KEY_S)
	await key(KEY_J)
	await wait(0.15)
	await shot("harvest-l-pick")
	h.call("_send")
	await wait(0.15)
	var fox: Popple = g.party.members[0]
	var rum: Popple = g.party.get_uid(fox.uid + 2)
	print("quarry: ", g.harvest_dispatch("hanyao_quarry", [fox.uid, rum.uid if rum else -1]))
	var moss: Popple = null
	for p in g.party.members:
		if String(p.species.id) == "mossbit":
			moss = p
	print("patch: ", g.harvest_dispatch("kirimori_patch", [moss.uid]))
	var st = g.harvest_state
	var pi: int = st.expedition_at("kirimori_patch")
	st.expeditions[pi]["start"] = g.play_time - float(st.expeditions[pi]["duration"])
	g.play_time += 25.0
	h.call("_rebuild")
	await wait(0.2)
	await shot("harvest-l-sites-working")
	h.call("_collect", st.expedition_at("kirimori_patch"))
	await wait(0.2)
	await shot("harvest-l-collected")
	st.add_goods({"jade": [0, 0, 1], "copper_ore": [4, 1, 0], "tea_leaf": [3, 0, 0]})
	h.call("_set_view", "market")
	await wait(0.2)
	await shot("harvest-l-market")
	await key(KEY_S)
	await key(KEY_J)
	await wait(0.15)
	await shot("harvest-l-market-sold")
	await key(KEY_K)
	await wait(0.2)
	await shot("harvest-l-tab-crews")
	# portrait, by touch
	var L := layout()
	L.force_touch = true
	L.set_touch(true)
	await set_window(Vector2i(540, 960))
	m.call("_set_tab", 7)
	await wait(0.2)
	await shot("harvest-p-tab")
	var pnl: Control = m.get("_panel")
	var rr: Rect2 = m.call("_row_rect", 0)
	await tap(pnl.position + rr.get_center())
	await wait(0.1)
	await tap(pnl.position + rr.get_center())
	await wait(0.3)
	print("harvest screen open: ", h.call("is_open"))
	await shot("harvest-p-sites")
	await tap(_hbtn(h, "site_suiren_reeds"))
	await wait(0.2)
	await shot("harvest-p-pick-empty")
	for i in 2:
		var pops: Array = []  # the screen rebuilds after each tap: look the buttons up again
		_hbtns(h, "pop_", pops)
		if i < pops.size():
			await tap((pops[i] as Control).get_global_rect().get_center())
			await wait(0.15)
	await shot("harvest-p-pick")
	await tap(_hbtn(h, "send"))
	await wait(0.2)
	await shot("harvest-p-sites-sent")
	await tap(_hbtn(h, "tab_market"))
	await wait(0.2)
	await shot("harvest-p-market")
	var alls: Array = []
	_hbtns(h, "sellall_", alls)
	if not alls.is_empty():
		await tap((alls[0] as Control).get_global_rect().get_center())
		await wait(0.2)
	await shot("harvest-p-market-sold")
	await tap(_hbtn(h, "close"))
	await wait(0.2)
	m.call("_set_tab", 0)
	await wait(0.2)
	await shot("harvest-p-scroll-tabs")
	m.call("close")
	await set_window(Vector2i(960, 540))
	L.force_touch = false
	L.set_touch(false)


func _hbtns(h: Node, prefix: String, out: Array, n: Node = null) -> void:
	for c in (h if n == null else n).get_children():
		if c is Button and String(c.get_meta(&"key", "")).begins_with(prefix):
			out.append(c)
		_hbtns(h, prefix, out, c)


## A Harvest screen button's centre in UI units (for tap()).
func _hbtn(h: Node, key_s: String) -> Vector2:
	var bs: Array = []
	_hbtns(h, key_s, bs)
	for b in bs:
		if String(b.get_meta(&"key", "")) == key_s:
			return (b as Control).get_global_rect().get_center()
	print("no harvest button ", key_s)
	return Vector2(-100, -100)


## v0.5 Pale Keep: a save queues the first visit; shoot a line, the lore card, and the wake-up.
func _dream(g: Node) -> void:
	g.set("dream_seen", PackedStringArray())
	g.set("dream_pending", "")
	check_dream(g.call("request_dream", "save"), "save queues a Pale Keep visit")
	g.call("enter_dream")
	await wait(1.6)
	await shot("dream-line1")
	var k: Node = current_scene
	for i in 3:
		k.call("advance")
		k.call("advance")
	await wait(1.2)
	await shot("dream-line4")
	for i in 12:
		if not is_instance_valid(k) or k.get("_phase") != "talk":
			break
		k.call("advance")
	await wait(0.3)
	await shot("dream-lore")
	if is_instance_valid(k):
		k.call("advance")
	await wait(1.5)
	check_dream((g.get("dream_seen") as PackedStringArray).has("first_rest"), "visit marked seen after waking")
	await shot("dream-woke")


## v0.5 story play: Act 1 scenes 1-3, "choose yourself" in the Pale Keep, waking in Suiren, the exit test.
## `mode` "land" drives it with keys at 960x540; "port" drives it with single taps at 540x960 (touch UI on).
func _story(g: Node, mode: String) -> void:
	var port := mode == "port"
	var pre := "story-" + ("portrait-" if port else "")
	var L := layout()
	if port:
		L.force_touch = true
		L.set_touch(true)
		await set_window(Vector2i(540, 960))
	else:
		L.force_touch = false
		L.set_touch(false)
		await set_window(Vector2i(960, 540))
	L.set("_applied", "")
	L.call("_on_size_changed")
	g.call("reset_run")
	await goto(g.TITLE_SCENE)
	await wait(0.3)
	g.call("new_game")
	await wait(1.0)
	var intro: Node = current_scene
	check_dream(intro.has_method("skip"), "New Game opens the story intro")
	await wait(4.0)
	await shot(pre + "1-spark")
	intro.call("_start_scene", 1)
	await wait(0.8)
	intro.call("advance")
	intro.call("next_line")
	await wait(2.5)
	await shot(pre + "2-everyday")
	intro.call("_start_scene", 2)
	await wait(0.8)
	intro.call("advance")
	await shot(pre + "3-night")
	for i in 3:
		intro.call("next_line")
	await wait(3.0)
	await shot(pre + "3-night-star")
	# skip: one tap on SKIP (or Esc)
	if port:
		var sk: Button = intro.get("_skip")
		await tap(sk.position + sk.size / 2.0)
	else:
		await key(KEY_ESCAPE)
	await wait(1.4)
	var keep: Node = current_scene
	check_dream(keep.get("crossing") == true, "the intro lands in the Pale Keep crossing")
	await wait(1.2)
	await shot(pre + "4-keep-spark")
	for i in 2:
		keep.call("advance")
		keep.call("advance")
	await wait(0.6)
	await shot(pre + "5-keep-lyra")
	keep.call("skip")
	await wait(0.6)
	await shot(pre + "6-keep-hero-pick")
	var pick: Node = keep.get("_pick")
	var cr: Control = keep.get("_create")
	if port:
		var cards: Array = pick.get("_cards")
		await tap((cards[1] as Control).position + Vector2(40, 50))  # one tap selects Mika
		await wait(0.2)
		check_dream(pick.get("choice") == 1, "one tap selects a hero card")
		var bg: Button = pick.get("_begin")
		await tap(bg.position + bg.size / 2.0)
		await wait(0.5)
		check_dream(cr.visible, "BEGIN opens race creation")
		var r1: Rect2 = cr.call("_row_rect", 4)
		await tap(r1.get_center())  # Yomayu
		await wait(0.3)
		await shot(pre + "7-keep-race")
		var nx: Rect2 = cr.call("_next_rect")
		await tap(nx.get_center())
		await wait(0.3)
		await shot(pre + "8-keep-path")
		await tap(nx.get_center())
		await wait(0.3)
		await shot(pre + "9-keep-weapon")
		await tap(nx.get_center())
	else:
		await key(KEY_D)
		await key(KEY_A)
		await key(KEY_SPACE)
		await wait(0.5)
		await key(KEY_S)
		await key(KEY_S)
		await wait(0.3)
		await shot(pre + "7-keep-race")
		await key(KEY_SPACE)
		await wait(0.3)
		await shot(pre + "8-keep-path")
		await key(KEY_SPACE)
		await wait(0.3)
		await shot(pre + "9-keep-weapon")
		await key(KEY_SPACE)
	await wait(1.0)
	check_dream((g.get("flags") as PackedStringArray).has("act1_crossed"), "choose yourself sets act1_crossed")
	await shot(pre + "10-keep-after")
	for i in 12:
		if port:  # by touch: one tap per step, on the text box or anywhere
			if keep.get("_phase") == "out":
				break
			await tap(Vector2(130, 200 + (i % 2) * 220))
			await wait(0.05)
		else:
			keep.call("advance")
	await wait(2.0)
	check_dream(String(g.get("current_scene")) == String(g.WORLD_SCENE), "the crossing wakes you in Suiren")
	await wait(0.6)
	await shot(pre + "11-docks-wake")
	var st: Node = current_scene.get("story")
	for i in 8:
		st.call("advance")
	await wait(0.4)
	await shot(pre + "12-docks-goal")
	# walk up to the Lantern Keeper and talk (ACT / Space)
	var hn := hero_node()
	var kp: Node2D = st.get("keeper")
	hn.global_position = kp.global_position + Vector2(-20, 4)
	await wait(0.4)
	await shot(pre + "13-keeper-prompt")
	if port:
		var tl := touch_layer()
		await tap(tl.call("button_pos", "interact"))
	else:
		await press(&"interact")
	await wait(0.6)
	await shot(pre + "14-keeper-talk")
	for i in 12:
		if st.get("_mode") == "":
			break
		if port:
			await tap(Vector2(100, 100))
		else:
			await key(KEY_SPACE)
		await wait(0.05)
	await wait(0.4)
	check_dream((g.get("flags") as PackedStringArray).has("act1_talked"), "talking to the Keeper ticks step 1")
	await shot(pre + "15-goal-contract")
	# the other three steps through the real signals and state
	var con: PackedStringArray = g.get("contracted")
	con.append("ripplet")
	g.set("contracted", con)
	root.get_node("/root/Events").emit_signal("mounted", "akarima")
	await wait(0.7)
	await press(&"scroll")
	await wait(0.4)
	var m: Node = null
	for n in current_scene.get_children():
		if n.has_method("_set_tab"):
			m = n
	var tabs: Array = m.get("TABS") if m.get("TABS") != null else []
	var ji := tabs.find("Journey") if not tabs.is_empty() else 6
	m.call("_set_tab", ji)
	await wait(0.3)
	await shot(pre + "16-journey")
	m.call("close")
	await wait(0.4)
	var dj: PackedStringArray = g.get("dojos_beaten")
	dj.append("tide")
	g.set("dojos_beaten", dj)
	await wait(1.4)
	check_dream((g.get("flags") as PackedStringArray).has("act1_scene2_open"), "clearing the chain sets act1_scene2_open")
	await shot(pre + "17-scene2-unlocked")
	await wait(0.5)
	if port:
		await tap(Vector2(100, 200))
	else:
		await key(KEY_SPACE)
	await wait(0.5)
	check_dream(st.get("_mode") == "", "one tap / key closes the unlock beat")
	await shot(pre + "18-after")
	if port:
		L.force_touch = false
		L.set_touch(false)
		await set_window(Vector2i(960, 540))


func check_dream(ok: bool, msg: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + msg)


func hero_node() -> Node2D:
	return get_first_node_in_group(&"player") as Node2D


func _hide_wilds() -> void:
	for e in get_nodes_in_group(&"enemies"):
		(e as Node2D).global_position += Vector2(0, 2000)


func mouse_to(p: Vector2, held := false) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(e)
	await process_frame


func mouse_button(p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = p
	e.global_position = p
	e.pressed = down
	root.push_input(e)
	await process_frame


## Scroll-panel point (UI units) to window pixels.
func panel_px(p: Vector2) -> Vector2:
	return (Vector2(36, 18) + p) * 2.0


## v0.4a Scroll: Hero card, skills board, drag-and-drop equip, evolve, loadout 2, level-up cards and milestones.
func _board(g: Node) -> void:
	g.choose_hero("boy")
	g.hero_level = 5
	g.hero_xp = 0
	g.world_pos = Vector2(1180, 900)
	g.has_world_pos = true
	await goto(g.WORLD_SCENE)
	await wait(0.4)
	_hide_wilds()
	var q: StringName = g.equipped[0]
	g.skill_progress.uses[String(q)] = 18
	g.skill_progress.uses[String(g.equipped[1])] = 9
	# level 5 -> 6: learns Rising Cut, Q becomes ready to evolve
	g.award_hero_xp(g.hero_xp_to_next() + 5)
	g.get_node("/root/Events").emit_signal("levelups_ready")
	await wait(0.5)
	await shot("v0.4a-levelup")
	await wait(3.3)
	await press(&"scroll")
	await wait(0.4)
	await shot("v0.4a-hero-card")
	for i in 3:
		await key(KEY_D)
	await wait(0.3)
	await shot("v0.4a-skills-board")
	# drag the newly learned card (board index 3) onto E
	var menus: Node = current_scene.get("menus")
	var from := panel_px(menus.call("_card_rect", 3).get_center())
	var to := panel_px(menus.call("_slot_rect", 1).get_center())
	await mouse_to(from)
	await mouse_button(from, true)
	for k in 8:
		await mouse_to(from.lerp(to, (k + 1) / 8.0), true)
	await wait(0.1)
	await shot("v0.4a-drag-equip")
	await mouse_button(to, false)
	await wait(0.2)
	await shot("v0.4a-drag-equipped")
	# keyboard: select Q's card, J evolves it
	await key(KEY_W)
	await key(KEY_W)
	await key(KEY_W)
	await key(KEY_J)
	await wait(0.2)
	await shot("v0.4a-skill-evolved")
	await key(KEY_2)
	await wait(0.2)
	await shot("v0.4a-loadout-2")
	await key(KEY_1)
	await key(KEY_ESCAPE)
	await wait(0.3)
	# 59 -> 60: Awakening and Final Form
	g.hero_level = 59
	g.hero_xp = 0
	g.award_hero_xp(g.hero_xp_to_next() + 1)
	g.get_node("/root/Events").emit_signal("levelups_ready")
	await wait(0.5)
	await shot("v0.4a-levelup-60")
	await wait(3.3)
	await press(&"scroll")
	await wait(0.3)
	await key(KEY_A)
	await key(KEY_A)
	await key(KEY_A)
	await wait(0.3)
	await shot("v0.4a-progression-milestones")
	await key(KEY_ESCAPE)
	await wait(0.2)


## v0.4a HUD strip (cooldown sweep, stage pips, evolve-ready pulse, combo callout) and the v6 Popples in the field.
func _hud(g: Node) -> void:
	g.choose_hero("boy")
	g.hero_level = 10
	var q: StringName = g.equipped[0]
	var e: StringName = g.equipped[1]
	g.skill_progress.stages[String(q)] = 2
	g.skill_progress.uses[String(e)] = 40
	g.world_pos = Vector2(640, 930)
	g.has_world_pos = true
	await goto(g.WORLD_SCENE)
	var sp := ["koiloo", "kindlit", "gillbub", "ripplet", "froggle"]
	for i in sp.size():
		current_scene.call("_spawn_wild", StringName(sp[i]), Vector2(600 + i * 40, 880 + (i % 2) * 34))
	await wait(0.5)
	await shot("v0.4a-field-popples")
	await press(&"skill_1")
	await wait(0.6)
	await press(&"skill_3")
	await wait(0.4)
	current_scene.get_node("/root/Events").emit_signal("combo", "finisher", "Finisher")
	await wait(0.15)
	await shot("v0.4a-hud")
	await key(KEY_H)
	await wait(0.2)
	await shot("v0.4a-controls")
	await key(KEY_H)


## v0.4 mounts: Akarima on land, Whalesy in the bay and the town canal, Kazetsuru from the launch tile, the wheel.
func _mounts(g: Node) -> void:
	for h in ["boy", "girl"]:
		g.choose_hero(h)
		g.world_pos = Vector2(700, 664)
		g.has_world_pos = true
		await goto(g.WORLD_SCENE)
		await wait(0.4)
		_hide_wilds()
		await press(&"mount")
		await wait(0.12)
		await shot("v0.4a-mount-hop-%s" % h)
		await wait(0.5)
		await press(&"move_right", 0.5)
		await wait(0.05)
		await shot("v0.4a-akarima-ridden-%s" % h)
		var p0: Vector2 = hero_node().global_position
		await press(&"move_right", 0.5)
		print("akarima moved ", (hero_node().global_position - p0).length() / 0.5, " u/s mounted=", hero_node().mount_id)
		await press(&"move_left", 0.04)
		await wait(0.3)
		await shot("v0.4a-akarima-idle-%s" % h)
		await press(&"mount")
		await wait(0.15)
		await shot("v0.4a-dismount-hop-%s" % h)
		await wait(0.6)
		# Whalesy from the bay's south bank
		hero_node().global_position = Vector2(816, 626)
		await press(&"move_up", 0.1)
		await wait(0.2)
		print("bay bank at ", hero_node().global_position, " facing ", hero_node().facing8(), " water ", hero_node().call("_water_spot"))
		await press(&"mount")
		await wait(0.9)
		var p1: Vector2 = hero_node().global_position
		await press(&"move_up", 0.5)
		await wait(0.05)
		await shot("v0.4a-whalesy-bay-%s" % h)
		print("whalesy moved ", (hero_node().global_position - p1).length() / 0.5, " mounted=", hero_node().mount_id, " at ", hero_node().global_position)
		# swim up the town canal
		hero_node().global_position = Vector2(1008, 300)
		await press(&"move_up", 0.4)
		await wait(0.05)
		await shot("v0.4a-whalesy-canal-%s" % h)
		print("canal at ", hero_node().global_position, " terrain=", current_scene.call("terrain_at", hero_node().global_position))
		await press(&"move_left", 0.5)
		await wait(0.8)
		print("after bank push mounted=", hero_node().mount_id, " at ", hero_node().global_position)
		# Kazetsuru from the launch tile
		if hero_node().mount_id != "":
			hero_node().dismount(true)
		await wait(0.1)
		hero_node().global_position = current_scene.get("launch_pos")
		await wait(0.2)
		await press(&"mount")
		await wait(0.9)
		print("launch mount=", hero_node().mount_id)
		await shot("v0.4a-kazetsuru-ground-%s" % h)
		await press(&"interact")
		await wait(0.3)
		Input.action_press(&"move_down")
		await wait(1.2)
		await shot("v0.4a-kazetsuru-gliding-%s" % h)
		Input.action_release(&"move_down")
		print("glide at ", hero_node().global_position, " stamina=", hero_node().mount.stamina.value if hero_node().mount else -1)
		await wait(4.5)
		print("after stamina mounted=", hero_node().mount_id, " at ", hero_node().global_position)
		await press(&"mount")
		await wait(0.8)
		# the wheel: hold M
		Input.action_press(&"mount")
		await wait(0.7)
		await shot("v0.4a-mount-wheel-%s" % h)
		Input.action_release(&"mount")
		await wait(0.8)
		print("wheel pick mounted=", hero_node().mount_id)


## v0.4a crowd fight: a pack circles the hero; only 2 attack at once.
func _crowd(g: Node) -> void:
	g.choose_hero("boy")
	g.hero_level = 6
	g.world_pos = Vector2(1170, 970)
	g.has_world_pos = true
	await goto(g.WORLD_SCENE)
	await wait(0.3)
	_hide_wilds()
	var pack: Array = []
	while pack.size() < 4:  # the 4-pack for the screenshot
		for w in pack:
			w.queue_free()
		pack = current_scene.call("spawn_pack", hero_node().global_position)
	await wait(2.0)
	await shot("v0.4a-crowd-circle")
	var w: Node = current_scene
	print("tokens held ", w.get("pack_tokens").count())
	Input.action_press(&"attack")
	await wait(0.7)
	await shot("v0.4a-crowd-charge")
	Input.action_release(&"attack")
	await wait(0.12)
	await shot("v0.4a-crowd-charged-strike")
	await wait(0.6)
	await press(&"dodge")
	await wait(0.1)
	await press(&"attack")
	await wait(0.1)
	await shot("v0.4a-crowd-dash-strike")
	await wait(1.0)


# ---------- v0.5 mobile (portrait / landscape, forced touch) ----------
## Run with --resolution 540x960 (portrait); the scenario resizes the window to 960x540 for the landscape and
## rotation shots. Touch UI is forced on (Layout.force_touch), and taps go through InputEventScreenTouch.

func layout() -> Node:
	return root.get_node("/root/Layout")


func set_window(sz: Vector2i) -> void:
	DisplayServer.window_set_size(sz)
	root.size = sz
	await wait(0.4)
	print("window ", DisplayServer.window_get_size(), " root ", root.size, " layout ", layout().mode)


func tap(p_ui: Vector2, hold := 0.08) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = ui_px(p_ui)
	e.pressed = true
	Input.parse_input_event(e)
	await wait(hold)
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	await process_frame


## UI units to window pixels (the root's final stretch transform).
func ui_px(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func touch_layer() -> Node:
	for n in current_scene.get_children():
		if n.has_method("button_pos"):
			return n
	return null


func _mobile(g: Node, part: String) -> void:
	var L := layout()
	L.force_touch = true
	L.set_touch(true)
	L.set("_applied", "")
	L.call("_on_size_changed")
	if part == "field":
		g.choose_hero("boy")
		g.world_pos = Vector2(1180, 650)
		g.has_world_pos = true
		await goto(g.WORLD_SCENE)
		await wait(0.6)
		print("layout ", L.mode, " ui ", L.call("size"))
		await shot("mobile-portrait-field")
	if part == "menus":
		g.choose_hero("boy")
		g.hero_level = 6
		g.world_pos = Vector2(1180, 900)
		g.has_world_pos = true
		await goto(g.WORLD_SCENE)
		await wait(0.4)
		_hide_wilds()
		g.skill_progress.uses[String(g.equipped[0])] = 18
		await press(&"scroll")
		await wait(0.4)
		await shot("mobile-portrait-scroll-hero")
		var m: Node = null
		for n in current_scene.get_children():
			if n.has_method("_set_tab"):
				m = n
		m.call("_set_tab", 3)
		await wait(0.3)
		await shot("mobile-portrait-scroll-skills")
		# tap a card, then tap the E slot (tap-to-equip), then swipe the board
		var pnl: Control = m.get("_panel")
		var cr: Rect2 = m.call("_card_rect", 3)
		await tap(pnl.position + cr.get_center())
		await wait(0.2)
		await shot("mobile-portrait-skills-picked")
		var sr: Rect2 = m.call("_slot_rect", 1)
		await tap(pnl.position + sr.get_center())
		await wait(0.3)
		await shot("mobile-portrait-skills-equipped")
		# review fix: a second tap on the selected card evolves it by touch (Lotus Cut has 18 uses, ready)
		var c0: Rect2 = m.call("_card_rect", 0)
		await tap(pnl.position + c0.get_center() + Vector2(-40, 0))
		await wait(0.15)
		await tap(pnl.position + c0.get_center() + Vector2(-40, 0))
		await wait(0.3)
		print("touch evolve stage ", g.skill_progress.get_stage(g.equipped[0]))
		await shot("mobile-portrait-skills-touch-evolved")
		m.set("_scroll", 80.0)
		m.get("_content").queue_redraw()
		await wait(0.2)
		await shot("mobile-portrait-skills-scrolled")
		# rotate with the menu open: a near-square frame (mode held), then landscape
		await set_window(Vector2i(760, 760))
		await shot("mobile-rotate-1-mid-scroll-open")
		await set_window(Vector2i(960, 540))
		await shot("mobile-rotate-2-landscape-scroll-skills")
		m.call("_set_tab", 0)
		await wait(0.2)
		await shot("mobile-landscape-scroll-hero")
		await set_window(Vector2i(540, 960))
		await shot("mobile-rotate-3-back-to-portrait")
		m.call("_set_tab", 4)
		await wait(0.2)
		await shot("mobile-portrait-scroll-gear")
		m.call("_set_tab", 2)
		await wait(0.2)
		await shot("mobile-portrait-scroll-bond")
		m.call("close")
		await wait(0.3)
		await press(&"pause")
		await wait(0.3)
		await shot("mobile-portrait-pause")
		m.call("close")
		await wait(0.3)
	if part == "creation":
		await goto(g.TITLE_SCENE)
		await wait(0.5)
		await shot("mobile-portrait-title")
		await goto(g.INTRO_SCENE)
		await wait(2.0)
		await shot("mobile-portrait-intro")
		await key(KEY_ESCAPE)  # v0.5: skip the story to "choose yourself" in the Pale Keep
		await wait(1.6)
		current_scene.call("skip")
		await wait(0.6)
		await shot("mobile-portrait-hero-pick")
		await key(KEY_SPACE)
		await wait(0.6)
		await key(KEY_S)
		await key(KEY_S)
		await wait(0.3)
		await shot("mobile-portrait-creation-race")
		await key(KEY_SPACE)
		await wait(0.5)
		await shot("mobile-portrait-creation-path")
		await key(KEY_W)
		await wait(0.3)
		await shot("mobile-portrait-creation-branch")
		await key(KEY_SPACE)
		await wait(0.5)
		await shot("mobile-portrait-creation-classes")
		await set_window(Vector2i(960, 540))
		await shot("mobile-landscape-creation-classes")
		await set_window(Vector2i(540, 960))
	if part == "battle":
		g.choose_hero("boy")
		for id in [&"ripplet", &"dipdot"]:
			if g.db.has(id):
				g.party.add(Popple.create(g.db.get_species(id), 5))
		await goto(g.ENTRANCE_SCENE)
		await wait(2.5)
		await shot("mobile-portrait-entrance-talk")
		await wait(3.0)
		await key(KEY_SPACE)
		await wait(0.5)
		await shot("mobile-portrait-entrance-pick")
		await goto(g.BATTLE_SCENE)
		var b: Node = current_scene
		for i in 160:
			if b.get("mode") == 1:
				break
			await wait(0.25)
		await shot("mobile-portrait-battle-grid")
		# tap a move cell on the grid, then aim Attack when it has a target
		for turn in 8:
			for i in 160:
				if b.get("mode") == 1:
					break
				await wait(0.25)
			var acts: Array = b.get("actions")
			if acts[0]["ok"]:
				var pnl: Control = b.get("_panel")
				await tap(pnl.position + (b.call("_strip_rect", 0) as Rect2).get_center())
				await wait(0.3)
				await shot("mobile-portrait-battle-target")
				break
			var mc: Array = b.get("move_cells")
			if not mc.is_empty():
				var best: Vector2i = mc[0]
				for c2 in mc:
					if c2.x > best.x:
						best = c2
				var wp: Vector2 = b.call("cell_pos", best) - Vector2(0, 6)
				await tap(b.get_viewport().get_canvas_transform() * wp)
				await wait(1.5)
			else:
				await key(KEY_1 + acts.size() - 1)
				await wait(0.3)
		await set_window(Vector2i(960, 540))
		await wait(0.4)
		await shot("mobile-landscape-battle")
		await set_window(Vector2i(540, 960))
		await wait(0.4)
	if part == "field":
		# crowd fight, Whalesy, landscape field, rotation
		hero_node().global_position = Vector2(1170, 970)
		await wait(0.3)
		var pack: Array = current_scene.call("spawn_pack", hero_node().global_position)
		await wait(1.6)
		var tl := touch_layer()
		await tap(tl.call("button_pos", "attack"), 0.1)
		await wait(0.1)
		await tap(tl.call("button_pos", "skill_1"), 0.1)
		await wait(0.15)
		await shot("mobile-portrait-crowd-fight")
		for w in pack:
			if is_instance_valid(w):
				w.queue_free()
		await wait(0.5)
		hero_node().global_position = Vector2(816, 626)
		await press(&"move_up", 0.1)
		await wait(0.2)
		await tap(tl.call("button_pos", "mount"))
		await wait(0.9)
		await press(&"move_up", 0.5)
		await wait(0.1)
		await shot("mobile-portrait-whalesy")
		print("whalesy mounted=", hero_node().mount_id)
		await set_window(Vector2i(760, 760))
		await shot("mobile-rotate-field-mid")
		await set_window(Vector2i(960, 540))
		await shot("mobile-landscape-whalesy")
		if hero_node().mount_id != "":
			hero_node().dismount(true)
		hero_node().global_position = Vector2(1180, 650)
		await wait(0.6)
		await shot("mobile-landscape-field")
		await set_window(Vector2i(540, 960))


# ---------- v0.5 lane C: contract / evolution animations, mount hint, touch wheel ----------
## Desktop: run at 960x540 (scenario "ceremony"). Mobile: run at 540x960 (scenario "mobile_ceremony"): touch is forced,
## the portrait set is shot first, then the window turns to 960x540 for the landscape set.

func check_c(ok: bool, msg: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + msg)


func _downed_wild(species: StringName) -> Node:
	var h := hero_node()
	current_scene.call("_spawn_wild", species, h.global_position + Vector2(22, 0))
	var w: Node = null
	for n in get_nodes_in_group(&"wilds"):
		w = n
	w.call("_go_down")
	return w


## Opens the contract on a downed wild Popple with the chance forced to `chance`, and starts the offer (not awaited).
func _start_contract(species: StringName, chance: float) -> Node:
	var w := _downed_wild(species)
	await wait(0.2)
	var panel: Node = current_scene.get("contract")
	panel.set("force_chance", chance)  # v0.6 systems: the offer is one step (no readout to confirm)
	current_scene.call("_interact")
	await wait(0.3)
	return panel


func _ceremony(g: Node, mobile: bool) -> void:
	var L := layout()
	if mobile:
		L.force_touch = true
		L.set_touch(true)
		L.set("_applied", "")
		L.call("_on_size_changed")
	var sets: Array = ["portrait", "landscape"] if mobile else ["desktop"]
	for tag in sets:
		if tag == "landscape":
			await set_window(Vector2i(960, 540))
		g.choose_hero("boy")
		g.world_pos = Vector2(1180, 650)
		g.has_world_pos = true
		await goto(g.WORLD_SCENE)
		await wait(0.5)
		_hide_wilds()
		await shot("c-mount-hint-%s" % tag)
		check_c((g.get("flags") as PackedStringArray).has("hint_mounts"), "first mount hint shown once (%s)" % tag)
		for n in current_scene.get_children():
			if n.has_method("_draw_card") and n is CanvasLayer:
				n.queue_free()  # clear the tip so the next shots show the animations alone
		await wait(0.2)
		# --- contract success: Essence spiral, ring of light, name card, sparkle
		var panel: Node = await _start_contract(&"kindlit", 1.0)
		var cast: float = Contract.CAPTURE["contract_time"]
		await wait(cast + 0.12)
		await shot("c-contract-1-rise-%s" % tag)
		await wait(0.42)
		await shot("c-contract-2-spiral-%s" % tag)
		await wait(0.55)
		await shot("c-contract-3-ring-%s" % tag)
		await wait(0.4)
		await shot("c-contract-4-card-%s" % tag)
		await wait(0.3)
		await shot("c-contract-5-sparkle-%s" % tag)
		await wait(1.2)
		check_c(not panel.get("_busy") or not panel.get("_open"), "contract finished")
		check_c(g.get("contracted").has("kindlit"), "Kindlit contracted (%s)" % tag)
		# --- contract failure: the gentle fizzle
		panel = await _start_contract(&"koiloo", 0.0)
		await wait(cast + 0.45)
		await shot("c-contract-fail-1-wobble-%s" % tag)
		await wait(0.4)
		await shot("c-contract-fail-2-fizzle-%s" % tag)
		await wait(1.2)
		for n in get_nodes_in_group(&"wilds"):
			n.queue_free()
		await wait(0.2)
		# --- skip: a key (or tap) during the circle skips the circle and the animation
		panel = await _start_contract(&"ripplet", 1.0)
		await wait(0.4)
		var t0 := Time.get_ticks_msec()
		if mobile:
			await tap(Vector2(40, 40))
		else:
			await key(KEY_X)
		for i in 40:
			if not panel.get("_busy") or not panel.get("_open"):
				break
			await wait(0.05)
		check_c(Time.get_ticks_msec() - t0 < 1200 and g.get("contracted").has("ripplet"), "a tap / key skips the contract animation (%d ms)" % (Time.get_ticks_msec() - t0))
		await wait(0.6)
		for n in get_nodes_in_group(&"wilds"):
			n.queue_free()
		# --- evolution from Scroll > Bond (test option readies Froggle)
		var fr: Popple = g.call("test_ready_evolution")
		check_c(fr != null and String(fr.species.id) == "froggle", "test option readies Froggle")
		await press(&"scroll")
		await wait(0.4)
		var m: Node = current_scene.get("menus")
		m.call("_set_tab", 2)
		await wait(0.3)
		await shot("c-evolve-0-bond-tab-%s" % tag)
		var rows: Array = m.get("_rows")
		var ei := -1
		for i in rows.size():
			if String(rows[i].get("text", "")).begins_with("Evolve"):
				ei = i
		check_c(ei >= 0, "Bond tab offers 'Evolve Froggle into Nimbuffle'")
		if mobile:
			var pnl: Control = m.get("_panel")
			await tap(pnl.position + (m.call("_row_rect", ei) as Rect2).get_center())  # one tap, no second tap
		else:
			m.call("_activate", ei)
		await wait(0.3)
		await shot("c-evolve-1-start-%s" % tag)
		await wait(0.7)
		await shot("c-evolve-2-white-%s" % tag)
		await wait(0.9)
		await shot("c-evolve-3-swap-%s" % tag)
		await wait(1.0)
		await shot("c-evolve-4-fast-%s" % tag)
		await wait(0.28)
		await shot("c-evolve-5-burst-%s" % tag)
		await wait(0.55)
		await shot("c-evolve-6-reveal-%s" % tag)
		await wait(1.6)
		check_c(String(fr.species.id) == "nimbuffle", "Froggle became Nimbuffle (%s)" % tag)
		check_c(not paused, "the field is unpaused after the evolution")
		# skip: the next stage (Kumoroak) skipped straight to the reveal
		fr.meet_next_stage(g.get("db"))
		var r: Dictionary = g.call("evolve_popple", fr)
		load("res://scripts/ui/evolution_scene.gd").run(self, r)  # loaded late: the class needs the Layout autoload
		await wait(0.5)
		if mobile:
			await tap(Vector2(40, 40))
		else:
			await key(KEY_X)
		await wait(0.15)
		await shot("c-evolve-7-skipped-to-reveal-%s" % tag)
		if mobile:
			await tap(Vector2(40, 40))
		else:
			await key(KEY_X)
		await wait(0.3)
		check_c(not paused, "a second tap ends the evolution")
		# --- mounts on the launch deck (26,10): M, then the wheel (touch: tap a slot)
		var h := hero_node()
		h.global_position = current_scene.get("launch_pos")
		await wait(0.4)
		await shot("c-launch-deck-%s" % tag)
		if mobile:
			await tap(touch_layer().call("button_pos", "mount"))
		else:
			await press(&"mount")
		await wait(0.9)
		check_c(h.get("mount_id") == "kazetsuru", "M on the launch deck calls Kazetsuru (%s)" % tag)
		h.call("dismount", true)
		await wait(0.4)
		h.global_position = current_scene.get("launch_pos")
		await wait(0.2)
		Input.action_press(&"mount")
		await wait(0.6)
		Input.action_release(&"mount")
		await wait(0.05)
		await shot("c-mount-wheel-%s" % tag)
		await wait(0.6)
		var hud: Node = current_scene.get("hud")
		if mobile:
			check_c(h.get("wheel_open"), "touch: the wheel stays open after M is let go")
			await tap(hud.call("_wheel_slot", 0))  # Akarima
			await wait(0.9)
			check_c(h.get("mount_id") == "akarima", "touch: one tap on a wheel slot summons Akarima")
		else:
			check_c(not h.get("wheel_open") and h.get("mount_id") != "", "desktop: releasing M summons the wheel pick (%s)" % h.get("mount_id"))
		if h.get("mount_id") != "":
			h.call("dismount", true)
		await wait(0.4)
	if mobile:
		await set_window(Vector2i(540, 960))


# ---------- v0.6 systems lane: timed contract window, evolution triggers, levels ----------
## `systems6` (desktop 960x540) and `systems6_mobile` (run at 540x960: portrait touch, then landscape touch).
func _systems6(g: Node, mobile: bool) -> void:
	var L := layout()
	if mobile:
		L.force_touch = true
		L.set_touch(true)
		L.set("_applied", "")
		L.call("_on_size_changed")
	var sets: Array = ["portrait", "landscape"] if mobile else ["desktop"]
	for tag in sets:
		if tag == "landscape":
			await set_window(Vector2i(960, 540))
		g.choose_hero("boy")
		g.world_pos = Vector2(1180, 650)
		g.has_world_pos = true
		await goto(g.WORLD_SCENE)
		await wait(0.5)
		_hide_wilds()
		for n in current_scene.get_children():
			if n.has_method("_draw_card") and n is CanvasLayer:
				n.queue_free()
		await wait(0.2)
		check_c(g.hero_level == 1, "a new run starts at Lv 1 (%s)" % tag)
		var prompt: Node = current_scene.get("contract_prompt")
		var panel: Node = current_scene.get("contract")
		# --- the window: open, closing, then one tap / one key offers
		var w := _downed_wild(&"kindlit")
		await wait(0.5)
		await shot("s6-window-1-open-%s" % tag)
		check_c(float(w.get("window_left")) > 7.0 and (prompt.get("_card") as Control).visible, "the window opens with the prompt card (%.1f s, %s)" % [float(w.get("window_total")), tag])
		w.set("window_left", 2.4)
		await wait(0.35)
		await shot("s6-window-2-closing-%s" % tag)
		panel.set("force_chance", 1.0)
		if mobile:
			var b: Button = prompt.get("_btn")
			await tap(b.get_global_rect().get_center())  # one tap on the prompt
		else:
			await press(&"interact")
		await wait(Contract.CAPTURE["contract_time"] + 1.6)
		await shot("s6-window-3-offered-%s" % tag)
		await wait(2.2)
		check_c(g.get("contracted").has("kindlit"), "one prompt, one step: Kindlit contracted (%s)" % tag)
		await wait(1.0)
		for n in get_nodes_in_group(&"wilds"):
			n.queue_free()
		for i in 30:
			if (g.pending_levelups as Array).is_empty() and not hero_node().input_locked:
				break
			await wait(0.2)
		await wait(4.5)
		# --- out of reach: the card says to go closer; then the window runs out
		var h := hero_node()
		current_scene.call("_spawn_wild", &"ripplet", h.global_position + Vector2(120, -10))
		var w2: Node = null
		for n in get_nodes_in_group(&"wilds"):
			w2 = n
		w2.call("_go_down")
		await wait(0.5)
		await shot("s6-window-4-go-closer-%s" % tag)
		w2.set("window_left", 0.5)
		await wait(0.9)
		await shot("s6-window-5-timeout-%s" % tag)
		check_c(not w2.get("downed") and int(w2.get("tries")) == 1, "the window ran out: the Popple is back up and the next try is easier (%s)" % tag)
		check_c(not g.get("contracted").has("ripplet"), "no contract after a timeout")
		await wait(0.5)
		for n in get_nodes_in_group(&"wilds"):
			n.queue_free()
		await wait(4.0)
		# --- one tap on the Popple itself offers (touch and mouse)
		var w3 := _downed_wild(&"koiloo")
		await wait(0.4)
		panel.set("force_chance", 1.0)
		var at: Vector2 = to_screen(w3, (w3 as Node2D).global_position + Vector2(0, -8))  # window pixels
		if mobile:
			await tap(root.get_final_transform().affine_inverse() * at)
		else:
			await click(at)
		await wait(0.4)
		check_c(bool(w3.get("in_contract")) or g.get("contracted").has("koiloo"), "one tap on the calm Popple offers the contract (%s)" % tag)
		await wait(Contract.CAPTURE["contract_time"] + 4.0)
		for n in get_nodes_in_group(&"wilds"):
			n.queue_free()
		g.pending_levelups.clear()
		await wait(3.0)
		# --- the stand-in look: forms without a sheet, beside their drawn baby
		var lineup := ["froggle", "nimbuffle", "kumoroak", "kindlit", "lumawick", "ripplet", "koiloo"]
		var k := 0
		for id in lineup:
			if g.db.has(StringName(id)):
				current_scene.call("_spawn_wild", StringName(id), h.global_position + Vector2(-110 + k * 38, -46 if not mobile or tag == "landscape" else -60))
				k += 1
		for n in get_nodes_in_group(&"wilds"):
			n.set_physics_process(false)
			n.set_process(false)
		await wait(0.4)
		await shot("s6-standins-%s" % tag)
		for n in get_nodes_in_group(&"wilds"):
			n.queue_free()
		await wait(0.2)
		# --- an evolution with a newly reachable trigger: Froggle learns the rain skill by using its skill
		var fr: Popple = null
		for p in g.party.members:
			if String(p.species.id) == "froggle":
				fr = p
		check_c(fr != null, "Froggle is in the party")
		fr.level = 6
		fr.bond = 45.0
		var need := int(EvoRules.flag_def("learned_rain_skill")["n"])
		for i in need - 1:
			g.evo_skill_used(fr)
		g.evo_sync()
		check_c(not g.evolve_ready().has(fr), "Froggle is one skill use short")
		g.pending_levelups.clear()
		await wait(5.0)  # let the last level-up card leave
		await press(&"scroll")
		await wait(0.4)
		var m: Node = current_scene.get("menus")
		m.call("_set_tab", 2)
		await wait(0.3)
		await shot("s6-evo-1-bond-tab-%s" % tag)
		var rows: Array = m.get("_rows")
		var li := -1
		for i in rows.size():
			if String(rows[i].get("text", "")).contains("Froggle >"):
				li = i
		check_c(li >= 0, "the Bond tab shows Froggle's line (%s)" % (rows[li]["sub"] if li >= 0 else "?"))
		if mobile:
			var pnl: Control = m.get("_panel")
			await tap(pnl.position + (m.call("_row_rect", li) as Rect2).get_center())  # one tap
		else:
			m.call("_activate", li)
		await wait(0.4)
		await shot("s6-evo-2-line-card-%s" % tag)
		var card_open := false
		for n in m.get_children():
			if n.has_method("_draw_card") and n.get("popple") != null:
				card_open = true
		check_c(card_open, "one tap opens the evolution line card (%s)" % tag)
		if mobile:
			await tap(Vector2(40, 40))
		else:
			await key(KEY_X)
		await wait(0.3)
		m.call("close")
		await wait(0.4)
		g.evo_skill_used(fr)  # the last use: the trigger fires in the field
		await wait(0.5)
		await shot("s6-evo-3-trigger-%s" % tag)
		check_c(fr.flags.has("learned_rain_skill") and g.evolve_ready().has(fr), "using the skill %d times readies Froggle (%s)" % [need, tag])
		await wait(3.0)
		var r: Dictionary = g.call("evolve_popple", fr)
		load("res://scripts/ui/evolution_scene.gd").run(self, r)
		await wait(4.6)
		await shot("s6-evo-4-reveal-%s" % tag)
		for i in 3:
			if mobile:
				await tap(Vector2(40, 40))
			else:
				await key(KEY_X)
			await wait(0.3)
		check_c(String(fr.species.id) == "nimbuffle" and not paused, "Froggle became Nimbuffle (%s)" % tag)
		current_scene.call("respawn_companions")
		await wait(0.5)
		await shot("s6-evo-5-companion-%s" % tag)
		# the next line card: Nimbuffle needs the Tide dojo
		await press(&"scroll")
		await wait(0.4)
		m.call("_set_tab", 2)
		await wait(0.2)
		load("res://scripts/ui/evo_line_card.gd").show_for(m, fr)  # loaded late: the class needs the autoloads
		await wait(0.3)
		await shot("s6-evo-6-next-needs-%s" % tag)
		if mobile:
			await tap(Vector2(40, 40))
		else:
			await key(KEY_X)
		await wait(0.2)
		m.call("close")
		await wait(0.4)
		# --- a level-up: what changed, the new skill, what is next
		g.pending_levelups.clear()
		g.award_story_xp(1, "s6_shot_%s" % tag)
		g.award_team_xp(Progression.xp_for_fight(Progression.area_level(2)) * 6, "fights")
		g.get_node("/root/Events").levelups_ready.emit()
		await wait(0.7)
		await shot("s6-levelup-%s" % tag)
		check_c(g.hero_level > 1, "the hero levelled (Lv %d, %s)" % [g.hero_level, tag])
		await wait(4.0)
	if mobile:
		await set_window(Vector2i(540, 960))
# --- v0.6 environment ---
## Areas built from data (the real data/world/ when it exists, else the DEV fixture): every area at its spawn, Suiren >
## road > town on foot and back, Akarima through an exit, Whalesy through a swim exit, the crane deck travel map (tap
## only on touch), a harvest node locked then open, a sealed dojo door, a vista pull-back. touch: 540x960 single taps.
func _env(g: Node, touch: bool) -> void:
	var W := WorldDB
	if OS.get_environment("ENV_WORLD_DIR") != "":  # smoke-test another world folder (read-only)
		W.reset(OS.get_environment("ENV_WORLD_DIR"))
		print("env: world from ", W.root)
	elif not W.has_data(W.DEFAULT_ROOT):
		W.reset(W.FIXTURE_ROOT)
		print("env: using the DEV fixture world")
	var db: WorldDB = W.shared()
	var pre := "env-touch-" if touch else "env-"
	if touch:
		var L := layout()
		L.force_touch = true
		L.set_touch(true)
		await set_window(Vector2i(540, 960))
		L.set("_applied", "")
		L.call("_on_size_changed")
	else:
		await set_window(Vector2i(960, 540))
	g.reset_run()
	g.choose_hero("boy")
	g.flags.append("hint_mounts")
	g.flags.append("hint_launch")
	# 1. every area at its spawn
	for id in db.area_ids():
		g.travel(id, "")
		await wait(1.0)
		_hide_wilds()
		await wait(0.3)
		await shot(pre + "area-%s" % id)
		print("env area %s scene %s zoom %s lights %s" % [id, current_scene.scene_file_path.get_file(), current_scene.get("_cam").zoom.x, current_scene.get("area_rt").call("active_lights")])
		if not touch and not db.is_scene_backed(id):  # the far edge: void cells show the parallax backdrop
			var lay: AreaLayout = db.layout(id)
			for y in range(2, lay.h / 2):
				var x := lay.w / 2 + 6
				if lay.walkable(x, y):
					hero_node().global_position = AreaLayout.to_px([x, y + 2])
					break
			await wait(0.8)
			await shot(pre + "edge-%s" % id)
		if touch and id != "suiren":
			break
	# 2. Suiren > road on foot (locked first, then a story flag opens it)
	var t: Dictionary = {}
	var gate := ""
	for e in db.area("suiren").get("exits", []):
		t = db.travel_target("suiren", String(e["id"]))
		if not t.is_empty() and t.get("mode", "walk") == "walk":
			gate = String(e["id"])
			break
	if gate != "":
		g.travel("suiren", gate)
		await wait(1.0)
		var out: Vector2 = -_face_vec(String(db.find_exit("suiren", gate).get("face", "s")))
		await _walk(out, 1.2, touch)
		await shot(pre + "suiren-gate-locked")
		print("env locked: still in ", g.area)
		g.flags.append("act1_hollows_met")
		await _walk(out, 1.5, touch)
		await wait(1.0)
		print("env walked to ", g.area, " at ", hero_node().global_position)
		await shot(pre + "walk-arrive-%s" % g.area)
		# on to the next area: the road's other walk exit
		var road: String = g.area
		var next := ""
		for e in db.area(road).get("exits", []):
			var tt := db.travel_target(road, String(e["id"]))
			if not tt.is_empty() and tt["area"] != "suiren" and tt.get("mode", "walk") == "walk":
				next = String(e["id"])
				break
		if next != "":
			var ex := db.find_exit(road, next)
			hero_node().global_position = AreaLayout.to_px(ex["spawn"])
			await wait(0.2)
			await _walk(-_face_vec(String(ex.get("face", "s"))), 3.0, touch)
			await wait(1.0)
			print("env walked on to ", g.area)
			await shot(pre + "walk-arrive-%s" % g.area)
			# and back the way we came
			var back := db.travel_target(road, next)
			var bex := db.find_exit(String(back["area"]), String(back["entry"]))
			await wait(0.6)  # the arrival fade
			await _walk(-_face_vec(String(bex.get("face", "s"))), 4.0, touch)
			await wait(1.0)
			print("env walked back to ", g.area)
			await shot(pre + "walk-back-%s" % g.area)
	# 3. ride Akarima through an exit and arrive mounted
	if gate != "" and not touch:
		g.travel("suiren", gate)
		await wait(1.0)
		await press(&"mount")
		await wait(0.8)
		var out2: Vector2 = -_face_vec(String(db.find_exit("suiren", gate).get("face", "s")))
		await _walk(out2, 1.0, touch)
		await wait(1.0)
		await press(&"move_right", 0.25)
		await wait(0.1)
		print("env mounted arrival in ", g.area, " mount=", hero_node().get("mount_id"))
		await shot(pre + "akarima-through-exit")
	# 4. Whalesy through a swim exit
	var swim := _find_link_exit(db, "swim")
	if not swim.is_empty() and not touch:
		var ex2 := db.find_exit(swim["area"], swim["exit"])
		g.travel(String(swim["area"]), String(swim["exit"]))
		await wait(1.0)
		var r := AreaLayout.rect_px(ex2["rect"])
		hero_node().global_position = r.get_center() - (-_face_vec(String(ex2.get("face", "s")))) * 72.0
		g.travel_mount = ""
		current_scene.get("area_rt").call("_mount_now", "whalesy", false)
		await wait(0.3)
		await shot(pre + "whalesy-before-exit")
		await _walk(-_face_vec(String(ex2.get("face", "s"))), 1.5, touch)
		await wait(1.0)
		print("env swam to ", g.area, " mount=", hero_node().get("mount_id"), " terrain=", current_scene.call("terrain_at", hero_node().global_position))
		await shot(pre + "whalesy-through-exit")
	# 5. a town with nodes, a door, a deck and a vista
	var town := ""
	for id in db.town_ids():
		var a := db.area(id)
		if not db.is_scene_backed(id) and not (a.get("harvest_nodes", []) as Array).is_empty() and not (a.get("launch", []) as Array).is_empty():
			town = id
			break
	if town == "":
		print("env: no built town with nodes and a deck")
		quit()
		return
	var ta := db.area(town)
	g.travel(town, "")
	await wait(1.0)
	_hide_wilds()
	var rt: Node = current_scene.get("area_rt")
	# harvest node: locked, then open (the site's crew picker)
	var hn: Dictionary = ta["harvest_nodes"][0]
	hero_node().global_position = AreaLayout.to_px(hn["at"]) + Vector2(0, 14)
	await wait(0.4)
	await shot(pre + "harvest-node-prompt")
	await _act(touch)
	await wait(0.3)
	await shot(pre + "harvest-node-locked")
	g.harvest_force_unlock(true)
	await wait(0.2)
	await _act(touch)
	await wait(0.5)
	await shot(pre + "harvest-node-open")
	print("env harvest open=", rt.get("harvest_screen").call("is_open"), " view=", rt.get("harvest_screen").get("view"), " site=", rt.get("harvest_screen").get("site_id"))
	rt.get("harvest_screen").call("close")
	await wait(0.4)
	# a sealed dojo door
	for d in ta.get("doors", []):
		if String(d.get("dojo", "")) != "":
			hero_node().global_position = AreaLayout.to_px(d["at"]) + Vector2(0, 14)
			await wait(0.4)
			await _act(touch)
			await wait(0.3)
			await shot(pre + "dojo-door-sealed")
			break
	# a vista pull-back
	for v in ta.get("vistas", []):
		hero_node().global_position = AreaLayout.rect_px(v["rect"]).get_center()
		await wait(1.6)
		await shot(pre + "vista-pullback")
		print("env vista zoom ", current_scene.get("_cam").zoom.x)
		await _walk(Vector2.DOWN, 0.4, touch)
		await wait(0.8)
		print("env after vista zoom ", current_scene.get("_cam").zoom.x)
		break
	# the crane deck: the travel map (tap only on touch), fly to a seen town, arrive on Kazetsuru
	hero_node().global_position = AreaLayout.to_px(ta["launch"][0]["at"])
	await wait(0.4)
	await _act(touch)
	await wait(0.5)
	await shot(pre + "travel-map")
	var map: Node = rt.get("map")
	var dest := ""
	for k in (map.get("buttons") as Dictionary):
		if k != "close" and k != town:
			dest = k
			break
	print("env map open=", map.call("is_open"), " stops=", map.get("stops"), " dest=", dest)
	if dest != "":
		var b: Button = map.get("buttons")[dest]
		if touch:
			await tap(b.get_global_rect().get_center())
		else:
			b.grab_focus()
			await wait(0.1)
			await key(KEY_ENTER)
		await wait(1.4)
		print("env flew to ", g.area, " mount=", hero_node().get("mount_id"))
		await shot(pre + "flew-to-%s" % g.area)
	if touch:
		var L2 := layout()
		L2.force_touch = false
		L2.set_touch(false)
		await set_window(Vector2i(960, 540))
	print("env done")


## Compiler look pass: every area (or ENV_AREAS=id,id) at its spawn, beside its first colossal landmark, in its first
## arena and on its first vista (pulled back). ENV_ZOOM=0.5 overrides the field zoom to compare camera widths.
func _env_tour(g: Node) -> void:
	var db: WorldDB = WorldDB.shared()
	await set_window(Vector2i(960, 540))
	g.reset_run()
	g.choose_hero("boy")
	g.flags.append("hint_mounts")
	g.flags.append("hint_launch")
	var only := OS.get_environment("ENV_AREAS")
	var zoom := OS.get_environment("ENV_ZOOM")
	for id in db.area_ids():
		if only != "" and not only.split(",").has(id):
			continue
		g.travel(id, "")
		await wait(1.0)
		_hide_wilds()
		var rt: Node = current_scene.get("area_rt")
		if zoom != "":
			rt.set("base_zoom", float(zoom))
		await wait(0.9)
		await shot("tour-%s-1-spawn" % id)
		var a := db.area(id)
		var lay: AreaLayout = db.layout(id)
		for p in a.get("props", []):
			if db.kit_entry(String(p.get("kit", ""))).get("class", "") == "colossal":
				var c := AreaLayout.cell_of(p["at"])
				var best := Vector2i(-1, -1)
				for r in range(2, 9):  # the nearest walkable cell below or beside the landmark
					for dx in range(-r, r + 1):
						if best.x < 0 and lay.walkable(c.x + dx, c.y + r):
							best = Vector2i(c.x + dx, c.y + r)
					if best.x >= 0:
						break
				if best.x >= 0:
					hero_node().global_position = AreaLayout.to_px([best.x, best.y])
					await wait(0.9)
					await shot("tour-%s-2-landmark" % id)
					break
		for ar in a.get("arenas", []):
			hero_node().global_position = AreaLayout.rect_px(ar["rect"]).get_center()
			await wait(0.9)
			await shot("tour-%s-3-arena" % id)
			break
		for v in a.get("vistas", []):
			hero_node().global_position = AreaLayout.rect_px(v["rect"]).get_center()
			await wait(1.8)
			await shot("tour-%s-4-vista" % id)
			break
	print("env tour done")


func _face_vec(face: String) -> Vector2:
	return {"n": Vector2.UP, "s": Vector2.DOWN, "e": Vector2.RIGHT, "w": Vector2.LEFT}.get(face, Vector2.DOWN)


func _find_link_exit(db: WorldDB, mode: String) -> Dictionary:
	for l in db.region.get("links", []):
		if String(l.get("mode", "walk")) == mode:
			var e := WorldDB.split_end(String(l["a"]))
			return {"area": e[0], "exit": e[1]}
	return {}


## Walk (keys) or drag the touch stick (touch) in a direction for `sec` seconds.
func _walk(dir: Vector2, sec: float, touch: bool) -> void:
	var acts := []
	if dir.x > 0.3: acts.append(&"move_right")
	if dir.x < -0.3: acts.append(&"move_left")
	if dir.y > 0.3: acts.append(&"move_down")
	if dir.y < -0.3: acts.append(&"move_up")
	if touch:
		var tl := touch_layer()
		var home: Vector2 = tl.call("stick_home") if tl else Vector2(60, 400)
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = ui_px(home)
		e.pressed = true
		Input.parse_input_event(e)
		await wait(0.05)
		var m := InputEventScreenDrag.new()
		m.index = 0
		m.position = ui_px(home + dir.normalized() * 30.0)
		m.relative = dir.normalized() * 30.0
		Input.parse_input_event(m)
		await wait(sec)
		e = e.duplicate()
		e.pressed = false
		Input.parse_input_event(e)
		await process_frame
		return
	for a in acts:
		Input.action_press(a)
	await wait(sec)
	for a in acts:
		Input.action_release(a)
	await process_frame


func _act(touch: bool) -> void:
	if touch:
		var tl := touch_layer()
		await tap(tl.call("button_pos", "interact"))
	else:
		await press(&"interact")
