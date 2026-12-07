extends CanvasLayer
## "Help" autoload (v0.3): a clean controls overlay, toggled with H anywhere (field, battle, menus) or from the
## pause menu's "Controls" row (the gamepad route). Field keys are read from the live InputMap, so the list
## always matches the current bindings. Pauses the tree while open and restores the previous pause state.

const FIELD := [
	["Move", ["move_up", "move_left", "move_down", "move_right"]],
	["Run (hold)", ["run"]],
	["Attack (8 directions)", ["attack"]],
	["Dodge roll", ["dodge"]],
	["Skills 1 / 2 / 3", ["skill_1", "skill_2", "skill_3"]],
	["Dash (every class)", ["dash_skill"]],
	["Send Popples", ["pets"]],
	["Interact / Light Contract", ["interact"]],
	["Popple Scroll", ["scroll"]],
	["Bag", ["bag"]],
	["Pause menu (save / load)", ["pause"]],
	["Mount / get off (by spot)", ["mount"]],
	["Mount wheel", "hold M"],
	["Kazetsuru take off / land", "Space"],
]
const COMBOS := [
	["Dash Strike", "dodge > attack"],
	["Finisher (skill +50%)", "attack x3 > skill"],
	["Evasive Cast (+25%)", "dodge > skill"],
	["Charged Strike (360)", "hold attack"],
]
const BATTLE := [
	["Pick an action", "1-6 or click"],
	["Aim / move cursor", "WASD / arrows"],
	["Use / move there", "Enter / Space / J"],
	["Back", "Esc / K / right-click"],
	["Auto-battle (dev)", "F2 / Tab"],
	["Gamepad", "LB / RB pick, Y use"],
]
const MENUS := [
	["Change tabs", "A / D"],
	["Move", "W / S"],
	["Confirm / close", "J or Space / K or Esc"],
	["Skills: equip a card", "drag or Q / E / F"],
	["Skills: evolve", "J"],
	["Skills: loadout 1 / 2", "1 / 2 or LT"],
	["Crowd pack (dev)", "F3"],
]

var _box: Control
var _open := false
var _was_paused := false


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_box = Control.new()
	_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_box.mouse_filter = Control.MOUSE_FILTER_STOP
	_box.visible = false
	Layout.changed.connect(func(_m: String) -> void: Layout.fit_landscape(self))
	Layout.fit_landscape.call_deferred(self)
	_box.draw.connect(_draw_box)
	_box.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			toggle())
	add_child(_box)


func is_open() -> bool:
	return _open


func toggle() -> void:
	_open = not _open
	_box.visible = _open
	if _open:
		_was_paused = get_tree().paused
		get_tree().paused = true
		_box.queue_redraw()
		print("[popple] controls overlay open")
	else:
		get_tree().paused = _was_paused


func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var help := event.is_action_pressed(&"help")
	if help or (_open and (event.is_action_pressed(&"cancel") or event.is_action_pressed(&"dodge") or event.is_action_pressed(&"pause"))):
		toggle()
		get_viewport().set_input_as_handled()
	elif _open and (event is InputEventKey or event is InputEventJoypadButton):
		get_viewport().set_input_as_handled()  # the game underneath gets nothing while help is up


static func field_keys(actions: Variant) -> String:
	if actions is String:
		return actions
	if actions.size() == 4:
		return "WASD / arrows"
	var parts: PackedStringArray = []
	for a in actions:
		var events := InputMap.action_get_events(a)
		for e in events:
			if e is InputEventKey:
				parts.append(OS.get_keycode_string((e as InputEventKey).physical_keycode).replace("Escape", "Esc"))
				break
	return " / ".join(parts)


func _draw_box() -> void:
	var f := UITheme.font()
	var vs := _box.size
	_box.draw_rect(Rect2(Vector2.ZERO, vs), Color(UITheme.INK, 0.72))
	var r := Rect2(16, 14, vs.x - 32, vs.y - 28)
	_box.draw_rect(r, Color(UITheme.PANEL, 0.97))
	_box.draw_rect(r, UITheme.GOLD, false, 1.0)
	_box.draw_rect(r.grow(-3), UITheme.EDGE, false, 1.0)
	var title := "Controls"
	_box.draw_string(f, Vector2((vs.x - UITheme.text_width(title) * 2) / 2.0, r.position.y + 20), title, HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_BIG, UITheme.GOLD)
	var lx := r.position.x + 14
	var rx := r.position.x + r.size.x / 2.0 + 8
	var colw := r.size.x / 2.0 - 22
	var y := r.position.y + 38
	_box.draw_string(UITheme.bold(), Vector2(lx, y), "Field", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.LANTERN)
	y += 12
	for row in FIELD:
		y = _row(f, lx, y, colw, row[0], field_keys(row[1]))
	y += 6
	_box.draw_string(UITheme.bold(), Vector2(lx, y), "Combos", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.LANTERN)
	y += 12
	for row in COMBOS:
		y = _row(f, lx, y, colw, row[0], row[1])
	var ry := r.position.y + 38
	_box.draw_string(UITheme.bold(), Vector2(rx, ry), "Battle", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.LANTERN)
	ry += 12
	for row in BATTLE:
		ry = _row(f, rx, ry, colw, row[0], row[1])
	ry += 6
	_box.draw_string(UITheme.bold(), Vector2(rx, ry), "Menus", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.LANTERN)
	ry += 12
	for row in MENUS:
		ry = _row(f, rx, ry, colw, row[0], row[1])
	var foot := "H / Esc / K  close    Pad: Start > Controls"
	_box.draw_string(f, Vector2(r.end.x - 14 - UITheme.text_width(foot), r.end.y - 8), foot, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)


func _row(f: Font, x: float, y: float, w: float, what: String, keys: String) -> float:
	_box.draw_string(f, Vector2(x, y), what, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)
	var kw := UITheme.text_width(keys)
	_box.draw_string(f, Vector2(x + w - kw, y), keys, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)
	return y + 10.0
