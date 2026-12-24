extends Node2D
## v0.6 story: "log in and play", then "that night" (act1.json opening.login and opening.night).
## A bedroom at dusk drawn in code. The boxy monitor shows the retro POPPLE login card with your tamer name; one
## tap on LOG IN (or Enter / Space / pad A) logs in. The play lines run over a little dock town on the screen,
## then the room goes dark, you fall asleep at the desk, and the blue star drifts out of the screen and pulls you
## in: Game.dream_pending = "crossing" and the Pale Keep. Lines type out and move on by themselves; one tap
## hurries a line. SKIP > (one tap) or Esc jumps straight to the Keep.
## Lighting (v0.6): the room is a Node2D "Stage" under the scene root, lit by the Lighting autoload (dusk mood,
## a monitor light on the desk below the screen, a window light under the rainy window, night mood at the
## "that night" beat, a small light on the drifting star); only the UI sits on the layer-10 CanvasLayer.
## Stage layers: Room (lit) > Glow (unlit window glass and screen) > Over (unlit star, flash and fades).

const CHAR_TIME := 0.03
const HOLD := 2.2

var phase := "login"  ## login | wait | play | night | out
var _lines: Array = []
var _line := 0
var _shown := 0.0
var _hold := 0.0
var _t := 0.0
var _phase_t := 0.0
var _dark := 0.0  ## 0 = dusk room, 1 = night
var _star_out := 0.0  ## 0..1 the star leaving the screen
var _fade := 1.0
var _login: Dictionary
var _night: Dictionary
var _root: Control
var _stage: Node2D  ## "Stage": every room drawing, under the scene root so 2D lights reach it
var _room: Node2D
var _glow: Node2D
var _over: Node2D
var _star_node: Node2D
var _lights: Array[PointLight2D] = []  ## monitor + window (rebuilt on a layout change)
var _star_light: PointLight2D
var _lit := false
var _title: Label
var _text: Label
var _band: Control
var _hint: Label
var _skip: Button
var _btn: Button


func _ready() -> void:
	Game.current_scene = StoryAct1.LOGIN_SCENE
	_login = StoryScript.opening("login")
	_night = StoryScript.opening("night")
	_stage = Node2D.new()
	_stage.name = "Stage"
	add_child(_stage)
	_room = _layer("Room", _draw_room)
	_glow = _layer("Glow", _draw_glow)
	_over = _layer("Over", _draw_over)
	_star_node = Node2D.new()
	_star_node.name = "Star"
	_stage.add_child(_star_node)
	var ui := CanvasLayer.new()  # UI only: never tinted by the lights
	ui.name = "UI"
	ui.layer = 10
	add_child(ui)
	_root = Control.new()
	_root.theme = UITheme.get_theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.gui_input.connect(_on_tap)
	ui.add_child(_root)
	_band = Control.new()
	_band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.draw.connect(func() -> void:
		var top := _title.position.y - 8
		_band.draw_rect(Rect2(0, top, _band.size.x, _band.size.y - top), Color(UITheme.INK, 0.74)))
	_root.add_child(_band)
	_title = UITheme.label(String(_login.get("title", "THAT EVENING")), UITheme.GOLD, 1, true)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_title)
	_text = UITheme.label("", UITheme.PAPER)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_text)
	_hint = UITheme.label("", Color(UITheme.MUTED, 0.9))
	_root.add_child(_hint)
	_btn = Button.new()
	_btn.text = String(_login.get("button", "LOG IN"))
	_btn.focus_mode = Control.FOCUS_NONE
	_btn.custom_minimum_size = Vector2(80, 24)
	_btn.pressed.connect(log_in)
	_btn.visible = false
	_root.add_child(_btn)
	_skip = Button.new()
	_skip.text = "SKIP >"
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.custom_minimum_size = Vector2(56, 22)
	_skip.pressed.connect(skip)
	_root.add_child(_skip)
	_layout()
	Layout.changed.connect(func(_m: String) -> void: _layout())
	Layout.touch_changed.connect(func(_on: bool) -> void: _layout())
	var lt := _lighting()
	if lt:
		lt.attach(self, &"dusk")
		for n: CanvasItem in [_glow, _over]:
			lt.make_unlit(n)  # the screen, the window glass and the star give light; fades cover everything
	_lit = true
	_rebuild_lights()
	_start(_login.get("lines", []))
	_music("login_night")
	print("[popple] login night")
	if OS.get_cmdline_user_args().has("--auto"):  # recordings: log in by itself
		_auto_login()


func _layer(n: String, cb: Callable) -> Node2D:
	var d := Node2D.new()
	d.name = n
	d.draw.connect(cb)
	_stage.add_child(d)
	return d


## The Lighting autoload, or null (the scene still runs without it).
func _lighting() -> Node:
	return get_node_or_null(^"/root/Lighting")


## The window rect (left in landscape, top-left in portrait).
func window_rect() -> Rect2:
	var vs := Layout.size()
	var sr := screen_rect()
	if vs.x > vs.y:
		return Rect2(vs.x * 0.06, sr.position.y, minf(vs.x * 0.2, 90.0), sr.size.y * 0.9)
	return Rect2(vs.x * 0.06, sr.position.y - 70, vs.x * 0.36, 56)


func desk_y() -> float:
	return screen_rect().end.y + 34


## The monitor light on the desk below the screen and the window light under the rainy window.
func _rebuild_lights() -> void:
	var lt := _lighting()
	if lt == null or not _lit:
		return
	for l in _lights:
		if is_instance_valid(l):
			lt.remove_light(l, 0.0)
	_lights.clear()
	var sr := screen_rect()
	var win := window_rect()
	_lights.append(lt.add_light(_stage, &"monitor", {"offset": Vector2(sr.get_center().x, desk_y()),
		"radius": maxf(sr.size.x * 1.25, 150.0), "z": 40.0, "energy": 1.35}))
	_lights.append(lt.add_light(_stage, &"window", {"offset": win.get_center(),
		"radius": maxf(win.size.x * 1.5, 80.0), "color": Color("9fb0e8"), "energy": 1.15, "tex": "pool", "z": 12.0}))


static func _music(id: String) -> void:
	var m: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Music") if Engine.get_main_loop() is SceneTree else null
	if m and m.has_method(&"play"):
		m.call(&"play", id)


## The monitor's screen rect (UI units).
func screen_rect() -> Rect2:
	var vs := Layout.size()
	var port := Layout.is_portrait()
	var w := minf(vs.x * (0.78 if port else 0.42), 220.0)
	var h := roundf(w * 0.68)
	return Rect2(roundf((vs.x - w) / 2.0), roundf(vs.y * (0.2 if port else 0.12)), w, h)


func _layout() -> void:
	var vs := Layout.size()
	var safe := Layout.safe()
	var port := Layout.is_portrait()
	var tw := minf(400.0, vs.x - 24.0)
	_text.size = Vector2(tw, 40)
	_text.position = Vector2(roundf((vs.x - tw) / 2.0), roundf(safe.end.y - (84 if port else 50)))
	_title.size = Vector2(vs.x, 10)
	_title.position = Vector2(0, _text.position.y - 16)
	_hint.text = "TAP: NEXT LINE" if Game.wants_touch() else "SPACE: NEXT   ESC: SKIP"
	_hint.position = Vector2(8, safe.end.y - 14)
	if phase == "wait":  # touch <-> keys changed while the LOG IN button waits
		_wait_text()
	_skip.position = Vector2(safe.end.x - 62, safe.position.y + 6)
	var sr := screen_rect()
	_btn.size = Vector2(80, 24)
	_btn.position = Vector2(roundf(sr.get_center().x - 40), roundf(sr.end.y - 32))
	_band.queue_redraw()
	_rebuild_lights()


func _start(raw: Array) -> void:
	_lines = StoryScript.fill_lines(raw, Game.hero_name())
	_line = 0
	_set_line()


func _set_line() -> void:
	_text.text = String(_lines[_line][1]) if _line < _lines.size() else ""
	_text.visible_characters = 0
	_shown = 0.0
	_hold = 0.0


func _process(delta: float) -> void:
	_t += delta
	_phase_t += delta
	_fade = maxf(0.0, _fade - delta / 0.6) if phase != "out" else minf(1.0, _fade + delta / 1.0)
	if phase in ["login", "play", "night"]:
		var full := _text.text.length()
		if _shown < full:
			_shown = minf(full, _shown + delta / CHAR_TIME)
			_text.visible_characters = int(_shown)
		else:
			_hold += delta
			if _hold >= HOLD:
				next_line()
	if phase == "night":
		_dark = minf(1.0, _dark + delta / 2.0)
		if _line >= _lines.size() - 1:
			_star_out = minf(1.0, _star_out + delta / 2.5)
	elif phase == "out":
		_star_out = minf(1.0, _star_out + delta / 1.0)
		if _fade >= 1.0:
			_to_keep()
	_btn.visible = phase == "wait"
	if phase == "wait":
		_btn.modulate = Color(1, 1, 1, 0.8 + 0.2 * sin(_t * 5.0))
	_update_star_light()
	for n: CanvasItem in [_room, _glow, _over]:
		n.queue_redraw()


func next_line() -> void:
	if _line + 1 < _lines.size():
		_line += 1
		_set_line()
		return
	match phase:
		"login":
			phase = "wait"
			_wait_text()
		"play":
			phase = "night"
			_phase_t = 0.0
			_title.text = String(_night.get("title", "THAT NIGHT"))
			_start(_night.get("lines", []))
		"night":
			phase = "out"


func _wait_text() -> void:
	_text.text = "TAP LOG IN" if Game.wants_touch() else "PRESS ENTER TO LOG IN"
	_text.visible_characters = -1


## One tap / key: finish the line or go on. Public so the shots can drive it.
func advance() -> void:
	match phase:
		"wait":
			log_in()
		"login", "play", "night":
			if _shown < _text.text.length():
				_shown = _text.text.length()
				_text.visible_characters = -1
			else:
				next_line()


## LOG IN: one tap, Enter or pad A.
func log_in() -> void:
	if phase != "wait":
		return
	phase = "play"
	_phase_t = 0.0
	_start(_login.get("play_lines", []))


func skip() -> void:
	if phase == "out":
		return
	phase = "out"


func _to_keep() -> void:
	if phase == "gone":
		return
	phase = "gone"
	if HD2DSave.resume != "":  # the HD-2D first hour borrows this room (Dec 24): back to it for the Pale Keep film
		set_process(false)
		print("[popple] login night done: back to the HD-2D story (%s)" % HD2DSave.resume)
		get_tree().change_scene_to_file("res://three_d/hd2d/hd2d_slice.tscn")
		return
	Game.dream_pending = StoryAct1.CROSSING_VISIT
	print("[popple] login night done: to the Pale Keep crossing")
	Game.goto_scene(Game.DREAM_SCENE, false)


func _on_tap(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and _t > 0.25:
		if phase != "wait":
			advance()
		_root.accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventJoypadButton) or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey and (event as InputEventKey).keycode == KEY_ESCAPE:
		skip()
	elif event.is_action_pressed(&"confirm") or event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"interact") or event.is_action_pressed(&"attack"):
		advance()
	else:
		return
	get_viewport().set_input_as_handled()


## Where the blue star is while it leaves the screen.
func star_pos() -> Vector2:
	var vs := Layout.size()
	var a := screen_rect().get_center()
	var b := Vector2(vs.x / 2.0, vs.y * 0.45)
	return a.lerp(b, _star_out) + Vector2(sin(_t * 2.0) * 6.0 * _star_out, 0)


## A small cold light rides the star once it leaves the screen.
func _update_star_light() -> void:
	if _star_out <= 0.0:
		return
	_star_node.position = star_pos().round()
	var lt := _lighting()
	if lt and not is_instance_valid(_star_light):
		_star_light = lt.add_light(_star_node, &"monitor", {"color": Color("bfe8ff"), "radius": 70.0, "z": 24.0,
			"energy": 1.1, "priority": 3})


# ---------- drawing (Stage layers) ----------

## Lit: wall, window frame, desk, monitor case and stand, the sleeper.
func _draw_room() -> void:
	var c := _room
	var vs := Layout.size()
	var night := _dark
	c.draw_rect(Rect2(Vector2.ZERO, vs), Color("4a3a66").lerp(Color("2a2248"), night))
	var sr := screen_rect()
	var dy := desk_y()
	var win := window_rect()
	c.draw_rect(win.grow(3), Color("2a2036"))
	c.draw_rect(Rect2(0, dy, vs.x, vs.y - dy), Color("5a4052").lerp(Color("2e2234"), night))
	c.draw_rect(Rect2(0, dy, vs.x, 3), Color("7a5a6a").lerp(Color("44303e"), night))
	c.draw_rect(sr.grow(8), Color("cfc6b8").lerp(Color("6a6470"), night))
	c.draw_rect(Rect2(sr.get_center().x - 14, sr.end.y + 8, 28, dy - sr.end.y - 8), Color("b0a698").lerp(Color("4a4450"), night))
	if phase in ["night", "out", "gone"]:  # the sleeper: folded arms and a head on the desk
		var hx := sr.get_center().x - sr.size.x * 0.25
		var hy := dy - 4
		c.draw_rect(Rect2(hx - 22, hy - 4, 44, 8), Color("3a3050"))
		c.draw_circle(Vector2(hx, hy - 8), 9, Color("2a2238"))


## Unlit: the window glass with rain and harbour lights, and the screen.
func _draw_glow() -> void:
	var c := _glow
	var night := _dark
	var win := window_rect()
	c.draw_rect(win, Color("6b5a98").lerp(Color("1a1838"), night))
	for k in 9:
		c.draw_rect(Rect2(win.position.x + 4 + k * win.size.x / 9.0, win.end.y - 8 - (k % 3) * 3, 2, 2), Color("ffd27a", 0.8))
	for k in 14:
		var rx := win.position.x + fmod(k * 17.0, win.size.x)
		var ry := win.position.y + fmod(k * 23.0 + _t * 90.0, win.size.y)
		c.draw_line(Vector2(rx, ry), Vector2(rx - 1, ry + 5), Color("c8d8ff", 0.4), 1.0)
	c.draw_rect(Rect2(win.position.x + win.size.x / 2.0 - 1, win.position.y, 2, win.size.y), Color("2a2036"))
	_draw_screen(c, screen_rect())


## Unlit, on top: the blue star leaving the screen, its white flash, the fades.
func _draw_over() -> void:
	var c := _over
	var vs := Layout.size()
	if _star_out > 0.0:
		var p := star_pos()
		var r := 3.0 + 8.0 * _star_out
		for k in 3:
			c.draw_circle(p, r * (2.4 - k * 0.6), Color("6fc8ff", 0.08 + 0.04 * k))
		_star(c, p, r)
		if _star_out > 0.6:
			c.draw_rect(Rect2(Vector2.ZERO, vs), Color("dff4ff", (_star_out - 0.6) * 1.5))
	if _fade > 0.0:
		c.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.05, 0.03, 0.08, _fade if phase != "out" else _fade * 0.0))


func _draw_screen(c: CanvasItem, sr: Rect2) -> void:
	var f := UITheme.bold()
	if phase in ["login", "wait"]:
		c.draw_rect(sr, Color("1c2a5a"))
		for k in 30:
			c.draw_rect(Rect2(sr.position.x + fmod(k * 37.0, sr.size.x), sr.position.y + fmod(k * 19.0, sr.size.y), 1, 1), Color(1, 1, 1, 0.4))
		var title := String(_login.get("screen_title", "POPPLE"))
		c.draw_string(f, Vector2(sr.position.x, sr.position.y + 22), title, HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 18, UITheme.GOLD)
		c.draw_string(UITheme.font(), Vector2(sr.position.x, sr.position.y + 34), String(_login.get("screen_sub", "")), HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 9, UITheme.MUTED)
		var field := Rect2(sr.position.x + 16, sr.position.y + sr.size.y * 0.42, sr.size.x - 32, 18)
		c.draw_string(UITheme.font(), field.position + Vector2(0, -3), String(_login.get("name_label", "TAMER NAME")), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
		c.draw_rect(field, Color(UITheme.INK, 0.9))
		c.draw_rect(field, UITheme.EDGE, false, 1.0)
		c.draw_string(f, field.position + Vector2(6, 13), Game.hero_name().to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)
		_star(c, Vector2(field.end.x - 10, field.get_center().y), 3.0)
	else:
		# a little dock town on the screen: water, a lantern, a lily pad and a green Popple
		var top := Color("ffb98a").lerp(Color("3a3a7a"), _dark)
		c.draw_rect(sr, top)
		c.draw_rect(Rect2(sr.position.x, sr.get_center().y, sr.size.x, sr.size.y / 2.0), Color("5a7ab0").lerp(Color("1a2a5a"), _dark))
		for k in 4:
			var hx := sr.position.x + 8 + k * sr.size.x / 4.0
			c.draw_rect(Rect2(hx, sr.get_center().y - 20, 24, 20), Color("8a5a6a"))
			c.draw_rect(Rect2(hx - 3, sr.get_center().y - 24, 30, 5), Color("4a3a5a"))
			c.draw_rect(Rect2(hx + 9, sr.get_center().y - 12, 6, 6), Color("ffd27a"))
		var lp := Vector2(sr.position.x + sr.size.x * 0.65, sr.end.y - 14)
		c.draw_set_transform(lp, 0, Vector2(1, 0.4))
		c.draw_circle(Vector2.ZERO, 14, Color("4f9f68"))
		c.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
		c.draw_circle(lp + Vector2(0, -5), 5, Color("8fe0a8"))
		c.draw_circle(lp + Vector2(-2, -8), 1.2, UITheme.INK)
		c.draw_circle(lp + Vector2(2, -8), 1.2, UITheme.INK)
		if phase == "play" or _star_out < 0.2:
			_star(c, Vector2(sr.get_center().x, sr.position.y + 14), 3.0)
		c.draw_string(f, Vector2(sr.position.x + 6, sr.position.y + 12), "WELCOME, " + Game.hero_name().to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("fff3c8"))
	# scanlines
	var y := sr.position.y
	while y < sr.end.y:
		c.draw_rect(Rect2(sr.position.x, y, sr.size.x, 1), Color(0, 0, 0, 0.12))
		y += 3.0


func _star(c: CanvasItem, p: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	for k in 8:
		var a := -PI / 2.0 + PI * k / 4.0 + _t * 0.5
		pts.append(p + Vector2(cos(a), sin(a)) * (r * 1.6 if k % 2 == 0 else r * 0.55))
	c.draw_colored_polygon(pts, Color("dff4ff"))
	c.draw_circle(p, r * 0.5, Color.WHITE)


func _auto_login() -> void:
	for i in 40:
		await get_tree().create_timer(0.5).timeout
		if phase == "wait":
			await get_tree().create_timer(1.0).timeout
			log_in()
			return
