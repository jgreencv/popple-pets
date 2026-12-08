extends Node3D
## Z World exit test 1: Zeke in a lit beach-plaza test space.
## Walk / run, nanite sword drawn from the rings, 3-hit combo, dodge roll, Fox Kit at heel,
## pulled-back Kurtzpel-style camera with smooth motion blur.
## Controls: WASD move, Shift run, J or left mouse strike (first press draws the blade),
## Space roll, F draw / sheathe. Run with `-- --demo` for the scripted capture.

var CAM_DIST := 9.0
var CAM_PITCH := deg_to_rad(33.0)
const CAM_FOV := 36.0
var _quit_at := -1.0

var zeke: ZZeke
var kit: ZKitFollow
var cam: Camera3D
var dummies: Array[ZDummy] = []
var _cam_target := Vector3.ZERO
var _cam_vel := Vector3.ZERO
var _cam_yaw := 0.0
var _blur_mat: ShaderMaterial
var _prev_screen := Vector2.ZERO
var _prev_point := Vector3.ZERO
var _demo := false
var _demo_t := 0.0
var _demo_i := 0
var _demo_events: Array = []
var _goto = null


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_demo = "--demo" in args
	for a in args:
		if a.begins_with("--cam-dist="):
			CAM_DIST = float(a.split("=")[1])
		elif a.begins_with("--quit-at="):
			_quit_at = float(a.split("=")[1])
	_setup_input()
	_build_world()
	zeke = ZZeke.new()
	zeke.position = Vector3(0, 0, 5)
	add_child(zeke)
	zeke.hit_landed.connect(_on_hit)
	for d in dummies:
		zeke.targets.append(d)
	kit = ZKitFollow.new()
	kit.position = Vector3(-1.0, 0, 6.2)
	kit.target = zeke
	add_child(kit)
	_build_camera()
	_build_hud()
	_cam_target = zeke.global_position + Vector3.UP
	if _demo:
		_demo_events = _demo_script()


# --- world ------------------------------------------------------------------------------------

func _build_world() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.36, 0.55, 0.85)
	sm.sky_horizon_color = Color(0.98, 0.82, 0.68)
	sm.ground_horizon_color = Color(0.95, 0.8, 0.68)
	sm.ground_bottom_color = Color(0.42, 0.38, 0.4)
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.ambient_light_sky_contribution = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_strength = 1.0
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.06
	env.adjustment_contrast = 1.04
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.88, 0.74)
	sun.light_energy = 1.35
	sun.rotation = Vector3(deg_to_rad(-36.0), deg_to_rad(38.0), 0)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 45.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.62, 0.72, 1.0)
	fill.light_energy = 0.25
	fill.rotation = Vector3(deg_to_rad(-25.0), deg_to_rad(-140.0), 0)
	add_child(fill)
	# ground: warm plaza stone with soft tile seams, sand beyond
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	ground.mesh = pm
	var gs := Shader.new()
	gs.code = GROUND_SHADER
	var gm := ShaderMaterial.new()
	gm.shader = gs
	ground.material_override = gm
	add_child(ground)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(120, 1, 120)
	cs.shape = bs
	cs.position.y = -0.5
	body.add_child(cs)
	add_child(body)
	# sea to the north, beyond a low sea wall
	var sea := MeshInstance3D.new()
	var sp := PlaneMesh.new()
	sp.size = Vector2(200, 80)
	sea.mesh = sp
	sea.position = Vector3(0, -0.6, -58)
	var ss := Shader.new()
	ss.code = SEA_SHADER
	var smat := ShaderMaterial.new()
	smat.shader = ss
	sea.material_override = smat
	add_child(sea)
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.93, 0.88, 0.8)
	wall_mat.roughness = 0.95
	_box(Vector3(0, 0.35, -17.5), Vector3(60, 0.7, 0.6), wall_mat)
	var rail := StandardMaterial3D.new()
	rail.albedo_color = Color(0.2, 0.28, 0.42)
	rail.roughness = 0.6
	_box(Vector3(0, 0.78, -17.5), Vector3(60, 0.08, 0.12), rail)
	# the coffee shop (Tripo test building) + plaza dressing
	var shop := ZAssets.spawn("res://z/models/coffee_shop.glb", 6.8, deg_to_rad(28.0))
	shop.position = Vector3(-8.5, 0, -8.0)
	add_child(shop)
	_static_box(Vector3(-8.5, 1.5, -8.0), Vector3(7.0, 3.0, 7.0))
	for p in [Vector3(-3.5, 0, -12.5), Vector3(4.5, 0, -12.5), Vector3(9.0, 0, -4.0), Vector3(-4.5, 0, 6.0), Vector3(6.5, 0, 6.5)]:
		_lamp(p)
	for p in [Vector3(11.0, 0, -11.0), Vector3(-14.0, 0, 2.0), Vector3(13.0, 0, 5.0)]:
		_palm(p)
	var crate := StandardMaterial3D.new()
	crate.albedo_color = Color(0.62, 0.45, 0.3)
	crate.roughness = 0.9
	for p in [Vector3(-4.6, 0.35, -6.2), Vector3(-4.0, 0.35, -5.3), Vector3(-4.3, 1.05, -5.8)]:
		_box(p, Vector3(0.7, 0.7, 0.7), crate)
	var bench := StandardMaterial3D.new()
	bench.albedo_color = Color(0.36, 0.5, 0.66)
	for p in [Vector3(6.0, 0.25, -14.5), Vector3(-1.0, 0.25, -14.5)]:
		_box(p, Vector3(2.2, 0.5, 0.6), bench)
	# training ring: nanite practice posts on a pale stone circle
	var ring := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 4.6; rm.bottom_radius = 4.6; rm.height = 0.04
	ring.mesh = rm
	ring.position = Vector3(1.5, 0.02, -4.0)
	var ringm := StandardMaterial3D.new()
	ringm.albedo_color = Color(0.74, 0.71, 0.66)
	ringm.roughness = 0.95
	ring.material_override = ringm
	add_child(ring)
	for p in [Vector3(-0.6, 0, -2.6), Vector3(3.2, 0, -3.2), Vector3(1.2, 0, -6.4)]:
		var d := ZDummy.new()
		d.position = p
		add_child(d)
		dummies.append(d)


func _box(pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.position = pos
	m.material_override = mat
	add_child(m)
	return m


func _static_box(pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.position = pos
	body.add_child(cs)
	add_child(body)


func _lamp(p: Vector3) -> void:
	var pole := StandardMaterial3D.new()
	pole.albedo_color = Color(0.16, 0.2, 0.3)
	pole.roughness = 0.5
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.05; c.bottom_radius = 0.08; c.height = 3.2
	m.mesh = c
	m.position = p + Vector3(0, 1.6, 0)
	m.material_override = pole
	add_child(m)
	var bulb := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.18; s.height = 0.36
	bulb.mesh = s
	bulb.position = p + Vector3(0, 3.3, 0)
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(1, 0.9, 0.7)
	bm.emission_enabled = true
	bm.emission = Color(1.0, 0.85, 0.6)
	bm.emission_energy_multiplier = 2.5
	bulb.material_override = bm
	add_child(bulb)


func _palm(p: Vector3) -> void:
	var trunk := StandardMaterial3D.new()
	trunk.albedo_color = Color(0.55, 0.42, 0.3)
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color(0.32, 0.62, 0.38)
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	var h := 5.5
	for i in 6:
		var seg := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.16 - i * 0.012; c.bottom_radius = 0.2 - i * 0.012; c.height = h / 6.0
		seg.mesh = c
		seg.position = p + Vector3(sin(i * 0.35) * 0.25 * i * 0.3, h / 12.0 + i * h / 6.0, 0)
		seg.material_override = trunk
		add_child(seg)
	var top := p + Vector3(0.45, h, 0)
	for k in 7:
		var f := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(2.4, 0.04, 0.5)
		f.mesh = b
		var yaw := k * TAU / 7.0
		f.position = top + Vector3(cos(yaw), -0.25, -sin(yaw)) * 1.0
		f.rotation = Vector3(0, yaw, -0.45)
		f.material_override = leaf
		add_child(f)


# --- camera -----------------------------------------------------------------------------------

func _build_camera() -> void:
	cam = Camera3D.new()
	cam.fov = CAM_FOV
	cam.far = 300.0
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
	var look_ahead := zeke.velocity * Vector3(1, 0, 1) * 0.28
	var want := zeke.global_position + Vector3.UP * 1.0 + look_ahead
	# critically damped follow
	var k := 6.0
	var acc := (want - _cam_target) * k * k - _cam_vel * 2.0 * k
	_cam_vel += acc * dt
	_cam_target += _cam_vel * dt
	if _demo:
		_cam_yaw = sin(_demo_t * 0.12) * 0.22
	zeke.cam_yaw = _cam_yaw
	var off := Vector3(0, sin(CAM_PITCH), cos(CAM_PITCH)) * CAM_DIST
	off = off.rotated(Vector3.UP, _cam_yaw)
	cam.global_position = _cam_target + off
	cam.look_at(_cam_target, Vector3.UP)
	# motion blur from how a fixed world point slid across the screen this frame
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
	var role := Label.new()
	role.text = "ZEKE  ·  Swordsman"
	role.position = Vector2(36, 28)
	role.add_theme_font_size_override("font_size", 26)
	role.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
	role.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	role.add_theme_constant_override("shadow_offset_y", 2)
	hud.add_child(role)
	var sub := Label.new()
	sub.text = "Enzo Industries · last week on the job"
	sub.position = Vector2(38, 62)
	sub.add_theme_font_size_override("font_size", 16)
	sub.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	sub.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.4))
	hud.add_child(sub)
	var hints := Label.new()
	hints.text = "WASD move   ·   Shift run   ·   J strike   ·   Space roll   ·   F draw"
	hints.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hints.position = Vector2(-760, -56)
	hints.size = Vector2(720, 30)
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hints.add_theme_font_size_override("font_size", 17)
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
		"z_roll": [KEY_SPACE], "z_draw": [KEY_F],
	}
	for a in keys:
		if InputMap.has_action(a):
			continue
		InputMap.add_action(a)
		for k in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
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


func _on_hit(pos: Vector3, power: float) -> void:
	for d in dummies:
		if d.global_position.distance_to(Vector3(pos.x, 0, pos.z)) < 1.9:
			d.hit(zeke.global_position, power)


func _process(dt: float) -> void:
	if _demo:
		_run_demo(dt)
	else:
		zeke.move_input = Input.get_vector("z_left", "z_right", "z_down", "z_up")
		zeke.sprint_held = Input.is_action_pressed("z_sprint")
	_update_camera(dt)


# --- scripted capture -------------------------------------------------------------------------

## [time, kind, value]: kind = move (Vector2), sprint (bool), attack, roll, draw, quit
func _demo_script() -> Array:
	var d1 := dummies[0].global_position
	var d2 := dummies[1].global_position
	var d3 := dummies[2].global_position
	return [
		[0.0, "move", Vector2.ZERO],
		[1.4, "goto", Vector3(3.5, 0, 1.0)],
		[3.2, "goto", Vector3(-4.0, 0, -1.5), true],
		[5.6, "goto", d1 + Vector3(-0.4, 0, 1.4)],
		[7.0, "face", d1],
		[7.2, "attack"],
		[8.2, "attack"], [8.7, "attack"],
		[10.4, "roll_dir", Vector2(1, 0.15)],
		[11.4, "goto", d2 + Vector3(-1.3, 0, 0.5)],
		[12.4, "face", d2],
		[12.5, "attack"], [12.9, "attack"], [13.5, "attack"],
		[15.2, "roll_dir", Vector2(-0.3, 1)],
		[16.2, "goto", d3 + Vector3(0.2, 0, 1.4), true],
		[17.4, "face", d3],
		[17.5, "attack"], [17.9, "attack"], [18.5, "attack"],
		[20.4, "goto", Vector3(5.0, 0, 3.5), true],
		[22.2, "draw"],
		[22.6, "goto", Vector3(1.0, 0, 6.0)],
		[25.0, "move", Vector2.ZERO],
		[27.0, "quit"],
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
			"sprint": zeke.sprint_held = ev[2]
			"attack": zeke.attack()
			"draw": zeke.toggle_sword()
			"roll_dir":
				zeke.move_input = ev[2]
				zeke.dodge()
				zeke.move_input = Vector2.ZERO
			"quit": get_tree().quit()


const GROUND_SHADER := """
shader_type spatial;
render_mode diffuse_burley, specular_disabled;
float h(vec2 p){ return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float n(vec2 p){ vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(h(i),h(i+vec2(1,0)),f.x), mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x), f.y); }
varying vec3 wp;
void vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment(){
	vec2 p = wp.xz;
	vec2 tile = p / 1.6;
	vec2 g = abs(fract(tile) - 0.5);
	float seam = smoothstep(0.47, 0.5, max(g.x, g.y));
	float var_ = h(floor(tile)) * 0.07;
	vec3 stone = vec3(0.66, 0.6, 0.53) - var_ + (n(p * 3.0) - 0.5) * 0.05;
	stone = mix(stone, stone * 0.8, seam);
	vec3 sand = vec3(0.78, 0.7, 0.56) + (n(p * 1.5) - 0.5) * 0.06;
	float plaza = smoothstep(26.0, 22.0, length(p - vec2(0.0, -2.0)));
	ALBEDO = mix(sand, stone, plaza);
	ROUGHNESS = 0.95;
}
"""

const SEA_SHADER := """
shader_type spatial;
render_mode specular_schlick_ggx;
void fragment(){
	vec2 uv = UV * 40.0;
	float w = sin(uv.x * 1.3 + TIME * 0.8) * 0.5 + sin(uv.y * 2.1 - TIME * 1.1) * 0.5;
	ALBEDO = mix(vec3(0.09, 0.42, 0.62), vec3(0.2, 0.62, 0.74), 0.5 + 0.2 * w);
	ROUGHNESS = 0.18;
	METALLIC = 0.1;
	NORMAL_MAP = normalize(vec3(0.5 + 0.06 * w, 0.5 + 0.06 * cos(uv.x + TIME), 1.0));
}
"""
