extends Node2D
## v0.6 story play, the first two beats after New Game (flow and flags in StoryAct1, words in data/story/act1.json):
##   (a) the light cutscene: one blue spark of Essence over still water (short, about 20 seconds), then
##   (b) "choose yourself": hero (HeroPick) > name (NameEntry) > race, path, weapon (CreationPanel).
## Then the home town (scripts/story/home_town.gd). With Game.tutorial_skip ("Skip the tutorial" on the title)
## there is no cutscene: choose yourself, then straight to the Suiren docks with Froggle already contracted.
## Lines type out and move on by themselves; a tap, click, Space or pad A hurries the line; the SKIP button
## (one tap) or Esc jumps to "choose yourself". Staged in code so it reflows for portrait and landscape.

const CHAR_TIME := 0.032
const HOLD := 2.4
const FADE := 0.6

var line_i := 0
var quick := false
var _shown := 0.0
var _hold := 0.0
var _t := 0.0
var _scene_t := 0.0
var _fade := 1.0  ## 1 = black, fading in at the start
var _phase := "in"  ## in | type | hold | out | choose | go
var _stage: Control
var _title: Label
var _text: Label
var _band: Control
var _hint: Label
var _skip: Button
var _pick: HeroPick
var _name: NameEntry
var _create: CreationPanel
var _hero := "boy"
var _hero_name := ""


func _ready() -> void:
	Game.current_scene = Game.INTRO_SCENE
	quick = Game.tutorial_skip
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
	_title = UITheme.label(StoryAct1.light_title(), UITheme.GOLD, 1, true)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_title)
	_text = UITheme.label("", UITheme.PAPER)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_text)
	_hint = UITheme.label("", Color(UITheme.MUTED, 0.9))
	root.add_child(_hint)
	_skip = Button.new()
	_skip.text = "SKIP >"
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.custom_minimum_size = Vector2(56, 22)
	_skip.pressed.connect(skip)
	root.add_child(_skip)
	_pick = HeroPick.new()
	_pick.heading = StoryAct1.choose_prompt("pick")
	_pick.visible = false
	root.add_child(_pick)
	_pick.picked.connect(_on_picked)
	_name = NameEntry.new()
	_name.heading = StoryAct1.choose_prompt("name")
	_name.visible = false
	root.add_child(_name)
	_name.named.connect(_on_named)
	_name.back.connect(_begin_choose)
	_create = CreationPanel.new()
	_create.visible = false
	_create.guides = StoryAct1.choose_prompts()
	_create.backdrop = 0.6
	root.add_child(_create)
	_create.done.connect(_on_created)
	_create.back.connect(func() -> void: _on_picked(_hero))
	_layout()
	Layout.changed.connect(func(_m: String) -> void: _layout())
	Layout.touch_changed.connect(func(_on: bool) -> void: _layout())
	_set_line()
	print("[popple] intro act1 light lines=%d quick=%s" % [_lines().size(), quick])
	if quick:
		_fade = 0.0
		_begin_choose()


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
	_band.queue_redraw()


func _lines() -> Array:
	return StoryAct1.light_lines()


func _set_line() -> void:
	_text.text = String(_lines()[line_i]) if line_i < _lines().size() else ""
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
			_fade = minf(0.55, _fade + delta / FADE)
			if _fade >= 0.55:
				_begin_choose()
		"choose":
			_fade = move_toward(_fade, 0.0, delta / FADE)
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


## One tap: straight to "choose yourself".
func skip() -> void:
	if _phase in ["choose", "go"]:
		return
	_begin_choose()


# ---------- choose yourself: hero > name > race, path, weapon ----------

func _begin_choose() -> void:
	if _phase == "go":
		return
	_phase = "choose"
	for n in [_title, _text, _hint, _skip, _band]:
		(n as CanvasItem).visible = false
	_name.visible = false
	_create.visible = false
	_pick.visible = true
	_pick.layout()
	_pick.modulate.a = 0.0
	create_tween().tween_property(_pick, "modulate:a", 1.0, 0.3)


func _on_picked(h: String) -> void:
	if _phase != "choose":
		return
	# a new hero resets the name to that hero's default; coming back from the race list keeps what was typed
	if h != _hero or _hero_name == "":
		_hero_name = ""
	_hero = h
	_pick.visible = false
	_create.visible = false
	_name.begin(h, _hero_name)


func _on_named(n: String) -> void:
	if _phase != "choose":
		return
	_hero_name = n
	_create.hero_label = n
	_create.begin(_hero)


func _on_created(h: String, r: String, c: String) -> void:
	if _phase != "choose":
		return
	_phase = "go"
	_create.visible = false
	Game.create_character(h, r, c)  # a fresh run
	Game.set_hero_name(_hero_name)
	if quick:
		Game.apply_tutorial_skip()
		print("[popple] intro done: tutorial skipped, to the Suiren docks")
		Game.goto_scene(Game.WORLD_SCENE)
	else:
		print("[popple] intro done: to the home town")
		Game.goto_scene(StoryAct1.HOME_SCENE, false)


func _unhandled_input(event: InputEvent) -> void:
	if _phase in ["choose", "go"]:
		return  # the pick, the name field and the CreationPanel read their own input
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


func _draw_stage() -> void:
	_draw_spark()
	if _fade > 0.0:
		_stage.draw_rect(Rect2(Vector2.ZERO, _stage.size), Color(0.05, 0.03, 0.08, _fade))


func _gradient(c: Control, top: Color, low: Color, y0: float, y1: float, bands := 24) -> void:
	var w := c.size.x
	for i in bands:
		var t := float(i) / bands
		c.draw_rect(Rect2(0, y0 + (y1 - y0) * t, w, (y1 - y0) / bands + 1), top.lerp(low, t))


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
