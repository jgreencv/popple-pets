class_name HD2DAwaken
extends Control
## The start of a new game (Jerome, Dec 23 8:25 PM, ALIGNMENT PP-S73): "we want a character scene when the game
## starts. You know, it has a little bit of the essence scene. And then it asks you, what is your name, adventurer?
## And then it cuts into like the kids cut scenes ... So that this way, you know, they've already signed their name."
## The Essence scene follows storyboard frame 1, The Spark: still dark water under a moonless sky, faint blue lights
## on the horizon, motes of Essence drifting in and gathering into one blue-white star over the water, its ring and
## reflection on the surface. Then the question, a name box and a few names to pick. Then the creator (look only),
## then the kids' cutscenes.
## Laid out in 960 x 540 design pixels at half scale, like the creator, in its navy, gold and cream.

const CREATOR_SCENE := "res://three_d/hd2d/hd2d_creator.tscn"
const START_SCENE := "res://three_d/hd2d/hd2d_start.tscn"
const QUESTION := "What is your name, adventurer?"
const NAMES := ["Sora", "Kai", "Leo", "Mika", "Yuna", "Lani"]
const DEFAULT_NAME := "Sora"

const INK := Color("070a1a")
const NAVY := Color("0f1533")
const NAVY_HI := Color("1a2350")
const EDGE := Color("2b3566")
const GOLD := Color("f2c96b")
const GOLD_HI := Color("ffe39e")
const CREAM := Color("fff4dc")
const MUTED := Color("9aa3c8")
const F_UI := preload("res://assets/fonts/ui.fnt")
const F_BOLD := preload("res://assets/fonts/ui_bold.fnt")

var ui: Control
var name_edit: LineEdit
var star: TextureRect
var ring: TextureRect
var reflect: ColorRect
var question: Label
var form: Control
var white: ColorRect
var motes: Array[TextureRect] = []
var asked := false
var _leaving := false
var _t := 0.0
var _args := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rng.seed = 13
	ui = Control.new()
	ui.size = Vector2(960, 540)
	ui.scale = Vector2(0.5, 0.5)
	add_child(ui)
	_sky_and_sea()
	_motes()
	_star()
	_form()
	white = ColorRect.new()
	white.color = Color(1.0, 0.99, 0.95, 0.0)
	white.size = Vector2(960, 540)
	white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(white)
	_play.call_deferred()


## Sky: deep navy to a dark blue horizon, a few far points of blue light. Sea: near-black water with slow ripples.
func _sky_and_sea() -> void:
	var img := Image.create(480, 270, false, Image.FORMAT_RGBA8)
	var horizon := 168
	for y in 270:
		for x in 480:
			var c: Color
			if y < horizon:
				c = Color("05071a").lerp(Color("141c4a"), pow(float(y) / horizon, 1.6))
				if _rng.randf() < 0.0018:
					c = Color(0.7, 0.8, 1.0, 1.0).lerp(c, _rng.randf_range(0.2, 0.7))  # a faint star
			else:
				var t := float(y - horizon) / float(270 - horizon)
				c = Color("0b1232").lerp(Color("03040d"), t)
				if (y - horizon) % 7 == 3 and (x + y * 5) % 23 < 14:
					c = c.lightened(0.06)  # ripple lines
			img.set_pixel(x, y, c)
	for i in 9:  # far blue lights on the horizon
		var x := _rng.randi_range(20, 460)
		for k in 2:
			img.set_pixel(x + k, horizon - 1, Color("6fa8ff"))
			img.set_pixel(x + k, horizon + 2, Color(0.4, 0.6, 1.0, 0.5))
	var bg := TextureRect.new()
	bg.texture = ImageTexture.create_from_image(img)
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.size = Vector2(960, 540)
	ui.add_child(bg)


## Motes of Essence that drift in from the dark and gather into the star.
func _motes() -> void:
	for i in 28:
		var m := TextureRect.new()
		m.texture = HD2DLight.star_texture()
		m.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		m.scale = Vector2(1.0, 1.0) * _rng.randf_range(0.6, 1.4)
		m.position = Vector2(_rng.randf_range(0, 960), _rng.randf_range(40, 320))
		m.modulate = Color(0.7, 0.85, 1.0, 0.0)
		ui.add_child(m)
		motes.append(m)


func _star() -> void:
	ring = TextureRect.new()
	var img := Image.create(80, 14, false, Image.FORMAT_RGBA8)
	for y in 14:
		for x in 80:
			var d := Vector2((x - 39.5) / 39.5, (y - 6.5) / 6.5).length()
			if absf(d - 0.85) < 0.12:
				img.set_pixel(x, y, Color(0.6, 0.8, 1.0, 0.8))
	ring.texture = ImageTexture.create_from_image(img)
	ring.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ring.size = Vector2(160, 28)
	ring.stretch_mode = TextureRect.STRETCH_SCALE
	ring.position = Vector2(400, 330)
	ring.modulate.a = 0.0
	ui.add_child(ring)
	reflect = ColorRect.new()
	reflect.color = Color(0.6, 0.8, 1.0, 0.0)
	reflect.size = Vector2(4, 56)
	reflect.position = Vector2(478, 350)
	ui.add_child(reflect)
	star = TextureRect.new()
	star.texture = HD2DLight.star_texture()
	star.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	star.stretch_mode = TextureRect.STRETCH_SCALE
	star.size = Vector2(54, 54)
	star.pivot_offset = Vector2(27, 27)
	star.position = Vector2(453, 262)
	star.modulate = Color(1, 1, 1, 0.0)
	ui.add_child(star)


func _form() -> void:
	question = Label.new()
	question.text = QUESTION
	question.add_theme_font_override(&"font", F_BOLD)
	question.add_theme_color_override(&"font_color", GOLD_HI)
	question.scale = Vector2(2, 2)
	question.size = Vector2(480, 30)
	question.position = Vector2(0, 92)
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question.modulate.a = 0.0
	ui.add_child(question)
	form = Control.new()
	form.position = Vector2(250, 384)
	form.size = Vector2(460, 140)
	form.modulate.a = 0.0
	form.visible = false
	ui.add_child(form)
	name_edit = LineEdit.new()
	name_edit.position = Vector2(80, 0)
	name_edit.size = Vector2(300, 44)
	name_edit.max_length = 12
	name_edit.placeholder_text = DEFAULT_NAME
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_edit.add_theme_font_override(&"font", F_BOLD)
	name_edit.add_theme_color_override(&"font_color", CREAM)
	name_edit.add_theme_color_override(&"font_placeholder_color", Color(MUTED, 0.6))
	name_edit.add_theme_color_override(&"caret_color", GOLD_HI)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(INK, 0.85)
	sb.border_color = GOLD_HI
	sb.border_width_bottom = 3
	sb.corner_radius_top_left = 3
	sb.corner_radius_top_right = 3
	sb.content_margin_top = 8
	name_edit.add_theme_stylebox_override(&"normal", sb)
	name_edit.add_theme_stylebox_override(&"focus", sb)
	name_edit.text_submitted.connect(func(_t: String) -> void: sign_name())
	form.add_child(name_edit)
	for i in NAMES.size():
		var b := Button.new()
		b.text = String(NAMES[i])
		b.add_theme_font_override(&"font", F_UI)
		b.add_theme_color_override(&"font_color", CREAM)
		var bs := StyleBoxFlat.new()
		bs.bg_color = NAVY_HI
		bs.border_color = EDGE
		bs.set_border_width_all(1)
		bs.set_corner_radius_all(3)
		b.add_theme_stylebox_override(&"normal", bs)
		var bh := bs.duplicate() as StyleBoxFlat
		bh.border_color = GOLD
		b.add_theme_stylebox_override(&"hover", bh)
		b.add_theme_stylebox_override(&"focus", bh)
		b.position = Vector2(i * 76, 60)
		b.size = Vector2(70, 28)
		var nm := String(NAMES[i])
		b.pressed.connect(func() -> void:
			name_edit.text = nm
			name_edit.grab_focus()
			name_edit.caret_column = nm.length())
		form.add_child(b)
	var hint := Label.new()
	hint.text = "Type a name, or pick one. Enter to sign it."
	hint.add_theme_font_override(&"font", F_UI)
	hint.add_theme_color_override(&"font_color", MUTED)
	hint.size = Vector2(460, 24)
	hint.position = Vector2(0, 104)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	form.add_child(hint)


func _process(delta: float) -> void:
	_t += delta
	if star:
		star.rotation = sin(_t * 0.8) * 0.05
		star.scale = Vector2.ONE * (1.0 + sin(_t * 2.2) * 0.04)


## The Essence scene, then the question. About six seconds before you can type.
func _play() -> void:
	var gather := Vector2(480, 289)
	for i in motes.size():
		var m := motes[i]
		var tw := m.create_tween()
		tw.tween_interval(_rng.randf_range(0.0, 1.4))
		tw.tween_property(m, "modulate:a", _rng.randf_range(0.5, 0.95), 0.8)
		tw.parallel().tween_property(m, "position", m.position + Vector2(0, -24), 1.6)
		tw.tween_property(m, "position", gather, _rng.randf_range(1.2, 2.0)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(m, "modulate:a", 0.0, 0.2)
	await get_tree().create_timer(3.4).timeout
	var tw2 := create_tween().set_parallel(true)
	tw2.tween_property(star, "modulate:a", 1.0, 0.6)
	tw2.tween_property(ring, "modulate:a", 1.0, 0.9)
	tw2.tween_property(reflect, "color:a", 0.35, 1.2)
	await tw2.finished
	await get_tree().create_timer(1.0).timeout
	var tw3 := create_tween()
	tw3.tween_property(question, "modulate:a", 1.0, 0.8)
	await tw3.finished
	form.visible = true
	var tw4 := create_tween()
	tw4.tween_property(form, "modulate:a", 1.0, 0.5)
	asked = true
	name_edit.grab_focus()
	if String(_args.get("film", "")) == "awaken" or _args.has("test"):
		await get_tree().create_timer(0.8).timeout
		for ch in String(_args.get("name", "Sora")):
			name_edit.text += ch
			await get_tree().create_timer(0.14).timeout
		await get_tree().create_timer(0.8).timeout
		sign_name()


## Your name is signed: the star flares, white fills the screen, and the creator opens with your name on its card.
func sign_name() -> void:
	if _leaving or not asked:
		return
	_leaving = true
	var nm := name_edit.text.strip_edges()
	HD2DSave.pending_name = nm if nm != "" else DEFAULT_NAME
	name_edit.release_focus()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(star, "scale", Vector2(5, 5), 0.8).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.tween_property(white, "color:a", 1.0, 0.7).set_delay(0.2)
	tw.chain().tween_callback(func() -> void:
		if _args.has("test"):
			print("HD2D awaken: name signed as ", HD2DSave.pending_name)
			get_tree().quit(0 if HD2DSave.pending_name == String(_args.get("name", "Sora")) else 1)
		else:
			get_tree().change_scene_to_file(CREATOR_SCENE))


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed(&"ui_cancel") and not _leaving:
		get_tree().change_scene_to_file(START_SCENE)
