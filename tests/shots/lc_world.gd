extends RefCounted
## v0.6 live combat, the world reacting: screenshot scenario "lc_world". Loaded by tests/shots/shots.gd when present:
##   run(s) with s = the shots SceneTree (wait / press / key / shot / game / goto / to_screen helpers).
## Landscape (960x540) also saves the zoom comparison strip for Jerome; portrait (540x960) forces the touch UI.

const STRIP := "/mnt/project-files/popple-pets/farm/combat-live/zoom-strip.png"
const PLAZA := Vector2(1180, 700)

var s
var tag := "land"
var fails := 0


func check(ok: bool, msg: String) -> void:
	if not ok:
		fails += 1
	print(("  ok   " if ok else "  FAIL ") + "lc_world: " + msg)


func run(p_s) -> void:
	s = p_s
	var g: Node = s.game()
	var L: Node = s.root.get_node("/root/Layout")
	var win := DisplayServer.window_get_size()
	if win.y > win.x:
		tag = "port"
		L.force_touch = true
		L.call("set_touch", true)
		L.set("_applied", "")
		L.call("_on_size_changed")
	g.choose_hero("boy")
	g.hero_level = 6
	for f in ["hint_mounts", "hint_launch"]:
		if not g.flags.has(f):
			g.flags.append(f)
	g.world_pos = PLAZA
	g.has_world_pos = true
	await s.goto(g.WORLD_SCENE)
	await s.wait(0.5)
	s._hide_wilds()
	var w: Node = s.current_scene
	var hero: Node2D = s.hero_node()
	var cc: Node = s.get_first_node_in_group(&"combat_cam")
	check(cc != null, "a combat_cam node exists")
	if cc == null:
		return
	# anything near the spawn at load (wilds, story actors) engages the camera: wait out calm-down + ease-back
	var waited := 0.0
	while float(cc.get("engage")) > 0.02 and waited < 8.0:
		await s.wait(0.2)
		waited += 0.2
	# 1. explore: wider than today, look-ahead in the move direction
	Input.action_press(&"move_right")
	await s.wait(0.8)
	var cam := hero.get_node("Camera") as Camera2D
	print("explore zoom %.3f cam.position %s" % [cam.zoom.x, str(cam.position)])
	check(cam.zoom.x < 0.8 and cam.zoom.x > 0.7, "explore zoom ~0.75 (%.3f)" % cam.zoom.x)
	check(cam.position.x > 10.0, "look-ahead leads to the right while walking right (%.1f)" % cam.position.x)
	await s.shot("lcw-%s-1-explore" % tag)
	Input.action_release(&"move_right")
	await s.wait(0.4)
	# 2. a pack: eases out, frames hero + pack, every lunge telegraphs
	var pack: Array = Encounter.spawn(w, "test_pack", hero.global_position + Vector2(70, 10))
	check(pack.size() == 3, "test_pack spawns 3")
	var hp0: int = hero.get("hp")
	var saw_windup := false
	var windup_shot := false
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3000:
		await s.process_frame
		for p in pack:
			if is_instance_valid(p) and p.call("is_attacking") and float(p.get("_lunge_t")) > 0.2 and float(p.get("_lunge_t")) < 0.33:
				saw_windup = true
				if not windup_shot:
					windup_shot = true
					await s.shot("lcw-%s-3-lunge-windup" % tag)
	check(saw_windup, "wild lunges show a wind-up")
	print("combat zoom %.3f engage %.2f" % [cam.zoom.x, float(cc.get("engage"))])
	check(cam.zoom.x < 0.5 and cam.zoom.x > 0.42, "pack fight (3) eases out to ~0.45 (%.3f)" % cam.zoom.x)
	await s.shot("lcw-%s-2-combat-pack" % tag)
	# 2b. a big fight (6+ enemies): pulls back to 0.35 on desktop; phones keep 0.45 (Jerome, Dec 6)
	var extra: Array = Encounter.spawn(w, "test_pack", hero.global_position + Vector2(-60, -20))
	for p in extra + pack:
		if is_instance_valid(p):
			p.set_physics_process(false)  # hold them still around the hero for the measurement
	await s.wait(1.2)
	print("big fight zoom %.3f big %.2f threats %d" % [cam.zoom.x, float(cc.get("big")), int(cc.get("threats_near"))])
	if tag == "port" or Game.wants_touch():  # the phone floor follows the touch UI, not the aspect
		check(cam.zoom.x > 0.44 and cam.zoom.x < 0.5, "phone: a big fight stays at the 0.45 floor (%.3f)" % cam.zoom.x)
	else:
		check(cam.zoom.x < 0.38, "big fight (6 enemies) pulls back to ~0.35 (%.3f)" % cam.zoom.x)
	await s.shot("lcw-%s-2b-big-fight" % tag)
	for p in extra:
		if is_instance_valid(p):
			p.queue_free()
	for p in pack:
		if is_instance_valid(p):
			p.set_physics_process(true)
	# auto-assist: Fox Kit and Froggle attack on their own within 3 s
	var autos := 0
	var comps: Array = s.get_nodes_in_group(&"party")
	for c in comps:
		autos += int(c.get("auto_attacks"))
	print("followers %d auto attacks %d hero hp %d -> %d" % [comps.size(), autos, hp0, int(hero.get("hp"))])
	check(comps.is_empty() or autos >= comps.size(), "every follower auto-attacked within 3 s (%d)" % autos)
	for i in 30:
		await s.process_frame
		var busy := false
		for c in comps:
			if int(c.get("state")) != 0:
				busy = true
		if busy:
			await s.shot("lcw-%s-4-auto-assist" % tag)
			break
	# L still works (focused burst)
	await s.press(&"pets")
	await s.wait(0.2)
	# 3. clear the pack: eases back after the calm-down
	for p in pack:
		if is_instance_valid(p):
			p.queue_free()
	s._hide_wilds()  # wilds or story actors that wandered in during the fight
	var calm_wait := 0.0
	while float(cc.get("engage")) > 0.02 and calm_wait < 8.0:
		await s.wait(0.2)
		calm_wait += 0.2
	print("calm after %.1f s" % calm_wait)
	print("calm zoom %.3f" % cam.zoom.x)
	check(cam.zoom.x > 0.72, "eases back to explore after the fight (%.3f)" % cam.zoom.x)
	# 4. a Hollow patrol: telegraph (cleave fan), hit, stagger, launch, die
	var grunts: Array = Encounter.spawn(w, "hollow_patrol", hero.global_position + Vector2(40, 0))
	check(grunts.size() == 2 and grunts[0] is HollowGrunt and not grunts[0].is_in_group(&"wilds"), "hollow_patrol = 2 grunts, not wilds")
	var cleave_shot := false
	var bind_shot := false
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 6000 and not (cleave_shot and bind_shot):
		await s.process_frame
		for gr in grunts:
			if not is_instance_valid(gr):
				continue
			var st: int = gr.get("state")
			var tt: float = gr.get("_t")
			if st == HollowGrunt.S.WINDUP and String(gr.get("attack")) == "cleave" and tt > 0.3 and not cleave_shot:
				cleave_shot = true
				await s.shot("lcw-%s-5-grunt-cleave-windup" % tag)
			elif st == HollowGrunt.S.WINDUP and String(gr.get("attack")) == "bind" and tt > 0.45 and not bind_shot:
				bind_shot = true
				await s.shot("lcw-%s-6-grunt-bind-windup" % tag)
		if not bind_shot and Time.get_ticks_msec() - t0 > 2500:
			hero.global_position = grunts[0].global_position + Vector2(-100, 0)  # step back: Bind Shot range
	check(cleave_shot, "a grunt telegraphs Cleave (fan)")
	check(bind_shot, "a grunt telegraphs Bind Shot (line)")
	# poise + launch: a light hit does not stagger, the 2nd does; a heavy launch step hops it
	var gr0: HollowGrunt = grunts[0]
	hero.global_position = gr0.global_position + Vector2(-26, 0)
	await s.wait(0.05)
	var mv: MoveData = hero.get("attack_move")
	var hs: Stats = hero.get("stats")
	gr0.hp = gr0.max_hp  # followers may have chipped it
	gr0.hits_taken = 0
	var sc0 := gr0.stagger_count
	gr0.receive_attack(mv, hs, 6, hero.global_position, "slash", 1.0)
	check(gr0.stagger_count == sc0, "1st light hit: poise holds")
	await s.wait(0.2)
	gr0.receive_attack(mv, hs, 6, hero.global_position, "slash", 1.0)
	check(gr0.stagger_count == sc0 + 1, "2nd hit: stagger")
	await s.wait(0.7)
	gr0.hp = gr0.max_hp
	CombatFeel.ctx_override = {"step": 3, "heavy": true, "launch": true, "knock": 26.0, "stagger": 0.7, "dir": Vector2.RIGHT}
	gr0.receive_attack(mv, hs, 6, hero.global_position, "slash", 1.5)
	CombatFeel.ctx_override = {}
	await s.wait(0.22)
	var spr := gr0.get("_sprite") as Node2D
	print("launch sprite y %.1f rot %.2f state %d" % [spr.position.y, spr.rotation, gr0.state])
	check(spr.position.y < -6.0, "heavy launch step: the grunt hops on an arc (y %.1f)" % spr.position.y)
	check(gr0.state < HollowGrunt.S.WINDUP, "AI idle during stagger")
	await s.shot("lcw-%s-7-launch" % tag)
	var xp0: int = g.get("hero_xp")
	var lv0: int = g.get("hero_level")
	for i in 40:
		if not is_instance_valid(gr0) or gr0.defeated:
			break
		gr0.receive_attack(mv, hs, 6, hero.global_position, "slash", 1.0)
		await s.wait(0.05)
	check(not is_instance_valid(gr0) or gr0.defeated, "the grunt can be defeated")
	check(int(g.get("hero_xp")) != xp0 or int(g.get("hero_level")) != lv0, "defeat gives XP")
	await s.wait(0.2)
	await s.shot("lcw-%s-8-grunt-defeat" % tag)
	for gr in grunts:
		if is_instance_valid(gr):
			gr.queue_free()
	await s.wait(0.3)
	# 5. never outside the map: hero in each corner, combat framing
	var map: Vector2 = w.get_meta(&"map_size", Vector2(1920, 1152))
	cc.set("override_zoom", 0.5)
	var inside := true
	for corner in [Vector2(30, 30), Vector2(map.x - 30, 30), Vector2(30, map.y - 30), Vector2(map.x - 30, map.y - 30)]:
		hero.global_position = corner
		await s.wait(0.25)
		var vp := hero.get_viewport()
		var inv := vp.get_canvas_transform().affine_inverse()
		var vis := vp.get_visible_rect().size
		var a: Vector2 = inv * Vector2.ZERO
		var b: Vector2 = inv * vis
		if a.x < -0.5 or a.y < -0.5 or b.x > map.x + 0.5 or b.y > map.y + 0.5:
			inside = false
			print("outside at ", corner, " view ", a, " - ", b)
	check(inside, "the view never shows outside the map (%s, zoom 0.5, 4 corners)" % tag)
	cc.set("override_zoom", 0.0)
	# 6. zoom comparison strip for Jerome (landscape only): 1.0 / 0.75 / 0.45 / 0.35, same Suiren spot, a pack
	if tag == "land":
		await _strip(w, hero, cc)
	print("lc_world fails: %d" % fails)


func _strip(w: Node, hero: Node2D, cc: Node) -> void:
	hero.global_position = PLAZA
	await s.wait(0.3)
	for n in s.root.find_children("*", "", true, false):  # level-up cards from earlier fights would cover the strip
		if n is LevelUpCard:
			n.queue_free()
		elif n.get("_cards") is Array:
			(n.get("_cards") as Array).clear()
	s.game().pending_levelups.clear()
	var pack: Array = Encounter.spawn(w, "arena_mix", PLAZA + Vector2(36, 6))
	for p in pack:
		p.set_physics_process(false)
	var imgs: Array[Image] = []
	var layer := CanvasLayer.new()
	layer.layer = 100
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.07, 0.13, 0.85)
	bg.position = Vector2(150, 236)
	bg.size = Vector2(180, 20)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(bg)
	var lab := Label.new()
	lab.position = Vector2(150, 236)
	lab.size = Vector2(180, 20)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.add_theme_color_override("font_color", Color("ffe9a0"))
	lab.add_theme_font_size_override("font_size", 12)
	lab.add_theme_color_override("font_outline_color", Color("1a1220"))
	lab.add_theme_constant_override("outline_size", 4)
	layer.add_child(lab)
	w.add_child(layer)
	for z in [1.0, 0.75, 0.45, 0.35]:
		lab.text = "zoom %.2f%s" % [z, "  (today)" if z == 1.0 else ("  explore" if z == 0.75 else ("  combat" if z == 0.45 else "  big fight"))]
		cc.set("override_zoom", z)
		await s.wait(0.5)
		await s.process_frame
		var img: Image = s.root.get_texture().get_image()
		img.save_png(s.out.path_join("lcw-zoom-%.2f.png" % z))
		imgs.append(img)
	cc.set("override_zoom", 0.0)
	layer.queue_free()
	for p in pack:
		if is_instance_valid(p):
			p.queue_free()
	var cw := imgs[0].get_width()
	var ch := imgs[0].get_height()
	var strip := Image.create(cw * 2 + 6, ch * 2 + 6, false, Image.FORMAT_RGBA8)
	strip.fill(Color("1a1220"))
	for i in imgs.size():
		var im := imgs[i]
		im.convert(Image.FORMAT_RGBA8)
		strip.blit_rect(im, Rect2i(0, 0, cw, ch), Vector2i((i % 2) * (cw + 6), (i / 2) * (ch + 6)))
	strip.save_png(s.out.path_join("lcw-zoom-strip.png"))
	var err := strip.save_png(STRIP)
	print("zoom strip saved %s (%d)" % [STRIP, err])
