extends Node3D
## Renders a contact sheet of every Zeke clip (6 frames per row) to /tmp/z/clips.jpg.
## xvfb-run godot --rendering-driver opengl3 --path . res://z/tools/clip_sheet.tscn

const COLS := 8

func _ready() -> void:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_buffer(FileAccess.get_file_as_bytes("res://z/models/zeke.glb"), "", st)
	var m := doc.generate_scene(st)
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.add_child(m)
	pivot.rotation.y = 0.0
	for ap in m.find_children("*", "AnimationPlayer", true, false):
		ap.queue_free()
	var ap := AnimationPlayer.new()
	m.add_child(ap)
	ap.add_animation_library("z", load("res://z/models/zeke_anims.res"))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.64, 0.68)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.78)
	add_child(env)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-40, 30, 0)
	add_child(l)
	# Meshy rigs come at real size (feet at y=0); skinned AABBs are bind-space, so frame by hand
	var c := Camera3D.new()
	add_child(c)
	c.fov = 40.0
	c.position = Vector3(1.6, 1.3, 3.6)
	c.look_at(Vector3(0, 0.85, 0))
	get_window().size = Vector2i(400, 400)
	var names: Array = Array(ap.get_animation_list())
	var rows := []
	for n in names:
		var a := ap.get_animation(n)
		ap.play(n)
		var row := []
		for i in COLS:
			ap.seek(a.length * i / float(COLS - 1) * 0.999, true)
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			row.append(get_viewport().get_texture().get_image())
		rows.append(row)
		print(n, " ", a.length)
	var w: int = rows[0][0].get_width()
	var h: int = rows[0][0].get_height()
	var out := Image.create(w * COLS, h * rows.size(), false, rows[0][0].get_format())
	for r in rows.size():
		for i in COLS:
			out.blit_rect(rows[r][i], Rect2i(0, 0, w, h), Vector2i(w * i, h * r))
	out.save_jpg("/tmp/z/clips.jpg", 0.8)
	get_tree().quit()
