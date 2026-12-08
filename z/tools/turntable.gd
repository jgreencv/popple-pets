extends Node3D
## Four-view turntable strip of a Z World GLB: renders to the path in --out=.
## xvfb-run godot --rendering-driver opengl3 --path . res://z/tools/turntable.tscn -- --glb=res://z/models/kit.glb --h=0.68 --out=/tmp/kit.jpg [--yaw=1.57]

func _ready() -> void:
	var glb := "res://z/models/kit.glb"
	var h := 1.0
	var out := "/tmp/turn.jpg"
	var yaw := 0.0
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		if kv.size() < 2:
			continue
		match kv[0]:
			"glb": glb = kv[1]
			"h": h = float(kv[1])
			"out": out = kv[1]
			"yaw": yaw = float(kv[1])
	var m: Node3D
	if glb.ends_with("zeke.glb"):
		m = ZZekeModel.new()
	else:
		m = ZAssets.spawn(glb, h, yaw)
	add_child(m)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.9, 0.88, 0.85)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(env)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-35, 30, 0)
	l.light_color = Color(1, 0.93, 0.84)
	l.shadow_enabled = true
	add_child(l)
	var c := Camera3D.new()
	c.fov = 30.0
	add_child(c)
	var ctr := Vector3(0, h * 0.5, 0)
	var imgs := []
	for ang in [20.0, 110.0, 200.0, 290.0]:
		var d := Vector3(sin(deg_to_rad(ang)), 0.28, cos(deg_to_rad(ang))).normalized()
		c.position = ctr + d * h * 2.6
		c.look_at(ctr)
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		imgs.append(get_viewport().get_texture().get_image())
	var w: int = imgs[0].get_width()
	var hh: int = imgs[0].get_height()
	var strip := Image.create(w * 4, hh, false, imgs[0].get_format())
	for i in 4:
		strip.blit_rect(imgs[i], Rect2i(0, 0, w, hh), Vector2i(w * i, 0))
	strip.save_jpg(out, 0.88)
	get_tree().quit()
