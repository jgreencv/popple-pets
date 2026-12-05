extends Node2D
## v0.5 step 2: the Pale Keep (dream world). Opens on a save, sleep, dojo clear or boss (Game.request_dream),
## plays one visit from data/dream_keep.json, shows its lore card, then wakes the hero in the world.
## Drawn in code so it reflows for portrait and landscape: white stone over a cloud sea, pale arches, gold rim
## light; the hero is the only dark shape (the Dusk Mantle, black with glowing white seams).

const CHAR_TIME := 0.022
const SKY_TOP := Color("f4f1ff")
const SKY_LOW := Color("fdf8ec")
const STONE := Color("f7f4ee")
const STONE_SHADE := Color("d9d4e6")
const RIM := Color("ffe2a8")
const CLOUD := Color("ffffff")
const MANTLE := Color("15121e")
const SEAM := Color("e9f6ff")

var visit_id := ""
var _lines: Array = []
var _line := 0
var _shown := 0.0
var _t := 0.0
var _phase := "talk"  ## talk | lore | out
var _stage: Control
var _box: PanelContainer
var _who: Label
var _text: Label
var _hint: Label
var _skip: Button
var _lore: PanelContainer
var _lore_title: Label
var _lore_body: Label


func _ready() -> void:
	Game.current_scene = Game.DREAM_SCENE
	visit_id = Game.dream_pending
	_lines = DreamKeep.lines(visit_id, Game.hero_name())
	if _lines.is_empty():
		_lines = [["", "White stone, white cloud, and quiet."]]
	var ui := CanvasLayer.new()
	ui.layer = 10
	add_child(ui)
	var root := Control.new()
	root.theme = UITheme.get_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(root)
	_stage = Control.new()
	_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.draw.connect(_draw_keep)
	root.add_child(_stage)
	_box = PanelContainer.new()
	_box.add_theme_stylebox_override("panel", UITheme.card(UITheme.GOLD, 0.9))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	_box.add_child(col)
	_who = UITheme.label("", UITheme.GOLD, 1, true)
	col.add_child(_who)
	_text = UITheme.label("", UITheme.PAPER)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_text)
	root.add_child(_box)
	_hint = UITheme.label("TAP" if Game.wants_touch() else "SPACE / CLICK", Color(UITheme.MUTED, 0.9))
	root.add_child(_hint)
	_skip = Button.new()
	_skip.text = "Skip"
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.pressed.connect(_finish)
	root.add_child(_skip)
	_lore = PanelContainer.new()
	_lore.add_theme_stylebox_override("panel", UITheme.card(UITheme.LANTERN, 0.95))
	var lc := VBoxContainer.new()
	lc.add_theme_constant_override("separation", 4)
	_lore.add_child(lc)
	lc.add_child(UITheme.label("LORE CARD", UITheme.MUTED))
	_lore_title = UITheme.label("", UITheme.GOLD, 1, true)
	lc.add_child(_lore_title)
	_lore_body = UITheme.label("", UITheme.PAPER)
	_lore_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lc.add_child(_lore_body)
	_lore.visible = false
	root.add_child(_lore)
	var lore: Array = DreamKeep.visit(visit_id).get("lore", [])
	if lore.size() >= 2:
		_lore_title.text = String(lore[0])
		_lore_body.text = String(lore[1])
	_layout()
	Layout.changed.connect(func(_m: String) -> void: _layout())
	_show_line()
	print("[popple] pale keep visit=%s lines=%d" % [visit_id, _lines.size()])


func _layout() -> void:
	var vs := Layout.size()
	var safe := Layout.safe()
	var w := minf(400.0, vs.x - 20.0)
	_box.custom_minimum_size = Vector2(w, 46)
	_box.size = Vector2(w, 0)
	_text.custom_minimum_size = Vector2(w - 12, 0)
	_box.position = Vector2(roundf((vs.x - w) / 2.0), safe.end.y - 70)
	_hint.position = Vector2(vs.x - 8 - UITheme.text_width(_hint.text), safe.end.y - 14)
	_skip.position = Vector2(vs.x - 44, safe.position.y + 6)
	var lw := minf(300.0, vs.x - 30.0)
	_lore.custom_minimum_size = Vector2(lw, 0)
	_lore_body.custom_minimum_size = Vector2(lw - 12, 0)
	_lore.position = Vector2(roundf((vs.x - lw) / 2.0), roundf(vs.y * 0.3))
	_stage.queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	if _phase == "talk":
		var full := String(_lines[_line][1]).length()
		if _shown < full:
			_shown = minf(full, _shown + delta / CHAR_TIME)
			_text.visible_characters = int(_shown)
	_stage.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	var press: bool = (event is InputEventKey and event.pressed and not event.echo and (event.is_action("ui_accept") or (event as InputEventKey).keycode in [KEY_SPACE, KEY_ENTER, KEY_E])) \
		or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and event.pressed)
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		_finish()
		get_viewport().set_input_as_handled()
		return
	if press:
		advance()
		get_viewport().set_input_as_handled()


## Next character burst, next line, the lore card, then wake up. Public so tests can drive it.
func advance() -> void:
	match _phase:
		"talk":
			var full := String(_lines[_line][1]).length()
			if _shown < full:
				_shown = full
				_text.visible_characters = -1
				return
			_line += 1
			if _line < _lines.size():
				_show_line()
			elif _lore_title.text != "":
				_phase = "lore"
				_box.visible = false
				_lore.visible = true
			else:
				_finish()
		"lore":
			_finish()


func _show_line() -> void:
	var who := String(_lines[_line][0])
	_who.text = who
	_who.visible = who != ""
	_text.text = String(_lines[_line][1])
	_text.add_theme_color_override("font_color", UITheme.PAPER if who != "" else Color("d8d2ea"))
	_shown = 0.0
	_text.visible_characters = 0


func _finish() -> void:
	if _phase == "out":
		return
	_phase = "out"
	Game.finish_dream()


# ---------- drawing ----------

func _draw_keep() -> void:
	var c := _stage
	var vs := c.size
	# sky
	var bands := 24
	for i in bands:
		var t := float(i) / bands
		c.draw_rect(Rect2(0, vs.y * t, vs.x, vs.y / bands + 1), SKY_TOP.lerp(SKY_LOW, t))
	var horizon := vs.y * (0.58 if vs.x > vs.y else 0.52)
	# far arches (giant pale gateways)
	var n := 3 if vs.x > vs.y else 2
	for i in n:
		var cx := vs.x * (float(i) + 0.5) / n
		var aw := minf(vs.x / n * 0.62, 150.0)
		var ah := horizon * 0.78
		_arch(c, Vector2(cx, horizon), aw, ah, 0.55 + 0.15 * float(i % 2))
	# floating stone platform
	var pw := minf(vs.x * 0.82, 420.0)
	var px := (vs.x - pw) / 2.0
	c.draw_rect(Rect2(px, horizon, pw, 10), STONE)
	c.draw_rect(Rect2(px, horizon + 10, pw, 3), STONE_SHADE)
	c.draw_rect(Rect2(px, horizon - 1, pw, 1), RIM)
	var under := PackedVector2Array([Vector2(px + 8, horizon + 13), Vector2(px + pw - 8, horizon + 13), Vector2(vs.x / 2.0 + 30, horizon + 54), Vector2(vs.x / 2.0 - 30, horizon + 54)])
	c.draw_colored_polygon(under, STONE_SHADE)
	# cloud sea (slow drift)
	for i in 14:
		var y := horizon + 40 + (i % 4) * 16
		var x := fmod(i * 97.0 + _t * (6.0 + (i % 3) * 3.0), vs.x + 160.0) - 80.0
		var r := 26.0 + (i % 5) * 7.0
		c.draw_circle(Vector2(x, y + sin(_t * 0.6 + i) * 2.0), r, Color(CLOUD, 0.86))
	c.draw_rect(Rect2(0, horizon + 84, vs.x, vs.y), Color(CLOUD, 0.9))
	# mentor (Lyra): a pale figure outlined in gold, left of centre
	var mx := vs.x / 2.0 - 44
	var fy := horizon - 1
	_figure(c, Vector2(mx, fy), Color("fbf7ff"), RIM, 0.0)
	# the hero in the Dusk Mantle, right of centre: the only dark shape
	_figure(c, Vector2(vs.x / 2.0 + 44, fy), MANTLE, SEAM, 0.5 + 0.5 * sin(_t * 2.2))


func _arch(c: Control, base: Vector2, w: float, h: float, a: float) -> void:
	var leg := w * 0.16
	var col := Color(STONE, a)
	c.draw_rect(Rect2(base.x - w / 2.0, base.y - h, leg, h), col)
	c.draw_rect(Rect2(base.x + w / 2.0 - leg, base.y - h, leg, h), col)
	var top := PackedVector2Array()
	var steps := 18
	for i in steps + 1:
		var ang := PI + PI * i / steps
		top.append(Vector2(base.x + cos(ang) * w / 2.0, base.y - h + sin(ang) * w * 0.35))
	for i in steps:
		c.draw_line(top[i], top[i + 1], col, leg * 0.8)
	c.draw_rect(Rect2(base.x - w / 2.0 - 2, base.y - h - 1, leg + 4, 2), Color(RIM, a * 0.8))
	c.draw_rect(Rect2(base.x + w / 2.0 - leg - 2, base.y - h - 1, leg + 4, 2), Color(RIM, a * 0.8))


## A small chibi silhouette (about 1:2.2 head to body), feet at `feet`. `glow` 0..1 brightens the seams.
func _figure(c: Control, feet: Vector2, body: Color, line: Color, glow: float) -> void:
	var head_r := 7.0
	var bh := 22.0
	var coat := PackedVector2Array([feet + Vector2(-9, 0), feet + Vector2(9, 0), feet + Vector2(6, -bh), feet + Vector2(-6, -bh)])
	c.draw_colored_polygon(coat, body)
	var hc := feet + Vector2(0, -bh - head_r + 1)
	c.draw_circle(hc, head_r, body)
	var lc := Color(line, 0.55 + 0.45 * glow)
	c.draw_line(feet + Vector2(0, -bh), feet + Vector2(0, -2), lc, 1.0)
	c.draw_line(feet + Vector2(-9, -1), feet + Vector2(9, -1), lc, 1.0)
	c.draw_line(feet + Vector2(-6, -bh), feet + Vector2(-9, 0), lc, 1.0)
	c.draw_line(feet + Vector2(6, -bh), feet + Vector2(9, 0), lc, 1.0)
	c.draw_arc(hc, head_r, 0, TAU, 20, Color(line, 0.35 + 0.4 * glow), 1.0)
	if glow > 0.0:
		c.draw_circle(feet + Vector2(0, -bh * 0.5), 14.0, Color(line, 0.05 * glow))
