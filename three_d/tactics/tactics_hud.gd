class_name PP3DTacticsHud
extends CanvasLayer
## Clean UI for the tactics test (same style as slice1/hud3d.gd): portrait turn bar (top centre),
## skill banner, unit card (bottom-left), command menu (bottom-right), small toasts.
## Units are the PP3DTactics.Unit objects (read: name, lv, hp, max_hp, element, color, side, alive).

const INK := Color("4a3a52")
const INK_SOFT := Color("7a6a80")
const PAPER := Color("fbf6ee")
const GOLD := Color("d9b46a")
const HP_C := Color("6cc4a4")
const CORAL := Color("e07a6e")
const ALLY_C := Color("7fa8de")

static var SANS: SystemFont
static var SERIF: SystemFont

var _root: Control
var _bar: HBoxContainer
var _card: PanelContainer
var _card_name: Label
var _card_lv: Label
var _card_hp: ProgressBar
var _card_hp_lbl: Label
var _card_el: Label
var _card_el_box: PanelContainer
var _card_dot: Panel
var _menu: PanelContainer
var _menu_title: Label
var _menu_list: VBoxContainer
var _menu_hint: HBoxContainer
var _banner: PanelContainer
var _banner_lbl: Label
var _banner_sub: Label
var _banner_tw: Tween
var _toast: Label
var _toast_tw: Tween


func _ready() -> void:
	layer = 5
	_root = Control.new()
	_root.theme = _clean_theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_title()
	_build_bar()
	_build_card()
	_build_menu()
	_build_banner()
	_build_toast()


# ------------------------------------------------------------ style
func _clean_theme() -> Theme:
	SANS = SystemFont.new()
	SANS.font_names = PackedStringArray(["Avenir Next", "Helvetica Neue", "Segoe UI", "Noto Sans", "DejaVu Sans", "sans-serif"])
	SANS.font_weight = 500
	SANS.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	SERIF = SystemFont.new()
	SERIF.font_names = PackedStringArray(["Cormorant Garamond", "Georgia", "Noto Serif", "DejaVu Serif", "serif"])
	var th := Theme.new()
	th.default_font = SANS
	th.default_font_size = 10
	return th


func _panel(r := 6, a := 0.92, border := 1, bcol := GOLD) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(PAPER, a)
	s.set_corner_radius_all(r)
	s.border_color = Color(bcol, 0.8)
	s.set_border_width_all(border)
	s.content_margin_left = 5
	s.content_margin_right = 5
	s.content_margin_top = 2
	s.content_margin_bottom = 3
	s.shadow_color = Color(0.2, 0.1, 0.25, 0.12)
	s.shadow_size = 3
	return s


func _label(t: String, size := 10, col := INK, font: Font = null) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if font:
		l.add_theme_font_override("font", font)
	return l


func _bar_pb(col: Color, w: float, h: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(w, h)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(INK, 0.18)
	bg.set_corner_radius_all(int(h / 2))
	var fg := StyleBoxFlat.new()
	fg.bg_color = col
	fg.set_corner_radius_all(int(h / 2))
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	return b


func _key(k: String) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(INK, 0.88)
	s.set_corner_radius_all(3)
	s.content_margin_left = 2
	s.content_margin_right = 2
	s.content_margin_top = 0
	s.content_margin_bottom = 0
	p.add_theme_stylebox_override("panel", s)
	p.add_child(_label(k, 5, PAPER))
	return p


func _circle(col: Color, d: float, border := 0, bcol := PAPER) -> Panel:
	var c := Panel.new()
	c.custom_minimum_size = Vector2(d, d)
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(int(d / 2) + 1)
	s.border_color = bcol
	s.set_border_width_all(border)
	c.add_theme_stylebox_override("panel", s)
	return c


# ------------------------------------------------------------ builders
func _build_title() -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _panel(6, 0.85))
	p.position = Vector2(6, 5)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	v.add_child(_label("Mossgate Rise", 9, INK, SERIF))
	v.add_child(_label("TACTICS TEST", 4, INK_SOFT))
	p.add_child(v)
	_root.add_child(p)


func _build_bar() -> void:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_CENTER_TOP)
	c.offset_left = -150
	c.offset_right = 150
	c.offset_top = 4
	c.offset_bottom = 40
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(c)
	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 2)
	_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	c.add_child(_bar)


func _build_card() -> void:
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", _panel(5, 0.92))
	_card.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_card.offset_left = 6
	_card.offset_right = 6
	_card.offset_top = -6
	_card.offset_bottom = -6
	_root.add_child(_card)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	_card.add_child(h)
	var cc := CenterContainer.new()
	_card_dot = _circle(ALLY_C, 24, 1, GOLD)
	cc.add_child(_card_dot)
	h.add_child(cc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	_card_name = _label("Hero", 10, INK, SERIF)
	_card_lv = _label("Lv 5", 6, INK_SOFT)
	_card_lv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_card_name)
	top.add_child(_card_lv)
	v.add_child(top)
	var hr := HBoxContainer.new()
	hr.add_theme_constant_override("separation", 3)
	var hl := _label("HP", 5, INK_SOFT)
	hl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hr.add_child(hl)
	_card_hp = _bar_pb(HP_C, 56, 4)
	_card_hp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hr.add_child(_card_hp)
	_card_hp_lbl = _label("60/60", 6)
	hr.add_child(_card_hp_lbl)
	v.add_child(hr)
	_card_el_box = PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(ALLY_C, 0.9)
	s.set_corner_radius_all(4)
	s.content_margin_left = 4
	s.content_margin_right = 4
	s.content_margin_bottom = 0
	_card_el_box.add_theme_stylebox_override("panel", s)
	_card_el_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_card_el = _label("STEEL", 4, PAPER)
	_card_el_box.add_child(_card_el)
	v.add_child(_card_el_box)


func _build_menu() -> void:
	_menu = PanelContainer.new()
	_menu.add_theme_stylebox_override("panel", _panel(5, 0.92))
	_menu.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_menu.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_menu.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_menu.offset_left = -6
	_menu.offset_right = -6
	_menu.offset_top = -6
	_menu.offset_bottom = -6
	_root.add_child(_menu)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	_menu.add_child(v)
	_menu_title = _label("Command", 8, INK, SERIF)
	v.add_child(_menu_title)
	_menu_list = VBoxContainer.new()
	_menu_list.add_theme_constant_override("separation", 0)
	_menu_list.custom_minimum_size = Vector2(72, 0)
	v.add_child(_menu_list)
	_menu_hint = HBoxContainer.new()
	_menu_hint.add_theme_constant_override("separation", 2)
	v.add_child(_menu_hint)
	_menu.visible = false


func _build_banner() -> void:
	_banner = PanelContainer.new()
	var s := _panel(6, 0.95, 1)
	s.content_margin_left = 9
	s.content_margin_right = 12
	s.content_margin_top = 2
	s.content_margin_bottom = 3
	_banner.add_theme_stylebox_override("panel", s)
	_banner.position = Vector2(-200, 50)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -3)
	_banner_sub = _label("SKILL", 4, INK_SOFT)
	_banner_lbl = _label("Reed Splash", 12, INK, SERIF)
	v.add_child(_banner_sub)
	v.add_child(_banner_lbl)
	_banner.add_child(v)
	_root.add_child(_banner)


func _build_toast() -> void:
	_toast = _label("", 9, INK, SERIF)
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.offset_left = -120
	_toast.offset_right = 120
	_toast.offset_top = 44
	_toast.offset_bottom = 60
	_toast.add_theme_color_override("font_outline_color", PAPER)
	_toast.add_theme_constant_override("outline_size", 4)
	_toast.modulate.a = 0.0
	_root.add_child(_toast)


# ------------------------------------------------------------ api
## order: upcoming units (first = acting now).
func set_turn_bar(order: Array) -> void:
	for c in _bar.get_children():
		c.queue_free()
	for i in order.size():
		var u = order[i]
		var cur := i == 0
		var p := PanelContainer.new()
		var st := _panel(4, 0.95 if cur else 0.85, 1, GOLD if cur else Color(GOLD, 0.6))
		st.content_margin_left = 2
		st.content_margin_right = 2
		st.content_margin_top = 2
		st.content_margin_bottom = 2
		if cur:
			st.bg_color = Color("fff3d6")
		p.add_theme_stylebox_override("panel", st)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 1)
		p.add_child(v)
		var d := 18.0 if cur else 13.0
		var cc := CenterContainer.new()
		var circ := _circle(u.color, d, 1, ALLY_C if u.side == 0 else CORAL)
		var ini := _label(u.name.substr(0, 1), 10 if cur else 7, PAPER, SERIF)
		ini.add_theme_color_override("font_outline_color", Color(INK, 0.6))
		ini.add_theme_constant_override("outline_size", 2)
		ini.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ini.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ini.set_anchors_preset(Control.PRESET_FULL_RECT)
		circ.add_child(ini)
		cc.add_child(circ)
		v.add_child(cc)
		var hb := _bar_pb(HP_C if u.side == 0 else CORAL, d + 2, 2)
		hb.max_value = u.max_hp
		hb.value = u.hp
		v.add_child(hb)
		if cur:
			var nm := _label(u.name, 5, INK)
			nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(nm)
		p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_bar.add_child(p)
		if i == 0:
			var sep := _label("›", 9, INK_SOFT)
			sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_bar.add_child(sep)


func set_unit(u) -> void:
	if u == null:
		_card.visible = false
		return
	_card.visible = true
	_card_name.text = u.name
	_card_lv.text = "Lv %d" % u.lv
	_card_hp.max_value = u.max_hp
	_card_hp.value = u.hp
	_card_hp_lbl.text = "%d/%d" % [maxi(u.hp, 0), u.max_hp]
	_card_el.text = u.element.to_upper()
	var s: StyleBoxFlat = _card_el_box.get_theme_stylebox("panel")
	s.bg_color = u.el_color
	var ds: StyleBoxFlat = _card_dot.get_theme_stylebox("panel")
	ds.bg_color = u.color
	ds.border_color = ALLY_C if u.side == 0 else CORAL
	for c in _card_dot.get_children():
		c.queue_free()
	var ini := _label(u.name.substr(0, 1), 13, PAPER, SERIF)
	ini.add_theme_color_override("font_outline_color", Color(INK, 0.6))
	ini.add_theme_constant_override("outline_size", 3)
	ini.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ini.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ini.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card_dot.add_child(ini)


## items: Array of [label, enabled]; sel = highlighted index; hide with show_menu("", []).
func show_menu(title: String, items: Array, sel := 0) -> void:
	if items.is_empty():
		_menu.visible = false
		return
	_menu.visible = true
	_menu_title.text = title
	for c in _menu_list.get_children():
		c.queue_free()
	for i in items.size():
		var on: bool = items[i][1]
		var row := PanelContainer.new()
		var s := StyleBoxFlat.new()
		s.set_corner_radius_all(3)
		s.content_margin_left = 3
		s.content_margin_right = 3
		s.content_margin_bottom = 0
		s.bg_color = Color(GOLD, 0.35) if i == sel else Color(0, 0, 0, 0)
		row.add_theme_stylebox_override("panel", s)
		var t := ("›  " if i == sel else "    ") + str(items[i][0])
		row.add_child(_label(t, 7, INK if on else Color(INK_SOFT, 0.55)))
		_menu_list.add_child(row)
	for c in _menu_hint.get_children():
		c.queue_free()
	_menu_hint.add_child(_key("Enter"))
	_menu_hint.add_child(_label("ok", 5, INK_SOFT))
	_menu_hint.add_child(_key("Esc"))
	_menu_hint.add_child(_label("back", 5, INK_SOFT))


func banner(title: String, sub := "SKILL", col := GOLD) -> void:
	_banner_lbl.text = title
	_banner_sub.text = sub
	var s: StyleBoxFlat = _banner.get_theme_stylebox("panel")
	s.border_color = col
	if _banner_tw:
		_banner_tw.kill()
	_banner.position.x = -200
	_banner_tw = create_tween()
	_banner_tw.tween_property(_banner, "position:x", 6.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tw.tween_interval(1.3)
	_banner_tw.tween_property(_banner, "position:x", -200.0, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


func toast(t: String) -> void:
	_toast.text = t
	if _toast_tw:
		_toast_tw.kill()
	_toast_tw = create_tween()
	_toast.modulate.a = 0.0
	_toast_tw.tween_property(_toast, "modulate:a", 1.0, 0.15)
	_toast_tw.tween_interval(1.1)
	_toast_tw.tween_property(_toast, "modulate:a", 0.0, 0.3)
