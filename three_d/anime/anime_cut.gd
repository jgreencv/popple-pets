class_name AnimeCut
extends CanvasLayer
## Dec 21: the anime cutscene player (Jerome, Dec 20: "it looks like you're playing a game, but you're also playing
## like an anime or playing a manga"). Plays one cut from data/story/hunto/anime_cuts.json over the game:
##   tier "panels": manga panels, Round 2 anime key art moved like a 2.5D multiplane camera (push, pull, pan, tilt),
##                  with impact flashes, speed lines and the item card.
##   tier "anime":  the full anime beats. A shot plays its animated clip (res://assets/anime/clips/<img>.ogv) when it
##                  is in the build; until then it plays the same approved keyframe with camera motion.
## Lines play over the shot in a subtitle box with the speaker's anime bust (AnimeBust), mouth moving while it types.
## Space / Enter / tap: finish or advance a line. Esc: skip the whole cut. `auto` moves on by itself (films, tests).

signal finished(skipped: bool)

const DATA := "res://data/story/hunto/anime_cuts.json"
const PANELS := "res://assets/anime/panels/"
const CLIPS := "res://assets/anime/clips/"
const BAR := 0.085        ## letterbox bar height, as a share of the screen
const FADE := 0.22
const CHAR_TIME := 0.026
## Dec 22 fix for the shake Jerome saw when a cut zooms in: the project snaps 2D transforms to the 480x270 pixel grid
## (rendering/2d/snap), so tweening the picture's position and scale jumped it a whole UI pixel (4 screen pixels) at a
## time. The camera now pans and zooms inside the texture in a shader, which moves smoothly at any speed.
const ZOOM := 1.18  ## the picture fills the screen at this zoom, leaving a margin to pan in
const CAM_SHADER := """
shader_type canvas_item;
uniform float zoom = 1.18;
uniform vec2 pan = vec2(0.0);
void fragment() {
	COLOR = texture(TEXTURE, (UV - 0.5) / zoom + 0.5 + pan);
}
"""

var auto := false
var hero_name := "Sora"
var vars := {}            ## more {name} fills for lines, e.g. {"path_name": "Warrior", "path_gate": "east gate"}
var hero_girl := false
var playing := false
var shown: Array = []     ## every shot and line shown, for tests: ["shot", img] or ["line", who, text]

var _root: Control
var _pic: TextureRect
var _cam: ShaderMaterial  ## the 2.5D camera moves inside the texture (UV), so the picture never snaps to the pixel grid
var _video: VideoStreamPlayer
var _bars: Array[ColorRect] = []
var _black: ColorRect
var _flash: ColorRect
var _speed: Control
var _speed_t := 0.0
var _box: PanelContainer
var _who: Label
var _text: Label
var _bust: AnimeBust
var _card: PanelContainer
var _card_title: Label
var _card_body: Label
var _advance := false
var _skip := false
var _move: Tween

static var _data := {}


static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(DATA, FileAccess.READ)
		if f:
			_data = JSON.parse_string(f.get_as_text())
	return _data


static func has_cut(id: String) -> bool:
	return data().get("cuts", {}).has(id)


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	_root.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_advance = true)
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = Color("05040a")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)
	_pic = TextureRect.new()
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_SCALE
	_pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cam = ShaderMaterial.new()
	_cam.shader = Shader.new()
	_cam.shader.code = CAM_SHADER
	_pic.material = _cam
	_root.add_child(_pic)
	_video = VideoStreamPlayer.new()
	_video.expand = true
	_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video.visible = false
	_root.add_child(_video)
	_speed = Control.new()
	_speed.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_speed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speed.draw.connect(_draw_speed)
	_root.add_child(_speed)
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_flash)
	for i in 2:
		var b := ColorRect.new()
		b.color = Color("05040a")
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(b)
		_bars.append(b)
	_bust = AnimeBust.new()
	_root.add_child(_bust)
	_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.16, 0.86)
	sb.border_color = Color(HD2DUI.GOLD, 0.8)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 7
	_box.add_theme_stylebox_override("panel", sb)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	_box.add_child(col)
	_who = HD2DUI.label("", HD2DUI.GOLD_HI, true, true, true, 9)
	col.add_child(_who)
	_text = HD2DUI.label("", HD2DUI.CREAM, false, true, true, 9)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_text)
	_box.visible = false
	_root.add_child(_box)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", sb.duplicate())
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cc := VBoxContainer.new()
	cc.alignment = BoxContainer.ALIGNMENT_CENTER
	_card.add_child(cc)
	_card_title = HD2DUI.label("", HD2DUI.GOLD_HI, true, true, true, 9)
	_card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cc.add_child(_card_title)
	_card_body = HD2DUI.label("", HD2DUI.CREAM, false, true, true, 9)
	_card_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cc.add_child(_card_body)
	_card.visible = false
	_root.add_child(_card)
	_black = ColorRect.new()
	_black.color = Color("05040a")
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_black)


func _layout() -> void:
	var vs := get_viewport().get_visible_rect().size
	var bh := roundf(vs.y * BAR)
	_bars[0].position = Vector2.ZERO
	_bars[0].size = Vector2(vs.x, bh)
	_bars[1].position = Vector2(0, vs.y - bh)
	_bars[1].size = Vector2(vs.x, bh)
	var bw := minf(vs.x * 0.6, 620.0)
	_box.custom_minimum_size = Vector2(bw, 0)
	_box.size = Vector2(bw, 0)
	_text.custom_minimum_size = Vector2(bw - 24.0, 0)
	_box.position = Vector2(roundf((vs.x - bw) / 2.0) + vs.x * 0.06, vs.y - bh - 58.0)
	var bs := roundf(vs.y * 0.5)
	_bust.size = Vector2(bs, bs)
	_bust.position = Vector2(_box.position.x - bs * 0.72, vs.y - bh - bs + 6.0)
	var cw := minf(vs.x * 0.5, 420.0)
	_card.custom_minimum_size = Vector2(cw, 44)
	_card.size = Vector2(cw, 0)
	_card_body.custom_minimum_size = Vector2(cw - 24.0, 0)
	_card.position = Vector2(roundf((vs.x - cw) / 2.0), vs.y - bh - 70.0)


func _fill(t: String) -> String:
	t = t.replace("{hero}", hero_name)
	for k in vars:
		t = t.replace("{%s}" % k, String(vars[k]))
	return t


## Lines as written, or a pointer into another story file: "act1.json#/home/friends/1/lines".
static func resolve_lines(v: Variant) -> Array:
	if v is Array:
		return v
	if not (v is String) or not String(v).contains("#/"):
		return []
	var parts := String(v).split("#/")
	var path := "res://data/story/" + parts[0]
	if not FileAccess.file_exists(path):
		path = "res://data/" + parts[0]
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return []
	var node: Variant = JSON.parse_string(f.get_as_text())
	for k in parts[1].split("/"):
		if node is Dictionary:
			node = node.get(k)
		elif node is Array and k.is_valid_int() and int(k) < (node as Array).size():
			node = node[int(k)]
		else:
			return []
	return node if node is Array else []


## Play cut `id`. Returns when it ends (or is skipped).
func play(id: String) -> void:
	var cut: Dictionary = data().get("cuts", {}).get(id, {})
	if cut.is_empty():
		push_warning("AnimeCut: no cut " + id)
		finished.emit(false)
		return
	playing = true
	_skip = false
	_root.visible = true
	_layout()
	_black.color.a = 1.0
	shown.append(["cut", id])
	for shot: Dictionary in cut.get("shots", []):
		if _skip:
			break
		await _play_shot(shot)
	_box.visible = false
	_bust.hide_bust()
	_card.visible = false
	var tw := create_tween()
	tw.tween_property(_black, "color:a", 1.0, FADE)
	await tw.finished
	_video.stop()
	_root.visible = false
	playing = false
	finished.emit(_skip)


func _play_shot(shot: Dictionary) -> void:
	var img := String(shot.get("img", ""))
	shown.append(["shot", img])
	var dur := float(shot.get("dur", 3.0))
	var lines := resolve_lines(shot.get("lines", []))
	var r: Array = shot.get("range", [])
	if r.size() == 2:
		lines = lines.slice(int(r[0]), int(r[1]))
	var clip := CLIPS + img + ".ogv"
	var use_clip := String(shot.get("tier", "")) == "anime" and ResourceLoader.exists(clip)
	_video.visible = use_clip
	_pic.visible = not use_clip
	if use_clip:
		_video.stream = load(clip)
		_video.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_video.play()
	else:
		_pic.texture = load(PANELS + img + ".webp") if ResourceLoader.exists(PANELS + img + ".webp") else null
		_start_move(String(shot.get("move", "push")), dur + _lines_time(lines) + 1.0)
	var tw := create_tween()
	tw.tween_property(_black, "color:a", 0.0, FADE)
	await tw.finished
	if bool(shot.get("flash", false)):
		_impact()
	for ln in lines:
		if _skip:
			return
		await _say(ln)
	_box.visible = false
	_bust.hide_bust()
	var card: Dictionary = shot.get("card", {})
	if not card.is_empty() and not _skip:
		await _show_card(card)
	var t := 0.0
	var hold := dur if lines.is_empty() else minf(dur, 0.8)
	while t < hold and not _skip:
		await get_tree().process_frame
		t += get_process_delta_time()
	if not _skip:
		var out := create_tween()
		out.tween_property(_black, "color:a", 1.0, FADE)
		await out.finished


func _lines_time(lines: Array) -> float:
	var t := 0.0
	for ln in lines:
		t += 1.4 + String(ln[1]).length() * 0.06
	return t


## The 2.5D camera on a still: zoom and pan inside the picture (UV), eased, never snapped to pixels.
func _start_move(kind: String, dur: float) -> void:
	var m := (1.0 - 1.0 / ZOOM) / 2.0  ## how far the view can pan at ZOOM before showing an edge
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var z0 := ZOOM
	var z1 := ZOOM
	match kind:
		"push":
			z1 = ZOOM * 1.12
		"pull":
			z0 = ZOOM * 1.12
		"pan_l":
			a = Vector2(-m, 0)
			b = Vector2(m, 0)
		"pan_r":
			a = Vector2(m, 0)
			b = Vector2(-m, 0)
		"tilt_up":
			a = Vector2(0, m)
			b = Vector2(0, -m)
		"tilt_down":
			a = Vector2(0, -m)
			b = Vector2(0, m)
	_cam.set_shader_parameter("zoom", z0)
	_cam.set_shader_parameter("pan", a)
	if _move:
		_move.kill()
	_move = create_tween().set_parallel(true)
	_move.tween_method(func(v: float) -> void: _cam.set_shader_parameter("zoom", v), z0, z1, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_move.tween_method(func(v: Vector2) -> void: _cam.set_shader_parameter("pan", v), a, b, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Impact frame: a white flash and anime speed lines for a moment (Medabots-style hit).
func _impact() -> void:
	_flash.color.a = 0.95
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 0.0, 0.32).set_ease(Tween.EASE_OUT)
	_speed_t = 0.7


func _draw_speed() -> void:
	if _speed_t <= 0.0:
		return
	var vs := _speed.size
	var c := vs / 2.0
	var r0 := vs.length() * 0.22
	var r1 := vs.length() * 0.75
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Time.get_ticks_msec() / 60)  # new lines every two frames: drawn on twos
	for i in 48:
		var ang := rng.randf() * TAU
		var d := Vector2(cos(ang), sin(ang))
		var w := rng.randf_range(1.0, 3.0)
		_speed.draw_line(c + d * (r0 + rng.randf() * r0), c + d * r1, Color(1, 1, 1, 0.55 * minf(1.0, _speed_t * 2.0)), w)


func _process(delta: float) -> void:
	if _speed_t > 0.0:
		_speed_t -= delta
		_speed.queue_redraw()


func _say(ln: Array) -> void:
	var who := _fill(String(ln[0]))
	var txt := _fill(String(ln[1]))
	var mood := String(ln[2]) if ln.size() > 2 else "neutral"
	shown.append(["line", who, txt])
	_who.text = who.to_upper() if who != "" else ""
	_who.visible = who != ""
	_text.text = txt
	_text.visible_characters = 0
	_box.visible = true
	var key := AnimeCast.key_for(String(ln[0]), hero_girl)
	if AnimeCast.has_set(key):
		_bust.show_speaker(key, mood)
	else:
		_bust.hide_bust()
	_bust.talking = true
	_advance = false
	var shown_n := 0.0
	while shown_n < txt.length() and not _skip:
		await get_tree().process_frame
		if _advance:
			shown_n = txt.length()
			_advance = false
		shown_n += get_process_delta_time() / CHAR_TIME
		_text.visible_characters = int(shown_n)
	_text.visible_characters = -1
	_bust.talking = false
	var wait := 0.0
	var need := 1.2 + txt.length() * 0.035
	while not _advance and not _skip and not (auto and wait >= need):
		await get_tree().process_frame
		wait += get_process_delta_time()
	_advance = false


func _show_card(card: Dictionary) -> void:
	_card_title.text = _fill(String(card.get("title", "")))
	_card_body.text = _fill(String(card.get("body", "")))
	_card.visible = true
	_card.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_card, "modulate:a", 1.0, 0.2)
	_advance = false
	var t := 0.0
	while not _advance and not _skip and not (auto and t >= 2.4):
		await get_tree().process_frame
		t += get_process_delta_time()
	_advance = false
	_card.visible = false


func _unhandled_input(e: InputEvent) -> void:
	if not playing or not e.is_pressed() or e.is_echo():
		return
	if e is InputEventKey and (e as InputEventKey).keycode == KEY_ESCAPE:
		_skip = true
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed(&"ui_accept") or e.is_action_pressed(&"hd2d_jump"):
		_advance = true
		get_viewport().set_input_as_handled()
