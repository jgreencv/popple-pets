class_name StoryTalk
extends CanvasLayer
## v0.6 story lane: a small dialogue box for the story scenes outside the world (the home town, the login night).
## say([[speaker, text], ...]) types each line; ONE tap / click / Space / Enter / pad A finishes the line or goes
## to the next one; the SKIP button (one tap) or Esc ends the whole talk. It never pauses the tree: the scene
## checks `active`. In the world, StoryDirector has its own box (same look, same rules).

signal line_changed(index: int)
signal finished(skipped: bool)

const CHAR_TIME := 0.022

var active := false
var skip_in_corner := false  ## true: SKIP sits in the screen's top-right corner, over the scene's own SKIP > (home town)
var _lines: Array = []
var _line := 0
var _shown := 0.0
var _open_t := 0.0
var _done: Callable
var _root: Control
var _catch: Control
var _box: PanelContainer
var _who: Label
var _text: Label
var _more: Label
var _skip: Button


func _ready() -> void:
	layer = 14
	process_mode = Node.PROCESS_MODE_ALWAYS  # also plays over a paused tree (dojo beats)
	_root = Control.new()
	_root.theme = UITheme.get_theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_catch = Control.new()
	_catch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_catch.mouse_filter = Control.MOUSE_FILTER_STOP
	_catch.visible = false
	_catch.gui_input.connect(_on_catch_input)
	_root.add_child(_catch)
	_box = PanelContainer.new()
	_box.add_theme_stylebox_override("panel", UITheme.card(UITheme.LANTERN, 0.94))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	_box.add_child(col)
	_who = UITheme.label("", UITheme.GOLD, 1, true)
	col.add_child(_who)
	_text = UITheme.label("", UITheme.PAPER)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_text)
	_more = UITheme.label("", Color(UITheme.MUTED, 0.9))
	_more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(_more)
	_box.visible = false
	_root.add_child(_box)
	StoryDirector.ignore_mouse(_box)
	_skip = Button.new()
	_skip.text = "SKIP >"
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.custom_minimum_size = Vector2(56, 22)
	_skip.size = Vector2(56, 22)
	_skip.visible = false
	_skip.pressed.connect(skip)
	_root.add_child(_skip)
	Layout.changed.connect(func(_m: String) -> void: _layout())
	Layout.touch_changed.connect(func(_on: bool) -> void: _layout())
	_layout()


func _layout() -> void:
	var vs := Layout.size()
	var safe := Layout.safe()
	var port := Layout.is_portrait()
	var w := minf(400.0, vs.x - 16.0)
	_box.custom_minimum_size = Vector2(w, 50)
	_box.size = Vector2(w, 0)
	_text.custom_minimum_size = Vector2(w - 12, 0)
	_box.position = Vector2(roundf((vs.x - w) / 2.0), safe.end.y - (96 if port else 64))
	# v0.6 walk: SKIP sits on the talk box's top-right corner, not the screen corner, where the area name banner
	# and the level-up card came down over it on a town arrival
	_skip.position = Vector2(_box.position.x + w - _skip.size.x, _box.position.y - _skip.size.y - 2)
	if skip_in_corner:  # the talk's catcher covers the scene's buttons: sit on top of the scene's SKIP > instead
		_skip.position = Vector2(safe.end.x - 62, safe.position.y + 6)


## v0.6: one-call helper for other farms (dojo pre/post lines, Ren beats): adds a box to `host`, plays the
## lines, calls `done`, then frees itself.  StoryTalk.play(self, StoryScript.dojo_lines("tide", "pre", Game.hero_name()), cb)
static func play(host: Node, lines: Array, done: Callable = Callable()) -> StoryTalk:
	var t := StoryTalk.new()
	host.add_child(t)
	t.say(lines, func() -> void:
		t.queue_free()
		if done.is_valid():
			done.call())
	return t


## Shows the lines one at a time; `done` runs after the last line (or the skip).
func say(lines: Array, done: Callable = Callable()) -> void:
	if lines.is_empty():
		if done.is_valid():
			done.call()
		return
	_lines = lines
	_line = 0
	_done = done
	active = true
	_open_t = 0.0
	_catch.visible = true
	_box.visible = true
	_skip.visible = true
	_layout()
	_show_line()


func _show_line() -> void:
	var who := String(_lines[_line][0])
	_who.text = who
	_who.visible = who != ""
	_text.text = String(_lines[_line][1])
	_text.add_theme_color_override("font_color", UITheme.PAPER if who != "" else Color("d8d2ea"))
	_text.visible_characters = 0
	_shown = 0.0
	_more.text = ("TAP" if Game.wants_touch() else "SPACE") + ("  >" if _line + 1 < _lines.size() else "  OK")
	line_changed.emit(_line)


func _process(delta: float) -> void:
	if not active:
		return
	_open_t += delta
	if _shown < _text.text.length():
		_shown = minf(_text.text.length(), _shown + delta / CHAR_TIME)
		_text.visible_characters = int(_shown)


## One tap / key: finish the line, next line, or close. Public so tests can drive it.
func advance() -> void:
	if not active:
		return
	if _shown < _text.text.length():
		_shown = _text.text.length()
		_text.visible_characters = -1
		return
	_line += 1
	if _line < _lines.size():
		_show_line()
	else:
		_close(false)


## The SKIP button / Esc: end the talk at once.
func skip() -> void:
	if active:
		_close(true)


func _close(skipped: bool) -> void:
	active = false
	_catch.visible = false
	_box.visible = false
	_skip.visible = false
	var cb := _done
	_done = Callable()
	finished.emit(skipped)
	if cb.is_valid():
		cb.call()


func _on_catch_input(ev: InputEvent) -> void:
	# touch = emulated mouse; act on the release so mouse focus never stays on a hidden control
	if ev is InputEventMouseButton and not ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		advance()
		_catch.accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if not active or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey and (event as InputEventKey).keycode == KEY_ESCAPE:
		skip()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"interact") or event.is_action_pressed(&"confirm") or event.is_action_pressed(&"attack") \
			or event.is_action_pressed(&"ui_accept"):
		if _open_t > 0.12:
			advance()
		get_viewport().set_input_as_handled()
