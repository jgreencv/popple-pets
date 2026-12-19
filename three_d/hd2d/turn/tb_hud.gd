class_name TBHud
extends Control
## Turn-based HD-2D HUD in the shared HD2DUI look (the part one dialogue box, HUD plate and notice banners): navy
## ink plates with a gold hairline, cream text in the fine DotGothic16 type, inset wells for portraits and gauges.
## FFTA turn order across the top, the Dofus-style command bar at the bottom (portrait, name plate, HP gauge, AP and
## MP pips, skill commands with their AP cost, End turn), the chain strip with its fusion hint, the Light gauge with
## the Divinity command, the turn showcase banner, the skill name plate and a target card.
## Layout is in the project's UI units (480 x 270); drawing sits on the 960 x 540 grid (HD2DUI.DOT).

signal skill_pressed(i: int)
signal end_pressed()
signal divinity_pressed()

# Kept for callers (battle captions, team menu); the drawing itself uses the HD2DUI palette.
const INK := Color("1d1830")
const PANEL := Color(0.11, 0.09, 0.18, 0.88)
const EDGE := Color("5c5f9a")
const PAPER := Color("fff4dc")
const GOLD := Color("ffd27a")
const MUTED := Color("b8a8c8")
const AP_C := Color("6fb7ff")
const MP_C := Color("8fe08a")
const ALLY := Color("7cd0ff")
const FOE := Color("ff8a6e")
const FS := 9

var timeline: HBoxContainer
var bar: HD2DUI.Plate
var portrait: TextureRect
var portrait_well: HD2DUI.Well
var name_l: Label
var cls_l: Label
var hp_l: Label
var hp_gauge: HD2DUI.Gauge
var ap_pips: PipRow
var mp_pips: PipRow
var skills_row: HBoxContainer
var end_btn: HD2DUI.Command
var strip: HD2DUI.Plate
var chain_row: HBoxContainer
var hint_l: Label
var gauge: HD2DUI.Gauge
var gauge_l: Label
var div_btn: HD2DUI.Command
var div_l: Label
var banner: HD2DUI.Plate
var banner_l: Label
var banner_sub: Label
var banner_pic: TextureRect
var banner_well: HD2DUI.Well
var target_card: HD2DUI.Plate
var target_name: Label
var target_l: Label
var log_l: Label
var cast_plate: HD2DUI.Plate
var cast_l: Label
var _cast_tw: Tween
var _skill_btns: Array = []
var _portraits := {}


## A row of AP or MP points: lit gems for what is left, empty wells for what is spent.
class PipRow extends Control:
	var color := Color.WHITE
	var count := 0
	var lit := 0

	func set_points(n: int, on: int) -> void:
		count = n
		lit = on
		custom_minimum_size = Vector2(maxf(count * 6.0 - 1.0, 1.0), 6.0)
		queue_redraw()

	func _draw() -> void:
		for i in count:
			HD2DUI.pip(self, Rect2(i * 6.0, 0.5, 5.0, 5.0), color, i < lit, Color(color, 0.4))


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_timeline()
	_build_bar()
	_build_right()
	_build_banner()
	log_l = HD2DUI.label("", HD2DUI.CREAM, false, true, true)
	log_l.position = Vector2(8, 38)
	add_child(log_l)
	_build_cast_plate()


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


static var _busts := {}


static func portrait_of(sheet_path: String) -> Texture2D:
	if not _busts.has(sheet_path):
		_busts[sheet_path] = _bust(sheet_path)
	return _busts[sheet_path]


static func _bust(sheet_path: String) -> Texture2D:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(sheet_path))
	if not (d is Dictionary):
		return null
	var png := sheet_path.get_base_dir().path_join(String(d.get("image", sheet_path.get_file().get_basename() + ".png")))
	var a: Dictionary = d.get("anims", {}).get("idle_s", {})
	var fi := int((a.get("frames", [0]) as Array)[0])
	var f: Dictionary = (d.get("frames", []) as Array)[fi]
	var at := AtlasTexture.new()
	at.atlas = load(png)
	var cell := Rect2i(int(f["x"]), int(f["y"]), int(f["w"]), int(f["h"]))
	# a bust: the sprite's own pixels (not the empty cell around them), cut to a square from the top, so the face and
	# shoulders fill the portrait well the way they do in the part one dialogue box
	var img := (at.atlas as Texture2D).get_image() if at.atlas else null
	if img and not img.is_compressed():
		var used := img.get_region(cell).get_used_rect()
		if used.size.x > 2 and used.size.y > 2:
			var side := mini(maxi(used.size.x, int(used.size.y * 0.62)), used.size.y)
			var cx := cell.position.x + used.position.x + used.size.x / 2
			at.region = Rect2(cx - side / 2, cell.position.y + used.position.y, side, side)
			return at
	var h := float(f["h"])
	at.region = Rect2(float(f["x"]), float(f["y"]) + h * 0.12, float(f["w"]), h * 0.7)
	return at


func _tex(u: CombatUnit) -> Texture2D:
	if not _portraits.has(u.sheet):
		_portraits[u.sheet] = portrait_of(u.sheet)
	return _portraits[u.sheet]


func _pic(u: CombatUnit, sz: float) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = _tex(u)
	tr.custom_minimum_size = Vector2(sz, sz)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.modulate = u.tint
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func side_color(u: CombatUnit) -> Color:
	return ALLY if u.side == 0 else FOE


static func class_name_of(u: CombatUnit) -> String:
	return {"warrior": "Warrior", "light_bearer": "Light Bearer", "beast_tamer": "Beast Tamer"}.get(u.class_id, "Popple")


# --- turn order --------------------------------------------------------------------------------------------------

func _build_timeline() -> void:
	var wrap := HD2DUI.Plate.new(HD2DUI.GOLD, 3.0)
	wrap.position = Vector2(6, 5)
	add_child(wrap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 3)
	wrap.add_child(row)
	var t := HD2DUI.label("TURN", HD2DUI.GOLD, true)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(t)
	timeline = HBoxContainer.new()
	timeline.add_theme_constant_override(&"separation", 2)
	row.add_child(timeline)


func set_timeline(order: Array) -> void:
	for c in timeline.get_children():
		c.queue_free()
	for i in order.size():
		var u: CombatUnit = order[i]
		var w := HD2DUI.Well.new(Color(side_color(u), 0.85), 1.0)
		w.lit = i == 0
		w.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		w.add_child(_pic(u, 18.0 if i == 0 else 12.0))
		timeline.add_child(w)


# --- command bar -------------------------------------------------------------------------------------------------

func _build_bar() -> void:
	bar = HD2DUI.Plate.new(HD2DUI.GOLD, 4.0)
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.position.y -= 5
	add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 5)
	bar.add_child(row)
	portrait_well = HD2DUI.Well.new(Color(ALLY, 0.7), 1.0)
	portrait_well.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	portrait = TextureRect.new()
	portrait.custom_minimum_size = Vector2(30, 30)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait_well.add_child(portrait)
	row.add_child(portrait_well)
	var stats := VBoxContainer.new()
	stats.add_theme_constant_override(&"separation", 0)
	stats.custom_minimum_size.x = 86
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(stats)
	name_l = HD2DUI.label("", HD2DUI.CREAM, true)
	stats.add_child(name_l)
	cls_l = HD2DUI.label("", HD2DUI.CREAM_DIM)
	stats.add_child(cls_l)
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override(&"separation", 3)
	stats.add_child(hp_row)
	hp_row.add_child(HD2DUI.label("HP", HD2DUI.GOLD, true))
	hp_gauge = HD2DUI.Gauge.new(46.0, 4.0)
	hp_gauge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hp_row.add_child(hp_gauge)
	hp_l = HD2DUI.label("", HD2DUI.CREAM)
	hp_row.add_child(hp_l)
	row.add_child(_divider())
	var pips := GridContainer.new()
	pips.columns = 2
	pips.add_theme_constant_override(&"h_separation", 3)
	pips.add_theme_constant_override(&"v_separation", 2)
	pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pips)
	pips.add_child(HD2DUI.label("AP", AP_C, true))
	ap_pips = PipRow.new()
	ap_pips.color = AP_C
	ap_pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pips.add_child(ap_pips)
	pips.add_child(HD2DUI.label("MP", MP_C, true))
	mp_pips = PipRow.new()
	mp_pips.color = MP_C
	mp_pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pips.add_child(mp_pips)
	row.add_child(_divider())
	skills_row = HBoxContainer.new()
	skills_row.add_theme_constant_override(&"separation", 3)
	row.add_child(skills_row)
	end_btn = HD2DUI.Command.new(HD2DUI.CORAL)
	end_btn.custom_minimum_size = Vector2(30, 30)
	end_btn.pressed.connect(func(): end_pressed.emit())
	var el := HD2DUI.label("END", HD2DUI.CREAM, true)
	el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	el.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	el.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	end_btn.add_child(el)
	row.add_child(end_btn)
	# chain strip above the bar
	strip = HD2DUI.Plate.new(HD2DUI.GOLD, 2.5, false)
	strip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	strip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	strip.position.y -= 51
	add_child(strip)
	var sv := HBoxContainer.new()
	sv.add_theme_constant_override(&"separation", 4)
	strip.add_child(sv)
	var cl := HD2DUI.label("CHAIN", HD2DUI.GOLD, true)
	cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sv.add_child(cl)
	chain_row = HD2DUI.chain_row()
	sv.add_child(chain_row)
	hint_l = HD2DUI.label("", HD2DUI.SKY)
	hint_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sv.add_child(hint_l)
	set_chain([], "")


func _divider() -> Control:
	var d := ColorRect.new()
	d.color = Color(HD2DUI.GOLD, 0.28)
	d.custom_minimum_size = Vector2(HD2DUI.DOT, 26)
	d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return d


## A skill command: key number, name and AP cost on a framed plate edged in the skill's colour.
func _skill_command(i: int, s: Dictionary, sel: bool) -> HD2DUI.Command:
	var col := Color(String(s.get("color", "#e8c56b")))
	var b := HD2DUI.Command.new(col.lerp(HD2DUI.GOLD, 0.35))
	b.selected = sel
	b.custom_minimum_size = Vector2(54, 30)
	var k := HD2DUI.label(str(i + 1), HD2DUI.GOLD_HI, true)
	k.position = Vector2(5, 3)
	b.add_child(k)
	var nm := _short(String(s.get("name", "")))
	b.custom_minimum_size.x = maxf(54.0, ceilf(HD2DUI.text_width(nm)) + 20.0)
	var n := HD2DUI.label(nm, HD2DUI.CREAM)
	n.position = Vector2(13, 3)
	b.add_child(n)
	var c := HD2DUI.label("%d AP" % int(s.get("ap", 2)), AP_C, true)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	c.position = Vector2(4, 16)
	c.size = Vector2(b.custom_minimum_size.x - 8.0, 11)
	b.add_child(c)
	return b


## Fill the bar for the unit whose turn it is. skills: Array of skill dicts; selected: index or -1.
func show_unit(u: CombatUnit, ap: int, mp: int, skills: Array, selected: int, can_act: bool) -> void:
	bar.visible = true
	strip.visible = true
	portrait.texture = _tex(u)
	portrait.modulate = u.tint
	portrait_well.edge = Color(side_color(u), 0.8)
	name_l.text = u.name
	name_l.add_theme_color_override(&"font_color", side_color(u).lerp(HD2DUI.CREAM, 0.45))
	cls_l.text = "Lv %d  %s" % [u.level, class_name_of(u)]
	var ratio := clampf(float(u.hp) / u.max_hp(), 0.0, 1.0)
	hp_l.text = "%d/%d" % [u.hp, u.max_hp()]
	var cols := HD2DUI.hp_colors(ratio) if u.side == 0 else [Color("ff9a82"), Color("b0443a")]
	hp_gauge.set_colors(cols[0], cols[1])
	hp_gauge.ratio = ratio
	ap_pips.set_points(u.max_ap(), ap)
	mp_pips.set_points(maxi(u.max_mp(), mp), mp)
	for b in _skill_btns:
		(b as Node).queue_free()
	_skill_btns.clear()
	for i in skills.size():
		var s: Dictionary = skills[i]
		var b := _skill_command(i, s, i == selected)
		b.disabled = not can_act or int(s.get("ap", 2)) > ap
		var idx := i
		b.pressed.connect(func(): skill_pressed.emit(idx))
		skills_row.add_child(b)
		_skill_btns.append(b)
	end_btn.disabled = not can_act


func _short(n: String) -> String:
	return n if n.length() <= 12 else n.substr(0, 11) + "."


func hide_bar() -> void:
	bar.visible = false
	strip.visible = false


func set_chain(links: Array, hint: String) -> void:
	HD2DUI.set_chain_row(chain_row, links)
	hint_l.text = hint
	hint_l.visible = hint != ""


# --- Light gauge, Divinity, target card --------------------------------------------------------------------------

func _build_right() -> void:
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	col.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	col.position += Vector2(-6, 5)
	col.add_theme_constant_override(&"separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	var wrap := HD2DUI.Plate.new(HD2DUI.GOLD, 3.0)
	wrap.size_flags_horizontal = Control.SIZE_SHRINK_END
	col.add_child(wrap)
	var v := VBoxContainer.new()
	v.add_theme_constant_override(&"separation", 2)
	wrap.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var star := HD2DUI.icon_rect("star", HD2DUI.GOLD_HI)
	star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(star)
	top.add_child(HD2DUI.label("LIGHT", HD2DUI.GOLD_HI, true))
	gauge_l = HD2DUI.label("", HD2DUI.CREAM)
	gauge_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gauge_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gauge_l)
	gauge = HD2DUI.Gauge.new(86.0, 4.0)
	gauge.set_colors(Color("ffe39e"), Color("c98a2a"))
	gauge.ratio = 0.0
	v.add_child(gauge)
	div_btn = HD2DUI.Command.new(HD2DUI.SKY)
	div_btn.custom_minimum_size = Vector2(86, 14)
	div_btn.visible = false
	div_btn.pressed.connect(func(): divinity_pressed.emit())
	div_l = HD2DUI.label("", HD2DUI.CREAM, true)
	div_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	div_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	div_l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	div_btn.add_child(div_l)
	v.add_child(div_btn)
	target_card = HD2DUI.Plate.new(HD2DUI.GOLD, 3.0)
	target_card.size_flags_horizontal = Control.SIZE_SHRINK_END
	target_card.visible = false
	col.add_child(target_card)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override(&"separation", 0)
	target_card.add_child(tv)
	target_name = HD2DUI.label("", HD2DUI.GOLD_HI, true)
	tv.add_child(target_name)
	target_l = HD2DUI.label("", HD2DUI.CREAM_DIM)
	tv.add_child(target_l)


func set_gauge(v: int, mx: int, name_text: String, ready: bool) -> void:
	var full := ready or v >= mx
	gauge.ratio = clampf(float(v) / mx, 0.0, 1.0)
	gauge_l.text = "FULL" if full else "%d%%" % int(100.0 * v / mx)
	div_btn.visible = ready
	div_l.text = "D  %s" % name_text
	if v >= mx:
		gauge.set_colors(Color("fff6cf"), Color("ffd56a"))
	else:
		gauge.set_colors(Color("ffe39e"), Color("c98a2a"))


func show_target(t: String) -> void:
	target_card.visible = t != ""
	var lines := t.split("\n", true, 1)
	target_name.text = lines[0] if t != "" else ""
	target_l.text = lines[1] if lines.size() > 1 else ""
	target_l.visible = lines.size() > 1


# --- showcase banner and the skill name plate -------------------------------------------------------------------

func _build_banner() -> void:
	banner = HD2DUI.Plate.new(HD2DUI.GOLD, 5.0)
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	banner.grow_vertical = Control.GROW_DIRECTION_BOTH
	banner.visible = false
	add_child(banner)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 7)
	banner.add_child(row)
	banner_well = HD2DUI.Well.new(Color(HD2DUI.GOLD, 0.6), 1.0)
	banner_well.lit = true
	banner_well.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	banner_pic = TextureRect.new()
	banner_pic.custom_minimum_size = Vector2(32, 32)
	banner_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	banner_pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	banner_well.add_child(banner_pic)
	row.add_child(banner_well)
	var v := VBoxContainer.new()
	v.add_theme_constant_override(&"separation", 1)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(v)
	banner_l = HD2DUI.label("", HD2DUI.CREAM, true, true, false, 18)
	v.add_child(banner_l)
	var rule := ColorRect.new()
	rule.color = Color(HD2DUI.GOLD, 0.45)
	rule.custom_minimum_size = Vector2(0, HD2DUI.DOT)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(rule)
	banner_sub = HD2DUI.label("", HD2DUI.CREAM_DIM)
	v.add_child(banner_sub)


## Dofus-style turn showcase: a band slides in from the left, holds, slides out. Awaitable.
func showcase(u: CombatUnit, sub: String) -> void:
	banner_pic.texture = _tex(u)
	banner_pic.modulate = u.tint
	banner.accent = side_color(u).lerp(HD2DUI.GOLD, 0.4)
	banner_l.text = "%s's turn" % u.name
	banner_l.add_theme_color_override(&"font_color", side_color(u).lerp(HD2DUI.CREAM, 0.35))
	banner_sub.text = sub
	banner_sub.visible = sub != ""
	banner.visible = true
	banner.modulate.a = 1.0
	banner.reset_size()
	await get_tree().process_frame
	var w := get_viewport_rect().size.x
	banner.position.x = -banner.size.x
	var tw := create_tween()
	tw.tween_property(banner, "position:x", w * 0.5 - banner.size.x * 0.5, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_interval(0.55)
	tw.tween_property(banner, "position:x", w + 10.0, 0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	await tw.finished
	banner.visible = false


func _build_cast_plate() -> void:
	cast_plate = HD2DUI.Plate.new(HD2DUI.GOLD, 3.5)
	cast_plate.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	cast_plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	cast_plate.position.y = 30
	cast_plate.modulate.a = 0.0
	add_child(cast_plate)
	cast_l = HD2DUI.label("", HD2DUI.CREAM, true)
	cast_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cast_l.custom_minimum_size.x = 90
	cast_plate.add_child(cast_l)


## The skill name plate (Final Fantasy Tactics style): the name on a framed plate edged in the skill's colour, top
## centre, that fades after a moment. Also carries battle titles and the result line.
func cast_caption(t: String, c: Color) -> void:
	cast_l.text = t
	cast_l.add_theme_color_override(&"font_color", c.lerp(HD2DUI.CREAM, 0.35))
	cast_plate.accent = c.lerp(HD2DUI.GOLD, 0.3)
	cast_plate.reset_size()
	cast_plate.position.x = (get_viewport_rect().size.x - cast_plate.get_combined_minimum_size().x) * 0.5
	if _cast_tw:
		_cast_tw.kill()
	cast_plate.modulate.a = 0.0
	_cast_tw = create_tween()
	_cast_tw.tween_property(cast_plate, "modulate:a", 1.0, 0.1)
	_cast_tw.tween_interval(0.8)
	_cast_tw.tween_property(cast_plate, "modulate:a", 0.0, 0.3)


func say(t: String) -> void:
	log_l.text = t
