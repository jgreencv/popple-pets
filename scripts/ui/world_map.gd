class_name WorldMap
extends CanvasLayer
## v0.6 environment: the Hunto travel map, opened from a crane launch deck (fly) or a river dock (swim).
## Draws every area at its `map` position (hunto.json, 0-100), the walk links, and the route of this mode; each stop
## you have seen is a button. Single taps only (a tap on a stop flies or sails there); keyboard / pad move focus with
## the arrows and use Enter / Space, Esc or the Close button backs out. Pauses the game while open.

signal picked(area_id: String, mode: String)
signal closed

const PAPER := Color("f3e2c0")
const INK := Color("2a1a2a")
const INK_SOFT := Color("6a4a5a")
const ROUTE := {"fly": Color("3a9a90"), "swim": Color("3a6ab8")}

var mode := "fly"
var here := ""
var stops: Array = []
var _root: Control
var _panel: PanelContainer
var _map: Control
var _list: HFlowContainer
var _title: Label
var _paused_by_me := false
var buttons: Dictionary = {}  ## area id -> Button (shots tap these)


func _ready() -> void:
	layer = 46
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.theme = UITheme.get_theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.07, 0.125, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)
	Layout.changed.connect(func(_m: String) -> void:
		if is_open():
			_rebuild())


func is_open() -> bool:
	return _root != null and _root.visible


func open(p_mode: String, p_here: String) -> void:
	mode = p_mode
	here = p_here
	var db := WorldDB.shared()
	stops = [] if mode == "view" else db.route_stops(mode, Game.areas_seen, Game.flags, Game.dojos_beaten)  # v0.6 nav: "view" = the menu's look (no travel)
	_root.visible = true
	if not get_tree().paused:
		get_tree().paused = true
		_paused_by_me = true
	_rebuild()
	print("[popple] travel map %s stops %s" % [mode, stops])


func close() -> void:
	if not is_open():
		return
	_root.visible = false
	if _paused_by_me:
		get_tree().paused = false
		_paused_by_me = false
	closed.emit()


func _rebuild() -> void:
	if _panel:
		_panel.queue_free()
	buttons.clear()
	var vs := Layout.size()
	var safe := Layout.safe()
	var port := Layout.is_portrait()
	_panel = PanelContainer.new()
	var sb := UITheme.box(PAPER, INK_SOFT, 2, 6)
	_panel.add_theme_stylebox_override("panel", sb)
	var w := minf(vs.x - 16.0, 440.0)
	_panel.custom_minimum_size = Vector2(w, 0)
	_root.add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	_panel.add_child(col)
	_title = UITheme.label("Crane line: fly to a deck you have seen" if mode == "fly" else "River route: sail to a dock you have seen", INK, 1, true)
	if mode == "view":  # v0.6 nav
		_title.text = "Hunto: the towns and roads you have seen"
	_title.add_theme_font_override("font", UITheme.bold_ink())
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.custom_minimum_size = Vector2(w - 12, 0)
	col.add_child(_title)
	_map = Control.new()
	_map.custom_minimum_size = Vector2(w - 12, (w - 12) * (0.9 if port else 0.42))
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.draw.connect(_draw_map)
	col.add_child(_map)
	_list = HFlowContainer.new()
	_list.custom_minimum_size = Vector2(w - 12, 0)
	_list.add_theme_constant_override("h_separation", 4)
	_list.add_theme_constant_override("v_separation", 4)
	col.add_child(_list)
	var db := WorldDB.shared()
	var first: Button = null
	for s in stops:
		var b := _button(db.display_name(s) + ("  (here)" if s == here else ""), s != here)
		var sid: String = s
		b.pressed.connect(func() -> void:
			close()
			picked.emit(sid, mode))
		_list.add_child(b)
		buttons[sid] = b
		if first == null and s != here:
			first = b
	if stops.size() <= 1:
		var l := UITheme.label("Visit another town with a %s first." % ("crane deck" if mode == "fly" else "river dock"), INK_SOFT)
		if mode == "view":  # v0.6 nav
			l.text = "To travel, fly from a crane deck or sail from a river dock."
		l.add_theme_font_override("font", UITheme.ink_font())
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(w - 12, 0)
		_list.add_child(l)
	var close_b := _button("Close", true)
	close_b.pressed.connect(close)
	_list.add_child(close_b)
	buttons["close"] = close_b
	_panel.size = Vector2(w, 0)
	_panel.reset_size()
	_place_panel.call_deferred()
	(first if first else close_b).grab_focus.call_deferred()


func _place_panel() -> void:
	if _panel == null:
		return
	_panel.reset_size()
	var vs := Layout.size()
	var safe := Layout.safe()
	_panel.position = Vector2(roundf((vs.x - _panel.size.x) / 2.0), roundf(maxf(safe.position.y + 4.0, safe.position.y + (safe.size.y - _panel.size.y) * (0.35 if Layout.is_portrait() else 0.5))))


func _button(text: String, enabled: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.custom_minimum_size = Vector2(0, 30 if Layout.is_portrait() else 22)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_stylebox_override("normal", UITheme.box(Color(INK, 0.07), Color(INK_SOFT, 0.6)))
	b.add_theme_stylebox_override("hover", UITheme.box(Color(INK, 0.12), Color("b8443a")))
	b.add_theme_stylebox_override("pressed", UITheme.box(Color(INK, 0.2), Color("b8443a")))
	b.add_theme_stylebox_override("focus", UITheme.box(Color(0, 0, 0, 0), Color("b8443a"), 2))
	b.add_theme_stylebox_override("disabled", UITheme.box(Color(INK, 0.03), Color(INK, 0.2)))
	b.add_theme_font_override("font", UITheme.ink_font())
	for k in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, INK)
	b.add_theme_color_override("font_disabled_color", Color(INK, 0.45))
	return b


func _map_pos(id: String) -> Vector2:
	var m: Variant = WorldDB.shared().meta(id).get("map", null)
	var sz := _map.size
	if m is Array and (m as Array).size() >= 2:
		return Vector2(float(m[0]) / 100.0 * sz.x, float(m[1]) / 100.0 * sz.y)
	return sz / 2.0


func _draw_map() -> void:
	var db := WorldDB.shared()
	var sz := _map.size
	_map.draw_rect(Rect2(Vector2.ZERO, sz), Color("e6d0a8"))
	_map.draw_rect(Rect2(Vector2.ZERO, sz), INK_SOFT, false, 1.0)
	for l in db.region.get("links", []):
		if l is Dictionary:
			var a: String = WorldDB.split_end(String(l.get("a", "")))[0]
			var b: String = WorldDB.split_end(String(l.get("b", "")))[0]
			_map.draw_line(_map_pos(a), _map_pos(b), Color(INK_SOFT, 0.5), 1.0)
	for r in db.routes():
		if r is Dictionary and String(r.get("mode", "")) == mode:
			var st: Array = r.get("stops", [])
			for i in range(1, st.size()):
				_dash(_map_pos(String(st[i - 1])), _map_pos(String(st[i])), ROUTE.get(mode, INK))
	var f := UITheme.ink_font()
	for id in db.area_ids():
		var p := _map_pos(id)
		var town := String(db.meta(id).get("kind", "town")) == "town"
		var seen := Game.areas_seen.has(id)
		var c := (ROUTE.get(mode, INK) as Color) if stops.has(id) else (INK if seen else Color(INK_SOFT, 0.5))
		if town:
			_map.draw_circle(p, 4.0, INK)
			_map.draw_circle(p, 3.0, c)
			if id == here:
				_map.draw_arc(p, 7.0, 0, TAU, 16, Color("b8443a"), 1.5)
			var nm := db.display_name(id) if seen else "?"
			var at := p + Vector2(6, 3)
			var w := f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX).x
			if at.x + w > sz.x - 3.0:  # v0.6 environment: names near the right edge go left of the dot (portrait clipped "Ishikiri")
				at.x = maxf(3.0, p.x - 6.0 - w)
			_map.draw_string(f, at, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, INK if seen else INK_SOFT)
		else:
			_map.draw_circle(p, 1.5, Color(INK_SOFT, 0.7))


func _dash(a: Vector2, b: Vector2, c: Color) -> void:
	var n := maxi(1, int(a.distance_to(b) / 6.0))
	for i in n:
		if i % 2 == 0:
			_map.draw_line(a.lerp(b, float(i) / n), a.lerp(b, float(i + 1) / n), c, 2.0)


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed(&"cancel") or event.is_action_pressed(&"pause") or event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
