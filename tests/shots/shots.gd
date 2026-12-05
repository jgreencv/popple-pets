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
	if scenario in ["v06", "dojo"]:  # v0.6 dojo
		await _dojo(g, false)
	if scenario in ["v06", "mobile_dojo"]:  # v0.6 dojo
		await _dojo(g, true)
	if scenario in ["dojo_auto", "mobile_dojo_auto"]:  # v0.6 dojo: every dojo start to badge on auto-battle
		var a3 := OS.get_cmdline_user_args()
		await _dojo_auto(g, scenario == "mobile_dojo_auto", String(a3[2]) if a3.size() > 2 else "", int(a3[3]) if a3.size() > 3 else 0, a3.size() > 4 and String(a3[4]) == "master")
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
		for turn in 16:  # v0.6 dojo: AP/MP turns and heights take a few more turns to close in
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


# ---------- v0.6 dojo combat (DOJO-COMBAT-v0.6.md 6.3) ----------
## Desktop: --resolution 960x540, scenario "dojo" (keys and mouse). Mobile: --resolution 540x960, scenario
## "mobile_dojo" (touch forced, single taps only; one landscape shot). Runs "tide" (the sample stands in while
## data/dojos/tide.json is missing): entrance + floor ladder, floor 1 with heights and terrain, the move path,
## a height-bonus target tip, a hazard warning, a wild guest's contract window and the ceremony, the victory card
## with Next floor / Rest outside, the boss floor, a phase break, and the seal card.

func _wait_mode(b: Node, m: int = 1, tries: int = 200) -> bool:
	for i in tries:
		if not is_instance_valid(b) or b.get("mode") == m or b.get("_card_wait"):
			return is_instance_valid(b) and b.get("mode") == m
		await wait(0.1)
	return false


func _dojo_tap_or_click(b: Node, wp: Vector2, mobile: bool) -> void:
	var ui: Vector2 = b.get_viewport().get_canvas_transform() * wp
	if mobile:
		await tap(ui)
	else:
		await click(to_screen(b, wp))


func _dojo(g: Node, mobile: bool) -> void:
	var pre := "mobile-dojo-" if mobile else "dojo-"
	if mobile:
		var L := layout()
		L.force_touch = true
		L.set_touch(true)
		L.set("_applied", "")
		L.call("_on_size_changed")
	g.choose_hero("boy")
	for id in [&"ripplet", &"dipdot", &"kindlit"]:
		if g.db.has(id):
			g.party.add(Popple.create(g.db.get_species(id), 6))
	g.flags = PackedStringArray()
	g.dojos_beaten = PackedStringArray()
	g.essence = 80.0
	g.enter_dojo("tide", Vector2(1180, 650))
	await wait(3.2)
	await shot(pre + "entrance")
	if mobile:
		await tap(Vector2(100, 100))
	else:
		await key(KEY_SPACE)
	await wait(0.5)
	await shot(pre + "pick")
	if mobile:
		var e: Node = current_scene
		var pk: Control = e.get("_pick")
		var n: int = (e.get("_picked") as Array).size()
		await tap(pk.position + (e.call("_row_rect", n) as Rect2).get_center())
	else:
		await key(KEY_ENTER)
	await wait(1.6)
	var b: Node = current_scene
	print("dojo battle scene: ", b.name, " map ", b.get("map").size)
	await _wait_mode(b)
	await shot(pre + "floor1")
	# move: hover (desktop) or look at the farthest blue cell, then take it
	var mc: Array = b.get("move_cells")
	if not mc.is_empty():
		var best: Vector2i = mc[0]
		for c2 in mc:
			if c2.x > best.x or (c2.x == best.x and c2.y < best.y):
				best = c2
		var wp: Vector2 = b.call("cell_pos", best) - Vector2(0, 4)
		if not mobile:
			var mm := InputEventMouseMotion.new()
			mm.position = to_screen(b, wp)
			mm.global_position = mm.position
			root.push_input(mm)
			await wait(0.3)
			await shot(pre + "move-path")
		await _dojo_tap_or_click(b, wp, mobile)
		await _wait_mode(b)
	# a height-bonus target: the acting unit stands one level above a foe next to it
	var cur: Node = b.get("current")
	var m: Object = b.get("map")
	var foe: Node = null
	for u in b.get("units"):
		if u.hp > 0 and u.team == 1:
			foe = u
			break
	if cur and foe:
		var hi := Vector2i(-1, -1)
		var lo := Vector2i(-1, -1)
		for y in m.size.y:
			for x in m.size.x - 1:
				var a2 := Vector2i(x, y)
				var b2 := Vector2i(x + 1, y)
				if m.walkable(a2) and m.walkable(b2) and m.height(a2) == m.height(b2) + 1 and (b.call("unit_at", a2) == null or b.call("unit_at", a2) == cur) and (b.call("unit_at", b2) == null or b.call("unit_at", b2) == foe):
					hi = a2
					lo = b2
				elif m.walkable(a2) and m.walkable(b2) and m.height(b2) == m.height(a2) + 1 and m.terrain(b2) == "." and (b.call("unit_at", b2) == null or b.call("unit_at", b2) == cur) and (b.call("unit_at", a2) == null or b.call("unit_at", a2) == foe) and hi.x < 0:
					hi = b2
					lo = a2
		if hi.x >= 0:
			for pair in [[cur, hi], [foe, lo]]:
				pair[0].cell = pair[1]
				pair[0].position = b.call("cell_pos", pair[1])
				pair[0].z_index = b.get("board").unit_z(pair[1])
			cur.ap = 6
			b.call("_begin_player_turn")
			await wait(0.2)
			if mobile:
				await _dojo_tap_or_click(b, foe.position - Vector2(0, 10), true)  # quick attack: the first tap arms Attack
			else:
				await key(KEY_1)
				var mm2 := InputEventMouseMotion.new()
				mm2.position = to_screen(b, foe.position - Vector2(0, 10))
				mm2.global_position = mm2.position
				root.push_input(mm2)
			await wait(0.3)
			await shot(pre + "target-height")
			if mobile:
				await _dojo_tap_or_click(b, foe.position - Vector2(0, 10), true)  # ... the second confirms
			else:
				await key(KEY_ENTER)
			await _wait_mode(b)
			await shot(pre + "after-attack")
	# hazard warning (vents erupt on round 3: the warning shows the round before)
	if b.get("mode") == 1:
		b.set("round_no", 2)
		b.call("_update_warnings")
		await wait(0.25)
		if not mobile:
			await shot(pre + "hazard-warn")
	# the wild guest runs in; weaken it to open the contract window
	var w: Node = null
	var had_wild := false
	for def in (b.get("waiting") as Array).duplicate():
		if String(def.get("kind", "")) == "wild":
			(b.get("waiting") as Array).erase(def)
			await b.call("_appear", def)
			had_wild = true
	if not had_wild:  # this floor has no guest in the data: one runs in for the contract shots
		await b.call("_appear", {"kind": "wild", "species": "uribun", "level": 5, "cell": [3, 0]})
	for u in b.get("units"):
		if u.kind == "wild" and u.hp > 0:
			w = u
	if w and b.get("mode") == 1:
		w.hp = int(w.max_hp * 0.4)
		b.call("_deal", w, int(ceil(w.max_hp * (0.41 - ContractWindow.weaken_at()))), Color.WHITE)  # to the shared weaken line
		b.call("_begin_player_turn")
		await wait(0.4)
		await shot(pre + "contract-window")
		var btn: Control = b.get("_contract_btn")
		print("contract button visible=", btn.visible, " chance=", b.call("_contract_chance", w))
		if btn.visible:
			b.set("tutorial", true)  # the tutorial rule (chance 100%) so the shot shows the success ceremony
			if mobile:
				await tap(btn.position + btn.size / 2.0)
			else:
				await key(KEY_C)
			await wait(0.9)
			await shot(pre + "ceremony")
			print("party after contract: ", g.party.members.size(), " harvest ", g.party.harvest.size())
			await wait(4.5)
			await _wait_mode(b, 1, 60)
	# finish the floor on auto
	await key(KEY_F2)
	for i in 600:
		if b.get("_card_wait"):
			break
		await wait(0.1)
	b.set("auto_play", false)
	await wait(0.3)
	await shot(pre + "victory-floor")
	print("flags after floor 1: ", g.flags)
	# the designer's dojos have 2-3 trainer floors: skip to the master floor for the boss shots
	var drun: DojoRun = b.get("run")
	for fi in range(1, drun.stage_count() - 1):
		if not g.flags.has(drun.flag_for(fi)):
			g.flags.append(drun.flag_for(fi))
	drun.floor_i = maxi(drun.floor_i, drun.stage_count() - 2)
	if mobile:
		var card: Control = b.get("_card")
		var nb := _find_button(card, "NEXT FLOOR")
		if nb:
			await tap(nb.get_global_rect().get_center())
	else:
		await key(KEY_ENTER)
	await wait(2.2)
	b = current_scene
	await _wait_mode(b)
	await shot(pre + "boss-floor")
	if mobile:
		await set_window(Vector2i(960, 540))
		await wait(0.5)
		await shot(pre + "landscape")
		await set_window(Vector2i(540, 960))
		await wait(0.5)
	# phase break: one big hit on the boss stops at the line and fires phase 2
	var boss: Node = b.get("boss")
	if boss and b.get("mode") == 1:
		var ph: int = b.call("_deal", boss, boss.max_hp, Color.WHITE)
		print("phase fired: ", ph, " boss hp ", boss.hp, "/", boss.max_hp)
		if ph >= 0:
			b.call("_phase_break", ph)
			await wait(0.5)
			await shot(pre + "phase")
			await wait(1.4)
			await shot(pre + "phase-after")
			if b.get("mode") != 3:
				b.call("_begin_player_turn")
	await key(KEY_F2)
	for i in 900:
		if b.get("_card_wait"):
			break
		await wait(0.1)
	b.set("auto_play", false)
	await wait(0.3)
	await shot(pre + "seal")
	print("dojos_beaten: ", g.dojos_beaten, " flags: ", g.flags)
	if mobile:
		var nb2 := _find_button(b.get("_card"), "LEAVE")
		if nb2:
			await tap(nb2.get_global_rect().get_center())
	else:
		await key(KEY_ENTER)
	await wait(2.0)
	print("back in: ", current_scene.name, " run=", g.dojo_run)


## v0.6 dojo: plays a dojo (or all four) from the entrance hall to the badge on auto-battle, with a team at the
## level the map expects (Progression.dojo_level of the dojo's town, +`level_plus`). A lost floor is retried from
## the hall (cleared floors stay cleared), up to 6 visits. One shot of every floor, and of the master floor.
##   ... --script res://tests/shots/shots.gd -- OUTDIR dojo_auto [dojo_id] [level_plus] [master]
##   ... --resolution 540x960 ... -- OUTDIR mobile_dojo_auto [dojo_id] [level_plus]   (touch, portrait)
func _dojo_auto(g: Node, mobile: bool, only: String, level_plus: int, master_only: bool = false) -> void:
	var pre := "mobile-auto-" if mobile else "auto-"
	if mobile:
		var L := layout()
		L.force_touch = true
		L.set_touch(true)
		L.set("_applied", "")
		L.call("_on_size_changed")
	var ids: Array = [only] if only != "" else ["tide", "mist_temple", "kiln_court", "lantern_river"]
	for id: String in ids:
		var data: Dictionary = DojoRun.load_dojo(id)
		var ti := maxi(1, Progression.town_index(String(data.get("town", "suiren"))))
		var lv := Progression.dojo_level(ti, true) + level_plus
		g.choose_hero("boy")
		g.hero_level = lv
		for p in g.party.members:
			p.level = lv
		for sid in [&"ripplet", &"mudlet", &"kindlit"]:
			if g.db.has(sid):
				g.party.add(Popple.create(g.db.get_species(sid), maxi(1, lv - 1)))
		g.flags = PackedStringArray()
		g.dojos_beaten = PackedStringArray()
		g.essence = 80.0
		g.bag.items["tea"] = 3
		if master_only:  # a fifth argument "master": the trainer floors count as cleared
			for fi in (data.get("stages", []) as Array).size() - 1:
				g.flags.append("dojo_%s_f%d" % [id, fi + 1])
		var visits := 0
		var floors_won := 0
		var floors_lost := 0
		var shot_master := false
		while not g.dojos_beaten.has(id) and visits < 6 and not bool(data.get("kind", "dojo") == "encounter" and visits > 0):
			visits += 1
			for p in g.party.members:
				p.hp = p.max_hp()
			Engine.time_scale = 1.0
			g.enter_dojo(id, Vector2(1180, 650))
			await wait(3.2)
			if current_scene.get("auto_play") == null:  # the entrance hall (an encounter goes straight to the fight)
				if visits == 1:
					await shot(pre + id + "-hall")
				if mobile:
					await tap(Vector2(100, 100))
				else:
					await key(KEY_SPACE)
				await wait(0.5)
				if mobile:
					var e: Node = current_scene
					var pk: Control = e.get("_pick")
					var n: int = (e.get("_picked") as Array).size()
					await tap(pk.position + (e.call("_row_rect", n) as Rect2).get_center())
				else:
					await key(KEY_ENTER)
				await wait(1.6)
			while current_scene != null and current_scene.get("auto_play") != null:
				var b: Node = current_scene
				var run: DojoRun = b.get("run")
				var fl := run.floor_i + 1
				await _wait_mode(b)
				var tag := "%s%s-%s" % [pre, id, "master" if run.is_boss() else "f%d" % fl]
				if not run.is_boss() or not shot_master:
					await shot(tag)
					shot_master = shot_master or run.is_boss()
				Engine.time_scale = 4.0
				b.call("_toggle_auto")
				var guard := 0
				while is_instance_valid(b) and not b.get("_card_wait") and guard < 4000:
					guard += 1
					await wait(0.2)
				if not is_instance_valid(b) or guard >= 4000:
					print("DOJO_AUTO %s floor %d: STUCK (no result card)" % [id, fl])
					break
				var won: bool = b.get("won")
				print("DOJO_AUTO %s floor %d (%s): %s in %d rounds, visit %d" % [id, fl, run.stage().get("name", ""), "WON" if won else "LOST", b.get("round_no"), visits])
				var left := PackedStringArray()
				for u in b.get("units"):
					if u.hp > 0:
						left.append("%s%s %d/%d" % ["" if u.team == 0 else ("foe " if u.team == 1 else "wild "), u.display_name, u.hp, u.max_hp])
				print("  standing: ", ", ".join(left))
				if won:
					floors_won += 1
				else:
					floors_lost += 1
				if run.is_boss() and won:
					Engine.time_scale = 1.0
					await wait(0.4)
					await shot(tag + "-seal")
					Engine.time_scale = 4.0
				while is_instance_valid(b) and current_scene == b:
					await wait(0.2)  # auto mode leaves the card by itself (next floor, or outside)
				await wait(1.2)
			Engine.time_scale = 1.0
			await wait(1.0)
		print("DOJO_AUTO %s RESULT: badge=%s visits=%d floors_won=%d floors_lost=%d team_lv=%d flags=%s" % [id, g.dojos_beaten.has(id), visits, floors_won, floors_lost, lv, g.flags])
	Engine.time_scale = 1.0


func _find_button(n: Node, text: String) -> Button:
	if n == null:
		return null
	if n is Button and (n as Button).text == text:
		return n
	for c in n.get_children():
		var r := _find_button(c, text)
		if r:
			return r
	return null
