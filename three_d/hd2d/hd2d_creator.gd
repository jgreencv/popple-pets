class_name HD2DCreator
extends Control
## HD-2D character creator: name, race, class path, skin, hairstyle, hair colour, eyes, eye colour.
## Left: the portrait (HD2DPortrait) and the 30 px hero turning under a lamp in a small lit 3D stage, so you see the
## look exactly as the world will light it. Right: one row per choice; Up / Down pick a row, Left / Right change it,
## or click the arrows. Begin saves (HD2DSave) and opens the Suiren slice as this character.

const SLICE_SCENE := "res://three_d/hd2d/hd2d_slice.tscn"
const START_SCENE := "res://three_d/hd2d/hd2d_start.tscn"
const ROWS := ["name", "race", "path", "skin", "hair", "hair_color", "eyes", "eye_color"]
const LABELS := {"name": "Name", "race": "Race", "path": "Path", "skin": "Skin", "hair": "Hair",
	"hair_color": "Hair colour", "eyes": "Eyes", "eye_color": "Eye colour"}
const GOLD := Color("ffe39e")
const CREAM := Color(1, 0.96, 0.88)

var look := HD2DLook.new()
var row := 1
var portrait: HD2DPortrait
var name_edit: LineEdit
var values: Dictionary = {}     ## row -> Label
var swatches: Dictionary = {}   ## row -> ColorRect
var marks: Dictionary = {}      ## row -> Label (the cursor)
var about: Label
var hero: HD2DHero
var stage: SubViewport
var _turn_t := 0.0
var _turn_i := 0
var _args := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("10132a")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var title := _label("Make your tamer", Vector2(16, 8), GOLD)
	title.scale = Vector2(2, 2)
	_build_left()
	_build_rows()
	_build_buttons()
	_refresh()
	if String(_args.get("film", "")) == "creator":
		_film.call_deferred()


func _label(t: String, at: Vector2, col := CREAM) -> Label:
	var l := Label.new()
	l.text = t
	l.position = at
	l.add_theme_color_override(&"font_color", col)
	l.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.6))
	add_child(l)
	return l


func _panel(r: Rect2) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.13, 0.25, 0.95)
	sb.border_color = Color(0.36, 0.42, 0.64)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	p.add_theme_stylebox_override(&"panel", sb)
	p.position = r.position
	p.size = r.size
	add_child(p)
	return p


func _build_left() -> void:
	_panel(Rect2(14, 36, 146, 222))
	portrait = HD2DPortrait.new()
	portrait.position = Vector2(39, 42)
	portrait.size = Vector2(96, 96)
	add_child(portrait)
	# a little lit stage with the 30 px hero turning on it
	stage = SubViewport.new()
	stage.size = Vector2i(256, 220)
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_DISABLED
	add_child(stage)
	var tr := TextureRect.new()
	tr.texture = stage.get_texture()
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE  # before the size, or the texture's size wins
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.position = Vector2(23, 144)
	tr.size = Vector2(128, 110)
	add_child(tr)
	var lean := deg_to_rad(36.0)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.75
	cam.rotation = Vector3(-lean, 0, 0)
	cam.position = Vector3(0, 0.95, 0) + Vector3(0, sin(lean), cos(lean)) * 10.0
	stage.add_child(cam)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.47, 0.62)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-35), 0)
	key.light_color = Color(1.0, 0.9, 0.75)
	key.light_energy = 1.3
	key.shadow_enabled = true
	stage.add_child(key)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-1.2, 1.6, 0.8)
	lamp.light_color = HD2DLight.ESSENCE
	lamp.light_energy = 1.2
	lamp.omni_range = 4.0
	stage.add_child(lamp)
	var floor_mi := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.08
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("3a4a3a")
	disc.material = fm
	floor_mi.mesh = disc
	floor_mi.position.y = -0.04
	stage.add_child(floor_mi)
	hero = HD2DHero.new()
	hero.input_enabled = false
	stage.add_child(hero)
	hero.setup(lean)
	hero.set_physics_process(false)
	hero.sprite.set_rim(0.4)


func _build_rows() -> void:
	_panel(Rect2(170, 36, 296, 222))
	for i in ROWS.size():
		var key: String = ROWS[i]
		var y := 42.0 + i * 18.0
		marks[key] = _label(">", Vector2(176, y), GOLD)
		_label(String(LABELS[key]), Vector2(186, y))
		if key == "name":
			name_edit = LineEdit.new()
			name_edit.position = Vector2(268, y - 2)
			name_edit.size = Vector2(150, 16)
			name_edit.max_length = 12
			name_edit.text = look.name
			name_edit.text_changed.connect(func(t: String) -> void:
				look.name = t.strip_edges() if t.strip_edges() != "" else "Zeke"
				_refresh())
			name_edit.focus_entered.connect(func() -> void: row = 0; _refresh())
			add_child(name_edit)
			continue
		if key == "race":  # fixed: you start as Hunfolk, other races join as recruits
			values[key] = _label("", Vector2(280, y))
			continue
		var lb := Button.new()
		lb.text = "<"
		lb.flat = true
		lb.position = Vector2(262, y - 3)
		lb.focus_mode = Control.FOCUS_NONE
		lb.pressed.connect(func() -> void: row = i; _change(-1))
		add_child(lb)
		values[key] = _label("", Vector2(280, y))
		var rb := Button.new()
		rb.text = ">"
		rb.flat = true
		rb.position = Vector2(400, y - 3)
		rb.focus_mode = Control.FOCUS_NONE
		rb.pressed.connect(func() -> void: row = i; _change(1))
		add_child(rb)
		if key in ["skin", "hair_color", "eye_color"]:
			var sw := ColorRect.new()
			sw.position = Vector2(420, y + 1)
			sw.size = Vector2(12, 10)
			add_child(sw)
			swatches[key] = sw
	about = _label("", Vector2(180, 188), Color(0.82, 0.86, 1.0))
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size = Vector2(278, 0)
	about.size = Vector2(278, 44)
	about.add_theme_constant_override(&"line_spacing", -2)


func _build_buttons() -> void:
	var specs := [["Random", _random, Vector2(176, 238)], ["Back", _back, Vector2(236, 238)],
		["Begin in Suiren", _begin, Vector2(326, 238)]]
	for s in specs:
		var b := Button.new()
		b.text = String(s[0])
		b.position = s[2]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(s[1])
		add_child(b)


func _unhandled_input(e: InputEvent) -> void:
	if name_edit.has_focus():
		if e.is_action_pressed(&"ui_down") or e.is_action_pressed(&"ui_accept"):
			name_edit.release_focus()
			row = 2
			_refresh()
			get_viewport().set_input_as_handled()
		return
	if e.is_action_pressed(&"ui_up"):
		row = (row - 1 + ROWS.size()) % ROWS.size()
		if ROWS[row] == "race":
			row -= 1
		if row == 0:
			name_edit.grab_focus()
		_refresh()
	elif e.is_action_pressed(&"ui_down"):
		row = (row + 1) % ROWS.size()
		if ROWS[row] == "race":
			row += 1
		_refresh()
	elif e.is_action_pressed(&"ui_left"):
		_change(-1)
	elif e.is_action_pressed(&"ui_right"):
		_change(1)
	elif e.is_action_pressed(&"ui_accept"):
		_begin()
	elif e.is_action_pressed(&"ui_cancel"):
		_back()


func _change(d: int) -> void:
	var key: String = ROWS[row]
	match key:
		"race":
			look.race = Roster.start_race()  # you start as Hunfolk; other races join as recruits (Jerome, Dec 17)
		"path":
			look.path = HD2DLook.PATHS[wrapi(HD2DLook.PATHS.find(look.path) + d, 0, HD2DLook.PATHS.size())]
		"skin":
			look.skin = wrapi(look.skin + d, 0, HD2DLook.SKINS.size())
		"hair":
			look.hair = wrapi(look.hair + d, 0, HD2DLook.style_names().size())
		"hair_color":
			look.hair_color = wrapi(look.hair_color + d, 0, HD2DLook.HAIR_COLORS.size())
		"eyes":
			look.eyes = wrapi(look.eyes + d, 0, HD2DLook.EYES.size())
		"eye_color":
			look.eye_color = wrapi(look.eye_color + d, 0, HD2DLook.EYE_COLORS.size())
	_refresh()


func _refresh() -> void:
	for i in ROWS.size():
		(marks[ROWS[i]] as Label).visible = i == row
	var styles := HD2DLook.style_names()
	look.race = Roster.start_race()
	(values["race"] as Label).text = "%s  (others join later)" % HD2DLook.race_name(look.race)
	(values["path"] as Label).text = String(HD2DLook.PATH_NAMES[look.path])
	(values["skin"] as Label).text = "Tone %d of %d" % [look.skin + 1, HD2DLook.SKINS.size()]
	(values["hair"] as Label).text = "%s (%d of %d)" % [styles[look.hair], look.hair + 1, styles.size()]
	(values["hair_color"] as Label).text = HD2DLook.HAIR_COLOR_NAMES[look.hair_color]
	(values["eyes"] as Label).text = HD2DLook.EYES[look.eyes]
	(values["eye_color"] as Label).text = HD2DLook.EYE_COLOR_NAMES[look.eye_color]
	(swatches["skin"] as ColorRect).color = HD2DLook.SKINS[look.skin]
	(swatches["hair_color"] as ColorRect).color = HD2DLook.HAIR_COLORS[look.hair_color]
	(swatches["eye_color"] as ColorRect).color = HD2DLook.EYE_COLORS[look.eye_color]
	about.text = "%s\n%s" % [HD2DLook.race_line(look.race), HD2DLook.PATH_LINES[look.path]]
	portrait.show_look(look)
	look.apply(hero.sprite)


func _process(delta: float) -> void:
	_turn_t += delta
	if _turn_t > 0.9:
		_turn_t = 0.0
		_turn_i = (_turn_i + 1) % 8
	var dirs := ["s", "se", "e", "ne", "n", "nw", "w", "sw"]
	hero.facing = dirs[_turn_i]
	hero.sprite.play("walk" if _turn_i % 2 == 0 else "idle", hero.facing)


func _random() -> void:
	var r := RandomNumberGenerator.new()
	r.randomize()
	look.race = Roster.start_race()
	look.path = HD2DLook.PATHS[r.randi() % HD2DLook.PATHS.size()]
	look.skin = r.randi() % HD2DLook.SKINS.size()
	look.hair = r.randi() % HD2DLook.style_names().size()
	look.hair_color = r.randi() % HD2DLook.HAIR_COLORS.size()
	look.eyes = r.randi() % HD2DLook.EYES.size()
	look.eye_color = r.randi() % HD2DLook.EYE_COLORS.size()
	_refresh()


func _back() -> void:
	get_tree().change_scene_to_file(START_SCENE)


func _begin() -> void:
	look.name = name_edit.text.strip_edges() if name_edit.text.strip_edges() != "" else "Zeke"
	HD2DSave.boot = {"mode": "new", "look": look}
	get_tree().change_scene_to_file(SLICE_SCENE)


# --- film for review ----------------------------------------------------------------------------------------------

func _film() -> void:
	var w := func(t: float) -> void: await get_tree().create_timer(t).timeout
	await w.call(1.0)
	name_edit.text = ""
	for ch in "Jerome":
		name_edit.text += ch
		name_edit.text_changed.emit(name_edit.text)
		await w.call(0.12)
	var plan := [["path", 2], ["skin", 3], ["hair", 7], ["hair_color", 6], ["eyes", 6], ["eye_color", 3]]
	for p in plan:
		row = ROWS.find(String(p[0]))
		_refresh()
		for k in int(p[1]):
			_change(1)
			await w.call(0.42)
		await w.call(0.3)
	# settle on one look to begin with: Hunfolk Beast Tamer, Swept fringe, Lake blue, Bright eyes
	look.race = "hunfolk"
	look.path = "beast_tamer"
	look.skin = 3
	look.hair = 7
	look.hair_color = 5
	look.eyes = 1
	look.eye_color = 2
	row = 2
	_refresh()
	await w.call(2.0)
	_begin()
