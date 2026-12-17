class_name TBHud
extends Control
## Turn-based HD-2D HUD. FFTA turn order across the top, the Dofus-style cast bar at the bottom (portrait, HP,
## AP and MP pips, skills with their AP cost, End turn), the chain strip with its fusion hint, the Divinity gauge,
## the turn showcase banner and a target card. Layout is in the project's UI units (480 x 270).

signal skill_pressed(i: int)
signal end_pressed()
signal divinity_pressed()

const INK := Color("1d1830")
const PANEL := Color(0.11, 0.09, 0.18, 0.88)
const EDGE := Color("5c5f9a")
const PAPER := Color("fff3dc")
const GOLD := Color("ffd27a")
const MUTED := Color("b8a8c8")
const AP_C := Color("6fb7ff")
const MP_C := Color("8fe08a")
const ALLY := Color("6fb7e6")
const FOE := Color("ff7a6a")
const FS := 9

var timeline: HBoxContainer
var bar: PanelContainer
var portrait: TextureRect
var name_l: Label
var hp_l: Label
var hp_bar: ColorRect
var hp_back: ColorRect
var ap_row: HBoxContainer
var mp_row: HBoxContainer
var skills_row: HBoxContainer
var end_btn: Button
var chain_l: Label
var hint_l: Label
var gauge_fill: ColorRect
var gauge_l: Label
var div_btn: Button
var banner: PanelContainer
var banner_l: Label
var banner_sub: Label
var banner_pic: TextureRect
var target_card: PanelContainer
var target_l: Label
var log_l: Label
var cast_l: Label
var _skill_btns: Array = []
var _portraits := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_timeline()
	_build_bar()
	_build_gauge()
	_build_banner()
	_build_target()
	log_l = _label("", FS, PAPER)
	log_l.position = Vector2(6, 26)
	add_child(log_l)
	cast_l = _label("", FS * 2, GOLD)
	cast_l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	cast_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cast_l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	cast_l.position.y = 34
	cast_l.modulate.a = 0.0
	add_child(cast_l)


static func box(bg: Color, edge: Color, pad := 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(1)
	s.set_corner_radius_all(2)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad
	s.content_margin_bottom = pad
	return s


func _label(t: String, size: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", c)
	l.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override(&"shadow_offset_x", 1)
	l.add_theme_constant_override(&"shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func portrait_of(sheet_path: String) -> Texture2D:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(sheet_path))
	if not (d is Dictionary):
		return null
	var png := sheet_path.get_base_dir().path_join(String(d.get("image", sheet_path.get_file().get_basename() + ".png")))
	var a: Dictionary = d.get("anims", {}).get("idle_s", {})
	var fi := int((a.get("frames", [0]) as Array)[0])
	var f: Dictionary = (d.get("frames", []) as Array)[fi]
	var at := AtlasTexture.new()
	at.atlas = load(png)
	# crop to the upper part of the cell: the face and shoulders read better than the whole body at 16 px
	var h := float(f["h"])
	at.region = Rect2(float(f["x"]), float(f["y"]) + h * 0.12, float(f["w"]), h * 0.7)
	return at


func _pic(u: CombatUnit, sz: float) -> TextureRect:
	var tr := TextureRect.new()
	if not _portraits.has(u.sheet):
		_portraits[u.sheet] = portrait_of(u.sheet)
	tr.texture = _portraits[u.sheet]
	tr.custom_minimum_size = Vector2(sz, sz)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.modulate = u.tint
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


# --- turn order --------------------------------------------------------------------------------------------------

func _build_timeline() -> void:
	var wrap := PanelContainer.new()
	wrap.add_theme_stylebox_override(&"panel", box(PANEL, EDGE, 2))
	wrap.position = Vector2(6, 5)
	add_child(wrap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 2)
	wrap.add_child(row)
	var t := _label("TURN", FS, MUTED)
	row.add_child(t)
	timeline = HBoxContainer.new()
	timeline.add_theme_constant_override(&"separation", 2)
	row.add_child(timeline)


func set_timeline(order: Array) -> void:
	for c in timeline.get_children():
		c.queue_free()
	for i in order.size():
		var u: CombatUnit = order[i]
		var p := PanelContainer.new()
		var sz := 18.0 if i == 0 else 13.0
		p.add_theme_stylebox_override(&"panel", box(Color(0.16, 0.14, 0.26, 0.95) if i > 0 else Color(0.32, 0.26, 0.1, 0.95), ALLY if u.side == 0 else FOE, 0))
		p.add_child(_pic(u, sz))
		timeline.add_child(p)


# --- cast bar ----------------------------------------------------------------------------------------------------

func _build_bar() -> void:
	bar = PanelContainer.new()
	bar.add_theme_stylebox_override(&"panel", box(PANEL, EDGE, 3))
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.position.y -= 4
	add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 4)
	bar.add_child(row)
	var pp := PanelContainer.new()
	pp.add_theme_stylebox_override(&"panel", box(Color(0.2, 0.18, 0.3), EDGE, 0))
	portrait = TextureRect.new()
	portrait.custom_minimum_size = Vector2(30, 30)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pp.add_child(portrait)
	row.add_child(pp)
	var stats := VBoxContainer.new()
	stats.add_theme_constant_override(&"separation", 0)
	stats.custom_minimum_size.x = 74
	row.add_child(stats)
	name_l = _label("", FS, PAPER)
	stats.add_child(name_l)
	var hb := Control.new()
	hb.custom_minimum_size = Vector2(70, 4)
	hp_back = ColorRect.new()
	hp_back.color = Color(0.05, 0.04, 0.08)
	hp_back.size = Vector2(70, 4)
	hb.add_child(hp_back)
	hp_bar = ColorRect.new()
	hp_bar.color = Color("8fe08a")
	hp_bar.size = Vector2(70, 4)
	hb.add_child(hp_bar)
	stats.add_child(hb)
	hp_l = _label("", FS, MUTED)
	stats.add_child(hp_l)
	var pips := VBoxContainer.new()
	pips.add_theme_constant_override(&"separation", 1)
	row.add_child(pips)
	ap_row = HBoxContainer.new()
	ap_row.add_theme_constant_override(&"separation", 1)
	mp_row = HBoxContainer.new()
	mp_row.add_theme_constant_override(&"separation", 1)
	pips.add_child(ap_row)
	pips.add_child(mp_row)
	skills_row = HBoxContainer.new()
	skills_row.add_theme_constant_override(&"separation", 2)
	row.add_child(skills_row)
	end_btn = _button("END", Color(0.35, 0.18, 0.2))
	end_btn.custom_minimum_size = Vector2(30, 30)
	end_btn.pressed.connect(func(): end_pressed.emit())
	row.add_child(end_btn)
	# chain strip above the bar
	var strip := PanelContainer.new()
	strip.add_theme_stylebox_override(&"panel", box(Color(0.1, 0.08, 0.16, 0.8), Color(0.55, 0.45, 0.25), 2))
	strip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	strip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	strip.position.y -= 46
	add_child(strip)
	var sv := HBoxContainer.new()
	sv.add_theme_constant_override(&"separation", 6)
	strip.add_child(sv)
	chain_l = _label("", FS, GOLD)
	sv.add_child(chain_l)
	hint_l = _label("", FS, MUTED)
	sv.add_child(hint_l)


func _button(t: String, bg: Color) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_size_override(&"font_size", FS)
	b.add_theme_stylebox_override(&"normal", box(bg, EDGE, 1))
	b.add_theme_stylebox_override(&"hover", box(bg.lightened(0.2), Color(1, 0.95, 0.8), 1))
	b.add_theme_stylebox_override(&"pressed", box(bg.darkened(0.2), GOLD, 1))
	b.add_theme_stylebox_override(&"disabled", box(bg.darkened(0.45), Color(0.3, 0.3, 0.4), 1))
	b.add_theme_stylebox_override(&"focus", box(bg, GOLD, 1))
	b.add_theme_color_override(&"font_color", PAPER)
	b.add_theme_color_override(&"font_disabled_color", Color(0.5, 0.48, 0.55))
	b.focus_mode = Control.FOCUS_NONE
	return b


func _pip(c: Color, on: bool) -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(5, 5)
	r.color = c if on else Color(0.22, 0.2, 0.3)
	return r


## Fill the bar for the unit whose turn it is. skills: Array of skill dicts; selected: index or -1.
func show_unit(u: CombatUnit, ap: int, mp: int, skills: Array, selected: int, can_act: bool) -> void:
	bar.visible = true
	if not _portraits.has(u.sheet):
		_portraits[u.sheet] = portrait_of(u.sheet)
	portrait.texture = _portraits[u.sheet]
	portrait.modulate = u.tint
	var cls: String = {"warrior": "Warrior", "light_bearer": "Light Bearer", "beast_tamer": "Beast Tamer"}.get(u.class_id, "Popple")
	name_l.text = "%s  Lv %d  %s" % [u.name, u.level, cls]
	hp_l.text = "HP %d/%d" % [u.hp, u.max_hp()]
	hp_bar.size.x = 70.0 * clampf(float(u.hp) / u.max_hp(), 0.0, 1.0)
	hp_bar.color = Color("8fe08a") if u.side == 0 else FOE
	for c in ap_row.get_children():
		c.queue_free()
	for c in mp_row.get_children():
		c.queue_free()
	var al := _label("AP", FS, AP_C)
	al.custom_minimum_size.x = 13
	ap_row.add_child(al)
	for i in u.max_ap():
		ap_row.add_child(_pip(AP_C, i < ap))
	var ml := _label("MP", FS, MP_C)
	ml.custom_minimum_size.x = 13
	mp_row.add_child(ml)
	for i in maxi(u.max_mp(), mp):
		mp_row.add_child(_pip(MP_C, i < mp))
	for b in _skill_btns:
		(b as Node).queue_free()
	_skill_btns.clear()
	for i in skills.size():
		var s: Dictionary = skills[i]
		var b := _button("%d %s\n%d AP" % [i + 1, _short(String(s.get("name", ""))), int(s.get("ap", 2))],
			Color(0.38, 0.3, 0.12) if i == selected else Color(0.2, 0.2, 0.36))
		b.custom_minimum_size = Vector2(46, 30)
		b.disabled = not can_act or int(s.get("ap", 2)) > ap
		var idx := i
		b.pressed.connect(func(): skill_pressed.emit(idx))
		skills_row.add_child(b)
		_skill_btns.append(b)
	end_btn.disabled = not can_act


func _short(n: String) -> String:
	return n if n.length() <= 10 else n.substr(0, 9) + "."


func hide_bar() -> void:
	bar.visible = false


func set_chain(links: Array, hint: String) -> void:
	var parts := PackedStringArray()
	for i in 3:
		parts.append("[%s]" % (String(links[i]) if i < links.size() else "  "))
	chain_l.text = "CHAIN " + " > ".join(parts)
	hint_l.text = hint


# --- Divinity ----------------------------------------------------------------------------------------------------

func _build_gauge() -> void:
	var wrap := PanelContainer.new()
	wrap.add_theme_stylebox_override(&"panel", box(PANEL, EDGE, 2))
	wrap.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	wrap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	wrap.position += Vector2(-6, 5)
	add_child(wrap)
	var v := VBoxContainer.new()
	v.add_theme_constant_override(&"separation", 1)
	wrap.add_child(v)
	gauge_l = _label("LIGHT", FS, Color("ffe9a8"))
	v.add_child(gauge_l)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(80, 5)
	var back := ColorRect.new()
	back.color = Color(0.05, 0.04, 0.08)
	back.size = Vector2(80, 5)
	holder.add_child(back)
	gauge_fill = ColorRect.new()
	gauge_fill.color = Color("7fd0ff")
	gauge_fill.size = Vector2(0, 5)
	holder.add_child(gauge_fill)
	v.add_child(holder)
	div_btn = _button("D  Divinity", Color(0.12, 0.3, 0.42))
	div_btn.visible = false
	div_btn.pressed.connect(func(): divinity_pressed.emit())
	v.add_child(div_btn)


func set_gauge(v: int, mx: int, name_text: String, ready: bool) -> void:
	gauge_fill.size.x = 80.0 * clampf(float(v) / mx, 0.0, 1.0)
	gauge_l.text = ("LIGHT FULL" if ready or v >= mx else "LIGHT %d%%" % int(100.0 * v / mx))
	div_btn.visible = ready
	div_btn.text = "D  %s" % name_text
	gauge_fill.color = Color("fff6cf") if v >= mx else Color("ffd56a")


# --- showcase banner, cast caption, target card -------------------------------------------------------------------

func _build_banner() -> void:
	banner = PanelContainer.new()
	banner.add_theme_stylebox_override(&"panel", box(Color(0.08, 0.06, 0.14, 0.9), GOLD, 4))
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	banner.grow_vertical = Control.GROW_DIRECTION_BOTH
	banner.visible = false
	add_child(banner)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	banner.add_child(row)
	banner_pic = TextureRect.new()
	banner_pic.custom_minimum_size = Vector2(34, 34)
	banner_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	banner_pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(banner_pic)
	var v := VBoxContainer.new()
	row.add_child(v)
	banner_l = _label("", FS * 2, PAPER)
	v.add_child(banner_l)
	banner_sub = _label("", FS, MUTED)
	v.add_child(banner_sub)


## Dofus-style turn showcase: a band slides in from the left, holds, slides out. Awaitable.
func showcase(u: CombatUnit, sub: String) -> void:
	if not _portraits.has(u.sheet):
		_portraits[u.sheet] = portrait_of(u.sheet)
	banner_pic.texture = _portraits[u.sheet]
	banner_pic.modulate = u.tint
	banner_l.text = "%s's turn" % u.name
	banner_l.add_theme_color_override(&"font_color", ALLY.lightened(0.3) if u.side == 0 else FOE.lightened(0.2))
	banner_sub.text = sub
	banner.visible = true
	banner.modulate.a = 1.0
	await get_tree().process_frame
	var w := get_viewport_rect().size.x
	banner.position.x = -banner.size.x
	var tw := create_tween()
	tw.tween_property(banner, "position:x", w * 0.5 - banner.size.x * 0.5, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_interval(0.55)
	tw.tween_property(banner, "position:x", w + 10.0, 0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	await tw.finished
	banner.visible = false


func cast_caption(t: String, c: Color) -> void:
	cast_l.text = t
	cast_l.add_theme_color_override(&"font_color", c)
	cast_l.modulate.a = 1.0
	cast_l.scale = Vector2.ONE
	var tw := create_tween()
	tw.tween_interval(0.7)
	tw.tween_property(cast_l, "modulate:a", 0.0, 0.3)


func _build_target() -> void:
	target_card = PanelContainer.new()
	target_card.add_theme_stylebox_override(&"panel", box(PANEL, EDGE, 3))
	target_card.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	target_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	target_card.position += Vector2(-6, 40)
	target_card.visible = false
	add_child(target_card)
	target_l = _label("", FS, PAPER)
	target_card.add_child(target_l)


func show_target(t: String) -> void:
	target_card.visible = t != ""
	target_l.text = t


func say(t: String) -> void:
	log_l.text = t
