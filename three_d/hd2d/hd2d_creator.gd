class_name HD2DCreator
extends Control
## HD-2D character creator, the start of the game: three steps, 1 Look / 2 Path / 3 Name.
## Left: a lit stage. The 30 px hero turns slowly on a stone dais under a warm spotlight and a stone lantern, with a
## glyph circle and Essence motes, so you see the look exactly as the world lights it. Right: a trainer card (portrait
## in a gold frame, name, race and path) over the current step. Look: skin, hair, hair colour, eyes, eye colour as
## selectors with swatches and pips. Path: Warrior, Light Bearer or Beast Tamer as cards. Name: type one or pick one.
## Race is locked: you start as Hunfolk, and other races join later as recruits (Jerome, Dec 17).
## Up / Down pick a row, Left / Right change it, Accept goes to the next step, Cancel goes back; mouse works on every
## arrow, swatch, card, chip and tab. Begin saves (HD2DSave.boot) and the hero "becomes light" before Suiren opens.
## The UI is laid out in 960 x 540 design pixels at half scale, so text and lines sit on the 2x pixel grid like the
## rest of the HD-2D UI. Palette: deep navy and ink panels, warm gold accents, cream text.

const SLICE_SCENE := "res://three_d/hd2d/hd2d_slice.tscn"
const START_SCENE := "res://three_d/hd2d/hd2d_start.tscn"

## Rows in order; the step each belongs to. Race shows locked and is never selected.
const ROWS := ["skin", "hair", "hair_color", "eyes", "eye_color", "path", "name", "begin"]
const STEP_OF := {"skin": 0, "hair": 0, "hair_color": 0, "eyes": 0, "eye_color": 0, "path": 1, "name": 2, "begin": 2}
const STEP_TITLES := ["Look", "Path", "Name"]
const STEP_FIRST := ["skin", "path", "name"]
const LABELS := {"skin": "Skin", "hair": "Hair", "hair_color": "Hair colour", "eyes": "Eyes", "eye_color": "Eye colour"}
## One sentence per path for the stage caption and the path cards (family friendly, short enough for one line).
const PATH_BLURBS := {
	"sword_master": "Guards the team up close with blade, spear or bow.",
	"light_bearer": "Carries Essence light to shield and heal friends.",
	"beast_tamer": "Fights beside Popples; they grow strong together.",
}
const BOY_NAMES := ["Sora", "Kai", "Taro", "Leo", "Finn", "Haru"]
const GIRL_NAMES := ["Mika", "Nari", "Yuna", "Ivy", "Lani", "Suki"]
const DEFAULT_NAME := "Sora"  ## the boy hero's default (Jerome, Dec 19); Zeke is an NPC now

## Palette
const INK := Color("070a1a")
const NAVY := Color("0f1533")
const NAVY_HI := Color("1a2350")
const EDGE := Color("2b3566")
const GOLD := Color("f2c96b")
const GOLD_HI := Color("ffe39e")
const CREAM := Color("fff4dc")
const MUTED := Color("9aa3c8")
const DIM := Color("5d668f")

const F_UI := preload("res://assets/fonts/ui.fnt")
const F_BOLD := preload("res://assets/fonts/ui_bold.fnt")
const F_BOLD_INK := preload("res://assets/fonts/ui_bold_ink.fnt")  ## no baked outline: dark text on gold
const PROPS := "res://assets/tiles/suiren-props-r2.json"
const LEAN_DEG := 36.0
const TEXEL := 6.0  ## stage pixels per hero texel (the 30 px hero shows 180 px tall)

var look := HD2DLook.new()
## Dec 23 (PP-S73): you sign your name in the opening and choose your path in the Pale Keep, so a new game uses the
## creator for your look alone; Begin is on the Look step. Without a signed name (the start menu's old path, films,
## tests) all three steps stay.
var look_only := false
var row := 0
var portrait: HD2DPortrait
var name_edit: LineEdit
var hero: HD2DHero
var stage: SubViewport
var spot: SpotLight3D
var glyph: MeshInstance3D

var ui: Control                       ## 960 x 540 design root at half scale
var steps_box: Array[Control] = []    ## one content box per step
var tabs: Array[Panel] = []
var tab_labels: Array[Label] = []
var row_nodes: Dictionary = {}        ## row id -> {bg, label, value, marks, arrows}
var path_cards: Dictionary = {}       ## path id -> {panel, title, blurb, emblem, emblem_bg}
var card_name: Label
var card_path: Label
var card_path_chip: Panel
var cap_emblem: TextureRect
var cap_title: Label
var cap_line: Label
var summary: Label
var primary: Button
var primary_glow: Panel
var white: ColorRect
var swell: TextureRect
var beam: TextureRect

var _turn_t := 0.0
var _turn_i := 0
var _args := {}
var _leaving := false
var _pulse := 0.0
var _icons := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	look.name = DEFAULT_NAME
	if HD2DSave.pending_name != "":
		look.name = HD2DSave.pending_name
		look_only = true
	look.race = Roster.start_race()
	_build_backdrop()
	ui = Control.new()
	ui.size = Vector2(960, 540)
	ui.scale = Vector2(0.5, 0.5)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ui)
	_build_title()
	_build_stage()
	_build_card()
	_build_look_step()
	_build_path_step()
	_build_name_step()
	_build_buttons()
	_build_flourish()
	_refresh()
	if String(_args.get("film", "")) == "creator":
		_film.call_deferred()


# --- small builders -------------------------------------------------------------------------------------------------

func _text(parent: Control, t: String, at: Vector2, col := CREAM, font: Font = F_UI, k := 1.0) -> Label:
	var l := Label.new()
	l.text = t
	l.position = at
	l.add_theme_font_override(&"font", font)
	l.add_theme_color_override(&"font_color", col)
	l.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override(&"shadow_offset_x", 1)
	l.add_theme_constant_override(&"shadow_offset_y", 1)
	l.scale = Vector2(k, k)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _style(bg: Color, border := Color(0, 0, 0, 0), bw := 0, radius := 4, shadow := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = false
	if shadow > 0:
		sb.shadow_color = Color(0, 0, 0, 0.45)
		sb.shadow_size = shadow
		sb.shadow_offset = Vector2(0, shadow / 2.0)
	return sb


func _box(parent: Control, r: Rect2, sb: StyleBoxFlat) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override(&"panel", sb)
	p.position = r.position
	p.size = r.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


func _tex(parent: Control, t: Texture2D, r: Rect2) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = t
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.position = r.position
	tr.size = r.size
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)
	return tr


static func _gradient(cols: Array, radial := false, n := 128) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array()
	g.colors = PackedColorArray()
	for i in cols.size():
		g.add_point(float(i) / float(maxi(1, cols.size() - 1)), cols[i])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = n
	t.height = n
	if radial:
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
	else:
		t.fill_from = Vector2(0, 0)
		t.fill_to = Vector2(0, 1)
	return t


## A clickable area over a design rect (the UI is scaled; Godot maps the clicks through the scale).
func _hit(parent: Control, r: Rect2, cb: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.position = r.position
	b.size = r.size
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	for s in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		b.add_theme_stylebox_override(s, empty)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


## Little pixel icons, drawn in code (hard pixels, shown at 2x).
func _icon(id: String) -> Texture2D:
	if _icons.has(id):
		return _icons[id]
	var n := 16
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var put := func(x: int, y: int, c: Color) -> void:
		if x >= 0 and y >= 0 and x < n and y < n:
			img.set_pixel(x, y, c)
	match id:
		"sword_master":  # a sword, point up
			for y in range(1, 11):
				put.call(7, y, Color("eef3ff"))
				put.call(8, y, Color("a9b4d6"))
			put.call(7, 0, Color("eef3ff"))
			for x in range(4, 12):
				put.call(x, 11, Color("f2c96b"))
			for y in range(12, 15):
				put.call(7, y, Color("8a5a3c"))
				put.call(8, y, Color("6e4630"))
			put.call(7, 15, Color("f2c96b"))
			put.call(8, 15, Color("f2c96b"))
		"light_bearer":  # a small sun of Essence light
			for y in n:
				for x in n:
					var d := Vector2(x - 7.5, y - 7.5).length()
					if d < 3.2:
						put.call(x, y, Color("fffbe8"))
					elif d < 4.3:
						put.call(x, y, Color("ffe39e"))
			for k in 8:
				var a := k * TAU / 8.0
				for r in [5.6, 6.6]:
					put.call(int(round(7.5 + cos(a) * r)), int(round(7.5 + sin(a) * r)), Color("7cd0ff") if k % 2 else Color("ffe39e"))
		"beast_tamer":  # a paw
			var pad := Color("fff4dc")
			for y in n:
				for x in n:
					if pow((x - 7.5) / 3.6, 2) + pow((y - 10.5) / 2.8, 2) < 1.0:
						put.call(x, y, pad)
			for t in [Vector2(3.0, 6.5), Vector2(6.0, 3.8), Vector2(9.5, 3.8), Vector2(12.5, 6.5)]:
				for y in n:
					for x in n:
						if Vector2(x, y).distance_to(t) < 1.7:
							put.call(x, y, pad)
		"lock":
			for x in range(5, 11):
				put.call(x, 3, Color("c9cfe8"))
			for y in range(3, 8):
				put.call(5, y, Color("c9cfe8"))
				put.call(10, y, Color("c9cfe8"))
			for y in range(7, 14):
				for x in range(3, 13):
					put.call(x, y, Color("f2c96b") if y > 7 else Color("ffe39e"))
			for p in [Vector2i(7, 10), Vector2i(8, 10), Vector2i(7, 11), Vector2i(8, 11)]:
				put.call(p.x, p.y, Color("3a2a12"))
		"left", "right":  # a chevron, two pixels thick
			var s := 1 if id == "left" else -1
			for i in 5:
				var x := 9 - i if id == "left" else 6 + i
				for xx in [x, x + s]:
					put.call(xx, 3 + i, Color.WHITE)
					put.call(xx, 13 - i, Color.WHITE)
			put.call(5 if id == "left" else 10, 8, Color.WHITE)
		"pip":  # a small diamond
			for y in n:
				for x in n:
					if absf(x - 7.5) + absf(y - 7.5) <= 5.6:
						put.call(x, y, Color.WHITE)
	_icons[id] = ImageTexture.create_from_image(img)
	return _icons[id]


# --- backdrop, title and steps ---------------------------------------------------------------------------------------

func _build_backdrop() -> void:
	var bg := TextureRect.new()
	bg.texture = _gradient([Color("060918"), Color("0e1536"), Color("0a0f26")])
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	# a warm lantern bloom behind the stage
	var bloom := TextureRect.new()
	bloom.texture = _gradient([Color(1.0, 0.72, 0.38, 0.20), Color(1.0, 0.6, 0.3, 0.06), Color(1, 0.6, 0.3, 0.0)], true)
	bloom.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bloom.position = Vector2(-20, 10)
	bloom.size = Vector2(290, 260)
	bloom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bloom)
	var r := RandomNumberGenerator.new()
	r.seed = 11
	for i in 30:  # Essence motes drifting up, as on the start screen
		var s := TextureRect.new()
		s.texture = HD2DLight.star_texture()
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		s.position = Vector2(r.randf_range(0, 480), r.randf_range(0, 270))
		s.modulate = Color(1, 1, 1, r.randf_range(0.12, 0.45))
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(s)
		var tw := s.create_tween().set_loops()
		var dur := r.randf_range(7.0, 14.0)
		tw.tween_property(s, "position:y", s.position.y - 70.0, dur)
		tw.tween_property(s, "position:y", s.position.y, 0.0)
	var vig := TextureRect.new()
	vig.texture = _gradient([Color(0, 0, 0, 0), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.55)], true)
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vig.stretch_mode = TextureRect.STRETCH_SCALE
	vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vig)


func _build_title() -> void:
	_text(ui, "Create your tamer", Vector2(24, 14), GOLD_HI, F_BOLD, 2.0)
	_box(ui, Rect2(26, 62, 300, 2), _style(Color(GOLD, 0.55), Color(0, 0, 0, 0), 0, 0))
	for i in 3:
		var r := Rect2(560 + i * 128, 20, 116, 34)
		if i > 0:
			_box(ui, Rect2(r.position.x - 12, 36, 12, 2), _style(EDGE, Color(0, 0, 0, 0), 0, 0))
		var p := _box(ui, r, _style(NAVY))
		tabs.append(p)
		var l := _text(ui, "%d  %s" % [i + 1, STEP_TITLES[i]], r.position + Vector2(16, 6), CREAM, F_BOLD)
		tab_labels.append(l)
		var step := i
		_hit(ui, r, func() -> void: _go_step(step))


func _style_tabs() -> void:
	var cur := int(STEP_OF[ROWS[row]])
	for i in tabs.size():
		var sb: StyleBoxFlat
		var col: Color
		if i == cur:
			sb = _style(GOLD, GOLD_HI, 1, 4, 6)
			col = INK
		elif i < cur:
			sb = _style(NAVY_HI, Color(GOLD, 0.7), 1)
			col = GOLD_HI
		else:
			sb = _style(NAVY, EDGE, 1)
			col = MUTED
		tabs[i].add_theme_stylebox_override(&"panel", sb)
		tabs[i].visible = not (look_only and i > 0)  # your name is signed and your path waits in the Pale Keep
		tab_labels[i].visible = tabs[i].visible
		tab_labels[i].add_theme_font_override(&"font", F_BOLD_INK if i == cur else F_BOLD)
		tab_labels[i].add_theme_color_override(&"font_color", col)
		tab_labels[i].add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.0 if i == cur else 0.55))


# --- the lit stage ---------------------------------------------------------------------------------------------------

func _build_stage() -> void:
	var frame := Rect2(24, 76, 460, 440)
	_box(ui, frame, _style(Color(INK, 0.55), Color(GOLD, 0.35), 2, 6, 10))
	var view := Rect2(28, 80, 452, 380)
	stage = SubViewport.new()
	stage.size = Vector2i(int(view.size.x), int(view.size.y))
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_DISABLED
	stage.positional_shadow_atlas_size = 2048
	add_child(stage)
	var back := _tex(ui, _gradient([Color(0.3, 0.42, 0.8, 0.30), Color(0.18, 0.24, 0.5, 0.14), Color(0.1, 0.12, 0.3, 0.0)], true), Rect2(view.position + Vector2(36, 0), Vector2(380, 360)))
	back.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var shown := _tex(ui, stage.get_texture(), view)
	shown.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var lean := deg_to_rad(LEAN_DEG)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = view.size.y / TEXEL * HD2DHero.HERO_PS  # one hero texel = TEXEL stage pixels
	cam.rotation = Vector3(-lean, 0, 0)
	cam.position = Vector3(0, 1.12, 0) + Vector3(0, sin(lean), cos(lean)) * 12.0
	stage.add_child(cam)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.34, 0.38, 0.62)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-55), deg_to_rad(-30), 0)
	key.light_color = Color(0.75, 0.8, 1.0)
	key.light_energy = 0.35
	stage.add_child(key)
	spot = SpotLight3D.new()  # a soft warm spotlight from above the front
	spot.light_color = Color(1.0, 0.84, 0.6)
	spot.light_energy = 7.0
	spot.spot_range = 9.0
	spot.spot_angle = 21.0
	spot.spot_angle_attenuation = 1.6
	spot.shadow_enabled = true
	stage.add_child(spot)
	spot.look_at_from_position(Vector3(0.5, 4.6, 2.4), Vector3(0, 0.4, 0))
	var rim := OmniLight3D.new()  # Essence blue from behind, to edge the hero
	rim.position = Vector3(1.1, 1.7, -1.3)
	rim.light_color = HD2DLight.ESSENCE
	rim.light_energy = 1.3
	rim.omni_range = 3.2
	stage.add_child(rim)
	# the dais: a dark stone step, the stone top, a thin gold inlay
	var step_mi := MeshInstance3D.new()
	var step_m := CylinderMesh.new()
	step_m.top_radius = 1.42
	step_m.bottom_radius = 1.48
	step_m.height = 0.1
	step_m.radial_segments = 48
	step_m.material = _mat(Color("1b2040"))
	step_mi.mesh = step_m
	step_mi.position.y = -0.21
	stage.add_child(step_mi)
	var top_mi := MeshInstance3D.new()
	var top_m := CylinderMesh.new()
	top_m.top_radius = 1.22
	top_m.bottom_radius = 1.28
	top_m.height = 0.16
	top_m.radial_segments = 48
	top_m.material = _mat(Color("39406a"))
	top_mi.mesh = top_m
	top_mi.position.y = -0.08
	stage.add_child(top_mi)
	var inlay := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 1.1
	tor.outer_radius = 1.15
	tor.rings = 48
	var im := StandardMaterial3D.new()
	im.albedo_color = Color("c99a46")
	im.emission_enabled = true
	im.emission = Color("ffcf73")
	im.emission_energy_multiplier = 0.35
	tor.material = im
	inlay.mesh = tor
	inlay.scale = Vector3(1, 0.2, 1)
	stage.add_child(inlay)
	# a glyph circle in the stone, slowly turning, and a warm pool of light under the hero
	glyph = MeshInstance3D.new()
	var gq := PlaneMesh.new()
	gq.size = Vector2(2.0, 2.0)
	gq.material = HD2DLight._glow_mat(HD2DLight.glyph_texture(), Color(HD2DLight.ESSENCE, 0.45))
	glyph.mesh = gq
	glyph.position.y = 0.012
	stage.add_child(glyph)
	var pool := MeshInstance3D.new()
	var pq := PlaneMesh.new()
	pq.size = Vector2(2.4, 2.4)
	var pm := HD2DLight._glow_mat(_gradient([Color(1, 0.8, 0.5, 0.42), Color(1, 0.7, 0.4, 0.12), Color(1, 0.6, 0.3, 0)], true, 64), Color.WHITE)
	pm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	pq.material = pm
	pool.mesh = pq
	pool.position.y = 0.016
	stage.add_child(pool)
	_stage_props(lean)
	# Essence motes rising round the dais
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(HD2DLight.PS * 4.5, HD2DLight.PS * 4.5)  # the 9 px Essence star at half a hero texel
	var mm := HD2DLight._glow_mat(HD2DLight.star_texture(), Color.WHITE, true)
	mm.vertex_color_use_as_albedo = true
	q.material = mm
	p.mesh = q
	p.amount = 22
	p.lifetime = 4.5
	p.preprocess = 4.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 1.5
	p.emission_ring_inner_radius = 0.5
	p.emission_ring_height = 0.0
	p.direction = Vector3.UP
	p.spread = 12.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.25
	p.initial_velocity_max = 0.55
	var g := Gradient.new()
	g.set_color(0, Color(0.7, 0.92, 1.0, 0.0))
	g.add_point(0.25, Color(0.7, 0.92, 1.0, 0.9))
	g.set_color(g.get_point_count() - 1, Color(0.49, 0.82, 1.0, 0.0))
	p.color_ramp = g
	stage.add_child(p)
	hero = HD2DHero.new()
	hero.input_enabled = false
	stage.add_child(hero)
	hero.setup(lean)
	hero.set_physics_process(false)
	hero.sprite.set_rim(0.5)
	# the caption under the stage: the chosen path and one line about it
	_box(ui, Rect2(40, 462, 428, 1), _style(Color(GOLD, 0.3), Color(0, 0, 0, 0), 0, 0))
	cap_emblem = _tex(ui, null, Rect2(40, 472, 32, 32))
	cap_title = _text(ui, "", Vector2(86, 466), GOLD_HI, F_BOLD)
	cap_line = _text(ui, "", Vector2(86, 488), CREAM)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.95
	return m


## A stone lantern behind the dais (with its own warm light) and tall reeds on the other side, from the Suiren props.
func _stage_props(lean: float) -> void:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PROPS))
	if not (d is Dictionary):
		return
	var tex: Texture2D = load(String(d["image"]))
	var props: Dictionary = d["props"]
	for spec in [["stone_lantern2", Vector3(-1.95, -0.26, -0.75), false], ["reeds_tall", Vector3(1.95, -0.26, -0.6), false],
			["reeds_tall", Vector3(2.25, -0.26, -0.25), true]]:
		if not props.has(spec[0]):
			continue
		var pr: Dictionary = props[spec[0]]
		var rr: Array = pr["rect"]
		var region := Rect2(float(rr[0]), float(rr[1]), float(rr[2]), float(rr[3]))
		var c := PixelSprite3D.card(tex, region, float(pr["h"]) / region.size.y, lean, bool(spec[2]))
		c.position = spec[1]
		stage.add_child(c)
		if pr.get("light") is Dictionary:
			var o := OmniLight3D.new()
			o.light_color = Color(String(pr["light"].get("color", "ffb466")))
			o.light_energy = 1.6
			o.omni_range = 3.6
			o.omni_attenuation = 1.3
			o.position = spec[1] + Vector3(0, float(pr["light"].get("y", 1.0)), 0.2)
			stage.add_child(o)


# --- the trainer card ------------------------------------------------------------------------------------------------

func _build_card() -> void:
	_box(ui, Rect2(500, 76, 436, 160), _style(Color(NAVY, 0.94), Color(GOLD, 0.55), 2, 6, 10))
	# the portrait in a double gold frame
	_box(ui, Rect2(510, 84, 148, 144), _style(Color("0a0e22"), GOLD, 2, 3))
	var inner := _tex(ui, _gradient([Color("2c3674"), Color("141a3c")], true, 64), Rect2(516, 90, 136, 132))
	inner.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	portrait = HD2DPortrait.new()
	portrait.position = Vector2(512, 84)
	portrait.size = Vector2(144, 144)  # the 48 px bust at 3x
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(portrait)
	_box(ui, Rect2(515, 89, 138, 134), _style(Color(0, 0, 0, 0), Color(GOLD, 0.35), 1, 2))
	card_name = _text(ui, "", Vector2(676, 86), CREAM, F_BOLD, 2.0)
	# race chip (locked) and path chip
	_box(ui, Rect2(676, 140, 122, 30), _style(Color(INK, 0.6), Color(MUTED, 0.5), 1, 3))
	_tex(ui, _icon("lock"), Rect2(684, 145, 20, 20))
	_text(ui, HD2DLook.race_name(look.race), Vector2(708, 144), CREAM)
	card_path_chip = _box(ui, Rect2(806, 140, 122, 30), _style(NAVY_HI))
	card_path = _text(ui, "", Vector2(806, 144), CREAM)
	card_path.size = Vector2(122, 22)
	card_path.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var note := _text(ui, "Other races join you later\nas recruits on the road.", Vector2(676, 180), MUTED)
	note.add_theme_constant_override(&"line_spacing", -4)


# --- step 1: look ----------------------------------------------------------------------------------------------------

func _step_box() -> Control:
	var c := Control.new()
	c.position = Vector2(500, 248)
	c.size = Vector2(436, 210)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(c)
	steps_box.append(c)
	return c


func _build_look_step() -> void:
	var box := _step_box()
	_box(box, Rect2(Vector2.ZERO, box.size), _style(Color(NAVY, 0.9), EDGE, 1, 6, 8))
	# race: shown, locked
	_text(box, "Race", Vector2(18, 4), DIM)
	_tex(box, _icon("lock"), Rect2(166, 6, 18, 18))
	_text(box, "%s, the start race" % HD2DLook.race_name(look.race), Vector2(190, 4), MUTED)
	_box(box, Rect2(12, 30, 412, 1), _style(Color(EDGE, 0.8), Color(0, 0, 0, 0), 0, 0))
	var keys := ["skin", "hair", "hair_color", "eyes", "eye_color"]
	for i in keys.size():
		var key: String = keys[i]
		var y := 34.0 + i * 35.0
		var bg := _box(box, Rect2(4, y, 428, 33), _style(NAVY_HI, Color(0, 0, 0, 0), 0, 3))
		_box(bg, Rect2(0, 0, 3, 33), _style(GOLD, Color(0, 0, 0, 0), 0, 0))
		var lab := _text(box, String(LABELS[key]), Vector2(18, y - 1), MUTED)
		var val := _text(box, "", Vector2(18, y + 14), CREAM, F_BOLD)
		var la := _tex(box, _icon("left"), Rect2(142, y + 6, 20, 20))
		var ra := _tex(box, _icon("right"), Rect2(404, y + 6, 20, 20))
		var idx := ROWS.find(key)
		_hit(box, Rect2(136, y, 32, 33), func() -> void: _set_row(idx); _change(-1))
		_hit(box, Rect2(398, y, 32, 33), func() -> void: _set_row(idx); _change(1))
		var count := _count(key)
		var marks: Array = []
		var swatch_row := key in ["skin", "hair_color", "eye_color"]
		var step := 230.0 / float(count) if swatch_row else 24.0
		var x0 := 170.0 + (0.0 if swatch_row else (226.0 - step * count) / 2.0)
		for k in count:
			var cell := Rect2(x0 + k * step, y + 7, minf(step - 5, 20), 19)
			if swatch_row:
				var ring := _box(box, cell.grow(3), _style(Color(0, 0, 0, 0), GOLD_HI, 2, 4))
				var sw := _box(box, cell, _style(_colors(key)[k], Color(0, 0, 0, 0.6), 1, 3))
				marks.append([ring, sw])
			else:
				var m := _tex(box, _icon("pip"), Rect2(x0 + k * step, y + 6, 20, 20))
				marks.append([m, m])
			var which := k
			_hit(box, cell.grow(2), func() -> void: _set_row(idx); _pick(key, which))
		row_nodes[key] = {"bg": bg, "label": lab, "value": val, "marks": marks, "arrows": [la, ra]}


func _count(key: String) -> int:
	match key:
		"skin":
			return HD2DLook.SKINS.size()
		"hair":
			return HD2DLook.style_names().size()
		"hair_color":
			return HD2DLook.HAIR_COLORS.size()
		"eyes":
			return HD2DLook.EYES.size()
		"eye_color":
			return HD2DLook.EYE_COLORS.size()
	return 1


func _colors(key: String) -> Array:
	match key:
		"skin":
			return HD2DLook.SKINS
		"hair_color":
			return HD2DLook.HAIR_COLORS
		"eye_color":
			return HD2DLook.EYE_COLORS
	return []


func _index(key: String) -> int:
	match key:
		"skin":
			return look.skin
		"hair":
			return look.hair
		"hair_color":
			return look.hair_color
		"eyes":
			return look.eyes
		"eye_color":
			return look.eye_color
	return 0


# --- step 2: path ----------------------------------------------------------------------------------------------------

func _build_path_step() -> void:
	var box := _step_box()
	for i in HD2DLook.PATHS.size():
		var id: String = HD2DLook.PATHS[i]
		var r := Rect2(0, i * 72.0, 436, 66)
		var p := _box(box, r, _style(NAVY))
		var em_bg := _box(box, Rect2(12, r.position.y + 11, 44, 44), _style((HD2DLook.PATH_COLORS[id] as Color).darkened(0.35), Color(0, 0, 0, 0), 0, 4))
		var em := _tex(box, _icon(id), Rect2(18, r.position.y + 17, 32, 32))
		var t := _text(box, String(HD2DLook.PATH_NAMES[id]), Vector2(70, r.position.y + 7), GOLD_HI, F_BOLD)
		var b := _text(box, String(PATH_BLURBS[id]), Vector2(70, r.position.y + 33), CREAM)
		var which := id
		_hit(box, r, func() -> void: _set_row(ROWS.find("path")); _pick("path", HD2DLook.PATHS.find(which)))
		path_cards[id] = {"panel": p, "title": t, "blurb": b, "emblem": em, "emblem_bg": em_bg}


# --- step 3: name ----------------------------------------------------------------------------------------------------

func _build_name_step() -> void:
	var box := _step_box()
	_box(box, Rect2(Vector2.ZERO, box.size), _style(Color(NAVY, 0.9), EDGE, 1, 6, 8))
	_text(box, "Your name", Vector2(18, 4), MUTED)
	name_edit = LineEdit.new()
	name_edit.position = Vector2(14, 26)
	name_edit.size = Vector2(260, 42)
	name_edit.max_length = 12
	name_edit.placeholder_text = DEFAULT_NAME
	name_edit.text = look.name
	name_edit.add_theme_font_override(&"font", F_BOLD)
	name_edit.add_theme_color_override(&"font_color", CREAM)
	name_edit.add_theme_color_override(&"font_placeholder_color", Color(MUTED, 0.6))
	name_edit.add_theme_color_override(&"caret_color", GOLD_HI)
	name_edit.add_theme_color_override(&"selection_color", Color(GOLD, 0.35))
	var sb := _style(INK, Color(GOLD, 0.45), 0, 3)
	sb.border_width_bottom = 2
	sb.content_margin_left = 12
	sb.content_margin_top = 8
	var sbf := sb.duplicate() as StyleBoxFlat
	sbf.border_color = GOLD_HI
	sbf.border_width_bottom = 3
	name_edit.add_theme_stylebox_override(&"normal", sb)
	name_edit.add_theme_stylebox_override(&"focus", sbf)
	name_edit.text_changed.connect(func(t: String) -> void:
		look.name = t.strip_edges() if t.strip_edges() != "" else DEFAULT_NAME
		_refresh())
	name_edit.text_submitted.connect(func(_t: String) -> void:
		name_edit.release_focus()
		_set_row(ROWS.find("begin")))
	name_edit.focus_entered.connect(func() -> void:
		if ROWS[row] != "name":
			row = ROWS.find("name")
			_refresh())
	box.add_child(name_edit)
	_text(box, "Or pick one", Vector2(18, 72), MUTED)
	for j in 2:
		var names: Array = BOY_NAMES if j == 0 else GIRL_NAMES
		for i in names.size():
			var r := Rect2(14 + i * 69, 94 + j * 34, 64, 28)
			_box(box, r, _style(NAVY_HI, EDGE, 1, 3))
			var l := _text(box, String(names[i]), r.position + Vector2(0, 4), CREAM)
			l.size = Vector2(64, 22)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var nm := String(names[i])
			_hit(box, r, func() -> void: _use_name(nm))
	summary = _text(box, "", Vector2(18, 168), CREAM)
	summary.size = Vector2(400, 40)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.add_theme_constant_override(&"line_spacing", -4)


func _use_name(nm: String) -> void:
	name_edit.text = nm
	look.name = nm
	_set_row(ROWS.find("name"), false)


# --- buttons ---------------------------------------------------------------------------------------------------------

func _button(text: String, r: Rect2, cb: Callable, kind := "ghost") -> Button:
	var b := Button.new()
	b.text = text
	b.position = r.position
	b.size = r.size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override(&"font", F_BOLD)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_skin_button(b, kind)
	b.pressed.connect(cb)
	ui.add_child(b)
	return b


func _skin_button(b: Button, kind: String) -> void:
	var n: StyleBoxFlat
	var h: StyleBoxFlat
	var pr: StyleBoxFlat
	var fc := CREAM
	if kind == "gold":
		n = _style(GOLD, GOLD_HI, 2, 5, 8)
		h = _style(GOLD_HI, Color.WHITE, 2, 5, 10)
		pr = _style(Color("d9a94a"), GOLD_HI, 2, 5, 4)
		fc = INK
	elif kind == "next":
		n = _style(NAVY_HI, GOLD, 2, 5, 6)
		h = _style(Color("26306a"), GOLD_HI, 2, 5, 8)
		pr = _style(NAVY, GOLD, 2, 5, 2)
		fc = GOLD_HI
	else:
		n = _style(Color(NAVY, 0.85), EDGE, 1, 5)
		h = _style(NAVY_HI, MUTED, 1, 5)
		pr = _style(NAVY, EDGE, 1, 5)
	b.add_theme_stylebox_override(&"normal", n)
	b.add_theme_stylebox_override(&"hover", h)
	b.add_theme_stylebox_override(&"pressed", pr)
	b.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override(&"disabled", n)
	for s in [&"font_color", &"font_focus_color", &"font_disabled_color"]:
		b.add_theme_color_override(s, fc)
	b.add_theme_font_override(&"font", F_BOLD_INK if kind == "gold" else F_BOLD)
	b.add_theme_color_override(&"font_hover_color", INK if kind == "gold" else CREAM)
	b.add_theme_color_override(&"font_pressed_color", INK if kind == "gold" else GOLD_HI)


func _build_buttons() -> void:
	_button("Random", Rect2(500, 470, 112, 46), _random)
	_button("Back", Rect2(620, 470, 96, 46), _cancel)
	primary_glow = _box(ui, Rect2(724, 464, 212, 58), _style(Color(GOLD, 0.0), Color(GOLD_HI, 0.0), 0, 8))
	primary = _button("Next", Rect2(730, 470, 200, 46), _primary, "next")


func _build_flourish() -> void:
	swell = TextureRect.new()
	swell.texture = _gradient([Color(1, 1, 1, 1), Color(0.85, 0.95, 1.0, 0.7), Color(0.6, 0.85, 1.0, 0)], true)
	swell.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	swell.stretch_mode = TextureRect.STRETCH_SCALE
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	swell.material = mat
	swell.size = Vector2(200, 200)
	swell.pivot_offset = swell.size / 2.0
	swell.position = Vector2(127, 160) - swell.pivot_offset  # on the hero's chest
	swell.scale = Vector2(0.05, 0.05)
	swell.modulate.a = 0.0
	swell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(swell)
	# a column of light over the hero (2D, additive: a transparent 3D stage cannot add light onto the page)
	beam = TextureRect.new()
	var bt := GradientTexture2D.new()
	var bg := Gradient.new()
	bg.offsets = PackedFloat32Array([0.0, 0.35, 0.5, 0.65, 1.0])
	bg.colors = PackedColorArray([Color(0.5, 0.8, 1, 0), Color(0.6, 0.85, 1, 0.35), Color(1, 1, 1, 1), Color(0.6, 0.85, 1, 0.35), Color(0.5, 0.8, 1, 0)])
	bt.gradient = bg
	bt.width = 64
	bt.height = 4
	bt.fill_from = Vector2(0, 0)
	bt.fill_to = Vector2(1, 0)
	beam.texture = bt
	beam.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	beam.stretch_mode = TextureRect.STRETCH_SCALE
	beam.material = mat
	beam.size = Vector2(60, 230)
	beam.pivot_offset = Vector2(30, 230)
	beam.position = Vector2(127 - 30, 196 - 230)  # stands on the hero's feet
	beam.scale = Vector2(0.0, 1.0)
	beam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(beam)
	move_child(beam, swell.get_index())
	white = ColorRect.new()
	white.color = Color(1.0, 0.99, 0.95, 0.0)
	white.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(white)


# --- input -----------------------------------------------------------------------------------------------------------

## While the name box has the keyboard, only non-typing keys (arrows, pad) leave it; letters stay typing.
func _input(e: InputEvent) -> void:
	if _leaving or name_edit == null or not name_edit.has_focus():
		return
	if e is InputEventKey and (e as InputEventKey).unicode != 0:
		return
	if e.is_action_pressed(&"ui_up"):
		name_edit.release_focus()
		_set_row(ROWS.find("path"))
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed(&"ui_down"):
		name_edit.release_focus()
		_set_row(ROWS.find("begin"))
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed(&"ui_cancel"):
		name_edit.release_focus()
		_go_step(1)
		get_viewport().set_input_as_handled()


func _unhandled_input(e: InputEvent) -> void:
	if _leaving or name_edit.has_focus():
		return
	var key: String = ROWS[row]
	if e.is_action_pressed(&"ui_up"):
		if key == "path" and HD2DLook.PATHS.find(look.path) > 0:
			_change(-1)
		else:
			_set_row(maxi(0, row - 1))
	elif e.is_action_pressed(&"ui_down"):
		if key == "path" and HD2DLook.PATHS.find(look.path) < HD2DLook.PATHS.size() - 1:
			_change(1)
		else:
			_set_row(mini(ROWS.size() - 1, row + 1))
	elif e.is_action_pressed(&"ui_left"):
		_change(-1)
	elif e.is_action_pressed(&"ui_right"):
		_change(1)
	elif e.is_action_pressed(&"ui_accept"):
		_primary()
	elif e.is_action_pressed(&"ui_cancel"):
		_cancel()
	else:
		return
	get_viewport().set_input_as_handled()


func _set_row(i: int, focus_name := true) -> void:
	row = clampi(i, 0, ROWS.find("eye_color") if look_only else ROWS.size() - 1)
	if ROWS[row] == "name" and focus_name and not name_edit.has_focus():
		name_edit.grab_focus()
		name_edit.caret_column = name_edit.text.length()
	elif ROWS[row] != "name" and name_edit.has_focus():
		name_edit.release_focus()
	_refresh()


func _go_step(step: int) -> void:
	_set_row(ROWS.find(String(STEP_FIRST[step])), false)


func _primary() -> void:
	var step := int(STEP_OF[ROWS[row]])
	if look_only:
		_begin()
	elif step < 2:
		_go_step(step + 1)
	else:
		_begin()


func _cancel() -> void:
	var step := int(STEP_OF[ROWS[row]])
	if step > 0:
		_go_step(step - 1)
	else:
		_back()


func _change(d: int) -> void:
	var key: String = ROWS[row]
	match key:
		"path":
			_pick(key, wrapi(HD2DLook.PATHS.find(look.path) + d, 0, HD2DLook.PATHS.size()))
		"skin", "hair", "hair_color", "eyes", "eye_color":
			_pick(key, wrapi(_index(key) + d, 0, _count(key)))
		"name":
			var all: Array = BOY_NAMES + GIRL_NAMES
			_use_name(String(all[wrapi(all.find(look.name) + d, 0, all.size())]))


func _pick(key: String, i: int) -> void:
	match key:
		"path":
			look.path = HD2DLook.PATHS[i]
		"skin":
			look.skin = i
		"hair":
			look.hair = i
		"hair_color":
			look.hair_color = i
		"eyes":
			look.eyes = i
		"eye_color":
			look.eye_color = i
	_refresh()


# --- refresh ---------------------------------------------------------------------------------------------------------

func _refresh() -> void:
	look.race = Roster.start_race()  # you start as Hunfolk; other races join as recruits (Jerome, Dec 17)
	var key: String = ROWS[row]
	var step := int(STEP_OF[key])
	for i in steps_box.size():
		steps_box[i].visible = i == step
	_style_tabs()
	var styles := HD2DLook.style_names()
	var values := {
		"skin": ("Hunfolk tan" if look.skin == HD2DLook.HUNFOLK_SKIN else "Tone %d" % (look.skin + 1)),
		"hair": styles[look.hair] if look.hair < styles.size() else "",
		"hair_color": HD2DLook.HAIR_COLOR_NAMES[look.hair_color],
		"eyes": HD2DLook.EYES[look.eyes],
		"eye_color": HD2DLook.EYE_COLOR_NAMES[look.eye_color],
	}
	for k: String in row_nodes:
		var n: Dictionary = row_nodes[k]
		var on := k == key
		(n["bg"] as Control).modulate.a = 1.0 if on else 0.0
		(n["label"] as Label).add_theme_color_override(&"font_color", GOLD if on else MUTED)
		(n["value"] as Label).text = String(values[k])
		for a: TextureRect in n["arrows"]:
			a.modulate = GOLD_HI if on else Color(DIM, 0.8)
		var cur := _index(k)
		var marks: Array = n["marks"]
		for i in marks.size():
			var pair: Array = marks[i]
			if pair[0] == pair[1]:  # a pip
				(pair[0] as Control).modulate = (GOLD_HI if on else CREAM) if i == cur else Color(DIM, 0.7)
			else:
				(pair[0] as Control).visible = i == cur
				(pair[1] as Control).modulate.a = 1.0 if (i == cur or on) else 0.7
	for id: String in path_cards:
		var c: Dictionary = path_cards[id]
		var chosen := id == look.path
		var focus := chosen and key == "path"
		var sb := _style(NAVY_HI if chosen else Color(NAVY, 0.9), GOLD_HI if focus else (Color(GOLD, 0.7) if chosen else EDGE),
			2 if chosen else 1, 6, 8 if chosen else 0)
		(c["panel"] as Panel).add_theme_stylebox_override(&"panel", sb)
		(c["title"] as Label).add_theme_color_override(&"font_color", GOLD_HI if chosen else MUTED)
		(c["blurb"] as Label).add_theme_color_override(&"font_color", CREAM if chosen else DIM)
		(c["emblem"] as Control).modulate = Color.WHITE if chosen else Color(1, 1, 1, 0.45)
		(c["emblem_bg"] as Control).modulate = Color.WHITE if chosen else Color(1, 1, 1, 0.5)
	var nm := look.name if look.name.strip_edges() != "" else DEFAULT_NAME
	card_name.text = nm
	card_name.scale = Vector2(2, 2) if nm.length() <= 9 else Vector2(1.5, 1.5)
	var pc: Color = HD2DLook.PATH_COLORS[look.path]
	card_path.text = String(HD2DLook.PATH_NAMES[look.path])
	card_path_chip.add_theme_stylebox_override(&"panel", _style(pc.darkened(0.45), Color(pc, 0.9), 1, 3))
	cap_emblem.texture = _icon(look.path)
	cap_title.text = String(HD2DLook.PATH_NAMES[look.path])
	cap_line.text = String(PATH_BLURBS[look.path])
	summary.text = "%s, a %s %s, sets out from Suiren." % [nm, HD2DLook.race_name(look.race), String(HD2DLook.PATH_NAMES[look.path])]
	var final := step == 2 or look_only
	primary.text = "Begin" if final else "Next"
	_skin_button(primary, "gold" if final else "next")
	portrait.show_look(look)
	look.apply(hero.sprite)


func _process(delta: float) -> void:
	_turn_t += delta
	if _turn_t > 1.5 and not _leaving:  # a slow turn: one facing every 1.5 s
		_turn_t = 0.0
		_turn_i = (_turn_i + 1) % 8
	var dirs := ["s", "se", "e", "ne", "n", "nw", "w", "sw"]
	if not _leaving:
		hero.facing = dirs[_turn_i]
		hero.sprite.play("idle", hero.facing)
	if glyph:
		glyph.rotation.y += delta * 0.25
	_pulse += delta
	var on_begin: bool = ROWS[row] == "begin"
	var a := (0.45 + 0.3 * sin(_pulse * 4.0)) if on_begin else 0.0
	primary_glow.add_theme_stylebox_override(&"panel", _style(Color(GOLD, a * 0.3), Color(GOLD_HI, a), 2, 8))


func _random() -> void:
	var r := RandomNumberGenerator.new()
	r.randomize()
	look.path = HD2DLook.PATHS[r.randi() % HD2DLook.PATHS.size()]
	look.skin = r.randi() % HD2DLook.SKINS.size()
	look.hair = r.randi() % HD2DLook.style_names().size()
	look.hair_color = r.randi() % HD2DLook.HAIR_COLORS.size()
	look.eyes = r.randi() % HD2DLook.EYES.size()
	look.eye_color = r.randi() % HD2DLook.EYE_COLORS.size()
	_refresh()


func _back() -> void:
	if not _leaving:
		get_tree().change_scene_to_file(START_SCENE)


## Begin: save the choice for the slice, then the hero becomes light (a pillar of Essence, a white-hot sprite, a bloom
## that swells into a white-out) and Suiren opens. About one second.
func _begin() -> void:
	if _leaving:
		return
	_leaving = true
	if name_edit.has_focus():
		name_edit.release_focus()
	if not look_only:
		look.name = name_edit.text.strip_edges() if name_edit.text.strip_edges() != "" else DEFAULT_NAME
	look.race = Roster.start_race()
	HD2DSave.boot = {"mode": "new", "look": look}
	hero.facing = "s"
	hero.sprite.play("idle", "s")
	RenderingServer.set_default_clear_color(Color(1.0, 0.99, 0.95))  # no dark frame while Suiren loads; the slice puts it back
	hero.sprite.mat.set_shader_parameter(&"self_light", 0.0)  # a tween needs the parameter set first
	var tw := create_tween().set_parallel(true)
	tw.tween_property(hero.sprite.mat, "shader_parameter/self_light", 3.0, 0.45).set_ease(Tween.EASE_IN)
	tw.tween_property(spot, "light_energy", 22.0, 0.5)
	tw.tween_property(beam, "scale:x", 1.0, 0.3).set_ease(Tween.EASE_OUT)
	tw.tween_property(beam, "scale:x", 3.0, 0.5).set_delay(0.3).set_ease(Tween.EASE_IN)
	tw.tween_property(swell, "modulate:a", 1.0, 0.25)
	tw.tween_property(swell, "scale", Vector2(6.5, 6.5), 0.85).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.tween_property(white, "color:a", 1.0, 0.6).set_delay(0.4).set_ease(Tween.EASE_IN)
	tw.chain().tween_interval(0.12)
	tw.chain().tween_callback(func() -> void: get_tree().change_scene_to_file(SLICE_SCENE))


# --- film for review ----------------------------------------------------------------------------------------------

func _film() -> void:
	var w := func(t: float) -> void: await get_tree().create_timer(t).timeout
	await w.call(1.6)
	# 1 Look
	var plan := [["skin", 3], ["hair", 7], ["hair_color", 5], ["eyes", 1], ["eye_color", 2]]
	for p in plan:
		_set_row(ROWS.find(String(p[0])))
		await w.call(0.35)
		for k in int(p[1]):
			_change(1)
			await w.call(0.32)
		await w.call(0.25)
	await w.call(1.2)
	# 2 Path: look at each, settle on Beast Tamer
	_primary()
	await w.call(1.6)
	_change(1)
	await w.call(1.6)
	_change(1)
	await w.call(2.2)
	# 3 Name: type one in
	_primary()
	await w.call(0.8)
	name_edit.text = ""
	for ch in "Jerome":
		name_edit.text += ch
		name_edit.text_changed.emit(name_edit.text)
		await w.call(0.14)
	await w.call(0.8)
	name_edit.text_submitted.emit(name_edit.text)
	await w.call(1.8)
	_begin()
