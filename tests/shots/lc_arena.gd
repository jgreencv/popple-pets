extends RefCounted
## v0.6 live combat: combat-zoom comparison in the environment farm's fight-width arenas (scenario "lc_arena").
## For each area in ARENA_AREAS (default town_2, road_1_2): hero in the widest arena, a mixed encounter from
## Encounter.spawn (frozen mid-approach), then one shot per zoom in ARENA_ZOOMS (default 0.6, 0.45, 0.35, 0.3).
## Run at 1920x1080 (desktop) and 540x960 (phone, touch UI). Prints the view in cells per zoom.

var s


func run(p_s) -> void:
	s = p_s
	var g: Node = s.game()
	var win := DisplayServer.window_get_size()
	var tag := "port" if win.y > win.x else "land%d" % win.y
	if win.y > win.x:
		var L: Node = s.root.get_node("/root/Layout")
		L.force_touch = true
		L.call("set_touch", true)
		L.set("_applied", "")
		L.call("_on_size_changed")
	var db: WorldDB = WorldDB.shared()
	g.reset_run()
	g.choose_hero("boy")
	g.hero_level = 8
	for f in ["hint_mounts", "hint_launch", StoryAct1.FROGGLE_FLAG]:
		g.flags.append(f)
	for tid in db.town_ids():
		g.flags.append(StoryScript.arrival_flag(tid))
	var areas := OS.get_environment("ARENA_AREAS")
	var zooms := OS.get_environment("ARENA_ZOOMS")
	var zl: Array = []
	for z in (zooms if zooms != "" else "0.6,0.45,0.35,0.3").split(","):
		zl.append(float(z))
	for id in (areas if areas != "" else "town_2,road_1_2").split(","):
		g.travel(id, "")
		await s.wait(1.2)
		s._hide_wilds()
		var w: Node = s.current_scene
		var rt: Node = w.get("area_rt")
		var cc: Node = s.get_first_node_in_group(&"combat_cam")
		var wide: Dictionary = {}
		for ar in db.area(id).get("arenas", []):
			if wide.is_empty() or float(ar["rect"][2]) * float(ar["rect"][3]) > float(wide["rect"][2]) * float(wide["rect"][3]):
				wide = ar
		var hero: Node2D = s.hero_node()
		var center := AreaLayout.rect_px(wide["rect"]).get_center()
		hero.global_position = center
		var foes: Array = Encounter.spawn(w, "arena_mix", center + Vector2(70, -10))
		foes.append_array(Encounter.spawn(w, "test_pack", center + Vector2(-110, 40)))
		await s.wait(0.5)
		for f in foes:  # frozen mid-approach so every zoom shows the same fight
			if is_instance_valid(f):
				f.set_physics_process(false)
		var cp: Dictionary = cc.get("params")
		cp["min_zoom"] = 0.25
		for z in zl:
			cc.set("override_zoom", z)
			await s.wait(0.9)
			var vs: Vector2 = cc.call("view_size") / float(cc.call("current_zoom"))
			print("arena %s %s %dx%d cells | zoom %.2f view %.1f x %.1f cells (%s)" % [id, wide.get("id", ""), int(wide["rect"][2]), int(wide["rect"][3]), z, vs.x / 32.0, vs.y / 32.0, tag])
			await s.shot("lca-%s-%s-z%03d" % [tag, id, int(round(z * 100))])
		cc.set("override_zoom", 0.0)
		for f in foes:
			if is_instance_valid(f):
				f.queue_free()
	print("lc_arena done")
