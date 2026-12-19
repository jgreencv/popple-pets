extends CanvasLayer
## Story presentation UI in the clean 3D style (cream panel, thin gold rule, plum ink):
## letterbox bars, dialogue box (name tag + typed text + continue chevron),
## obtain banner card, fade, and the Spark glitch full-screen effect.

signal advanced

const INK := Color("4a3a52")
const INK_SOFT := Color("7a6a80")
const PAPER := Color(0.985, 0.965, 0.935, 0.95)
const GOLD := Color("d9b46a")
const GOLD_DEEP := Color("a07a3a")
const BAR_H := 27.0  # UI base is 480x270 (project stretch x2 on top of canvas_items)
const GLITCH = preload("res://three_d/story/glitch.gdshader")

var sans: SystemFont
var serif: SystemFont
var auto := true  # demo: lines advance on a timer; otherwise wait for ui_accept

var _bar_top: ColorRect
var _bar_bot: ColorRect
var _box: PanelContainer
var _name: Label
var _text: Label
var _chev: Polygon2D
var _holder: Control
var _banner: Control
var _ban_title: Label
var _ban_sub: Label
var _ban_kick: Label
var _fade: ColorRect
var _glitch: ColorRect
var _gmat: ShaderMaterial
var _t := 0.0
var _typing := false


func _ready() -> void:
	layer = 20
	sans = SystemFont.new()
	sans.font_names = PackedStringArray(["Avenir Next", "Helvetica Neue", "Segoe UI", "Inter", "Noto Sans", "DejaVu Sans", "sans-serif"])
	sans.font_weight = 500
	serif = SystemFont.new()
	serif.font_names = PackedStringArray(["Cormorant Garamond", "Georgia", "Noto Serif", "DejaVu Serif", "serif"])
	var root := Control.new()
	var th := Theme.new()
	th.default_font = sans
	th.default_font_size = 10
	root.theme = th
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_bars(root)
	_build_box(root)
	_build_banner(root)
	_fade = ColorRect.new()
	_fade.color = Color(0.09, 0.07, 0.11, 1.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade)
	_glitch = ColorRect.new()
	_glitch.set_anchors_preset(Control.PRESET_FULL_RECT)
	_glitch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gmat = ShaderMaterial.new()
	_gmat.shader = GLITCH
	_glitch.material = _gmat
	_glitch.visible = false
	root.add_child(_glitch)


func _panel(r := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = PAPER
	s.set_corner_radius_all(r)
	s.border_color = Color(GOLD, 0.8)
	s.set_border_width_all(1)
	s.content_margin_left = 9
	s.content_margin_right = 9
	s.content_margin_top = 7
	s.content_margin_bottom = 5
	s.shadow_color = Color(0.2, 0.1, 0.25, 0.14)
	s.shadow_size = 2
	return s


func _label(t: String, size: int, col: Color, font: Font = null) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if font:
		l.add_theme_font_override("font", font)
	return l


func _build_bars(root: Control) -> void:
	_bar_top = ColorRect.new()
	_bar_bot = ColorRect.new()
	for b in [_bar_top, _bar_bot]:
		b.color = Color(0.07, 0.05, 0.09)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.anchor_left = 0.0
		b.anchor_right = 1.0
		root.add_child(b)
	_bar_top.anchor_top = 0.0
	_bar_top.anchor_bottom = 0.0
	_bar_bot.anchor_top = 1.0
	_bar_bot.anchor_bottom = 1.0
	_set_bars(0.0)


func _set_bars(v: float) -> void:
	_bar_top.offset_top = 0.0
	_bar_top.offset_bottom = BAR_H * v
	_bar_bot.offset_top = -BAR_H * v
	_bar_bot.offset_bottom = 0.0


func letterbox(on: bool, dur := 1.0) -> Tween:
	var tw := create_tween()
	var from := _bar_top.offset_bottom / BAR_H
	tw.tween_method(_set_bars, from, 1.0 if on else 0.0, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	return tw


func _build_box(root: Control) -> void:
	_box = PanelContainer.new()
	_box.add_theme_stylebox_override("panel", _panel(4))
	_box.anchor_left = 0.5
	_box.anchor_right = 0.5
	_box.anchor_top = 1.0
	_box.anchor_bottom = 1.0
	_box.offset_left = -150
	_box.offset_right = 150
	_box.offset_top = -BAR_H - 38
	_box.offset_bottom = -BAR_H - 5
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_box)
	_text = _label("", 8, INK)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.custom_minimum_size = Vector2(280, 20)
	_box.add_child(_text)
	# name tag: plum chip riding on the panel's top edge
	var tag := PanelContainer.new()
	var ts := StyleBoxFlat.new()
	ts.bg_color = INK
	ts.set_corner_radius_all(2)
	ts.border_color = Color(GOLD, 0.9)
	ts.set_border_width_all(1)
	ts.content_margin_left = 6
	ts.content_margin_right = 6
	ts.content_margin_top = 0
	ts.content_margin_bottom = 1
	tag.add_theme_stylebox_override("panel", ts)
	tag.top_level = false
	tag.position = Vector2(-3, -13)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name = _label("", 6, Color("fbf3e4"), serif)
	tag.add_child(_name)
	_holder = Control.new()  # lets the tag sit outside the container's layout
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_holder)
	_holder.add_child(tag)
	_chev = Polygon2D.new()
	_chev.polygon = PackedVector2Array([Vector2(-2.5, -1.5), Vector2(2.5, -1.5), Vector2(0, 1.5)])
	_chev.color = GOLD_DEEP
	_holder.add_child(_chev)
	_box.modulate.a = 0.0
	_box.visible = false


func _build_banner(root: Control) -> void:
	_banner = Control.new()
	_banner.anchor_left = 0.5
	_banner.anchor_right = 0.5
	_banner.anchor_top = 0.24
	_banner.anchor_bottom = 0.24
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_banner)
	var card := PanelContainer.new()
	var s := _panel(5)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 5
	s.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", s)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.custom_minimum_size = Vector2(170, 0)
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.offset_left = -85
	card.offset_right = 85
	card.offset_top = -5
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.add_child(card)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 1)
	card.add_child(v)
	_ban_kick = _label("NEW PARTNER", 5, GOLD_DEEP)
	_ban_title = _label("", 14, INK, serif)
	_ban_sub = _label("", 6, INK_SOFT)
	for l in [_ban_kick, _ban_title, _ban_sub]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_ban_kick)
	v.add_child(_ban_title)
	var rule := ColorRect.new()
	rule.color = Color(GOLD, 0.85)
	rule.custom_minimum_size = Vector2(80, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(rule)
	v.add_child(_ban_sub)
	_banner.modulate.a = 0.0
	_banner.visible = false


func _process(delta: float) -> void:
	_t += delta
	if _chev and _box.visible:
		_chev.position = Vector2(_holder.size.x + 3, _holder.size.y + 1 + 0.8 * sin(_t * 5.0))
		_chev.visible = not _typing
	if not auto and Input.is_action_just_pressed("ui_accept"):
		advanced.emit()


# ------------------------------------------------------------ dialogue
func say(who: String, line: String, hold := 1.6) -> void:
	_name.text = who
	_name.get_parent().visible = who != ""
	_text.text = line
	_text.visible_ratio = 0.0
	if not _box.visible:
		_box.visible = true
		_box.position.y += 3
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_box, "modulate:a", 1.0, 0.25).set_trans(Tween.TRANS_SINE)
		tw.tween_property(_box, "position:y", _box.position.y - 3, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_typing = true
	var dur := line.length() / 42.0
	var tt := create_tween()
	tt.tween_property(_text, "visible_ratio", 1.0, dur)
	await tt.finished
	_typing = false
	if auto:
		await get_tree().create_timer(hold).timeout
	else:
		await advanced


func hide_box(dur := 0.25) -> void:
	if not _box.visible:
		return
	var tw := create_tween()
	tw.tween_property(_box, "modulate:a", 0.0, dur).set_trans(Tween.TRANS_SINE)
	await tw.finished
	_box.visible = false


# ------------------------------------------------------------ banner
func banner(title: String, sub: String, hold := 2.0) -> void:
	_ban_title.text = title
	_ban_sub.text = sub
	_banner.visible = true
	_banner.scale = Vector2(0.94, 0.94)
	_banner.position.y = 4
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_banner, "modulate:a", 1.0, 0.45).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_banner, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_banner, "position:y", 0.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await tw.finished
	await get_tree().create_timer(hold).timeout
	var out := create_tween().set_parallel(true)
	out.tween_property(_banner, "modulate:a", 0.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	out.tween_property(_banner, "position:y", -3.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await out.finished
	_banner.visible = false


# ------------------------------------------------------------ fade + glitch
func fade(to_alpha: float, dur: float) -> Tween:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", to_alpha, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return tw


## ~0.8 s Spark glitch. Calls on_peak at the white-blue flash (swap the shot there).
func spark_glitch(on_peak: Callable, dur := 0.8) -> void:
	_glitch.visible = true
	var g := func(a: float, f: float, m: float) -> void:
		_gmat.set_shader_parameter("amount", a)
		_gmat.set_shader_parameter("flash", f)
		_gmat.set_shader_parameter("mosaic", m)
	g.call(0.0, 0.0, 0.0)
	var tw := create_tween()
	# build-up: split + slices grow, a hint of mosaic
	tw.tween_method(func(t: float) -> void: g.call(t, t * t * 0.35, t * 0.25), 0.0, 1.0, dur * 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# flash peak
	tw.tween_method(func(t: float) -> void: g.call(1.0, 0.35 + 0.65 * t, 0.25 + 0.75 * t), 0.0, 1.0, dur * 0.08)
	tw.tween_callback(on_peak)
	# land: flash and mosaic resolve, slices settle
	tw.tween_method(func(t: float) -> void: g.call(1.0 - t, (1.0 - t) * (1.0 - t), (1.0 - t) * (1.0 - t)), 0.0, 1.0, dur * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw.finished
	_glitch.visible = false
