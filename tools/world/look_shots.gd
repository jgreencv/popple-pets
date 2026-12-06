extends SceneTree
## LOOK pass camera: shoots chosen spots of data-built areas at a chosen zoom, with or without the HUD.
##   xvfb-run -a godot --path . --resolution 960x540 --script res://tools/world/look_shots.gd -- OUTDIR SPEC [SPEC...]
## SPEC = name:area:cellx,celly:zoom[:nohud]   e.g. hanyao-wide:hanyao:95,66:0.5:nohud
## (zoom 0 keeps the area's own camera). Wild Popples are moved off screen so the ground reads.

var out := "/tmp/look_shots"


func _initialize() -> void:
	_run.call_deferred()


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(960, 540))
	root.size = Vector2i(960, 540)
	await wait(0.4)
	var g: Node = root.get_node("/root/Game")
	g.reset_run()
	g.choose_hero("boy")
	g.flags.append("hint_mounts")
	g.flags.append("hint_launch")
	var cur := ""
	for i in range(1, args.size()):
		var p := args[i].split(":")
		if p.size() < 4:
			continue
		var area := p[1]
		if area != cur:
			g.travel(area, "")
			await wait(1.2)
			cur = area
		var xy := p[2].split(",")
		var hero := get_first_node_in_group(&"player") as Node2D
		if hero:
			hero.global_position = AreaLayout.to_px([float(xy[0]), float(xy[1])])
		var z := float(p[3])
		for c in get_nodes_in_group(&"combat_cam"):
			c.set(&"override_zoom", z)
		var hud := p.size() > 4 and p[4] == "nohud"
		for cl in current_scene.find_children("*", "CanvasLayer", true, false):
			if cl.name.to_lower().contains("hud") or cl.name.to_lower().contains("touch"):
				(cl as CanvasLayer).visible = not hud
		for n in root.get_children():
			if n is CanvasLayer and (n.name.to_lower().contains("hud") or n.name.to_lower().contains("ui")):
				(n as CanvasLayer).visible = not hud
		await wait(0.4)
		for e in get_nodes_in_group(&"enemies"):
			(e as Node2D).global_position += Vector2(0, 4000)
		await wait(1.4)
		await process_frame
		var img := root.get_texture().get_image()
		img.save_png(out.path_join(p[0] + ".png"))
		print("shot ", p[0])
	quit()
