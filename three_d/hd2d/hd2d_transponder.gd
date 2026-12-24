class_name HD2DTransponder
extends CanvasLayer
## A transponder's readout at the Pale Keep's three lights (Jerome, Dec 23 8:25 PM, PP-S74): the class, how it fights,
## its move set and Divinity, a looping clip of the class in a fight, and how it builds Light Contracts with your
## Popples. Opened by stepping into a light (to look) and by E in a light once all three are seen (to choose).
## `await open(path, can_choose)` answers "choose" or "back". Data: data/transponders.json.
## Laid out in 960 x 540 design pixels at half scale, like the creator.

signal answered(what: String)

const DATA := "res://data/transponders.json"
const INK := Color("070a1a")
const NAVY := Color("0f1533")
const EDGE := Color("2b3566")
const GOLD := Color("f2c96b")
const GOLD_HI := Color("ffe39e")
const CREAM := Color("fff4dc")
const MUTED := Color("9aa3c8")
const F_UI := preload("res://assets/fonts/ui.fnt")
const F_BOLD := preload("res://assets/fonts/ui_bold.fnt")

var is_open := false
var auto_answer := ""        ## tests and films: answer by themselves after a moment
var auto_delay := 2.6
var snap_to := ""             ## films: save a picture of the first readout here
var _can_choose := false
var _data := {}
var _ui: Control
var _video: VideoStreamPlayer


func _ready() -> void:
	layer = 40
	var f := FileAccess.open(DATA, FileAccess.READ)
	if f:
		_data = JSON.parse_string(f.get_as_text())
	visible = false


func open(path: String, can_choose: bool) -> String:
	var d: Dictionary = _data.get(path, {})
	d["id"] = path
	if OS.get_cmdline_user_args().has("--verbose"):
		print("HD2D transponder: open ", path, " ", d.size())
	if d.is_empty():
		return "back"
	_can_choose = can_choose
	_build(d)
	visible = true
	is_open = true
	_ui.modulate.a = 0.0
	create_tween().tween_property(_ui, "modulate:a", 1.0, 0.25)
	if snap_to != "":
		var where := snap_to
		snap_to = ""
		get_tree().create_timer(1.2).timeout.connect(func() -> void:
			get_viewport().get_texture().get_image().save_png(where))
	if auto_answer != "":
		get_tree().create_timer(auto_delay).timeout.connect(func() -> void:
			if is_open:
				_answer("choose" if _can_choose and auto_answer == "choose" else "back"))
	var what: String = await answered
	return what


func _answer(what: String) -> void:
	if not is_open:
		return
	is_open = false
	if _video:
		_video.stop()
	visible = false
	for c in get_children():
		c.queue_free()
	answered.emit(what)


func _unhandled_input(e: InputEvent) -> void:
	if not is_open:
		return
	if _can_choose and (e.is_action_pressed(&"hd2d_contract") or e.is_action_pressed(&"ui_accept")):
		_answer("choose")
	elif e.is_action_pressed(&"ui_cancel") or (not _can_choose and (e.is_action_pressed(&"hd2d_contract") or e.is_action_pressed(&"ui_accept"))):
		_answer("back")
	else:
		return
	get_viewport().set_input_as_handled()


func _label(parent: Control, text: String, pos: Vector2, col: Color, bold := false, width := 0.0, big := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override(&"font", F_BOLD if bold else F_UI)
	l.add_theme_color_override(&"font_color", col)
	l.position = pos
	if big:
		l.scale = Vector2(2, 2)
	if width > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(width, 0)
	parent.add_child(l)
	if width > 0.0:
		l.size = Vector2(width, 0)
	return l


func _panel(parent: Control, pos: Vector2, size: Vector2, bg: Color, edge: Color, w := 1) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(w)
	sb.set_corner_radius_all(4)
	p.add_theme_stylebox_override(&"panel", sb)
	p.position = pos
	p.size = size
	parent.add_child(p)
	return p


func _build(d: Dictionary) -> void:
	for c in get_children():
		c.queue_free()
	var col := Color(String(d.get("col", "ffe39e")))
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_ui = Control.new()
	_ui.size = Vector2(960, 540)
	_ui.scale = Vector2(0.5, 0.5)
	root.add_child(_ui)
	var dim := ColorRect.new()
	dim.color = Color(INK, 0.55)
	dim.size = Vector2(960, 540)
	_ui.add_child(dim)
	var box := _panel(_ui, Vector2(60, 30), Vector2(840, 480), Color(NAVY, 0.96), Color(col, 0.9), 2)
	var band := ColorRect.new()
	band.color = Color(col, 0.85)
	band.position = Vector2(2, 2)
	band.size = Vector2(836, 6)
	box.add_child(band)
	var art := load("res://assets/sprites/keep/transponder_%s_art.png" % String(d.get("id", ""))) as Texture2D
	var tx := 28.0
	if art:
		var tr := TextureRect.new()
		tr.texture = art
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.position = Vector2(22, 14)
		tr.size = Vector2(96, 96)
		box.add_child(tr)
		tx = 128.0
	_label(box, "TRANSPONDER", Vector2(tx, 22), Color(col, 1.0), true)
	_label(box, String(d["name"]), Vector2(tx, 40), GOLD_HI, true, 0.0, true)
	_label(box, String(d["style"]), Vector2(tx, 84), CREAM, false, 476.0 - tx)
	# the clip: this class in a fight, looping
	var frame := _panel(box, Vector2(26, 132), Vector2(452, 256), INK, Color(col, 0.7), 2)
	_video = VideoStreamPlayer.new()
	var vs := load(String(d.get("clip", ""))) as VideoStream
	if vs:
		_video.stream = vs
		_video.position = Vector2(2, 2)
		_video.size = Vector2(448, 252)
		_video.expand = true
		_video.loop = true
		_video.autoplay = true
		_video.volume_db = -80.0
		frame.add_child(_video)
	_label(box, "How it fights, from a real fight", Vector2(28, 394), MUTED)
	# the move set
	var x := 504.0
	_label(box, "MOVES", Vector2(x, 22), Color(col, 1.0), true)
	var y := 44.0
	for m in d.get("moves", []):
		var key := _panel(box, Vector2(x, y + 2), Vector2(22, 20), Color(EDGE, 1.0), Color(col, 0.6))
		_label(key, String(m[0]), Vector2(6, 1), GOLD_HI, true)
		_label(box, String(m[1]), Vector2(x + 30, y), CREAM, true)
		_label(box, String(m[2]), Vector2(x + 30, y + 18), MUTED, false, 290)
		y += 48.0
	var dv: Array = d.get("divinity", ["", ""])
	_label(box, "DIVINITY", Vector2(x, y + 4), Color(col, 1.0), true)
	_label(box, "%s: %s" % [dv[0], dv[1]], Vector2(x, y + 22), CREAM, false, 320)
	y += 76.0
	_label(box, "LIGHT CONTRACT", Vector2(x, y + 4), Color(col, 1.0), true)
	_label(box, String(d.get("contract", "")), Vector2(x, y + 22), CREAM, false, 320)
	# what to press
	var hint := "E  Choose this path      Esc  Keep looking" if _can_choose else "E  Close"
	_label(box, hint, Vector2(504, 446), GOLD if _can_choose else MUTED, true)
