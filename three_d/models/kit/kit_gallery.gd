extends Node3D
## Kit gallery: every kit piece, shot from the front and from a 3/4 angle.
## Saves stills to --out=<dir>.

var out_dir := "/tmp/kit/gallery"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("e9e4ef")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("d8d4ee")
	e.ambient_light_energy = 0.5
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.95
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	g.mesh = pm
	g.material_override = PP3DToon.wmat(Color("b9d6a0"), 0.0)
	add_child(g)
	var cam := Camera3D.new()
	add_child(cam)
	var names := PP3DKit.SPEC.keys()
	for n in names:
		var k := PP3DKit.spawn(n)
		add_child(k)
		var h: float = PP3DKit.SPEC[n][0]
		cam.fov = 35.0
		# _A: camera on -Z looking toward +Z. Spawned pieces face -Z (SPEC yaw applied), so a
		# correct yaw shows the FRONT here (face / door side; bridge, dock and boat show an end).
		var d := maxf(h, 1.0) * 2.6
		cam.position = Vector3(0, h * 0.55, -d)
		cam.look_at(Vector3(0, h * 0.45, 0))
		await _snap(n + "_A")
		cam.position = Vector3(d * 0.7, h * 0.8, d * 0.7)
		cam.look_at(Vector3(0, h * 0.45, 0))
		await _snap(n + "_B")
		k.queue_free()
	get_tree().quit()


func _snap(name: String) -> void:
	for i in 4:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
