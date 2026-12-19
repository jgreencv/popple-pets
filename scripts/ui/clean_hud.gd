class_name CleanHud
extends Control
## v0.7 clean UI (shared with the 3D build, docs/3d/ART-DIRECTION-3D.md): cream cards with a gold rule and plum ink.
## - Area title card on Events.area_entered: region line, area name, gold rule (fades in 0.5 s, holds 2.2 s).
## - Context key hints bottom-right, replacing the long hint bar: explore set vs combat set (combat = hurt, a hit
##   number or a combo in the last 3 s).
## - Combo panel above the hints on Events.combo: the move name and the next inputs.
## Pixel fonts stay (UITheme); only layout and colour come from the clean direction.

const CREAM := Color(0.985, 0.965, 0.935, 0.9)
const INK := Color("4a3a52")
const INK_SOFT := Color("7a6a80")
const RULE := Color("d9b46a")
const TITLE_HOLD := 2.2

var _title := ""
var _title_sub := ""
var _title_t := 0.0
var _combat_t := 0.0
var _combo := ""
var _combo_t := 0.0
var _areas: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_load_areas()
	Events.area_entered.connect(_on_area)
	Events.player_hurt.connect(func(_a: int) -> void: _combat_t = 3.0)
	Events.damage_number.connect(func(_p: Vector2, _a: int, _c: Color) -> void: _combat_t = 3.0)
	Events.combo.connect(func(_id: String, n: String) -> void:
		_combo = n
		_combo_t = 1.6
		_combat_t = 3.0)


func _load_areas() -> void:
	var f := FileAccess.open("res://data/world/hunto.json", FileAccess.READ)
	if f == null:
		return
	var d: Variant = JSON.parse_string(f.get_as_text())
	if d is Dictionary:
		for a in d.get("areas", []):
			_areas[String(a.get("id", ""))] = a


func _on_area(id: String, _from: String) -> void:
	var a: Dictionary = _areas.get(id, {})
	_title = String(a.get("name", id.capitalize()))
	var kind := "Town" if String(a.get("kind", "")) == "town" else "Road"
	var lv: Array = a.get("level", [])
	_title_sub = "HUNTO  ·  %s%s" % [kind.to_upper(), ("  ·  LV %d" % int(lv[0])) if lv.size() > 0 else ""]
	_title_t = TITLE_HOLD + 1.0


func _process(delta: float) -> void:
	_title_t = maxf(0.0, _title_t - delta)
	_combat_t = maxf(0.0, _combat_t - delta)
	_combo_t = maxf(0.0, _combo_t - delta)
	queue_redraw()


func _keycap(pos: Vector2, k: String, f: Font) -> float:
	var w := UITheme.text_width(k) + 6.0
	draw_rect(Rect2(pos, Vector2(w, 10)), Color(INK, 0.9))
	draw_string(f, pos + Vector2(3, 8), k, HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, CREAM)
	return w


## Draws a right-aligned row of [keys, label] pairs ending at x_end; returns the row's left edge.
func _hint_row(x_end: float, y: float, items: Array, f: Font, col := INK) -> float:
	var widths := []
	var total := 0.0
	for it in items:
		var w := UITheme.text_width(it[0]) + 6.0 + 3.0 + UITheme.text_width(it[1]) + 8.0
		widths.append(w)
		total += w
	var x := x_end - total
	var left := x
	draw_rect(Rect2(Vector2(x - 4, y - 2), Vector2(total + 6, 14)), Color(CREAM, 0.8))
	draw_rect(Rect2(Vector2(x - 4, y - 2), Vector2(total + 6, 1)), Color(RULE, 0.8))
	for i in items.size():
		var kw := _keycap(Vector2(x, y), items[i][0], f)
		draw_string(f, Vector2(x + kw + 3, y + 8), items[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, col)
		x += widths[i]
	return left


func _draw() -> void:
	var f := UITheme.font()
	var s := Layout.safe()
	var w := Layout.size().x
	# area title card
	if _title_t > 0.0 and _title != "":
		var a := clampf((TITLE_HOLD + 1.0 - _title_t) / 0.5, 0.0, 1.0) * clampf(_title_t / 0.8, 0.0, 1.0)
		var y := s.position.y + s.size.y * 0.2
		var big := UITheme.FONT_BIG
		var tw := f.get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
		var sw := UITheme.text_width(_title_sub)
		var cw := maxf(tw, sw) + 28.0
		var cx := roundf((w - cw) / 2.0)
		draw_rect(Rect2(Vector2(cx, y - 14), Vector2(cw, 40)), Color(CREAM, 0.82 * a))
		draw_string(f, Vector2(roundf((w - sw) / 2.0), y - 3), _title_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, Color(Color("a07a3a"), a))
		draw_string(f, Vector2(roundf((w - tw) / 2.0), y + 15), _title, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color(INK, a))
		draw_rect(Rect2(Vector2(roundf(w / 2.0 - 30), y + 21), Vector2(60, 1)), Color(RULE, a))
	if Game.wants_touch():
		return  # touch has its own buttons; the key hints are for keyboard / pad
	# context key hints (bottom-right)
	var x_end := s.end.x - 228.0  # left of the R / Q / E / F skill tiles
	var y0 := s.end.y - 14.0
	var items := [["J", "Attack"], ["K", "Dodge"], ["R", "Dash"], ["L", "Popples"]] if _combat_t > 0.0 \
		else [["J", "Attack"], ["Shift", "Run"], ["M", "Mount"], ["I", "Bag"], ["H", "Controls"]]
	_hint_row(x_end, y0, items, f)
	# combo panel: what just landed + what can follow
	if _combo_t > 0.0 and _combo != "":
		var rows := [["J J J  Q", "Finisher"], ["Hold J", "Charged Strike"], ["Shift J", "Guard-step Parry"], ["Space", "Jump Cancel"]]
		var y := y0 - 16.0 * rows.size() - 14.0
		var nw := UITheme.text_width(_combo.to_upper())
		draw_string(f, Vector2(x_end - nw, y + 8), _combo.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, Color("a07a3a"))
		for i in rows.size():
			_hint_row(x_end, y + 14.0 + 16.0 * i, [rows[i]], f)
