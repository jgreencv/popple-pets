class_name PP3DHud
extends CanvasLayer
## Clean UI for Slice 1 (shared direction with the pixel build): crest + bars top-left,
## quest tracker top-right, context key hints bottom-right (explore / combat / combo / charge),
## loot toasts bottom-left, area title card, world prompts and nameplates, Atlas map.

const INK := Color("4a3a52")
const INK_SOFT := Color("7a6a80")
const PAPER := Color(0.985, 0.965, 0.935, 0.92)
const GOLD := Color("d9b46a")
const HP_C := Color("6cc4a4")
const SP_C := Color("ecbc62")
const CORAL := Color("e07a6e")
const CAPE := Color("c25a5f")

var player: PP3DPlayer
var cam: Camera3D
var _hp: ProgressBar
var _sp: ProgressBar
var _lv: Label
var _quest_title: Label
var _quest_obj: Label
var _hints: VBoxContainer
var _combo: VBoxContainer
var _combo_title: Label
var _toasts: VBoxContainer
var _title: VBoxContainer
var _title_main: Label
var _title_sub: Label
var _prompt_box: VBoxContainer
var _plates: Control
var _atlas: PanelContainer
var _atlas_dot: Control
var _mode := ""
var _combo_hide := 0.0
var _charge_lbl: Label


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.theme = _clean_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_plates = Control.new()
	_plates.set_anchors_preset(Control.PRESET_FULL_RECT)
	_plates.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_plates)
	_build_crest(root)
	_build_quest(root)
	_build_hints(root)
	_build_toasts(root)
	_build_title(root)
	_build_atlas(root)


# ------------------------------------------------------------ builders
## Clean vector type for the 3D build (the pixel build keeps its bitmap fonts).
static var SANS: SystemFont
static var SERIF: SystemFont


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

func _panel(r := 6, a := 0.92) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(PAPER, a)
	s.set_corner_radius_all(r)
	s.border_color = Color(GOLD, 0.7)
	s.set_border_width_all(1)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	s.shadow_color = Color(0.2, 0.1, 0.25, 0.12)
	s.shadow_size = 3
	return s


func _label(t: String, size := 10, col := INK, upper := false) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if upper:
		l.uppercase = true
	return l


func _bar(col: Color, w: float, h: float) -> ProgressBar:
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
	s.content_margin_left = 4
	s.content_margin_right = 4
	s.content_margin_top = 0
	s.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", s)
	p.add_child(_label(k, 8, Color("fbf6ee")))
	return p


func _hint_row(keys: Array, text: String, col := INK) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_END
	h.add_theme_constant_override("separation", 3)
	for i in keys.size():
		if i > 0:
			h.add_child(_label("+", 8, INK_SOFT))
		h.add_child(_key(keys[i]))
	h.add_child(_label(text, 9, col))
	return h


func _build_crest(root: Control) -> void:
	var box := HBoxContainer.new()
	box.position = Vector2(12, 10)
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	var crest := PanelContainer.new()
	var cs := StyleBoxFlat.new()
	cs.bg_color = CAPE.lightened(0.1)
	cs.set_corner_radius_all(22)
	cs.border_color = GOLD
	cs.set_border_width_all(2)
	crest.add_theme_stylebox_override("panel", cs)
	crest.custom_minimum_size = Vector2(44, 44)
	var glyph := _label("M", 20, Color("fbf6ee"))
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crest.add_child(glyph)
	box.add_child(crest)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	box.add_child(col)
	_lv = _label("Sword Master  ·  Lv 5", 9, INK, false)
	var tag := PanelContainer.new()
	tag.add_theme_stylebox_override("panel", _panel(4, 0.85))
	tag.add_child(_lv)
	col.add_child(tag)
	_hp = _bar(HP_C, 150, 7)
	_sp = _bar(SP_C, 120, 4)
	col.add_child(_hp)
	col.add_child(_sp)


func _build_quest(root: Control) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _panel(6, 0.8))
	p.anchor_left = 1.0
	p.anchor_right = 1.0
	p.offset_left = -190
	p.offset_right = -12
	p.offset_top = 10
	root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	p.add_child(v)
	var top := HBoxContainer.new()
	_quest_title = _label("First Steps", 8, Color("a07a3a"), true)
	top.add_child(_quest_title)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	top.add_child(_label("Afternoon", 8, INK_SOFT))
	v.add_child(top)
	_quest_obj = _label("Leave Suiren by the causeway gate", 10)
	_quest_obj.autowrap_mode = TextServer.AUTOWRAP_WORD
	_quest_obj.custom_minimum_size.x = 160
	v.add_child(_quest_obj)


func _build_hints(root: Control) -> void:
	_hints = VBoxContainer.new()
	_hints.anchor_left = 1.0
	_hints.anchor_right = 1.0
	_hints.anchor_top = 1.0
	_hints.anchor_bottom = 1.0
	_hints.offset_left = -330
	_hints.offset_right = -12
	_hints.offset_top = -40
	_hints.offset_bottom = -10
	_hints.alignment = BoxContainer.ALIGNMENT_END
	_hints.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(_hints)
	_combo = VBoxContainer.new()
	_combo.anchor_left = 1.0
	_combo.anchor_right = 1.0
	_combo.anchor_top = 1.0
	_combo.anchor_bottom = 1.0
	_combo.offset_left = -330
	_combo.offset_right = -12
	_combo.offset_top = -150
	_combo.offset_bottom = -36
	_combo.alignment = BoxContainer.ALIGNMENT_END
	_combo.add_theme_constant_override("separation", 2)
	_combo.visible = false
	root.add_child(_combo)
	_charge_lbl = _label("Charging  ·  release J", 11, Color("a07a3a"), true)
	_charge_lbl.anchor_left = 0.5
	_charge_lbl.anchor_right = 0.5
	_charge_lbl.anchor_top = 0.64
	_charge_lbl.offset_left = -100
	_charge_lbl.offset_right = 100
	_charge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_charge_lbl.add_theme_color_override("font_outline_color", Color("fbf6ee"))
	_charge_lbl.add_theme_constant_override("outline_size", 4)
	_charge_lbl.visible = false
	root.add_child(_charge_lbl)
	set_mode("explore")


func _build_toasts(root: Control) -> void:
	_toasts = VBoxContainer.new()
	_toasts.anchor_top = 1.0
	_toasts.anchor_bottom = 1.0
	_toasts.offset_left = 12
	_toasts.offset_right = 300
	_toasts.offset_top = -120
	_toasts.offset_bottom = -12
	_toasts.alignment = BoxContainer.ALIGNMENT_END
	_toasts.add_theme_constant_override("separation", 3)
	root.add_child(_toasts)


func _build_title(root: Control) -> void:
	_title = VBoxContainer.new()
	_title.anchor_left = 0.5
	_title.anchor_right = 0.5
	_title.anchor_top = 0.2
	_title.offset_left = -260
	_title.offset_right = 260
	_title.alignment = BoxContainer.ALIGNMENT_CENTER
	_title.modulate.a = 0.0
	root.add_child(_title)
	_title_sub = _label("Hunto", 9, Color("fbf6ee"), true)
	_title_main = _label("", 30, Color("fbf6ee"))
	_title_main.add_theme_font_override("font", SERIF)
	for l in [_title_sub, _title_main]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_outline_color", Color(0.29, 0.23, 0.32, 0.55))
		l.add_theme_constant_override("outline_size", 6)
		_title.add_child(l)
	var rule := ColorRect.new()
	rule.color = Color(GOLD, 0.9)
	rule.custom_minimum_size = Vector2(120, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_title.add_child(rule)


func _build_atlas(root: Control) -> void:
	_atlas = PanelContainer.new()
	_atlas.add_theme_stylebox_override("panel", _panel(10, 0.96))
	_atlas.anchor_left = 0.5
	_atlas.anchor_right = 0.5
	_atlas.anchor_top = 0.5
	_atlas.anchor_bottom = 0.5
	_atlas.offset_left = -230
	_atlas.offset_right = 230
	_atlas.offset_top = -130
	_atlas.offset_bottom = 130
	_atlas.visible = false
	root.add_child(_atlas)
	var v := VBoxContainer.new()
	_atlas.add_child(v)
	v.add_child(_label("Atlas  ·  Hunto", 9, Color("a07a3a"), true))
	var map := Control.new()
	map.custom_minimum_size = Vector2(440, 200)
	v.add_child(map)
	var nodes := [["Suiren", Vector2(40, 150), true], ["Reedmarsh Causeway", Vector2(150, 110), false],
		["Ashibe", Vector2(250, 80), true], ["Mistfoot Climb", Vector2(330, 60), false], ["Kirimori", Vector2(410, 30), true]]
	var line := Line2D.new()
	line.width = 3
	line.default_color = Color("c6b08a")
	for n in nodes:
		line.add_point(n[1])
	map.add_child(line)
	for n in nodes:
		var dot := ColorRect.new()
		var s: float = 10.0 if n[2] else 6.0
		dot.size = Vector2(s, s)
		dot.position = n[1] - Vector2(s, s) / 2
		dot.color = INK if n[2] else INK_SOFT
		map.add_child(dot)
		var l := _label(n[0], 8, INK)
		l.position = n[1] + Vector2(-20, 8)
		map.add_child(l)
	_atlas_dot = ColorRect.new()
	_atlas_dot.size = Vector2(8, 8)
	(_atlas_dot as ColorRect).color = CAPE
	map.add_child(_atlas_dot)
	v.add_child(_hint_row(["M"], "Close   ·   pick a town to plan a route"))


# ------------------------------------------------------------ API
func set_mode(m: String) -> void:
	if m == _mode:
		return
	_mode = m
	for c in _hints.get_children():
		c.queue_free()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	var items := []
	if m == "explore":
		items = [[["J"], "Attack"], [["M"], "Atlas"], [["Shift"], "Sprint"], [["Space"], "Jump"], [["Q"], "Drink"]]
	else:
		items = [[["J"], "Attack"], [["Hold J"], "Charge"], [["K"], "Dodge"], [["R"], "Dash"], [["L"], "Assist"]]
	for it in items:
		row.add_child(_hint_row(it[0], it[1]))
	_hints.add_child(row)


func show_combo(step: int, label: String) -> void:
	for c in _combo.get_children():
		c.queue_free()
	if step == 0:
		_combo.visible = false
		return
	_combo.visible = true
	_combo_hide = 1.4
	_combo.add_child(_aligned(_label(label, 9, Color("a07a3a"), true)))
	var nexts := []
	if step < 3:
		nexts.append([["J"], ["Basic Attack II", "Basic Attack III"][step - 1]])
	else:
		nexts.append([["Q"], "Finisher"])
	nexts.append([["Hold J"], "Charged Slash"])
	nexts.append([["Shift", "J"], "Guard-step Parry"])
	nexts.append([["Space"], "Jump Cancel"])
	for n in nexts:
		_combo.add_child(_hint_row(n[0], n[1]))


func _aligned(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return l


func show_charge(on: bool, ready: bool) -> void:
	_charge_lbl.visible = on
	_charge_lbl.text = "Charged!  ·  release J" if ready else "Charging  ·  release J"


func toast(t: String) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _panel(4, 0.86))
	p.add_child(_label(t, 9))
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_toasts.add_child(p)
	while _toasts.get_child_count() > 4:
		_toasts.get_child(0).free()
	var tw := p.create_tween()
	tw.tween_interval(3.2)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)


func area_title(main: String, sub: String) -> void:
	_title_main.text = main
	_title_sub.text = sub
	var tw := _title.create_tween()
	tw.tween_property(_title, "modulate:a", 1.0, 0.6)
	tw.tween_interval(2.4)
	tw.tween_property(_title, "modulate:a", 0.0, 0.9)


func set_quest(title: String, obj: String) -> void:
	_quest_title.text = title
	_quest_obj.text = obj


func toggle_atlas(progress: float) -> void:
	_atlas.visible = not _atlas.visible
	var a := Vector2(40, 150)
	var b := Vector2(150, 110)
	var c := Vector2(250, 80)
	var pos := a.lerp(b, clampf(progress * 2.0, 0, 1)) if progress < 0.5 else b.lerp(c, (progress - 0.5) * 2.0)
	_atlas_dot.position = pos - Vector2(4, 4)


var _acard: PanelContainer


## 3D Atlas card: selected town + map keys. Empty dict hides it.
func atlas_card(info: Dictionary) -> void:
	if _acard:
		_acard.queue_free()
		_acard = null
	_hints.visible = info.is_empty()
	if info.is_empty():
		return
	_acard = PanelContainer.new()
	_acard.add_theme_stylebox_override("panel", _panel(8, 0.94))
	_acard.anchor_left = 0.5
	_acard.anchor_right = 0.5
	_acard.anchor_top = 1.0
	_acard.anchor_bottom = 1.0
	_acard.offset_left = -170
	_acard.offset_right = 170
	_acard.offset_top = -78
	_acard.offset_bottom = -14
	get_child(0).add_child(_acard)
	var v := VBoxContainer.new()
	_acard.add_child(v)
	v.add_child(_label("Atlas  ·  Hunto   %d / %d" % [info.index + 1, info.count], 8, Color("a07a3a"), true))
	var nm := _label(info.name, 18)
	nm.add_theme_font_override("font", SERIF)
	v.add_child(nm)
	var lv: Array = info.level
	var sub := ("Town  ·  Lv %d-%d" % [lv[0], lv[1]]) if lv.size() > 1 else "Town"
	v.add_child(_label(sub, 9, INK_SOFT))
	v.add_child(_hint_row(["A", "D"], "Choose town     ") )
	v.get_child(3).add_child(_key("M"))
	v.get_child(3).add_child(_label("Close", 9))


func atlas_open() -> bool:
	return _atlas.visible


## Called each frame by the world with what to draw over 3D things.
## plates: Array of [world_pos, name, level, hp01, hostile, show_hp]; prompts: Array of [world_pos, key, text, enabled]
func draw_world(plates: Array, prompts: Array) -> void:
	for c in _plates.get_children():
		c.queue_free()
	if cam == null:
		return
	for pl in plates:
		if cam.is_position_behind(pl[0]):
			continue
		var sp := _to_ui(pl[0])
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 1)
		var nm := _label("%s  Lv %d" % [pl[1], pl[2]], 8, CORAL if pl[4] else INK)
		nm.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.85))
		nm.add_theme_constant_override("outline_size", 3)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(nm)
		if pl[5]:
			var b := _bar(CORAL if pl[4] else HP_C, 46, 3)
			b.value = pl[3] * 100.0
			b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			v.add_child(b)
		v.position = sp - Vector2(40, 12)
		v.custom_minimum_size.x = 80
		_plates.add_child(v)
	var y := 0.0
	for pr in prompts:
		var sp := _to_ui(pr[0])
		var p := PanelContainer.new()
		var st := _panel(9, 0.94)
		if not pr[3]:
			st.bg_color = Color(0.9, 0.88, 0.9, 0.85)
		p.add_theme_stylebox_override("panel", st)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 4)
		h.add_child(_key(pr[1]))
		h.add_child(_label(pr[2], 9, INK if pr[3] else INK_SOFT))
		p.add_child(h)
		p.position = sp + Vector2(14, -10 + y)
		y += 20
		_plates.add_child(p)


func _to_ui(wp: Vector3) -> Vector2:
	var vp := cam.unproject_position(wp)
	var real := get_viewport().get_visible_rect().size
	var ui := _plates.get_viewport_rect().size
	return vp * (ui / real) if real.x > 0 else vp


func _process(delta: float) -> void:
	if player:
		_hp.value = player.hp / player.hp_max * 100.0
		_sp.value = player.sp / player.sp_max * 100.0
		_lv.text = "Sword Master  ·  Lv %d" % player.level
	if _combo.visible:
		_combo_hide -= delta
		if _combo_hide <= 0.0:
			_combo.visible = false
