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

const CREATOR_SCENE := "res://three_d/hd2d/hd2d_creator.tscn"  ## the look creator, now skipped
const SLICE_SCENE := "res://three_d/hd2d/hd2d_slice.tscn"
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


## The pick (Jerome, Dec 24: "the character creation screen is still buns ... better video game animation for when
## they pick their name ... initially, let's just have them pick between Sora and Mika"): the two heroes rise from the
## water on rings of light, under their painted faces. Left and right choose, and the one you lean to steps up in
## gold while the other goes still in the dark. Enter signs it: the name writes itself in letters of light, the star
## flies into your hero, and the kids' scenes begin. The look creator is skipped (it can come back as an option).
const HEROES := [
	{"id": "sora", "name": "Sora", "sheet": "res://assets/sprites/hd2d/set1/boy.json", "bust": "res://assets/anime/busts/sora_smile.webp", "line": "Laughs first, runs first. Never far from his handheld."},
	{"id": "mika", "name": "Mika", "sheet": "res://assets/sprites/hd2d/set1/girl.json", "bust": "res://assets/anime/busts/girl_smile.webp", "line": "Quick, curious and kind. The best player at Kaiolu Bay."},
]
var pick := 0
var _stands: Array[Dictionary] = []   ## per hero: root, sprite, ring, bust, plate, frames, sheet
var _sign: Label
var _sign_line: Label
var _hint: Label


func _form() -> void:
	question = Label.new()
	question.text = QUESTION
	question.add_theme_font_override(&"font", F_BOLD)
	question.add_theme_color_override(&"font_color", GOLD_HI)
	question.scale = Vector2(2, 2)
	question.size = Vector2(480, 30)
	question.position = Vector2(0, 40)
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question.modulate.a = 0.0
	ui.add_child(question)
	form = Control.new()
	form.size = Vector2(960, 540)
	form.modulate.a = 0.0
	form.visible = false
	form.mouse_filter = Control.MOUSE_FILTER_PASS
	ui.add_child(form)
	for i in HEROES.size():
		_stands.append(_stand(i, HEROES[i]))
	_sign = Label.new()
	_sign.add_theme_font_override(&"font", F_BOLD)
	_sign.add_theme_color_override(&"font_color", GOLD_HI)
	_sign.add_theme_color_override(&"font_shadow_color", Color(0.4, 0.6, 1.0, 0.8))
	_sign.add_theme_constant_override(&"shadow_offset_y", 2)
	_sign.scale = Vector2(4, 4)
	_sign.size = Vector2(240, 30)
	_sign.position = Vector2(0, 200)
	_sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sign.modulate.a = 0.0
	ui.add_child(_sign)
	_sign_line = Label.new()
	_sign_line.add_theme_font_override(&"font", F_UI)
	_sign_line.add_theme_color_override(&"font_color", CREAM)
	_sign_line.size = Vector2(960, 24)
	_sign_line.position = Vector2(0, 470)
	_sign_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	form.add_child(_sign_line)
	_hint = Label.new()
	_hint.text = "Left / Right to choose    Enter to begin"
	_hint.add_theme_font_override(&"font", F_UI)
	_hint.add_theme_color_override(&"font_color", MUTED)
	_hint.size = Vector2(960, 24)
	_hint.position = Vector2(0, 500)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	form.add_child(_hint)
	name_edit = LineEdit.new()  # kept for the tests and tools that read it; hidden
	name_edit.visible = false
	form.add_child(name_edit)


func _stand(i: int, h: Dictionary) -> Dictionary:
	var x := 300.0 if i == 0 else 660.0
	var root := Control.new()
	root.position = Vector2(x, 0)
	form.add_child(root)
	var bust := TextureRect.new()
	bust.texture = load(String(h["bust"]))
	bust.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bust.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bust.size = Vector2(260, 260)
	bust.position = Vector2(-130, 70)
	bust.modulate = Color(1, 1, 1, 0.0)
	root.add_child(bust)
	var ring := TextureRect.new()
	var img := Image.create(64, 14, false, Image.FORMAT_RGBA8)
	for y in 14:
		for xx in 64:
			var d := Vector2((xx - 31.5) / 31.5, (y - 6.5) / 6.5).length()
			if absf(d - 0.82) < 0.14:
				img.set_pixel(xx, y, Color(1, 1, 1, 0.9))
			elif d < 0.7:
				img.set_pixel(xx, y, Color(1, 1, 1, 0.18))
	ring.texture = ImageTexture.create_from_image(img)
	ring.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ring.stretch_mode = TextureRect.STRETCH_SCALE
	ring.size = Vector2(192, 42)
	ring.pivot_offset = Vector2(96, 21)
	ring.position = Vector2(-96, 392)
	ring.modulate = Color(0.6, 0.8, 1.0, 0.0)
	root.add_child(ring)
	var sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(String(h["sheet"])))
	var tex: Texture2D = load(String(h["sheet"]).get_base_dir().path_join(String(sheet["image"])))
	var at := AtlasTexture.new()
	at.atlas = tex
	var spr := TextureRect.new()
	spr.texture = at
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.stretch_mode = TextureRect.STRETCH_SCALE
	var cell := Vector2(sheet["cell"][0], sheet["cell"][1])
	var anchor := Vector2(sheet["anchor"][0], sheet["anchor"][1])
	var k := 4.0
	spr.size = cell * k
	spr.pivot_offset = anchor * k
	spr.position = Vector2(-anchor.x * k, 412 - anchor.y * k)
	spr.modulate = Color(1, 1, 1, 0.0)
	root.add_child(spr)
	var plate := Label.new()
	plate.text = String(h["name"])
	plate.add_theme_font_override(&"font", F_BOLD)
	plate.add_theme_color_override(&"font_color", CREAM)
	plate.scale = Vector2(2, 2)
	plate.size = Vector2(120, 24)
	plate.position = Vector2(-120, 428)
	plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plate.modulate.a = 0.0
	root.add_child(plate)
	var hit := Button.new()  # click a hero to choose, click again to begin
	hit.flat = true
	hit.size = Vector2(220, 380)
	hit.position = Vector2(-110, 80)
	hit.focus_mode = Control.FOCUS_NONE
	hit.pressed.connect(func() -> void:
		if pick == i:
			sign_name()
		else:
			_choose(i))
	root.add_child(hit)
	return {"root": root, "sprite": spr, "atlas": at, "ring": ring, "bust": bust, "plate": plate, "sheet": sheet,
		"cell": cell, "anim": "idle_e", "frame": 0, "t": 0.0, "step": 0.0}


## Play a sheet anim on a stand (the 2D stand uses the same sheet and frames as the game).
func _anim(st: Dictionary, nm: String) -> void:
	if st["anim"] != nm:
		st["anim"] = nm
		st["frame"] = 0
		st["t"] = 0.0


func _tick_stand(st: Dictionary, delta: float) -> void:
	var anims: Dictionary = (st["sheet"] as Dictionary).get("anims", {})
	var a: Dictionary = anims.get(st["anim"], anims.get("idle_e", {}))
	var fr: Array = a.get("frames", [0])
	st["t"] = float(st["t"]) + delta
	var per := 1.0 / float(a.get("fps", 6))
	while float(st["t"]) >= per:
		st["t"] = float(st["t"]) - per
		st["frame"] = int(st["frame"]) + 1
		if int(st["frame"]) >= fr.size():
			st["frame"] = 0 if bool(a.get("loop", true)) else fr.size() - 1
	var f := int(fr[int(st["frame"]) % fr.size()])
	var cols := int((st["sheet"] as Dictionary).get("columns", 4))
	var c: Vector2 = st["cell"]
	(st["atlas"] as AtlasTexture).region = Rect2(Vector2(f % cols, f / cols) * c, c)


## Lean to hero `i`: it steps up in gold, its face shows behind it; the other goes still in the dark.
func _choose(i: int) -> void:
	if _leaving:
		return
	pick = clampi(i, 0, HEROES.size() - 1)
	for j in _stands.size():
		var st: Dictionary = _stands[j]
		var on := j == pick
		var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(st["sprite"], "modulate", Color(1, 1, 1, 1) if on else Color(0.28, 0.32, 0.55, 1), 0.3)
		tw.tween_property(st["sprite"], "scale", Vector2.ONE * (1.12 if on else 0.94), 0.35)
		tw.tween_property(st["ring"], "modulate", Color(GOLD_HI, 1.0) if on else Color(0.45, 0.6, 1.0, 0.35), 0.3)
		tw.tween_property(st["bust"], "modulate", Color(1, 1, 1, 0.5 if on else 0.0), 0.4)
		tw.tween_property(st["bust"], "position:y", 52.0 if on else 82.0, 0.45)
		tw.tween_property(st["plate"], "modulate", Color(GOLD_HI, 1.0) if on else Color(MUTED, 0.6), 0.3)
		_anim(st, "walk_e" if on and (st["sheet"] as Dictionary).get("anims", {}).has("walk_e") else "idle_e")
		if on:
			# a little hop on the ring and a burst of Essence at its feet
			var hop := create_tween()
			hop.tween_property(st["sprite"], "position:y", (st["sprite"] as Control).position.y - 18, 0.12).set_ease(Tween.EASE_OUT)
			hop.tween_property(st["sprite"], "position:y", (st["sprite"] as Control).position.y, 0.18).set_ease(Tween.EASE_IN)
			hop.tween_callback(func() -> void: _anim(st, "idle_e"))
			_burst((st["root"] as Control).position + Vector2(0, 410), 10, Color(0.75, 0.88, 1.0))
	_sign_line.text = String(HEROES[pick]["line"])


func _burst(at: Vector2, n: int, col: Color) -> void:
	for k in n:
		var m := TextureRect.new()
		m.texture = HD2DLight.star_texture()
		m.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		m.position = at
		m.modulate = col
		ui.add_child(m)
		var a := _rng.randf_range(0, TAU)
		var tw := m.create_tween().set_parallel(true)
		tw.tween_property(m, "position", at + Vector2(cos(a), sin(a) * 0.5) * _rng.randf_range(40, 110) + Vector2(0, -_rng.randf_range(10, 60)), 0.6).set_ease(Tween.EASE_OUT)
		tw.tween_property(m, "modulate:a", 0.0, 0.6).set_delay(0.15)
		tw.chain().tween_callback(m.queue_free)


func _process(delta: float) -> void:
	_t += delta
	for st in _stands:
		_tick_stand(st, delta)
		if pick == _stands.find(st) and not _leaving:
			(st["ring"] as Control).rotation = 0.0
			(st["ring"] as Control).scale = Vector2.ONE * (1.0 + sin(_t * 3.0) * 0.04)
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
	form.modulate.a = 1.0
	# the two heroes rise from the water onto their rings, one after the other
	for j in _stands.size():
		var st: Dictionary = _stands[j]
		var spr: Control = st["sprite"]
		var y0 := spr.position.y
		spr.position.y = y0 + 60
		var tw4 := create_tween().set_parallel(true)
		tw4.tween_property(st["ring"], "modulate:a", 0.8, 0.5)
		tw4.tween_property(spr, "modulate:a", 1.0, 0.6).set_delay(0.15)
		tw4.tween_property(spr, "position:y", y0, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.15)
		tw4.tween_property(st["plate"], "modulate:a", 1.0, 0.4).set_delay(0.5)
		_burst((st["root"] as Control).position + Vector2(0, 410), 8, Color(0.6, 0.8, 1.0))
		await get_tree().create_timer(0.35).timeout
	await get_tree().create_timer(0.5).timeout
	asked = true
	_choose(1 if String(_args.get("name", "")).to_lower() == "mika" and _args.has("test") else 0)
	if String(_args.get("film", "")) == "awaken" or _args.has("test"):
		await get_tree().create_timer(1.4).timeout
		_choose(1)
		await get_tree().create_timer(1.4).timeout
		_choose(1 if String(_args.get("name", "Sora")).to_lower() == "mika" else 0)
		await get_tree().create_timer(1.2).timeout
		sign_name()


## Your hero is signed: the name writes itself in letters of light over the water, your hero cheers, the star flies
## into them, white fills the screen and the kids' scenes begin (the look creator is skipped).
func sign_name() -> void:
	if _leaving or not asked:
		return
	_leaving = true
	var h: Dictionary = HEROES[pick]
	var nm := String(h["name"])
	HD2DSave.pending_name = nm
	HD2DSave.hero = String(h["id"])
	var st: Dictionary = _stands[pick]
	var other: Dictionary = _stands[1 - pick]
	var fade := create_tween().set_parallel(true)
	fade.tween_property(other["root"], "modulate:a", 0.0, 0.5)
	fade.tween_property(_hint, "modulate:a", 0.0, 0.3)
	fade.tween_property(question, "modulate:a", 0.0, 0.4)
	fade.tween_property(st["root"], "position:x", 480.0, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	fade.tween_property(st["bust"], "modulate:a", 0.22, 0.5)
	await fade.finished
	_anim(st, "victory_e" if (st["sheet"] as Dictionary).get("anims", {}).has("victory_e") else "idle_e")
	# the name, one letter at a time, each with a spark
	_sign.text = ""
	_sign.modulate.a = 1.0
	_sign.position = Vector2(0, 40)
	for ch in nm:
		_sign.text += ch
		_burst(Vector2(480 + (_sign.text.length() - nm.length() / 2.0 - 0.5) * 34, 90), 6, Color(GOLD_HI, 1.0))
		await get_tree().create_timer(0.16).timeout
	await get_tree().create_timer(0.5).timeout
	var tw := create_tween().set_parallel(true)
	tw.tween_property(star, "position", Vector2(480 - 27, 300), 0.6).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.tween_property(star, "scale", Vector2(3, 3), 0.6)
	tw.tween_property(white, "color:a", 1.0, 0.6).set_delay(0.45)
	tw.chain().tween_callback(func() -> void:
		if _args.has("test"):
			print("HD2D awaken: picked ", HD2DSave.hero, ", name ", HD2DSave.pending_name)
			get_tree().quit(0 if HD2DSave.pending_name.to_lower() == String(_args.get("name", "Sora")).to_lower() else 1)
		else:
			var lk := HD2DLook.new()
			lk.name = nm
			lk.hero = String(h["id"])
			HD2DSave.boot = {"mode": "new", "look": lk}
			get_tree().change_scene_to_file(SLICE_SCENE))


func _unhandled_input(e: InputEvent) -> void:
	if not asked or _leaving:
		if e.is_action_pressed(&"ui_cancel") and not _leaving:
			get_tree().change_scene_to_file(START_SCENE)
		return
	if e.is_action_pressed(&"ui_left"):
		_choose(0)
	elif e.is_action_pressed(&"ui_right"):
		_choose(1)
	elif e.is_action_pressed(&"ui_accept"):
		sign_name()


