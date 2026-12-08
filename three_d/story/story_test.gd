extends Node3D
## Story presentation test (3D): M1.7 fox gift on the Suiren docks.
## (A) cutscene grammar: establishing push-in, over-the-shoulder two-shot, close-ups,
##     letterbox, mood-light shift on the emotional line, typed dialogue, Spark glitch.
## (B) obtain beat: low 3/4 close, item raised overhead, light burst + rays + sparkles,
##     a beat of stillness, "Fox Kit joined you" banner, camera returns.
## Run: open three_d/story/story_test.tscn, F6. Lines advance with Enter/Space.
## Capture: `-- --demo` plays hands-free (~30 s) and quits at the end.

const T = preload("res://three_d/models/toon.gd")
const Director = preload("res://three_d/story/director.gd")
const StoryUI = preload("res://three_d/story/story_ui.gd")
const RAYS = preload("res://three_d/story/rays.gdshader")
const WATER = preload("res://three_d/story/water.gdshader")

# Suiren palette (bible, pushed lighter): lilac roofs, cream walls, canal blue, red Lily-Arch Bridge.
const C_WOOD := Color("c9a27c")
const C_WOOD_B := Color("bb9471")
const C_WOOD_DARK := Color("8a6a55")
const C_STONE := Color("d8cfc0")
const C_STONE_B := Color("c6bcae")
const C_WALL := Color("f3e7d3")
const C_ROOF := Color("b7a3cf")
const C_ROOF_B := Color("a693c4")
const C_BRIDGE := Color("d66e63")
const C_HILL := Color("a9b79f")
const C_LANTERN := Color("ffe2b0")

# Suzu (Sagiri heron-folk, Popple-world form): lilac-white hair, slate-blue wrap coat,
# grey-lilac feather cloak, ochre sash, gold glasses. Recolour map over PP3DHero.
const SUZU_RECOLOR := {
	"c9655f": "b8afc9",  # cape -> grey-lilac feather cloak
	"efd9bd": "eee8f2",  # cape lining
	"f7ecd6": "7a8fb0",  # tunic -> slate-blue wrap coat
	"9a7aa6": "b4abbf",  # trousers -> grey-lilac leg wraps
	"bb8f5e": "a4805e",  # boots -> wooden sandals
	"94704c": "86684e",
	"5cbcb0": "e2b24f",  # sash -> ochre
	"6a5050": "e9e2ef",  # hair -> lilac-white
}

const H_POS := Vector3(-0.62, 0, -2.0)
const S_POS := Vector3(0.66, 0, -2.12)

var demo := false
var cam: Camera3D
var dir: Node
var ui: CanvasLayer
var sun: DirectionalLight3D
var rim: DirectionalLight3D
var sky: ProceduralSkyMaterial
var water_mat: ShaderMaterial
var hero: Node3D  # PP3DKitHero (PP3DKit.USE_KIT) or PP3DHero
var suzu: PP3DHero  # stays procedural: the recolour map only works on the toon greybox
var fox: Node3D  # PP3DKitPopple or PP3DPopple
var rays: MeshInstance3D
var rays_mat: ShaderMaterial
var sparks: CPUParticles3D
var sparks_loop: CPUParticles3D


func _ready() -> void:
	demo = "--demo" in OS.get_cmdline_user_args()
	_env()
	_build_set()
	_cast()
	dir = Director.new(cam)
	add_child(dir)
	ui = StoryUI.new()
	ui.auto = demo
	add_child(ui)
	_fx()
	_play()


# ================================================================ environment
func _env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var s := Sky.new()
	sky = ProceduralSkyMaterial.new()
	# Suiren dusk: periwinkle top, peach horizon
	sky.sky_top_color = Color("93a8d8")
	sky.sky_horizon_color = Color("f5cdb4")
	sky.ground_horizon_color = Color("ecd2c4")
	sky.ground_bottom_color = Color("a9b4c8")
	sky.sun_angle_max = 20.0
	s.sky_material = sky
	env.background_mode = Environment.BG_SKY
	env.sky = s
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_strength = 0.9
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = true
	env.adjustment_brightness = 0.98
	env.adjustment_contrast = 1.04
	env.adjustment_saturation = 0.96
	env.fog_enabled = false  # GL Compatibility fog washes the frame out
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color("ffd2a6")
	sun.light_energy = 1.0
	sun.rotation_degrees = Vector3(-26, 28, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30.0
	sun.shadow_blur = 1.6
	sun.shadow_opacity = 0.75
	add_child(sun)
	# cool rim from behind the pair; off until the emotional line
	rim = DirectionalLight3D.new()
	rim.light_color = Color("bcd0ff")
	rim.light_energy = 0.0
	rim.rotation_degrees = Vector3(-14, 200, 0)
	add_child(rim)
	cam = Camera3D.new()
	cam.fov = 38.0
	cam.near = 0.03
	cam.far = 260.0
	add_child(cam)
	cam.make_current()


func _add(parent: Node3D, mesh: Mesh, color: Color, pos := Vector3.ZERO, scl := Vector3.ONE,
		rot := Vector3.ZERO, rim_s := 0.25) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = T.wmat(color, rim_s)
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _glow_mat(c: Color, e := 1.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r * e, c.g * e, c.b * e)
	return m


# ================================================================ Suiren dock set
func _build_set() -> void:
	var setn := Node3D.new()
	setn.name = "Set"
	add_child(setn)
	# canal water
	var wp := PlaneMesh.new()
	wp.size = Vector2(240, 240)
	var water := MeshInstance3D.new()
	water.mesh = wp
	water_mat = ShaderMaterial.new()
	water_mat.shader = WATER
	water.material_override = water_mat
	water_mat.set_shader_parameter("deep", Color("7a95c0"))
	water_mat.set_shader_parameter("shallow", Color("aec4dc"))
	water.position = Vector3(0, -0.5, -30)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	setn.add_child(water)
	# pier planks (cross boards, two tones) + stringers + piles
	var z := 4.6
	var i := 0
	while z > -14.0:
		var c := C_WOOD if i % 2 == 0 else C_WOOD_B
		_add(setn, T.box(Vector3(3.2, 0.09, 0.27)), c, Vector3(0.02 * sin(i * 1.7), -0.045, z),
			Vector3.ONE, Vector3(0, 0.006 * sin(i * 2.3), 0))
		z -= 0.3
		i += 1
	for sx in [-1.0, 1.0]:
		_add(setn, T.box(Vector3(0.14, 0.16, 18.8)), C_WOOD_DARK, Vector3(1.5 * sx, -0.17, -4.7))
		var pz := 4.0
		while pz > -14.0:
			_add(setn, T.cyl(0.09, 0.1, 1.1, 8), C_WOOD_DARK, Vector3(1.52 * sx, -0.6, pz))
			pz -= 3.0
	# side walkway to the left quay
	for k in 8:
		_add(setn, T.box(Vector3(0.27, 0.09, 2.2)), C_WOOD if k % 2 == 0 else C_WOOD_B,
			Vector3(-1.75 - k * 0.3, -0.045, 3.6))
	# stone quays both banks
	_add(setn, T.box(Vector3(26, 1.0, 60)), C_STONE, Vector3(-17.8, -0.4, -12))
	_add(setn, T.box(Vector3(26, 1.0, 60)), C_STONE, Vector3(20.5, -0.4, -12))
	_add(setn, T.box(Vector3(0.3, 0.12, 60)), C_STONE_B, Vector3(-4.85, 0.16, -12))
	_add(setn, T.box(Vector3(0.3, 0.12, 60)), C_STONE_B, Vector3(7.6, 0.16, -12))
	# lantern posts along the pier
	for lz in [3.6, -4.8, -9.2, -13.6]:
		for sx in [-1.0, 1.0]:
			_lantern(setn, Vector3(1.42 * sx, 0, lz))
	# houses on both banks: cream walls, lilac roofs, a timber band
	var houses := [
		[Vector3(-7.2, 0.1, 1.0), Vector3(3.0, 2.6, 3.6), 0.0],
		[Vector3(-7.6, 0.1, -4.6), Vector3(3.4, 3.4, 4.2), 0.0],
		[Vector3(-7.0, 0.1, -10.5), Vector3(2.8, 2.4, 3.4), 0.0],
		[Vector3(-8.0, 0.1, -16.0), Vector3(3.6, 3.0, 4.0), 0.0],
		[Vector3(10.2, 0.1, 0.0), Vector3(3.2, 2.8, 3.8), 0.0],
		[Vector3(10.6, 0.1, -6.2), Vector3(3.6, 3.6, 4.4), 0.0],
		[Vector3(10.0, 0.1, -12.4), Vector3(3.0, 2.6, 3.6), 0.0],
		[Vector3(11.0, 0.1, -18.0), Vector3(3.8, 3.2, 4.2), 0.0],
	]
	for hi in houses.size():
		var h: Array = houses[hi]
		_house(setn, h[0], h[1], C_ROOF if hi % 2 == 0 else C_ROOF_B)
	# Lily-Arch Bridge far down the canal
	var br := Node3D.new()
	br.position = Vector3(1.3, -0.5, -27.0)
	setn.add_child(br)
	_add(br, T.torus(5.4, 6.0), C_BRIDGE, Vector3(0, -2.2, 0), Vector3(1.0, 1.0, 0.55), Vector3(PI * 0.5, 0, 0))
	_add(br, T.box(Vector3(12.0, 0.18, 1.3)), C_BRIDGE, Vector3(0, 3.8, 0))
	for bx in [-5.5, -3.0, -0.5, 2.0, 4.5]:
		_add(br, T.box(Vector3(0.12, 0.6, 0.12)), C_BRIDGE, Vector3(bx, 4.2, 0.55))
	_add(br, T.box(Vector3(12.0, 0.1, 0.12)), C_BRIDGE, Vector3(0, 4.5, 0.55))
	# far hills for depth (no fog)
	for hp in [Vector3(-30, -6, -70), Vector3(4, -9, -85), Vector3(36, -7, -72), Vector3(-60, -10, -40)]:
		_add(setn, T.sphere(18.0), C_HILL, hp, Vector3(1.6, 0.7, 1.0))
	# a moored skiff by the pier
	var boat := Node3D.new()
	boat.position = Vector3(2.6, -0.42, -6.5)
	boat.rotation.y = 0.08
	setn.add_child(boat)
	_add(boat, T.box(Vector3(0.9, 0.3, 3.0)), C_WOOD_DARK, Vector3(0, 0.1, 0))
	_add(boat, T.prism(Vector3(0.9, 0.3, 0.6)), C_WOOD_DARK, Vector3(0, 0.1, -1.75), Vector3.ONE, Vector3(-PI * 0.5, 0, 0))
	_add(boat, T.box(Vector3(0.7, 0.05, 2.6)), C_WOOD, Vector3(0, 0.2, 0))


func _lantern(parent: Node3D, pos: Vector3) -> void:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	_add(n, T.cyl(0.04, 0.05, 1.6, 8), C_WOOD_DARK, Vector3(0, 0.8, 0))
	_add(n, T.box(Vector3(0.36, 0.05, 0.05)), C_WOOD_DARK, Vector3(0, 1.55, 0))
	var paper := MeshInstance3D.new()
	paper.mesh = T.cyl(0.11, 0.11, 0.26, 10)
	paper.material_override = _glow_mat(C_LANTERN, 1.25)
	paper.position = Vector3(0, 1.82, 0)
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(paper)
	_add(n, T.cyl(0.02, 0.15, 0.1, 10), C_ROOF_B, Vector3(0, 2.0, 0))
	_add(n, T.cyl(0.12, 0.12, 0.03, 10), C_WOOD_DARK, Vector3(0, 1.68, 0))


func _house(parent: Node3D, pos: Vector3, size: Vector3, roof: Color) -> void:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	_add(n, T.box(size), C_WALL, Vector3(0, size.y * 0.5, 0))
	_add(n, T.box(Vector3(size.x + 0.04, 0.12, size.z + 0.04)), C_WOOD_DARK, Vector3(0, size.y * 0.55, 0))
	_add(n, T.prism(Vector3(size.x + 0.6, 1.3, size.z + 0.5)), roof, Vector3(0, size.y + 0.65, 0),
		Vector3.ONE, Vector3(0, PI * 0.5, 0))
	# warm windows facing the canal
	var face := -1.0 if pos.x > 0.0 else 1.0
	for wz in [-size.z * 0.25, size.z * 0.25]:
		var w := MeshInstance3D.new()
		w.mesh = T.box(Vector3(0.04, 0.5, 0.42))
		w.material_override = _glow_mat(Color("ffd9a0"), 1.05)
		w.position = Vector3(face * (size.x * 0.5 + 0.01), size.y * 0.42, wz)
		n.add_child(w)


# ================================================================ cast
func _cast() -> void:
	hero = PP3DKit.make_hero()
	add_child(hero)
	hero.position = H_POS
	if hero is PP3DHero:
		hero.p.sword.visible = false
	_face(hero, Vector3(0, 0, -10))
	suzu = PP3DHero.new()
	add_child(suzu)
	_make_suzu(suzu)
	suzu.position = Vector3(S_POS.x, 0, -10.0)
	_face(suzu, S_POS)
	fox = PP3DKit.make_popple()
	add_child(fox)
	fox.build("foxkit")
	fox.position = S_POS + Vector3(0.38, 0, 0.12)
	fox.visible = false
	_face(fox, H_POS)


func _make_suzu(m: PP3DHero) -> void:
	m.scale = Vector3.ONE * _suzu_scale()
	m.p.sword.visible = false
	for c in m.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var sm := mi.material_override as ShaderMaterial
		if sm == null:
			continue
		var a: Vector3 = sm.get_shader_parameter("albedo")
		var key := Color(a.x, a.y, a.z).to_html(false)
		if SUZU_RECOLOR.has(key):
			mi.material_override = T.mat(Color(SUZU_RECOLOR[key]), 0.35)
	var head: Node3D = m.p.head
	# round gold glasses
	for sx in [1.0, -1.0]:
		var g := T.add(head, T.torus(0.019, 0.025), Color("e3c27a"), Vector3(0.056 * sx, 0.118, -0.148),
			Vector3.ONE, Vector3(PI * 0.5, 0, 0), 0.1)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	T.add(head, T.box(Vector3(0.03, 0.006, 0.006)), Color("e3c27a"), Vector3(0, 0.122, -0.15))
	# high bun + two long black heron plumes sweeping back
	T.add(head, T.sphere(0.075), Color("e9e2ef"), Vector3(0, 0.33, 0.07), Vector3(1.0, 0.85, 1.0), Vector3.ZERO, 0.4)
	T.add(head, T.torus(0.05, 0.065), Color("e3b04f"), Vector3(0, 0.31, 0.07), Vector3.ONE, Vector3(0.2, 0, 0))
	for k in 2:
		var pl := T.add(head, T.capsule(0.014, 0.42), Color("3a3440"), Vector3(0.025 - 0.05 * k, 0.33, 0.27),
			Vector3.ONE, Vector3(-1.1 - 0.1 * k, 0, 0.12 - 0.24 * k), 0.2)
		pl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _face(n: Node3D, target: Vector3) -> void:
	var d := target - n.position
	n.rotation.y = atan2(-d.x, -d.z)


func _turn(n: Node3D, target: Vector3, dur := 0.5) -> Tween:
	var d := target - n.position
	var to := atan2(-d.x, -d.z)
	to = n.rotation.y + wrapf(to - n.rotation.y, -PI, PI)
	var tw := create_tween()
	tw.tween_property(n, "rotation:y", to, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return tw


## Suzu (procedural, 1.7 m base) stands a little taller than the hero: 1.07x next to the
## procedural hero, ~1.66 m next to the 1.55 m kit hero.
func _suzu_scale() -> float:
	return 0.98 if PP3DKit.USE_KIT else 1.07


## Hero eye-line height above H_POS for camera framing.
func _hero_eye() -> float:
	return 1.46 if hero is PP3DKitHero else 1.52


## Story poses: procedural pivots on PP3DHero, held clip frames on PP3DKitHero.
func _hero_pose(name: String, keys: Array, hold := false) -> void:
	if hero is PP3DHero:
		hero._seq(name, keys, hold)
	elif name == "raise" or name == "present":
		hero.play("raise")
	elif name == "lower":
		hero.stand(0.6)


func _head(m: PP3DHero) -> Vector3:
	return (m.p.head as Node3D).global_position + Vector3(0, 0.1 * m.scale.y, 0)


# ================================================================ obtain FX
func _fx() -> void:
	rays = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	rays.mesh = q
	rays_mat = ShaderMaterial.new()
	rays_mat.shader = RAYS
	rays.material_override = rays_mat
	rays.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rays.visible = false
	add_child(rays)
	sparks = _sparkles(46, 1.7, 0.92, true)
	sparks_loop = _sparkles(14, 1.8, 0.0, false)


func _sparkles(amount: int, life: float, explode: float, one_shot: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = one_shot
	p.explosiveness = explode
	p.emitting = false
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.22
	p.direction = Vector3(0, 1, 0)
	p.spread = 180.0
	p.initial_velocity_min = 0.35 if one_shot else 0.08
	p.initial_velocity_max = 1.1 if one_shot else 0.25
	p.gravity = Vector3(0, 0.18, 0)
	p.damping_min = 0.8
	p.damping_max = 1.4
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.2))
	sc.add_point(Vector2(0.15, 1.0))
	sc.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = sc
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.97, 0.88, 1.0))
	g.set_color(1, Color(1.0, 0.82, 0.55, 0.0))
	p.color_ramp = g
	var qm := QuadMesh.new()
	qm.size = Vector2(0.07, 0.07)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	var gg := Gradient.new()
	gg.set_color(0, Color(1, 1, 1, 1))
	gg.set_color(1, Color(1, 1, 1, 0))
	gg.add_point(0.25, Color(1, 1, 1, 0.8))
	gt.gradient = gg
	gt.width = 32
	gt.height = 32
	m.albedo_texture = gt
	m.albedo_color = Color(1.6, 1.5, 1.3)
	qm.material = m
	p.mesh = qm
	add_child(p)
	return p


# ================================================================ mood
func _mood_cool(dur: float) -> void:
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(sun, "light_color", Color("c9bdf0"), dur)
	tw.tween_property(sun, "light_energy", 0.5, dur)
	tw.tween_property(rim, "light_energy", 0.42, dur)
	tw.tween_property(sky, "sky_top_color", Color("7d84c2"), dur)
	tw.tween_property(sky, "sky_horizon_color", Color("d8c4e8"), dur)
	tw.tween_property(sky, "ground_horizon_color", Color("cfc0e0"), dur)
	tw.tween_property(water_mat, "shader_parameter/deep", Color("6f7fb2"), dur)
	tw.tween_property(water_mat, "shader_parameter/shallow", Color("a7b1d8"), dur)


func _mood_warm(dur: float) -> void:
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(sun, "light_color", Color("ffd8b0"), dur)
	tw.tween_property(sun, "light_energy", 0.88, dur)
	tw.tween_property(rim, "light_energy", 0.12, dur)
	tw.tween_property(sky, "sky_top_color", Color("8fa2d6"), dur)
	tw.tween_property(sky, "sky_horizon_color", Color("f1cdbd"), dur)
	tw.tween_property(sky, "ground_horizon_color", Color("e8d0c8"), dur)
	tw.tween_property(water_mat, "shader_parameter/deep", Color("7a95c0"), dur)
	tw.tween_property(water_mat, "shader_parameter/shallow", Color("aec4dc"), dur)


# ================================================================ sequence
func _w(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _play() -> void:
	ui._fade.color.a = 1.0
	var sh := S_POS + Vector3(0, 1.62 * _suzu_scale() / 1.07, 0)  # Suzu head height (approx, scaled model)
	var hh := H_POS + Vector3(0, _hero_eye(), 0)
	# ---------- 1. establishing wide: slow push in, Suzu runs up the dock
	dir.shot(Vector3(7.5, 4.4, 9.0), Vector3(4.6, 2.5, 4.6), Vector3(0.2, 0.6, -4.0), Vector3(0.0, 1.0, -2.6),
		40.0, 36.0, 5.0)
	ui.fade(0.0, 1.1)
	ui.letterbox(true, 1.4)
	suzu.set_move(0.55)
	var run := create_tween()
	run.tween_property(suzu, "position", S_POS, 3.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await _w(1.6)
	_turn(hero, S_POS + Vector3(0, 0, -2), 0.6)
	await _w(1.4)
	suzu.set_move(0.0)
	_turn(suzu, H_POS, 0.5)
	await _w(0.5)
	_turn(hero, S_POS, 0.5)
	await _w(1.5)
	# ---------- 2. over-the-shoulder (behind the hero) on Suzu
	dir.shot(H_POS + Vector3(-1.05, 1.72, 0.62), H_POS + Vector3(-0.9, 1.7, 0.5),
		sh + Vector3(0, -0.12, 0), sh + Vector3(0, -0.08, 0), 30.0, 28.0, 4.0)
	await _w(0.3)
	await ui.say("SUZU", "Three for three. See? You're good at this.", 1.1)
	# ---------- 3. reverse over-the-shoulder (behind Suzu) on the hero
	dir.shot(S_POS + Vector3(1.05, 1.82, -0.6), S_POS + Vector3(0.92, 1.8, -0.5),
		hh + Vector3(0, -0.1, 0), hh + Vector3(0, -0.07, 0), 30.0, 28.0, 4.2)
	await ui.say("SUZU", "This one found me the moment I woke up. It keeps looking down the docks...", 1.0)
	# ---------- 4. close-up Suzu, light turns cool lilac with a rim on the emotional line
	dir.shot(sh + Vector3(-1.3, -0.04, 0.45), sh + Vector3(-1.12, -0.03, 0.38), sh + Vector3(0, -0.07, 0),
		sh + Vector3(0, -0.06, 0), 27.0, 26.0, 3.6)
	_mood_cool(1.6)
	await _w(0.5)
	await ui.say("SUZU", "...like it was waiting for someone. It was waiting for you.", 1.0)
	await ui.hide_box(0.2)
	# ---------- 5. close-up hero reaction (silent)
	dir.shot(hh + Vector3(1.3, -0.05, 0.45), hh + Vector3(1.12, -0.04, 0.38), hh + Vector3(0, -0.07, 0),
		hh + Vector3(0, -0.06, 0), 27.0, 26.0, 2.2)
	_hero_pose("nod", [[0.7, {"head": Vector3(-0.14, 0.05, 0)}], [0.7, {}]])
	await _w(1.6)
	# ---------- Spark glitch -> the fox kit
	await ui.spark_glitch(_land_on_fox, 0.8)
	# ---------- 6. low close: the fox kit steps out toward the hero
	fox.set_move(0.35)
	var trot := create_tween()
	trot.tween_property(fox, "position", H_POS + Vector3(0.42, 0, 0.05), 1.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	dir.move(Vector3(-0.78, 0.32, -0.95), Vector3(-0.12, 0.24, -2.0), 34.0, 2.8)
	await _w(1.5)
	fox.set_move(0.0)
	await _w(0.2)
	fox.play("happy")
	await ui.say("SUZU", "Take care of each other.", 0.9)
	await ui.hide_box(0.2)
	# ================================================== (B) obtain beat
	_mood_warm(0.8)
	var front := Vector3(1, 0, 0)  # hero faces +X
	var cam_low := H_POS + front * 1.45 + Vector3(0, 0.42, 1.25)
	var lift_y := 1.66 * PP3DKit.hero_height() / PP3DHero.HEIGHT
	dir.shot(cam_low, cam_low + Vector3(-0.15, -0.04, -0.12), H_POS + Vector3(0, lift_y - 0.21, 0), H_POS + Vector3(0, lift_y - 0.04, 0),
		42.0, 40.0, 3.2, Tween.TRANS_CUBIC, Tween.EASE_OUT)
	fox.position = H_POS + front * 0.22 + Vector3(0, 1.0, 0)
	suzu.position = S_POS + Vector3(0.5, 0, -0.45)  # cheat her a step back, out of the low close
	_face(fox, cam_low)
	_hero_pose("present", [[0.22, {"sh_r": Vector3(0.9, 0, 0.25), "sh_l": Vector3(0.9, 0, -0.25),
		"el_r": Vector3(1.2, 0, 0), "el_l": Vector3(1.2, 0, 0)}]], true)
	await _w(0.25)
	# raise overhead
	_hero_pose("raise", [[0.55, {"sh_r": Vector3(2.85, 0, 0.32), "sh_l": Vector3(2.85, 0, -0.32),
		"el_r": Vector3(0.25, 0, 0), "el_l": Vector3(0.25, 0, 0), "head": Vector3(0.32, 0, 0),
		"torso": Vector3(0.06, 0, 0), "cape": Vector3(0.08, 0, 0)}]], true)
	var lift := create_tween()
	lift.tween_property(fox, "position", H_POS + front * 0.12 + Vector3(0, lift_y, 0), 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await _w(0.5)
	# light burst + rays + sparkles
	var core := fox.position + Vector3(0, 0.2, 0)
	rays.position = core + (core - cam_low).normalized() * 0.45
	rays.scale = Vector3.ONE * 0.2
	rays.visible = true
	sparks.position = core
	sparks_loop.position = core
	sparks.restart()
	sparks.emitting = true
	sparks_loop.emitting = true
	var b := create_tween().set_parallel(true)
	b.tween_method(func(v: float) -> void:
		PP3DKit.flash_model(hero, v)
		PP3DKit.flash_model(fox, v), 0.45, 0.0, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	b.tween_property(rays, "scale", Vector3.ONE * 3.0, 0.7).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	b.tween_method(func(v: float) -> void: rays_mat.set_shader_parameter("intensity", v), 0.0, 0.9, 0.15)
	b.chain().tween_method(func(v: float) -> void: rays_mat.set_shader_parameter("intensity", v), 0.9, 0.5, 0.8).set_trans(Tween.TRANS_SINE)
	var spin := create_tween()
	spin.tween_method(func(v: float) -> void: rays_mat.set_shader_parameter("rot", v), 0.0, 1.6, 6.0)
	fox.play("happy")
	await _w(1.0)
	# the beat: one held moment of stillness
	await _w(0.55)
	await ui.banner("Fox Kit joined you", "Suzu's gift. It was waiting for you.", 2.0)
	# ---------- camera returns, back to the scene
	var fade_fx := create_tween().set_parallel(true)
	fade_fx.tween_method(func(v: float) -> void: rays_mat.set_shader_parameter("intensity", v), 0.5, 0.0, 0.7).set_trans(Tween.TRANS_SINE)
	sparks_loop.emitting = false
	_hero_pose("lower", [[0.6, {}]])
	suzu._seq("stand", [[0.7, {}]])
	var down := create_tween()
	down.tween_property(fox, "position", H_POS + front * 0.55 + Vector3(0, 0, 0.32), 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_turn(fox, H_POS, 0.6)
	dir.move(Vector3(0.6, 1.75, 3.6), Vector3(0.05, 0.85, -2.05), 34.0, 2.6, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	await _w(0.7)
	rays.visible = false
	fox.play("happy")
	await _w(0.9)
	ui.letterbox(false, 1.2)
	await _w(1.3)
	await ui.fade(1.0, 0.8).finished
	await _w(0.2)
	if demo:
		get_tree().quit()


func _land_on_fox() -> void:
	# the Spark lands at small-animal height; Suzu kneels behind the kit
	fox.visible = true
	suzu._seq("kneel", [[0.01, {"hips_pos": Vector3(0, 0.47, 0), "leg_r": Vector3(1.5, 0, 0),
		"knee_r": Vector3(-1.5, 0, 0), "leg_l": Vector3(-0.1, 0, 0), "knee_l": Vector3(-1.5, 0, 0),
		"torso": Vector3(-0.25, 0, 0), "head": Vector3(-0.2, 0, 0), "sh_r": Vector3(0.5, 0, 0.1),
		"sh_l": Vector3(0.5, 0, -0.1), "el_r": Vector3(0.6, 0, 0), "el_l": Vector3(0.6, 0, 0)}]], true)
	dir.cut(Vector3(-0.3, 0.26, -0.95), Vector3(0.55, 0.26, -2.0), 34.0)
