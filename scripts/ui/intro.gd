extends Node2D
## v0.5 story play: Act 1, scenes 1-3 (StoryAct1.INTRO), after New Game. Each scene is staged in code so it
## reflows for portrait and landscape: I. the spark over still water, II. the everyday harbour town at golden
## hour, III. the night the game pulls you in (a desk, a glowing screen, the blue star drifting out).
## Lines type out and move on by themselves; a tap, click, Space or pad A hurries the line, the SKIP button
## (one tap) or Esc goes straight to the Pale Keep, where Lyra guides "choose yourself" (scripts/dream/pale_keep.gd).
## About 1 minute 30 seconds if you just watch.

const CHAR_TIME := 0.032
const HOLD := 2.4
const FADE := 0.6

var scene_i := 0
var line_i := 0
var _shown := 0.0
var _hold := 0.0
var _t := 0.0
var _scene_t := 0.0
var _fade := 1.0  ## 1 = black, fading in at the start of each scene
var _phase := "in"  ## in | type | hold | out | go
var _stage: Control
var _title: Label
var _text: Label
var _band: Control
var _hint: Label
var _skip: Button
var _dots: Control


func _ready() -> void:
	Game.current_scene = Game.INTRO_SCENE
	var ui := CanvasLayer.new()
	ui.layer = 10
	add_child(ui)
	var root := Control.new()
	root.theme = UITheme.get_theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)
	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.draw.connect(_draw_stage)
	root.add_child(_stage)
	_band = Control.new()
	_band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.draw.connect(_draw_band)
	root.add_child(_band)
	_title = UITheme.label("", UITheme.GOLD, 1, true)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_title)
	_text = UITheme.label("", UITheme.PAPER)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_text)
	_hint = UITheme.label("", Color(UITheme.MUTED, 0.9))
	root.add_child(_hint)
	_dots = Control.new()
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dots.draw.connect(_draw_dots)
	root.add_child(_dots)
	_skip = Button.new()
	_skip.text = "SKIP >"
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.custom_minimum_size = Vector2(56, 22)
	_skip.pressed.connect(skip)
	root.add_child(_skip)
	_layout()
	Layout.changed.connect(func(_m: String) -> void: _layout())
	Layout.touch_changed.connect(func(_on: bool) -> void: _layout())
	_start_scene(0)
	print("[popple] intro act1 scenes=%d lines=%d" % [StoryAct1.INTRO.size(), StoryAct1.intro_line_count()])


func _layout() -> void:
	var vs := Layout.size()
	var safe := Layout.safe()
	var port := Layout.is_portrait()
	var tw := minf(400.0, vs.x - 24.0)
	_text.size = Vector2(tw, 40)
	_text.position = Vector2(roundf((vs.x - tw) / 2.0), roundf(safe.end.y - (78 if port else 50)))
	_title.size = Vector2(vs.x, 10)
	_title.position = Vector2(0, _text.position.y - 16)
	_hint.text = "TAP: NEXT LINE" if Game.wants_touch() else "SPACE: NEXT   ESC: SKIP"
	_hint.position = Vector2(8, safe.end.y - 16)
	_skip.position = Vector2(safe.end.x - 62, safe.position.y + 6)
	_dots.position = Vector2(roundf(vs.x / 2.0 - 20), safe.end.y - 14)
	_dots.size = Vector2(40, 8)
	_band.queue_redraw()


func _start_scene(i: int) -> void:
	scene_i = i
	line_i = 0
	_scene_t = 0.0
	_fade = 1.0
	_phase = "in"
	_title.text = String(StoryAct1.INTRO[i]["title"])
	_set_line()
	_dots.queue_redraw()


func _lines() -> Array:
	return StoryAct1.INTRO[scene_i]["lines"]


func _set_line() -> void:
	_text.text = String(_lines()[line_i])
	_text.visible_characters = 0
	_shown = 0.0
	_hold = 0.0


func _process(delta: float) -> void:
	_t += delta
	_scene_t += delta
	match _phase:
		"in":
			_fade = maxf(0.0, _fade - delta / FADE)
			if _fade <= 0.0:
				_phase = "type"
		"type":
			var full := _text.text.length()
			_shown = minf(full, _shown + delta / CHAR_TIME)
			_text.visible_characters = int(_shown)
			if _shown >= full:
				_phase = "hold"
		"hold":
			_hold += delta
			if _hold >= HOLD:
				next_line()
		"out":
			_fade = minf(1.0, _fade + delta / FADE)
			if _fade >= 1.0:
				if scene_i + 1 < StoryAct1.INTRO.size():
					_start_scene(scene_i + 1)
				else:
					_to_keep()
	_stage.queue_redraw()


## A tap / key: finish typing the line, or go to the next one. Public so tests can drive it.
func advance() -> void:
	match _phase:
		"in":
			_fade = 0.0
			_phase = "type"
		"type":
			_shown = _text.text.length()
			_text.visible_characters = -1
			_phase = "hold"
		"hold":
			next_line()


func next_line() -> void:
	if line_i + 1 < _lines().size():
		line_i += 1
		_set_line()
		_phase = "type"
	else:
		_phase = "out"


## Straight to "choose yourself" in the Pale Keep.
func skip() -> void:
	if _phase == "go":
		return
	_to_keep()


func _to_keep() -> void:
	if _phase == "go":
		return
	_phase = "go"
	Game.dream_pending = StoryAct1.CROSSING_VISIT
	print("[popple] intro done: to the Pale Keep")
	Game.goto_scene(Game.DREAM_SCENE, false)


func _unhandled_input(event: InputEvent) -> void:
	if _phase == "go":
		return
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		skip()
		get_viewport().set_input_as_handled()
		return
	# touch comes in as an emulated mouse press: read mouse only, so one tap is one step (never a double step)
	var press: bool = (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventJoypadButton and event.pressed)
	if press and _t > 0.25:
		advance()
		get_viewport().set_input_as_handled()


# ---------- drawing ----------

func _draw_band() -> void:
	var vs := Layout.size()
	var top := _title.position.y - 8
	var h := vs.y - top
	for i in 10:
		_band.draw_rect(Rect2(0, top - 30 + i * 3, vs.x, 3), Color(UITheme.INK, 0.06 * i))
	_band.draw_rect(Rect2(0, top, vs.x, h), Color(UITheme.INK, 0.72))


func _draw_dots() -> void:
	for i in StoryAct1.INTRO.size():
		var on := i == scene_i
		_dots.draw_rect(Rect2(6 + i * 12, 2, 6 if on else 4, 4 if on else 3), UITheme.GOLD if on else Color(UITheme.MUTED, 0.5))


func _draw_stage() -> void:
	match String(StoryAct1.INTRO[scene_i]["id"]):
		"spark":
			_draw_spark()
		"everyday":
			_draw_everyday()
		"night":
			_draw_night()
	if _fade > 0.0:
		var white := (_phase == "out" or _phase == "go") and scene_i == StoryAct1.INTRO.size() - 1  # the screen's light fills the room
		_stage.draw_rect(Rect2(Vector2.ZERO, _stage.size), Color(0.96, 0.97, 1.0, _fade) if white else Color(0.05, 0.03, 0.08, _fade))


func _gradient(c: Control, top: Color, low: Color, y0: float, y1: float, bands := 24) -> void:
	var w := c.size.x
	for i in bands:
		var t := float(i) / bands
		c.draw_rect(Rect2(0, y0 + (y1 - y0) * t, w, (y1 - y0) / bands + 1), top.lerp(low, t))


func _star(c: Control, p: Vector2, r: float, col: Color, pulse: float) -> void:
	for k in 5:
		c.draw_circle(p, r * (4.0 - k * 0.6) * (1.0 + 0.08 * pulse), Color(col, 0.05 + 0.03 * k))
	var pts := PackedVector2Array()
	for k in 8:
		var a := -PI / 2.0 + PI * k / 4.0 + _t * 0.4
		pts.append(p + Vector2(cos(a), sin(a)) * (r * 1.6 if k % 2 == 0 else r * 0.55))
	c.draw_colored_polygon(pts, Color("dff4ff"))
	c.draw_circle(p, r * 0.5, Color.WHITE)


## I. The spark: night over still water, one blue star, threads of light to far shapes.
func _draw_spark() -> void:
	var c := _stage
	var vs := c.size
	var horizon := roundf(vs.y * (0.5 if vs.x > vs.y else 0.44))
	_gradient(c, Color("120c2a"), Color("4a2f6e"), 0, horizon)
	_gradient(c, Color("3a2558"), Color("0e0a20"), horizon, vs.y, 16)
	for i in 60:
		var sx := fmod(i * 73.3, vs.x)
		var sy := fmod(i * 41.7, horizon - 6)
		var tw := 0.4 + 0.6 * absf(sin(_t * 1.3 + i))
		c.draw_rect(Rect2(roundf(sx), roundf(sy), 1, 1), Color(1, 1, 1, 0.25 + 0.5 * tw))
	# far shapes: roofs of a water town on the left horizon, a crane and a fox in faint star-dust
	var tx := vs.x * 0.08
	for k in 5:
		var rw := 14.0 + (k % 2) * 8.0
		var x := tx + k * 18.0
		c.draw_colored_polygon(PackedVector2Array([Vector2(x - 3, horizon), Vector2(x + rw / 2.0, horizon - 10 - (k % 3) * 3), Vector2(x + rw + 3, horizon)]), Color("6a5290", 0.6))
	var star := Vector2(vs.x / 2.0, horizon - roundf(vs.y * 0.16))
	var crane := Vector2(vs.x * 0.82, horizon - vs.y * 0.3)
	var fox := Vector2(vs.x * 0.2, horizon - vs.y * 0.27)
	var town := Vector2(tx + 40, horizon - 8)
	var grow := clampf(_scene_t / 6.0, 0.0, 1.0)
	for target in [crane, fox, town, Vector2(vs.x * 0.9, horizon - 6)]:
		_thread(c, star, target, grow)
	# crane: two wing strokes and a neck
	var ca := Color("cfe6ff", 0.35 * grow)
	c.draw_line(crane, crane + Vector2(-16, -8 + sin(_t * 2.0) * 3.0), ca, 1.0)
	c.draw_line(crane, crane + Vector2(16, -8 + sin(_t * 2.0) * 3.0), ca, 1.0)
	c.draw_line(crane, crane + Vector2(8, 6), ca, 1.0)
	# fox: a curled body and tail
	c.draw_arc(fox, 7.0, 0.3, PI * 1.6, 12, ca, 1.0)
	c.draw_arc(fox + Vector2(8, 3), 5.0, PI, TAU, 8, ca, 1.0)
	c.draw_line(fox + Vector2(-6, -6), fox + Vector2(-4, -11), ca, 1.0)
	# reflection on the still water
	var pulse := sin(_t * 2.4)
	for k in 6:
		var ry := horizon + 4 + k * 5
		var rw2 := 18.0 - k * 2.0
		c.draw_rect(Rect2(star.x - rw2 / 2.0, ry, rw2, 1), Color("8fd0ff", 0.35 - k * 0.05))
	c.draw_rect(Rect2(0, horizon, vs.x, 1), Color("b9a0e0", 0.35))
	_star(c, star, 4.0, Color("6fc8ff"), pulse)


func _thread(c: Control, a: Vector2, b: Vector2, grow: float) -> void:
	var mid := (a + b) / 2.0 + Vector2(0, -18)
	var prev := a
	var steps := 18
	for k in range(1, int(steps * grow) + 1):
		var t := float(k) / steps
		var p := a.lerp(mid, t).lerp(mid.lerp(b, t), t)
		c.draw_line(prev, p, Color("8fd0ff", 0.18 + 0.1 * sin(_t * 3.0 + k)), 1.0)
		prev = p


## II. The everyday world: a harbour town at golden hour. Ridge, towers with lit windows, palms, a bus, the sea.
func _draw_everyday() -> void:
	var c := _stage
	var vs := c.size
	var horizon := roundf(vs.y * (0.56 if vs.x > vs.y else 0.5))
	_gradient(c, Color("8a7cc8"), Color("ffc59a"), 0, horizon)
	c.draw_circle(Vector2(vs.x * 0.7, horizon - 30), 18, Color("fff0c0", 0.9))
	c.draw_circle(Vector2(vs.x * 0.7, horizon - 30), 28, Color("fff0c0", 0.2))
	# green ridge
	var ridge := PackedVector2Array([Vector2(0, horizon)])
	for k in 13:
		var x := vs.x * k / 12.0
		ridge.append(Vector2(x, horizon - 38 - 22 * absf(sin(k * 1.7)) - 8 * sin(k * 0.6)))
	ridge.append(Vector2(vs.x, horizon))
	c.draw_colored_polygon(ridge, Color("6f7aa0"))
	# towers
	var x := 0.0
	var k := 0
	while x < vs.x:
		var bw := 16.0 + (k * 7) % 14
		var bh := 22.0 + (k * 13) % 40
		var r := Rect2(x, horizon - bh, bw, bh)
		c.draw_rect(r, Color("5a4f7e") if k % 2 == 0 else Color("6a5a88"))
		c.draw_rect(Rect2(x, horizon - bh, bw, 1), Color("ffd7a8", 0.6))
		for wy in range(int(horizon - bh + 4), int(horizon - 4), 6):
			for wx in range(int(x + 3), int(x + bw - 3), 5):
				if (wx + wy + k) % 3 != 0:
					c.draw_rect(Rect2(wx, wy, 2, 2), Color("ffd890", 0.85))
		x += bw + 2
		k += 1
	# sea with glints, then the street
	var sea := horizon + 2
	c.draw_rect(Rect2(0, horizon, vs.x, vs.y - horizon), Color("5b6fb0"))
	for g in 24:
		var gx := fmod(g * 47.0 + _t * 8.0, vs.x)
		c.draw_rect(Rect2(roundf(gx), sea + 4 + (g % 5) * 5, 6, 1), Color("ffe0b0", 0.55))
	var street := roundf(horizon + (vs.y - horizon) * 0.42)
	c.draw_rect(Rect2(0, street, vs.x, vs.y - street), Color("4a3e5e"))
	c.draw_rect(Rect2(0, street, vs.x, 2), Color("ffcf9a", 0.5))
	for d in range(0, int(vs.x), 22):
		c.draw_rect(Rect2(d, street + 14, 10, 1), Color("ffe6b8", 0.5))
	# a bus crossing
	var bx := fmod(_scene_t * 22.0, vs.x + 80.0) - 60.0
	c.draw_rect(Rect2(bx, street + 2, 50, 12), Color("e8a24a"))
	for wv in 5:
		c.draw_rect(Rect2(bx + 4 + wv * 9, street + 4, 6, 4), Color("fff0c8"))
	c.draw_circle(Vector2(bx + 10, street + 14), 2.5, Color("1a1220"))
	c.draw_circle(Vector2(bx + 40, street + 14), 2.5, Color("1a1220"))
	# palms in front
	for p in [vs.x * 0.12, vs.x * 0.88, vs.x * 0.55]:
		_palm(c, Vector2(p, street + 1))
	# five passers-by, one per people, as soft silhouettes (antennae, a crest, round ears, a broad back)
	for i in 5:
		var px := fmod(vs.x * (0.15 + i * 0.18) + _scene_t * (4.0 + i), vs.x)
		_walker(c, Vector2(px, street + 26 + (i % 2) * 6), i)


func _palm(c: Control, base: Vector2) -> void:
	var top := base + Vector2(6, -44)
	c.draw_line(base, top, Color("3a2a3a"), 2.0)
	for k in 6:
		var a := PI + PI * k / 5.0 + sin(_t + base.x) * 0.06
		c.draw_line(top, top + Vector2(cos(a), sin(a) * 0.5 + 0.35) * 16.0, Color("2f4a4a"), 2.0)


func _walker(c: Control, feet: Vector2, kind: int) -> void:
	var col := Color("2a2038")
	c.draw_rect(Rect2(feet.x - 3, feet.y - 12, 6, 12), col)
	c.draw_circle(feet + Vector2(0, -15), 3.5, col)
	match kind:
		1:  # Sagiri crest
			c.draw_line(feet + Vector2(0, -18), feet + Vector2(4, -23), col, 1.0)
		2:  # Rillkin round ears
			c.draw_circle(feet + Vector2(-3, -18), 1.5, col)
			c.draw_circle(feet + Vector2(3, -18), 1.5, col)
		3:  # Iwabe broad shoulders
			c.draw_rect(Rect2(feet.x - 5, feet.y - 12, 10, 5), col)
		4:  # Yomayu antennae
			c.draw_line(feet + Vector2(-1, -18), feet + Vector2(-4, -23), col, 1.0)
			c.draw_line(feet + Vector2(1, -18), feet + Vector2(4, -23), col, 1.0)


## III. The night: a bedroom at midnight, the glowing screen with friends' tiles, the star drifting out.
func _draw_night() -> void:
	var c := _stage
	var vs := c.size
	_gradient(c, Color("141030"), Color("221a40"), 0, vs.y)
	var port := vs.x < vs.y
	# window with the moon and harbour lights
	var win := Rect2(vs.x * (0.08 if not port else 0.1), vs.y * 0.1, vs.x * (0.26 if not port else 0.4), vs.y * (0.3 if not port else 0.2))
	c.draw_rect(win, Color("2a3870"))
	c.draw_circle(win.position + Vector2(win.size.x * 0.7, win.size.y * 0.3), 7, Color("f4f0d8"))
	for i in 10:
		c.draw_rect(Rect2(win.position.x + 4 + i * win.size.x / 10.0, win.end.y - 6 - (i % 3), 2, 2), Color("ffd890", 0.8))
	c.draw_rect(win, Color("0e0a1e"), false, 2.0)
	c.draw_line(Vector2(win.get_center().x, win.position.y), Vector2(win.get_center().x, win.end.y), Color("0e0a1e"), 2.0)
	# desk
	var desk_y := roundf(vs.y * (0.66 if not port else 0.58))
	c.draw_rect(Rect2(0, desk_y, vs.x, 6), Color("3a2a40"))
	c.draw_rect(Rect2(0, desk_y + 6, vs.x, vs.y - desk_y), Color("1a1428"))
	# the screen (a chunky old monitor)
	var mw := minf(150.0, vs.x * 0.5)
	var mh := mw * 0.72
	var mon := Rect2(vs.x * 0.6 - mw / 2.0, desk_y - mh - 6, mw, mh)
	if port:
		mon.position.x = vs.x / 2.0 - mw / 2.0
	c.draw_rect(mon.grow(5), Color("b8b0a0"))
	c.draw_rect(Rect2(mon.get_center().x - 14, mon.end.y + 5, 28, 6), Color("8a8478"))
	var glow := 0.75 + 0.25 * sin(_t * 3.0)
	c.draw_circle(mon.get_center(), mw * 0.9, Color("6fa8ff", 0.06 * glow))
	c.draw_rect(mon, Color("1c2a6a"))
	# title screen: three friend tiles and the turning star
	var lines := line_i
	var tiles := 3 if lines >= 0 else 0
	for i in tiles:
		var tr := Rect2(mon.position.x + 6 + i * (mw - 12) / 3.0, mon.end.y - 22, (mw - 12) / 3.0 - 4, 16)
		c.draw_rect(tr, Color("2c3c8a"))
		c.draw_circle(tr.get_center() + Vector2(0, -1), 4, [Color("e0a070"), Color("c8e0f0"), Color("8ab070")][i])
		c.draw_rect(tr, Color("8ab0ff", 0.6), false, 1.0)
	var star_home := mon.get_center() + Vector2(0, -8)
	var drift := 0.0
	if line_i >= 3:
		drift = clampf((_text.visible_characters if _text.visible_characters >= 0 else _text.text.length()) / float(maxi(1, _text.text.length())), 0.0, 1.0)
		if _phase == "hold" or _phase == "out":
			drift = 1.0
	var star_p := star_home.lerp(Vector2(vs.x / 2.0, vs.y * 0.18), drift)
	var sleeper_head := Vector2(mon.position.x - 18 if not port else vs.x * 0.24, desk_y - 6)
	# the player: awake at the keyboard, then asleep on the desk
	var asleep := line_i >= 2
	var body := Color("0c0818")
	if asleep:
		c.draw_circle(sleeper_head, 9, body)
		c.draw_colored_polygon(PackedVector2Array([sleeper_head + Vector2(-20, 6), sleeper_head + Vector2(16, 4), sleeper_head + Vector2(10, 30), sleeper_head + Vector2(-26, 30)]), body)
	else:
		var hp := sleeper_head + Vector2(-6, -26)
		c.draw_circle(hp, 9, body)
		c.draw_arc(hp, 11, PI, TAU, 12, Color("3a3060"), 2.0)  # headset
		c.draw_colored_polygon(PackedVector2Array([hp + Vector2(-14, 10), hp + Vector2(14, 10), hp + Vector2(18, 40), hp + Vector2(-18, 40)]), body)
	# lamp glow on the desk
	c.draw_circle(Vector2(vs.x * 0.1, desk_y), 30, Color("ffb466", 0.08))
	if drift > 0.0:
		_thread(c, star_home, star_p, 1.0)
	_star(c, star_p, 3.0 + 2.0 * drift, Color("6fc8ff"), sin(_t * 2.4))
