extends Node3D
## Character creation stage (first pass). Tabs: Basic / Body / Face / Hair / Outfit. Every control
## writes into one params dictionary and the character is rebuilt from it by ZekeBuild, so what you
## see here is exactly what the game will spawn.
## args: --demo (scripted tour for capture)  --quit-at=N

const GOLD := Color("e2b54a")
const PANEL := Color(0.05, 0.07, 0.14, 0.72)
const SKINS := ["f1c9a5", "d9a37c", "b5764f", "74503c", "5a3a2a", "3d261c"]
const HAIRS := ["1e1714", "4a2c1a", "8a5a2b", "d8c9a0", "c8ccd6", "9a2a2a", "2a4fa0", "2f7d5b"]
const IRISES := ["3b2416", "6b4a1e", "2f6d8a", "3f7a4a", "7a4aa0", "a03a3a"]

const BODY_PRESETS := {
	"Lean": {"shoulder": 0.96, "chest": 0.94, "waist": 0.89, "muscle": 0.89, "limb": 0.90},
	"Zeke": {"shoulder": 1.04, "chest": 1.0, "waist": 0.95, "muscle": 1.0, "limb": 0.97},
	"Broad": {"shoulder": 1.15, "chest": 1.12, "waist": 1.06, "muscle": 1.14, "limb": 1.10}
}

var params := {"height": 1.0, "shoulder": 1.04, "chest": 1.0, "waist": 0.95, "muscle": 1.0, "limb": 0.97, "head": ZekeBuild.CANONICAL_HEAD,
	"outfit": "base", "hair_style": "crop", "hair_color": Color("1e1714"), "skin_color": Color("74503c"),
	"iris_color": Color("3b2416"), "eye": 0, "brow": 0}
var fitting_motion := "idle"
var tab := "Basic"
var pivot: Node3D
var zeke: Node3D
var mirror: Node3D
var cam: Camera3D
var ui: Control
var body_box: VBoxContainer
var tab_btns := {}
var dirty := true
var t := 0.0
var quit_at := 0.0
var demo := false
var demo_i := 0
var yaw := -0.3
var yaw_target := -0.3
var rings: Array = []
var cam_pos := Vector3(-0.6, 1.05, 4.6)
var cam_look := Vector3(-0.6, 0.98, 0)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--demo": demo = true
		elif a.begins_with("--quit-at="): quit_at = float(a.substr(10))
	_stage()
	_ui()
	_set_tab("Basic")


# ------------------------------------------------------------------ stage

func _stage() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("070a1a")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("9fb0e0")
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.12
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-32), deg_to_rad(28), 0)
	key.light_energy = 0.95
	key.light_color = Color("fff3e2")
	add_child(key)
	var back := DirectionalLight3D.new()
	back.rotation = Vector3(deg_to_rad(-20), deg_to_rad(200), 0)
	back.light_energy = 0.35
	back.light_color = Color("7fb4ff")
	add_child(back)
	# backdrop: soft gradient wall
	var wall := MeshInstance3D.new()
	var qm := QuadMesh.new(); qm.size = Vector2(40, 22)
	wall.mesh = qm
	wall.position = Vector3(0, 6, -14)
	var wm := StandardMaterial3D.new()
	wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color("0a1233")); g.set_color(1, Color("04050c"))
	g.add_point(0.45, Color("0f1a47"))
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.62); gt.fill_to = Vector2(1.0, 0.1)
	wm.albedo_texture = gt
	wall.material_override = wm
	add_child(wall)
	# stars
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var sq := QuadMesh.new(); sq.size = Vector2(0.05, 0.05)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sq.material = sm
	mm.mesh = sq
	mm.instance_count = 260
	var rng := RandomNumberGenerator.new(); rng.seed = 3
	for i in 260:
		var p := Vector3(rng.randf_range(-16, 16), rng.randf_range(-1, 13), rng.randf_range(-13, -5))
		var sc := rng.randf_range(0.4, 1.8)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc), p))
		mm.set_instance_color(i, Color(0.8, 0.88, 1.0, rng.randf_range(0.25, 1.0)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)
	# nanite rings turning behind the character: the ring is the transmitter, so it is the stage motif
	for i in 3:
		var r := MeshInstance3D.new()
		var tm := TorusMesh.new()
		var rad := 2.2 + i * 1.1
		tm.inner_radius = rad - 0.012 - i * 0.004; tm.outer_radius = rad
		tm.rings = 96; tm.ring_segments = 6
		r.mesh = tm
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.albedo_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.55 - i * 0.14) if i != 1 else Color(0.6, 0.8, 1.0, 0.35)
		r.material_override = rm
		r.position = Vector3(0, 1.3, -3.5 - i * 1.5)
		r.rotation = Vector3(deg_to_rad(90 + i * 9), 0, deg_to_rad(i * 14))
		add_child(r)
		rings.append(r)
	# glossy floor: translucent dark disc over a mirrored copy of the character
	var fl := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = 7.0; cm.bottom_radius = 7.0; cm.height = 0.01; cm.radial_segments = 64
	fl.mesh = cm
	fl.position.y = -0.006
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.albedo_color = Color(0.03, 0.05, 0.13, 0.62)
	fl.material_override = fm
	add_child(fl)
	var disc := MeshInstance3D.new()
	var dt := TorusMesh.new(); dt.inner_radius = 0.86; dt.outer_radius = 0.875; dt.rings = 64; dt.ring_segments = 4
	disc.mesh = dt
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = GOLD
	disc.material_override = dm
	disc.position.y = 0.004
	add_child(disc)
	pivot = Node3D.new()
	add_child(pivot)
	cam = Camera3D.new()
	cam.fov = 28
	add_child(cam)


func _rebuild() -> void:
	dirty = false
	for n in [zeke, mirror]:
		if n != null:
			n.queue_free()
	zeke = _spawn()
	mirror = _spawn()
	var h: float = params.height
	mirror.scale = Vector3(h, -h, h)


func _spawn() -> Node3D:
	var z := ZekeBuild.new().build(params)
	pivot.add_child(z)
	var zr := ZekeRig.new()
	zr.setup(z)
	zr.play(fitting_motion, 0.0)
	z.set_meta("rig", zr)
	return z


# ------------------------------------------------------------------ UI

func _ui() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	ui = Control.new()
	cl.add_child(ui)
	# the project's base canvas is small (pixel-game settings); lay the UI out on a 1280x720 grid
	ui.scale = Vector2.ONE * (get_viewport().get_visible_rect().size.x / 1060.0)
	var th := Theme.new()
	th.default_font = ThemeDB.fallback_font
	ui.theme = th
	var title := Label.new()
	title.text = "Z WORLD   ·   CREATE YOUR RECRUIT"
	title.position = Vector2(48, 30)
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	ui.add_child(title)
	var tabs := HBoxContainer.new()
	tabs.position = Vector2(420, 26)
	tabs.add_theme_constant_override("separation", 10)
	ui.add_child(tabs)
	for nm in ["Basic", "Body", "Face", "Hair", "Outfit"]:
		var b := Button.new()
		b.text = nm
		b.custom_minimum_size = Vector2(96, 36)
		b.flat = true
		b.add_theme_font_size_override("font_size", 17)
		b.pressed.connect(_set_tab.bind(nm))
		tabs.add_child(b)
		tab_btns[nm] = b
	var pc := PanelContainer.new()
	pc.position = Vector2(48, 150)
	pc.custom_minimum_size = Vector2(330, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(18)
	sb.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.35)
	sb.set_border_width_all(1)
	pc.add_theme_stylebox_override("panel", sb)
	ui.add_child(pc)
	body_box = VBoxContainer.new()
	body_box.add_theme_constant_override("separation", 10)
	pc.add_child(body_box)


func _set_tab(nm: String) -> void:
	tab = nm
	for k in tab_btns:
		var b: Button = tab_btns[k]
		b.add_theme_color_override("font_color", GOLD if k == nm else Color(1, 1, 1, 0.55))
	for c in body_box.get_children():
		c.queue_free()
	match nm:
		"Basic":
			_head("Build")
			_slider("Height", "height", 0.9, 1.1)
			_slider("Head size", "head", 0.82, 1.22)
			_head("Skin")
			_swatches("skin_color", SKINS)
		"Body":
			var presets := HBoxContainer.new()
			body_box.add_child(presets)
			for build_name in BODY_PRESETS:
				var button := Button.new()
				button.text = build_name
				button.pressed.connect(func():
					params.merge(BODY_PRESETS[build_name], true)
					dirty = true
					_set_tab("Body"))
				presets.add_child(button)
			_head("Frame")
			_slider("Shoulders", "shoulder", 0.9, 1.2)
			_slider("Chest", "chest", 0.9, 1.2)
			_slider("Waist", "waist", 0.85, 1.15)
			_head("Build")
			_slider("Muscle", "muscle", 0.85, 1.3)
			_slider("Limb thickness", "limb", 0.85, 1.2)
		"Face":
			_head("Eye shape")
			_presets("eye", ["Confident", "Open", "Sharp"])
			_head("Brow shape")
			_presets("brow", ["Arched", "Straight", "Angled"])
			_head("Iris colour")
			_swatches("iris_color", IRISES)
		"Hair":
			_head("Style")
			_presets("hair_style", ["crop", "spiky"], ["Short crop", "Swept spikes"])
			_head("Colour")
			_swatches("hair_color", HAIRS)
		"Outfit":
			_head("Starting look")
			_presets("outfit", ["base", "navy"], ["Base", "Enzo navy"])
			_head("Check fit in motion")
			var motion := OptionButton.new()
			var clips := ["idle", "run", "step_left", "step_right", "reference_step"]
			for clip in clips:
				motion.add_item(str(clip).capitalize())
			motion.select(clips.find(fitting_motion))
			motion.item_selected.connect(func(index):
				fitting_motion = clips[index]
				for model in [zeke, mirror]:
					if is_instance_valid(model):
						model.get_meta("rig").play(fitting_motion, 0.1))
			body_box.add_child(motion)
	match nm:
		"Face":
			_cam_to(Vector3(-0.3, 1.72, 1.3), Vector3(-0.16, 1.7, 0)); yaw_target = -0.2
		"Hair":
			_cam_to(Vector3(-0.45, 1.8, 1.7), Vector3(-0.2, 1.72, 0)); yaw_target = -0.8
		_:
			_cam_to(Vector3(-0.6, 1.05, 4.6), Vector3(-0.6, 0.98, 0)); yaw_target = -0.3


var _cp_t := Vector3(-0.6, 1.05, 4.6)
var _cl_t := Vector3(-0.6, 0.98, 0)

func _cam_to(p: Vector3, l: Vector3) -> void:
	_cp_t = p
	_cl_t = l


func _head(txt: String) -> void:
	var l := Label.new()
	l.text = txt.to_upper()
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", GOLD)
	body_box.add_child(l)


func _slider(label: String, key: String, lo: float, hi: float) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(130, 0)
	l.add_theme_font_size_override("font_size", 15)
	row.add_child(l)
	var sl := HSlider.new()
	sl.min_value = lo; sl.max_value = hi; sl.step = 0.005
	sl.value = float(params[key])
	sl.custom_minimum_size = Vector2(160, 22)
	sl.name = "sl_" + key
	sl.value_changed.connect(func(v): params[key] = v; dirty = true)
	row.add_child(sl)
	body_box.add_child(row)


func _swatches(key: String, cols: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	for hx in cols:
		var c := Color(hx)
		var b := Button.new()
		b.custom_minimum_size = Vector2(30, 30)
		var sb := StyleBoxFlat.new()
		sb.bg_color = c
		sb.set_corner_radius_all(15)
		sb.set_border_width_all(2)
		sb.border_color = GOLD if (params[key] as Color).is_equal_approx(c) else Color(1, 1, 1, 0.25)
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, sb)
		b.pressed.connect(func(): params[key] = c; dirty = true; _set_tab(tab))
		row.add_child(b)
	body_box.add_child(row)


func _presets(key: String, values: Array, labels: Array = []) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	for i in values.size():
		var v = i if values[i] is String and labels.is_empty() else values[i]
		var b := Button.new()
		b.text = str(labels[i]) if not labels.is_empty() else str(values[i])
		b.custom_minimum_size = Vector2(92, 34)
		b.add_theme_font_size_override("font_size", 14)
		var sb := StyleBoxFlat.new()
		var on: bool = str(params[key]) == str(v)
		sb.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.9) if on else Color(1, 1, 1, 0.08)
		sb.set_corner_radius_all(6)
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, sb)
		b.add_theme_color_override("font_color", Color("0a0d1c") if on else Color(1, 1, 1, 0.85))
		b.pressed.connect(func(): params[key] = v; dirty = true; _set_tab(tab))
		row.add_child(b)
	body_box.add_child(row)


# ------------------------------------------------------------------ loop

## scripted tour: [time, action, key, value]
const DEMO := [
	[1.2, "tween", "height", 1.08], [2.2, "tween", "height", 0.94], [3.0, "tween", "height", 1.0],
	[3.6, "set", "skin_color", "b5764f"], [4.2, "set", "skin_color", "74503c"],
	[4.8, "tab", "Body", 0], [5.3, "tween", "shoulder", 1.18], [6.2, "tween", "muscle", 1.28], [7.2, "tween", "waist", 0.88],
	[8.0, "tween", "muscle", 1.05], [8.6, "tween", "shoulder", 1.06],
	[9.4, "tab", "Face", 0], [10.2, "set", "eye", 1], [11.0, "set", "eye", 2], [11.8, "set", "eye", 0],
	[12.4, "set", "brow", 1], [13.0, "set", "brow", 2], [13.6, "set", "iris_color", "2f6d8a"], [14.3, "set", "iris_color", "3b2416"],
	[14.9, "set", "brow", 0],
	[15.5, "tab", "Hair", 0], [16.3, "set", "hair_style", "spiky"], [17.1, "set", "hair_color", "9a2a2a"],
	[17.8, "set", "hair_color", "c8ccd6"], [18.5, "set", "hair_color", "1e1714"], [19.2, "set", "hair_style", "crop"],
	[20.0, "tab", "Outfit", 0], [20.8, "set", "outfit", "navy"], [23.5, "end", "", 0],
]
var tw_key := ""
var tw_to := 0.0


func _process(d: float) -> void:
	t += d
	if demo:
		while demo_i < DEMO.size() and t >= float(DEMO[demo_i][0]):
			var e: Array = DEMO[demo_i]
			demo_i += 1
			match e[1]:
				"tab":
					_set_tab(e[2])
				"tween":
					tw_key = e[2]; tw_to = float(e[3])
				"set":
					var v = e[3]
					if str(e[2]).ends_with("_color"):
						v = Color(str(e[3]))
					params[e[2]] = v
					dirty = true
					_set_tab(tab)
		if tw_key != "":
			var cur: float = params[tw_key]
			var nx := move_toward(cur, tw_to, d * 0.22)
			if not is_equal_approx(nx, cur):
				params[tw_key] = nx
				dirty = true
				var sl := body_box.find_child("sl_" + tw_key, true, false)
				if sl != null:
					(sl as HSlider).set_value_no_signal(nx)
			else:
				tw_key = ""
	if dirty:
		_rebuild()
	yaw = lerp_angle(yaw, yaw_target + sin(t * 0.5) * 0.25, clampf(d * 2.5, 0.0, 1.0))
	pivot.rotation.y = yaw
	for i in rings.size():
		(rings[i] as Node3D).rotate_object_local(Vector3.UP, d * (0.12 + i * 0.05) * (1.0 if i % 2 == 0 else -1.0))
	cam_pos = cam_pos.lerp(_cp_t, clampf(d * 3.0, 0.0, 1.0))
	cam_look = cam_look.lerp(_cl_t, clampf(d * 3.0, 0.0, 1.0))
	cam.position = cam_pos
	cam.look_at(cam_look)
	if quit_at > 0.0 and t >= quit_at:
		get_tree().quit()
