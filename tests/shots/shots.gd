extends SceneTree
## Desktop screenshot driver (needs a display; on Linux CI use xvfb-run):
##   xvfb-run -a godot --path . --resolution 960x540 --script res://tests/shots/shots.gd -- OUTDIR [scenario]
## Drives the real scenes with simulated input actions and saves PNGs. Used for the v0.2 review screenshots.
## v0.6 nav: `nav` (960x540, keys only) and `nav_portrait` (switches the window to 540x960 itself, touch UI on,
## single taps only): run both with --resolution 960x540.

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
	if DisplayServer.get_name() == "headless":
		return  # v0.6 dojo: `--headless --fixed-fps 30 ... dojo_auto` is the fast balance run (no pictures)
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
		current_scene.menus.goto("scroll/log")  # v0.6 nav: was D once
		await wait(0.1)
		await shot("scroll-popples")
		current_scene.menus.goto("scroll/skills")  # v0.6 nav: was D twice more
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
		# v0.6 nav: routes instead of A / D counts. Since v0.5 the intro ends in the Pale Keep, not the field, so
		# there may be no menu here (this used to raise a script error on `menus`): skip the menu shots then.
		var mv: Node = current_scene.get("menus") if current_scene else null
		if mv == null:
			print("v03: no field menu after the intro (v0.5 flow), menu shots skipped")
		else:
			mv.call("goto", "hero/resonance")  # the old Gear tab (was D x4)
			await wait(0.3)
			await shot("v0.3-gear-tab")
			for i in 8:
				g.drop_gear()
			mv.call("_rebuild")
			for i in 18:
				await key(KEY_S)
			await wait(0.2)
			await shot("v0.3-gear-scrolled")
			mv.call("goto", "scroll/skills")  # was A back to Skills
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
		var mv: Node = current_scene.get("menus") if current_scene else null  # the new run may sit in the intro
		if mv:
			mv.goto("scroll/skills")  # v0.6 nav: was D x3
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
	if scenario in ["all", "intro"]:  # v06-story: the light cutscene, then choose yourself
		g.set("tutorial_skip", false)
		await goto(g.INTRO_SCENE)
		await wait(2.2)
		await shot("intro")
		await key(KEY_ESCAPE)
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
	if scenario in ["v05", "story", "opening"]:  # v06-story
		await _story(g, "land")
	if scenario in ["story", "story_portrait", "opening_portrait"]:  # v06-story
		await _story(g, "port")
	if scenario in ["story", "skip_tutorial"]:  # v06-story
		await _skip_tutorial(g)
	if scenario in ["story", "froggle"]:  # v06-story
		await _froggle(g, false)
	if scenario in ["story", "froggle_touch"]:  # v06-story
		await _froggle(g, true)
	if scenario in ["story", "hollows"]:  # v06-story
		await _hollows(g)
	if scenario in ["story", "old_save"]:  # v06-story
		await _old_save(g)
	if scenario in ["story_walk", "story_walk_portrait"]:  # v06-story
		await _story_walk(g)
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
		await _dojo_auto(g, scenario == "mobile_dojo_auto", String(a3[2]) if a3.size() > 2 else "", int(a3[3]) if a3.size() > 3 else 0, String(a3[4]) if a3.size() > 4 else "", String(a3[5]) if a3.size() > 5 else "")
	if scenario in ["v06", "env"]:  # v0.6 environment
		await _env(g, false)
	if scenario in ["env_touch"]:
		await _env(g, true)
	if scenario in ["env_tour"]:  # compiler: a look at every area's landmark, arena and edge (ENV_AREAS=a,b limits it)
		await _env_tour(g)
	# v0.6 live-combat: plug-in scenarios tests/shots/lc_*.gd (`extends RefCounted`, `func run(s)`, s = this tree)
	if scenario in ["lc_hero", "lc_world", "lc_arena"]:
		await _lc_run("res://tests/shots/%s.gd" % scenario)
	if scenario == "lc_mobile":
		var L := layout()
		L.force_touch = true
		L.set_touch(true)
		L.set("_applied", "")
		L.call("_on_size_changed")
		lc_mobile = true
		await _lc_run("res://tests/shots/lc_hero.gd")
		await _lc_run("res://tests/shots/lc_world.gd")
	# end v0.6 live-combat
	# v0.6 lighting: before/after pairs + the Light Lab (docs/lighting/PLAN.md section 6)
	if scenario == "lighting":
		await _lighting(g)
	if scenario == "lighting_touch":
		await _lighting_touch(g)
	if scenario in ["v06", "nav_toast"]:  # v0.6 nav: toasts stay off the level-up card
		await _nav_toast(g)
	if scenario in ["v06", "nav"]:
		await _nav(g, false)
	if scenario in ["v06", "nav_portrait"]:
		await _nav(g, true)
	if scenario == "lighting_audit":  # v0.6 lighting: per-area light counts per tier, raw lights, one LOW shot each
		await _lighting_audit(g)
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
	m.call("goto", "system")  # v0.6 nav: pause shows the hub; the Music rows live on System
	await wait(0.2)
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


# v0.6 live-combat: plug-in runner (lc_mobile = true while the lc_mobile scenario forces portrait touch)
var lc_mobile := false


func _lc_run(path: String) -> void:
	if ResourceLoader.exists(path):
		print("lc scenario ", path, " mobile=", lc_mobile)
		await (load(path) as GDScript).new().run(self)
# end v0.6 live-combat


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


# v06-story: shots for the v0.6 opening and the Suiren chain (scenarios opening, opening_portrait, skip_tutorial,
# froggle, froggle_touch, hollows, old_save; story / story_portrait are aliases of the opening).
func _story_window(port: bool) -> void:
	paused = false  # a scenario that ended inside a world talk leaves the tree paused (the game's goto_scene unpauses)
	var L := layout()
	L.force_touch = port
	L.set_touch(port)
	await set_window(Vector2i(540, 960) if port else Vector2i(960, 540))
	L.set("_applied", "")
	L.call("_on_size_changed")


func _btn_tap(b: Control) -> void:
	await tap(b.global_position + b.size / 2.0)


## The whole opening: title > light > pick > name > race/path/weapon > home town > login > night > Keep > docks.
## "land": keys at 960x540. "port": single taps only at 540x960 (touch UI on).
func _story(g: Node, mode: String) -> void:
	var port := mode == "port"
	var pre := "opening-" + ("portrait-" if port else "")
	await _story_window(port)
	g.call("reset_run")
	await goto(g.TITLE_SCENE)
	await wait(0.4)
	await shot(pre + "00-title")
	if port:
		var menu: Control = current_scene.get("_menu")
		var its: Array = current_scene.get("_items")
		var ni := 0
		for i in its.size():
			if its[i]["id"] == "new":
				ni = i
		await tap(menu.global_position + Vector2(menu.size.x / 2.0, 34.0 * (ni + 0.5)))  # one tap on the NEW GAME row
	else:
		var items: Array = current_scene.get("_items")
		for i in items.size():
			if items[i]["id"] == "new":
				current_scene.set("_sel", i)
		await key(KEY_ENTER)
	await wait(1.2)
	var intro: Node = current_scene
	check_dream(intro.has_method("skip") and intro.get("quick") == false, "NEW GAME opens the light cutscene")
	await wait(3.0)
	await shot(pre + "01-light")
	if port:
		await _btn_tap(intro.get("_skip"))
	else:
		await key(KEY_ESCAPE)
	await wait(0.6)
	await shot(pre + "02-pick")
	var pick: Node = intro.get("_pick")
	if port:
		var cards: Array = pick.get("_cards")
		await tap((cards[1] as Control).global_position + Vector2(40, 50))
		await wait(0.2)
		await _btn_tap(pick.get("_begin"))
	else:
		await key(KEY_D)
		await key(KEY_SPACE)
	await wait(0.5)
	var ne: Node = intro.get("_name")
	check_dream(ne.visible, "the hero pick opens the name step")
	if port:
		var chips: Array = ne.get("_chips")
		await _btn_tap(chips[2])
	else:
		ne.call("set_name_text", "Nova")
	await wait(0.3)
	await shot(pre + "03-name")
	if port:
		await _btn_tap(ne.get("_ok"))
	else:
		await key(KEY_ENTER)
	await wait(0.5)
	var cr: Control = intro.get("_create")
	check_dream(cr.visible, "the name step opens race creation")
	await shot(pre + "04-race")
	for step in 3:
		if port:
			var nx: Rect2 = cr.call("_next_rect")
			await tap(nx.get_center())
		else:
			await key(KEY_SPACE)
		await wait(0.4)
		if step == 0:
			await shot(pre + "05-path")
	await wait(1.2)
	var home: Node = current_scene
	check_dream(String(g.get("current_scene")) == "res://scenes/story/home_town.tscn", "creation leads to the home town")
	check_dream(g.call("hero_name") == ("Yuna" if port else "Nova"), "the typed name is kept (%s)" % g.call("hero_name"))
	await wait(1.0)
	await shot(pre + "06-home-arrive")
	var talk: Node = home.get("talk")
	for i in 10:
		if not talk.get("active"):
			break
		if port:
			await tap(Vector2(130, 200))
		else:
			await key(KEY_SPACE)
		await wait(0.05)
	await wait(0.3)
	await shot(pre + "07-home-walk")
	# walk to the first friend: tap the friend (touch) or hold D (keys)
	var fx: Array = home.get("_friends_x")
	if port:
		var vsx: float = layout().call("size").x
		for k in 8:  # tap the right edge of the street to walk until the friend is on screen
			var cam0: float = home.get("_cam")
			if float(fx[0]) - cam0 < vsx - 20:
				break
			await tap(Vector2(vsx - 8, float(home.get("_ground")) + 10))
			await wait(1.2)
		var cam: float = home.get("_cam")
		await tap(Vector2(float(fx[0]) - cam, float(home.get("_ground")) - 20))
		for i in 60:
			await wait(0.1)
			if talk.get("active"):
				break
	else:
		Input.action_press(&"move_right")
		for i in 80:
			await wait(0.1)
			if float(home.get("hero_x")) >= float(fx[0]) - 16:
				break
		Input.action_release(&"move_right")
		await key(KEY_SPACE)
	await wait(1.6)
	check_dream(talk.get("active"), "a friend shows you the game")
	await shot(pre + "08-home-handheld")
	for i in 12:
		if not talk.get("active"):
			break
		if port:
			await tap(Vector2(130, 200))
		else:
			await key(KEY_SPACE)
		await wait(0.05)
	home.call("talk_to", 1)
	await wait(1.4)
	await shot(pre + "09-home-contract-card")
	await _btn_tap(talk.get("_skip"))
	await wait(0.3)
	check_dream(home.get("talked") == [true, true], "both friends talked")
	await shot(pre + "10-home-door")
	home.set("hero_x", home.call("door_x") - 2.0)
	await wait(0.8)
	for i in 6:
		if not talk.get("active"):
			break
		talk.call("advance")
		talk.call("advance")
	await wait(1.2)
	var ln: Node = current_scene
	check_dream(String(g.get("current_scene")) == "res://scenes/story/login_night.tscn", "the lit door leads to the login night")
	await wait(1.5)
	await shot(pre + "11-login")
	for i in 6:
		if ln.get("phase") == "wait":
			break
		ln.call("advance")
		await wait(0.05)
	await wait(0.3)
	await shot(pre + "12-login-button")
	if port:
		await _btn_tap(ln.get("_btn"))
	else:
		await key(KEY_ENTER)
	await wait(1.6)
	check_dream(ln.get("phase") == "play", "LOG IN plays the game")
	await shot(pre + "13-playing")
	for i in 8:
		if ln.get("phase") == "night":
			break
		ln.call("advance")
		await wait(0.05)
	await wait(2.5)
	await shot(pre + "14-night")
	for i in 3:
		ln.call("advance")
		ln.call("advance")
	await wait(2.0)
	await shot(pre + "15-star")
	for i in 30:
		await wait(0.2)
		if String(g.get("current_scene")) == String(g.DREAM_SCENE):
			break
	await wait(1.4)
	var keep: Node = current_scene
	check_dream(keep.get("crossing") == true, "the night lands in the Pale Keep crossing")
	await shot(pre + "16-keep")
	keep.call("advance")
	keep.call("advance")
	await wait(0.8)
	await shot(pre + "17-keep-lyra")
	if port:
		await _btn_tap(keep.get("_skip"))
	else:
		await key(KEY_ESCAPE)
	await wait(2.0)
	check_dream(String(g.get("current_scene")) == String(g.WORLD_SCENE), "the crossing wakes you in Suiren")
	check_dream((g.get("flags") as PackedStringArray).has("act1_crossed"), "the crossing sets act1_crossed")
	await wait(0.8)
	await shot(pre + "18-docks-wake")
	if port:
		await _story_window(false)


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


## Menu-panel point (UI units) to window pixels (v0.6 nav: the panel origin comes from the menu, not a constant).
func panel_px(p: Vector2) -> Vector2:
	var m: Node = current_scene.get("menus") if current_scene else null
	var o: Vector2 = (m.get("_panel") as Control).position if m else Vector2(36, 18)
	return ui_px(o + p)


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
	var menus: Node = current_scene.get("menus")
	menus.call("goto", "hero/road")  # v0.6 nav: the old Hero card
	await wait(0.3)
	await shot("v0.4a-hero-card")
	menus.call("goto", "scroll/skills")  # v0.6 nav: was D x3
	await wait(0.3)
	await shot("v0.4a-skills-board")
	# drag the newly learned card (board index 3) onto E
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
	current_scene.get("menus").call("goto", "hero/road")  # v0.6 nav: was A x3 back to Hero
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
		# v0.6 nav, single taps: one tap on the card's Evolve chip evolves it (Lotus Cut has 18 uses, ready)
		var spg: Node = m.call("current_page")
		var ev: Rect2 = spg.call("evolve_rect", 0)
		await tap(pnl.position + spg.position + ev.get_center())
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


# v06-story: the world beats
func _fresh_docks(g: Node, flags: Array) -> void:
	g.call("create_character", "boy", "hunfolk", "swordsman")
	if not flags.has("act1_froggle"):
		g.call("story_start_without_fox")  # v0.6.1: the story path wakes with no Popple; Suzu brings the fox
	var f: PackedStringArray = g.get("flags")
	for x in flags:
		f.append(x)
	g.set("flags", f)
	g.set("dream_pending", "")
	g.set("has_world_pos", false)
	await goto(g.WORLD_SCENE)
	await wait(0.8)


func _close_talk(st: Node, port: bool) -> void:
	for i in 20:
		if st.call("mode") == "":
			break
		if port:
			await tap(Vector2(100, 240))
		else:
			await key(KEY_SPACE)
		await wait(0.05)
	await wait(0.3)


## Title > SKIP TUTORIAL > choose yourself > the docks with Froggle contracted.
func _skip_tutorial(g: Node) -> void:
	await _story_window(false)
	g.call("reset_run")
	await goto(g.TITLE_SCENE)
	await wait(0.3)
	var items: Array = current_scene.get("_items")
	for i in items.size():
		if items[i]["id"] == "new_skip":
			current_scene.set("_sel", i)
	await key(KEY_ENTER)
	await wait(1.0)
	var intro: Node = current_scene
	check_dream(intro.get("quick") == true, "SKIP TUTORIAL goes straight to choose yourself")
	await shot("skip-01-pick")
	await key(KEY_SPACE)
	await wait(0.4)
	await key(KEY_ENTER)
	await wait(0.4)
	for i in 3:
		await key(KEY_SPACE)
		await wait(0.3)
	await wait(1.5)
	check_dream(String(g.get("current_scene")) == String(g.WORLD_SCENE), "skip tutorial lands on the Suiren docks")
	var fl: PackedStringArray = g.get("flags")
	var has_fr := false
	for p in g.get("party").members:
		has_fr = has_fr or String(p.species.id) == "froggle"
	check_dream(fl.has("act1_froggle") and has_fr, "Froggle is contracted and in the party")
	check_dream(fl.has("act1_hollows_met") and StoryAct1.road_open(fl) and StoryAct1.goal_line(fl) == "", "skip tutorial: act1_hollows_met is set, the road north is open")
	await wait(1.2)
	var st: Node = current_scene.get("story")
	check_dream(st != null and st.call("mode") == "beat", "skip tutorial: the road-open card shows once on the docks")
	await shot("skip-02-docks")
	await key(KEY_SPACE)
	await wait(0.6)
	check_dream(st.call("mode") == "" and (g.get("flags") as PackedStringArray).has("act1_scene2_open"), "one key closes the card")
	await shot("skip-03-docks-free")


## The Froggle Light Contract tutorial, step by step (keys, or single taps with the touch UI).
func _froggle(g: Node, touch: bool) -> void:
	var pre := "froggle-" + ("touch-" if touch else "")
	await _story_window(touch)
	await _fresh_docks(g, ["act1_crossed"])
	var st: Node = current_scene.get("story")
	check_dream(st.call("mode") == "talk", "waking on the docks plays the wake lines")
	await shot(pre + "01-wake")
	if touch:  # compiler review: the world talk has a one-tap SKIP too
		var sb: Control = st.get("_skip")
		check_dream(sb.visible, "the wake talk shows SKIP")
		await tap(sb.global_position + sb.size / 2.0)
		await wait(0.4)
		check_dream(st.call("mode") == "", "ONE tap on SKIP ends the wake talk")
		check_dream((g.get("flags") as PackedStringArray).has("act1_woke"), "the skipped talk still sets act1_woke")
	else:
		await _close_talk(st, touch)
	var tut: Node = st.get("tutorial")
	check_dream(tut != null, "the Froggle tutorial starts")
	for at in [Vector2(200, 384), Vector2(1008, 400), Vector2(800, 330), Vector2(480, 830), Vector2(1760, 400)]:
		print("terrain ", at, " ", current_scene.call("terrain_at", at))
	await shot(pre + "02-approach")
	var fr: Node2D = tut.get("froggle")
	var hn := hero_node()
	hn.global_position = fr.global_position + Vector2(-24, 0)
	await wait(0.5)
	check_dream(tut.call("current_step") == "weaken", "near the Froggle: weaken step")
	await shot(pre + "03-weaken")
	for i in 12:
		if fr.get("downed"):
			break
		hn.global_position = fr.global_position + Vector2(-16, 0)
		if touch:
			await tap(touch_layer().call("button_pos", "attack"))
		else:
			await press(&"attack")
		await wait(0.45)
	if not fr.get("downed"):
		fr.call("_go_down")
	await wait(0.3)
	check_dream(tut.call("current_step") == "offer", "downed: offer step")
	await shot(pre + "04-offer")
	hn.global_position = fr.global_position + Vector2(-14, 0)
	var cp: Node = current_scene.get("contract")
	cp.set("force_chance", 1.0)  # the shot wants the happy path; the tutorial itself refunds a failed offer
	await wait(0.2)
	if touch:
		await tap(touch_layer().call("button_pos", "interact"))
	else:
		await press(&"interact")
	await wait(0.3)
	check_dream(tut.call("current_step") in ["confirm", "done"], "one offer: the contract circle (confirm step)")
	await shot(pre + "05-confirm")
	for i in 60:
		await wait(0.2)
		if st.call("mode") == "talk":
			break
	check_dream((g.get("flags") as PackedStringArray).has("act1_froggle"), "the contract sets act1_froggle")
	await shot(pre + "06-done-lines")
	# v0.6.1: walk the talk to Suzu handing over the Fox Kit, and shoot that line
	for i in 30:
		var ls: Array = st.get("_lines")
		var li: int = st.get("_line")
		if li < ls.size() and String(ls[li][1]).contains("waiting for you"):
			break
		st.call("advance")
		await wait(0.05)
	st.call("advance")  # show the whole line
	await wait(0.2)
	check_dream(String((st.get("_lines") as Array)[int(st.get("_line"))][0]) == "SUZU", "v0.6.1: Suzu hands over the Fox Kit on the docks")
	await shot(pre + "06b-suzu-fox-gift")
	await _close_talk(st, touch)
	var has_fox := false
	for p in g.get("party").members:
		has_fox = has_fox or String(p.species.id) == "foxkit"
	check_dream(has_fox and (g.get("flags") as PackedStringArray).has("act1_fox_gift"), "v0.6.1: Suzu's Fox Kit joins after the Froggle contract")
	await wait(0.4)
	await shot(pre + "07-goal-keeper")
	if touch:
		await _story_window(false)


## The first Hollows run-in: walk up, the before lines, three grey Hollows, Ren's boat, the road-open card.
func _hollows(g: Node) -> void:
	await _story_window(false)
	await _fresh_docks(g, ["act1_tutorial_skipped", "act1_crossed", "act1_woke", "act1_froggle", "act1_talked", "act1_mounted", "hint_mounts"])  # hint_mounts: no tip card over the shots
	var st: Node = current_scene.get("story")
	var sp: Node = st.get("spots")
	var hn := hero_node()
	hn.global_position = Vector2(1008, 300)
	await wait(0.6)
	await shot("hollows-01-lantern-mark")
	hn.global_position = Vector2(1008, 336)
	await wait(0.5)
	check_dream(st.call("mode") == "talk", "walking into a lantern mark shows its line")
	await shot("hollows-02-spot-line")
	await _close_talk(st, false)
	sp.call("visit", "house")
	await _close_talk(st, false)
	await shot("hollows-03-goal-2of3")
	sp.call("visit", "dojo")
	await _close_talk(st, false)
	check_dream((g.get("flags") as PackedStringArray).has("act1_explored"), "three marks set act1_explored")
	await wait(1.0)
	var ho: Node2D = st.get("hollows")
	check_dream(ho != null, "the Hollows appear at the edge of town")
	hn.global_position = ho.global_position + Vector2(-150, 30)
	await wait(0.5)
	await shot("hollows-04-binders")
	hn.global_position = ho.global_position + Vector2(-90, 30)
	await wait(0.6)
	check_dream(st.call("mode") == "talk", "walking up plays the before lines")
	await shot("hollows-05-before")
	await key(KEY_ESCAPE)  # compiler review: Esc skips the whole talk, the fight still starts
	await wait(0.6)
	check_dream(st.call("mode") == "" and ho.get("phase") == "fight", "Esc skips the before lines and the fight starts")
	await shot("hollows-06-fight")
	ho.call("win_now")
	await wait(1.2)
	await shot("hollows-07-boat")
	for i in 4:
		await key(KEY_SPACE)
		await wait(0.1)
	await wait(1.0)
	await shot("hollows-08-ren")
	await _close_talk(st, false)
	await wait(1.4)
	check_dream((g.get("flags") as PackedStringArray).has("act1_hollows_met"), "the run-in sets act1_hollows_met")
	check_dream(st.call("mode") == "beat", "the road-open card shows")
	await shot("hollows-09-road-open")
	await wait(0.6)
	await key(KEY_SPACE)
	await wait(0.5)
	check_dream(st.call("mode") == "" and (g.get("flags") as PackedStringArray).has("act1_scene2_open"), "one key closes the card")
	await shot("hollows-10-after")
	# compiler review: town 10 after dojo 4: the arrival beat, then the Lantern Hall (Ren's story, the skyship ticket)
	var f10: PackedStringArray = g.get("flags")
	f10.append("act1_ren_lantern_barge")
	g.set("flags", f10)
	var d10: Node = (load("res://scripts/world/story_director.gd") as GDScript).call(&"attach", current_scene, hn, "town_10", hn.global_position)  # loaded late: needs the autoloads
	await wait(0.5)
	check_dream(d10.call("mode") == "talk" and (g.get("flags") as PackedStringArray).has("act1_arrive_town_10"), "StoryDirector.attach plays the town_10 arrival beat")
	await shot("hollows-11-town10-arrival")
	await _close_talk(d10, false)
	await wait(1.0)
	check_dream(d10.call("mode") == "talk" and (g.get("flags") as PackedStringArray).has("act1_ren_lantern_hall"), "after the barge the Lantern Hall beat plays in town_10")
	await shot("hollows-12-lantern-hall")
	await key(KEY_ESCAPE)
	await wait(0.5)
	check_dream(d10.call("mode") == "", "Esc skips the Lantern Hall talk")
	check_dream(DreamKeep.next_visit("save", PackedStringArray(["crossing", "first_rest", "first_contract", "hollows_met", "tide_cleared", "mist_cleared", "dora_line"]),
		PackedStringArray(["tide", "mist_temple", "kiln_court", "lantern_river"]), g.get("flags")) == "act_close", "then act_close is the next Keep visit")
	d10.queue_free()


## v06-story: walk the story from Suiren to town_10 in regions.json order (scenario story_walk), flags as after the
## Hollows run-in. Every move is a real exit: the hero is put inside the forward exit rect of AreaRuntime, which calls
## Game.travel like a road transition. Dojo fights are not driven: TownBeats.play_dojo is called on the world
## ("pre", then the badge is added the way TacticsBattle adds it, then "post"), the tree paused like the battle scene.
func _story_walk(g: Node) -> void:
	await _story_window(false)
	g.reset_run()
	g.call("create_character", "boy", "hunfolk", "swordsman")
	var fl: PackedStringArray = StoryAct1.skip_tutorial_flags()
	fl.append_array(PackedStringArray([StoryAct1.SCENE2_FLAG, "hint_mounts", "hint_launch"]))
	g.set("flags", fl)
	g.set("dream_seen", PackedStringArray(["crossing", "first_rest", "first_contract", "hollows_met"]))
	g.set("dream_pending", "")
	var db: WorldDB = WorldDB.shared()
	var order: Array = StoryAct1.town_order()
	var seq: Array = []  # suiren, road_1_2, town_2, road_2_3, kirimori, ...
	for i in order.size():
		seq.append(String(order[i]))
		if i + 1 < order.size():
			seq.append("road_%d_%d" % [i + 1, i + 2])
	check_dream(seq.all(func(a: String) -> bool: return a == "suiren" or db.has_area(a)), "walk: every area of the walk exists (%d)" % seq.size())
	g.travel("suiren", "")
	await wait(1.4)
	await _env_story_clear()
	var arrivals := 0
	var walk_shots := 0
	for i in seq.size():
		var aid: String = seq[i]
		check_dream(String(g.get("area")) == aid, "walk: in %s (game says %s)" % [aid, g.get("area")])
		var st: Node = current_scene.get("story")
		var is_town := order.has(aid)
		if is_town and aid != "suiren":
			# the arrival beat: plays on load, sets its flag
			var ok_talk := String(st.call("mode")) == "talk"
			check_dream(ok_talk and (g.get("flags") as PackedStringArray).has(StoryScript.arrival_flag(aid)), "walk: %s arrival beat plays and sets %s" % [aid, StoryScript.arrival_flag(aid)])
			if ok_talk:
				arrivals += 1
			await wait(0.9)
			await shot("walk-%02d-%s-arrival" % [order.find(aid) + 1, aid])
			await _env_story_clear()
		var want := StoryAct1.area_goal_line(aid, g.get("flags"), 0, g.get("dojos_beaten"), g.get("dream_seen"))
		var got := String(st.call("goal_text"))
		check_dream(got == want and not got.contains("Lantern Keeper"), "walk: %s goal line: %s" % [aid, got])
		if is_town:
			_hide_wilds()
			await wait(0.4)
			await shot("walk-%02d-%s-goal" % [order.find(aid) + 1, aid])
			walk_shots += 1
		# the town's dojo: pre lines, the badge (as a win adds it), post lines
		var dj := StoryAct1.town_dojo(aid)
		if not dj.is_empty():
			var did := String(dj["id"])
			var nxt_exit := _walk_exit(db, aid, seq[i + 1] if i + 1 < seq.size() else "")
			if nxt_exit != "" and not (db.travel_target(aid, nxt_exit).get("requires", {}) as Dictionary).get("dojos", []).is_empty():
				await _walk_through(aid, nxt_exit)
				check_dream(String(g.get("area")) == aid, "walk: %s exit %s is closed before the %s" % [aid, nxt_exit, dj.get("name", did)])
				await _env_story_clear()
				await shot("walk-%02d-%s-gate-closed" % [order.find(aid) + 1, aid])
			check_dream(got == "GOAL  Find the dojo in " + StoryScript.town_name(aid), "walk: %s says find the dojo" % aid)
			paused = true  # the fight runs in the battle scene: the town's director stays still
			var pre := await _walk_dojo(g, did, "pre")
			check_dream(pre == JSON.stringify(StoryScript.dojo_lines(did, "pre", String(g.call("hero_name")))) and (g.get("flags") as PackedStringArray).has(StoryScript.dojo_flag(did, "pre")), "walk: %s pre lines play (%s)" % [did, StoryScript.dojo(did).get("master", "?")])
			check_dream(await _walk_dojo(g, did, "pre") == "", "walk: %s pre lines play once" % did)
			check_dream(StoryAct1.area_goal_line(aid, g.get("flags"), 0, g.get("dojos_beaten")) == "GOAL  Beat the " + String(dj.get("name", "")), "walk: %s goal turns to Beat the %s" % [aid, dj.get("name", "")])
			var beaten: PackedStringArray = g.get("dojos_beaten")
			beaten.append(did)  # TacticsBattle on the last floor: Game.dojos_beaten.append(badge), then request_dream("dojo")
			g.set("dojos_beaten", beaten)
			var post := await _walk_dojo(g, did, "post")
			var want_post := StoryScript.dojo_lines(did, "post", String(g.call("hero_name")))
			if did == "lantern_river":
				check_dream((JSON.parse_string(post) as Array).size() == want_post.size() + StoryScript.ren_lines("lantern_barge", "x").size() and (g.get("flags") as PackedStringArray).has(StoryScript.ren_flag("lantern_barge")), "walk: dojo 4 post lines end with Ren on the barge (act1_ren_lantern_barge)")
			check_dream(post.begins_with(JSON.stringify(want_post).trim_suffix("]")) and (g.get("flags") as PackedStringArray).has(StoryScript.dojo_flag(did, "post")), "walk: %s post lines play after the win" % did)
			g.call("request_dream", "dojo")
			var visit := String(g.get("dream_pending"))
			print("walk: %s clear queues the Keep visit '%s'" % [did, visit])
			if visit != "":
				var seen: PackedStringArray = g.get("dream_seen")
				seen.append(visit)  # the Keep is its own scenario (dream): mark it seen, as finish_dream does
				g.set("dream_seen", seen)
				g.set("dream_pending", "")
			# back from the dojo: the town reloads (Game.goto_scene unpauses after the fade)
			g.travel(aid, "")
			await wait(1.4)
			st = current_scene.get("story")
			if did == "lantern_river":
				await wait(0.6)
				check_dream(String(st.call("mode")) == "talk" and (g.get("flags") as PackedStringArray).has(StoryScript.ren_flag(StoryAct1.TICKET_BEAT)), "walk: back in town_10 the Lantern Hall beat plays (act1_ren_lantern_hall)")
				await shot("walk-10-town_10-lantern-hall")
				await _env_story_clear()
				await wait(0.4)
				check_dream(String(g.get("dream_pending")) == "" and (g.get("flags") as PackedStringArray).has("act1_ren_lantern_hall"), "walk: the skyship ticket is handed over (toast: Skyship ticket received)")
			else:
				check_dream(String(st.call("mode")) == "", "walk: no beat replays in %s after the dojo" % aid)
			var after := String(st.call("goal_text"))
			check_dream(not after.contains("dojo in") and not after.contains("Beat the"), "walk: %s goal after the win: %s" % [aid, after])
			await shot("walk-%02d-%s-after-dojo" % [order.find(aid) + 1, aid])
		if i + 1 >= seq.size():
			break
		var ex := _walk_exit(db, aid, seq[i + 1])
		check_dream(ex != "", "walk: %s has an exit to %s" % [aid, seq[i + 1]])
		await _walk_through(aid, ex)
		await wait(1.2)
		# the arrival beat plays once: step back and in again for the first town on the way
		if seq[i + 1] == "town_2":
			await _env_story_clear()
			var back := _walk_exit(db, "town_2", aid)
			await _walk_through("town_2", back)
			await wait(1.2)
			await _walk_through(aid, ex)
			await wait(1.2)
			check_dream(String(current_scene.get("story").call("mode")) == "", "walk: Ashibe's arrival beat does not play twice")
			var fl2: PackedStringArray = g.get("flags")
			fl2.remove_at(fl2.find(StoryScript.arrival_flag("town_2")))
			g.set("flags", fl2)
			g.travel("town_2", back)  # the walk shots want the arrival talk: play it as a first visit
			await wait(1.2)
	check_dream(arrivals == 9, "walk: 9 arrival beats played (%d)" % arrivals)
	# the act_close Keep visit is next at the next rest
	var fin: PackedStringArray = g.get("flags")
	check_dream(DreamKeep.next_visit("save", g.get("dream_seen"), g.get("dojos_beaten"), fin) == "act_close", "walk: act_close is the next Keep visit")
	g.call("request_dream", "save")
	check_dream(String(g.get("dream_pending")) == "act_close", "walk: a save in town_10 queues act_close")
	g.set("dream_pending", "")
	print("walk: %d town shots" % walk_shots)
	# portrait: three arrivals, single-tap UI
	await _story_window(true)
	for tid in ["kirimori", "hanyao", "town_10"]:
		var f3: PackedStringArray = g.get("flags")
		f3.remove_at(f3.find(StoryScript.arrival_flag(tid)))
		g.set("flags", f3)
		g.travel(tid, "")
		await wait(2.0)
		check_dream(String(current_scene.get("story").call("mode")) == "talk", "walk portrait: %s arrival" % tid)
		await shot("walk-portrait-%s-arrival" % tid)
		await _env_story_clear()
		await wait(0.4)
		await shot("walk-portrait-%s-goal" % tid)
	await _story_window(false)


## The exit of `aid` whose link leads to `to_area` ("" when none).
func _walk_exit(db: WorldDB, aid: String, to_area: String) -> String:
	if to_area == "":
		return ""
	for e in db.area(aid).get("exits", []):
		if String(db.travel_target(aid, String(e.get("id", ""))).get("area", "")) == to_area:
			return String(e["id"])
	return ""


## Put the hero inside an exit rect of the current area (AreaRuntime then travels, or pushes back if closed).
func _walk_through(aid: String, exit_id: String) -> void:
	var rt: Node = current_scene.get("area_rt")
	for e in rt.get("exits"):
		if String(e["id"]) == exit_id:
			hero_node().global_position = (e["rect"] as Rect2).get_center()
			break
	await wait(0.6)
	print("walk: through %s:%s" % [aid, exit_id])


## TownBeats.play_dojo on the world; returns the lines shown as JSON ("" when none: it called back at once).
func _walk_dojo(_g: Node, did: String, which: String) -> String:
	var st := {"done": false}
	TownBeats.play_dojo(current_scene, did, which, func() -> void: st["done"] = true)
	if st["done"]:
		return ""
	var lines := ""
	for c in current_scene.get_children():
		if not c.is_queued_for_deletion() and c.get_script() != null and (c.get_script() as Script).resource_path.ends_with("story_talk.gd"):  # no StoryTalk type here: it needs the autoloads
			lines = JSON.stringify(c.get("_lines"))
			await wait(0.8)
			if which == "post" and did == "lantern_river":  # on to Ren's first line on the barge
				var n0 := StoryScript.dojo_lines(did, "post", "x").size()
				for k in 40:
					if int(c.get("_line")) >= n0:
						break
					c.call("advance")
					await process_frame
				await wait(1.2)
				await shot("walk-10-town_10-barge")
			if is_instance_valid(c):
				c.call("skip")
	for k in 20:
		if st["done"]:
			break
		await wait(0.1)
	return lines


## A v0.5 save loads with a sane goal line (no Froggle lesson).
func _old_save(g: Node) -> void:
	await _story_window(false)
	g.call("from_dict", {"version": 6, "hero": "girl", "party": [{"uid": 920, "species": "foxkit", "level": 6}, {"uid": 921, "species": "froggle", "level": 6}],
		"flags": ["act1_crossed", "act1_woke", "act1_talked"], "dream_seen": ["crossing", "first_rest"]})
	await goto(g.WORLD_SCENE)
	await wait(1.0)
	var st: Node = current_scene.get("story")
	check_dream(st.get("tutorial") == null and StoryAct1.current(g.get("flags")) == "mount", "old save: no tutorial, goal is the mount")
	await shot("old-save-docks")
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
			m.set("sel", li)  # v0.6 nav: Froggle in focus, so its line is the strip in the detail pane
			await wait(0.1)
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
	await _dojo_story(b, pre + "story-pre", mobile, mobile)  # v0.6 story: desktop reads every line, touch taps SKIP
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
		if b.get("_story_on"):
			await _dojo_story(b, pre + "story-post", mobile, not mobile)  # desktop Esc skips, touch taps each line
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
##   ... --script res://tests/shots/shots.gd -- OUTDIR dojo_auto [dojo_id] [level_plus] [master | f<n>] [base]
## "master" / "f<n>": start at that floor with a fresh team (f<n> plays that one floor once). "base": keep the
## team in its first forms. "new": a new run's team (the starters and one local contract, 2 tea). Balance runs: add `--headless --fixed-fps 30` before --path (seconds per dojo, no shots).
##   ... --resolution 540x960 ... -- OUTDIR mobile_dojo_auto [dojo_id] [level_plus]   (touch, portrait)
func _dojo_auto(g: Node, mobile: bool, only: String, level_plus: int, from: String = "", team_kind: String = "") -> void:
	var base_forms := team_kind == "base" or team_kind == "new"
	var master_only := from == "master"
	var one_floor := int(from.trim_prefix("f")) if from.begins_with("f") else 0  # "f2": only floor 2, fresh, once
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
		for sid in ([&"ripplet"] if team_kind == "new" else [&"ripplet", &"mudlet", &"kindlit"]):
			if g.db.has(sid):
				g.party.add(Popple.create(g.db.get_species(sid), maxi(1, lv - 1)))
		# a team at this level has its first evolutions (data/evolutions.json: stage 2 at Lv 6-13, stage 3 at 18-22):
		# each Popple is at stage 2 once it is two levels past that stage's level, as a player's would be
		for p: Popple in g.party.members:
			var nxt = p.species.next_stage()
			if not base_forms and nxt != null and g.db.has(nxt.species_id) and EvoRules.stage_index(String(p.species.id)) == 0 and p.level >= int(nxt.min_level) + 2:
				if p.meet_next_stage(g.db) and p.evolve(g.db):
					p.level = maxi(1, lv - 1) if p.level < lv else lv
		print("DOJO_AUTO %s team: Lv %d hero, %s" % [id, lv, ", ".join(g.party.members.map(func(p: Popple) -> String: return "%s Lv %d" % [p.species.id, p.level]))])
		g.flags = PackedStringArray()
		g.dojos_beaten = PackedStringArray()
		g.essence = 80.0
		g.bag.items["tea"] = 2 if team_kind == "new" else 3
		if master_only or one_floor > 0:  # a fifth argument "master" / "f<n>": the floors before it count as cleared
			for fi in ((data.get("stages", []) as Array).size() - 1 if master_only else one_floor - 1):
				g.flags.append("dojo_%s_f%d" % [id, fi + 1])
		var visits := 0
		var floors_won := 0
		var floors_lost := 0
		var shot_master := false
		while not g.dojos_beaten.has(id) and visits < (1 if one_floor > 0 else 6) and not bool(data.get("kind", "dojo") == "encounter" and visits > 0):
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
				if run.is_boss():
					await _dojo_story(b, "%s%s-story-pre" % [pre, id], mobile, not mobile)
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
					if b.get("_story_on"):
						Engine.time_scale = 1.0
						await _dojo_story(b, "%s%s-story-post" % [pre, id], mobile, mobile)
						Engine.time_scale = 4.0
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
				if one_floor > 0:
					g.dojo_run = null
					break
				while is_instance_valid(b) and current_scene == b:
					await wait(0.2)  # auto mode leaves the card by itself (next floor, or outside)
				await wait(1.2)
			Engine.time_scale = 1.0
			await wait(1.0)
		print("DOJO_AUTO %s RESULT: badge=%s visits=%d floors_won=%d floors_lost=%d team_lv=%d flags=%s" % [id, g.dojos_beaten.has(id), visits, floors_won, floors_lost, lv, g.flags])
	Engine.time_scale = 1.0


## v0.6 story: a TownBeats dojo beat on the master floor. Waits for the talk box, takes one shot, then either the
## one-tap SKIP (the SKIP button on touch, Esc on desktop) or one tap / Space per line to the end.
func _dojo_story(b: Node, tag: String, mobile: bool, use_skip: bool) -> void:
	for i in 30:
		if not is_instance_valid(b) or b.get("_story_on") or b.get("mode") == 1:
			break
		await wait(0.1)
	if not is_instance_valid(b) or not b.get("_story_on"):
		return
	await wait(0.7)
	await shot(tag)
	if use_skip:
		var sb := _find_button(b, "SKIP >")
		if mobile and sb:
			await tap(sb.get_global_rect().get_center())
		else:
			await key(KEY_ESCAPE)
	var taps := 0
	while is_instance_valid(b) and b.get("_story_on") and taps < 30:
		taps += 1
		if mobile:
			await tap(Vector2(layout().size().x * 0.5, layout().size().y * 0.4))
		else:
			await key(KEY_SPACE)
		await wait(0.3)
	print("DOJO_STORY %s: %s (%s, %d line taps)" % [tag, "done" if is_instance_valid(b) and not b.get("_story_on") else "STUCK", "skip" if use_skip else "read", taps])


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
	g.flags.append(StoryAct1.FROGGLE_FLAG)  # pass 2: no Froggle tutorial card over the tour
	# pass 2: each town plays its TownBeats arrival once; keep the first town's beat (shot), mark the rest seen
	var beat_town := ""
	for id in db.town_ids():
		if id != "suiren" and not TownBeats.pending_arrival(id, g.flags, "Zeke").is_empty():
			if beat_town == "":
				beat_town = id
			else:
				g.flags.append(StoryScript.arrival_flag(id))
	# 1. every area at its spawn
	for id in db.area_ids():
		g.travel(id, "")
		await wait(1.0)
		if id == beat_town:
			await wait(0.6)
			await shot(pre + "story-arrival-%s" % id)
			print("env story arrival %s mode=%s" % [id, current_scene.get("story").call("mode")])
		await _env_story_clear()
		_hide_wilds()
		await wait(0.3)
		await shot(pre + "area-%s" % id)
		print("env area %s scene %s zoom %s lights %s of max %d mood %s" % [id, current_scene.scene_file_path.get_file(), current_scene.get("_cam").zoom.x, current_scene.get("area_rt").call("active_lights"), lighting_node().call("max_lights"), lighting_node().call("mood")])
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
		await _walk(out, 2.4, touch)
		await wait(0.6)
		await shot(pre + "suiren-gate-locked")
		print("env locked: still in ", g.area, " story says=", current_scene.get("story").call("mode"))
		await _env_story_clear()
		g.flags.append("act1_hollows_met")
		g.flags.append("act1_scene2_open")  # the road-open beat is the story farm's shot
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
	if not touch:  # pass 2: the area's lights with Lighting off (legacy circles) still light and stay in budget
		lighting_node().call("set_enabled", false)
		await wait(0.4)
		await shot(pre + "lights-legacy")
		print("env legacy lights %d of max %d" % [rt.call("active_lights"), lighting_node().call("max_lights")])
		lighting_node().call("set_enabled", true)
		await wait(0.3)
	# harvest node: locked, then open (the site's crew picker)
	var hn: Dictionary = ta["harvest_nodes"][0]
	hero_node().global_position = AreaLayout.to_px(hn["at"]) + Vector2(0, 14)
	await wait(0.4)
	await shot(pre + "harvest-node-prompt")
	await _act(touch)
	await wait(0.3)
	await shot(pre + "harvest-node-locked")
	current_scene.get("menus").call("close")  # v0.6 nav: the locked node shows the Harvest page; back to the field
	await wait(0.4)
	g.harvest_force_unlock(true)
	await wait(0.2)
	await _act(touch)
	await wait(0.5)
	await shot(pre + "harvest-node-open")
	var hs_env: Node = current_scene.get("menus").get("_harvest")  # v0.6 nav: harvest nodes open the menu shell's HarvestScreen
	print("env harvest open=", hs_env.call("is_open"), " view=", hs_env.get("view"), " site=", hs_env.get("site_id"))
	hs_env.call("close")
	await wait(0.4)
	# a sealed dojo door
	for d in ta.get("doors", []):
		if String(d.get("dojo", "")) != "":
			hero_node().global_position = AreaLayout.to_px(d["at"]) + Vector2(0, 14)
			await wait(0.4)
			await _act(touch)
			await wait(0.3)
			if hero_node() == null:  # integrator: the dojo is built now, the door opens the dojo entrance
				await shot(pre + "dojo-door-open")
				g.dojo_run = null
				g.goto_area(town)
				await wait(1.2)
				rt = current_scene.get("area_rt")
			else:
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
	# every town seen: all names on the map (checks edge labels such as Ishikiri in portrait), then close
	var seen_before := PackedStringArray(g.areas_seen)
	for aid in db.area_ids():
		if not g.areas_seen.has(aid):
			g.areas_seen.append(aid)
	var map2: Node = current_scene.get("area_rt").get("map") if current_scene.get("area_rt") else null
	if map2:
		map2.call("open", "fly", g.area)
		await wait(0.5)
		await shot(pre + "travel-map-all-seen")
		map2.call("close")
		await wait(0.2)
	g.areas_seen = seen_before
	if touch:
		var L2 := layout()
		L2.force_touch = false
		L2.set_touch(false)
		await set_window(Vector2i(960, 540))
	print("env done")


## Compiler look pass: every area (or ENV_AREAS=id,id) at its spawn, beside its first colossal landmark, in its first
## arena and on its first vista (pulled back). ENV_ZOOM=0.5 overrides the field zoom to compare camera widths
## (it sets CombatCam.override_zoom); the arena shot is the widest arena at CombatCam's combat zoom.
func _env_tour(g: Node) -> void:
	var db: WorldDB = WorldDB.shared()
	# pass 2: project.godot stretches canvas items x2, so a 960x540 window sees 480 x 270 world units at zoom 1;
	# ENV_WINDOW=1920x1080 shoots what a desktop window sees (960 x 540: 50 x 28 cells at the combat zoom 0.6)
	var win := OS.get_environment("ENV_WINDOW").split("x")
	await set_window(Vector2i(int(win[0]), int(win[1])) if win.size() == 2 else Vector2i(960, 540))
	g.reset_run()
	g.choose_hero("boy")
	g.flags.append("hint_mounts")
	g.flags.append("hint_launch")
	g.flags.append(StoryAct1.FROGGLE_FLAG)  # pass 2: no tutorial and no arrival beats over the look tour
	for tid in db.town_ids():
		g.flags.append(StoryScript.arrival_flag(tid))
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
			var cc: Node = rt.get("ccam")
			if cc:
				cc.set("override_zoom", float(zoom))  # pass 2: CombatCam owns the zoom
				var cp: Dictionary = cc.get("params")
				cp["min_zoom"] = minf(float(cp.get("min_zoom", 0.4)), float(zoom))  # a comparison zoom may go under the game's floor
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
		# pass 2: the widest arena, at CombatCam's combat zoom (what a fight there sees), then back to the field zoom
		var wide: Dictionary = {}
		for ar in a.get("arenas", []):
			if wide.is_empty() or float(ar["rect"][2]) * float(ar["rect"][3]) > float(wide["rect"][2]) * float(wide["rect"][3]):
				wide = ar
		if not wide.is_empty():
			hero_node().global_position = AreaLayout.rect_px(wide["rect"]).get_center()
			var cc2: Node = rt.get("ccam")
			if cc2 and zoom == "":
				cc2.set("override_zoom", CombatFeel.num(cc2.get("params"), "combat_zoom", 0.6))
			await wait(0.9)
			if cc2:
				var vs: Vector2 = cc2.call("view_size") / float(cc2.call("current_zoom"))
				print("arena %s %s %dx%d cells, view %.1f x %.1f cells (view_size %s, zoom %.2f)" % [id, wide.get("id", ""), int(wide["rect"][2]), int(wide["rect"][3]), vs.x / 32.0, vs.y / 32.0, cc2.call("view_size"), float(cc2.call("current_zoom"))])
			await shot("tour-%s-3-arena" % id)
			if cc2 and zoom == "":
				cc2.set("override_zoom", 0.0)
		for v in a.get("vistas", []):
			hero_node().global_position = AreaLayout.rect_px(v["rect"]).get_center()
			await wait(1.8)
			await shot("tour-%s-4-vista" % id)
			break
	print("env tour done")


## pass 2: close any story talk or beat (arrival lines, the road-closed hint) so the tour can walk on.
func _env_story_clear() -> void:
	for i in 40:
		var st: Node = current_scene.get("story") if current_scene else null
		if st == null or String(st.call("mode")) == "":
			break
		if String(st.call("mode")) == "talk":
			st.call("skip_talk")
		else:
			st.call("advance")
		await wait(0.2)
	paused = false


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
# ---------- v0.6 lighting (docs/lighting/PLAN.md) ----------
## "lighting" (960x540): before/after pairs, "before" = Lighting.set_enabled(false) (the legacy look):
##   light-field-dusk, light-field-night, light-battle, light-spell (mid hit, flash visible), and the Light Lab in
##   four moods. "lighting_touch" (540x960): the lab by single taps, portrait then landscape, tier LOW.

func lighting_node() -> Node:
	return root.get_node("/root/Lighting")


func _light_pair(name: String) -> void:
	var lt := lighting_node()
	lt.call("set_enabled", true)
	await wait(0.25)
	await shot(name + "-after")
	lt.call("set_enabled", false)
	await wait(0.25)
	await shot(name + "-before")
	lt.call("set_enabled", true)


func _lighting(g: Node) -> void:
	var lt := lighting_node()
	lt.call("set_enabled", true)
	# field at dusk: the same moment as field-girl-ember (compare /tmp/before/field-girl-ember.png)
	g.choose_hero("girl")
	g.world_pos = Vector2(1180, 650)
	g.has_world_pos = true
	await goto(g.WORLD_SCENE)
	await wait(0.5)
	await press(&"move_right", 0.2)
	await press(&"attack")
	await wait(0.3)
	await press(&"skill_1")
	await wait(0.35)
	await shot("light-field-dusk-after")
	lt.call("set_enabled", false)
	await wait(0.6)
	await press(&"skill_1")
	await wait(0.35)
	await shot("light-field-dusk-before")
	lt.call("set_enabled", true)
	# field at night beside a lantern post (976, 668)
	g.world_pos = Vector2(940, 700)
	g.has_world_pos = true
	await goto(g.WORLD_SCENE)
	lt.call("set_mood", &"night", 0.0)
	await wait(0.6)
	await press(&"move_right", 0.25)
	await wait(0.4)
	await _light_pair("light-field-night")
	print("field stats ", lt.call("stats"))
	# dojo battle: first player turn (compare /tmp/before/battle-turn.png)
	g.choose_hero("boy")
	for id in [&"ripplet", &"dipdot"]:
		if g.db.has(id) and g.party.members.size() < 3:
			g.party.add(Popple.create(g.db.get_species(id), 5))
	await goto(g.BATTLE_SCENE)
	var b: Node = current_scene
	for i in 160:
		if b.get("mode") == 1:
			break
		await wait(0.25)
	await wait(0.3)
	await _light_pair("light-battle")
	print("battle stats ", lt.call("stats"))
	# a real strike (the tactics_battle.gd hook calls Lighting.hit_flash): shot mid hit
	for on in [true, false]:
		lt.call("set_enabled", on)
		await wait(0.2)
		var a: Node2D = null
		var t: Node2D = null
		for u in b.get("units"):
			if u.get("hp") > 0 and u.get("team") == 0 and a == null:
				a = u
			if u.get("hp") > 0 and u.get("team") == 1 and t == null:
				t = u
		if a and t:
			a.call("play_attack", Vector2(t.global_position - a.global_position))
			b.call("_strike", a, t, a.get("attack_move"))
			await wait(0.05)
		await shot("light-spell-" + ("after" if on else "before"))
		await wait(0.8)
	lt.call("set_enabled", true)
	# the Light Lab in four moods, plus a cast and the legacy look
	await goto("res://scenes/lighting/lighting_lab.tscn")
	var lab: Node = current_scene
	await wait(1.0)
	for m in [["dusk", &"dusk"], ["night", &"night"], ["day", &"day"], ["dojo", &"dojo_day"], ["dojo-interior", &"dojo_interior"]]:
		lab.call("set_mood_now", m[1])
		await wait(0.7)
		await shot("light-lab-" + m[0])
	lab.call("set_mood_now", &"night")
	await wait(0.4)
	lab.call("do_action", 2)
	await wait(0.3)
	await shot("light-lab-cast")
	await wait(0.6)
	lab.call("do_action", 0)
	await wait(0.4)
	await shot("light-lab-night-before")
	lab.call("do_action", 0)
	print("lab stats ", lt.call("stats"), " moods ", lt.call("mood_ids"))


func _lighting_touch(g: Node) -> void:
	var lt := lighting_node()
	lt.call("set_enabled", true)
	var L := layout()
	L.force_touch = true
	L.set_touch(true)
	L.set("_applied", "")
	L.call("_on_size_changed")
	g.choose_hero("girl")
	await goto("res://scenes/lighting/lighting_lab.tscn")
	var lab: Node = current_scene
	await wait(1.0)
	check_c(lt.call("quality") == 0, "touch: tier reads LOW (%s)" % lt.call("quality"))
	await shot("light-touch-portrait")
	var on: bool = lt.call("is_enabled")
	await tap(lab.call("button_pos", 0))
	await wait(0.3)
	check_c(lt.call("is_enabled") != on, "tap 1: before/after toggles")
	await shot("light-touch-portrait-before")
	await tap(lab.call("button_pos", 0))
	await wait(0.2)
	check_c(lt.call("is_enabled") == on, "tap 1 again: lighting back on")
	var m0: StringName = lt.call("mood")
	await tap(lab.call("button_pos", 1))
	await wait(0.8)
	check_c(lt.call("mood") != m0 or (lt.call("mood_ids") as PackedStringArray).size() < 2, "tap 2: mood %s -> %s" % [m0, lt.call("mood")])
	await shot("light-touch-portrait-mood")
	await tap(lab.call("button_pos", 2))
	await wait(0.15)
	check_c(lab.get("last_element") != &"", "tap 3: cast %s" % lab.get("last_element"))
	await shot("light-touch-portrait-cast")
	await wait(0.6)
	await tap(lab.call("button_pos", 3))
	await wait(0.2)
	check_c(lt.call("quality") == 1, "tap 4: tier LOW -> MED (%s)" % lt.call("quality"))
	await tap(lab.call("button_pos", 3))
	await tap(lab.call("button_pos", 3))
	await wait(0.2)
	check_c(lt.call("quality") == 0, "tap 4 twice more: back to LOW")
	await tap(lab.call("button_pos", 4))
	await wait(1.5)
	check_c(lab.get("sweeping"), "tap 5: time sweep runs (%.1f h)" % lab.get("hour"))
	await shot("light-touch-portrait-time")
	await tap(lab.call("button_pos", 4))
	await wait(0.2)
	check_c(not lab.get("sweeping"), "tap 5 again: sweep stops")
	await set_window(Vector2i(960, 540))
	await wait(0.5)
	await shot("light-touch-landscape")
	await tap(lab.call("button_pos", 2))
	await wait(0.3)
	await shot("light-touch-landscape-cast")
	await set_window(Vector2i(540, 960))
	L.force_touch = false
	L.set_touch(false)


# ---------- v0.6 navigation (NAV-SPEC section 10) ----------

func check_n(ok: bool, msg: String) -> void:
	print(("check ok   " if ok else "check FAIL ") + msg)


func _menu() -> Node:
	return current_scene.get("menus") if current_scene else null


## A panel-local rect's centre in UI units (for tap()).
func _mp(m: Node, r: Rect2) -> Vector2:
	return (m.get("_panel") as Control).position + r.get_center()


## A page-local rect's centre in UI units.
func _pp(m: Node, r: Rect2) -> Vector2:
	var pg: Control = m.call("current_page")
	return (m.get("_panel") as Control).position + pg.position + r.get_center()


func _lay(m: Node, k: String) -> Variant:
	return (m.get("_lay") as Dictionary)[k]


## Worker 2's Bag / Popples / Scroll steps: tests/shots/nav_pages_steps.gd (NavPagesSteps.run(shots, g, portrait)).
func _nav_pages(g: Node, portrait: bool) -> void:
	await NavPagesSteps.run(self, g, portrait)


## `nav`: keys only at 960x540. `nav_portrait`: single taps at 540x960 with the touch UI.
func _nav(g: Node, portrait: bool) -> void:
	var L := layout()
	var pre := "nav-p-" if portrait else "nav-"
	L.force_touch = portrait
	L.set_touch(portrait)
	await set_window(Vector2i(540, 960) if portrait else Vector2i(960, 540))
	L.set("_applied", "")
	L.call("_on_size_changed")
	g.choose_hero("boy")
	g.hero_level = 12
	g.call("sync_equipment")
	var ids: PackedStringArray = []
	for v in DreamKeep.visits():
		ids.append(String(v.get("id", "")))
	g.set("dream_seen", ids)  # no Pale Keep visit on Save during the test
	g.world_pos = Vector2(1180, 900)
	g.has_world_pos = true
	await goto(g.WORLD_SCENE)
	await wait(0.4)
	_hide_wilds()
	if portrait:
		await _nav_touch(g, pre)
	else:
		await _nav_keys(g, pre)
	await NavFollowupSteps.run(self, g, portrait)  # v0.6 nav follow-up: towns, dojos, harvest nodes, the map, HUD


func _nav_keys(g: Node, pre: String) -> void:
	var m := _menu()
	await key(KEY_ESCAPE)
	await wait(0.4)
	check_n(m.call("is_open") and m.get("route") == "hub", "Esc shows the hub")
	await shot(pre + "01-hub")
	await key(KEY_J)
	await wait(0.3)
	check_n(m.get("route") == "hero/gear", "J on Hero opens the Showcase (%s)" % m.get("route"))
	await shot(pre + "02-showcase-lv12")
	g.hero_level = 36
	m.call("_rebuild")
	await wait(0.2)
	check_n(g.equipment.equipped_id("weapon").ends_with("_b_weapon") and HeroTier.look_tier(g.hero_level) == 1, "Lv 36: tier B gear worn, look B")
	await shot(pre + "03-showcase-lv36")
	g.hero_level = 60
	m.call("_rebuild")
	await wait(0.2)
	check_n(g.equipment.equipped_id("weapon").ends_with("_c_weapon"), "Lv 60: tier C gear worn")
	await shot(pre + "04-showcase-lv60")
	# weapon slot, Change, move to the tier B piece, compare, Equip
	await key(KEY_D)
	check_n(m.get("sel") == 4, "D jumps across the figure to the weapon slot")
	var pwr0: int = g.hero_stats().pwr
	await key(KEY_J)
	await wait(0.1)
	var pg: Node = m.call("current_page")
	check_n(pg.get("_picking"), "J (Change) opens the piece list")
	await key(KEY_S)
	await wait(0.1)
	await shot(pre + "05-compare")
	var pid: String = (pg.get("_pick") as Array)[pg.get("_pick_sel")]["id"]
	await key(KEY_J)
	await wait(0.1)
	check_n(g.equipment.equipped_id("weapon") == pid and g.hero_stats().pwr < pwr0, "Equip: %s worn, Pow %d -> %d" % [pid, pwr0, g.hero_stats().pwr])
	await key(KEY_F)
	await wait(0.1)
	await shot(pre + "06-turned-side")
	await key(KEY_F)
	await key(KEY_F)
	# up from the top row reaches the chapter strip; D changes chapter
	await key(KEY_W)
	await key(KEY_W)
	await key(KEY_W)
	await key(KEY_W)
	check_n(m.get("_chip_focus"), "W from the top slot focuses the chapter strip")
	await key(KEY_D)
	await wait(0.2)
	check_n(m.get("route") == "hero/resonance", "D on the strip: Resonance")
	await shot(pre + "07-resonance")
	await key(KEY_S)
	await key(KEY_S)
	await key(KEY_J)
	await wait(0.1)
	check_n(g.gear.attuned != GearSet.AUTO, "Resonance: J attunes (%s)" % Elements.name_of(g.gear.attuned) if g.gear.attuned >= 0 else "auto")
	await shot(pre + "08-resonance-attuned")
	await key(KEY_E)
	await wait(0.3)
	check_n(m.get("route") == "popples", "E: Popples")
	await shot(pre + "09-popples")
	await key(KEY_E)
	await wait(0.3)
	check_n(m.get("route") == "bag", "E: Bag")
	await shot(pre + "10-bag")
	await key(KEY_E)
	await wait(0.3)
	check_n(String(m.get("route")).begins_with("scroll/"), "E: Scroll (%s)" % m.get("route"))
	var seen: Array = []
	for i in 4:
		seen.append(m.get("route"))
		await shot(pre + "11-scroll-%d" % i)
		await key(KEY_D)
		await wait(0.2)
	check_n(seen.size() == 4 and seen.has("scroll/log") and seen.has("scroll/skills") and seen.has("scroll/dojos") and seen.has("scroll/journey"), "A / D cycles the four Scroll chapters")
	await _nav_pages(g, false)
	await _nav_class(g, pre, false)
	m.call("goto", "harvest")
	await wait(0.2)
	await shot(pre + "12-harvest")
	await key(KEY_E)
	await wait(0.2)
	check_n(m.get("route") == "system", "E: System")
	await key(KEY_S)
	await key(KEY_J)
	await wait(0.2)
	check_n(m.get("_msg") == "Saved.", "System: Save says Saved.")
	await shot(pre + "13-system-saved")
	await key(KEY_K)
	await wait(0.2)
	check_n(m.get("route") == "hub", "K goes back to the hub")
	await key(KEY_K)
	await wait(0.4)
	check_n(not m.call("is_open"), "K on the hub closes")
	await press(&"scroll")
	await wait(0.4)
	check_n(m.call("is_open") and String(m.get("route")).begins_with("scroll/"), "Tab opens the Scroll (%s)" % m.get("route"))
	await key(KEY_TAB)
	await wait(0.4)
	check_n(not m.call("is_open"), "Tab closes")
	await press(&"bag")
	await wait(0.4)
	check_n(m.call("is_open") and m.get("route") == "bag", "I opens the Bag")
	await key(KEY_K)
	await wait(0.4)
	check_n(not m.call("is_open"), "K closes the Bag (opened directly)")


func _nav_touch(g: Node, pre: String) -> void:
	var m := _menu()
	var tl := touch_layer()
	await tap(tl.call("button_pos", "pause"))
	await wait(0.5)
	check_n(m.call("is_open") and m.get("route") == "hub", "tap the pause chip: hub")
	await shot(pre + "01-hub")
	var pg: Node = m.call("current_page")
	var tiles: int = pg.get("_tiles")
	for i in tiles:
		pg = m.call("current_page")
		var want: String = (pg.get("rows") as Array)[i]["route"]
		await tap(_pp(m, pg.call("row_rect", i)))
		await wait(0.35)
		check_n(String(m.get("route")).begins_with(want), "tile %d opens %s (%s)" % [i, want, m.get("route")])
		if i == 0:
			await shot(pre + "02-showcase")
		await tap(_mp(m, _lay(m, "back")))
		await wait(0.35)
		check_n(m.get("route") == "hub", "Back returns to the hub")
	# Hero at Lv 40: one tap on a slot opens its pieces, one tap on a piece equips it
	g.hero_level = 40
	pg = m.call("current_page")
	await tap(_pp(m, pg.call("row_rect", 0)))
	await wait(0.35)
	pg = m.call("current_page")
	await tap(_pp(m, pg.call("slot_rect", 4)))
	await wait(0.35)
	check_n(m.get("sel") == 4 and pg.get("_picking"), "one tap on the weapon slot selects it and opens the piece list")
	await shot(pre + "03-slot-list")
	var picks: Array = pg.get("_pick")
	var want_id := ""
	var k_tap := -1
	for k in picks.size():
		if String(picks[k]["id"]).ends_with("_weapon") and String(picks[k]["id"]) != g.equipment.equipped_id("weapon"):
			want_id = picks[k]["id"]
			k_tap = k
	await tap(_pp(m, pg.call("pick_rect", k_tap)))
	await wait(0.2)
	await shot(pre + "04-equipped-compare")
	check_n(g.equipment.equipped_id("weapon") == want_id and not pg.get("_picking"), "one tap on a piece equips it: %s worn" % want_id)
	check_n(String(m.get("_msg")).begins_with("Equipped ") and (String(m.get("_msg")).contains("+") or String(m.get("_msg")).contains("-") or String(m.get("_msg")).contains("no stat")),
		"the message carries the compare (%s)" % m.get("_msg"))
	# turn the hero: three single taps on the lockup
	for v in 3:
		await tap(_pp(m, pg.call("lockup_rect")) + Vector2(0, 20))
		await wait(0.4)
		await shot(pre + "05-turn-%d" % v)
	check_n(pg.get("_view") == 0, "three taps turn front > side > back > front")
	# tier thumbnail C previews the Hero-forward look (scroll it into view first)
	pg.set("scroll", 200.0)
	m.set("_scroll", 200.0)
	await wait(0.1)
	await tap(_pp(m, pg.call("row_rect", 11)))
	await wait(0.35)
	check_n(m.get("sel") == 11, "tap thumbnail C: preview")
	m.set("_scroll", 0.0)
	await wait(0.1)
	await shot(pre + "06-preview-c")
	# rotate with the Showcase open
	await set_window(Vector2i(960, 540))
	await wait(0.2)
	await shot(pre + "07-rotated-landscape")
	check_n(m.get("sel") == 11 and m.get("route") == "hero/gear", "rotation keeps the page and the selection (landscape)")
	await set_window(Vector2i(540, 960))
	await wait(0.2)
	await shot(pre + "08-rotated-back")
	check_n(m.get("sel") == 11 and m.get("route") == "hero/gear", "rotation keeps the page and the selection (portrait)")
	m.set("sel", 0)
	await _nav_pages(g, true)
	await _nav_class(g, pre, true)
	# System: rows act on one tap; Title screen is a confirm row (first tap asks, nothing happens yet)
	m.call("goto", "system")
	await wait(0.3)
	var sp: Node = m.call("current_page")
	var srows: Array = sp.get("rows")
	var ti := -1
	for i in srows.size():
		if String(srows[i].get("text", "")) == "Title screen":
			ti = i
	sp.call("keep_visible", sp.call("row_rect", ti))
	await wait(0.1)
	await tap(_pp(m, sp.call("row_rect", ti)))
	await wait(0.35)
	check_n(m.call("is_open") and m.get("route") == "system" and String(sp.call("row_sub", ti)) == "Tap again to leave",
		"Title screen asks first: \"%s\"" % sp.call("row_sub", ti))
	await shot(pre + "16-system-confirm")
	# a swipe scrolls the Showcase body
	m.call("goto", "hero/gear")
	await wait(0.2)
	pg = m.call("current_page")
	var from := _pp(m, Rect2(Vector2(130, 300), Vector2.ZERO))
	await mouse_button(ui_px(from), true)
	for k in 6:
		await mouse_to(ui_px(from + Vector2(0, -12.0 * (k + 1))), true)
	await mouse_button(ui_px(from + Vector2(0, -72)), false)
	await wait(0.2)
	check_n(float(m.get("_scroll")) > 20.0, "a swipe scrolls the body (%.0f)" % float(m.get("_scroll")))
	await shot(pre + "09-showcase-scrolled")
	# a notch: the hub inside the safe area
	L_notch(Rect2(0, 22, 0, 14))
	await wait(0.1)
	m.call("goto", "hub")
	await wait(0.3)
	await shot(pre + "10-hub-notch")
	L_notch(Rect2())
	m.call("close")
	await wait(0.3)
	var L := layout()
	L.force_touch = false
	L.set_touch(false)
	await set_window(Vector2i(960, 540))


## Hero > Class: the current class first, then the open branches; one J or one tap changes class.
func _nav_class(g: Node, pre: String, touch: bool) -> void:
	var m := _menu()
	m.call("goto", "hero/class")
	await wait(0.3)
	check_n(m.get("route") == "hero/class", "Hero > Class opens")
	var pg: Node = m.call("current_page")
	var rows: Array = pg.get("rows")
	check_n(not rows.is_empty() and String(rows[0].get("kind", "")) == "current" and String(rows[0].get("class_id", "")) == g.hero_class,
		"Class: the current class (%s) is the first row" % g.hero_class)
	await shot(pre + "14-class")
	var oi := -1
	for i in rows.size():
		if String(rows[i].get("kind", "")) == "open":
			oi = i
			break
	if oi < 0:
		check_n(g.open_branches().is_empty(), "Class: no open branch listed, none open")
		return
	var want := String(rows[oi]["class_id"])
	if touch:
		await tap(_pp(m, pg.call("row_rect", oi)))
	else:
		for k in 20:
			if int(m.get("sel")) == oi:
				break
			await key(KEY_S)
		await key(KEY_J)
	await wait(0.2)
	check_n(g.hero_class == want and String(m.get("_msg")).begins_with("Now a"), "Class: one %s changes class (%s, \"%s\")" % ["tap" if touch else "J", want, m.get("_msg")])
	await shot(pre + "15-class-changed")


func L_notch(ins: Rect2) -> void:
	var L := layout()
	L.debug_insets = ins
	L.changed.emit(L.mode)


# v0.6 lighting: audit every area (ENV_AREAS=a,b limits it). Prints one line per area and tier:
#   registered lights, lights in budget, raw PointLight2Ds the Lighting autoload does not own, plus a LOW shot.
func _lighting_audit(g: Node) -> void:
	var lt := lighting_node()
	var db: WorldDB = WorldDB.shared()
	g.reset_run()
	g.choose_hero("boy")
	for f in ["hint_mounts", "hint_launch", StoryAct1.FROGGLE_FLAG]:
		g.flags.append(f)
	for tid in db.town_ids():
		g.flags.append(StoryScript.arrival_flag(tid))
	var only := OS.get_environment("ENV_AREAS")
	for id in db.area_ids():
		if only != "" and not only.split(",").has(id):
			continue
		g.travel(id, "")
		await wait(1.2)
		_hide_wilds()
		var raw := 0
		var total := 0
		for n in current_scene.find_children("*", "PointLight2D", true, false):
			total += 1
			if n.name == "ActorLight" or String(n.name).begins_with("LightingFlash"):
				continue
			if int(lt.call("_find", n)) < 0:
				raw += 1
				print("  raw light in %s: %s" % [id, current_scene.get_path_to(n)])
		for tier in [0, 1, 2]:
			lt.call("set_quality", tier)
			await wait(0.3)
			var st: Dictionary = lt.call("stats")
			print("AUDIT %-14s tier %d  registered %3d  active %2d / max %2d  raw %d  nodes %d" % [id, tier, int(st["lights"]), int(st["active"]), int(lt.call("max_lights")), raw, total])
			if tier == 0:
				await shot("audit-%s-low" % id)
	lt.call("set_quality", 1)


## v0.6 nav: an area toast while a level-up card is up sits under the card, landscape then portrait.
func _nav_toast(g: Node) -> void:
	g.choose_hero("boy")
	await goto(g.WORLD_SCENE)
	await wait(0.6)
	_hide_wilds()
	for tag in ["landscape", "portrait"]:
		if tag == "portrait":
			await set_window(Vector2i(540, 960))
			await wait(0.4)
		g.pending_levelups.append({"name": g.hero_name(), "from": 1, "to": 2, "gains": {}, "hero": true, "unlocks": [], "evo_ready": [], "milestones": []})
		g.get_node("/root/Events").levelups_ready.emit()
		await wait(0.5)
		g.get_node("/root/Events").toast.emit("This way is not open yet.")
		await wait(0.2)
		var hud: Node = null
		for n in current_scene.get_children():
			if n.get("_toast") != null and n.get("_card") != null:
				hud = n
		var card: Control = hud.get("_card") if hud else null
		var toast: Control = hud.get("_toast") if hud else null
		var ok := card != null and toast != null and not Rect2(card.position, card.size).intersects(Rect2(toast.position, toast.size))
		check_n(ok, "the toast clears the level-up card (%s)" % tag)
		await shot("nav-toast-card-%s" % tag)
		await wait(3.6)
