class_name ContractPrompt
extends CanvasLayer
## v0.6 systems lane: the one clear prompt of the timed Light Contract window.
## While a wild Popple is calm, a card sits low on the screen: a big OFFER CONTRACT button with the chance, the
## seconds left as a bar, and the lines that make up the chance (no hidden rules). One tap on the button, one tap
## on the Popple, Space or the pad's interact button offers the contract. Out of range the card says so instead.
## The world owns the rules (world.downed_near(), world.calm_any(), world._interact()).

var world: Node
var hero: Hero
var _root: Control
var _card: PanelContainer
var _btn: Button
var _bar: Control
var _lines: Label
var _left := 1.0
var _closing := false
var _shown: WildPopple
var _t := 0.0


func _ready() -> void:
	layer = 20
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = UITheme.get_theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UITheme.card(UITheme.GOLD, 0.94))
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(v)
	_btn = Button.new()
	_btn.focus_mode = Control.FOCUS_NONE
	_btn.custom_minimum_size = Vector2(176, 28)
	_btn.pressed.connect(_on_press)
	v.add_child(_btn)
	_bar = Control.new()
	_bar.custom_minimum_size = Vector2(176, 5)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	v.add_child(_bar)
	_lines = UITheme.label("", UITheme.PAPER)
	_lines.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lines.custom_minimum_size = Vector2(176, 0)
	v.add_child(_lines)
	_card.visible = false


func _on_press() -> void:
	if world and world.has_method(&"_interact"):
		world.call(&"_interact")


func _draw_bar() -> void:
	var w := _bar.size.x
	_bar.draw_rect(Rect2(0, 0, w, 5), UITheme.INK)
	_bar.draw_rect(Rect2(1, 1, w - 2, 3), Color("2b2440"))
	var col := Color("ff6a5a") if _closing else Color("ffe2a8")
	if _closing and int(_t * 6.0) % 2 == 0:
		col = Color("fff3c8")
	_bar.draw_rect(Rect2(1, 1, roundf((w - 2) * _left), 3), col)


func _process(delta: float) -> void:
	_t += delta
	if world == null or hero == null or not is_instance_valid(hero):
		return
	var near: WildPopple = world.call(&"downed_near") if not hero.input_locked else null
	var far: WildPopple = null
	if near == null and not hero.input_locked:
		far = world.call(&"calm_any")
	var w: WildPopple = near if near != null else far
	if w == null:
		_card.visible = false
		_shown = null
		return
	if _shown != w:
		_shown = w
		_card.modulate.a = 0.0
		create_tween().tween_property(_card, "modulate:a", 1.0, 0.12)
	_card.visible = true
	_left = clampf(w.window_left / maxf(0.01, w.window_total), 0.0, 1.0)
	_closing = ContractWindow.phase(w.window_left) == "closing"
	var info := w.contract_info()
	var pct := int(round(float(info["chance"]) * 100.0))
	var nm := w.popple.display_name() if w.popple else "Popple"
	var secs := int(ceil(w.window_left))
	if near != null:
		_btn.disabled = false
		_btn.text = "OFFER CONTRACT  %d%%" % pct
		var how := "Tap here or tap %s" % nm if Game.wants_touch() else "Space  (or click %s)" % nm
		_lines.text = "%s   %d s left\n%s" % [how, secs, "\n".join(info["lines"] as PackedStringArray)]
		_lines.text += "\nOr walk away to let it be, or attack to finish it"  # v0.6.1 live-combat: the choice
	else:
		_btn.disabled = true
		_btn.text = "%s is calm  %d%%" % [nm, pct]
		_lines.text = "Go closer to offer a contract   %d s left" % secs
	_bar.queue_redraw()
	_card.reset_size()
	var s := Layout.safe()
	var y := s.position.y + s.size.y * (0.5 if Layout.is_portrait() else 0.62)
	var x := s.position.x + (s.size.x - _card.size.x) / 2.0
	if Layout.is_portrait() and Game.wants_touch():
		x = maxf(s.position.x + 4.0, minf(x, s.position.x + s.size.x - 82.0 - _card.size.x))  # clear of the ACT / L / M buttons
	y = minf(y, s.end.y - _card.size.y - 4.0)  # v0.6 nav: five chance lines ran off the bottom in landscape (touch)
	_card.position = Vector2(roundf(x), roundf(y))
