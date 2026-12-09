extends Node3D
## Z World test 2: Seabright street, the first 3D environment (DokeV x After the Wind, cel shaded).
## Street runs north (-Z); shopfronts line the west side, promenade + sea wall + beach to the east.
## Lighting presets: day (default) or dusk (`-- --dusk`). Scripted capture: `-- --demo`.
## Built from modular Tripo pieces (z/models/env/) so each block can become a streamed 128 m cell
## (see the World Bible streaming plan). Controls as z_test, plus Q = switch twin blades / greatsword.

var CAM_DIST := 9.0
var CAM_PITCH := deg_to_rad(30.0)
const CAM_FOV := 36.0
## combat roll-in (Black Desert-style): the camera tightens and drops when a fight starts
const FIGHT_DIST := 6.2
const FIGHT_PITCH := 21.0
const FIGHT_FOV := 41.0

var dusk := false
var _quit_at := -1.0
var zeke: ZZeke
var kit: ZKitFollow
var cam: Camera3D
var dummies: Array[ZDummy] = []
var _cam_target := Vector3.ZERO
var _cam_vel := Vector3.ZERO
var _cam_yaw := 0.0
var _fight := 0.0
var _shake := 0.0
var _hitstop := 0
var _blur_mat: ShaderMaterial
var _prev_screen := Vector2.ZERO
var _prev_point := Vector3.ZERO
var _demo := false
var _demo_t := 0.0
var _demo_i := 0
var _demo_events: Array = []
var _goto = null
var _role: Label
var _start := Vector3(-2.0, 0, 9.0)
## --shot=px,py,pz,tx,ty,tz : fixed beauty camera (environment stills); --nohud
var _shot := []
var _hud: CanvasLayer


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_demo = "--demo" in args
	dusk = "--dusk" in args
	for a in args:
		if a.begins_with("--cam-dist="):
			CAM_DIST = float(a.split("=")[1])
		elif a.begins_with("--quit-at="):
			_quit_at = float(a.split("=")[1])
		elif a.begins_with("--shot="):
			for v in a.split("=")[1].split(","):
				_shot.append(float(v))
		elif a.begins_with("--start="):
			var p := a.split("=")[1].split(",")
			_start = Vector3(float(p[0]), 0, float(p[1]))
	_setup_input()
	_build_lighting()
	_build_street()
	zeke = ZZeke.new()
	zeke.position = _start
	add_child(zeke)
	zeke.hit_landed.connect(_on_hit)
	for d in dummies:
		zeke.targets.append(d)
	kit = ZKitFollow.new()
	kit.position = _start + Vector3(-1.0, 0, 1.2)
	kit.target = zeke
	add_child(kit)
	_build_camera()
	_build_hud()
	_cam_target = zeke.global_position + Vector3.UP
	if _demo:
		_demo_events = _demo_script()


# --- lighting presets (World Bible: WORLD-art-direction.md) ---------------------------------

func _build_lighting() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	var sun := DirectionalLight3D.new()
	var fill := DirectionalLight3D.new()
	if not dusk:
		sm.sky_top_color = Color("2f7fe0")
		sm.sky_horizon_color = Color("bfe0f6")
		sm.ground_horizon_color = Color("d8e2ea")
		sm.ground_bottom_color = Color("6c7a88")
		sun.light_color = Color("fff1dc")
		sun.light_energy = 1.05
		sun.rotation = Vector3(deg_to_rad(-50.0), deg_to_rad(-35.0) + PI * 0.75, 0)
		fill.light_color = Color(0.6, 0.72, 1.0)
		fill.light_energy = 0.2
		env.ambient_light_energy = 0.42
		env.fog_light_color = Color("cfe0ee")
		env.fog_density = 0.0015
		env.tonemap_exposure = 0.9
		env.glow_intensity = 0.5
		env.glow_hdr_threshold = 1.0
	else:
		sm.sky_top_color = Color("3c4c94")
		sm.sky_horizon_color = Color("f6a877")
		sm.ground_horizon_color = Color("e89a7a")
		sm.ground_bottom_color = Color("3a3550")
		sm.sun_angle_max = 30.0
		sm.sun_curve = 0.08
		sun.light_color = Color("ffa860")
		sun.light_energy = 1.0
		sun.rotation = Vector3(deg_to_rad(-11.0), deg_to_rad(70.0) + PI * 0.5, 0)
		fill.light_color = Color("8a80c0")
		fill.light_energy = 0.45
		env.ambient_light_energy = 0.55
		env.ambient_light_color = Color("8a80c0")
		env.fog_light_color = Color("e8a58a")
		env.fog_density = 0.006
		env.tonemap_exposure = 1.05
		env.glow_intensity = 0.95
		env.glow_hdr_threshold = 0.85
	sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.75 if dusk else 0.9
	env.fog_enabled = true
	env.fog_sky_affect = 0.15
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_strength = 1.0
	env.glow_bloom = 0.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.05
	we.environment = env
	add_child(we)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.4
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	fill.rotation = Vector3(deg_to_rad(-25.0), deg_to_rad(140.0), 0)
	add_child(fill)


# --- the street -------------------------------------------------------------------------------

func _build_street() -> void:
	# ground: sidewalk / road / promenade bands, all one shader
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(26, 120)
	ground.mesh = pm
	ground.position = Vector3(-4.0, 0, -15)
	var gs := Shader.new()
	gs.code = GROUND_SHADER
	var gm := ShaderMaterial.new()
	gm.shader = gs
	ground.material_override = gm
	add_child(ground)
	_static_box(Vector3(-4.0, -0.5, -15), Vector3(26, 1, 120))
	# beach below the wall, then the sea
	var sand := MeshInstance3D.new()
	var sp := PlaneMesh.new()
	sp.size = Vector2(30, 140)
	sand.mesh = sp
	sand.position = Vector3(24.0, -1.75, -15)
	var sand_m := ShaderMaterial.new()
	var ss := Shader.new()
	ss.code = SAND_SHADER
	sand_m.shader = ss
	sand.material_override = sand_m
	add_child(sand)
	var sea := MeshInstance3D.new()
	var seap := PlaneMesh.new()
	seap.size = Vector2(300, 300)
	seap.subdivide_width = 1
	sea.mesh = seap
	sea.position = Vector3(180.0, -1.85, -15)
	var seam := ShaderMaterial.new()
	var sss := Shader.new()
	sss.code = SEA_SHADER
	seam.shader = sss
	seam.set_shader_parameter("dusk", 1.0 if dusk else 0.0)
	sea.material_override = seam
	add_child(sea)
	_static_box(Vector3(9.3, 1.0, -15), Vector3(0.6, 2.0, 120))  # can't walk off the wall
	# far headland silhouettes (cheap skyline mesh: the "beyond 5x5 cells" layer of the plan)
	var hill_m := StandardMaterial3D.new()
	hill_m.albedo_color = Color("6f8fa8") if not dusk else Color("6a5a86")
	hill_m.roughness = 1.0
	for h in [[Vector3(70, -2, -110), Vector3(80, 18, 30)], [Vector3(140, -2, -70), Vector3(60, 12, 40)], [Vector3(-30, -2, -120), Vector3(90, 30, 30)]]:
		var hill := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.5; sph.height = 1.0
		hill.mesh = sph
		hill.scale = h[1]
		hill.position = h[0]
		hill.material_override = hill_m
		add_child(hill)
	# sea wall: tiled modular segment, front faces the sea (+X)
	var probe := ZAssets.spawn("res://z/models/env/seawall.glb", 2.3, 0.0, 0.0, true)
	var pa := ZAssets.aabb(probe)
	var seg_len := pa.size.z
	probe.free()
	var wall_m := StandardMaterial3D.new()
	wall_m.albedo_color = Color("bfae94")
	wall_m.roughness = 1.0
	var cap_m := StandardMaterial3D.new()
	cap_m.albedo_color = Color("d9ccb6")
	cap_m.roughness = 1.0
	var base_m := StandardMaterial3D.new()
	base_m.albedo_color = Color("8f8676")
	base_m.roughness = 1.0
	var z := 30.0
	var si := 0
	while z > -75.0:
		if si % 3 == 0:
			# stair module only every third bay, so the stairs read as access points
			var w := ZAssets.spawn("res://z/models/env/seawall.glb", 2.3, 0.0, 0.0, true)
			w.position = Vector3(10.0, -1.75, z)
			add_child(w)
		else:
			# plain bay: retaining wall + parapet cap at the sea edge
			var x0 := 10.0 + pa.position.x
			var depth := pa.size.x * 0.55
			var wall := MeshInstance3D.new()
			var wb := BoxMesh.new()
			wb.size = Vector3(depth, 1.6, seg_len * 0.99)
			wall.mesh = wb
			wall.material_override = wall_m
			wall.position = Vector3(x0 + depth * 0.5, -1.75 + 0.8, z)
			add_child(wall)
			var cap := MeshInstance3D.new()
			var cb := BoxMesh.new()
			cb.size = Vector3(0.36, 0.42, seg_len * 0.99)
			cap.mesh = cb
			cap.material_override = cap_m
			cap.position = Vector3(x0 + depth - 0.18, 0.05, z)
			add_child(cap)
			# stone coursing: darker wet base band + pilasters so the bay reads as masonry
			var base := MeshInstance3D.new()
			var bb := BoxMesh.new()
			bb.size = Vector3(0.12, 0.45, seg_len * 0.99)
			base.mesh = bb
			base.material_override = base_m
			base.position = Vector3(x0 + depth + 0.04, -1.75 + 0.22, z)
			add_child(base)
			var n := 3
			for k in n:
				var pil := MeshInstance3D.new()
				var pb := BoxMesh.new()
				pb.size = Vector3(0.18, 1.55, 0.42)
				pil.mesh = pb
				pil.material_override = cap_m
				pil.position = Vector3(x0 + depth + 0.07, -1.75 + 0.78, z + (k - (n - 1) * 0.5) * seg_len / n)
				add_child(pil)
		z -= seg_len * 0.98
		si += 1
	# shopfronts along the west side, fronts facing the street (+X)
	var shops := [
		["shop_teal", 8.0, 12.0, 0.0], ["shop_ramen", 8.4, 3.5, 0.0], ["coffee", 7.2, -5.5, 0.0],
		["shop_teal", 8.0, -14.5, PI], ["shop_ramen", 8.4, -23.5, 0.0], ["shop_teal", 8.0, -32.5, 0.0],
		["shop_ramen", 8.4, -41.0, 0.0],
	]
	for s in shops:
		var path := "res://z/models/env/%s.glb" % s[0]
		var yaw := 0.0
		if s[0] == "coffee":
			path = "res://z/models/coffee_shop.glb"
			yaw = -PI * 0.5
		var b := ZAssets.spawn(path, s[1], yaw, 0.0, true)
		var a := ZAssets.aabb(b)
		b.position = Vector3(-7.4 - a.size.x * 0.5, 0, s[2])
		if s[3] != 0.0:
			b.scale.z = -1.0  # mirrored variant of the same module
		add_child(b)
		_static_box(b.position + Vector3(0, 2, 0), Vector3(a.size.x * 0.9, 4, a.size.z * 0.85))
	# promenade dressing: lamps, benches facing the sea, palms
	var lz := 14.0
	var li := 0
	while lz > -48.0:
		var lamp := ZAssets.spawn("res://z/models/env/lamp.glb", 3.6, 0.0, 0.0, true)
		lamp.position = Vector3(8.2, 0, lz)
		add_child(lamp)
		if dusk:
			var ol := OmniLight3D.new()
			ol.light_color = Color("ffb466")
			ol.light_energy = 2.2
			ol.omni_range = 9.0
			ol.position = Vector3(7.9, 3.25, lz)
			add_child(ol)
		if li % 2 == 0:
			var bench := ZAssets.spawn("res://z/models/env/bench.glb", 0.95, 0.0, 0.0, true)
			bench.position = Vector3(8.0, 0, lz - 3.8)
			add_child(bench)
		else:
			_palm(Vector3(7.0, 0, lz - 3.6))
		lz -= 8.0
		li += 1
	# sidewalk life: vending machines, fish crates, shop-side lanterns at dusk
	for v in [Vector3(-6.6, 0, 7.6), Vector3(-6.6, 0, -19.4), Vector3(-6.6, 0, -37.0)]:
		var vm := ZAssets.spawn("res://z/models/env/vending.glb", 1.85, 0.0, 0.0, true)
		vm.position = v
		add_child(vm)
		if dusk:
			var vl := OmniLight3D.new()
			vl.light_color = Color(0.75, 0.9, 1.0)
			vl.light_energy = 0.8
			vl.omni_range = 3.0
			vl.position = v + Vector3(0.7, 1.2, 0)
			add_child(vl)
	for c in [Vector3(-6.3, 0, 0.6), Vector3(-6.4, 0, -26.0)]:
		var cr := ZAssets.spawn("res://z/models/env/crates.glb", 1.2, 0.0, 0.0, true)
		cr.position = c
		add_child(cr)
	if dusk:
		for zz in [12.0, 3.5, -5.5, -14.5, -23.5, -32.5]:
			var sl := OmniLight3D.new()
			sl.light_color = Color("ffc070")
			sl.light_energy = 1.6
			sl.omni_range = 7.0
			sl.position = Vector3(-6.2, 2.6, zz)
			add_child(sl)
	# beach gate: landmark at the end of the promenade, facing back down the street
	var gate := ZAssets.spawn("res://z/models/env/gate.glb", 4.6, -PI * 0.5, 0.0, true)
	gate.position = Vector3(4.8, 0, -30.0)
	add_child(gate)
	# nanite practice posts on the promenade plaza (the tutorial fight spot)
	for p in [Vector3(3.6, 0, -6.0), Vector3(6.2, 0, -8.6), Vector3(3.2, 0, -11.0)]:
		var d := ZDummy.new()
		d.position = p
		add_child(d)
		dummies.append(d)


func _static_box(pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.position = pos
	body.add_child(cs)
	add_child(body)


func _palm(p: Vector3) -> void:
	# Tripo H3.1 palm (concept p2/palm.png); height and yaw vary so the row doesn't read as copies
	var h := 6.2 + fmod(absf(p.z) * 0.37, 1.4)
	var yaw := fmod(p.z * 1.7, TAU)
	var t := ZAssets.spawn("res://z/models/env/palm.glb", h, yaw, 0.05, true)
	t.position = p
	add_child(t)


# --- camera -----------------------------------------------------------------------------------

func _build_camera() -> void:
	cam = Camera3D.new()
	cam.fov = CAM_FOV
	cam.far = 400.0
	add_child(cam)
	var layer := CanvasLayer.new()
	layer.layer = 0
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blur_mat = ShaderMaterial.new()
	_blur_mat.shader = load("res://z/shaders/motion_blur.gdshader")
	rect.material = _blur_mat
	layer.add_child(rect)
	add_child(layer)


func _update_camera(dt: float) -> void:
	if _shot.size() == 6:
		cam.global_position = Vector3(_shot[0], _shot[1], _shot[2])
		cam.look_at(Vector3(_shot[3], _shot[4], _shot[5]), Vector3.UP)
		cam.fov = 40.0
		_blur_mat.set_shader_parameter("blur", Vector2.ZERO)
		return
	# engagement: blade out and a target close -> roll in
	var engaged := zeke.in_combat()
	_fight = move_toward(_fight, 1.0 if engaged else 0.0, dt * (1.6 if engaged else 0.7))
	var f := _fight * _fight * (3.0 - 2.0 * _fight)
	var look_ahead := zeke.velocity * Vector3(1, 0, 1) * 0.28 * (1.0 - f * 0.6)
	var focus := zeke.global_position + Vector3.UP * (1.0 - f * 0.1) + look_ahead
	var tgt := zeke.best_target()
	if tgt != null:
		focus = focus.lerp((zeke.global_position + tgt.global_position) * 0.5 + Vector3.UP, f * 0.35)
	var k := 6.0
	var acc := (focus - _cam_target) * k * k - _cam_vel * 2.0 * k
	_cam_vel += acc * dt
	_cam_target += _cam_vel * dt
	if _demo:
		_cam_yaw = sin(_demo_t * 0.12) * 0.18
	var yaw := _cam_yaw + f * 0.32
	zeke.cam_yaw = _cam_yaw
	var dist := lerpf(CAM_DIST, FIGHT_DIST, f)
	var pitch := lerpf(CAM_PITCH, deg_to_rad(FIGHT_PITCH), f)
	cam.fov = lerpf(CAM_FOV, FIGHT_FOV, f)
	var off := Vector3(0, sin(pitch), cos(pitch)) * dist
	off = off.rotated(Vector3.UP, yaw)
	_shake = maxf(0.0, _shake - dt * 3.5)
	var sh := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * _shake * 0.12
	cam.global_position = _cam_target + off + sh
	cam.look_at(_cam_target + sh * 0.5, Vector3.UP)
	cam.rotate_object_local(Vector3.FORWARD, f * 0.035)  # slight dutch roll in fights
	var vp := get_viewport().get_visible_rect().size
	var now := cam.unproject_position(_prev_point)
	var delta := (now - _prev_screen) / vp
	var b := (delta * 0.9).limit_length(0.012)
	_blur_mat.set_shader_parameter("blur", b)
	_prev_point = _cam_target
	_prev_screen = cam.unproject_position(_prev_point)


# --- HUD --------------------------------------------------------------------------------------

func _build_hud() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Inter", "Noto Sans", "DejaVu Sans", "sans-serif"])
	font.font_weight = 600
	var theme := Theme.new()
	theme.default_font = font
	var hud := CanvasLayer.new()
	hud.layer = 2
	_hud = hud
	hud.visible = not ("--nohud" in OS.get_cmdline_user_args())
	_role = Label.new()
	_role.text = "ZEKE  ·  Swordsman · Twin Blades"
	_role.position = Vector2(36, 28)
	_role.add_theme_font_size_override("font_size", 17)
	_role.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
	_role.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	_role.add_theme_constant_override("shadow_offset_y", 2)
	hud.add_child(_role)
	var sub := Label.new()
	sub.text = "Seabright · %s" % ("dusk" if dusk else "midday")
	sub.position = Vector2(38, 52)
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	sub.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.4))
	hud.add_child(sub)
	var hints := Label.new()
	hints.text = "WASD move  ·  Shift sprint  ·  J strike  ·  Q twin / greatsword  ·  Space roll  ·  F draw"
	var vs := get_viewport().get_visible_rect().size
	hints.position = Vector2(vs.x - 900, vs.y - 44)
	hints.size = Vector2(860, 30)
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hints.add_theme_font_size_override("font_size", 12)
	hints.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	hints.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	hud.add_child(hints)
	for c in hud.get_children():
		(c as Control).theme = theme
	add_child(hud)


# --- input ------------------------------------------------------------------------------------

func _setup_input() -> void:
	var keys := {
		"z_up": [KEY_W, KEY_UP], "z_down": [KEY_S, KEY_DOWN], "z_left": [KEY_A, KEY_LEFT],
		"z_right": [KEY_D, KEY_RIGHT], "z_sprint": [KEY_SHIFT], "z_attack": [KEY_J],
		"z_roll": [KEY_SPACE], "z_draw": [KEY_F], "z_mode": [KEY_Q],
	}
	for a in keys:
		if InputMap.has_action(a):
			continue
		InputMap.add_action(a)
		for kk in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = kk
			InputMap.action_add_event(a, e)
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("z_attack", mb)


func _unhandled_input(e: InputEvent) -> void:
	if _demo:
		return
	if e.is_action_pressed("z_attack"):
		zeke.attack()
	elif e.is_action_pressed("z_roll"):
		zeke.dodge()
	elif e.is_action_pressed("z_draw"):
		zeke.toggle_sword()
	elif e.is_action_pressed("z_mode"):
		zeke.switch_mode()


func _on_hit(pos: Vector3, power: float) -> void:
	var hit := false
	for d in dummies:
		if d.global_position.distance_to(Vector3(pos.x, 0, pos.z)) < 2.0:
			d.hit(zeke.global_position, power)
			hit = true
	if hit:
		_hitstop = 2 if power < 1.5 else 4
		_shake = 0.6 + power * 0.25


func _process(dt: float) -> void:
	if not _demo and _quit_at > 0.0:
		_demo_t += dt
		if _demo_t >= _quit_at:
			get_tree().quit()
	# hit-stop: freeze a few frames on contact
	if _hitstop > 0:
		_hitstop -= 1
		Engine.time_scale = 0.06
	else:
		Engine.time_scale = 1.0
	if _demo:
		_run_demo(dt)
	else:
		zeke.move_input = Input.get_vector("z_left", "z_right", "z_down", "z_up")
		zeke.sprint_held = Input.is_action_pressed("z_sprint")
	_role.text = "ZEKE  ·  Swordsman · %s" % ("Greatsword" if zeke.mode == "great" else "Twin Blades")
	_update_camera(dt)


# --- scripted capture -------------------------------------------------------------------------

func _demo_script() -> Array:
	var d1 := dummies[0].global_position
	var d2 := dummies[1].global_position
	var d3 := dummies[2].global_position
	return [
		[0.0, "move", Vector2.ZERO],
		[1.2, "goto", Vector3(-1.5, 0, 2.0)],
		[2.6, "goto", Vector3(0.5, 0, -2.0), true],
		[4.2, "goto", d1 + Vector3(-1.2, 0, 1.0)],
		[5.4, "face", d1],
		[5.5, "attack"],
		[6.6, "attack"], [7.2, "attack"], [7.9, "attack"],
		[9.6, "roll_dir", Vector2(0.4, 1)],
		[10.6, "goto", d2 + Vector3(-1.3, 0, 0.8)],
		[11.6, "face", d2],
		[11.8, "mode"],
		[13.4, "attack"], [14.3, "attack"], [15.3, "attack"],
		[17.4, "roll_dir", Vector2(-1, 0.2)],
		[18.2, "goto", d3 + Vector3(-1.2, 0, 0.6)],
		[19.2, "face", d3],
		[19.3, "mode"],
		[20.6, "attack"], [21.2, "attack"], [21.8, "attack"],
		[23.6, "draw"],
		[24.2, "goto", Vector3(1.5, 0, -22.0), true],
		[29.0, "move", Vector2.ZERO],
		[31.0, "quit"],
	]


func _run_demo(dt: float) -> void:
	_demo_t += dt
	if _quit_at > 0.0 and _demo_t >= _quit_at:
		get_tree().quit()
	if _goto != null:
		var to: Vector3 = _goto - zeke.global_position
		to.y = 0.0
		if to.length() < 0.5:
			_goto = null
			zeke.move_input = Vector2.ZERO
			zeke.sprint_held = false
		else:
			var d := to.normalized().rotated(Vector3.UP, -_cam_yaw)
			zeke.move_input = Vector2(d.x, -d.z)
	while _demo_i < _demo_events.size() and _demo_events[_demo_i][0] <= _demo_t:
		var ev: Array = _demo_events[_demo_i]
		_demo_i += 1
		match ev[1]:
			"move":
				_goto = null
				zeke.move_input = ev[2]
			"goto":
				_goto = ev[2]
				zeke.sprint_held = ev.size() > 3 and ev[3]
			"face":
				zeke.face_point(ev[2])
			"attack": zeke.attack()
			"draw": zeke.toggle_sword()
			"mode": zeke.switch_mode()
			"roll_dir":
				zeke.move_input = ev[2]
				zeke.dodge()
				zeke.move_input = Vector2.ZERO
			"quit": get_tree().quit()


const GROUND_SHADER := """
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
float h(vec2 p){ return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float n(vec2 p){ vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(h(i),h(i+vec2(1,0)),f.x), mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x), f.y); }
varying vec3 wp;
void vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment(){
	vec2 p = wp.xz;
	float x = p.x;
	// sidewalk (x < -5): warm square slabs
	vec2 t1 = p / vec2(1.2, 1.2);
	vec2 g1 = abs(fract(t1) - 0.5);
	vec3 walk = vec3(0.62, 0.56, 0.5) - h(floor(t1)) * 0.05;
	walk *= mix(1.0, 0.86, smoothstep(0.46, 0.5, max(g1.x, g1.y)));
	// road: cool asphalt, dashed centre line, crosswalk
	vec3 road = vec3(0.3, 0.32, 0.37) + (n(p * 2.0) - 0.5) * 0.03;
	float dash = step(0.5, fract(p.y / 4.0)) * (1.0 - smoothstep(0.06, 0.09, abs(x + 2.0)));
	road = mix(road, vec3(0.92, 0.88, 0.7), dash);
	float cw = step(abs(p.y - 4.0), 1.6) * step(0.5, fract(x / 0.9)) * step(-4.7, x) * step(x, 0.7);
	road = mix(road, vec3(0.92, 0.92, 0.9), cw);
	float curb = 1.0 - smoothstep(0.0, 0.18, abs(x + 5.0)) ;
	float curb2 = 1.0 - smoothstep(0.0, 0.18, abs(x - 1.0));
	// promenade (x > 1): pale crazy-paving stone
	vec2 t3 = p / 0.9 + vec2(n(p * 0.7) * 0.6);
	vec2 g3 = abs(fract(t3) - 0.5);
	vec3 prom = vec3(0.64, 0.6, 0.55) - h(floor(t3)) * 0.07;
	prom *= mix(1.0, 0.84, smoothstep(0.45, 0.5, max(g3.x, g3.y)));
	vec3 c = x < -5.0 ? walk : (x < 1.0 ? road : prom);
	c = mix(c, vec3(0.88, 0.86, 0.82), max(curb, curb2) * 0.8);
	ALBEDO = c;
	ROUGHNESS = 0.95;
}
"""

const SAND_SHADER := """
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
varying vec3 wp;
void vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment(){
	float wet = smoothstep(26.0, 36.0, wp.x);
	vec3 dry = vec3(0.92, 0.84, 0.68);
	vec3 damp = vec3(0.72, 0.64, 0.52);
	ALBEDO = mix(dry, damp, wet) + sin(wp.x * 1.7 + sin(wp.z * 0.3) * 2.0) * 0.012;
	ROUGHNESS = 1.0;
}
"""

const SEA_SHADER := """
shader_type spatial;
render_mode specular_schlick_ggx, cull_disabled;
uniform float dusk = 0.0;
varying vec3 wp;
void vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment(){
	vec2 uv = wp.xz * 0.35;
	float w = sin(uv.x * 1.3 + TIME * 0.8) * 0.5 + sin(uv.y * 2.1 - TIME * 1.1) * 0.5;
	float shore = smoothstep(42.0, 30.0, wp.x);
	vec3 deep = mix(vec3(0.08, 0.38, 0.6), vec3(0.22, 0.24, 0.48), dusk);
	vec3 shallow = mix(vec3(0.26, 0.74, 0.78), vec3(0.85, 0.5, 0.5), dusk);
	vec3 c = mix(deep, shallow, shore * 0.8 + 0.1 * w);
	float foam = smoothstep(0.82, 0.95, sin(wp.x * 0.9 - TIME * 1.2 + sin(wp.z * 0.2)) ) * smoothstep(48.0, 32.0, wp.x);
	c = mix(c, vec3(1.0), foam * 0.7);
	ALBEDO = c;
	ROUGHNESS = 0.12;
	METALLIC = 0.05;
	NORMAL_MAP = normalize(vec3(0.5 + 0.05 * w, 0.5 + 0.05 * cos(uv.x + TIME), 1.0));
}
"""
