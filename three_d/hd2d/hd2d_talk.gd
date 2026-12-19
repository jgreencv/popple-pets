class_name HD2DTalk
extends CanvasLayer
## A dialogue box on the 480x270 UI grid: speaker name, a line that types out, then waits for Space or Enter
## (or moves on by itself in films and tests). `say` takes [[speaker, line], ...] and finishes with `done`.

signal done
signal line_shown(speaker: String, text: String)

const W := 330.0
const H := 70.0

var busy := false
var auto := false        ## move on by itself (films, tests)
var spoken: Array = []   ## every line shown: [speaker, text]
var _panel: PanelContainer
var _name: Label
var _text: Label
var _hint: Label
var _advance := false


func _ready() -> void:
	layer = 8
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.06, 0.12, 0.93)
	sb.border_color = Color("e8c56b")
	sb.set_border_width_all(1)
	sb.border_width_top = 2
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 3
	sb.content_margin_bottom = 4
	_panel.add_theme_stylebox_override(&"panel", sb)
	_panel.custom_minimum_size = Vector2(W, H)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 0)
	_panel.add_child(col)
	_name = Label.new()
	_name.add_theme_color_override(&"font_color", Color("ffd98a"))
	col.add_child(_name)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(W - 16, 0)
	_text.add_theme_color_override(&"font_color", Color(1, 0.97, 0.9))
	col.add_child(_text)
	_hint = Label.new()
	_hint.text = "Space"
	_hint.add_theme_color_override(&"font_color", Color(1, 0.9, 0.6, 0.7))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.visible = false  # the box is sized for a name and three lines; Space to go on is in the help line
	_panel.visible = false
	add_child(_panel)


func say(lines: Array) -> void:
	busy = true
	_panel.visible = true
	var vs := get_viewport().get_visible_rect().size
	_panel.position = Vector2((vs.x - W) / 2.0, vs.y - H - 6)
	for ln: Array in lines:
		var who := String(ln[0])
		var txt := String(ln[1])
		spoken.append([who, txt])
		line_shown.emit(who, txt)
		_name.text = who
		_text.text = txt
		_text.visible_ratio = 0.0
		await get_tree().process_frame  # let the wrapped text size the box, then sit it on the bottom edge
		_panel.position = Vector2((vs.x - W) / 2.0, vs.y - maxf(H, _panel.size.y) - 4)
		if OS.is_debug_build() and spoken.size() == 2:
			print("HD2D talk box ", _panel.size, " in ", vs)
		var type_t := clampf(txt.length() * 0.028, 0.35, 2.2)
		var tw := create_tween()
		tw.tween_property(_text, "visible_ratio", 1.0, type_t)
		await tw.finished
		_advance = false
		var wait := 0.0
		var need := 1.1 + txt.length() * 0.035
		while not _advance and not (auto and wait >= need):
			await get_tree().process_frame
			wait += get_process_delta_time()
	_panel.visible = false
	busy = false
	done.emit()


func _unhandled_input(e: InputEvent) -> void:
	if not busy:
		return
	if e.is_action_pressed(&"hd2d_jump") or e.is_action_pressed(&"ui_accept"):
		if _text.visible_ratio < 1.0:
			return
		_advance = true
		get_viewport().set_input_as_handled()
