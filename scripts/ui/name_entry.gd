class_name NameEntry
extends Control
## v0.6 story lane: the hero's name ("choose yourself", after the hero pick). Default Zeke (boy) or Mika (girl).
##   Keyboard: the field is focused with the default selected, so typing replaces it; Enter confirms.
##   Phone: tap the field for the on-screen keyboard, or tap one of the preset names; then tap OK (one tap each).
##   Pad: d-pad down to the preset names, A picks one, down to OK, A confirms (A in the field confirms the default).
## Names are cleaned by StoryScript.clean_name (at most 10 letters, digits, space, - and ').

signal named(hero_name: String)
signal back

var hero := "boy"
var heading := "WHAT DO THEY CALL YOU?"
var _h: Label
var _sub: Label
var _edit: LineEdit
var _chips: Array[Button] = []
var _ok: Button
var _back: Button
var _spr: AnimatedSprite2D
var _was_touch := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_h = UITheme.label(heading, UITheme.GOLD, 2)
	_h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_h)
	_spr = AnimatedSprite2D.new()
	add_child(_spr)
	_edit = LineEdit.new()
	_edit.max_length = StoryScript.NAME_MAX
	_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_edit.custom_minimum_size = Vector2(150, 24)
	_edit.size = Vector2(150, 24)
	_edit.caret_blink = true
	_edit.select_all_on_focus = true
	_edit.context_menu_enabled = false
	_edit.virtual_keyboard_enabled = true
	_edit.add_theme_font_override("font", UITheme.bold())
	_edit.add_theme_font_size_override("font_size", UITheme.FONT_PX * 2)
	_edit.add_theme_color_override("font_color", UITheme.PAPER)
	_edit.add_theme_color_override("caret_color", UITheme.GOLD)
	_edit.add_theme_color_override("selection_color", Color(UITheme.LANTERN, 0.45))
	_edit.add_theme_stylebox_override("normal", UITheme.box(Color(UITheme.INK, 0.92), UITheme.EDGE, 1, 4))
	_edit.add_theme_stylebox_override("focus", UITheme.box(Color(UITheme.INK, 0.96), UITheme.GOLD, 1, 4))
	_edit.text_submitted.connect(func(_t: String) -> void: confirm())
	add_child(_edit)
	_sub = UITheme.label("", UITheme.PAPER)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_sub)
	for i in 6:
		var b := Button.new()
		b.custom_minimum_size = Vector2(56, 24)
		b.size = Vector2(56, 24)
		b.pressed.connect(_on_chip.bind(i))
		add_child(b)
		_chips.append(b)
	_ok = Button.new()
	_ok.text = "OK >"
	_ok.custom_minimum_size = Vector2(96, 26)
	_ok.size = Vector2(96, 26)
	_ok.pressed.connect(confirm)
	add_child(_ok)
	_back = Button.new()
	_back.text = "< BACK"
	_back.focus_mode = Control.FOCUS_NONE
	_back.custom_minimum_size = Vector2(60, 22)
	_back.size = Vector2(60, 22)
	_back.pressed.connect(func() -> void:
		visible = false
		back.emit())
	add_child(_back)
	Layout.changed.connect(func(_m: String) -> void: layout())
	Layout.touch_changed.connect(func(_on: bool) -> void: layout())
	layout()


## Opens the step for `p_hero` with `current` (or the hero's default) in the field.
func begin(p_hero: String, current := "") -> void:
	hero = p_hero
	_was_touch = Game.wants_touch()
	visible = true
	HeroVisual.apply_to(_spr, HeroVisual.resolve(hero))
	SheetLoader.play_dir(_spr, ["idle"], "s")
	_edit.text = current if current != "" else StoryScript.default_name(hero)
	var names := StoryScript.name_presets(hero)
	for i in _chips.size():
		_chips[i].visible = i < names.size()
		if i < names.size():
			_chips[i].text = String(names[i])
	layout()
	if _was_touch:
		_edit.release_focus()  # the on-screen keyboard only comes up when the field is tapped
	else:
		_edit.grab_focus()
		_edit.select_all()
		_edit.caret_column = _edit.text.length()


func layout() -> void:
	if _h == null:
		return
	var vs := Layout.size()
	var sa := Layout.safe()
	var port := Layout.is_portrait()
	_h.text = heading
	_h.custom_minimum_size = Vector2(vs.x - 20, 0)  # the wrap width first, else the label sizes for 0 width (very tall)
	_h.size = Vector2(vs.x - 20, 0)
	_h.size = Vector2(vs.x - 20, maxf(_h.get_minimum_size().y, 40 if port else 20))
	_h.position = Vector2(10, roundf(sa.position.y + vs.y * (0.08 if port else 0.07)))
	var cx := roundf(vs.x / 2.0)
	# portrait keeps everything in the top half, so the phone keyboard never covers the field
	var top := roundf(_h.position.y + _h.size.y + (64 if port else 58))
	_spr.position = Vector2(cx, top - 8)
	_edit.position = Vector2(cx - 75, top)
	_sub.text = "TAP THE NAME TO TYPE, OR PICK ONE" if Game.wants_touch() else "TYPE A NAME   ENTER: OK   DOWN: PRESETS"
	_sub.size = Vector2(vs.x, 10)
	_sub.position = Vector2(0, top + 30)
	var cols := 3 if port else 6
	var cw := 60.0
	var gx := cx - cols * cw / 2.0
	var n := 0
	for i in _chips.size():
		if not _chips[i].visible:
			continue
		_chips[i].position = Vector2(roundf(gx + (n % cols) * cw + 2), top + 46 + (n / cols) * 28)
		n += 1
	var rows := int(ceil(n / float(cols)))
	_ok.position = Vector2(cx - 48, top + 46 + rows * 28 + 6)
	_back.position = Vector2(sa.position.x + 10, _ok.position.y + 2)
	# focus order for pad and arrow keys: field > presets > OK
	for i in _chips.size():
		_chips[i].focus_neighbor_top = _chips[i].get_path_to(_edit) if i < cols else _chips[i].get_path_to(_chips[i - cols])
		_chips[i].focus_neighbor_bottom = _chips[i].get_path_to(_ok) if i + cols >= n else _chips[i].get_path_to(_chips[i + cols])
	if n > 0:
		_edit.focus_neighbor_bottom = _edit.get_path_to(_chips[0])
		_ok.focus_neighbor_top = _ok.get_path_to(_chips[mini(n - 1, (rows - 1) * cols)])
	queue_redraw()


func _draw() -> void:
	var vs := Layout.size()
	draw_rect(Rect2(Vector2.ZERO, vs), Color(UITheme.INK, 0.45))
	draw_rect(Rect2(0, _h.position.y - 6, vs.x, _h.size.y + 10), Color(UITheme.INK, 0.78))
	draw_rect(Rect2(0, _sub.position.y - 4, vs.x, 18), Color(UITheme.INK, 0.7))


func _on_chip(i: int) -> void:
	_edit.text = _chips[i].text
	_edit.caret_column = _edit.text.length()
	if Game.wants_touch():
		_edit.release_focus()
		DisplayServer.virtual_keyboard_hide()


## The cleaned name in the field right now.
func current_name() -> String:
	return StoryScript.clean_name(_edit.text, hero)


func set_name_text(t: String) -> void:
	_edit.text = t


func confirm() -> void:
	if not visible:
		return
	var n := current_name()
	_edit.release_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()
	# a phone keyboard sends key presses, which would switch the touch buttons off: put them back
	if _was_touch and not Layout.touch_ui:
		Layout.set_touch(true)
	visible = false
	named.emit(n)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if not (event is InputEventKey or event is InputEventJoypadButton):
		return
	# nothing focused (touch, or after a click away): Enter / pad A still confirms, B goes back
	if event.is_action_pressed(&"ui_accept") or (event is InputEventJoypadButton and event.is_action_pressed(&"confirm")):
		confirm()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_cancel"):
		visible = false
		back.emit()
		get_viewport().set_input_as_handled()
	elif get_viewport().gui_get_focus_owner() == null and (event.is_action_pressed(&"ui_down") or event.is_action_pressed(&"ui_up")):
		_edit.grab_focus()
		get_viewport().set_input_as_handled()
