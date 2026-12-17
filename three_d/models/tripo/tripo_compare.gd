extends Node3D
## Tripo test: procedural hero vs Tripo P2 hero, plus the Tripo H3.1 Suiren gatehouse.
## Loads the GLBs at runtime (no import step). Saves stills to user arg --out=<dir>.

var out_dir := "/tmp/tripo/shots"
var cam: Camera3D
var hero_t: Node3D
var gate: Node3D


func _load_glb(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(ProjectSettings.globalize_path(path), st)
	if err != OK:
		push_error("glb load failed %s" % path)
		return Node3D.new()
	return doc.generate_scene(st)


func _soften(n: Node) -> void:
	# matte the scanned textures so they sit with the toon world (no plastic spec)
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m is BaseMaterial3D:
				var b: BaseMaterial3D = m.duplicate()
				b.roughness = 1.0
				b.metallic = 0.0
				b.metallic_specular = 0.1
				b.rim_enabled = true
				b.rim = 0.25
				b.rim_tint = 0.6
				mi.set_surface_override_material(i, b)
	for c in n.get_children():
		_soften(c)


func _aabb(n: Node, xf: Transform3D, acc: Array) -> void:
	if n is MeshInstance3D:
		var a: AABB = (xf * (n as Node3D).transform) * (n as MeshInstance3D).get_aabb()
		acc[0] = a if acc[0] == null else (acc[0] as AABB).merge(a)
	if n is Node3D:
		for c in n.get_children():
			_aabb(c, xf * (n as Node3D).transform, acc)


func _fit(n: Node3D, height: float) -> void:
	var acc := [null]
	_aabb(n, Transform3D.IDENTITY, acc)
	var a: AABB = acc[0]
	var s := height / a.size.y
	n.scale = Vector3.ONE * s
	n.position.y = -a.position.y * s


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("9fc3ea")
	sm.sky_horizon_color = Color("f1dde6")
	sm.ground_horizon_color = Color("e9dbe4")
	sm.ground_bottom_color = Color("b9c9a8")
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.glow_enabled = true
	e.glow_intensity = 0.35
	e.glow_hdr_threshold = 0.85
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	e.adjustment_enabled = true
	e.adjustment_brightness = 1.03
	e.adjustment_contrast = 0.96
	e.adjustment_saturation = 0.92
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffe6c4")
	sun.light_energy = 0.95
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.6
	sun.directional_shadow_max_distance = 30.0
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	ground.mesh = pm
	ground.material_override = PP3DToon.wmat(Color("a8d48e"), 0.0)
	add_child(ground)

	var hero := PP3DHero.new()
	hero.position = Vector3(-0.7, 0, 0)
	hero.rotation.y = PI + 0.35
	add_child(hero)
	hero_t = _load_glb("res://three_d/models/tripo/hero_tripo_p2.glb")
	add_child(hero_t)
	_soften(hero_t)
	_fit(hero_t, 1.7)
	hero_t.position.x = 0.7
	hero_t.rotation.y = -0.35 - PI * 0.5
	hero_t.position.y -= 0.03  # sink the floor plate Tripo baked from the concept shadow

	gate = _load_glb("res://three_d/models/tripo/gate_tripo_h31.glb")
	add_child(gate)
	_soften(gate)
	_fit(gate, 7.5)
	gate.position += Vector3(0, 0, -40)

	cam = Camera3D.new()
	cam.fov = 30.0
	add_child(cam)
	_shoot()


func _snap(name: String) -> void:
	for i in 6:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))


func _shoot() -> void:
	cam.position = Vector3(0, 1.25, 4.6)
	cam.look_at(Vector3(0, 0.9, 0))
	await _snap("hero_front")
	cam.position = Vector3(3.2, 1.6, 3.2)
	cam.look_at(Vector3(0, 0.85, 0))
	await _snap("hero_three_quarter")
	# gameplay framing (slice1 camera angle)
	cam.fov = 38.0
	cam.position = Vector3(0, 14.0, 9.4) * 0.55
	cam.look_at(Vector3(0, 0.6, 0))
	await _snap("hero_game_cam")
	cam.fov = 40.0
	cam.position = Vector3(9, 5, -26)
	cam.look_at(Vector3(0, 3.2, -40))
	await _snap("gate_three_quarter")
	cam.position = Vector3(0, 3.5, -23)
	cam.look_at(Vector3(0, 3.5, -40))
	await _snap("gate_front")
	get_tree().quit()
